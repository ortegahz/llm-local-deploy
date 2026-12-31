#!/usr/bin/env bash
# 起 vLLM OpenAI 兼容服务。**仅 GPU 机器可用**；本机无 GPU ⇒ 直接拒绝（退出码 3）。
# 用法：
#   bash manu/tools/serve_vllm.sh --model <hf_id_or_path> [--port 8000] [--max-model-len 4096]
#        [--gpu-mem-util 0.85] [--foreground]
# 退出码：0 起好 / 2 用法或参数越界 / 3 无 GPU 或资源闸门拒绝 / 4 缺 vllm / 5 端口被占 / 6 启动后立刻退出
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

MODEL=""; PORT=8000; MAXLEN=4096; GPU_UTIL="0.85"; FOREGROUND=0
while [ $# -gt 0 ]; do
  case "$1" in
    --model) MODEL="${2:-}"; shift 2 ;;
    --port) PORT="${2:-}"; shift 2 ;;
    --max-model-len) MAXLEN="${2:-}"; shift 2 ;;
    --gpu-mem-util) GPU_UTIL="${2:-}"; shift 2 ;;
    --foreground) FOREGROUND=1; shift ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    *) echo "未知参数：$1" >&2; exit 2 ;;
  esac
done

is_int() { case "$1" in ''|*[!0-9]*) return 1 ;; *) return 0 ;; esac; }
[ -n "$MODEL" ] || { echo "缺 --model <hf_id_or_path>" >&2; exit 2; }
is_int "$PORT" && [ "$PORT" -ge 1 ] && [ "$PORT" -le 65535 ] || { echo "--port 非法：$PORT" >&2; exit 2; }
is_int "$MAXLEN" && [ "$MAXLEN" -ge 128 ] || { echo "--max-model-len 非法：$MAXLEN" >&2; exit 2; }

if ! command -v nvidia-smi >/dev/null 2>&1; then
  echo "🔴 本机无 GPU（nvidia-smi 不存在）⇒ vLLM 不适用；CPU 推理请用 serve_llama_cpp.sh" >&2
  exit 3
fi

if ! bash "$SCRIPT_DIR/resource_gate.sh"; then
  echo "🔴 资源闸门拒绝，不起服务" >&2
  exit 3
fi

if ! python3 -c 'import vllm' >/dev/null 2>&1; then
  echo "🔴 python3 里没有 vllm 模块（本机当前无 pip，见 manu/memory/env_host_20261231.md）" >&2
  echo "   ⛔ 本脚本不会自动安装" >&2
  exit 4
fi

if command -v ss >/dev/null 2>&1 && ss -ltnH 2>/dev/null | awk '{print $4}' | sed 's/.*://' | grep -qx "$PORT"; then
  echo "🔴 端口 $PORT 已被占用" >&2
  exit 5
fi

mkdir -p "$REPO_ROOT/logs"
LOG="$REPO_ROOT/logs/vllm_server_${PORT}.log"
PIDFILE="$REPO_ROOT/logs/vllm_server_${PORT}.pid"

export OMP_NUM_THREADS=4 MKL_NUM_THREADS=4 OPENBLAS_NUM_THREADS=4
ARGS=(--model "$MODEL" --port "$PORT" --max-model-len "$MAXLEN" --gpu-memory-utilization "$GPU_UTIL")

echo "== serve_vllm =="
echo "model  : $MODEL"
echo "listen : http://127.0.0.1:$PORT"
echo "maxlen : $MAXLEN   gpu_mem_util : $GPU_UTIL   OMP threads : 4"

if [ "$FOREGROUND" -eq 1 ]; then
  echo "模式   : 前台"
  exec python3 -m vllm.entrypoints.openai.api_server "${ARGS[@]}"
fi

echo "日志   : $LOG"
setsid nohup python3 -m vllm.entrypoints.openai.api_server "${ARGS[@]}" > "$LOG" 2>&1 < /dev/null &
SRV_PID=$!
echo "$SRV_PID" > "$PIDFILE"
sleep 3
if [ ! -d "/proc/$SRV_PID" ]; then
  echo "❌ 启动后进程立刻退出，末 20 行日志：" >&2
  tail -n 20 "$LOG" >&2 2>/dev/null || true
  exit 6
fi
echo "✅ 已起 pid=$SRV_PID（vLLM 首次加载权重可能需要数十秒，再跑 healthcheck）"
echo "下一步：python3 manu/tools/healthcheck.py --base-url http://127.0.0.1:$PORT --timeout 180"
echo "下线  ：bash manu/tools/stop_server.sh --pidfile logs/vllm_server_${PORT}.pid"
exit 0
