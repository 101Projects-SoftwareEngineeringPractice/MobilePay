package org.software.code.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import feign.FeignException;
import org.software.code.client.AssetsClient;
import org.software.code.common.except.PaymentContractException;
import org.software.code.common.result.Result;
import org.software.code.entity.PaymentRequest;
import org.software.code.entity.ReceiptTransaction;
import org.software.code.vo.FundsMutationVo;
import org.software.code.vo.PaymentConfirmVo;
import org.springframework.http.HttpStatus;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;

@Service
public class PaymentRequestRecoveryService {
    private final PaymentRequestStore store;
    private final AssetsClient assets;
    private final ObjectMapper json;
    @Value("${payment.idempotency.retry-after-seconds:1}")
    private int retryAfterSeconds;

    public PaymentRequestRecoveryService(PaymentRequestStore store, AssetsClient assets, ObjectMapper json) {
        this.store = store;
        this.assets = assets;
        this.json = json;
    }

    public V2PaymentService.Outcome recover(PaymentRequest request) {
        return recover(request, null);
    }

    public V2PaymentService.Outcome recoverLeased(PaymentRequest request, String leaseOwner) {
        request.setLeaseOwner(leaseOwner);
        return recover(request, leaseOwner);
    }

    private V2PaymentService.Outcome recover(PaymentRequest request, String leaseOwner) {
        if (request == null || !("PROCESSING".equals(request.getState()) || "UNKNOWN".equals(request.getState()))) {
            return null;
        }
        try {
            FundsMutationVo mutation = assets.findFundsMutation(
                    request.getPayerId(), request.getOperationType(), request.getIdempotencyKey());
            return complete(request, mutation, true, leaseOwner);
        } catch (FeignException.NotFound notFound) {
            return null;
        } catch (FeignException exception) {
            if ("UNKNOWN".equals(request.getState())) {
                throw new PaymentContractException(HttpStatus.SERVICE_UNAVAILABLE, 50302,
                        "FUNDS_MUTATION_OUTCOME_UNKNOWN", retryAfterSeconds);
            }
            return null;
        }
    }

    public V2PaymentService.Outcome complete(PaymentRequest payment, FundsMutationVo mutation, boolean replayed) {
        return complete(payment, mutation, replayed, null);
    }

    private V2PaymentService.Outcome complete(PaymentRequest payment, FundsMutationVo mutation, boolean replayed, String leaseOwner) {
        if ("INSUFFICIENT_FUNDS".equals(mutation.getOutcome())) {
            Result<PaymentConfirmVo> rejected = Result.instance(50004, "INSUFFICIENT_BALANCE", null);
            payment.setPaymentResultJson(writeResult(rejected));
            payment.setFundsMutationId(mutation.getFundsMutationId());
            payment.setState("REJECTED");
            payment.setUpdatedAt(LocalDateTime.now());
            complete(payment, null, leaseOwner);
            return new V2PaymentService.Outcome(rejected, replayed, HttpStatus.UNPROCESSABLE_ENTITY);
        }
        if (!"SUCCEEDED".equals(mutation.getOutcome())) {
            throw new IllegalStateException("Funds Mutation has no terminal result");
        }
        LocalDateTime completed = mutation.getCompletedAt();
        PaymentConfirmVo body = PaymentConfirmVo.builder()
                .transactionId(mutation.getAssetLedgerEntryNumber())
                .balanceAfter(mutation.getResultingBalance().toPlainString())
                .amount(payment.getAmount().toPlainString())
                .type(payment.getType()).bizCategory(payment.getBizCategory())
                .targetId(payment.getTargetId()).targetName(payment.getTargetName())
                .targetType(payment.getTargetType())
                .completeTime(completed.format(DateTimeFormatter.ISO_DATE_TIME)).build();
        Result<PaymentConfirmVo> result = Result.success("支付成功", body);
        ReceiptTransaction receipt = ReceiptTransaction.builder()
                .transactionId(mutation.getAssetLedgerEntryNumber()).payerId(payment.getPayerId())
                .receiverId(payment.getTargetId()).receiverName(payment.getTargetName())
                .amount(payment.getAmount()).timestamp(completed).createTime(LocalDateTime.now()).build();
        payment.setPaymentResultJson(writeResult(result));
        payment.setFundsMutationId(mutation.getFundsMutationId());
        payment.setState("SUCCEEDED");
        payment.setUpdatedAt(LocalDateTime.now());
        complete(payment, receipt, leaseOwner);
        return new V2PaymentService.Outcome(result, replayed, HttpStatus.OK);
    }

    private void complete(PaymentRequest payment, ReceiptTransaction receipt, String leaseOwner) {
        if (leaseOwner == null) store.complete(payment, receipt); else store.completeLeased(payment, receipt);
    }

    private String writeResult(Result<PaymentConfirmVo> result) {
        try {
            return json.writeValueAsString(result);
        } catch (Exception exception) {
            throw new IllegalStateException("Could not store Payment Result", exception);
        }
    }
}
