#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
CONTAINER="mobilepay-schema-consistency-$$-$RANDOM"
PASSWORD="mobilepay-schema-check"

cleanup() {
  docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
}
trap cleanup EXIT INT TERM

docker run --detach --name "$CONTAINER" -e MYSQL_ROOT_PASSWORD="$PASSWORD" \
  mysql:8.0.37 --default-authentication-plugin=mysql_native_password >/dev/null

attempts=90
until docker exec "$CONTAINER" mysql -uroot "-p$PASSWORD" -e 'SELECT 1' >/dev/null 2>&1; do
  attempts=$((attempts - 1))
  [[ "$attempts" -gt 0 ]] || exit 1
  sleep 1
done

mysql_exec() {
  docker exec -i "$CONTAINER" mysql -uroot "-p$PASSWORD" "$@"
}

mysql_exec -e "CREATE DATABASE incremental DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci; CREATE DATABASE complete DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci"
mysql_exec incremental <"$REPO_ROOT/payment/src/main/resources/db/migration/V20260822_02__create_payment_request.sql"
mysql_exec incremental <"$REPO_ROOT/payment/src/main/resources/db/migration/V20260822_03__add_payment_request_recovery_lease.sql"
mysql_exec incremental <"$REPO_ROOT/appassets/src/main/resources/db/migration/V20260822_01__create_funds_mutation.sql"

sed -n '/^CREATE TABLE `payment_request` (/,/) ENGINE=InnoDB/p' "$REPO_ROOT/admin/src/main/resources/mobilepay.sql" | mysql_exec complete
sed -n '/^CREATE TABLE `funds_mutation` (/,/) ENGINE=InnoDB/p' "$REPO_ROOT/admin/src/main/resources/mobilepay.sql" | mysql_exec complete

normalize_create() {
  sed -E 's/ AUTO_INCREMENT=[0-9]+//g; s/CREATE TABLE `(payment_request|funds_mutation)`/CREATE TABLE `TABLE`/; s/[[:space:]]+/ /g'
}

for table in payment_request funds_mutation; do
  incremental="$(mysql_exec --batch --skip-column-names incremental -e "SHOW CREATE TABLE $table" | cut -f2- | normalize_create)"
  complete="$(mysql_exec --batch --skip-column-names complete -e "SHOW CREATE TABLE $table" | cut -f2- | normalize_create)"
  if [[ "$incremental" != "$complete" ]]; then
    echo "Schema mismatch for $table" >&2
    diff -u <(printf '%s\n' "$complete") <(printf '%s\n' "$incremental") || true
    exit 1
  fi
done

echo 'PASS: additive idempotency migrations match the complete schema'
