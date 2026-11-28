#!/usr/bin/env bash
# MobilePay 一键启动：在 tmux 会话中为每个模块开一个窗口
set -euo pipefail

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SESSION="mobilepay"
LOG_DIR="${BASE_DIR}/logs"
JAVA_OPTS="${JAVA_OPTS:--Xms256m -Xmx512m}"

mkdir -p "$LOG_DIR"

# 模块定义：名称|目录|jar|额外 JVM 参数
MODULES=(
  "appUser|appUser|appUser.jar|"
  "appassets|appassets|appassets.jar|"
  "payment|payment|payment.jar|"
  "admin|admin|admin.jar|"
  "user|user|user.jar|--spring.config.additional-location=file:${BASE_DIR}/config/user-application.yml"
  "gateway|gateway|gateway.jar|"
)

start_module() {
  local name="$1"
  local dir="$2"
  local jar="$3"
  local extra="$4"
  local module_dir="${BASE_DIR}/${dir}"
  local jar_path="${module_dir}/target/${jar}"

  if [[ ! -f "$jar_path" ]]; then
    echo "[ERROR] ${name}: jar 不存在 -> ${jar_path}"
    echo "        请先在该模块目录执行: mvn clean package -DskipTests"
    return 1
  fi

  local cmd="cd '${module_dir}' && java ${JAVA_OPTS} -jar target/${jar} ${extra} 2>&1 | tee -a '${LOG_DIR}/${name}.log'"
  tmux send-keys -t "${SESSION}:${name}" "$cmd" C-m
}

if tmux has-session -t "$SESSION" 2>/dev/null; then
  echo "tmux 会话 '${SESSION}' 已存在。"
  echo "  附加: tmux attach -t ${SESSION}"
  echo "  重启: ${BASE_DIR}/scripts/stop-all.sh && ${BASE_DIR}/scripts/start-all.sh"
  exit 0
fi

echo "创建 tmux 会话: ${SESSION}"
tmux new-session -d -s "$SESSION" -n "appUser" -c "${BASE_DIR}"

first=true
for entry in "${MODULES[@]}"; do
  IFS='|' read -r name dir jar extra <<< "$entry"
  if $first; then
    tmux rename-window -t "${SESSION}:0" "$name"
    first=false
  else
    tmux new-window -t "$SESSION" -n "$name" -c "${BASE_DIR}/${dir}"
  fi
done

echo "等待窗口创建..."
sleep 1

for entry in "${MODULES[@]}"; do
  IFS='|' read -r name dir jar extra <<< "$entry"
  echo "启动 ${name}..."
  start_module "$name" "$dir" "$jar" "$extra"
  sleep 2
done

echo ""
echo "=========================================="
echo " MobilePay 全部模块已启动"
echo "=========================================="
echo " tmux 会话:  ${SESSION}"
echo " 附加查看:   tmux attach -t ${SESSION}"
echo " 切换窗口:   Ctrl+b 然后按 n/p 或数字键"
echo " 停止全部:   ${BASE_DIR}/scripts/stop-all.sh"
echo ""
echo " 服务端口:"
echo "   appUser   -> 8081"
echo "   gateway   -> 8082"
echo "   appassets -> 8083"
echo "   payment   -> 8084"
echo "   user      -> 8085"
echo "   admin     -> 8091"
echo ""
echo " 日志目录:   ${LOG_DIR}/"
echo "=========================================="
