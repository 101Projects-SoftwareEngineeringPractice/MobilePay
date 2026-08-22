#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/harness.sh"

export MOBILEPAY_ACCEPTANCE_ASSETS_ONLY=true
start_fixture

HTTP_STATUS="$(curl --silent --show-error -o "$FIXTURE_ROOT/funds-success.json" -w '%{http_code}' \
  -X POST "http://127.0.0.1:$ASSETS_PORT/assets/funds-mutations" \
  -H 'Content-Type: application/json' \
  --data '{"payerId":900001,"operationType":"SCAN_PAYMENT_DEBIT","idempotencyKey":"ticket02-success","amount":"25.00","targetId":700001,"targetType":2,"targetName":"Acceptance Merchant","bizCategory":1}')"

[[ "$HTTP_STATUS" == "200" ]]
jq -e '.outcome == "SUCCEEDED" and .resultingBalance == 75 and (.fundsMutationId | length > 0) and .assetLedgerEntryId != null' \
  "$FIXTURE_ROOT/funds-success.json" >/dev/null
[[ "$(mysql_query appAssets 'SELECT balance FROM user_balance WHERE user_id = 900001')" == "75.00" ]]
[[ "$(mysql_query appAssets 'SELECT COUNT(*) FROM transfer_record WHERE user_id = 900001')" == "1" ]]

FIRST_BODY="$(cat "$FIXTURE_ROOT/funds-success.json")"
HTTP_STATUS="$(curl --silent --show-error -o "$FIXTURE_ROOT/funds-replay.json" -w '%{http_code}' \
  -X POST "http://127.0.0.1:$ASSETS_PORT/assets/funds-mutations" -H 'Content-Type: application/json' \
  --data '{"payerId":900001,"operationType":"SCAN_PAYMENT_DEBIT","idempotencyKey":"ticket02-success","amount":"25.0","targetId":700001,"targetType":2,"targetName":"Acceptance Merchant","bizCategory":1}')"
[[ "$HTTP_STATUS" == "200" ]]
jq -e --arg id "$(jq -r .fundsMutationId "$FIXTURE_ROOT/funds-success.json")" \
  --arg ledger "$(jq -r .assetLedgerEntryId "$FIXTURE_ROOT/funds-success.json")" \
  '.replayed == true and .fundsMutationId == $id and (.assetLedgerEntryId|tostring) == $ledger and .resultingBalance == 75' \
  "$FIXTURE_ROOT/funds-replay.json" >/dev/null
[[ "$(mysql_query appAssets 'SELECT balance FROM user_balance WHERE user_id = 900001')" == "75.00" ]]
[[ "$(mysql_query appAssets 'SELECT COUNT(*) FROM transfer_record WHERE user_id = 900001')" == "1" ]]

conflicts=(
  '{"payerId":900001,"operationType":"SCAN_PAYMENT_DEBIT","idempotencyKey":"ticket02-success","amount":"26.00","targetId":700001,"targetType":2,"targetName":"Acceptance Merchant","bizCategory":1}'
  '{"payerId":900001,"operationType":"SCAN_PAYMENT_DEBIT","idempotencyKey":"ticket02-success","amount":"25.00","targetId":700002,"targetType":2,"targetName":"Acceptance Merchant","bizCategory":1}'
  '{"payerId":900001,"operationType":"SCAN_PAYMENT_DEBIT","idempotencyKey":"ticket02-success","amount":"25.00","targetId":700001,"targetType":1,"targetName":"Acceptance Merchant","bizCategory":1}'
  '{"payerId":900001,"operationType":"SCAN_PAYMENT_DEBIT","idempotencyKey":"ticket02-success","amount":"25.00","targetId":700001,"targetType":2,"targetName":"Acceptance Merchant","bizCategory":2}'
  '{"payerId":900001,"operationType":"SCAN_PAYMENT_DEBIT","idempotencyKey":"ticket02-success","amount":"25.00","targetId":700001,"targetType":2,"targetName":"Changed Merchant","bizCategory":1}'
)
for index in "${!conflicts[@]}"; do
  HTTP_STATUS="$(curl --silent --show-error -o "$FIXTURE_ROOT/funds-conflict-$index.json" -w '%{http_code}' \
    -X POST "http://127.0.0.1:$ASSETS_PORT/assets/funds-mutations" -H 'Content-Type: application/json' \
    --data "${conflicts[$index]}")"
  [[ "$HTTP_STATUS" == "409" ]]
  jq -e '.error == "IDEMPOTENCY_KEY_REUSED"' "$FIXTURE_ROOT/funds-conflict-$index.json" >/dev/null
done
[[ "$(mysql_query appAssets 'SELECT balance FROM user_balance WHERE user_id = 900001')" == "75.00" ]]

for suffix in first replay; do
  HTTP_STATUS="$(curl --silent --show-error -o "$FIXTURE_ROOT/funds-insufficient-$suffix.json" -w '%{http_code}' \
    -X POST "http://127.0.0.1:$ASSETS_PORT/assets/funds-mutations" -H 'Content-Type: application/json' \
    --data '{"payerId":900001,"operationType":"SCAN_PAYMENT_DEBIT","idempotencyKey":"ticket02-insufficient","amount":"100.00","targetId":700001,"targetType":2,"targetName":"Acceptance Merchant","bizCategory":1}')"
  [[ "$HTTP_STATUS" == "200" ]]
done
jq -e '.outcome == "INSUFFICIENT_FUNDS" and .resultingBalance == 75 and .assetLedgerEntryId == null and .replayed == false' "$FIXTURE_ROOT/funds-insufficient-first.json" >/dev/null
jq -e --arg id "$(jq -r .fundsMutationId "$FIXTURE_ROOT/funds-insufficient-first.json")" '.outcome == "INSUFFICIENT_FUNDS" and .fundsMutationId == $id and .replayed == true' "$FIXTURE_ROOT/funds-insufficient-replay.json" >/dev/null
[[ "$(mysql_query appAssets 'SELECT COUNT(*) FROM transfer_record WHERE user_id = 900001')" == "1" ]]

mysql_query appAssets 'UPDATE user_balance SET balance = 20000000000.00 WHERE user_id = 900001'
HTTP_STATUS="$(curl --silent --show-error -o "$FIXTURE_ROOT/funds-rollback.json" -w '%{http_code}' \
  -X POST "http://127.0.0.1:$ASSETS_PORT/assets/funds-mutations" -H 'Content-Type: application/json' \
  --data '{"payerId":900001,"operationType":"SCAN_PAYMENT_DEBIT","idempotencyKey":"ticket02-rollback","amount":"10000000000.00","targetId":700001,"targetType":2,"targetName":"Acceptance Merchant","bizCategory":1}')"
[[ "$HTTP_STATUS" == "500" ]]
[[ "$(mysql_query appAssets 'SELECT balance FROM user_balance WHERE user_id = 900001')" == "20000000000.00" ]]
[[ "$(mysql_query appAssets "SELECT COUNT(*) FROM funds_mutation WHERE idempotency_key = 'ticket02-rollback'")" == "0" ]]
[[ "$(mysql_query appAssets 'SELECT COUNT(*) FROM transfer_record WHERE user_id = 900001')" == "1" ]]

mysql_query appAssets 'UPDATE user_balance SET balance = 100.00 WHERE user_id = 900001'
request_concurrent() {
  local output="$1"
  curl --silent --show-error -o "$output" -X POST "http://127.0.0.1:$ASSETS_PORT/assets/funds-mutations" \
    -H 'Content-Type: application/json' \
    --data '{"payerId":900001,"operationType":"SCAN_PAYMENT_DEBIT","idempotencyKey":"ticket02-concurrent","amount":"10.00","targetId":700001,"targetType":2,"targetName":"Acceptance Merchant","bizCategory":1}'
}
export -f request_concurrent
export ASSETS_PORT FIXTURE_ROOT
run_synchronized 2 bash -c 'request_concurrent "$FIXTURE_ROOT/funds-concurrent-$BASHPID.json"'
[[ "$(mysql_query appAssets 'SELECT balance FROM user_balance WHERE user_id = 900001')" == "90.00" ]]
[[ "$(mysql_query appAssets "SELECT COUNT(*) FROM funds_mutation WHERE idempotency_key = 'ticket02-concurrent'")" == "1" ]]
[[ "$(mysql_query appAssets 'SELECT COUNT(*) FROM transfer_record WHERE user_id = 900001')" == "2" ]]
[[ "$(jq -s 'map(.fundsMutationId) | unique | length' "$FIXTURE_ROOT"/funds-concurrent-*.json)" == "1" ]]
[[ "$(jq -s 'map(select(.replayed == false)) | length' "$FIXTURE_ROOT"/funds-concurrent-*.json)" == "1" ]]

echo "PASS: Funds Mutation success, serial/concurrent replay, fingerprint conflict, insufficient funds, and rollback"
