# 设计说明 — llm-local-deploy

## 1. 目标与非目标

**目标**
- 在**本机**把开源 LLM 跑成一个 OpenAI 兼容的本地推理服务，且全流程可复现、可验收、可下线。
- 把「怎么跑」固化成脚本与 skill，把「跑出什么」固化进 memory，两者不混。
- 任何一次起服务都留下：资源读数、完整命令、pid、端口、日志路径、验收结果。

**非目标（明确不做）**
- 不做训练 / 微调 / 数据集构建（本仓库只管推理部署）。
- 不做多机分布式、不做网关 / 鉴权 / 多租户。
- 不做未授权的自动下载：脚本缺二进制就**停**，不替用户下载或编译。

## 2. 部署拓扑（本机）

```
[manu/tools/resource_gate.sh]  ── 读数不合格 ──▶ 拒绝（退出码 1/3）
            │ 放行
            ▼
[manu/tools/serve_llama_cpp.sh] ── setsid nohup + logs/*.pid + logs/*.log
            │
            ▼
   llama-server 127.0.0.1:8080   （--parallel 1，--threads ≤ 4，--ctx 固定）
            │
            ├──▶ manu/tools/healthcheck.py     （/health + /v1/models + 一次 chat）
            ├──▶ manu/tools/bench_smoke.py     （单并发 TTFT / tok/s，报告落 runs/bench/）
            └──▶ manu/tools/stop_server.sh     （按 pidfile 幂等下线，校验 cmdline）
```

单机**同时只允许 1 个**推理服务（铁律八）。换引擎 / 换模型 ⇒ 先 `stop_server.sh` 再起。

## 3. 分层与职责

| 层 | 目录 | 职责 | 禁止 |
|:--|:--|:--|:--|
| 事实层 | `manu/memory/` | 状态、实测数字、结论、缺陷定性、交接 | 写操作步骤 |
| 方法层 | `manu/skills/` | SOP、判别标准、验收契约 | 写实验历史 |
| 工具层 | `manu/tools/` | 可执行脚本（闸门 / 起停 / 验收 / 自检） | 藏隐式下载、藏默认端口漂移 |
| 判据层 | `manu/eval/` | 冻结 prompt 集 + 报告契约 | 原地改写 |
| 文档层 | `manu/docs/` | 设计与拓扑 | 复制 memory 里的数字 |

## 4. 关键设计决策（为什么这么定）

1. **默认走 llama.cpp + GGUF，而不是 vLLM / Ollama**
   本机无 GPU（`nvidia-smi` 不存在）、无 docker、无 pip（2026-12-31 实测）⇒
   只有 CPU 推理这一条路可走；`serve_vllm.sh` 保留但**主动拒绝**无 GPU 的机器，
   免得以后误用。
2. **工具只用 Python 标准库**
   本机 `python3` 3.14.4 且**无 pip**，装第三方包会踩 ABI；标准库足够做 HTTP / SSE / JSON / md5。
3. **工具一律绕过 HTTP 代理**
   实测：环境里设了 `http_proxy` / `all_proxy`，而 `no_proxy` 只写了 `localhost` 与 `127.0.0.0/8`
   （urllib 不认 CIDR）⇒ 默认 opener 会把回环请求丢给代理，拿到 **503 假失败**。
   `healthcheck.py` / `bench_smoke.py` 因此用 `ProxyHandler({})` 强制直连。
4. **常驻用 `setsid nohup` + pidfile**
   裸 `nohup &` 会被沙箱回收、主机重启连带杀死；pidfile 让下线**只杀自己的进程**
   （`stop_server.sh` 校验 `/proc/<pid>/cmdline` 里的服务关键字，防止误杀）。
5. **报告必须带口径**
   `bench_smoke.py` 把 base_url / model / prompts md5 / n / max_tokens / temperature / concurrency
   写进报告；服务端参数（ctx / threads / 量化档 / 权重 md5）脚本看不到，报告里留了
   `server_params_note` 提醒人工补齐 —— **缺口径的数字不许进 memory**（铁律十一）。
6. **mock 服务只做工具自检**
   `mock_openai_server.py` + `selftest_tools.sh` 让我们在**没有权重**时也能验证工具链本身，
   并明确标注「mock 数字不是性能结论」。

## 5. 已知边界

- 本机 `available ≈ 4.4 GB`、swap 已用 ~10 GB ⇒ 7B Q4 级别模型风险高；预算与选型走
  `llm-quant-selector`，别凭感觉上模型。
- `gate_report.schema.json` 是**契约**，当前没有强制校验器；`llm-eval-gatekeeper` 要求
  交付前至少人工逐字段核对（字段清单见该 skill 的 Output contract）。
