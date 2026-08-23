# v1 payment acceptance seam

This fixture starts the real `appPayment` and `appAssets` Spring Boot applications,
MySQL 8, and Redis. A small HTTP stub supplies only the out-of-scope user
nickname boundary. Assertions are made through the v1 HTTP response and MySQL
state; no service or mapper implementation is mocked.

Run from the repository root:

```bash
acceptance/payment-v1/run.sh
```

The reusable fixture also verifies the asset service's independently callable
Funds Mutation contract, including replay, conflict, deterministic rejection,
transaction rollback, and synchronized concurrent delivery:

```bash
acceptance/payment-v1/funds-mutation.sh
```

Prerequisites are Java, Maven, Docker, curl, jq, and Python 3. The Docker daemon
must already contain (or be able to pull) `mysql:8.0.37` and `redis:7.2.4`.

For an isolated or prewarmed Maven cache:

```bash
MOBILEPAY_MAVEN_REPO=/tmp/mobilepay-m2 \
MOBILEPAY_MAVEN_SETTINGS=/tmp/mobilepay-maven-settings.xml \
acceptance/payment-v1/run.sh
```

Set `MOBILEPAY_ACCEPTANCE_SKIP_BUILD=true` only when both application jars were
built from the current working tree. Each run uses unique containers, temporary
ports, isolated databases, and an exit trap that removes its processes and
containers, making the fixture reusable for later concurrency scenarios.

Before release, run the complete schema, gateway, v1 regression, v2 behavior,
recovery, concurrency, and observability matrix:

```bash
acceptance/payment-v1/release-readiness.sh
```

The ordered deployment and rollback gates are documented in
`docs/releases/payment-v2-idempotency.md`.
