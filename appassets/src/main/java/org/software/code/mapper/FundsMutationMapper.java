package org.software.code.mapper;

import org.apache.ibatis.annotations.*;
import org.software.code.entity.AssetLedgerEntry;
import org.software.code.entity.FundsMutation;
import java.math.BigDecimal;

@Mapper
public interface FundsMutationMapper {
    @Insert("INSERT IGNORE INTO funds_mutation (id, payer_id, operation_type, idempotency_key, request_fingerprint, outcome, amount) VALUES (#{id}, #{payerId}, #{operationType}, #{idempotencyKey}, #{requestFingerprint}, 'PROCESSING', #{amount})")
    int claim(FundsMutation mutation);

    @Select("SELECT id, payer_id, operation_type, idempotency_key, request_fingerprint, outcome, amount, resulting_balance, asset_ledger_entry_id, asset_ledger_entry_number, completed_at, created_at, updated_at FROM funds_mutation WHERE payer_id = #{payerId} AND operation_type = #{operationType} AND idempotency_key = #{idempotencyKey} FOR UPDATE")
    FundsMutation lockByIdentity(@Param("payerId") Long payerId, @Param("operationType") String operationType, @Param("idempotencyKey") String idempotencyKey);

    @Select("SELECT id, payer_id, operation_type, idempotency_key, request_fingerprint, outcome, amount, resulting_balance, asset_ledger_entry_id, asset_ledger_entry_number, completed_at, created_at, updated_at FROM funds_mutation WHERE payer_id = #{payerId} AND operation_type = #{operationType} AND idempotency_key = #{idempotencyKey}")
    FundsMutation findByIdentity(@Param("payerId") Long payerId, @Param("operationType") String operationType, @Param("idempotencyKey") String idempotencyKey);

    @Update("UPDATE user_balance SET balance = balance - #{amount}, update_time = CURRENT_TIMESTAMP WHERE user_id = #{payerId} AND balance >= #{amount}")
    int deductIfSufficient(@Param("payerId") Long payerId, @Param("amount") BigDecimal amount);

    @Select("SELECT balance FROM user_balance WHERE user_id = #{payerId}")
    BigDecimal findBalance(@Param("payerId") Long payerId);

    int insertAssetLedgerEntry(AssetLedgerEntry entry);

    @Update("UPDATE funds_mutation SET outcome = 'SUCCEEDED', resulting_balance = #{balance}, asset_ledger_entry_id = #{ledger.id}, asset_ledger_entry_number = #{ledger.transferNumber}, completed_at = CURRENT_TIMESTAMP, updated_at = CURRENT_TIMESTAMP WHERE id = #{id}")
    int completeSuccess(@Param("id") String id, @Param("balance") BigDecimal balance, @Param("ledger") AssetLedgerEntry ledger);

    @Update("UPDATE funds_mutation SET outcome = 'INSUFFICIENT_FUNDS', resulting_balance = #{balance}, completed_at = CURRENT_TIMESTAMP, updated_at = CURRENT_TIMESTAMP WHERE id = #{id}")
    int completeInsufficient(@Param("id") String id, @Param("balance") BigDecimal balance);
}
