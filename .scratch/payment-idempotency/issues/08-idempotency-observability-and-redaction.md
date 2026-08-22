# 08 — 补齐幂等运行可观测性与敏感信息保护

**What to build:** 让运营和支持人员能够观察 v2 迁移、重放、冲突、处理中和恢复行为，同时确保日志与指标不会泄露原始幂等键或认证凭证。

**Blocked by:** 04 — 完成 v2 请求契约与终态失败语义；05 — 保护并发 Payment Request；07 — 后台租约恢复孤儿 Payment Request

**Status:** complete

- [x] 指标区分 v1/v2 流量、首次处理、成功重放、fingerprint 冲突、处理中响应和各类终态结果。
- [x] 指标覆盖恢复租约认领、恢复成功/失败、处理时长以及卡住 Payment Request 数量。
- [x] 日志能够使用内部请求 ID 或不可逆键摘要关联 payment 与 appassets 事件。
- [x] 原始 `Idempotency-Key` 和 Authorization 不出现在应用日志、错误详情或指标标签中。
- [x] 指标标签保持有界，不使用用户 ID、交易 ID、原始键或其他高基数字段。
- [x] 可观测性测试验证事件分类与敏感信息脱敏，但不绑定具体监控后端实现。
- [x] v1/v2 使用量能够支持后续判断旧接口是否达到连续 30 天无有效流量的下线条件。

## Comments

- 2026-08-22: Added bounded Micrometer metrics, irreversible correlation digests, recovery telemetry, credential redaction, and backend-neutral acceptance coverage. Verified with the full Maven reactor plus the v2 observability and leased-recovery acceptance suites.
