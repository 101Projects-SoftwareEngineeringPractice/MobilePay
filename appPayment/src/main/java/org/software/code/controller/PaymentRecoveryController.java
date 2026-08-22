package org.software.code.controller;

import org.software.code.service.PaymentRequestRecoveryJob;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/internal/payment-recovery")
@ConditionalOnProperty(name="payment.recovery.manual-enabled",havingValue="true")
public class PaymentRecoveryController {
    private final PaymentRequestRecoveryJob job;
    public PaymentRecoveryController(PaymentRequestRecoveryJob job){this.job=job;}
    @PostMapping("/run-once")
    public PaymentRequestRecoveryJob.RunResult runOnce(){return job.runOnce();}
}
