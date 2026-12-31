#!/usr/bin/env python3
"""Mock OpenAI 兼容服务 —— **只用于工具自检**，不是模型，也不是基准。

用途：在没有权重 / 没有推理引擎时，验证 healthcheck.py 与 bench_smoke.py 本身是否正确
（端点、代理绕过、SSE 解析、报告落盘）。
🔴 它吐出的 tok/s、TTFT **严禁**写进 memory 当性能结论（AGENTS.md 铁律十一：口径必须真实）。

用法：
    python3 manu/tools/mock_openai_server.py --port 18080 --model mock-model --token-delay 0.02
"""
from __future__ import annotations

import argparse
import json
import time
from http.server import BaseHTTPRequestHandler, HTTPServer

STATE = {"model": "mock-model", "delay": 0.02, "tokens": ["本地", "部署", "自检", "通过", "。", "mock", "ok", "。"]}


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt: str, *args) -> None:  # 静音访问日志
        return

    def _send_json(self, obj: dict, code: int = 200) -> None:
        body = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self) -> None:  # noqa: N802 - BaseHTTPRequestHandler 约定
        if self.path.rstrip("/") == "/health":
            self._send_json({"status": "ok"})
        elif self.path.rstrip("/") == "/v1/models":
            self._send_json(
                {"object": "list", "data": [{"id": STATE["model"], "object": "model", "owned_by": "mock"}]}
            )
        else:
            self._send_json({"error": {"message": f"not found: {self.path}"}}, code=404)

    def do_POST(self) -> None:  # noqa: N802
        if self.path.rstrip("/") != "/v1/chat/completions":
            self._send_json({"error": {"message": f"not found: {self.path}"}}, code=404)
            return
        length = int(self.headers.get("Content-Length") or 0)
        try:
            payload = json.loads(self.rfile.read(length).decode("utf-8") or "{}")
        except json.JSONDecodeError:
            self._send_json({"error": {"message": "bad json"}}, code=400)
            return

        max_tokens = int(payload.get("max_tokens") or 16)
        toks = STATE["tokens"][: max(1, min(max_tokens, len(STATE["tokens"])))]
        prompt_tokens = sum(len(m.get("content", "")) for m in payload.get("messages", []))
        usage = {
            "prompt_tokens": prompt_tokens,
            "completion_tokens": len(toks),
            "total_tokens": prompt_tokens + len(toks),
        }

        if not payload.get("stream"):
            self._send_json(
                {
                    "id": "mock-1",
                    "object": "chat.completion",
                    "model": STATE["model"],
                    "choices": [
                        {
                            "index": 0,
                            "message": {"role": "assistant", "content": "".join(toks)},
                            "finish_reason": "stop",
                        }
                    ],
                    "usage": usage,
                }
            )
            return

        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.send_header("Cache-Control", "no-cache")
        self.send_header("Connection", "close")
        self.end_headers()
        for tok in toks:
            time.sleep(STATE["delay"])
            chunk = {
                "id": "mock-1",
                "object": "chat.completion.chunk",
                "model": STATE["model"],
                "choices": [{"index": 0, "delta": {"content": tok}, "finish_reason": None}],
            }
            self.wfile.write(f"data: {json.dumps(chunk, ensure_ascii=False)}\n\n".encode("utf-8"))
            self.wfile.flush()
        if (payload.get("stream_options") or {}).get("include_usage"):
            tail = {"id": "mock-1", "object": "chat.completion.chunk", "model": STATE["model"], "choices": [], "usage": usage}
            self.wfile.write(f"data: {json.dumps(tail, ensure_ascii=False)}\n\n".encode("utf-8"))
            self.wfile.flush()
        self.wfile.write(b"data: [DONE]\n\n")
        self.wfile.flush()


def main() -> None:
    ap = argparse.ArgumentParser(description="Mock OpenAI 兼容服务（工具自检用）")
    ap.add_argument("--port", type=int, default=18080)
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--model", default="mock-model")
    ap.add_argument("--token-delay", type=float, default=0.02, help="每个 token 的假延迟（秒）")
    args = ap.parse_args()
    STATE["model"] = args.model
    STATE["delay"] = args.token_delay
    srv = HTTPServer((args.host, args.port), Handler)
    print(f"mock server: http://{args.host}:{args.port}  model={args.model}  delay={args.token_delay}s", flush=True)
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
