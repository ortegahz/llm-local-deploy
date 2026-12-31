---
name: llm-eval-gatekeeper
description: |
  Run the three-level gate on a local LLM service (L1 smoke, L2 single-concurrency
  performance, L3 quality on a frozen prompt set) and issue an auditable verdict
  (PASS / FAIL / INCOMPARABLE) with an explicit same-source comparability proof.
  Load this skill whenever the user asks 评测 / 跑个分 / 门禁 / 验收 / 能不能上线 /
  这个模型比基线好不好 / 吞吐多少 / 延迟多少 / TTFT / tok/s / 回归了没有 /
  重测一下 / 报告出一下 / 这个数字能信吗 / 跟上次比怎么样.
  Also load it when a gate report is incomplete, when a comparison across models or
  quantization tiers is requested, or when a number is about to be written into memory.
  Do NOT use it to start / stop / health-check a service (use local-llm-deployer),
  to choose a model or quantization tier (use llm-quant-selector), or to run anything
  heavier than a single-concurrency smoke benchmark without the user's explicit go-ahead.
descriptions:
  zh-Hans: "对本地 LLM 服务跑三级门禁（L1 冒烟 / L2 单并发性能 / L3 冻结集质量），带同源可比自证，产出可审计的 PASS / FAIL / INCOMPARABLE 判决。"
displayNames:
  zh-Hans: "本地 LLM 门禁与验收"
---

# LLM Eval Gatekeeper

**判决只允许三种**：`PASS` / `FAIL` / `INCOMPARABLE`。
`INCOMPARABLE` 不是失败，是**诚实**：口径没对齐就不许给结论。

## 0. 硬边界

1. **口径先于数字**：没有 `model_file.md5` / `prompts.md5` / ctx / threads / 采样参数，
   报告**不得**作为基线，数字**不得**进 memory。
2. **不许把 FAIL 改成 PASS**：修缺陷或改口径后**重跑**，不许改报告字段凑绿。
3. **不许覆盖基线**：基线只增不改（`manu/eval/baseline/`，新文件新名）。
4. **不越级对比**：跨模型 / 跨量化档 / 跨 ctx / 跨线程 / 跨并发度的数字**不可直接比**；
   要比就重跑成同源。
5. **不加权求和**：吞吐、延迟、质量、内存**各判各的**；⛔ 不合成一个总分。
6. **报 n 与分布**：只给 mean 不给 n 的数字不合格；至少给 median + n（`bench_smoke.py` 已如此）。
7. **mock 不是基准**：`manu/tools/mock_openai_server.py` 的数字只验工具链，⛔ 不进报告、不进 memory。
8. **重活需授权**：单并发冒烟以外的评测（长跑 / 大评测集 / 多并发）必须用户当轮授权。

## 1. Inputs to collect

| 输入 | 怎么拿 | 缺了怎么办 |
|:--|:--|:--|
| 被测服务 | `base_url` + `model`（`/v1/models` 里的 id） | 服务没起 ⇒ 转 `local-llm-deployer` |
| 权重真值 | 文件名 + `md5sum` + 量化档 | 缺 md5 ⇒ 报告不可作基线（仍可作当次参考） |
| 服务端参数 | ctx / threads / parallel / batch | 缺 ⇒ 问启动方或看启动命令；⛔ 不猜 |
| prompt 集 | `manu/eval/smoke_prompts.jsonl`（+ md5） | 换集 ⇒ 记 md5，旧基线作废 |
| 基线 | `manu/eval/baseline/<name>.json` | 没有基线 ⇒ 只出绝对数字，**不做对比结论** |
| 阈值 | 用户给（延迟上限 / 吞吐下限 / 质量下限） | 没有 ⇒ 只报数字，verdict 只能给链路 PASS 或 INCOMPARABLE |

## 2. 三级门禁

### L1 冒烟（必跑，最便宜）

- `python3 manu/tools/healthcheck.py --base-url <url> --model <id>` → 必须 `PASS`；
- `bench_smoke.py` 跑冻结 5 条 prompt → `n_fail = 0`；
- 服务日志无 fatal / 无 OOM（看 `logs/<服务>.log` 末段）；
- 边界各测一次并**记录行为**（不设通过标准，除非用户给）：空 prompt、超长 prompt（触发 ctx 截断或报错）。

### L2 性能（单并发，口径必须齐）

```bash
python3 manu/tools/bench_smoke.py --base-url <url> --model <id> \
  --prompts manu/eval/smoke_prompts.jsonl --n 5 --max-tokens 64 \
  --out runs/bench/<ts>.json
```

- **单并发**（`concurrency = 1`）；多并发数字与单并发基线**不可比**。
- 必报：`ttft_s_median` / `tok_per_s_median` / `n` / `n_fail` + 口径（ctx / threads / 量化档 / max_tokens / temperature）。
- `tokens_src` 若是 `chunk_count` 而不是 `usage`，必须标注（token 数是估的）。

### L3 质量（冻结评测集 + 固定采样）

- 用**独立评测集**（不是 5 条冒烟 prompt）；记录评测集路径 + md5 + n。
- 采样固定：`temperature = 0`、`top_p = 1`、能设 `seed` 就固定；`max_tokens` 写进报告。
- 指标按任务定（准确率 / 精确匹配 / 人工判定），**报指标 + n + 评测集版本**。
- ⛔ 5 条冒烟 prompt **不得**当质量基线。

## 3. 同源可比自证（要跟基线比，就逐项打勾）

| 项 | 判据 | 不满足 |
|:--|:--|:--|
| `same_model_file_md5` | 权重 md5 相同 | 换模型了 ⇒ 重跑基线 |
| `same_prompts_md5` | prompt 集 md5 相同 | 换集 ⇒ INCOMPARABLE |
| `same_ctx` | ctx 相同 | 改了 ctx ⇒ KV 与速度都变，INCOMPARABLE |
| `same_threads` | threads 相同 | 改了线程 ⇒ 吞吐不可比 |
| `same_sampling` | temperature / top_p / seed / max_tokens 相同 | 改了 ⇒ 质量不可比 |
| `same_concurrency` | 并发度相同（默认 1） | 多并发 vs 单并发 ⇒ INCOMPARABLE |

**任一项 false ⇒ verdict 必须是 `INCOMPARABLE`**，并在 `notes` 里写清差在哪。

## 4. 报告契约

字段以 `manu/eval/gate_report.schema.json` 为准（`schema_version = gate_report/1`），必填：
`schema_version` / `generated_at` / `base_url` / `model` / `params{ctx,threads}` /
`prompts{path,md5,n}` / `sampling{temperature,top_p,max_tokens}` /
`levels{L1,L2,L3}`（未跑写 `null` 并在 `notes` 说明）/ `verdict` /
`comparability{...}` / `resource_readings{before,after}`。
建议同时给 `model_file{name,md5,quant}` 与 `engine`（缺 `md5` ⇒ 不可作基线）。

🔴 当前**没有自动校验器** ⇒ 交付前**人工逐字段核对**必填清单；缺项就在 `notes` 里写明。

## 5. Procedure

1. `bash manu/tools/resource_gate.sh --json` → 记 `before`（起服务/跑评测前）。
2. L1：healthcheck + 5 条冒烟 + 看日志。FAIL ⇒ 直接 `FAIL`，不必往下跑。
3. L2：单并发冒烟基准，报告落 `runs/bench/`。
4. L3：仅当用户授权且有评测集时跑；否则 `levels.L3 = null` + `notes` 说明。
5. 填 `comparability`（与基线逐项比对）；要对比就**先看这一节**，不可比就停。
6. 出 `verdict`：`L1 FAIL` ⇒ `FAIL`；要对比但不可比 ⇒ `INCOMPARABLE`；
   有阈值且不达标 ⇒ `FAIL`；其余 ⇒ `PASS`。
7. `resource_gate.sh --json` → 记 `after`。
8. 报告落 `runs/gate/<ts>.json`（产物，不入库）；**基线**另存 `manu/eval/baseline/<name>_<date>.json`（小文本，可入库、冻结）。
9. 关键结论回写 memory（事实层）：模型 + 量化档 + md5 + ctx/threads + 数字 + n + 判决 + 报告路径。

## 6. Output contract

1. **判决**：PASS / FAIL / INCOMPARABLE + 一句话理由。
2. **口径块**：模型文件 + md5 + 量化档 / 引擎 / ctx / threads / parallel / prompt 集 md5 + n / 采样参数 / 并发度。
3. **数字**：L2 的 median TTFT 与 tok/s（带 n、n_fail、tokens_src）；L3 的指标（带 n 与评测集版本）。
4. **可比性**：`comparability` 逐项 true/false + 不可比项说明。
5. **资源读数**：before / after 的 `resource_gate.sh --json` 原文。
6. **复现命令**：完整命令 + 执行机 + 报告路径。
7. **未跑/未验证清单**：哪一层没跑、为什么；哪些数字是估算。

## 7. Failure handling

| 症状 | 判定 | 动作 |
|:--|:--|:--|
| healthcheck FAIL | 服务不可用 | `FAIL`；转 `local-llm-deployer` 排障，修完**重跑** |
| 冒烟有 `n_fail > 0` | 链路不稳 | `FAIL`；看失败记录的 `error` 字段与服务日志 |
| 报告缺 `model_file.md5` | 不可作基线 | 补 md5 重出报告；⛔ 不许先写结论后补 |
| 与基线口径不一致 | 不可比 | `INCOMPARABLE`；给「重跑基线」或「对齐口径」两条路 |
| 数字比基线好但口径变了 | **假提升** | 明确写「口径变了，不可比」，⛔ 不许报提升 |
| 阈值未定义 | 无从判定 | 只报绝对数字；verdict 给链路 `PASS` 并在 `notes` 写「未设阈值，未做达标判定」 |
| 跑评测时 swap 飙升 / 变慢 | 资源超预算 | 停（`stop_server.sh`），降 ctx 或换档；把降级写进报告与汇报 |
| 有人想改基线数字 | 违规 | 拒绝；基线只增不改，新开文件 |

## 8. Examples

### Example 1 — 首次部署后的门禁（无基线）

L1 PASS + L2（n=5，median TTFT / tok/s）+ L3 未跑（无评测集）。
`comparability.baseline_report` 空 ⇒ 不做对比结论；verdict = `PASS`（仅链路），
`notes` 写「未设阈值；L3 未跑；无基线」。报告落 `runs/gate/`，**不入基线目录**
（缺 `model_file.md5` 时尤其不许入）。

### Example 2 — 「新量化档比旧档快 30%，能不能上？」

先看 `comparability`：`same_quant` 变了、`same_prompts_md5` 相同，但**量化档不同 ⇒
跨档不可直接比 tok/s**。做法：① 同 prompt 集、同 ctx、同线程、同采样各跑一次；
② L3 质量必须一起跑（否则「更快」可能只是更烂）；③ 报告写
`comparability.same_model_file_md5 = false` ⇒ verdict = `INCOMPARABLE`，
并给出「重跑旧档基线后同源对比」的路径。⛔ 不许只报「快 30%」。

## 9. 与其他 skill 的分工

- 服务没起 / 起不来 / 要停 → `local-llm-deployer`
- 选模型与量化档、算预算 → `llm-quant-selector`
- 工具链本身是否可信 → `bash manu/tools/selftest_tools.sh`（mock，⛔ 不产出门禁数字）
