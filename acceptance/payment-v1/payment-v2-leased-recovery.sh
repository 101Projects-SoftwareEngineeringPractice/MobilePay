#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/harness.sh"
MOBILEPAY_ACCEPTANCE_RECOVERY_MANUAL_ENABLED=true
MOBILEPAY_ACCEPTANCE_RECOVERY_ENABLED=false
MOBILEPAY_ACCEPTANCE_RECOVERY_STUCK_MS=5000
MOBILEPAY_ACCEPTANCE_RECOVERY_LEASE_MS=5000
MOBILEPAY_ACCEPTANCE_RECOVERY_BATCH_SIZE=10
MOBILEPAY_ACCEPTANCE_OBSERVABILITY_SNAPSHOT_ENABLED=true
start_fixture

create_mutation() {
  local key="$1"
  curl -sS -X POST "http://127.0.0.1:$ASSETS_PORT/assets/funds-mutations" \
    -H 'Content-Type: application/json' --data "{\"payerId\":900001,\"operationType\":\"SCAN_PAYMENT_DEBIT\",\"idempotencyKey\":\"$key\",\"amount\":\"10.00\",\"targetId\":700001,\"targetType\":2,\"targetName\":\"Acceptance Merchant\",\"bizCategory\":1,\"payerName\":\"Acceptance Payer\",\"description\":\"扫码支付\"}" >/dev/null
}

seed_request() {
  local key="$1"
  mysql_query mobilepay "INSERT INTO payment_request(id,payer_id,operation_type,idempotency_key,request_fingerprint,target_id,target_name,target_type,amount,type,biz_category,state,created_at,updated_at) VALUES(UUID(),900001,'SCAN_PAYMENT_DEBIT','$key',REPEAT('a',64),700001,'Acceptance Merchant',2,10.00,2,1,'UNKNOWN',NOW()-INTERVAL 10 MINUTE,NOW()-INTERVAL 10 MINUTE)"
}

run_once() {
  local output="$1"
  curl -sS -o "$output" -w '%{http_code}' -X POST \
    "http://127.0.0.1:$PAYMENT_PORT/internal/payment-recovery/run-once"
}

recovery_worker() {
  run_once "$FIXTURE_ROOT/race-$BASHPID.json" >"$FIXTURE_ROOT/race-$BASHPID.status"
}

create_mutation leased-race
seed_request leased-race
run_synchronized 2 recovery_worker
jq -s -e '(map(.acquired)|add)==1 and (map(.recovered)|add)==1 and (map(.failed)|add)==0' "$FIXTURE_ROOT"/race-*.json >/dev/null
[[ "$(mysql_query mobilepay "SELECT state FROM payment_request WHERE idempotency_key='leased-race'")" == SUCCEEDED ]]
[[ "$(mysql_query mobilepay "SELECT COUNT(*) FROM receipt_transaction WHERE payer_id=900001")" == 1 ]]
[[ "$(mysql_query appAssets "SELECT COUNT(*) FROM transfer_record WHERE user_id=900001")" == 1 ]]

echo 'PASS: concurrent single-run recovery obtains one durable lease'

# Repeated scans do not revisit a terminal Payment Request.
[[ "$(run_once "$FIXTURE_ROOT/repeated.json")" == 200 ]]
jq -e '.recovered==0 and .acquired==0' "$FIXTURE_ROOT/repeated.json" >/dev/null

# Fresh work and an unexpired lease are both excluded from the scan.
create_mutation leased-fresh
seed_request leased-fresh
mysql_query mobilepay "UPDATE payment_request SET updated_at=NOW() WHERE idempotency_key='leased-fresh'"
create_mutation leased-active
seed_request leased-active
mysql_query mobilepay "UPDATE payment_request SET lease_owner='live-worker',lease_expires_at=NOW()+INTERVAL 1 HOUR WHERE idempotency_key='leased-active'"
[[ "$(run_once "$FIXTURE_ROOT/excluded.json")" == 200 ]]
jq -e '.recovered==0 and .acquired==0' "$FIXTURE_ROOT/excluded.json" >/dev/null
[[ "$(mysql_query mobilepay "SELECT COUNT(*) FROM payment_request WHERE idempotency_key IN ('leased-fresh','leased-active') AND state='UNKNOWN'")" == 2 ]]

# An expired owner can be taken over safely.
create_mutation leased-expired
seed_request leased-expired
mysql_query mobilepay "UPDATE payment_request SET lease_owner='dead-worker',lease_expires_at=NOW()-INTERVAL 1 SECOND WHERE idempotency_key='leased-expired'"
[[ "$(run_once "$FIXTURE_ROOT/takeover.json")" == 200 ]]
jq -e '.acquired==1 and .recovered==1 and .failed==0' "$FIXTURE_ROOT/takeover.json" >/dev/null
[[ "$(mysql_query mobilepay "SELECT state FROM payment_request WHERE idempotency_key='leased-expired'")" == SUCCEEDED ]]

# Once another owner takes over, the stale owner cannot commit a result.
create_mutation leased-stale-owner
seed_request leased-stale-owner
mysql_query mobilepay "UPDATE payment_request SET lease_owner='stale-worker',lease_expires_at=NOW()-INTERVAL 1 SECOND WHERE idempotency_key='leased-stale-owner'"
mysql_query mobilepay "UPDATE payment_request SET lease_owner='current-worker',lease_expires_at=NOW()+INTERVAL 1 HOUR WHERE idempotency_key='leased-stale-owner' AND lease_owner='stale-worker' AND lease_expires_at<=CURRENT_TIMESTAMP(6)"
STALE_UPDATE_COUNT="$(mysql_query mobilepay "UPDATE payment_request SET state='SUCCEEDED',payment_result_json='stale-result' WHERE idempotency_key='leased-stale-owner' AND state IN ('PROCESSING','UNKNOWN') AND lease_owner='stale-worker' AND lease_expires_at>CURRENT_TIMESTAMP(6); SELECT ROW_COUNT();")"
[[ "$STALE_UPDATE_COUNT" == 0 ]]
[[ "$(mysql_query mobilepay "SELECT CONCAT(state,':',lease_owner,':',payment_result_json IS NULL) FROM payment_request WHERE idempotency_key='leased-stale-owner'")" == UNKNOWN:current-worker:1 ]]
mysql_query mobilepay "UPDATE payment_request SET lease_expires_at=NOW()-INTERVAL 1 SECOND WHERE idempotency_key='leased-stale-owner'"
[[ "$(run_once "$FIXTURE_ROOT/stale-owner-takeover.json")" == 200 ]]
jq -e '.acquired==1 and .recovered==1 and .failed==0' "$FIXTURE_ROOT/stale-owner-takeover.json" >/dev/null
[[ "$(mysql_query mobilepay "SELECT state FROM payment_request WHERE idempotency_key='leased-stale-owner'")" == SUCCEEDED ]]

# A failed recovery keeps its lease until expiry, then another run can take over.
seed_request leased-retry
[[ "$(run_once "$FIXTURE_ROOT/failed.json")" == 200 ]]
jq -e '.acquired==1 and .recovered==0 and .failed==1' "$FIXTURE_ROOT/failed.json" >/dev/null
create_mutation leased-retry
[[ "$(run_once "$FIXTURE_ROOT/still-leased.json")" == 200 ]]
jq -e '.acquired==0 and .recovered==0' "$FIXTURE_ROOT/still-leased.json" >/dev/null
mysql_query mobilepay "UPDATE payment_request SET lease_expires_at=NOW()-INTERVAL 1 SECOND WHERE idempotency_key='leased-retry'"
[[ "$(run_once "$FIXTURE_ROOT/retried.json")" == 200 ]]
jq -e '.acquired==1 and .recovered==1 and .failed==0' "$FIXTURE_ROOT/retried.json" >/dev/null
[[ "$(mysql_query mobilepay "SELECT state FROM payment_request WHERE idempotency_key='leased-retry'")" == SUCCEEDED ]]

[[ "$(mysql_query appAssets 'SELECT balance FROM user_balance WHERE user_id=900001')" == 40.00 ]]
[[ "$(mysql_query appAssets 'SELECT COUNT(*) FROM transfer_record WHERE user_id=900001')" == 6 ]]
[[ "$(mysql_query mobilepay 'SELECT COUNT(*) FROM receipt_transaction WHERE payer_id=900001')" == 4 ]]

curl -sS "http://127.0.0.1:$PAYMENT_PORT/internal/idempotency-observability" >"$FIXTURE_ROOT/recovery-metrics.json"
jq -e '.recovery.claimed==5 and .recovery.succeeded==4 and .recovery.failed==1 and .recovery.runs==9 and .recovery.stuck==1' "$FIXTURE_ROOT/recovery-metrics.json" >/dev/null
curl -sS "http://127.0.0.1:$PAYMENT_PORT/actuator/prometheus" | grep -F 'mobilepay_payment_recovery_processing_seconds_count' >/dev/null

echo 'PASS: stale scanning, lease expiry, takeover, and failed recovery remain forward-recoverable'
