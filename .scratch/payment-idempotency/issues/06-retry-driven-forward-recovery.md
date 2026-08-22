# 06 — 通过客户端重试向前恢复支付

**What to build:** 当 Funds Mutation 已成功但 payment 未能完成凭证或响应时，让相同 Payment Request 的客户端重试查询既有资产结果并向前补齐唯一 Payment Result，而不是再次扣款或退款。

**Blocked by:** 03 — 贯通 v2 Payment Request 成功路径

**Status:** complete

- [x] payment 能区分已知的扣款前失败与资产结果未知的中断状态。
- [x] 资产结果未知时，payment 使用原请求身份查询 Funds Mutation，绝不因调用超时直接重做扣款。
- [x] 已存在成功 Funds Mutation 时，重试从原结果补齐支付凭证和 Payment Result。
- [x] 恢复后的响应保留首次资产操作的稳定交易标识、时间与结果余额。
- [x] 多次恢复重试仍只产生一个 Payment Result 和一个 Asset Ledger Entry。
- [x] 恢复过程不自动退款；未完成步骤失败时保留可继续恢复的状态。
- [x] 故障注入集成测试覆盖资产提交后响应丢失、payment 持久化失败和客户端断连。

## Comments

- 2026-08-22: Funds Mutation 新增按原作用域身份查询的只读接口；payment 在资产响应不确定时持久化 `UNKNOWN`，重试仅查询既有结果并向前完成。
- 2026-08-22: Payment Result 与凭证从持久化 Payment Request 和首次 Funds Mutation 结果重建；凭证写入具备唯一且可重试的 insert-ignore 语义。
- 2026-08-22: 真实 MySQL 故障注入覆盖资产提交后响应丢失、payment 凭证事务失败和客户端断连，均保持单次扣款与单条 Asset Ledger Entry。
