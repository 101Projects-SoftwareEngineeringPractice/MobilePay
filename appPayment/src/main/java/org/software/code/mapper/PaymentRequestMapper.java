package org.software.code.mapper;
import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import org.apache.ibatis.annotations.Mapper;
import org.software.code.entity.PaymentRequest;
import org.apache.ibatis.annotations.Insert;
import org.apache.ibatis.annotations.Select;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Update;
import org.software.code.entity.ReceiptTransaction;
import java.util.List;
@Mapper
public interface PaymentRequestMapper extends BaseMapper<PaymentRequest> {
    @Insert("INSERT IGNORE INTO payment_request(id,payer_id,operation_type,idempotency_key,request_fingerprint,target_id,target_name,target_type,amount,type,biz_category,state,created_at,updated_at) " +
            "VALUES(#{id},#{payerId},#{operationType},#{idempotencyKey},#{requestFingerprint},#{targetId},#{targetName},#{targetType},#{amount},#{type},#{bizCategory},#{state},#{createdAt},#{updatedAt})")
    int claim(PaymentRequest request);

    @Select("SELECT * FROM payment_request WHERE payer_id=#{payerId} AND operation_type=#{operationType} AND idempotency_key=#{key}")
    PaymentRequest findByIdentity(@Param("payerId") Long payerId,@Param("operationType") String operationType,@Param("key") String key);

    @Update("UPDATE payment_request SET state='UNKNOWN', updated_at=CURRENT_TIMESTAMP WHERE id=#{id} AND state='PROCESSING'")
    int markUnknown(@Param("id") String id);

    @Insert("INSERT IGNORE INTO receipt_transaction(transaction_id,payer_id,receiver_id,receiver_name,amount,receipt_code_id,`timestamp`,create_time) VALUES(#{transactionId},#{payerId},#{receiverId},#{receiverName},#{amount},#{receiptCodeId},#{timestamp},#{createTime})")
    int insertReceiptIgnore(ReceiptTransaction receipt);

    @Select("SELECT id FROM payment_request WHERE state IN ('PROCESSING','UNKNOWN') AND updated_at<=DATE_SUB(CURRENT_TIMESTAMP(6),INTERVAL #{stuckMicros} MICROSECOND) AND (lease_expires_at IS NULL OR lease_expires_at<=CURRENT_TIMESTAMP(6)) ORDER BY updated_at,id LIMIT #{limit}")
    List<String> findRecoverableIds(@Param("stuckMicros") long stuckMicros,@Param("limit") int limit);

    @Select("SELECT COUNT(*) FROM payment_request WHERE state IN ('PROCESSING','UNKNOWN') AND updated_at<=DATE_SUB(CURRENT_TIMESTAMP(6),INTERVAL #{stuckMicros} MICROSECOND)")
    int countStuck(@Param("stuckMicros") long stuckMicros);

    @Update("UPDATE payment_request SET lease_owner=#{owner},lease_expires_at=DATE_ADD(CURRENT_TIMESTAMP(6),INTERVAL #{leaseMicros} MICROSECOND) WHERE id=#{id} AND state IN ('PROCESSING','UNKNOWN') AND updated_at<=DATE_SUB(CURRENT_TIMESTAMP(6),INTERVAL #{stuckMicros} MICROSECOND) AND (lease_expires_at IS NULL OR lease_expires_at<=CURRENT_TIMESTAMP(6))")
    int acquireLease(@Param("id") String id,@Param("owner") String owner,@Param("stuckMicros") long stuckMicros,@Param("leaseMicros") long leaseMicros);

    @Update("UPDATE payment_request SET state=#{state},funds_mutation_id=#{fundsMutationId},payment_result_json=#{paymentResultJson},updated_at=#{updatedAt},lease_owner=NULL,lease_expires_at=NULL WHERE id=#{id} AND state IN ('PROCESSING','UNKNOWN') AND lease_owner=#{leaseOwner} AND lease_expires_at>CURRENT_TIMESTAMP(6)")
    int completeIfLeaseHeld(PaymentRequest request);
}
