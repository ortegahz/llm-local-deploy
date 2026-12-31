#!/usr/bin/env python3
"""本地推理服务健康检查（纯标准库，无第三方依赖）。

三步：GET /health -> GET /v1/models -> 一次 /v1/chat/completions 冒烟。
/health 缺失（某些引擎没有）只记 SKIP，不算失败；/v1/models 与 chat 冒烟是硬要求。

用法：
    python3 manu/tools/healthcheck.py --base-url http://127.0.0.1:8080 [--model local-chat]
                                     [--timeout 60] [--no-chat]
退出码：0 PASS / 1 FAIL / 2 用法错误
"""
from __future__ import annotations

import argparse
import json
import sys
import urllib.error
import urllib.request

# 🔴 本机实测（2026-12-31）：环境里设了 http_proxy/https_proxy/all_proxy，
#    而 no_proxy 只写了 localhost 与 127.0.0.0/8（urllib 不认 CIDR）⇒ 默认 opener 会把
#    127.0.0.1 的请求丢给代理，拿到 503 假失败。工具只打本机回环，**一律绕过代理**。
OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}))


def _request(url: str, timeout: float, payload: dict | None = None):
    """返回 (status_code, body_text)。HTTP 错误也返回状态码，不抛。"""
    data = None
    headers = {"Accept": "application/json"}
    if payload is not None:
        data = json.dumps(payload).encode("utf-8")
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=data, headers=headers)
    try:
        with OPENER.open(req, timeout=timeout) as resp:
            return resp.status, resp.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as exc:
        return exc.code, exc.read().decode("utf-8", "replace")
    except Exception as exc:  # 连接失败 / 超时 / DNS
        return None, f"{type(exc).__name__}: {exc}"


def main() -> int:
    ap = argparse.ArgumentParser(description="本地推理服务健康检查")
    ap.add_argument("--base-url", required=True, help="例如 http://127.0.0.1:8080")
    ap.add_argument("--model", default="", help="期望的模型名/alias；不给则用 /v1/models 第一个")
    ap.add_argument("--timeout", type=float, default=60.0)
    ap.add_argument("--no-chat", action="store_true", help="只查端点，不发 chat 冒烟")
    ap.add_argument(
        "--prompt",
        default="用一句话说明什么是本地部署。",
        help="冒烟 prompt（默认短句，避免拖时间）",
    )
    args = ap.parse_args()

    base = args.base_url.rstrip("/")
    failures: list[str] = []

    # 1) /health
    status, body = _request(f"{base}/health", args.timeout)
    if status is None:
        print(f"[1/3] GET /health        -> 连接失败：{body}")
        failures.append("服务不可达")
    elif status == 404:
        print("[1/3] GET /health        -> 404 SKIP（该引擎没有 /health）")
    elif 200 <= status < 300:
        print(f"[1/3] GET /health        -> {status} {body[:120]}")
    else:
        print(f"[1/3] GET /health        -> {status} {body[:200]}")
        failures.append(f"/health 返回 {status}")

    # 2) /v1/models
    model_id = ""
    status, body = _request(f"{base}/v1/models", args.timeout)
    if status is None or not (200 <= status < 300):
        print(f"[2/3] GET /v1/models     -> 失败 {status} {body[:200]}")
        failures.append("/v1/models 不可用")
    else:
        try:
            ids = [d.get("id", "") for d in json.loads(body).get("data", [])]
        except json.JSONDecodeError:
            ids = []
        print(f"[2/3] GET /v1/models     -> {status} models={ids}")
        if not ids:
            failures.append("/v1/models 没有模型")
        elif args.model:
            if args.model in ids:
                model_id = args.model
            else:
                failures.append(f"期望模型 {args.model} 不在 {ids} 里")
        else:
            model_id = ids[0]

    # 3) chat 冒烟
    if args.no_chat:
        print("[3/3] POST /v1/chat/completions -> SKIP（--no-chat）")
    elif not model_id:
        print("[3/3] POST /v1/chat/completions -> SKIP（没有可用 model id）")
    else:
        payload = {
            "model": model_id,
            "messages": [{"role": "user", "content": args.prompt}],
            "max_tokens": 32,
            "temperature": 0,
        }
        status, body = _request(f"{base}/v1/chat/completions", args.timeout, payload)
        if status is None or not (200 <= status < 300):
            print(f"[3/3] POST /v1/chat/completions -> 失败 {status} {body[:200]}")
            failures.append("chat 冒烟失败")
        else:
            try:
                obj = json.loads(body)
                content = obj["choices"][0]["message"]["content"]
            except (json.JSONDecodeError, KeyError, IndexError, TypeError):
                content = ""
            if content and content.strip():
                print(f"[3/3] POST /v1/chat/completions -> {status} content={content.strip()[:80]!r}")
            else:
                print(f"[3/3] POST /v1/chat/completions -> {status} 但内容为空：{body[:200]}")
                failures.append("chat 返回空内容")

    if failures:
        print("FAIL: " + "；".join(failures))
        return 1
    print("PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
