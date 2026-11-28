# MobilePay - 移动支付系统

## 📋 项目概述

MobilePay 是一个基于 Spring Boot 微服务架构的移动支付演示系统，包含用户管理、资产管理、支付处理和管理后台；仓库还保留了一个可选的 AI 分析服务。

## 🏗️ 系统架构

```
┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐
│   Gateway       │    │   Admin         │    │   AppUser       │
│   (网关服务)     │    │   (管理后台)     │    │   (用户服务)     │
└─────────────────┘    └─────────────────┘    └─────────────────┘
         │                       │                       │
         └───────────────────────┼───────────────────────┘
                                 │
         ┌───────────────────────┼───────────────────────┐
         │                       │                       │
┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐
│   AppAssets     │    │   AppPayment    │    │   AppAi         │
│   (资产管理)     │    │   (支付服务)     │    │   (AI分析)      │
└─────────────────┘    └─────────────────┘    └─────────────────┘
```

## 📦 模块说明

### 🚪 Gateway (网关服务)
- **功能**: 统一入口、路由转发、认证授权、限流熔断
- **技术栈**: Spring Cloud Gateway, JWT, Redis

### 👤 AppUser (用户服务)
- **功能**: 用户注册登录、个人信息管理、实名认证
- **技术栈**: Spring Boot, MyBatis-Plus, MySQL

### 🏢 Admin (管理后台)
- **功能**: 管理员登录、系统配置、数据统计、策略管理
- **技术栈**: Spring Boot, MyBatis-Plus, MySQL

### 💰 AppAssets (资产管理)
- **功能**: 银行卡管理、余额查询、转账记录、账单管理
- **技术栈**: Spring Boot, MyBatis-Plus, MySQL

### 💳 AppPayment (支付服务)
- **功能**: 支付处理、收款码、公交地铁支付、优惠策略
- **技术栈**: Spring Boot, MyBatis-Plus, MySQL

### 🤖 AppAi (AI分析服务，可选)
- **功能**: 智能消费分析、消费建议、异常支出提醒
- **技术栈**: Spring Boot, MyBatis-Plus, OpenAI/DeepSeek API

根目录 `pom.xml` 默认构建 Gateway、AppUser、Admin、AppAssets 和 AppPayment。AppAi 当前未加入根 Maven reactor，需要在 `appAi/` 目录单独构建和启动。各服务端口由本地配置决定；配置模板中的端口仅为占位或开发示例，启动多个服务时请为其分配不同端口。

## 🛠️ 技术栈

### 后端技术
- **框架**: Spring Boot 2.3.4
- **微服务**: Spring Cloud Hoxton.SR8
- **数据库**: MySQL 8.0
- **ORM**: MyBatis-Plus 3.5.10.1
- **缓存**: Redis
- **认证**: JWT
- **API文档**: Swagger/OpenAPI

### 开发工具
- **JDK**: Java 17（当前根构建仍以 Java 8 字节码为目标）
- **构建工具**: Maven 3.8+
- **IDE**: IntelliJ IDEA
- **数据库工具**: Navicat/MySQL Workbench

## 🚀 快速开始

### 环境要求
- JDK 17+
- Maven 3.8+
- MySQL 8.0+
- Redis 6.0+

### 1. 克隆项目
```bash
git clone https://github.com/101Projects-SoftwareEngineeringPractice/MobilePay.git
cd MobilePay
```

### 2. 数据库初始化
```bash
# 创建数据库（在 MySQL 客户端执行）
CREATE DATABASE mobilepay CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;
```

仓库按服务提供初始化脚本。当前模板默认使用 `mobilepay` 数据库；请按部署方式合并执行脚本，或为各服务配置独立数据库：

```bash
mysql -u root -p mobilepay < sql/appUser.sql
mysql -u root -p mobilepay < sql/appAssets.sql
mysql -u root -p mobilepay < sql/appPayment.sql
```

Payment v2 还需要应用 `appAssets/src/main/resources/db/migration/` 和 `appPayment/src/main/resources/db/migration/` 下的增量 SQL。完整上线顺序见 [`docs/releases/payment-v2-idempotency.md`](docs/releases/payment-v2-idempotency.md)。

### 3. 配置文件
复制各模块的配置文件模板：
```bash
cp gateway/src/main/resources/bootstrap.yml.template gateway/src/main/resources/bootstrap.yml
cp appUser/src/main/resources/application.yml.template appUser/src/main/resources/application.yml
cp admin/src/main/resources/application.yml.template admin/src/main/resources/application.yml
cp appAssets/src/main/resources/application.yml.template appAssets/src/main/resources/application.yml
cp appPayment/src/main/resources/application.yml.template appPayment/src/main/resources/application.yml
cp appAi/src/main/resources/application.yml.template appAi/src/main/resources/application.yml
```

### 4. 修改配置
根据你的环境修改各模块的配置文件：
- 数据库连接信息
- Redis连接信息
- Nacos 地址及凭据
- 服务端口
- AI API密钥

### 5. 启动服务

在不同终端中从仓库根目录运行：

```bash
# 启动网关服务
mvn -pl gateway spring-boot:run

# 启动用户服务
mvn -pl appUser spring-boot:run

# 启动管理后台
mvn -pl admin spring-boot:run

# 启动资产管理
mvn -pl appAssets spring-boot:run

# 启动支付服务
mvn -pl appPayment spring-boot:run

# 可选：单独启动 AI 服务（不属于根 Maven reactor）
mvn -f appAi/pom.xml spring-boot:run
```

## 📊 数据库设计

### 核心表结构
- **user**: 用户基本信息
- **user_balance**: 用户余额
- **bank_card**: 银行卡信息
- **transfer_record**: 转账记录
- **receipt_code**: 收款码
- **receipt_transaction**: 收款交易
- **transit_record**: 公交地铁记录
- **admin**: 管理员信息
- **discount_strategy**: 优惠策略

## 🔧 API 接口

### 用户服务 (AppUser)
```http
POST /user/register          # 用户注册
POST /user/login            # 用户登录
GET  /user/profile          # 获取用户信息
PUT  /user/profile/update   # 更新用户信息
```

### 资产管理 (AppAssets)
```http
GET  /assets/summary         # 查询资产概览
POST /assets/topup           # 充值
POST /assets/withdraw        # 提现
GET  /assets/cards           # 银行卡列表
POST /assets/cards           # 添加银行卡
GET  /assets/bills/list      # 账单列表
```

### 支付服务 (AppPayment)
```http
POST /payment/parse-code          # 解析付款码
POST /payment/confirm             # v1 确认支付
POST /payment/v2/confirm          # 带幂等保障的 v2 确认支付
GET  /payment/discount-strategies # 查询优惠策略
GET  /receipt/code                # 获取收款码
POST /transit/entry               # 进站
POST /transit/exit                # 出站并结算
```

调用 Payment v2 时，客户端应为一次用户确认的支付生成并持久化一个 `Idempotency-Key`，网络重试时复用同一个值。详细语义、上线及回滚约束见 [`docs/releases/payment-v2-idempotency.md`](docs/releases/payment-v2-idempotency.md)。

### AI分析服务 (AppAi)
```http
POST /ai/ask                # AI分析请求
GET  /ai/models             # 获取可用模型
GET  /ai/strategies         # 获取可用策略
```

## 🤖 AI 智能分析

### 分析策略
1. **月度消费概览** - 分析用户月度消费情况
2. **消费分析与建议** - 提供个性化消费建议
3. **异常支出提醒** - 识别高频/异常消费

### 支持的AI模型
- **OpenAI** - GPT-3.5/GPT-4
- **DeepSeek** - DeepSeek Chat

### 使用示例
```json
POST /ai/ask
{
  "userId": 123,
  "modelType": "OPENAI",
  "strategyType": "MONTHLY_OVERVIEW",
  "timeRange": "2024-01"
}
```

## 🔐 安全特性

- **JWT认证**: 基于Token的身份验证
- **权限控制**: 基于角色的访问控制
- **数据加密**: 敏感信息加密存储
- **SQL注入防护**: MyBatis-Plus参数化查询
- **XSS防护**: 输入验证和输出编码

## 📈 性能优化

- **Redis缓存**: 热点数据缓存
- **数据库索引**: 优化查询性能
- **连接池**: 数据库连接池管理
- **异步处理**: 非阻塞操作
- **负载均衡**: 服务实例扩展

## 🧪 测试

### 单元测试
```bash
mvn test
```

### 集成测试
```bash
mvn verify
```

### 支付验收与发布检查

需要 Java、Maven、Docker、curl、jq 和 Python 3：

```bash
# v1 HTTP/数据库验收
acceptance/payment-v1/run.sh

# 完整的 schema、网关、v1/v2、恢复、并发和可观测性检查
acceptance/payment-v1/release-readiness.sh
```

验收环境说明见 [`acceptance/payment-v1/README.md`](acceptance/payment-v1/README.md)。

## 📝 开发规范

### 代码规范
- 遵循阿里巴巴Java开发手册
- 使用Lombok简化代码
- 统一异常处理
- 规范API响应格式

### 提交规范
```
feat: 新功能
fix: 修复bug
docs: 文档更新
style: 代码格式调整
refactor: 重构
test: 测试相关
chore: 构建过程或辅助工具的变动
```

## 🤝 贡献指南

1. Fork 项目
2. 创建功能分支 (`git checkout -b feature/AmazingFeature`)
3. 提交更改 (`git commit -m 'Add some AmazingFeature'`)
4. 推送到分支 (`git push origin feature/AmazingFeature`)
5. 打开 Pull Request

## 📞 联系方式

- 邮箱: 22451156@zju.edu.cn
- 项目地址: [101Projects-SoftwareEngineeringPractice/MobilePay](https://github.com/101Projects-SoftwareEngineeringPractice/MobilePay)

## 🙏 致谢

感谢所有为这个项目做出贡献的开发者和用户！

---

**注意**: 这是一个演示项目，生产环境使用前请确保进行充分的安全测试和性能优化。
