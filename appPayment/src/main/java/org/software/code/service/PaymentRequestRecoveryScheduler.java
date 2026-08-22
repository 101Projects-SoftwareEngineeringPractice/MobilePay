package org.software.code.service;

import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.EnableScheduling;
import org.springframework.scheduling.annotation.Scheduled;

@Configuration
@EnableScheduling
@ConditionalOnProperty(name="payment.recovery.enabled",havingValue="true",matchIfMissing=true)
public class PaymentRequestRecoveryScheduler {
    private final PaymentRequestRecoveryJob job;
    public PaymentRequestRecoveryScheduler(PaymentRequestRecoveryJob job){this.job=job;}
    @Scheduled(fixedDelayString="${payment.recovery.scan-interval-ms:30000}")
    public void recover(){job.runOnce();}
}
