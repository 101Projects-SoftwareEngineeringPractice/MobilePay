package org.software.code.entity;
import com.baomidou.mybatisplus.annotation.TableId;
import com.baomidou.mybatisplus.annotation.TableName;
import lombok.Data;
import java.math.BigDecimal;
import java.time.LocalDateTime;
@Data @TableName("payment_request")
public class PaymentRequest {
    @TableId private String id;
    private Long payerId; private String operationType; private String idempotencyKey; private String requestFingerprint;
    private Long targetId; private String targetName; private Integer targetType; private BigDecimal amount; private Integer type;
    private Integer bizCategory; private String state; private String fundsMutationId; private String paymentResultJson;
    private String leaseOwner; private LocalDateTime leaseExpiresAt;
    private LocalDateTime createdAt; private LocalDateTime updatedAt;
}
