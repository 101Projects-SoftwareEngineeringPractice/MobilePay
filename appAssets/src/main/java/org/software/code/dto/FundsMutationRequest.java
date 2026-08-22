package org.software.code.dto;

import lombok.Data;
import javax.validation.constraints.*;
import java.math.BigDecimal;

@Data
public class FundsMutationRequest {
    @NotNull private Long payerId;
    @NotBlank @Pattern(regexp = "^SCAN_PAYMENT_DEBIT$") private String operationType;
    @NotBlank @Size(max = 128) @Pattern(regexp = "^[A-Za-z0-9._~-]+$") private String idempotencyKey;
    @NotNull @DecimalMin("0.01") private BigDecimal amount;
    @NotNull private Long targetId;
    @NotNull private Integer targetType;
    @NotBlank @Size(max = 100) private String targetName;
    @NotNull private Integer bizCategory;
    @Size(max = 100) private String payerName;
    @Size(max = 255) private String description;
}
