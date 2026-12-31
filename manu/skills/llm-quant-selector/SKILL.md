---
name: llm-quant-selector
description: |
  Pick which local model and which quantization tier to run on this host by working
  backwards from a measured memory budget (weights + KV cache + runtime overhead),
  then narrow to two candidates that can be compared under a same-source protocol.
  Load this skill whenever the user asks 选哪个模型 / 用什么量化 / Q4 还是 Q5 / Q8 /
  跑得动吗 / 显存够不够 / 内存够不够 / 7B 能不能跑 / 换个小模型 / 有没有中文模型 /
  GGUF 还是 AWQ / 该下哪个文件 / 预算怎么算.
  Also load it when a deployment failed for out-of-memory reasons and the model or
  quantization must be downgraded, or when a candidate list must be justified.
  Do NOT use it to start / stop / health-check a service (use local-llm-deployer),
  to benchmark or gate candidates (use llm-eval-gatekeeper), or to download weights
  without the user's explicit go-ahead in the current turn.
descriptions:
  zh-Hans: "从实测内存预算倒推该跑哪个模型、哪个量化档（权重 + KV cache + 运行时开销），收敛到两个可同源对比的候选。"
displayNames:
  zh-Hans: "本地模型与量化档选型"
---

# LLM Quant Selector

**先量预算，再定参数，最后定量化档**——顺序反了就会 OOM 或吞吐塌。
本 skill 只做**选型与预算**，不起服务、不跑评测、不下载权重。

## 0. 硬边界

1. **预算用实测读数**，不用记忆：`bash manu/tools/resource_gate.sh --json` 的
   `mem_available_mb` / `gpu_min_free_mb` 是唯一输入。
2. **估算必须标注**：没在本机落盘称过的文件大小 / 占用，一律写「估算（未实测）」；
   ⛔ 不许把估算当实测写进 memory（`AGENTS.md` 铁律十一）。
3. **不下载**：候选只给「来源 + 文件名 + 授权后的下载命令」，⛔ 不自己下。
4. **不越级对比**：候选之间要可比，必须同 prompt 集 / 同 ctx / 同线程 / 同采样参数
   （判据由 `llm-eval-gatekeeper` 给）；⛔ 不许跨量化档直接比 tok/s。
5. **不加权求和**：质量 / 吞吐 / 延迟 / 内存各判各的，不合成一个分数。
6. 架构参数（层数 / KV 头数 / head_dim）**查模型 config**，⛔ 不凭印象填。

## 1. Inputs to collect

| 输入 | 来源 | 缺了怎么办 |
|:--|:--|:--|
| 可用内存 / 显存 | `resource_gate.sh --json` | 没量 ⇒ 先量，⛔ 不选型 |
| 用途 | 用户说（对话 / 代码 / 抽取 / 翻译） | 不明 ⇒ 问一句，别默认 |
| 语言 | 用户说（中文优先？） | 不明 ⇒ 按中文优先给候选并写明假设 |
| 上下文需求 | 用户说（长文档？多轮？） | 不明 ⇒ 按 4096 起，标注假设 |
| 延迟 / 吞吐要求 | 用户说 | 不明 ⇒ 只给单并发基线，不承诺 |
| 许可要求 | 用户说（商用？研究？） | 不明 ⇒ **把许可列为必查项**，不替用户判定合规 |
| 引擎约束 | 本机：CPU + llama.cpp + GGUF | 有 GPU 机器才考虑 AWQ/GPTQ + vLLM |

## 2. 预算怎么算（公式 + 例子）

```
总占用 ≈ 权重 + KV cache + 运行时开销

权重        ≈ 参数量 × 每参数字节数 + 元数据（几十 MB 量级）
KV cache(B) ≈ 2 × n_layer × n_kv_head × head_dim × ctx × 每元素字节数
             （fp16 KV = 2 B；Q8 KV = 1 B；GQA 模型 n_kv_head 远小于 n_head）
运行时开销   ≈ 激活 + 缓冲 + 线程栈，经验 200–500 MB（估算）
```

**示意算例**（典型 7B GQA 配置，**务必以模型 config 为准**）：
`n_layer=32, n_kv_head=8, head_dim=128, ctx=4096, fp16 KV`
⇒ `2 × 32 × 8 × 128 × 4096 × 2 B = 536,870,912 B ≈ 512 MB`；
同一模型 Q8 KV ⇒ ≈ 256 MB。**ctx 翻倍，KV 翻倍**——这是最容易被忽略的杠杆。

**红线（经验，未在本机标定）**：`权重 + KV` 不要超过 `available` 的 **70%**；
超了就开始换页，吞吐会塌（本机 swap 已用约 10 GB，见 `manu/memory/env_host_*.md`）。

## 3. 量化档速查（体积为同参数量下的经验系数，**估算**）

| 档位 | 每参数字节（估） | 相对质量 | 什么时候选 |
|:--|:--|:--|:--|
| `Q4_K_M` | ~0.56 B | 基准档，社区默认 | **默认选它**：体积 / 质量平衡最好 |
| `Q5_K_M` | ~0.69 B | 略优于 Q4 | 预算有余量、想要质量 |
| `Q8_0` | ~1.06 B | 接近 fp16 | 预算很宽裕，或要「近似无损」证据 |
| `Q3_K_M` | ~0.44 B | 明显掉质量 | 预算极紧时的兜底，且必须实测质量 |
| `Q2_K` | 更小 | 严重掉质量 | 一般不选；只求「能跑」时才考虑 |
| `AWQ` / `GPTQ` | GPU 专用 | 视档位 | **仅 GPU 机器 + vLLM**；本机 CPU 不适用 |

换算示例（估算）：1.5B Q4 ≈ 0.9–1.1 GB；3B Q4 ≈ 1.8–2.1 GB；7B Q4 ≈ 4.4–4.8 GB。
🔴 落盘后**必须**用 `ls -l` / `md5sum` 换成实测值再写 memory。

## 4. Procedure

1. **量预算**：`bash manu/tools/resource_gate.sh --json` → 记 `mem_available_mb`
   （GPU 机器另记 `gpu_min_free_mb`）。
2. **定可用预算**：`预算 = available × 0.7 − 运行时开销(按 300 MB 估)`。
3. **定参数量上限**：用 §3 的系数反解「预算内最大参数量」，**向下取整到常见档**
   （1.5B / 3B / 7B / 8B …）。
4. **定量化档**：默认 `Q4_K_M`；预算有余 → `Q5_K_M`；预算不够 → 先降参数量，
   再考虑 `Q3_K_M`（降质量要**明说**）。
5. **定 ctx**：`ctx` 越大 KV 越大；先按 4096 算，预算紧就 2048。
6. **收敛到 2 个候选**：一个「稳妥」（预算内最省）+ 一个「进取」（贴着预算上限），
   写清各自的风险。
7. **补齐必查项**：许可（license）、是否中文友好、是否有 GGUF（本机 CPU 只能 GGUF）、
   来源仓库与**确切文件名**。
8. **给验收路径**：下载（需授权）→ `md5sum` 登记 → 起服务（`local-llm-deployer`）
   → 门禁（`llm-eval-gatekeeper`）。**只给命令，不代跑**。

## 5. Output contract（选型结论必须含）

1. **预算读数**：`resource_gate.sh --json` 原文 + 推导出的可用预算。
2. **候选表**（每个候选一行）：模型 / 量化档 / 文件名 / 大小（**实测**或**估算**）/ 
   预算占用（权重 + KV + 开销）/ 许可 / 来源。
3. **决策与理由**：选哪个、为什么、**放弃了什么**（质量 / 速度 / 上下文）。
4. **风险与降级预案**：超预算怎么办（降 ctx / 降档 / 换模型）。
5. **验收命令**：下载命令（标注【需授权】）、`md5sum`、起服务、健康检查、门禁。
6. **未验证清单**：所有标「估算」的项，逐条列出将来必须实测替换。

## 6. Failure handling

| 症状 | 判定 | 动作 |
|:--|:--|:--|
| 候选全部超预算 | 预算太紧 | 给「降参数量 / 降 ctx / 降量化档」三选一，并**明说代价**；⛔ 不硬跑 |
| 只有 `safetensors`，没有 GGUF | 引擎不匹配 | 本机 CPU + llama.cpp 只能吃 GGUF ⇒ 换有 GGUF 的仓库；转换属重活，需授权 |
| 许可与用途冲突 | 合规问题 | **不替用户判定**；把 license 原文位置给用户，由用户决定 |
| 想用 AWQ/GPTQ | 引擎/硬件不匹配 | 本机无 GPU ⇒ 说明不适用，改 GGUF 路线 |
| 落盘后实测比估算大很多 | 估算失准 | 用实测值重算预算；必要时降 ctx；把偏差记进 memory（事实层） |
| 跑起来 OOM / swap 飙升 | 预算算错或 KV 估低 | 立刻停服务（`stop_server.sh`），把 ctx 减半重算；记录事故 |

## 7. Examples

### Example 1 — 中文对话，预算紧

读数 `mem_available_mb ≈ 4400` ⇒ 预算 ≈ `4400 × 0.7 − 300 ≈ 2780 MB`。
候选：① 3B Q4_K_M（权重 ~2.0 GB 估 + KV ~0.2–0.4 GB）—— 稳妥；
② 1.5B Q5_K_M（~1.1 GB 估）—— 更快、质量略低。
决策：先 ①，ctx=4096；② 作为「吞吐不够时的降级」。
未验证：两个文件大小均为估算，落盘后必须 `ls -l` + `md5sum` 换成实测。

### Example 2 — 用户点名 7B

7B Q4_K_M（权重 ~4.7 GB 估）> 预算 2.78 GB ⇒ **跑不动**。
给三条路：① 等 available 回升（先关掉别的吃内存进程）；
② 降到 3B Q4；③ 7B + `Q3_K_M` + ctx=2048（质量与速度都要实测，且必须披露降级）。
**让用户选**，⛔ 不擅自降级后悄悄跑。

## 8. 与其他 skill 的分工

- 选定之后怎么起 / 验 / 停 → `local-llm-deployer`
- 两个候选怎么比、能不能写进 memory → `llm-eval-gatekeeper`
