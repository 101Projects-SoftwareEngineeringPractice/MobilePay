#!/usr/bin/env bash

FIXTURE_ROOT="${TMPDIR:-/tmp}/mobilepay-v1-acceptance-$$"
MYSQL_CONTAINER="mobilepay-v1-mysql-$$-$RANDOM"
REDIS_CONTAINER="mobilepay-v1-redis-$$-$RANDOM"
MYSQL_PASSWORD="mobilepay-acceptance"
REDIS_PASSWORD="mobilepay-acceptance"
PAYER_ID=900001

wait_for_http() {
  local url="$1"
  local log_file="$2"
  local attempts=90
  while ! curl --silent --fail "$url" >/dev/null; do
    attempts=$((attempts - 1))
    if [[ "$attempts" -eq 0 ]]; then
      echo "Timed out waiting for $url" >&2
      tail -80 "$log_file" >&2 || true
      return 1
    fi
    sleep 1
  done
}

wait_for_spring_port() {
  local log_file="$1"
  local pid="$2"
  local attempts=90
  local port
  while true; do
    port="$(sed -n 's/.*started on port(s)\{0,1\}:\{0,1\} \([0-9][0-9]*\).*/\1/p' "$log_file" | tail -1)"
    if [[ -n "$port" ]]; then
      echo "$port"
      return
    fi
    kill -0 "$pid" 2>/dev/null || return 1
    attempts=$((attempts - 1))
    [[ "$attempts" -gt 0 ]] || return 1
    sleep 1
  done
}

# Starts N copies of a command only after every worker has reached the barrier.
# Later contention scenarios can use this instead of timing requests with sleep.
run_synchronized() {
  local count="$1"
  shift
  local barrier="$FIXTURE_ROOT/barrier-$RANDOM"
  mkdir -p "$barrier/ready"
  local index
  local pids=()
  for ((index = 1; index <= count; index++)); do
    (
      touch "$barrier/ready/$index"
      while [[ ! -f "$barrier/start" ]]; do sleep 0.01; done
      "$@"
    ) &
    pids+=("$!")
  done
  while [[ "$(find "$barrier/ready" -type f | wc -l)" -ne "$count" ]]; do sleep 0.01; done
  touch "$barrier/start"
  local pid
  local status=0
  for pid in "${pids[@]}"; do
    wait "$pid" || status=1
  done
  return "$status"
}

cleanup_fixture() {
  local pid
  for pid in "${GATEWAY_PID:-}" "${PAYMENT_PID:-}" "${ASSETS_PROXY_PID:-}" "${ASSETS_PID:-}" "${USER_PID:-}"; do
    if [[ -n "$pid" ]]; then
      kill "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
    fi
  done
  if [[ -n "${MYSQL_CONTAINER_ID:-}" ]]; then
    docker rm -f "$MYSQL_CONTAINER_ID" >/dev/null 2>&1 || true
  fi
  if [[ -n "${REDIS_CONTAINER_ID:-}" ]]; then
    docker rm -f "$REDIS_CONTAINER_ID" >/dev/null 2>&1 || true
  fi
}

report_failure() {
  local status=$?
  echo "Acceptance fixture failed (exit $status); logs: $FIXTURE_ROOT" >&2
  for file in response.json gateway-response.json gateway.log appassets.log payment.log user.log; do
    if [[ -f "$FIXTURE_ROOT/$file" ]]; then
      echo "--- $file" >&2
      tail -100 "$FIXTURE_ROOT/$file" >&2
    fi
  done
  return "$status"
}

mysql_query() {
  local database="$1"
  local query="$2"
  docker exec "$MYSQL_CONTAINER" mysql --batch --raw --skip-column-names \
    -uroot "-p$MYSQL_PASSWORD" "$database" -e "$query"
}

build_applications() {
  if [[ "${MOBILEPAY_ACCEPTANCE_SKIP_BUILD:-false}" == "true" ]]; then
    return
  fi
  local repo="${MOBILEPAY_MAVEN_REPO:-$FIXTURE_ROOT/m2}"
  local settings_args=()
  if [[ -n "${MOBILEPAY_MAVEN_SETTINGS:-}" ]]; then
    settings_args=(-s "$MOBILEPAY_MAVEN_SETTINGS" -gs "$MOBILEPAY_MAVEN_SETTINGS")
  fi
  local modules="appAssets,appPayment"
  local packaged_modules=(appAssets appPayment)
  if [[ "${MOBILEPAY_ACCEPTANCE_GATEWAY_ENABLED:-false}" == "true" ]]; then
    modules="gateway,$modules"
    packaged_modules=(gateway "${packaged_modules[@]}")
  fi
  mvn "${settings_args[@]}" -Dmaven.repo.local="$repo" \
    -pl "$modules" -am test -DskipTests
  local module
  for module in "${packaged_modules[@]}"; do
    mvn "${settings_args[@]}" -Dmaven.repo.local="$repo" -f "$module/pom.xml" \
      org.apache.maven.plugins:maven-jar-plugin:2.4:jar \
      org.springframework.boot:spring-boot-maven-plugin:2.3.4.RELEASE:repackage \
      -DskipTests
  done
}

start_fixture() {
  mkdir -p "$FIXTURE_ROOT"
  trap report_failure ERR
  trap cleanup_fixture EXIT INT TERM
  build_applications

  MYSQL_CONTAINER_ID="$(docker run --detach --name "$MYSQL_CONTAINER" \
    -e MYSQL_ROOT_PASSWORD="$MYSQL_PASSWORD" \
    -p 127.0.0.1::3306 \
    -v "$SCRIPT_DIR/schema.sql:/docker-entrypoint-initdb.d/10-payment-v1.sql:ro" \
    mysql:8.0.37 --default-authentication-plugin=mysql_native_password)"
  REDIS_CONTAINER_ID="$(docker run --detach --name "$REDIS_CONTAINER" -p 127.0.0.1::6379 \
    redis:7.2.4 redis-server --requirepass "$REDIS_PASSWORD")"

  local attempts=90
  until docker exec "$MYSQL_CONTAINER" mysqladmin ping -uroot "-p$MYSQL_PASSWORD" --silent 2>/dev/null; do
    attempts=$((attempts - 1))
    [[ "$attempts" -gt 0 ]] || return 1
    sleep 1
  done

  MYSQL_PORT="$(docker port "$MYSQL_CONTAINER" 3306/tcp | sed 's/.*://')"
  REDIS_PORT="$(docker port "$REDIS_CONTAINER" 6379/tcp | sed 's/.*://')"

  attempts=90
  until python3 -c "import socket; s=socket.create_connection(('127.0.0.1', $MYSQL_PORT), 1); s.close()" 2>/dev/null \
    && [[ "$(mysql_query appAssets 'SELECT COUNT(*) FROM user_balance WHERE user_id = 900001' 2>/dev/null || true)" == "1" ]]; do
    attempts=$((attempts - 1))
    [[ "$attempts" -gt 0 ]] || return 1
    sleep 1
  done

  python3 "$SCRIPT_DIR/mock_user_service.py" --port 0 --port-file "$FIXTURE_ROOT/user.port" \
    >"$FIXTURE_ROOT/user.log" 2>&1 &
  USER_PID=$!
  until [[ -s "$FIXTURE_ROOT/user.port" ]]; do
    kill -0 "$USER_PID" 2>/dev/null
    sleep 0.01
  done
  USER_PORT="$(cat "$FIXTURE_ROOT/user.port")"

  java -jar appAssets/target/appAssets.jar \
    --server.port=0 \
    --spring.datasource.url="jdbc:mysql://127.0.0.1:$MYSQL_PORT/appAssets?useSSL=false&allowPublicKeyRetrieval=true&serverTimezone=UTC" \
    --spring.datasource.username=root --spring.datasource.password="$MYSQL_PASSWORD" \
    --spring.redis.host=127.0.0.1 --spring.redis.port="$REDIS_PORT" --spring.redis.password="$REDIS_PASSWORD" \
    --spring.cloud.nacos.discovery.enabled=false --spring.cloud.discovery.enabled=false \
    --appUser.ribbon.listOfServers="127.0.0.1:$USER_PORT" --ribbon.eureka.enabled=false \
    --ribbon.ConnectTimeout=5000 --ribbon.ReadTimeout=5000 \
    >"$FIXTURE_ROOT/appassets.log" 2>&1 &
  ASSETS_PID=$!
  ASSETS_PORT="$(wait_for_spring_port "$FIXTURE_ROOT/appassets.log" "$ASSETS_PID")"

  wait_for_http "http://127.0.0.1:$ASSETS_PORT/assets/balance/$PAYER_ID" "$FIXTURE_ROOT/appassets.log"

  PAYMENT_ASSETS_PORT="$ASSETS_PORT"
  if [[ "${MOBILEPAY_ACCEPTANCE_DROP_FIRST_ASSETS_RESPONSE:-false}" == "true" ]]; then
    python3 "$SCRIPT_DIR/lib/drop_first_response_proxy.py" --upstream-port "$ASSETS_PORT" \
      --port-file "$FIXTURE_ROOT/assets-proxy.port" >"$FIXTURE_ROOT/assets-proxy.log" 2>&1 &
    ASSETS_PROXY_PID=$!
    until [[ -s "$FIXTURE_ROOT/assets-proxy.port" ]]; do
      kill -0 "$ASSETS_PROXY_PID" 2>/dev/null
      sleep 0.01
    done
    PAYMENT_ASSETS_PORT="$(cat "$FIXTURE_ROOT/assets-proxy.port")"
  fi

  if [[ "${MOBILEPAY_ACCEPTANCE_ASSETS_ONLY:-false}" == "true" ]]; then
    return
  fi

  java -jar appPayment/target/appPayment.jar \
    --server.port=0 \
    --spring.datasource.url="jdbc:mysql://127.0.0.1:$MYSQL_PORT/mobilepay?useSSL=false&allowPublicKeyRetrieval=true&serverTimezone=UTC" \
    --spring.datasource.username=root --spring.datasource.password="$MYSQL_PASSWORD" \
    --spring.redis.host=127.0.0.1 --spring.redis.port="$REDIS_PORT" --spring.redis.password="$REDIS_PASSWORD" \
    --spring.cloud.nacos.discovery.enabled=false --spring.cloud.discovery.enabled=false \
    --appAssets.ribbon.listOfServers="127.0.0.1:$PAYMENT_ASSETS_PORT" \
    --appUser.ribbon.listOfServers="127.0.0.1:$USER_PORT" --ribbon.eureka.enabled=false \
    --ribbon.ConnectTimeout=5000 --ribbon.ReadTimeout=5000 \
    --payment.recovery.manual-enabled="${MOBILEPAY_ACCEPTANCE_RECOVERY_MANUAL_ENABLED:-false}" \
    --payment.recovery.enabled="${MOBILEPAY_ACCEPTANCE_RECOVERY_ENABLED:-true}" \
    --payment.recovery.stuck-after-ms="${MOBILEPAY_ACCEPTANCE_RECOVERY_STUCK_MS:-60000}" \
    --payment.recovery.lease-ms="${MOBILEPAY_ACCEPTANCE_RECOVERY_LEASE_MS:-30000}" \
    --payment.recovery.batch-size="${MOBILEPAY_ACCEPTANCE_RECOVERY_BATCH_SIZE:-50}" \
    --payment.recovery.scan-interval-ms="${MOBILEPAY_ACCEPTANCE_RECOVERY_SCAN_INTERVAL_MS:-30000}" \
    --payment.observability.snapshot-enabled="${MOBILEPAY_ACCEPTANCE_OBSERVABILITY_SNAPSHOT_ENABLED:-false}" \
    >"$FIXTURE_ROOT/payment.log" 2>&1 &
  PAYMENT_PID=$!
  PAYMENT_PORT="$(wait_for_spring_port "$FIXTURE_ROOT/payment.log" "$PAYMENT_PID")"

  wait_for_http "http://127.0.0.1:$PAYMENT_PORT/v3/api-docs" "$FIXTURE_ROOT/payment.log"

  if [[ "${MOBILEPAY_ACCEPTANCE_GATEWAY_ENABLED:-false}" == "true" ]]; then
    sed -e "s/PAYMENT_PORT/$PAYMENT_PORT/g" -e "s/REDIS_PORT/$REDIS_PORT/g" \
      "$SCRIPT_DIR/gateway-application.yml.template" \
      >"$FIXTURE_ROOT/gateway-application.yml"
    java -jar gateway/target/gateway.jar \
      --server.port=0 \
      --spring.cloud.bootstrap.enabled=false \
      --spring.config.location="file:$FIXTURE_ROOT/gateway-application.yml" \
      >"$FIXTURE_ROOT/gateway.log" 2>&1 &
    GATEWAY_PID=$!
    GATEWAY_PORT="$(wait_for_spring_port "$FIXTURE_ROOT/gateway.log" "$GATEWAY_PID")"
  fi
}

exercise_v1_payment() {
  local token="eyJhbGciOiJIUzI1NiJ9.eyJ1c2VySWQiOjkwMDAwMSwicm9sZSI6InVzZXIiLCJ0b2tlblR5cGUiOiJhY2Nlc3NfdG9rZW4iLCJzdWIiOiI5MDAwMDEiLCJpYXQiOjE3MjUxNDg4MDAsImV4cCI6NDEwMjQ0NDgwMH0.cLWFPFlWLnBck1XXtFvuL4Ha4B_BbmQj-7kR6HfWJ2s"
  HTTP_STATUS="$(curl --silent --show-error -o "$FIXTURE_ROOT/response.json" -w '%{http_code}' \
    -X POST "http://127.0.0.1:$PAYMENT_PORT/payment/confirm" \
    -H "Authorization: Bearer $token" -H 'Content-Type: application/json' \
    --data '{"targetId":700001,"targetName":"Acceptance Merchant","targetType":2,"actualAmount":"25.00","type":2,"bizCategory":1}')"
}

assert_v1_payment_outcome() {
  [[ "$HTTP_STATUS" == "200" ]]
  jq -e '
    .code == 200 and
    .message == "支付成功" and
    .data.amount == "25.00" and
    .data.balanceAfter == "75.00" and
    .data.type == 2 and
    .data.bizCategory == 1 and
    .data.targetId == 700001 and
    .data.targetName == "Acceptance Merchant" and
    .data.targetType == 2 and
    (.data.completeTime | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\\.[0-9]+)?$")) and
    (.data.transactionId | test("^T[0-9A-F]+$"))
  ' "$FIXTURE_ROOT/response.json" >/dev/null

  [[ "$(mysql_query appAssets 'SELECT balance FROM user_balance WHERE user_id = 900001')" == "75.00" ]]
  [[ "$(mysql_query appAssets 'SELECT COUNT(*) FROM transfer_record WHERE user_id = 900001')" == "1" ]]
  [[ "$(mysql_query mobilepay 'SELECT COUNT(*) FROM receipt_transaction WHERE payer_id = 900001')" == "1" ]]
  echo "PASS: v1 payment returned success, debited once, and persisted one Asset Ledger Entry (transfer_record) and one receipt"
}
