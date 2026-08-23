# 09 — 验证网关与发布迁移路径

**What to build:** 将完整 v2 幂等能力整理为可安全发布的版本，自动验证外部路由和请求头透传，校验数据库变更与回归结果，并给出可执行的分阶段发布与 v1 下线检查清单。

**Blocked by:** 08 — 补齐幂等运行可观测性与敏感信息保护

**Status:** complete

- [x] 自动化测试证明外部 `POST /payment/v2/confirm` 能正确到达 v2 Controller，且网关完整透传 `Idempotency-Key`。
- [x] 若测试暴露现有 prefix stripping 配置阻断 v2，只做使 v2 可达的最小修复，不扩展为无关路由重构。
- [x] 增量 SQL migration 可独立审查并与完整 schema 中的最终结构一致。
- [x] 全量验收覆盖成功、串行重放、并发重放、fingerprint 冲突、确定性失败、向前恢复、租约竞争和唯一 Asset Ledger Entry。
- [x] v1 回归测试保持通过，证明发布 v2 不强制旧客户端升级。
- [x] 发布清单明确 schema、兼容资产能力、payment v2/恢复任务、新客户端的部署顺序与回滚边界。
- [x] v1 下线清单要求最低客户端版本治理就绪，且监控显示连续 30 天无有效 v1 流量。
- [x] 最终验证确认本次没有扩大到充值、提现、交通扣费、双边转账、v1 幂等或迁移框架引入。

## Comments

- 2026-08-23: Added effective gateway-route coverage, removed only the blocking payment `StripPrefix`, verified migrations against the complete schema in MySQL 8, added the complete release-readiness matrix, and documented ordered deployment, rollback boundaries, and v1 retirement gates.
