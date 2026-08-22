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
import org.software.code.service.PaymentRequestStore;
import org.software.code.service.PaymentRequestRecoveryService;
import org.software.code.service.V2PaymentService;
import org.software.code.vo.FundsMutationVo;
import org.software.code.vo.PaymentConfirmVo;
import org.software.code.observability.IdempotencyObservability;
import org.springframework.stereotype.Service;
import org.springframework.http.HttpStatus;
import org.springframework.beans.factory.annotation.Value;
import java.math.BigDecimal;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.time.LocalDateTime;
import java.util.UUID;

@Service
public class V2PaymentServiceImpl implements V2PaymentService {
    private static final String OPERATION = "SCAN_PAYMENT_DEBIT";
    private final PaymentRequestStore store;
    private final PaymentRequestRecoveryService recovery;
    private final AssetsClient assets; private final UserClient users; private final ObjectMapper json;
    private final IdempotencyObservability observability;
    @Value("${payment.idempotency.wait-ms:200}") private long waitMillis;
    @Value("${payment.idempotency.retry-after-seconds:1}") private int retryAfterSeconds;
    public V2PaymentServiceImpl(PaymentRequestStore store,PaymentRequestRecoveryService recovery,AssetsClient assets,UserClient users,ObjectMapper json,IdempotencyObservability observability) {
        this.store=store;this.recovery=recovery;this.assets=assets;this.users=users;this.json=json;this.observability=observability;
    }

    @Override
    public Outcome confirm(String authorization, String key, PaymentConfirmDto input) {
        long started=System.currentTimeMillis();
        String correlation=observability.correlationDigest(key);
        try {
            Outcome outcome=confirmObserved(authorization,key,input);
            observability.payment("v2",outcome.isReplayed()?"replay":"first",outcomeLabel(outcome),correlation,System.currentTimeMillis()-started);
            return outcome;
        } catch(PaymentContractException exception) {
            observability.payment("v2",eventLabel(exception),failureLabel(exception),correlation,System.currentTimeMillis()-started);
            throw exception;
        }
    }

    private Outcome confirmObserved(String authorization, String key, PaymentConfirmDto input) {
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
        FundsMutationVo mutation;
        try {
            mutation=assets.createFundsMutation(FundsMutationRequest.builder()
                    .payerId(payerId).operationType(OPERATION).idempotencyKey(key).amount(amount)
                    .targetId(input.getTargetId()).targetType(input.getTargetType()).targetName(input.getTargetName())
                    .bizCategory(input.getBizCategory()).payerName(payerName==null?"用户"+payerId:payerName)
                    .description("扫码支付").build());
        } catch (FeignException exception) {
            if (exception.status() == 409) {
                store.releaseBeforeMutation(payment);
                throw new PaymentContractException(HttpStatus.CONFLICT,40901,"IDEMPOTENCY_KEY_REUSED");
            }
            if (exception.status() >= 400 && exception.status() < 500) {
                store.releaseBeforeMutation(payment);
                throw new PaymentContractException(HttpStatus.BAD_GATEWAY,50201,"FUNDS_MUTATION_REJECTED");
            }
            store.markUnknown(payment.getId());
            throw new PaymentContractException(HttpStatus.SERVICE_UNAVAILABLE,50302,"FUNDS_MUTATION_OUTCOME_UNKNOWN",retryAfterSeconds);
        }
        return recovery.complete(payment,mutation,false);
    }
    private String outcomeLabel(Outcome outcome){return outcome.getStatus().is2xxSuccessful()?"succeeded":"rejected";}
    private String eventLabel(PaymentContractException exception){if(exception.getCode()==40901)return "conflict";if(exception.getCode()==40902)return "in_progress";return "first";}
    private String failureLabel(PaymentContractException exception){if(exception.getCode()==40901)return "key_reused";if(exception.getCode()==40902)return "processing";if(exception.getCode()==50302)return "unknown";return "technical_failure";}
    private Outcome awaitExisting(Long payerId,String key,String fingerprint){
        long deadline=System.currentTimeMillis()+waitMillis;
        do {
            PaymentRequest existing=store.find(payerId,OPERATION,key);
            if(existing!=null && !fingerprint.equals(existing.getRequestFingerprint()))
                throw new PaymentContractException(HttpStatus.CONFLICT,40901,"IDEMPOTENCY_KEY_REUSED");
            Outcome replay=replayTerminal(existing);
            if(replay!=null) return replay;
            Outcome recovered=recovery.recover(existing);
            if(recovered!=null) return recovered;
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
