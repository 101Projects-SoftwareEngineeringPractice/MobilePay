package org.software.code.mapper;
import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import org.apache.ibatis.annotations.Mapper;
import org.software.code.entity.PaymentRequest;
import org.apache.ibatis.annotations.Insert;
import org.apache.ibatis.annotations.Select;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Update;
import org.software.code.entity.ReceiptTransaction;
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
}
