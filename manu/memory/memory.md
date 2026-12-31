# manu/memory/memory.md — 主索引（llm-local-deploy · 本地 LLM 部署工程）

> **定位**：**活文档**。只保留**当前口径、当前状态、关键真值、结论登记、未验证清单、导航表**。
> **历史全文**切进 `manu/memory/archive/`（只增不改）。
> **怎么用**：① 先读本文件 §0 口径；② 动手前读 `rules.md`；③ 5 分钟卡 = `memory_compact.md`；
> ④ 要「怎么做」而不是「做过什么」⇒ 去 `manu/skills/`。
>
> **版本**：2026-12-31 建仓 · **工程根**：本仓库根（本文件位于 `manu/memory/`）

---

## 🔴 0. 当前口径（2026-12-31 建仓定调 · **先读这段再动手**）

| 项 | 口径 |
|:--|:--|
| 引擎 | **llama.cpp（`llama-server`）+ GGUF** 为默认；vLLM / Ollama 仅在有 GPU / 装好时备选 |
| 硬件 | **CPU-only**（本机无 GPU）⇒ 一切预算按内存算，不按显存 |
| 并发 | **单机同时只允许 1 个推理服务**；基准一律**单并发** |
| 线程 | `OMP / MKL / OPENBLAS ≤ 4`，`--threads ≤ 4`；⛔ 不按 `nproc`（12）扇出 |
| 端口 | llama.cpp `8080` / vLLM `8000` / Ollama `11434`（端口表见 `AGENTS.md` §4.2） |
| ctx | 默认 `4096` 起；预算紧降到 `2048`（**降级必须明说**） |
| 量化档 | 默认 `Q4_K_M`（体积 / 质量平衡）；预算有余 `Q5_K_M`；⛔ 不擅自降档后悄悄跑 |
| prompt 集 | 冒烟固定用 `manu/eval/smoke_prompts.jsonl`（5 条，冻结）；质量评测**必须**用独立评测集 |
| 判决 | 只有三态：`PASS` / `FAIL` / `INCOMPARABLE`（口径没对齐 ⇒ 只能 `INCOMPARABLE`） |
| 授权 | 下载权重 / 起服务 / 跑评测 **都要用户当轮明确授权**；⛔ 未授权不自启动 |

---

## 1. 铁律速览（正文在 `manu/memory/rules.md`，**必读**）

1. 任务边界：只做交代的事；未授权不下载 / 不起服务 / 不评测。
2. 不量资源不起服务：`bash manu/tools/resource_gate.sh`（读数贴汇报）。
3. 线程钉死 ≤ 4；单机单服务；端口不抢。
4. 常驻必须 `setsid nohup` + pidfile，日志落 `logs/`；⛔ 不裸 `nohup &`、⛔ 不落 `/tmp`。
5. 只杀自己的进程（`stop_server.sh --pidfile`，校验 cmdline）。
6. 事实进 memory、方法进 skill；命中回写触发器 ⇒ 当轮必须写。
7. 冻结件零改动（`manu/eval/`、基线报告）；基线只增不改。
8. 版本库只放源：权重 / 日志 / 产物 / 缓存一律 `.gitignore`。
9. 受控 A/B：同源可比才许比；⛔ 不越级对比、⛔ 不加权求和。
10. 数字必须带口径（模型 md5 / 量化档 / ctx / threads / prompt md5 / n / 采样参数）。
11. 密钥不进 argv / 日志 / 仓库。
12. 不确定就说不确定；估算必须标「估算（未实测）」。

---

## 2. 当前状态快照（2026-12-31 · 建仓轮）

### 2.1 工程状态

- 仓库已建：入口规则 + 命令手册 + 记忆库 + **3 个专用 skill** + 6 个工具脚本 + 冻结判据。
- **尚未下载任何权重；尚未起任何推理服务；尚未产生任何性能 / 质量数字。**
- git：**首次提交已完成**（分支 `main`，本仓库第一个 commit；hash 用 `git log -1 --format=%H` 查）。作者 identity 用**本仓库 local config**（与 qlib / ultralytics 的 local config 一致；全局仍未配置，见 §3.1）。

### 2.2 本轮实际做了什么

1. 参考 `qlib` / `ultralytics` 的 `manu/memory` + `manu/skills` 约定建仓（结构与命名对齐）。
2. 写 `AGENTS.md`（12 条铁律 + 环境 + 资源闸门 + skill 同步 + 子 Agent 纪律）、`README.md`、`CMDS.md`。
3. 写记忆库：`README.md` / `memory.md` / `memory_compact.md` / `rules.md` / `archive/README.md` /
   `env_host_20261231.md` / `handoff_template.md`。
4. 写 3 个专用 skill（`local-llm-deployer` / `llm-quant-selector` / `llm-eval-gatekeeper`）
   + `REGISTRY.md` + `install_project_skills.sh`（白名单双部署 + 逐文件 md5 + `--check`）。
5. 写工具脚本：`resource_gate.sh` / `serve_llama_cpp.sh` / `serve_vllm.sh` / `stop_server.sh` /
   `healthcheck.py` / `bench_smoke.py` / `mock_openai_server.py` / `selftest_tools.sh`。
6. 冻结判据：`manu/eval/smoke_prompts.jsonl`（5 条）+ `gate_report.schema.json` + `baseline/README.md`。
7. **实测验证**（本轮真跑）：脚本语法、闸门三种判定、vLLM 无 GPU 拒绝、threads 超限拒绝、
8. **首次提交**：只跟踪源（33 个文件：md / sh / py / json / jsonl + `.gitignore` / `.gitattributes`）；`logs/`、`runs/`、`.idea/` 由 `.gitignore` 排除，**未进入 commit**。
   healthcheck 不可达 FAIL、工具链 mock 自检全绿、skill 双部署 + `--check` 全绿。

### 2.3 尚未做（缺件 / 未授权）

| 缺口 | 状态 | 谁来定 |
|:--|:--|:--|
| 推理引擎 | **未装**（无 `llama-server` / `ollama` / `vllm` / `docker`） | 用户授权后装（`CMDS.md` 两条候选路径） |
| 权重 | **无** | 先走 `llm-quant-selector` 选型，再由用户授权下载 |
| 首次部署 | 未做 | 需授权；走 `local-llm-deployer` |
| 首份门禁基线 | **空**（`manu/eval/baseline/`） | 需真实服务 + 真实权重 + 用户授权 |

---

## 3. 关键真值

### 3.1 环境（完整实测见 `manu/memory/env_host_20261231.md`）

- CPU i5-10500 / **12 逻辑核**；内存 15310 MB（建仓时 available 4429–5017 MB）；
  swap 已用 ~10.4 GB（17%）；**无 GPU**；工作区分区约 **90 GB 可用**。
- **缺**：`llama-server` / `ollama` / `vllm` / `docker` / `cmake` / `pip` / `huggingface-cli`。
- `python3` 3.14.4 **无 pip** ⇒ 工具只用标准库。
- **代理坑**：`no_proxy` 只写 `localhost` 与 `127.0.0.0/8`，urllib 不认 CIDR ⇒
  回环请求会走代理拿到 **503 假失败**；工具已用 `ProxyHandler({})` 绕过（详见专题档 §3）。
- git 全局 `user.name` / `user.email` **仍未配置**；本仓库首次提交用 **local identity**（与 qlib / ultralytics 的 local config 一致）。

### 3.2 端口与并发

`8080`（llama.cpp）/ `8000`（vLLM）/ `11434`（Ollama）；**同时只允许 1 个服务**；
基准一律 `concurrency = 1`（`--parallel 1`）。

### 3.3 资源闸门阈值（`manu/tools/resource_gate.sh`）

| 判定 | 条件 | 退出码 |
|:--|:--|:--|
| 🔴 拒绝 | `available < 2048 MB` **或** `load1 ≥ nproc` **或** GPU 空闲 `< 2048 MB` | 1 |
| 🟡 警告 | `available < 4096 MB` **或** swap 使用率 `> 50%` | 0（须披露降级） |
| 🟢 放行 | 其余 | 0 |

### 3.4 冻结件 md5（2026-12-31）

| 文件 | md5 |
|:--|:--|
| `manu/eval/smoke_prompts.jsonl` | `6f60ad76c344a6537057be32a1ba8eb4` |
| `manu/eval/gate_report.schema.json` | `dda3620f6a5f298ab4750edd988348cc` |

### 3.5 skill 源 md5 + 部署状态（2026-12-31）

| skill | `manu/skills/<name>/SKILL.md` md5 | 部署 |
|:--|:--|:--|
| `local-llm-deployer` | `689a4e7db707cfbfadbe5d0749a98cc3` | repo `.codex/skills` + `~/.codex/skills`，md5 一致 |
| `llm-quant-selector` | `5555842f5a5c094c229d65f1028e4674` | 同上 |
| `llm-eval-gatekeeper` | `7c0f5a3f84ab50a124b6f1a92d3335aa` | 同上 |

验证命令：`bash manu/skills/install_project_skills.sh --check`（建仓轮 **全绿**，退出码 0）。
🔴 生效时机：skill 只在**新会话启动**时载入。

---

## 4. 结论登记（每条必须带口径；没口径的不许写进来）

### 4.1 工具链自检全绿（2026-12-31）

- 口径：`bash manu/tools/selftest_tools.sh 18080`（mock 服务，`model = mock-model`，`token-delay = 0.02 s`）。
- 结果：`healthcheck.py` 三步 PASS；`bench_smoke.py` **5/5 ok**，`tokens_src = usage`；
  `stop_server.sh` 按 pidfile 干净下线。
- 🔴 **这不是性能结论**：mock 数字只证明工具链（端点 / 代理绕过 / SSE 解析 / 报告落盘）正确。
- 产物：`runs/bench/_selftest.json`（临时产物，已 `.gitignore`）。

### 4.2 本轮修掉的真缺陷：回环请求被代理劫持（503 假失败）

- 现象：早期 `healthcheck.py` 打未监听端口返回 **503** 而不是连接失败。
- 根因：`no_proxy` 用 CIDR，urllib 不认 ⇒ `127.0.0.1` 走了 `http_proxy`。
- 修法：两个打回环的脚本改用 `ProxyHandler({})` 强制直连；修后同一端口返回
  `Connection refused`（真失败），mock 自检三步全 PASS。
- 推广：**任何新增的打本机回环的脚本都必须绕过代理**（已写进 `rules.md` §11）。

### 4.3 模型性能 / 质量结论

**无。** 本仓库尚未部署任何模型 —— ⛔ 不许在此处补「预期值」。

---

## 5. 未验证清单（**禁止当结论用**）

| 项 | 现状 | 怎么变实测 |
|:--|:--|:--|
| 候选模型文件大小（1.5B / 3B / 7B Q4 等） | **估算**（`llm-quant-selector` §3 系数） | 落盘后 `ls -l` + `md5sum` |
| KV cache 公式与 70% 预算红线 | **未在本机标定** | 真实服务上量 RSS / available 曲线 |
| 量化档质量差异（Q4 vs Q5 vs Q3） | **未实测** | 冻结评测集 + 固定采样跑 L3 |
| 引擎安装两条候选路径 | **未执行**（缺 cmake / 缺二进制） | 用户授权后实跑并回写 |
| `gate_report.schema.json` | **无自动校验器**，靠人工逐字段核对 | 需要时再写校验脚本（属新方法 ⇒ 进 skill/tools） |
| 吞吐 / TTFT 任何数字 | **无**（只有 mock 自检） | 首次真实部署后跑 L2 |

---

## 6. 导航表（`archive/` 当前为空）

| 卷 | § 区间 | 日期区间 | 文件 | 行数 |
|:--|:--|:--|:--|:--|
| — | — | — | **无归档卷**（建仓首日） | — |

归档规则见 `manu/memory/archive/README.md`（活章约 1500 行触发；只增不改；卷首 5 行标记）。

---

## 7. 专题档清单

| 文件 | 主题 | 日期 |
|:--|:--|:--|
| `env_host_20261231.md` | 本机环境实测（硬件 / 缺件 / 代理坑 / git identity / 自检） | 2026-12-31 |
| `handoff_template.md` | 交接摘要模板（≤ 40 行） | 2026-12-31 |
| `README.md` | 记忆库入口说明（有什么 / 写哪 / 怎么找 / 怎么验） | 2026-12-31 |

---

## 8. 命令速查

完整手册见仓库根 `CMDS.md`。最常用的四条：

```bash
bash manu/tools/resource_gate.sh --json                 # 起服务前必跑
bash manu/tools/serve_llama_cpp.sh --model models/<x>.gguf --port 8080 --ctx 4096 --threads 4 --alias local-chat
python3 manu/tools/healthcheck.py --base-url http://127.0.0.1:8080 --model local-chat
bash manu/tools/stop_server.sh --pidfile logs/llm_server_8080.pid
```
