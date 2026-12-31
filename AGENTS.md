# AGENTS.md — llm-local-deploy 工程入口规则

> 本文件管**本工程**的不可协商约束；全局纪律（资源自检、mmx 路由、委派策略）见 `~/.codex/AGENTS.md`，
> 两者冲突时**取更严一侧**。
> **铁律正文：`manu/memory/rules.md`（动手前必读）**；**5 分钟上下文：`manu/memory/memory_compact.md`**；
> **当前状态与结论：`manu/memory/memory.md`**。

---

## 0. 不可协商约束（违反即事故）

| # | 铁律 | 落地动作 |
|:--|:--|:--|
| 〇 | **本地优先** | 只改本仓库可写 checkout；**无服务器可推**（本工程当前无远端算力，见 §5）；若将来接了 GPU 机器，**同步判据只能是 md5 双侧比对**，「命令返回 0」≠ 已同步 |
| 〇之二 | **冻结件零改动** | `manu/eval/smoke_prompts.jsonl`、`manu/eval/gate_report.schema.json`、任何已登记的基线报告**严禁原地改写**；要改就新开版本文件并在 memory 留档（改了 md5 就变，必须当轮回写） |
| 〇之三 | **任务边界** | 只做用户交代的事；**禁止自启动未授权的下载 / 起服务 / 推理 / 评测 / >5 min 重活**。发现缺口 ⇒ 只记录 + 上报 |
| 一 | **不量资源不起服务** | 起服务 / 跑评测前必跑 `bash manu/tools/resource_gate.sh`；**读数（available / swap / load / nproc / GPU）必须贴进汇报**；脚本拒绝（退出码 1）时**不许绕过** |
| 二 | **线程钉死** | host 侧单重活 `OMP_NUM_THREADS` / `MKL_NUM_THREADS` / `OPENBLAS_NUM_THREADS` **≤ 4**；llama.cpp `--threads` **≤ 4**；⛔ 禁止按 `nproc` 扇出 |
| 三 | **禁止裸 `nohup &`** | 常驻服务一律 `setsid nohup <cmd> > logs/<name>.log 2>&1 < /dev/null &` + pidfile；**日志 / 临时产物不许落 `/tmp`**（沙箱会回收、主机重启连带杀死） |
| 四 | **事实进 memory、方法进 skill** | 状态 / 数字 / 结论 / 缺陷定性 / 交付件 / 旧数字作废 / 交接 / 工程结构变化 ⇒ **当轮回写 `manu/memory/`**；SOP 与判别标准 ⇒ `manu/skills/`。**没变就别重写**（memory 是事实源，噪声稀释真值） |
| 五 | **受控 A/B** | 换模型 / 换量化档 / 换 ctx / 换线程的对比，**必须先自证同源可比**（同 prompt 集 md5、同 ctx、同线程、同采样参数）；**严禁越级对比**；**绝不加权求和**多指标（吞吐 / 延迟 / 质量各判各的） |
| 六 | **版本库只放「源」** | 权重 / 日志 / 运行产物 / 缓存一律 `.gitignore`（判定问句：「这文件丢了，明天能重跑出来吗？」）；仓库零数据 |
| 七 | **可复现交付** | 每条结论必带**脚本相对路径 + 可复制完整命令 + 执行机 + 产物路径**；**GUI 成功 ≠ CLI 可复现**；**不确定就说不确定**，不用「应该 / 大概」掩盖未验证事实 |
| 八 | **端口与并发** | 单机同时**最多 1 个**推理服务（资源闸门按单服务预算）；端口表见 §4.2；端口冲突 ⇒ 换端口或先停旧服务，**不许抢** |
| 九 | **密钥不进 argv / 日志 / 仓库** | HF token / 任何 API key 只走 `.env` + `os.environ`（或 `huggingface-cli login` 的本地 token 文件）；⛔ 不写进命令行、脚本、日志、文档 |
| 十 | **只杀自己的进程** | 下线一律 `bash manu/tools/stop_server.sh --pidfile logs/<name>.pid`（脚本校验 `/proc/<pid>/cmdline` 防误杀）；⛔ 不 `pkill -f` 模糊匹配 |
| 十一 | **口径随数字一起报** | 报吞吐 / 延迟 / 质量时，必须同时给：模型文件（md5 或文件名+量化档）、ctx、线程、prompt 集、n、采样参数；缺口径的数字**不得进 memory** |
| 十二 | **不许把活推回用户** | 交付物文字（正文 / 模板 / 候选命令）由 Agent 写完；缺素材时先在本轮真实工作过程里找；确实拿不到的事实给**可直接用的候选文本**并一次性说明缺什么，⛔ 不留空位 |

---

## 1. 事实层 vs 方法层（分工硬约束）

| 内容 | 去处 |
|:--|:--|
| 「做过什么 / 当前是什么」（状态、指标、结论、缺陷定性） | `manu/memory/`（`memory.md` 主档 / `memory_compact.md` 5 分钟卡 / `rules.md` 铁律 / `archive/` 只增不改 / 专题档） |
| 「怎么做」（SOP、判别标准、验收契约） | `manu/skills/`（3 个专用 skill + `REGISTRY.md` 索引） |

**不要在 skill 里写实验历史，也不要在 memory 里写操作步骤。**

---

## 2. 动手前必读（顺序固定）

1. `manu/memory/memory_compact.md` — 5 分钟建立上下文
2. `manu/memory/rules.md` — 铁律正文
3. `manu/memory/memory.md` — 当前状态 + 关键真值 + 导航表
4. 要起服务 / 跑评测 ⇒ 读对应 skill：`local-llm-deployer` / `llm-quant-selector` / `llm-eval-gatekeeper`

历史细节走 `manu/memory/archive/`（**按 §编号查导航表，不要线性读归档**）。

---

## 3. 目录结构约定

```
llm-local-deploy/
├── AGENTS.md / README.md / CMDS.md      # 入口规则 / 定位 / 命令手册
├── manu/                                # 自研层（全部自研内容在这里）
│   ├── memory/                          # 事实层
│   ├── skills/                          # 方法层（唯一编辑源）
│   ├── tools/                           # 可执行脚本
│   ├── eval/                            # 冻结输入真值 + 报告契约
│   └── docs/                            # 设计 / 拓扑
└── .codex/skills/                       # skill 部署副本（脚本生成，勿手改）
```

**新增目录前先问**：这个东西是「事实」还是「方法」？事实 ⇒ `memory/`；方法 ⇒ `skills/`；可执行 ⇒ `tools/`；冻结输入 ⇒ `eval/`。

---

## 4. 环境

### 4.1 本机实测（2026-12-31，命令与完整读数见 `manu/memory/env_host_20261231.md`）

| 项 | 值 |
|:--|:--|
| CPU | Intel Core i5-10500 @ 3.10GHz，**12 逻辑核**，x86_64 |
| 内存 | 总 ~15.3 GB；建仓时 `available ≈ 5.0 GB`；swap 总 ~61 GB、已用 ~10.7 GB |
| GPU | **无**（`nvidia-smi` 不存在）⇒ 本机默认走 **CPU 推理（llama.cpp + GGUF）** |
| 已有二进制 | `python3` 3.14.4、`git`、`rsync`、`curl`、`md5sum` |
| **缺**的二进制 | `llama-server` / `llama-cli` / `ollama` / `vllm` / `docker` **全部缺失** |
| 工作区所在分区 | 剩余约 90 GB（权重落盘前先算账，见 `llm-quant-selector`） |
| git identity | 全局 `user.name` / `user.email` **未配置**（提交前需先配置） |

### 4.2 端口表（单机单服务）

| 服务 | 默认端口 | 健康检查 |
|:--|:--|:--|
| llama.cpp `llama-server` | `8080` | `GET /health` + `GET /v1/models` |
| vLLM | `8000` | `GET /health` + `GET /v1/models` |
| Ollama | `11434` | `GET /api/tags`（OpenAI 兼容口 `/v1/models`） |

**同一时刻只允许 1 个服务在跑**（资源闸门按单服务预算）；换引擎先 `stop_server.sh` 再起。

### 4.3 已知坑（建仓时实测，写死在这里）

1. **本机无 GPU** ⇒ `serve_vllm.sh` 会**主动拒绝**（退出码 3），不要试图绕过。
2. **无 `docker`** ⇒ 所有部署走裸二进制 / pip，不要写 docker-compose 流程当主路径。
3. **`python3` 是 3.14.4** ⇒ 工具脚本只用**标准库**（`urllib` / `json` / `socket` / `argparse`），不引入第三方依赖，避免装包踩 ABI。
4. **swap 已用 ~10.7 GB** ⇒ 起服务前必须看 `resource_gate.sh` 的 swap 读数；模型 + KV 一旦超 `available` 就会开始换页，吞吐会塌。

---

## 5. 资源闸门与算力归属

| 事实 | 值 |
|:--|:--|
| 远端算力 | **当前无**（本工程未接服务器 / 板卡）⇒ 一切在本机跑，且**只跑得起 1 个 CPU 推理服务** |
| 起服务前 | `bash manu/tools/resource_gate.sh`（🔴 拒绝：`available < 2048 MB` 或 `load ≥ nproc`；🟡 警告：`available < 4096 MB` 或 swap 使用率 > 50%） |
| 线程上限 | `OMP/MKL/OPENBLAS ≤ 4`，`--threads ≤ 4` |
| 并发 | 单服务；`bench_smoke.py` **单并发**（多并发数字不与单并发基线可比） |
| 常驻写法 | `setsid nohup … > logs/<name>.log 2>&1 < /dev/null &` + `logs/<name>.pid` |
| 产物位置 | 日志 / pid / 基准报告一律落仓库内 `logs/`、`runs/`（**已 `.gitignore`**；⛔ 不落 `/tmp`） |

**host 侧纪律**：available 逼近阈值就**降级**（换更小量化档 / 减 ctx / 减线程 / 换更小模型）并**在汇报里明说降级了什么**，不许悄悄缩水。

---

## 6. 交付与汇报

- 每个交付物必须能回答：**怎么复现**（完整命令）、**在哪跑**（机器）、**产物在哪**（路径）、**数字怎么来的**（口径，见铁律十一）。
- 起过服务 / 跑过评测的汇报，**必须附 `resource_gate.sh` 的前后读数**。
- 报告里凡写「已开 N 个子 Agent」，**必须附开之前的 `uptime` / `free -m` 读数**（全局硬约束）。

---

## 7. 有效 skill 位置与同步（本工程）

| 角色 | 路径 | 允许 |
|:--|:--|:--|
| 唯一编辑源 | `manu/skills/<name>/` | ✅ 只改这里 |
| repo 级部署副本 | `.codex/skills/<name>/` | ❌ 禁止手改（脚本生成） |
| 用户级部署副本 | `~/.codex/skills/<name>/` | ❌ 禁止手改（脚本生成） |
| 清单 | `manu/skills/REGISTRY.md` | ✅ 增删 skill 时同步 |

固定流程：**改 `manu/skills` 源 → `bash manu/skills/install_project_skills.sh` → 逐文件 md5 全绿 ⇒ 才算改完**
（`--check` 只比对不改；任何不一致 ⇒ 退出码 1）。

发现副本与源不一致时**以源为准**，**不许反向覆盖源**。
🔴 生效时机：`AGENTS.md` / `SKILL.md` 只在**新会话启动**时载入，改完当前会话不会自动生效。

验证：

```bash
bash manu/skills/install_project_skills.sh --check
# 新会话里（cwd = 本仓库根）确认 skill 被发现：
codex debug prompt-input hi | tr ',' '\n' | grep -oE 'local-llm-deployer|llm-quant-selector|llm-eval-gatekeeper'
```

---

## 8. 子 Agent 纪律

1. **开子 Agent 前必须先量 host**：`uptime; free -m | head -2`；
   🟢 load ≤ 4 且 available ≥ 6 GB ⇒ ≤ 2 个（只读 / 轻量）；🟡 load 4~8 或 available 3~6 GB ⇒ ≤ 1 个且**只读**；
   🔴 load > 8 或 available < 3 GB ⇒ **一个都不开**。
2. **并发存活子 Agent ≤ 2**，完成一个**立即释放**（不关会白占内存）。
3. 子 Agent **不得**跑下载 / 起服务 / 推理 / 评测 / 任何 >5 min 的任务。
4. **主 Agent 与子 Agent 同一时刻只能有一个吃 CPU 的来源**（主 Agent 正在起服务 / 跑基准时不要再开子 Agent）。
5. 子 Agent 结论是**自报**的：写盘 / 起进程 / 跑命令的结论，主 Agent 必须**复核**（重读文件、md5、重跑判定命令）。
6. 子 Agent **禁止 `mmx-quota-router delegate`、禁止再起后台会话**；`max_depth = 1`。
