#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/harness.sh"

MOBILEPAY_ACCEPTANCE_GATEWAY_ENABLED=true
start_fixture

TOKEN="eyJhbGciOiJIUzI1NiJ9.eyJ1c2VySWQiOjkwMDAwMSwicm9sZSI6InVzZXIiLCJ0b2tlblR5cGUiOiJhY2Nlc3NfdG9rZW4iLCJzdWIiOiI5MDAwMDEiLCJpYXQiOjE3MjUxNDg4MDAsImV4cCI6NDEwMjQ0NDgwMH0.cLWFPFlWLnBck1XXtFvuL4Ha4B_BbmQj-7kR6HfWJ2s"
REQUEST='{"targetId":700001,"targetName":"Gateway Merchant","targetType":2,"actualAmount":"25.00","type":2,"bizCategory":1}'

HTTP_STATUS="$(curl --silent --show-error -D "$FIXTURE_ROOT/gateway-response.headers" \
  -o "$FIXTURE_ROOT/gateway-response.json" -w '%{http_code}' \
  -X POST "http://127.0.0.1:$GATEWAY_PORT/payment/v2/confirm" \
  -H "Authorization: Bearer $TOKEN" \
  -H 'Idempotency-Key: ticket09-gateway-route' \
  -H 'Content-Type: application/json' --data "$REQUEST")"

[[ "$HTTP_STATUS" == "200" ]]
grep -qi '^Idempotent-Replayed: false' "$FIXTURE_ROOT/gateway-response.headers"
jq -e '.code == 200 and .message == "支付成功" and .data.targetName == "Gateway Merchant"' \
  "$FIXTURE_ROOT/gateway-response.json" >/dev/null
[[ "$(mysql_query appAssets 'SELECT COUNT(*) FROM funds_mutation WHERE payer_id = 900001')" == "1" ]]
[[ "$(mysql_query mobilepay "SELECT COUNT(*) FROM payment_request WHERE payer_id = 900001 AND idempotency_key = 'ticket09-gateway-route'")" == "1" ]]
grep -q 'Processing request: POST /payment/v2/confirm' "$FIXTURE_ROOT/gateway.log"

echo 'PASS: external gateway POST preserved Idempotency-Key and reached the payment v2 Controller'
