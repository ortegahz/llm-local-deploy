#!/usr/bin/env bash
# 按 pidfile 幂等下线本地推理服务；只杀自己起的进程（AGENTS.md 铁律十）。
# 用法：bash manu/tools/stop_server.sh --pidfile logs/llm_server_8080.pid [--timeout 10]
# 退出码：0 已停 / 本来就没在跑 / 1 拒绝（pidfile 指向的不是本工程的服务）/ 2 用法错误
set -uo pipefail

PIDFILE=""
TIMEOUT=10
while [ $# -gt 0 ]; do
  case "$1" in
    --pidfile) PIDFILE="${2:-}"; shift 2 ;;
    --timeout) TIMEOUT="${2:-10}"; shift 2 ;;
    -h|--help) sed -n '2,6p' "$0"; exit 0 ;;
    *) echo "用法：bash $0 --pidfile <path> [--timeout 秒]" >&2; exit 2 ;;
  esac
done
[ -n "$PIDFILE" ] || { echo "用法：bash $0 --pidfile <path> [--timeout 秒]" >&2; exit 2; }

if [ ! -f "$PIDFILE" ]; then
  echo "无 pidfile：$PIDFILE（服务可能没在跑）⇒ 视为已停"
  exit 0
fi

PID="$(tr -d '[:space:]' < "$PIDFILE")"
case "$PID" in
  ''|*[!0-9]*) echo "pidfile 内容不是数字：$PIDFILE" >&2; exit 2 ;;
esac

if [ ! -d "/proc/$PID" ]; then
  echo "进程 $PID 已不存在 ⇒ 清理 pidfile"
  rm -f "$PIDFILE"
  exit 0
fi

CMDLINE="$(tr '\0' ' ' < "/proc/$PID/cmdline" 2>/dev/null || true)"
case "$CMDLINE" in
  *llama-server*|*llama-cpp*|*vllm*|*api_server*|*ollama*|*mock_openai_server*)
    ;;
  *)
    echo "🔴 拒绝：pid=$PID 的 cmdline 不含推理服务关键字，疑似不是本工程起的进程：" >&2
    echo "    $CMDLINE" >&2
    exit 1
    ;;
esac

echo "停止 pid=$PID（$CMDLINE）"
kill -TERM "$PID" 2>/dev/null || true
waited=0
while [ -d "/proc/$PID" ] && [ "$waited" -lt "$TIMEOUT" ]; do
  sleep 1
  waited=$((waited + 1))
done
if [ -d "/proc/$PID" ]; then
  echo "TERM 后 ${TIMEOUT}s 仍未退出 ⇒ KILL"
  kill -KILL "$PID" 2>/dev/null || true
  sleep 1
fi
if [ -d "/proc/$PID" ]; then
  echo "❌ 进程 $PID 仍存活，请人工检查" >&2
  exit 1
fi
rm -f "$PIDFILE"
echo "✅ 已停（等待 ${waited}s）"
exit 0
