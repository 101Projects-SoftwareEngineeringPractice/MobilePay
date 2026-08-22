#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/harness.sh"
start_fixture
TOKEN='eyJhbGciOiJIUzI1NiJ9.eyJ1c2VySWQiOjkwMDAwMSwicm9sZSI6InVzZXIiLCJ0b2tlblR5cGUiOiJhY2Nlc3NfdG9rZW4iLCJzdWIiOiI5MDAwMDEiLCJpYXQiOjE3MjUxNDg4MDAsImV4cCI6NDEwMjQ0NDgwMH0.cLWFPFlWLnBck1XXtFvuL4Ha4B_BbmQj-7kR6HfWJ2s'
REQUEST='{"targetId":700001,"targetName":"Acceptance Merchant","targetType":2,"actualAmount":"25.00","type":2,"bizCategory":1}'

worker() {
  local round="$1"
  local index="$BASHPID"
  curl -sS -D "$FIXTURE_ROOT/concurrent-$round-$index.headers" -o "$FIXTURE_ROOT/concurrent-$round-$index.json" \
    -w '%{http_code}' -X POST "http://127.0.0.1:$PAYMENT_PORT/payment/v2/confirm" \
    -H "Authorization: Bearer $TOKEN" -H 'Idempotency-Key: concurrent-payment' \
    -H 'Content-Type: application/json' --data "$REQUEST" >"$FIXTURE_ROOT/concurrent-$round-$index.status"
}

successes=0
first_result=''
for round in 1 2 3; do
  run_synchronized 8 worker "$round"
  for status_file in "$FIXTURE_ROOT"/concurrent-"$round"-*.status; do
    response_file="${status_file%.status}.json"
    headers_file="${status_file%.status}.headers"
    status="$(cat "$status_file")"
    if [[ "$status" == 200 ]]; then
      successes=$((successes+1))
      jq -e '.code==200 and .message=="支付成功"' "$response_file" >/dev/null
      result="$(jq -cS . "$response_file")"
      if [[ -z "$first_result" ]]; then first_result="$result"; else [[ "$result" == "$first_result" ]]; fi
    else
      [[ "$status" == 409 ]]
      jq -e '.code==40902 and .message=="IDEMPOTENCY_IN_PROGRESS"' "$response_file" >/dev/null
      grep -qi '^Retry-After: 1' "$headers_file"
    fi
  done
done
[[ "$successes" -ge 1 ]]
[[ "$(mysql_query appAssets 'SELECT balance FROM user_balance WHERE user_id=900001')" == 75.00 ]]
[[ "$(mysql_query appAssets 'SELECT COUNT(*) FROM funds_mutation WHERE payer_id=900001')" == 1 ]]
[[ "$(mysql_query appAssets 'SELECT outcome FROM funds_mutation WHERE payer_id=900001')" == SUCCEEDED ]]
[[ "$(mysql_query appAssets 'SELECT COUNT(*) FROM transfer_record WHERE user_id=900001')" == 1 ]]
[[ "$(mysql_query mobilepay 'SELECT COUNT(*) FROM payment_request WHERE payer_id=900001')" == 1 ]]
[[ "$(mysql_query mobilepay 'SELECT state FROM payment_request WHERE payer_id=900001')" == SUCCEEDED ]]
stored_result="$(mysql_query mobilepay 'SELECT payment_result_json FROM payment_request WHERE payer_id=900001' | jq -cS .)"
[[ "$stored_result" == "$first_result" ]]
[[ "$(mysql_query mobilepay 'SELECT COUNT(*) FROM receipt_transaction WHERE payer_id=900001')" == 1 ]]

# A later replay must observe the terminal result rather than start new work.
[[ "$(curl -sS -o "$FIXTURE_ROOT/later.json" -w '%{http_code}' -X POST "http://127.0.0.1:$PAYMENT_PORT/payment/v2/confirm" -H "Authorization: Bearer $TOKEN" -H 'Idempotency-Key: concurrent-payment' -H 'Content-Type: application/json' --data "$REQUEST")" == 200 ]]
[[ "$(jq -cS . "$FIXTURE_ROOT/later.json")" == "$first_result" ]]
echo 'PASS: concurrent Payment Requests have one owner and at most one Funds Mutation'
