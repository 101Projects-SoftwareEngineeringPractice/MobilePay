package org.software.code.observability;

import io.micrometer.core.instrument.MeterRegistry;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.concurrent.TimeUnit;

@Component
public class IdempotencyObservability {
    private static final Logger LOG=LoggerFactory.getLogger(IdempotencyObservability.class);
    private final MeterRegistry metrics;
    public IdempotencyObservability(MeterRegistry metrics){this.metrics=metrics;}
    public String correlationDigest(String key){
        try{byte[] digest=MessageDigest.getInstance("SHA-256").digest(key.getBytes(StandardCharsets.UTF_8));StringBuilder out=new StringBuilder(16);for(int i=0;i<8;i++)out.append(String.format("%02x",digest[i]&0xff));return out.toString();}
        catch(Exception exception){throw new IllegalStateException(exception);}
    }
    public void fundsMutation(String event,String outcome,String correlation,long durationMillis){
        metrics.counter("mobilepay.assets.funds_mutations","event",event,"outcome",outcome).increment();
        metrics.timer("mobilepay.assets.funds_mutation.processing","event",event,"outcome",outcome).record(Math.max(0,durationMillis), TimeUnit.MILLISECONDS);
        LOG.info("idempotency_funds_mutation event={} outcome={} correlation={}",event,outcome,correlation);
    }
    public void lookup(String outcome,String correlation){LOG.info("idempotency_funds_mutation_lookup outcome={} correlation={}",outcome,correlation);}
}
