#!/usr/bin/env bash
# 资源闸门：起推理服务 / 跑评测前必跑（AGENTS.md 铁律一）。
#
# 读数：free -m（available / swap）、/proc/loadavg、nproc、nvidia-smi（若有）。
# 判定：
#   🔴 拒绝（退出码 1）：available < 2048 MB  或  load ≥ nproc  或  GPU 空闲显存 < 2048 MB
#   🟡 警告（退出码 0）：available < 4096 MB  或  swap 使用率 > 50%
#   🟢 放行（退出码 0）：其余
# 用法：bash manu/tools/resource_gate.sh [--json]
# 退出码：0 放行（含 🟡）/ 1 🔴 拒绝 / 2 用法错误
set -uo pipefail

MODE=text
case "${1:-}" in
  --json) MODE=json ;;
  "") ;;
  -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
  *) echo "用法：bash $0 [--json]" >&2; exit 2 ;;
esac

MEM_LINE="$(free -m | awk '/^Mem:/ {print $2" "$3" "$4" "$6" "$7; exit}')"
SWAP_LINE="$(free -m | awk '/^Swap:/ {print $2" "$3" "$4; exit}')"
read -r MEM_TOTAL MEM_USED MEM_FREE MEM_BUFF MEM_AVAIL <<<"$MEM_LINE"
read -r SWAP_TOTAL SWAP_USED SWAP_FREE <<<"$SWAP_LINE"
LOAD1="$(cut -d' ' -f1 /proc/loadavg)"
NPROC="$(nproc)"

SWAP_PCT=0
if [ "${SWAP_TOTAL:-0}" -gt 0 ]; then
  SWAP_PCT=$(( SWAP_USED * 100 / SWAP_TOTAL ))
fi

GPU_PRESENT=0
GPU_LINES=""
GPU_MIN_FREE=""
if command -v nvidia-smi >/dev/null 2>&1; then
  if GPU_LINES="$(nvidia-smi --query-gpu=name,memory.total,memory.used --format=csv,noheader,nounits 2>/dev/null)" && [ -n "$GPU_LINES" ]; then
    GPU_PRESENT=1
    GPU_MIN_FREE="$(awk -F', *' '{f=$2-$3; if (m=="" || f<m) m=f} END {print m}' <<<"$GPU_LINES")"
  fi
fi

RED=0
YELLOW=0
REASONS=()

if [ "${MEM_AVAIL:-0}" -lt 2048 ]; then
  RED=1; REASONS+=("available=${MEM_AVAIL}MB < 2048MB")
elif [ "${MEM_AVAIL:-0}" -lt 4096 ]; then
  YELLOW=1; REASONS+=("available=${MEM_AVAIL}MB < 4096MB（建议降级：更小量化档 / 减 ctx / 减线程）")
fi

if awk -v l="$LOAD1" -v n="$NPROC" 'BEGIN {exit !(l >= n)}'; then
  RED=1; REASONS+=("load1=${LOAD1} ≥ nproc=${NPROC}")
fi

if [ "${SWAP_PCT:-0}" -gt 50 ]; then
  YELLOW=1; REASONS+=("swap 使用率 ${SWAP_PCT}% > 50%（换页会拖垮吞吐）")
fi

if [ "$GPU_PRESENT" -eq 1 ] && [ -n "$GPU_MIN_FREE" ] && [ "$GPU_MIN_FREE" -lt 2048 ]; then
  RED=1; REASONS+=("GPU 空闲显存最小值 ${GPU_MIN_FREE}MB < 2048MB")
fi

if [ "$RED" -eq 1 ]; then VERDICT="RED"; RC=1
elif [ "$YELLOW" -eq 1 ]; then VERDICT="YELLOW"; RC=0
else VERDICT="GREEN"; RC=0
fi

if [ "$MODE" = json ]; then
  reasons_json="[]"
  if [ "${#REASONS[@]}" -gt 0 ]; then
    reasons_json="$(printf '%s\n' "${REASONS[@]}" | python3 -c 'import json,sys; print(json.dumps([l.rstrip("\n") for l in sys.stdin if l.strip()], ensure_ascii=False))')"
  fi
  printf '{"verdict":"%s","mem_total_mb":%s,"mem_used_mb":%s,"mem_available_mb":%s,"swap_total_mb":%s,"swap_used_mb":%s,"swap_used_pct":%s,"load1":%s,"nproc":%s,"gpu_present":%s,"gpu_min_free_mb":%s,"reasons":%s}\n' \
    "$VERDICT" "${MEM_TOTAL:-0}" "${MEM_USED:-0}" "${MEM_AVAIL:-0}" "${SWAP_TOTAL:-0}" "${SWAP_USED:-0}" "${SWAP_PCT:-0}" \
    "$LOAD1" "$NPROC" "$GPU_PRESENT" "${GPU_MIN_FREE:-null}" "$reasons_json"
else
  echo "== resource_gate =="
  echo "mem   : total=${MEM_TOTAL}MB used=${MEM_USED}MB available=${MEM_AVAIL}MB"
  echo "swap  : total=${SWAP_TOTAL}MB used=${SWAP_USED}MB (${SWAP_PCT}%)"
  echo "load  : load1=${LOAD1} nproc=${NPROC}"
  if [ "$GPU_PRESENT" -eq 1 ]; then
    echo "gpu   : 存在；空闲显存最小值=${GPU_MIN_FREE}MB"
    while IFS= read -r line; do [ -n "$line" ] && echo "        $line"; done <<<"$GPU_LINES"
  else
    echo "gpu   : 无（nvidia-smi 不存在）⇒ 走 CPU 推理"
  fi
  echo "判定  : $VERDICT"
  if [ "${#REASONS[@]}" -gt 0 ]; then
    for r in "${REASONS[@]}"; do echo "  - $r"; done
  fi
  if [ "$RED" -eq 1 ]; then
    echo "🔴 拒绝起新重活：先降级方案或问用户（⛔ 不许硬跑）"
  elif [ "$YELLOW" -eq 1 ]; then
    echo "🟡 放行但需在汇报里写明降级项"
  else
    echo "🟢 放行（单个重活）"
  fi
fi
exit "$RC"
