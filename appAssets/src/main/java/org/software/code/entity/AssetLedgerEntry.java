package org.software.code.entity;

import lombok.Data;
import java.math.BigDecimal;
import java.time.LocalDateTime;

@Data
public class AssetLedgerEntry {
    private Long id;
    private String transferNumber;
    private Long userId;
    private String userName;
    private Integer type;
    private Long targetId;
    private Integer targetType;
    private String targetName;
    private Integer bizCategory;
    private BigDecimal amount;
    private LocalDateTime completeTime;
    private String remark;
}
