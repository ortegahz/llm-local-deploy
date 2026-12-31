# 5 分钟上手卡 — llm-local-deploy

> 新会话先读这张卡（30 秒摘要 + 8 条硬约束 + 当前状态 + 下一步候选），
> 再按需读 `rules.md`（铁律正文）与 `memory.md`（状态 / 真值 / 结论）。

---

## 30 秒摘要

本仓库把开源 LLM 在**本机（CPU-only）**跑成可复现、可验收、可下线的 OpenAI 兼容服务。
方法在 `manu/skills/`（3 个专用 skill），事实在 `manu/memory/`，工具在 `manu/tools/`，
判据冻结在 `manu/eval/`。**建仓首日：结构与工具齐、工具链自检全绿，但尚未装引擎、
尚未下权重、尚未起服务、没有任何模型性能数字。**

## 8 条硬约束（违反即事故）

1. **未授权不干活**：下载权重 / 起服务 / 跑评测 / >5 min 重活，都要用户当轮明确授权。
2. **不量资源不起服务**：先 `bash manu/tools/resource_gate.sh`；读数贴汇报；🔴 拒绝不许绕。
3. **线程 ≤ 4、单机单服务、端口不抢**（`8080` / `8000` / `11434`）。
4. **常驻 = `setsid nohup` + pidfile + 日志落 `logs/`**；⛔ 不裸 `nohup &`、⛔ 不落 `/tmp`。
5. **只杀自己的进程**：`stop_server.sh --pidfile`（校验 cmdline）。
6. **数字带口径**：模型 md5 / 量化档 / ctx / threads / prompt md5 / n / 采样参数；
   估算必须标「估算（未实测）」。
7. **同源可比才许比**：跨量化档 / 跨 ctx / 跨并发 ⇒ `INCOMPARABLE`；⛔ 不加权求和。
8. **事实进 memory、方法进 skill**；冻结件与基线**只增不改**；仓库零数据。

## 当前状态（2026-12-31）

| 项 | 状态 |
|:--|:--|
| 推理引擎 | **未装**（无 `llama-server` / `ollama` / `vllm` / `docker` / `cmake` / `pip`） |
| 权重 | **无** |
| 服务 | **未起**（无 pidfile、无日志） |
| 门禁基线 | **空**（`manu/eval/baseline/`） |
| 工具链 | mock 自检**全绿**（⛔ mock 数字不是性能结论） |
| skill | 3 个已双部署，`--check` md5 全绿 |
| git | **已首次提交**（分支 `main`；只跟踪源 33 个文件，`logs/` / `runs/` 被忽略） |

关键环境数字：12 逻辑核 / 内存 15310 MB（available 4429–5017 MB）/ swap 已用 17% /
**无 GPU** / 磁盘约 90 GB 可用 / `python3` 3.14.4 **无 pip**。

## 三条工作线（按需展开）

1. **部署线**：`local-llm-deployer` —— 闸门 → 起服务 → 健康检查 → 冒烟 → 下线。
2. **选型线**：`llm-quant-selector` —— 实测预算 → 参数量 → 量化档 → 两个候选。
3. **门禁线**：`llm-eval-gatekeeper` —— L1 冒烟 / L2 单并发性能 / L3 冻结集质量 →
   `PASS` / `FAIL` / `INCOMPARABLE`。

## 下一步候选（**都需要授权**，⛔ 不自启动）

1. 【需授权】装推理引擎：预编译二进制优先（源码编译缺 `cmake`）。
2. 【需授权】选型并下载一个 3B 级 Q4 权重（1.5B/3B Q4 估算 ~1.1 / ~2.0 GB；7B 约 4.7 GB
   超出当前预算，**不要**先上 7B）。
3. 【需授权】首次部署 + 健康检查 + 单并发冒烟，把口径与产物路径回写 memory。
4. 【需授权】若要门禁基线：先跑一次完整三级门禁，报告入 `manu/eval/baseline/`（只增不改）。

## 必读顺序

1. 本卡 → 2. `manu/memory/rules.md` → 3. `manu/memory/memory.md`（§0 口径 / §3 真值 / §4 结论）
→ 4. 要动手就读对应 `manu/skills/<name>/SKILL.md` → 5. 环境细节看 `manu/memory/env_host_20261231.md`。
