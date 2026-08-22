# 05 — 保护并发 Payment Request

**What to build:** 当相同 Payment Request 同时到达多个 payment 实例时，只允许一个请求推进资金操作；其余请求获得首次 Payment Result 或明确的处理中响应。

**Blocked by:** 03 — 贯通 v2 Payment Request 成功路径

**Status:** complete

- [x] 数据库唯一性和条件状态转换是并发所有权的最终依据，进程锁或 Redis 不承担正确性责任。
- [x] 相同请求并发到达时，只有一个执行 Funds Mutation，余额最多扣减一次且只有一条 Asset Ledger Entry。
- [x] 重复请求在可配置的短等待窗口内观察到终态时，返回首次 Payment Result。
- [x] 等待超时但首个请求仍在处理时，返回 `409 IDEMPOTENCY_IN_PROGRESS` 和配置化 `Retry-After`。
- [x] 请求处理中响应不会把 Payment Request 标记为失败，也不会触发第二次资金操作。
- [x] 并发集成测试同步请求起点并重复运行，证明响应集合、余额和持久记录满足上述不变量。

## Comments

- 2026-08-22: Payment Request ownership 由独立短事务中的 MySQL `INSERT IGNORE` 与唯一键决定；owner 之外的请求只等待或重放。
- 2026-08-22: 并发验收扩展为连续 3 轮、每轮 8 路同步 HTTP，并断言所有成功响应与持久 Payment Result 一致，以及最终仅一条终态 Payment Request、Funds Mutation、Asset Ledger Entry 和 Payment Result。
- 2026-08-22: 断连后的不确定资产结果与向前恢复由 Ticket 06 的故障注入验收覆盖，本票仅建立并发所有权和处理中响应。
