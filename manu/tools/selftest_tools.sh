#!/usr/bin/env bash
# 工具链自检：用 mock OpenAI 服务验证 healthcheck.py / bench_smoke.py / stop_server.sh 本身是否正确。
# 🔴 这是**工具自检**，不是模型基准：mock 吐出的 tok/s、TTFT 严禁写进 memory 当性能结论。
# 用法：bash manu/tools/selftest_tools.sh [port]
# 退出码：0 全绿 / 1 有失败 / 2 用法错误
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
PORT="${1:-18080}"
case "$PORT" in ''|*[!0-9]*) echo "用法：bash $0 [port]" >&2; exit 2 ;; esac

mkdir -p "$REPO_ROOT/logs" "$REPO_ROOT/runs/bench"
LOG="$REPO_ROOT/logs/mock_selftest_${PORT}.log"
PIDFILE="$REPO_ROOT/logs/mock_selftest_${PORT}.pid"
OUT="$REPO_ROOT/runs/bench/_selftest.json"

echo "== 工具链自检（mock，port=$PORT）=="
setsid nohup python3 "$SCRIPT_DIR/mock_openai_server.py" --port "$PORT" --model mock-model --token-delay 0.02 \
  > "$LOG" 2>&1 < /dev/null &
echo $! > "$PIDFILE"
sleep 1

rc=0
echo "-- healthcheck"
python3 "$SCRIPT_DIR/healthcheck.py" --base-url "http://127.0.0.1:$PORT" --model mock-model --timeout 10 || rc=1

echo "-- bench_smoke"
python3 "$SCRIPT_DIR/bench_smoke.py" \
  --base-url "http://127.0.0.1:$PORT" --model mock-model \
  --prompts "$REPO_ROOT/manu/eval/smoke_prompts.jsonl" --n 5 --max-tokens 8 \
  --out "$OUT" || rc=1

echo "-- stop_server"
bash "$SCRIPT_DIR/stop_server.sh" --pidfile "$PIDFILE" || rc=1

if [ "$rc" -eq 0 ]; then
  echo "✅ 工具链自检全绿（报告：$OUT；mock 数字不是性能结论）"
else
  echo "❌ 工具链自检有失败项（看上面输出；mock 日志：$LOG）"
fi
exit "$rc"
