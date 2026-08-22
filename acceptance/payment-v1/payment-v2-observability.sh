#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/harness.sh"
MOBILEPAY_ACCEPTANCE_OBSERVABILITY_SNAPSHOT_ENABLED=true
MOBILEPAY_ACCEPTANCE_RECOVERY_ENABLED=false
start_fixture

TOKEN="eyJhbGciOiJIUzI1NiJ9.eyJ1c2VySWQiOjkwMDAwMSwicm9sZSI6InVzZXIiLCJ0b2tlblR5cGUiOiJhY2Nlc3NfdG9rZW4iLCJzdWIiOiI5MDAwMDEiLCJpYXQiOjE3MjUxNDg4MDAsImV4cCI6NDEwMjQ0NDgwMH0.cLWFPFlWLnBck1XXtFvuL4Ha4B_BbmQj-7kR6HfWJ2s"
RAW_KEY="ticket08-raw-key-must-not-leak"
REQUEST='{"targetId":700001,"targetName":"Acceptance Merchant","targetType":2,"actualAmount":"25.00","type":2,"bizCategory":1}'

call_v2() {
  curl -sS -o "$FIXTURE_ROOT/$1.json" -w '%{http_code}' -X POST \
    "http://127.0.0.1:$PAYMENT_PORT/payment/v2/confirm" \
    -H "Authorization: Bearer $TOKEN" -H "Idempotency-Key: $2" \
    -H 'Content-Type: application/json' --data "$3"
}

[[ "$(call_v2 first "$RAW_KEY" "$REQUEST")" == 200 ]]
[[ "$(call_v2 replay "$RAW_KEY" "$REQUEST")" == 200 ]]
CONFLICT='{"targetId":700001,"targetName":"Acceptance Merchant","targetType":2,"actualAmount":"26.00","type":2,"bizCategory":1}'
[[ "$(call_v2 conflict "$RAW_KEY" "$CONFLICT")" == 409 ]]
exercise_v1_payment
[[ "$HTTP_STATUS" == 200 ]]

curl -sS "http://127.0.0.1:$PAYMENT_PORT/internal/idempotency-observability" >"$FIXTURE_ROOT/metrics.json"
jq -e '
  .payments[] | select(.version=="v2" and .event=="first" and .outcome=="succeeded" and .count==1)
' "$FIXTURE_ROOT/metrics.json" >/dev/null
jq -e '
  .payments[] | select(.version=="v2" and .event=="replay" and .outcome=="succeeded" and .count==1)
' "$FIXTURE_ROOT/metrics.json" >/dev/null
jq -e '
  .payments[] | select(.version=="v2" and .event=="conflict" and .outcome=="key_reused" and .count==1)
' "$FIXTURE_ROOT/metrics.json" >/dev/null
jq -e '.payments[] | select(.version=="v1" and .event=="first" and .count==1)' "$FIXTURE_ROOT/metrics.json" >/dev/null

! grep -F "$RAW_KEY" "$FIXTURE_ROOT/payment.log" "$FIXTURE_ROOT/appassets.log"
! grep -F "$TOKEN" "$FIXTURE_ROOT/payment.log" "$FIXTURE_ROOT/appassets.log"
CORRELATION="$(printf %s "$RAW_KEY" | sha256sum | cut -c1-16)"
grep -F "correlation=$CORRELATION" "$FIXTURE_ROOT/payment.log" >/dev/null
grep -F "correlation=$CORRELATION" "$FIXTURE_ROOT/appassets.log" >/dev/null

echo 'PASS: bounded payment metrics classify v1/v2 behavior and correlated logs redact credentials'
