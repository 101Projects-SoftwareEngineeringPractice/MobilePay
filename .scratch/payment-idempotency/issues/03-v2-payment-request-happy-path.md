# 03 — 贯通 v2 Payment Request 成功路径

**What to build:** 交付新的 v2 扫码支付入口，使客户端提供的稳定身份贯穿 Payment Request 与 Funds Mutation；一次成功请求产生一个可重放 Payment Result，并且旧支付入口保持原行为。

**Blocked by:** 02 — 交付可独立调用的幂等 Funds Mutation

**Status:** complete

- [x] 新的 v2 支付入口要求 `Idempotency-Key`，且只支持已确认范围内的付款方扫码扣款。
- [x] Payment Request 持久保存作用域身份、请求 fingerprint、恢复所需请求数据、处理状态和关联的 Funds Mutation。
- [x] 首次成功请求调用资产服务的幂等扣款能力，并保存完整 Payment Result。
- [x] 相同请求串行重放不再调用新的资金操作，并返回首次生成的交易标识、时间、余额和业务响应。
- [x] 重放可通过响应元数据识别，但 Payment Result body 与首次响应保持一致。
- [x] payment 不为 v2 额外创建第二条资产流水；成功请求对应一条 Asset Ledger Entry。
- [x] 提供独立增量 SQL migration，并同步完整 schema 中对应的支付结构。
- [x] HTTP 集成测试贯通 payment、appassets 与 MySQL，并证明 v1 基线行为未改变。

## Comments

- 2026-08-22: 新增 `POST /payment/v2/confirm`、持久化 `payment_request` 和稳定 Payment Result 重放。
- 2026-08-22: 真实 MySQL 验收证明首次请求与串行重放 body 一致，仅产生一次扣款、一条资产账本和一条支付结果。
- 2026-08-22: 代码审查后补充 fingerprint 重放校验、仅支出约束、恢复所需 type 字段、完整 schema 同步及脚本内 v1 回归。
