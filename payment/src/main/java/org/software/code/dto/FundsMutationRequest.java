package org.software.code.dto;
import lombok.Builder;
import lombok.Data;
import java.math.BigDecimal;
@Data @Builder
public class FundsMutationRequest {
    private Long payerId; private String operationType; private String idempotencyKey; private BigDecimal amount;
    private Long targetId; private Integer targetType; private String targetName; private Integer bizCategory;
    private String payerName; private String description;
}
