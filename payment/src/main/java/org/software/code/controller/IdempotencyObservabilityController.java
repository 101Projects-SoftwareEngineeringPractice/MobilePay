package org.software.code.controller;

import org.software.code.observability.IdempotencyObservability;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;
import java.util.Map;

@RestController
@ConditionalOnProperty(name="payment.observability.snapshot-enabled",havingValue="true")
public class IdempotencyObservabilityController {
    private final IdempotencyObservability observability;
    public IdempotencyObservabilityController(IdempotencyObservability observability){this.observability=observability;}
    @GetMapping("/internal/idempotency-observability")
    public Map<String,Object> snapshot(){return observability.snapshot();}
}
