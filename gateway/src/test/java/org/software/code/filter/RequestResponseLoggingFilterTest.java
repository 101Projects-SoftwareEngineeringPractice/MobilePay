package org.software.code.filter;

import org.junit.Test;
import org.springframework.http.HttpHeaders;
import java.net.URI;
import java.util.Map;

import static org.junit.Assert.*;

public class RequestResponseLoggingFilterTest {
    @Test
    public void redactsCredentialsAndRawKeysBeforeLogging() {
        HttpHeaders headers = new HttpHeaders();
        headers.add("Authorization", "Bearer gateway-secret-token");
        headers.add("Idempotency-Key", "gateway-raw-key");
        headers.add("Content-Type", "application/json");

        Map<String,String> sanitized = RequestResponseLoggingFilter.sanitizeHeaders(headers);
        String uri = RequestResponseLoggingFilter.sanitizeUri(
                URI.create("http://localhost/assets/funds-mutations?idempotencyKey=gateway-raw-key&operationType=SCAN"));

        assertEquals("[REDACTED]", sanitized.get("Authorization"));
        assertEquals("[REDACTED]", sanitized.get("Idempotency-Key"));
        assertEquals("application/json", sanitized.get("Content-Type"));
        assertFalse(sanitized.toString().contains("gateway-secret-token"));
        assertFalse(sanitized.toString().contains("gateway-raw-key"));
        assertFalse(uri.contains("gateway-raw-key"));
        assertTrue(uri.contains("idempotencyKey=%5BREDACTED%5D"));
    }
}
