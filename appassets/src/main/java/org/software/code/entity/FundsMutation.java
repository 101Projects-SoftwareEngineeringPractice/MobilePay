package org.software.code.entity;

import lombok.Data;
import java.math.BigDecimal;
import java.time.LocalDateTime;

@Data
public class FundsMutation {
    private String id;
    private Long payerId;
    private String operationType;
    private String idempotencyKey;
    private String requestFingerprint;
    private String outcome;
    private BigDecimal amount;
    private BigDecimal resultingBalance;
    private Long assetLedgerEntryId;
    private String assetLedgerEntryNumber;
    private LocalDateTime completedAt;
    private LocalDateTime createdAt;
    private LocalDateTime updatedAt;
}
