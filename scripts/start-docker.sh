#!/usr/bin/env bash
# Docker 方式启动 MobilePay（可选）
set -euo pipefail

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$BASE_DIR"

missing=()
for jar in appUser appassets payment admin user gateway; do
  if [[ ! -f "${BASE_DIR}/${jar}/target/${jar}.jar" ]]; then
    missing+=("${jar}")
  fi
done

if [[ ${#missing[@]} -gt 0 ]]; then
  echo "[ERROR] 以下模块缺少 jar，请先编译:"
  for m in "${missing[@]}"; do
    echo "  cd ${BASE_DIR}/${m} && mvn clean package -DskipTests"
  done
  exit 1
fi

echo "使用 Docker Compose 启动 MobilePay..."
docker compose up -d

echo ""
echo "查看状态: docker compose ps"
echo "查看日志: docker compose logs -f"
echo "停止服务: docker compose down"
