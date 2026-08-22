#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/harness.sh"
MOBILEPAY_ACCEPTANCE_DROP_FIRST_ASSETS_RESPONSE=true
MOBILEPAY_ACCEPTANCE_OBSERVABILITY_SNAPSHOT_ENABLED=true
start_fixture

TOKEN="eyJhbGciOiJIUzI1NiJ9.eyJ1c2VySWQiOjkwMDAwMSwicm9sZSI6InVzZXIiLCJ0b2tlblR5cGUiOiJhY2Nlc3NfdG9rZW4iLCJzdWIiOiI5MDAwMDEiLCJpYXQiOjE3MjUxNDg4MDAsImV4cCI6NDEwMjQ0NDgwMH0.cLWFPFlWLnBck1XXtFvuL4Ha4B_BbmQj-7kR6HfWJ2s"
REQUEST='{"targetId":700001,"targetName":"Acceptance Merchant","targetType":2,"actualAmount":"25.00","type":2,"bizCategory":1}'

call() {
  curl -sS -D "$FIXTURE_ROOT/$1.headers" -o "$FIXTURE_ROOT/$1.json" -w '%{http_code}' \
    -X POST "http://127.0.0.1:$PAYMENT_PORT/payment/v2/confirm" \
    -H "Authorization: Bearer $TOKEN" -H "Idempotency-Key: $2" \
    -H 'Content-Type: application/json' --data "$REQUEST"
}

# The Funds Mutation commits, but its HTTP response is deliberately lost.
[[ "$(call lost recovery-response-lost)" == 503 ]]
jq -e '.code==50302 and .message=="FUNDS_MUTATION_OUTCOME_UNKNOWN"' "$FIXTURE_ROOT/lost.json" >/dev/null
[[ "$(mysql_query appAssets 'SELECT balance FROM user_balance WHERE user_id=900001')" == 75.00 ]]
[[ "$(mysql_query mobilepay "SELECT state FROM payment_request WHERE idempotency_key='recovery-response-lost'")" == UNKNOWN ]]
[[ "$(mysql_query mobilepay 'SELECT COUNT(*) FROM receipt_transaction')" == 0 ]]

[[ "$(call recovered recovery-response-lost)" == 200 ]]
grep -qi '^Idempotent-Replayed: true' "$FIXTURE_ROOT/recovered.headers"
[[ "$(call replay recovery-response-lost)" == 200 ]]
cmp -s "$FIXTURE_ROOT/recovered.json" "$FIXTURE_ROOT/replay.json"
[[ "$(mysql_query appAssets 'SELECT COUNT(*) FROM funds_mutation')" == 1 ]]
[[ "$(mysql_query appAssets 'SELECT COUNT(*) FROM transfer_record')" == 1 ]]
[[ "$(mysql_query mobilepay 'SELECT COUNT(*) FROM receipt_transaction')" == 1 ]]
mutation_result="$(mysql_query appAssets "SELECT CONCAT(asset_ledger_entry_number,'|',DATE_FORMAT(completed_at,'%Y-%m-%dT%H:%i:%s'),'|',resulting_balance) FROM funds_mutation WHERE idempotency_key='recovery-response-lost'")"
http_result="$(jq -r '[.data.transactionId,.data.completeTime,.data.balanceAfter]|join("|")' "$FIXTURE_ROOT/recovered.json")"
[[ "$http_result" == "$mutation_result" ]]
[[ "$(mysql_query mobilepay "SELECT state FROM payment_request WHERE idempotency_key='recovery-response-lost'")" == SUCCEEDED ]]
[[ "$(mysql_query mobilepay "SELECT funds_mutation_id FROM payment_request WHERE idempotency_key='recovery-response-lost'")" == "$(mysql_query appAssets "SELECT id FROM funds_mutation WHERE idempotency_key='recovery-response-lost'")" ]]
# The subsequent replay above is deserialized from payment_result_json; exact
# body equality therefore verifies the durable Payment Result through its public seam.
curl -sS "http://127.0.0.1:$PAYMENT_ASSETS_PORT/__allow_responses" -o /dev/null

# A Payment Result persistence failure leaves PROCESSING, then retry queries the
# already committed Funds Mutation and completes forward without another debit.
mysql_query mobilepay "CREATE TRIGGER fail_receipt BEFORE INSERT ON receipt_transaction FOR EACH ROW SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='injected receipt failure'"
[[ "$(call persist-failed recovery-payment-persist)" == 500 ]]
mysql_query mobilepay 'DROP TRIGGER fail_receipt'
[[ "$(mysql_query appAssets 'SELECT balance FROM user_balance WHERE user_id=900001')" == 50.00 ]]
[[ "$(call persist-recovered recovery-payment-persist)" == 200 ]]
[[ "$(mysql_query appAssets 'SELECT COUNT(*) FROM funds_mutation')" == 2 ]]
[[ "$(mysql_query appAssets 'SELECT COUNT(*) FROM transfer_record')" == 2 ]]
[[ "$(mysql_query mobilepay 'SELECT COUNT(*) FROM receipt_transaction')" == 2 ]]

# The caller can disappear after sending the request; a later retry still
# observes the durable result rather than initiating another Funds Mutation.
python3 - "$PAYMENT_PORT" "$TOKEN" "$REQUEST" <<'PY'
import socket, sys
port, token, body = int(sys.argv[1]), sys.argv[2], sys.argv[3].encode()
request = (f"POST /payment/v2/confirm HTTP/1.1\r\nHost: 127.0.0.1\r\n"
           f"Authorization: Bearer {token}\r\nIdempotency-Key: recovery-client-disconnect\r\n"
           f"Content-Type: application/json\r\nContent-Length: {len(body)}\r\nConnection: close\r\n\r\n").encode() + body
connection = socket.create_connection(("127.0.0.1", port))
connection.sendall(request)
connection.close()
PY
for _ in {1..50}; do
  [[ "$(mysql_query mobilepay "SELECT state FROM payment_request WHERE idempotency_key='recovery-client-disconnect'" 2>/dev/null || true)" == SUCCEEDED ]] && break
  sleep 0.1
done
[[ "$(call disconnected-replay recovery-client-disconnect)" == 200 ]]
[[ "$(mysql_query appAssets 'SELECT COUNT(*) FROM funds_mutation')" == 3 ]]
[[ "$(mysql_query appAssets 'SELECT COUNT(*) FROM transfer_record')" == 3 ]]
[[ "$(mysql_query mobilepay 'SELECT COUNT(*) FROM receipt_transaction')" == 3 ]]

curl -sS "http://127.0.0.1:$PAYMENT_PORT/internal/idempotency-observability" >"$FIXTURE_ROOT/recovery-observability.json"
jq -e '.payments[] | select(.version=="v2" and .event=="first" and .outcome=="unknown" and .count>=1)' "$FIXTURE_ROOT/recovery-observability.json" >/dev/null
curl -sS "http://127.0.0.1:$PAYMENT_PORT/actuator/prometheus" | grep -F 'mobilepay_payment_processing_seconds_count' >/dev/null

echo 'PASS: retries recover unknown and payment-persistence failures without another debit'
