# 01 — 建立 MySQL 验收接缝并锁定 v1 行为

**What to build:** 建立可重复运行的跨 payment、appassets 与真实 MySQL 的集成测试接缝，并用外部可见行为固定现有 v1 支付基线，让后续幂等改造能够持续证明没有破坏旧客户端。

**Blocked by:** None — can start immediately

**Status:** complete

## Comments

- Added `acceptance/payment-v1/run.sh`, which starts isolated MySQL 8 and Redis containers, the real `appassets` and `payment` applications, and a narrow HTTP stub for the out-of-scope user nickname boundary.
- The externally observed v1 baseline is HTTP 200 with a successful Result envelope, balance `100.00 -> 75.00`, one Asset Ledger Entry (`transfer_record`), and one payment `receipt_transaction`.
- Verified the fixture twice consecutively; each run allocates unique containers, random ports, fresh schemas, and removes processes and containers on exit.
- Verified the Maven test lifecycle for `appassets` and `payment` with `mvn -pl appassets,payment -am test`.

- [x] 测试能够启动真实 payment 与 appassets 应用边界并连接 MySQL，而不是用内存数据库替代事务语义。
- [x] 测试夹具能够隔离数据、创建付款用户与余额，并读取支付结果、余额和资产流水用于行为断言。
- [x] 基线测试覆盖一次现有 v1 支付的 HTTP 响应、余额变化和当前流水行为。
- [x] 基线测试可稳定重复运行，并为后续并发测试提供可复用的同步与数据清理能力。
- [x] 测试只断言外部响应和持久结果，不绑定私有方法调用或 Mapper 调用次数。
