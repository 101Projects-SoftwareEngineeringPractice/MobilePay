# Payment v2 idempotency release checklist

This runbook releases durable idempotency for outgoing scan-payment debits while keeping the legacy payment endpoint available. It does not cover top-up, withdrawal, transit charging, bilateral transfers, or v1 idempotency.

## Pre-release evidence

- [ ] Run `acceptance/payment-v1/release-readiness.sh` from the repository root.
- [ ] Confirm the suite covers v1 regression, v2 success and serial replay, concurrent replay, fingerprint conflict, deterministic rejection, retry-driven recovery, lease competition and takeover, and exactly one Asset Ledger Entry.
- [ ] Confirm `schema-consistency.sh` reports that the additive migrations match the complete schema.
- [ ] Confirm dashboards can retain `mobilepay.payment.requests` by bounded `version`, `event`, and `outcome` tags for at least 30 days.
- [ ] Confirm alerts exist for recovery failures, stuck Payment Requests, elevated in-progress responses, and technical/unknown outcomes.

## Deployment order

1. **Schema:** back up both databases, then apply `appAssets/.../V20260822_01__create_funds_mutation.sql`, `appPayment/.../V20260822_02__create_payment_request.sql`, and `V20260822_03__add_payment_request_recovery_lease.sql`. These changes are additive; do not drop them during an application rollback.
2. **Compatible asset capability:** deploy appAssets with the internal idempotent Funds Mutation endpoint. Verify health, its Prometheus endpoint, and a non-production Funds Mutation smoke request before allowing v2 traffic.
3. **Payment v2:** deploy appPayment with the v2 Controller and retry-driven recovery. Verify the appPayment and appAssets correlation digest appears without raw credentials or keys.
4. **Recovery workers:** enable the scheduled recovery job on one instance first. Observe claims, failures, duration, and stuck counts; then enable it on the remaining instances to prove lease contention remains safe.
5. **Gateway:** deploy the route that preserves `/payment/**` and `Idempotency-Key`. Smoke-test the public `POST /payment/v2/confirm` path through the gateway.
6. **Clients:** release clients that persist one key per user-confirmed Payment Request and reuse it across transport retries. Keep v1 routing and behavior available throughout migration.

## Rollback boundaries

- Before v2 traffic: roll back gateway, appPayment, or appAssets binaries independently; retain the additive schema.
- After v2 traffic begins: disable new v2 client rollout or remove the public gateway route first. Do not drop Payment Request or Funds Mutation tables and do not delete their uniqueness constraints.
- If appPayment is rolled back while non-terminal Payment Requests exist, keep appAssets deployed and redeploy the recovery-capable appPayment version to reconcile them. Never retry a debit through legacy code and never compensate automatically.
- If recovery errors rise, disable the scheduler only; retry-driven recovery and durable records remain available. Re-enable after diagnosing the dependency or database issue.
- A completed Funds Mutation and its Asset Ledger Entry are authoritative financial history. Application rollback must not reverse or recreate them.

## v1 retirement gate

- [ ] Minimum supported client-version enforcement is deployed and measurable.
- [ ] Upgrade messaging and a supported upgrade path are available for clients below that version.
- [ ] Monitoring shows **30 consecutive complete days** with zero valid v1 payment traffic; exclude probes and rejected unauthenticated noise from “valid” traffic.
- [ ] Support, operations, security, and finance approve the evidence window and rollback plan.
- [ ] A separate change removes v1 only after the preceding gates pass. This release does not force existing clients to upgrade.

## Scope confirmation

- [ ] No changes introduce idempotency for top-up, withdrawal, transit entry/exit or repayment, bilateral transfer, or the v1 endpoint.
- [ ] No migration framework was introduced.
- [ ] No unrelated gateway route was refactored; only the blocking payment prefix stripping was removed.
