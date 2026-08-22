#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/harness.sh"
MOBILEPAY_ACCEPTANCE_OBSERVABILITY_SNAPSHOT_ENABLED=true
start_fixture

jwt() {
  python3 - "$1" <<'PY'
import base64, hashlib, hmac, json, sys, time
enc=lambda b: base64.urlsafe_b64encode(b).rstrip(b'=')
header=enc(json.dumps({'alg':'HS256','typ':'JWT'},separators=(',',':')).encode())
payload=enc(json.dumps({'userId':int(sys.argv[1]),'role':'user','tokenType':'access_token','sub':sys.argv[1],'iat':int(time.time()),'exp':4102444800},separators=(',',':')).encode())
body=header+b'.'+payload
sig=enc(hmac.new(b'mobilepay_gateway_jwt_secret_key_2025',body,hashlib.sha256).digest())
print((body+b'.'+sig).decode())
PY
}
TOKEN1="$(jwt 900001)"; TOKEN2="$(jwt 900002)"
BASE='{"targetId":700001,"targetName":"Acceptance Merchant","targetType":2,"actualAmount":"25.00","type":2,"bizCategory":1}'
call() { curl -sS -o "$FIXTURE_ROOT/$1.json" -w '%{http_code}' -X POST "http://127.0.0.1:$PAYMENT_PORT/payment/v2/confirm" -H "Authorization: Bearer $2" ${3:+-H "Idempotency-Key: $3"} -H 'Content-Type: application/json' --data "$4"; }

[[ "$(call missing "$TOKEN1" '' "$BASE")" == 400 ]]
jq -e '.code==40001 and .message=="IDEMPOTENCY_KEY_REQUIRED"' "$FIXTURE_ROOT/missing.json" >/dev/null
[[ "$(call invalid "$TOKEN1" 'bad key' "$BASE")" == 400 ]]
jq -e '.code==40002 and .message=="IDEMPOTENCY_KEY_INVALID"' "$FIXTURE_ROOT/invalid.json" >/dev/null
[[ "$(mysql_query mobilepay 'SELECT COUNT(*) FROM payment_request')" == 0 ]]
[[ "$(mysql_query appAssets 'SELECT COUNT(*) FROM funds_mutation')" == 0 ]]
[[ "$(mysql_query appAssets 'SELECT COUNT(*) FROM transfer_record')" == 0 ]]

PROCESSING_FP="$(python3 - <<'PY'
import hashlib
print(hashlib.sha256(b'900001|700001|2|Acceptance Merchant|25|2|1').hexdigest())
PY
)"
mysql_query mobilepay "INSERT INTO payment_request(id,payer_id,operation_type,idempotency_key,request_fingerprint,target_id,target_name,target_type,amount,type,biz_category,state,created_at,updated_at) VALUES('processing-fixture',900001,'SCAN_PAYMENT_DEBIT','processing-key','$PROCESSING_FP',700001,'Acceptance Merchant',2,25,2,1,'PROCESSING',NOW(),NOW())"
[[ "$(call processing "$TOKEN1" processing-key "$BASE")" == 409 ]]
jq -e '.code==40902 and .message=="IDEMPOTENCY_IN_PROGRESS"' "$FIXTURE_ROOT/processing.json" >/dev/null
PROCESSING_CHANGED='{"targetId":700001,"targetName":"Acceptance Merchant","targetType":2,"actualAmount":"26.00","type":2,"bizCategory":1}'
[[ "$(call processing-conflict "$TOKEN1" processing-key "$PROCESSING_CHANGED")" == 409 ]]
jq -e '.code==40901 and .message=="IDEMPOTENCY_KEY_REUSED"' "$FIXTURE_ROOT/processing-conflict.json" >/dev/null
mysql_query mobilepay "DELETE FROM payment_request WHERE id='processing-fixture'"

[[ "$(call original "$TOKEN1" conflict-key "$BASE")" == 200 ]]
CHANGED='{"targetId":700001,"targetName":"Acceptance Merchant","targetType":2,"actualAmount":"26.00","type":2,"bizCategory":1}'
[[ "$(call conflict "$TOKEN1" conflict-key "$CHANGED")" == 409 ]]
jq -e '.code==40901 and .message=="IDEMPOTENCY_KEY_REUSED"' "$FIXTURE_ROOT/conflict.json" >/dev/null
for variation in \
  '{"targetId":700002,"targetName":"Acceptance Merchant","targetType":2,"actualAmount":"25.00","type":2,"bizCategory":1}' \
  '{"targetId":700001,"targetName":"Acceptance Merchant","targetType":3,"actualAmount":"25.00","type":2,"bizCategory":1}' \
  '{"targetId":700001,"targetName":"Acceptance Merchant","targetType":2,"actualAmount":"25.00","type":2,"bizCategory":2}'
do
  [[ "$(call conflict-extra "$TOKEN1" conflict-key "$variation")" == 409 ]]
done
[[ "$(mysql_query appAssets 'SELECT balance FROM user_balance WHERE user_id=900001')" == 75.00 ]]

INSUFFICIENT='{"targetId":700001,"targetName":"Acceptance Merchant","targetType":2,"actualAmount":"125.00","type":2,"bizCategory":1}'
[[ "$(call rejected "$TOKEN2" insufficient-key "$INSUFFICIENT")" == 422 ]]
[[ "$(call rejected-replay "$TOKEN2" insufficient-key "$INSUFFICIENT")" == 422 ]]
cmp -s "$FIXTURE_ROOT/rejected.json" "$FIXTURE_ROOT/rejected-replay.json"
jq -e '.code==50004 and .message=="INSUFFICIENT_BALANCE"' "$FIXTURE_ROOT/rejected.json" >/dev/null
[[ "$(mysql_query appAssets 'SELECT balance FROM user_balance WHERE user_id=900002')" == 100.00 ]]
[[ "$(mysql_query appAssets 'SELECT COUNT(*) FROM transfer_record WHERE user_id=900002')" == 0 ]]

# Same raw key is payer-scoped and cannot expose payer 1's result.
[[ "$(call scoped "$TOKEN2" conflict-key "$BASE")" == 200 ]]
[[ "$(mysql_query mobilepay "SELECT COUNT(*) FROM payment_request WHERE idempotency_key='conflict-key'")" == 2 ]]

# A known failure before Funds Mutation rolls back the Payment Request, so the
# same identity and content can safely resume once the dependency returns.
kill "$USER_PID"; wait "$USER_PID" 2>/dev/null || true; USER_PID=''
[[ "$(call technical-failure "$TOKEN1" retryable-key "$BASE")" == 503 ]]
jq -e '.code==50301 and .message=="TECHNICAL_FAILURE_RETRYABLE"' "$FIXTURE_ROOT/technical-failure.json" >/dev/null
[[ "$(mysql_query mobilepay "SELECT COUNT(*) FROM payment_request WHERE idempotency_key='retryable-key'")" == 0 ]]
python3 "$SCRIPT_DIR/mock_user_service.py" --port "$USER_PORT" --port-file "$FIXTURE_ROOT/user-restarted.port" >"$FIXTURE_ROOT/user.log" 2>&1 &
USER_PID=$!
wait_for_http "http://127.0.0.1:$USER_PORT/user/900001/nickname" "$FIXTURE_ROOT/user.log"
[[ "$(call technical-retry "$TOKEN1" retryable-key "$BASE")" == 200 ]]

curl -sS "http://127.0.0.1:$PAYMENT_PORT/internal/idempotency-observability" >"$FIXTURE_ROOT/contract-metrics.json"
jq -e '.payments[] | select(.version=="v2" and .event=="in_progress" and .outcome=="processing" and .count==1)' "$FIXTURE_ROOT/contract-metrics.json" >/dev/null
jq -e '.payments[] | select(.version=="v2" and .event=="first" and .outcome=="rejected" and .count==1)' "$FIXTURE_ROOT/contract-metrics.json" >/dev/null
jq -e '.payments[] | select(.version=="v2" and .event=="replay" and .outcome=="rejected" and .count==1)' "$FIXTURE_ROOT/contract-metrics.json" >/dev/null
jq -e '.payments[] | select(.version=="v2" and .event=="first" and .outcome=="technical_failure" and .count==1)' "$FIXTURE_ROOT/contract-metrics.json" >/dev/null
curl -sS "http://127.0.0.1:$PAYMENT_PORT/actuator/prometheus" | grep -F 'mobilepay_payment_processing_seconds_count' >/dev/null
! grep -F 'bad key' "$FIXTURE_ROOT/payment.log"
! grep -F "$TOKEN1" "$FIXTURE_ROOT/payment.log" "$FIXTURE_ROOT/appassets.log"
echo 'PASS: v2 contract rejects invalid/conflicting identities and replays terminal failures'
