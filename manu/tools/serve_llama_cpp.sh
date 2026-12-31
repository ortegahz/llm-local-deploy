#!/usr/bin/env bash
# 起 llama.cpp 推理服务（OpenAI 兼容口）。单机单服务（AGENTS.md 铁律八）。
#
# 内部顺序（任何一步不过就停，不自作主张下载 / 编译）：
#   1) 资源闸门 manu/tools/resource_gate.sh   不过 ⇒ 退出码 3
#   2) 二进制与模型文件存在性                 缺 ⇒ 退出码 4
#   3) 端口空闲                              占 ⇒ 退出码 5
#   4) 启动：默认常驻（setsid nohup + pidfile + 日志落 logs/）；--foreground 则前台 exec
#
# 用法：
#   bash manu/tools/serve_llama_cpp.sh --model models/x.gguf [--port 8080] [--ctx 4096]
#        [--threads 4] [--alias local-chat] [--host 127.0.0.1] [--foreground]
# 二进制定位：环境变量 LLAMA_SERVER_BIN 优先，否则 PATH 里的 llama-server。
# 退出码：0 起好 / 2 用法或参数越界 / 3 资源闸门拒绝 / 4 缺二进制或模型 / 5 端口被占 / 6 启动后进程立刻退出
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

MODEL=""; PORT=8080; CTX=4096; THREADS=4; ALIAS=""; HOST=127.0.0.1; FOREGROUND=0
while [ $# -gt 0 ]; do
  case "$1" in
    --model) MODEL="${2:-}"; shift 2 ;;
    --port) PORT="${2:-}"; shift 2 ;;
    --ctx) CTX="${2:-}"; shift 2 ;;
    --threads) THREADS="${2:-}"; shift 2 ;;
    --alias) ALIAS="${2:-}"; shift 2 ;;
    --host) HOST="${2:-}"; shift 2 ;;
    --foreground) FOREGROUND=1; shift ;;
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    *) echo "未知参数：$1" >&2; echo "用法见：bash $0 --help" >&2; exit 2 ;;
  esac
done

is_int() { case "$1" in ''|*[!0-9]*) return 1 ;; *) return 0 ;; esac; }

[ -n "$MODEL" ] || { echo "缺 --model <gguf 路径>" >&2; exit 2; }
is_int "$PORT" && [ "$PORT" -ge 1 ] && [ "$PORT" -le 65535 ] || { echo "--port 非法：$PORT" >&2; exit 2; }
is_int "$CTX" && [ "$CTX" -ge 128 ] || { echo "--ctx 非法（需 ≥128）：$CTX" >&2; exit 2; }
is_int "$THREADS" && [ "$THREADS" -ge 1 ] || { echo "--threads 非法：$THREADS" >&2; exit 2; }
if [ "$THREADS" -gt 4 ]; then
  echo "🔴 --threads=$THREADS 超过上限 4（铁律二：禁止按 nproc 扇出）" >&2
  exit 2
fi

# 1) 资源闸门
if ! bash "$SCRIPT_DIR/resource_gate.sh"; then
  echo "🔴 资源闸门拒绝，不起服务（先降级方案或问用户）" >&2
  exit 3
fi

# 2) 二进制 + 模型
BIN="${LLAMA_SERVER_BIN:-}"
if [ -z "$BIN" ]; then BIN="$(command -v llama-server || true)"; fi
if [ -z "$BIN" ] || [ ! -x "$BIN" ]; then
  echo "🔴 找不到 llama-server（LLAMA_SERVER_BIN 未设且 PATH 里没有）" >&2
  echo "   装法候选见 CMDS.md「装推理引擎」；⛔ 本脚本不会自动下载 / 编译" >&2
  exit 4
fi
if [ ! -f "$MODEL" ]; then
  echo "🔴 模型文件不存在：$MODEL" >&2
  exit 4
fi

# 3) 端口
port_busy() {
  if command -v ss >/dev/null 2>&1; then
    ss -ltnH 2>/dev/null | awk '{print $4}' | sed 's/.*://' | grep -qx "$PORT" && return 0
    return 1
  fi
  python3 - "$PORT" <<'PY'
import socket, sys
s = socket.socket()
try:
    s.bind(("127.0.0.1", int(sys.argv[1])))
except OSError:
    sys.exit(0)   # 被占
finally:
    s.close()
sys.exit(1)       # 空闲
PY
}
if port_busy; then
  echo "🔴 端口 $PORT 已被占用；换端口或先 bash manu/tools/stop_server.sh --pidfile logs/llm_server_${PORT}.pid" >&2
  exit 5
fi

mkdir -p "$REPO_ROOT/logs"
LOG="$REPO_ROOT/logs/llm_server_${PORT}.log"
PIDFILE="$REPO_ROOT/logs/llm_server_${PORT}.pid"

export OMP_NUM_THREADS="$THREADS" MKL_NUM_THREADS="$THREADS" OPENBLAS_NUM_THREADS="$THREADS"

ARGS=(--host "$HOST" --port "$PORT" --model "$MODEL" --ctx-size "$CTX" --threads "$THREADS" --parallel 1)
[ -n "$ALIAS" ] && ARGS+=(--alias "$ALIAS")

echo "== serve_llama_cpp =="
echo "bin    : $BIN"
echo "model  : $MODEL"
echo "listen : http://$HOST:$PORT"
echo "ctx    : $CTX   threads : $THREADS   parallel : 1"
echo "alias  : ${ALIAS:-<未设，用模型名>}"

if [ "$FOREGROUND" -eq 1 ]; then
  echo "模式   : 前台（Ctrl-C 即停）"
  exec "$BIN" "${ARGS[@]}"
fi

echo "日志   : $LOG"
echo "pidfile: $PIDFILE"
setsid nohup "$BIN" "${ARGS[@]}" > "$LOG" 2>&1 < /dev/null &
SRV_PID=$!
echo "$SRV_PID" > "$PIDFILE"
sleep 2
if [ ! -d "/proc/$SRV_PID" ]; then
  echo "❌ 启动后进程立刻退出，末 20 行日志：" >&2
  tail -n 20 "$LOG" >&2 2>/dev/null || true
  exit 6
fi
echo "✅ 已起 pid=$SRV_PID"
echo "下一步：python3 manu/tools/healthcheck.py --base-url http://127.0.0.1:$PORT"
echo "下线  ：bash manu/tools/stop_server.sh --pidfile logs/llm_server_${PORT}.pid"
exit 0
