#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$REPO_ROOT"

bash "$SCRIPT_DIR/schema-consistency.sh"
mvn -pl gateway -Dtest=PaymentV2RouteTest,RequestResponseLoggingFilterTest test

MOBILEPAY_MAVEN_REPO="${MOBILEPAY_MAVEN_REPO:-$HOME/.m2/repository}"
export MOBILEPAY_MAVEN_REPO

mvn -Dmaven.repo.local="$MOBILEPAY_MAVEN_REPO" -pl gateway,appAssets,appPayment -am test -DskipTests
for module in gateway appAssets appPayment; do
  mvn -Dmaven.repo.local="$MOBILEPAY_MAVEN_REPO" -f "$module/pom.xml" \
    org.apache.maven.plugins:maven-jar-plugin:2.4:jar \
    org.springframework.boot:spring-boot-maven-plugin:2.3.4.RELEASE:repackage \
    -DskipTests
done
export MOBILEPAY_ACCEPTANCE_SKIP_BUILD=true

for suite in \
  run.sh \
  funds-mutation.sh \
  payment-v2-gateway.sh \
  payment-v2.sh \
  payment-v2-contract.sh \
  payment-v2-concurrency.sh \
  payment-v2-recovery.sh \
  payment-v2-leased-recovery.sh \
  payment-v2-observability.sh
do
  echo "=== $suite ==="
  bash "$SCRIPT_DIR/$suite"
done

echo 'PASS: payment v2 release-readiness suite'
