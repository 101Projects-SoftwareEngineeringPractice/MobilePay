# 04 — 完成 v2 请求契约与终态失败语义

**What to build:** 让 v2 客户端获得严格且稳定的幂等请求契约：无效身份、身份冲突和确定性业务失败都有明确响应，且不会产生意外 Funds Mutation。

**Blocked by:** 03 — 贯通 v2 Payment Request 成功路径

**Status:** complete

- [x] 缺失、超长或字符非法的幂等键返回明确的 400 响应，且不创建资金影响。
- [x] 服务端不生成替代键，也不把无效 v2 请求降级到 v1 行为。
- [x] 相同作用域身份但金额、目标、目标类型或业务类别不同的请求返回 `409 IDEMPOTENCY_KEY_REUSED`。
- [x] fingerprint 冲突不会改变原 Payment Request、余额、Payment Result 或 Asset Ledger Entry。
- [x] 余额不足等确定性业务失败保存为终态 Payment Result，并在重放时返回相同结果。
- [x] 已知发生在 Funds Mutation 之前的技术失败允许使用同一身份安全重试。
- [x] 不同付款方可以使用相同原始键而互不冲突，且无法读取对方的 Payment Result。
- [x] 契约测试覆盖所有稳定 HTTP 状态、业务错误码和 Result 响应 envelope。

## Comments

- 2026-08-22: 新增稳定的 key required/invalid、key reused、in-progress 和 insufficient balance 状态码与 Result envelope。
- 2026-08-22: 真实 MySQL 契约验收覆盖 fingerprint 字段冲突、确定性拒绝重放、付款方作用域及扣款前依赖失败后的同 key 重试。
- 2026-08-22: 双轴审查后修正所有 existing 状态先校验 fingerprint，并补齐 `PROCESSING` envelope、invalid key 无资金影响及稳定的 `503 TECHNICAL_FAILURE_RETRYABLE`。
