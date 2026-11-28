#!/usr/bin/env bash
# MobilePay 一键停止
set -euo pipefail

SESSION="mobilepay"
BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"

stop_by_port() {
  local port="$1"
  local pid
  pid=$(lsof -ti ":${port}" 2>/dev/null || true)
  if [[ -n "$pid" ]]; then
    echo "停止端口 ${port} 上的进程 (PID: ${pid})"
    kill $pid 2>/dev/null || true
  fi
}

if tmux has-session -t "$SESSION" 2>/dev/null; then
  echo "关闭 tmux 会话: ${SESSION}"
  tmux kill-session -t "$SESSION"
fi

echo "清理残留 Java 进程..."
for port in 8081 8082 8083 8084 8085 8091; do
  stop_by_port "$port"
done

# 兜底：按 jar 名匹配
pkill -f "${BASE_DIR}/.*/target/.*\.jar" 2>/dev/null || true

echo "MobilePay 已全部停止。"
