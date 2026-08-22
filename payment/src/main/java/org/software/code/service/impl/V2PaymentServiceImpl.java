package org.software.code.service.impl;

import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import feign.FeignException;
import org.software.code.client.AssetsClient;
import org.software.code.client.UserClient;
import org.software.code.common.result.Result;
import org.software.code.common.except.PaymentContractException;
import org.software.code.common.util.JwtUtil;
import org.software.code.dto.FundsMutationRequest;
import org.software.code.dto.PaymentConfirmDto;
import org.software.code.entity.PaymentRequest;
import org.software.code.entity.ReceiptTransaction;
import org.software.code.service.PaymentRequestStore;
import org.software.code.service.V2PaymentService;
import org.software.code.vo.FundsMutationVo;
import org.software.code.vo.PaymentConfirmVo;
import org.springframework.stereotype.Service;
import org.springframework.http.HttpStatus;
import org.springframework.beans.factory.annotation.Value;
import java.math.BigDecimal;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.UUID;

@Service
public class V2PaymentServiceImpl implements V2PaymentService {
    private static final String OPERATION = "SCAN_PAYMENT_DEBIT";
    private final PaymentRequestStore store;
    private final AssetsClient assets; private final UserClient users; private final ObjectMapper json;
    @Value("${payment.idempotency.wait-ms:200}") private long waitMillis;
    @Value("${payment.idempotency.retry-after-seconds:1}") private int retryAfterSeconds;
    public V2PaymentServiceImpl(PaymentRequestStore store,AssetsClient assets,UserClient users,ObjectMapper json) {
        this.store=store;this.assets=assets;this.users=users;this.json=json;
    }

    @Override
    public Outcome confirm(String authorization, String key, PaymentConfirmDto input) {
        Long payerId=JwtUtil.extractID(authorization.replace("Bearer ", ""));
        if (!Integer.valueOf(2).equals(input.getType())) {
            throw new PaymentContractException(HttpStatus.BAD_REQUEST,40003,"SCAN_PAYMENT_DEBIT_REQUIRED");
        }
        String requestFingerprint=fingerprint(payerId,input);
        PaymentRequest existing=store.find(payerId,OPERATION,key);
        if(existing!=null && !requestFingerprint.equals(existing.getRequestFingerprint())) {
            throw new PaymentContractException(HttpStatus.CONFLICT,40901,"IDEMPOTENCY_KEY_REUSED");
        }
        Outcome replay=replayTerminal(existing);
        if(replay!=null) return replay;
        BigDecimal amount=new BigDecimal(input.getActualAmount());
        PaymentRequest payment=new PaymentRequest();
        payment.setId(UUID.randomUUID().toString()); payment.setPayerId(payerId); payment.setOperationType(OPERATION);
        payment.setIdempotencyKey(key); payment.setRequestFingerprint(requestFingerprint);
        payment.setTargetId(input.getTargetId()); payment.setTargetName(input.getTargetName());
        payment.setTargetType(input.getTargetType()); payment.setAmount(amount); payment.setType(input.getType());
        payment.setBizCategory(input.getBizCategory());
        payment.setState("PROCESSING"); payment.setCreatedAt(LocalDateTime.now()); payment.setUpdatedAt(payment.getCreatedAt());
        if(existing!=null || !store.claim(payment)) return awaitExisting(payerId,key,requestFingerprint);
        String payerName;
        try { payerName=users.getUserNickname(payerId); }
        catch(FeignException exception) {
            store.releaseBeforeMutation(payment);
            throw new PaymentContractException(HttpStatus.SERVICE_UNAVAILABLE,50301,"TECHNICAL_FAILURE_RETRYABLE");
        }
        FundsMutationVo mutation=assets.createFundsMutation(FundsMutationRequest.builder()
                .payerId(payerId).operationType(OPERATION).idempotencyKey(key).amount(amount)
                .targetId(input.getTargetId()).targetType(input.getTargetType()).targetName(input.getTargetName())
                .bizCategory(input.getBizCategory()).payerName(payerName==null?"用户"+payerId:payerName)
                .description("扫码支付").build());
        if("INSUFFICIENT_FUNDS".equals(mutation.getOutcome())) {
            Result<PaymentConfirmVo> rejected=Result.instance(50004,"INSUFFICIENT_BALANCE",null);
            try { payment.setPaymentResultJson(json.writeValueAsString(rejected)); }
            catch(Exception e){throw new IllegalStateException("Could not store Payment Result",e);}
            payment.setFundsMutationId(mutation.getFundsMutationId());payment.setState("REJECTED");
            payment.setUpdatedAt(LocalDateTime.now());store.complete(payment,null);
            return new Outcome(rejected,false,HttpStatus.UNPROCESSABLE_ENTITY);
        }
        if(!"SUCCEEDED".equals(mutation.getOutcome())) throw new IllegalStateException("Funds Mutation failed");
        LocalDateTime completed=mutation.getCompletedAt();
        PaymentConfirmVo body=PaymentConfirmVo.builder().transactionId(mutation.getAssetLedgerEntryNumber())
                .balanceAfter(mutation.getResultingBalance().toPlainString()).amount(amount.toPlainString())
                .type(input.getType()).bizCategory(input.getBizCategory()).targetId(input.getTargetId())
                .targetName(input.getTargetName()).targetType(input.getTargetType())
                .completeTime(completed.format(DateTimeFormatter.ISO_DATE_TIME)).build();
        Result<PaymentConfirmVo> result=Result.success("支付成功",body);
        ReceiptTransaction receipt=ReceiptTransaction.builder().transactionId(mutation.getAssetLedgerEntryNumber()).payerId(payerId)
                .receiverId(input.getTargetId()).receiverName(input.getTargetName()).amount(amount)
                .timestamp(completed).createTime(LocalDateTime.now()).build();
        try { payment.setPaymentResultJson(json.writeValueAsString(result)); }
        catch(Exception e){ throw new IllegalStateException("Could not store Payment Result",e); }
        payment.setFundsMutationId(mutation.getFundsMutationId()); payment.setState("SUCCEEDED");
        payment.setUpdatedAt(LocalDateTime.now());store.complete(payment,receipt);
        return new Outcome(result,false,HttpStatus.OK);
    }
    private Outcome awaitExisting(Long payerId,String key,String fingerprint){
        long deadline=System.currentTimeMillis()+waitMillis;
        do {
            PaymentRequest existing=store.find(payerId,OPERATION,key);
            if(existing!=null && !fingerprint.equals(existing.getRequestFingerprint()))
                throw new PaymentContractException(HttpStatus.CONFLICT,40901,"IDEMPOTENCY_KEY_REUSED");
            Outcome replay=replayTerminal(existing);
            if(replay!=null) return replay;
            try {Thread.sleep(20);} catch(InterruptedException exception){Thread.currentThread().interrupt();break;}
        } while(System.currentTimeMillis()<deadline);
        throw new PaymentContractException(HttpStatus.CONFLICT,40902,"IDEMPOTENCY_IN_PROGRESS",retryAfterSeconds);
    }
    private Outcome replayTerminal(PaymentRequest request){
        if(request==null || !("SUCCEEDED".equals(request.getState())||"REJECTED".equals(request.getState()))) return null;
        try { return new Outcome(json.readValue(request.getPaymentResultJson(),new TypeReference<Result<PaymentConfirmVo>>(){}),true,
                "REJECTED".equals(request.getState())?HttpStatus.UNPROCESSABLE_ENTITY:HttpStatus.OK); }
        catch(Exception exception){throw new IllegalStateException("Stored Payment Result is unreadable",exception);}
    }
    private String fingerprint(Long payerId,PaymentConfirmDto v){
        String canonical=payerId+"|"+v.getTargetId()+"|"+v.getTargetType()+"|"+v.getTargetName()+"|"
                +new BigDecimal(v.getActualAmount()).stripTrailingZeros().toPlainString()+"|"+v.getType()+"|"+v.getBizCategory();
        try { byte[] digest=MessageDigest.getInstance("SHA-256").digest(canonical.getBytes(StandardCharsets.UTF_8));
            StringBuilder out=new StringBuilder(); for(byte b:digest) out.append(String.format("%02x",b)); return out.toString(); }
        catch(Exception e){throw new IllegalStateException(e);}
    }
}
