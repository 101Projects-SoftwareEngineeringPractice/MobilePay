package org.software.code.observability;

import io.micrometer.core.instrument.MeterRegistry;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.LongAdder;

@Component
public class IdempotencyObservability {
    private static final Logger LOG = LoggerFactory.getLogger(IdempotencyObservability.class);
    private static final Set<String> VERSIONS = set("v1", "v2");
    private static final Set<String> EVENTS = set("first", "replay", "conflict", "in_progress", "invalid");
    private static final Set<String> OUTCOMES = set("succeeded", "rejected", "key_reused", "processing", "invalid", "technical_failure", "unknown");
    private final MeterRegistry metrics;
    private final Map<PaymentKey, LongAdder> paymentCounts = new ConcurrentHashMap<>();
    private final AtomicInteger stuck = new AtomicInteger();
    private final LongAdder recoveryRuns = new LongAdder();
    private final LongAdder recoveryClaims = new LongAdder();
    private final LongAdder recoverySucceeded = new LongAdder();
    private final LongAdder recoveryFailed = new LongAdder();

    public IdempotencyObservability(MeterRegistry metrics) { this.metrics = metrics; }

    public String correlationDigest(String key) {
        if (key == null) return "none";
        try {
            byte[] digest = MessageDigest.getInstance("SHA-256").digest(key.getBytes(StandardCharsets.UTF_8));
            StringBuilder value = new StringBuilder(16);
            for (int i = 0; i < 8; i++) value.append(String.format("%02x", digest[i] & 0xff));
            return value.toString();
        } catch (Exception exception) { throw new IllegalStateException(exception); }
    }

    public void payment(String version, String event, String outcome, String correlation, long durationMillis) {
        require(VERSIONS, version, "version"); require(EVENTS, event, "event"); require(OUTCOMES, outcome, "outcome");
        PaymentKey key = new PaymentKey(version, event, outcome);
        paymentCounts.computeIfAbsent(key, ignored -> new LongAdder()).increment();
        metrics.counter("mobilepay.payment.requests", "version", version, "event", event, "outcome", outcome).increment();
        metrics.timer("mobilepay.payment.processing", "version", version, "event", event, "outcome", outcome)
                .record(Math.max(0, durationMillis), TimeUnit.MILLISECONDS);
        LOG.info("idempotency_payment version={} event={} outcome={} correlation={}", version, event, outcome, correlation);
    }

    public void recovery(int stuckCount, int scanned, int acquired, int recovered, int failed, long durationMillis) {
        stuck.set(stuckCount);
        recoveryRuns.increment(); recoveryClaims.add(acquired); recoverySucceeded.add(recovered); recoveryFailed.add(failed);
        metrics.gauge("mobilepay.payment.recovery.stuck", stuck);
        metrics.counter("mobilepay.payment.recovery.claims", "result", "acquired").increment(acquired);
        metrics.counter("mobilepay.payment.recovery.claims", "result", "contended").increment(Math.max(0, scanned - acquired));
        metrics.counter("mobilepay.payment.recovery.results", "outcome", "succeeded").increment(recovered);
        metrics.counter("mobilepay.payment.recovery.results", "outcome", "failed").increment(failed);
        metrics.timer("mobilepay.payment.recovery.processing").record(Math.max(0, durationMillis), TimeUnit.MILLISECONDS);
        LOG.info("idempotency_recovery scanned={} acquired={} recovered={} failed={}", scanned, acquired, recovered, failed);
    }

    public Map<String, Object> snapshot() {
        List<Map<String, Object>> payments = new ArrayList<>();
        for (Map.Entry<PaymentKey, LongAdder> entry : paymentCounts.entrySet()) {
            Map<String, Object> item = new LinkedHashMap<>();
            item.put("version", entry.getKey().version); item.put("event", entry.getKey().event);
            item.put("outcome", entry.getKey().outcome); item.put("count", entry.getValue().longValue());
            payments.add(item);
        }
        payments.sort(Comparator.comparing(Object::toString));
        Map<String,Object> recovery=new LinkedHashMap<>();
        recovery.put("runs",recoveryRuns.longValue()); recovery.put("claimed",recoveryClaims.longValue());
        recovery.put("succeeded",recoverySucceeded.longValue()); recovery.put("failed",recoveryFailed.longValue()); recovery.put("stuck",stuck.get());
        Map<String, Object> result = new LinkedHashMap<>(); result.put("payments", payments); result.put("recovery",recovery);
        return result;
    }

    private static void require(Set<String> allowed, String value, String name) {
        if (!allowed.contains(value)) throw new IllegalArgumentException("Unsupported metric " + name);
    }
    private static Set<String> set(String... values) { return Collections.unmodifiableSet(new HashSet<>(Arrays.asList(values))); }
    private static final class PaymentKey {
        private final String version, event, outcome;
        private PaymentKey(String version, String event, String outcome) { this.version=version;this.event=event;this.outcome=outcome; }
        @Override public boolean equals(Object other) { if(!(other instanceof PaymentKey))return false;PaymentKey value=(PaymentKey)other;return version.equals(value.version)&&event.equals(value.event)&&outcome.equals(value.outcome); }
        @Override public int hashCode() { return Objects.hash(version,event,outcome); }
        @Override public String toString(){return version+event+outcome;}
    }
}
