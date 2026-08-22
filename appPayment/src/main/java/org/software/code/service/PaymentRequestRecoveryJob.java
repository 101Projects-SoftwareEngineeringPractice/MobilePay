package org.software.code.service;

import lombok.AllArgsConstructor;
import lombok.Data;
import org.software.code.entity.PaymentRequest;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import java.util.List;
import java.util.UUID;

@Service
public class PaymentRequestRecoveryJob {
    private final PaymentRequestStore store;
    private final PaymentRequestRecoveryService recovery;
    @Value("${payment.recovery.stuck-after-ms:60000}") private long stuckAfterMillis;
    @Value("${payment.recovery.lease-ms:30000}") private long leaseMillis;
    @Value("${payment.recovery.batch-size:50}") private int batchSize;

    public PaymentRequestRecoveryJob(PaymentRequestStore store, PaymentRequestRecoveryService recovery) {
        this.store = store;
        this.recovery = recovery;
    }

    public RunResult runOnce() {
        String owner = UUID.randomUUID().toString();
        List<String> candidates = store.findRecoverableIds(stuckAfterMillis, batchSize);
        int acquired = 0, recovered = 0, failed = 0;
        for (String id : candidates) {
            if (!store.acquireLease(id, owner, stuckAfterMillis, leaseMillis)) continue;
            acquired++;
            try {
                PaymentRequest request = store.findById(id);
                if (recovery.recoverLeased(request, owner) == null) failed++; else recovered++;
            } catch (RuntimeException exception) {
                failed++;
            }
        }
        return new RunResult(candidates.size(), acquired, recovered, failed);
    }

    @Data
    @AllArgsConstructor
    public static class RunResult {
        private int scanned;
        private int acquired;
        private int recovered;
        private int failed;
    }
}
