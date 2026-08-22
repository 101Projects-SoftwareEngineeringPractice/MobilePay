package org.software.code.vo;

import lombok.AllArgsConstructor;
import lombok.Data;
import java.math.BigDecimal;
import java.time.LocalDateTime;

@Data
@AllArgsConstructor
public class FundsMutationVo {
    private String fundsMutationId;
    private String outcome;
    private BigDecimal resultingBalance;
    private Long assetLedgerEntryId;
    private String assetLedgerEntryNumber;
    private LocalDateTime completedAt;
    private boolean replayed;
}
