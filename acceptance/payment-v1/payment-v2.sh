#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/harness.sh"

# The v2 feature must not regress the legacy client contract. Run that isolated
# baseline first; it owns and cleans up its own fixture.
MOBILEPAY_ACCEPTANCE_SKIP_BUILD="${MOBILEPAY_ACCEPTANCE_SKIP_BUILD:-false}" \
  bash "$SCRIPT_DIR/run.sh"

start_fixture

TOKEN="eyJhbGciOiJIUzI1NiJ9.eyJ1c2VySWQiOjkwMDAwMSwicm9sZSI6InVzZXIiLCJ0b2tlblR5cGUiOiJhY2Nlc3NfdG9rZW4iLCJzdWIiOiI5MDAwMDEiLCJpYXQiOjE3MjUxNDg4MDAsImV4cCI6NDEwMjQ0NDgwMH0.cLWFPFlWLnBck1XXtFvuL4Ha4B_BbmQj-7kR6HfWJ2s"
REQUEST='{"targetId":700001,"targetName":"Acceptance Merchant","targetType":2,"actualAmount":"25.00","type":2,"bizCategory":1}'

call_v2() {
  local suffix="$1"
  curl --silent --show-error -D "$FIXTURE_ROOT/v2-$suffix.headers" -o "$FIXTURE_ROOT/v2-$suffix.json" \
    -X POST "http://127.0.0.1:$PAYMENT_PORT/payment/v2/confirm" \
    -H "Authorization: Bearer $TOKEN" -H 'Idempotency-Key: ticket03-happy-path' \
    -H 'Content-Type: application/json' --data "$REQUEST"
}

call_v2 first
call_v2 replay

grep -qi '^HTTP/.* 200' "$FIXTURE_ROOT/v2-first.headers"
grep -qi '^Idempotent-Replayed: false' "$FIXTURE_ROOT/v2-first.headers"
grep -qi '^Idempotent-Replayed: true' "$FIXTURE_ROOT/v2-replay.headers"
cmp -s "$FIXTURE_ROOT/v2-first.json" "$FIXTURE_ROOT/v2-replay.json"
jq -e '.code == 200 and .message == "支付成功" and .data.amount == "25.00" and .data.balanceAfter == "75.00" and .data.targetId == 700001 and (.data.transactionId | length > 0) and (.data.completeTime | length > 0)' "$FIXTURE_ROOT/v2-first.json" >/dev/null

[[ "$(mysql_query appAssets 'SELECT balance FROM user_balance WHERE user_id = 900001')" == "75.00" ]]
[[ "$(mysql_query appAssets 'SELECT COUNT(*) FROM transfer_record WHERE user_id = 900001')" == "1" ]]
[[ "$(mysql_query appAssets 'SELECT COUNT(*) FROM funds_mutation WHERE payer_id = 900001')" == "1" ]]
[[ "$(mysql_query mobilepay 'SELECT COUNT(*) FROM payment_request WHERE payer_id = 900001')" == "1" ]]
[[ "$(mysql_query mobilepay 'SELECT COUNT(*) FROM receipt_transaction WHERE payer_id = 900001')" == "1" ]]

echo "PASS: v2 Payment Request produced one replayable Payment Result and one Funds Mutation"
