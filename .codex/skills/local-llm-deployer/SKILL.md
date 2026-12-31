---
name: local-llm-deployer
description: |
  Deploy, health-check and tear down a local LLM inference service on this host
  (llama.cpp llama-server by default; vLLM only on GPU machines) with a hard resource
  gate, pinned threads, a fixed port, pidfile-based shutdown and an auditable report.
  Load this skill whenever the user asks to 本地部署 / 起服务 / 跑起来 / 启动模型 /
  部署一个本地大模型 / 把这个 gguf 跑起来 / 换端口 / 改线程 / 重启服务 / 停服务 /
  下线 / 健康检查 / 服务起不来 / 端口占用 / 503 / connection refused.
  Also load it when a service was started earlier in the session and must be verified
  or stopped before another one is started.
  Do NOT use it to decide which model or quantization to run (use llm-quant-selector),
  to run benchmarks / gates / quality comparisons (use llm-eval-gatekeeper),
  to download weights or install an engine without the user's explicit go-ahead in the
  current turn, or to train / fine-tune anything.
descriptions:
  zh-Hans: "在本机起 / 验 / 停一个本地 LLM 推理服务（默认 llama.cpp；vLLM 仅限 GPU 机器），带资源闸门、线程钉死、固定端口、pidfile 下线与可审计汇报。"
displayNames:
  zh-Hans: "本地 LLM 部署与运维"
---

# Local LLM Deployer

把一个本地权重跑成**可复现、可验收、可下线**的 OpenAI 兼容服务。
脚本在 `manu/tools/`；纪律在 `AGENTS.md`（铁律一/二/三/八/九/十）；环境事实以
`manu/memory/env_host_*.md` 为准，**不要凭记忆写环境**。

## 0. 硬边界（先读，违反即事故）

1. **不量资源不起服务**：先跑 `bash manu/tools/resource_gate.sh`；退出码 1 = 🔴 拒绝，
   ⛔ 不许绕过、不许「再试一次说不定行」。
2. **未授权不下载、不编译、不装引擎**：缺 `llama-server` / 缺权重就**停下来汇报**，
   给出候选安装命令让用户决定（`CMDS.md`「装推理引擎」）。
3. **单机同时只允许 1 个推理服务**：要起新的，先 `stop_server.sh` 停旧的。
4. **线程钉死**：`--threads ≤ 4`，`OMP/MKL/OPENBLAS ≤ 4`；⛔ 不按 `nproc` 扇出。
5. **常驻必须 `setsid nohup` + pidfile**，日志落仓库 `logs/`；⛔ 不裸 `nohup &`、⛔ 不落 `/tmp`。
6. **只杀自己的进程**：下线只用 `stop_server.sh --pidfile`；⛔ 不用 `pkill -f`。
7. **密钥不进 argv / 日志 / 仓库**：token 只走 `.env` 或本地 token 文件。
8. 本 skill **不做**选型（→ `llm-quant-selector`）与评测（→ `llm-eval-gatekeeper`）。

## 1. Inputs to collect（缺哪条就先问/先查，别猜）

| 输入 | 怎么拿 | 缺了怎么办 |
|:--|:--|:--|
| 权重文件路径 | 用户给 / `ls models/` | 没有权重 ⇒ 停，转 `llm-quant-selector` 选型 + 请用户授权下载 |
| 引擎 | 默认 `llama.cpp`；`command -v llama-server` 或 `LLAMA_SERVER_BIN` | 缺 ⇒ 停 + 给候选安装命令（不自动装） |
| 端口 | 默认 `8080`（端口表见 `AGENTS.md` §4.2） | 被占 ⇒ 换端口或先停旧服务，⛔ 不抢 |
| ctx | 默认 `4096`；先看 `resource_gate.sh` 的 available | available 紧 ⇒ 降 ctx（并**明说降级**） |
| 线程 | 默认 `4`（上限 4） | 想要更多 ⇒ 拒绝，讲清铁律二 |
| alias | 默认用模型名 | 用户要固定名字就给 `--alias` |
| 是否常驻 | 默认常驻（daemon） | 调试用 `--foreground` |

## 2. Procedure

### 2.1 量资源（不许跳过，读数要贴进汇报）

```bash
bash manu/tools/resource_gate.sh            # 人读
bash manu/tools/resource_gate.sh --json     # 机器读（贴汇报用）
```

判定：`🔴 RED`（available < 2048 MB 或 load ≥ nproc 或 GPU 空闲 < 2048 MB）⇒ **停**，
先降级方案或问用户；`🟡 YELLOW`（available < 4096 MB 或 swap 使用率 > 50%）⇒ 可继续，
但**必须在汇报里写明降级项**（更小量化档 / 减 ctx / 减线程）。

### 2.2 定参数（先算预算，再定 ctx）

- 权重文件大小 + KV cache 粗算（公式与例子见 `llm-quant-selector`）必须 **≤ available 的安全余量**；
  经验红线：模型 + KV **不要超过 available 的 70%**，否则开始换页、吞吐塌。
- 拿不准就**先小后大**：先用小 ctx（如 2048）跑通健康检查，再往上加。

### 2.3 起服务

```bash
# 常驻（推荐）：内部会先跑资源闸门，再 setsid nohup + pidfile
bash manu/tools/serve_llama_cpp.sh \
  --model models/<权重>.gguf --port 8080 --ctx 4096 --threads 4 --alias local-chat

# 前台调试（Ctrl-C 即停）
bash manu/tools/serve_llama_cpp.sh --model models/<权重>.gguf --port 8080 --ctx 2048 --threads 4 --foreground

# 二进制不在 PATH 里时
export LLAMA_SERVER_BIN="$PWD/engines/llama.cpp/bin/llama-server"
```

退出码：`0` 起好 / `2` 用法或参数越界 / `3` 资源闸门拒绝 / `4` 缺二进制或模型 /
`5` 端口被占 / `6` 启动后进程立刻退出（脚本会打印日志末 20 行）。
**任何非 0 都不要「重试到成功」**，按 §4 处置。

### 2.4 验服务（起完立刻验，不验不算部署完成）

```bash
python3 manu/tools/healthcheck.py --base-url http://127.0.0.1:8080 --model local-chat --timeout 120
```

三步硬要求：`/v1/models` 能列出目标模型 + 一次 chat 冒烟返回**非空**内容。
`/health` 404 只记 SKIP（有些引擎没有），不算失败。退出码 `0` = PASS。

### 2.5 冒烟（可选，但第一次部署建议做；口径必须一起报）

```bash
python3 manu/tools/bench_smoke.py --base-url http://127.0.0.1:8080 --model local-chat \
  --prompts manu/eval/smoke_prompts.jsonl --n 5 --max-tokens 64 \
  --out runs/bench/$(date +%Y%m%d_%H%M%S).json
```

单并发；报告自带 base_url / model / prompts md5 / n / max_tokens / temperature / concurrency。
**服务端参数（ctx / threads / 量化档 / 权重 md5）脚本看不到，必须人工补进汇报**，
缺口径的数字**不许写进 memory**。

### 2.6 下线 / 换服务

```bash
bash manu/tools/stop_server.sh --pidfile logs/llm_server_8080.pid
```

幂等（没在跑也返回 0）；会校验 `/proc/<pid>/cmdline` 含服务关键字，
**不匹配就拒绝杀**（退出码 1）——这时不要强杀，先查清是谁的进程。

## 3. Output contract（汇报必须含这 7 项）

1. **资源读数**：`resource_gate.sh --json` 的 before / after（available / swap / load / nproc / GPU）。
2. **完整命令**：可复制的起服务命令（含全部参数）+ 执行机（本机）。
3. **服务身份**：引擎 + 二进制路径、权重文件路径与大小、端口、alias、pid、pidfile、日志路径。
4. **验收结果**：`healthcheck.py` 的三步输出原文（或末行 PASS/FAIL）。
5. **口径**：ctx / threads / parallel / 量化档 / 权重 md5（未知的写「未记录」，⛔ 不许编）。
6. **降级披露**：本次是否降级（ctx / 线程 / 量化档 / 模型），降了什么、为什么。
7. **产物路径**：日志、pidfile、bench 报告的仓库相对路径。

## 4. Failure handling（症状 → 判定 → 动作）

| 症状 | 判定 | 动作 |
|:--|:--|:--|
| `resource_gate.sh` 退出码 1 | 资源不够 | **停**；给降级选项（更小量化档 / 减 ctx / 减线程 / 换小模型）并问用户 |
| 退出码 4「找不到 llama-server」 | 引擎未装 | 停 + 给 `CMDS.md` 里的候选安装命令；⛔ 不自动下载/编译 |
| 退出码 4「模型文件不存在」 | 权重没落盘 | 停 + 转 `llm-quant-selector`；下载需用户当轮授权 |
| 退出码 5「端口被占」 | 有别的服务在监听 | `ss -ltnH | grep :8080` 查是谁；是自己的旧服务就 `stop_server.sh`，是别人的就换端口 |
| 退出码 6（进程立刻退出） | 加载失败 / 参数不合法 | 读脚本打印的日志末 20 行；常见：GGUF 与引擎版本不兼容、ctx 太大 OOM、alias 冲突 |
| healthcheck 第 1 步 503 | **多半是代理**（本机实测坑） | 工具已用 `ProxyHandler({})` 绕过代理；若仍 503，说明服务端真的返回 503，看日志 |
| healthcheck 连接被拒 | 服务没起来 / 端口不对 | 看 pidfile 进程是否还在 + 日志；⛔ 不要盲目重启 |
| chat 返回空内容 | 模板 / 采样问题 | 看日志里 chat template 警告；换 `--alias` 或换模型再验 |
| 起服务后系统变慢、swap 飙升 | 内存超预算 | **立刻 `stop_server.sh`**，降 ctx 或换更小量化档，并在汇报里写明 |

## 5. Examples

### Example 1 — 一次干净的首次部署

```bash
bash manu/tools/resource_gate.sh --json     # 贴读数
bash manu/tools/serve_llama_cpp.sh --model models/qwen2.5-1.5b-instruct-q4_k_m.gguf \
  --port 8080 --ctx 4096 --threads 4 --alias local-chat
python3 manu/tools/healthcheck.py --base-url http://127.0.0.1:8080 --model local-chat
```

汇报：读数 + 上面三条命令 + pid/pidfile/日志路径 + healthcheck 三步输出 +
口径（ctx=4096 / threads=4 / parallel=1 / 量化档与权重 md5）+ 是否降级。

### Example 2 — 用户要「换个大点的模型」但资源不够

读数 `available ≈ 4.4 GB`、目标 7B Q4（权重 ~4.7 GB + KV）⇒ **不起**。
给候选：① 3B Q4（约 2.0 GB，估算）；② 7B 但降到 Q3_K_M 并把 ctx 降到 2048；
③ 等 available 回升再上。**让用户选**，⛔ 不擅自降级后悄悄跑。

## 6. 与其他 skill 的分工

- 选哪个模型 / 哪个量化档 / 预算怎么算 → `llm-quant-selector`
- 吞吐 / 延迟 / 质量怎么测、能不能跟基线比 → `llm-eval-gatekeeper`
- 工具链本身是否可信（无权重时）→ `bash manu/tools/selftest_tools.sh`（mock 自检，
  **mock 数字不是性能结论**）
