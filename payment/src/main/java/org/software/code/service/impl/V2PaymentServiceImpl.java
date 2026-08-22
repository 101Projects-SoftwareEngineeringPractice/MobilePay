package org.software.code.service.impl;

import com.baomidou.mybatisplus.core.conditions.query.QueryWrapper;
import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.software.code.client.AssetsClient;
import org.software.code.client.UserClient;
import org.software.code.common.result.Result;
import org.software.code.common.util.JwtUtil;
import org.software.code.dto.FundsMutationRequest;
import org.software.code.dto.PaymentConfirmDto;
import org.software.code.entity.PaymentRequest;
import org.software.code.entity.ReceiptTransaction;
import org.software.code.mapper.PaymentRequestMapper;
import org.software.code.mapper.ReceiptTransactionMapper;
import org.software.code.service.V2PaymentService;
import org.software.code.vo.FundsMutationVo;
import org.software.code.vo.PaymentConfirmVo;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import java.math.BigDecimal;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.UUID;

@Service
public class V2PaymentServiceImpl implements V2PaymentService {
    private static final String OPERATION = "SCAN_PAYMENT_DEBIT";
    private final PaymentRequestMapper requests; private final ReceiptTransactionMapper receipts;
    private final AssetsClient assets; private final UserClient users; private final ObjectMapper json;
    public V2PaymentServiceImpl(PaymentRequestMapper requests, ReceiptTransactionMapper receipts,
            AssetsClient assets, UserClient users, ObjectMapper json) {
        this.requests=requests; this.receipts=receipts; this.assets=assets; this.users=users; this.json=json;
    }

    @Override @Transactional
    public Outcome confirm(String authorization, String key, PaymentConfirmDto input) {
        Long payerId=JwtUtil.extractID(authorization.replace("Bearer ", ""));
        if (!Integer.valueOf(2).equals(input.getType())) {
            throw new IllegalArgumentException("v2 scan payment only supports payer debits");
        }
        String requestFingerprint=fingerprint(payerId,input);
        PaymentRequest existing=find(payerId,key);
        if(existing!=null && "SUCCEEDED".equals(existing.getState())) {
            if (!requestFingerprint.equals(existing.getRequestFingerprint())) {
                throw new IllegalArgumentException("Idempotency key was reused with different payment content");
            }
            try { return new Outcome(json.readValue(existing.getPaymentResultJson(),
                    new TypeReference<Result<PaymentConfirmVo>>(){}),true); }
            catch(Exception e){ throw new IllegalStateException("Stored Payment Result is unreadable",e); }
        }
        if(existing!=null) throw new IllegalStateException("Payment Request is already processing");
        BigDecimal amount=new BigDecimal(input.getActualAmount());
        PaymentRequest payment=new PaymentRequest();
        payment.setId(UUID.randomUUID().toString()); payment.setPayerId(payerId); payment.setOperationType(OPERATION);
        payment.setIdempotencyKey(key); payment.setRequestFingerprint(requestFingerprint);
        payment.setTargetId(input.getTargetId()); payment.setTargetName(input.getTargetName());
        payment.setTargetType(input.getTargetType()); payment.setAmount(amount); payment.setType(input.getType());
        payment.setBizCategory(input.getBizCategory());
        payment.setState("PROCESSING"); payment.setCreatedAt(LocalDateTime.now()); payment.setUpdatedAt(payment.getCreatedAt());
        requests.insert(payment);
        String payerName=users.getUserNickname(payerId);
        FundsMutationVo mutation=assets.createFundsMutation(FundsMutationRequest.builder()
                .payerId(payerId).operationType(OPERATION).idempotencyKey(key).amount(amount)
                .targetId(input.getTargetId()).targetType(input.getTargetType()).targetName(input.getTargetName())
                .bizCategory(input.getBizCategory()).payerName(payerName==null?"用户"+payerId:payerName)
                .description("扫码支付").build());
        if(!"SUCCEEDED".equals(mutation.getOutcome())) throw new IllegalStateException("Funds Mutation failed");
        LocalDateTime completed=mutation.getCompletedAt();
        PaymentConfirmVo body=PaymentConfirmVo.builder().transactionId(mutation.getAssetLedgerEntryNumber())
                .balanceAfter(mutation.getResultingBalance().toPlainString()).amount(amount.toPlainString())
                .type(input.getType()).bizCategory(input.getBizCategory()).targetId(input.getTargetId())
                .targetName(input.getTargetName()).targetType(input.getTargetType())
                .completeTime(completed.format(DateTimeFormatter.ISO_DATE_TIME)).build();
        Result<PaymentConfirmVo> result=Result.success("支付成功",body);
        receipts.insert(ReceiptTransaction.builder().transactionId(mutation.getAssetLedgerEntryNumber()).payerId(payerId)
                .receiverId(input.getTargetId()).receiverName(input.getTargetName()).amount(amount)
                .timestamp(completed).createTime(LocalDateTime.now()).build());
        try { payment.setPaymentResultJson(json.writeValueAsString(result)); }
        catch(Exception e){ throw new IllegalStateException("Could not store Payment Result",e); }
        payment.setFundsMutationId(mutation.getFundsMutationId()); payment.setState("SUCCEEDED");
        payment.setUpdatedAt(LocalDateTime.now()); requests.updateById(payment);
        return new Outcome(result,false);
    }
    private PaymentRequest find(Long payerId,String key){ return requests.selectOne(new QueryWrapper<PaymentRequest>()
            .eq("payer_id",payerId).eq("operation_type",OPERATION).eq("idempotency_key",key)); }
    private String fingerprint(Long payerId,PaymentConfirmDto v){
        String canonical=payerId+"|"+v.getTargetId()+"|"+v.getTargetType()+"|"+v.getTargetName()+"|"
                +new BigDecimal(v.getActualAmount()).stripTrailingZeros().toPlainString()+"|"+v.getType()+"|"+v.getBizCategory();
        try { byte[] digest=MessageDigest.getInstance("SHA-256").digest(canonical.getBytes(StandardCharsets.UTF_8));
            StringBuilder out=new StringBuilder(); for(byte b:digest) out.append(String.format("%02x",b)); return out.toString(); }
        catch(Exception e){throw new IllegalStateException(e);}
    }
}
