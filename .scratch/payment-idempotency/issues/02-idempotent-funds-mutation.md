# 02 — 交付可独立调用的幂等 Funds Mutation

**What to build:** 让资产服务能够以稳定请求身份执行一个可独立验证的 Funds Mutation，在同一 MySQL 事务内原子扣减付款方余额并创建唯一 Asset Ledger Entry，且重放不会再次产生资金影响。

**Blocked by:** 01 — 建立 MySQL 验收接缝并锁定 v1 行为

**Status:** complete

- [x] 资产服务提供向后兼容的幂等扣款接口，并按付款方、操作类型和幂等键确定请求身份。
- [x] 请求 fingerprint 覆盖会改变扣款含义的字段；同身份不同 fingerprint 在任何资金影响前被拒绝。
- [x] Funds Mutation 的认领、余额充足判断、原子扣款和唯一 Asset Ledger Entry 在一个 MySQL 事务中提交或回滚。
- [x] 相同请求串行和并发执行时，余额最多扣减一次且只存在一条 Asset Ledger Entry。
- [x] 余额不足成为持久、可重放的确定性结果，不产生余额变化或 Asset Ledger Entry。
- [x] 重放返回首次操作的稳定标识、结果余额和终态结果。
- [x] 提供独立增量 SQL migration，并同步完整 schema 中对应的资产结构。
- [x] 真实 MySQL 集成测试覆盖成功、重放、fingerprint 冲突、余额不足、事务回滚和并发竞争。

## Comments

- 2026-08-22: 新增 `POST /assets/funds-mutations`，以 `(payer_id, operation_type, idempotency_key)` 唯一约束作为并发最终仲裁；fingerprint 由资产服务计算。
- 2026-08-22: MySQL 8.0.37 验收通过成功、串行/并发重放、冲突、余额不足和事务回滚；旧 v1 支付回归通过。
- 2026-08-22: Maven 全量 reactor `mvn test` 通过。
