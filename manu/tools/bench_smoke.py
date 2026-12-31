#!/usr/bin/env python3
"""单并发冒烟基准：TTFT / 总时长 / 生成 token 数 / tok·s^-1（纯标准库）。

口径（写进报告，缺一不可）：
  base_url / model / prompts 路径 + md5 / n / max_tokens / temperature / top_p / concurrency=1
🔴 只做**单并发**：多并发数字与本基线不可比（AGENTS.md 铁律五、十一）。
🔴 报告里的数字必须连同 ctx / 线程 / 量化档一起引用（本脚本看不到服务端参数，需人工补进汇报）。

用法：
    python3 manu/tools/bench_smoke.py --base-url http://127.0.0.1:8080 --model local-chat \
        --prompts manu/eval/smoke_prompts.jsonl --n 5 --max-tokens 64 \
        --out runs/bench/20261231_101500.json
退出码：0 全部成功 / 1 有失败 / 2 用法或输入错误
"""
from __future__ import annotations

import argparse
import hashlib
import json
import pathlib
import statistics
import sys
import time
import urllib.error
import urllib.request

# 只打本机回环 ⇒ 绕过代理（见 healthcheck.py 里的实测说明）
OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}))


def load_prompts(path: pathlib.Path) -> list[dict]:
    rows: list[dict] = []
    for lineno, raw in enumerate(path.read_text(encoding="utf-8").splitlines(), start=1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        try:
            obj = json.loads(line)
        except json.JSONDecodeError as exc:
            raise SystemExit(f"[输入错误] {path}:{lineno} 不是合法 JSON：{exc}")
        prompt = obj.get("prompt")
        if not isinstance(prompt, str) or not prompt.strip():
            raise SystemExit(f"[输入错误] {path}:{lineno} 缺字符串字段 prompt")
        rows.append({"id": str(obj.get("id", f"line{lineno}")), "prompt": prompt})
    if not rows:
        raise SystemExit(f"[输入错误] {path} 里没有可用 prompt")
    return rows


def stream_once(base: str, model: str, prompt: str, max_tokens: int, timeout: float) -> dict:
    """发一次流式 chat，返回测量结果；失败抛异常。"""
    payload = {
        "model": model,
        "messages": [{"role": "user", "content": prompt}],
        "max_tokens": max_tokens,
        "temperature": 0,
        "top_p": 1,
        "stream": True,
        "stream_options": {"include_usage": True},
    }
    req = urllib.request.Request(
        f"{base}/v1/chat/completions",
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json", "Accept": "text/event-stream"},
    )
    t0 = time.perf_counter()
    t_first: float | None = None
    chunks = 0
    usage: dict | None = None
    text_parts: list[str] = []
    with OPENER.open(req, timeout=timeout) as resp:
        for raw in resp:
            line = raw.decode("utf-8", "replace").strip()
            if not line or not line.startswith("data:"):
                continue
            data = line[len("data:") :].strip()
            if data == "[DONE]":
                break
            try:
                obj = json.loads(data)
            except json.JSONDecodeError:
                continue
            if obj.get("usage"):
                usage = obj["usage"]
            for choice in obj.get("choices", []):
                delta = choice.get("delta") or {}
                content = delta.get("content")
                if content:
                    if t_first is None:
                        t_first = time.perf_counter()
                    chunks += 1
                    text_parts.append(content)
    t_end = time.perf_counter()
    if t_first is None:
        raise RuntimeError("流式响应里没有任何 content delta")
    completion_tokens = None
    tokens_src = "chunk_count"
    if usage and isinstance(usage.get("completion_tokens"), int):
        completion_tokens = int(usage["completion_tokens"])
        tokens_src = "usage"
    else:
        completion_tokens = chunks
    gen_s = max(t_end - t_first, 1e-9)
    return {
        "ttft_s": round(t_first - t0, 4),
        "total_s": round(t_end - t0, 4),
        "gen_s": round(gen_s, 4),
        "completion_tokens": completion_tokens,
        "tokens_src": tokens_src,
        "tok_per_s": round(completion_tokens / gen_s, 3),
        "text_preview": "".join(text_parts)[:120],
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="单并发冒烟基准")
    ap.add_argument("--base-url", required=True)
    ap.add_argument("--model", required=True, help="模型名 / alias（需与 /v1/models 里一致）")
    ap.add_argument("--prompts", default="manu/eval/smoke_prompts.jsonl")
    ap.add_argument("--n", type=int, default=0, help="取前 n 条；0 = 全部")
    ap.add_argument("--max-tokens", type=int, default=64)
    ap.add_argument("--timeout", type=float, default=180.0)
    ap.add_argument("--out", default="", help="报告 JSON 落盘路径（建议 runs/bench/<ts>.json）")
    args = ap.parse_args()

    if args.max_tokens < 1:
        print("[用法错误] --max-tokens 必须 ≥ 1", file=sys.stderr)
        return 2
    prompts_path = pathlib.Path(args.prompts)
    if not prompts_path.is_file():
        print(f"[输入错误] 找不到 prompts 文件：{prompts_path}", file=sys.stderr)
        return 2
    rows = load_prompts(prompts_path)
    if args.n and args.n > 0:
        rows = rows[: args.n]
    prompts_md5 = hashlib.md5(prompts_path.read_bytes()).hexdigest()

    base = args.base_url.rstrip("/")
    records: list[dict] = []
    n_fail = 0
    for row in rows:
        rec = {"id": row["id"], "prompt_chars": len(row["prompt"])}
        try:
            rec.update(stream_once(base, args.model, row["prompt"], args.max_tokens, args.timeout))
            rec["ok"] = True
            rec["error"] = None
        except Exception as exc:  # noqa: BLE001 - 冒烟要把失败记进报告
            rec.update(
                {
                    "ok": False,
                    "error": f"{type(exc).__name__}: {exc}",
                    "ttft_s": None,
                    "total_s": None,
                    "gen_s": None,
                    "completion_tokens": None,
                    "tokens_src": None,
                    "tok_per_s": None,
                    "text_preview": "",
                }
            )
            n_fail += 1
        records.append(rec)
        flag = "ok " if rec["ok"] else "FAIL"
        print(
            f"# [{flag}] {rec['id']}: ttft={rec.get('ttft_s')}s total={rec.get('total_s')}s "
            f"tokens={rec.get('completion_tokens')}({rec.get('tokens_src')}) "
            f"tok/s={rec.get('tok_per_s')} {rec.get('error') or ''}"
        )

    ok_recs = [r for r in records if r["ok"]]
    summary = {
        "n_total": len(records),
        "n_ok": len(ok_recs),
        "n_fail": n_fail,
        "ttft_s_median": round(statistics.median([r["ttft_s"] for r in ok_recs]), 4) if ok_recs else None,
        "total_s_median": round(statistics.median([r["total_s"] for r in ok_recs]), 4) if ok_recs else None,
        "tok_per_s_median": round(statistics.median([r["tok_per_s"] for r in ok_recs]), 3) if ok_recs else None,
    }
    report = {
        "schema": "bench_smoke/1",
        "generated_at": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
        "base_url": base,
        "model": args.model,
        "prompts_path": str(prompts_path),
        "prompts_md5": prompts_md5,
        "n": len(records),
        "max_tokens": args.max_tokens,
        "temperature": 0,
        "top_p": 1,
        "concurrency": 1,
        "server_params_note": "ctx / threads / 量化档 / 模型文件 md5 需人工补齐后才可写进 memory",
        "records": records,
        "summary": summary,
    }
    text = json.dumps(report, ensure_ascii=False, indent=2)
    if args.out:
        out_path = pathlib.Path(args.out)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(text + "\n", encoding="utf-8")
        print(f"# 报告已写：{out_path}")
        print(f"# summary: {json.dumps(summary, ensure_ascii=False)}")
    else:
        print(text)
    return 1 if n_fail else 0


if __name__ == "__main__":
    sys.exit(main())
