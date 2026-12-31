# manu/eval/ — 冻结输入真值 + 门禁报告契约

> **定位**：这一层是**判据**，不是产物。改它等于改口径，必须留档。
> 🔴 **冻结件零改动**（`AGENTS.md` 铁律 〇之二）：不许原地改写，只能新开版本文件。

## 1. 有什么

| 文件 | 是什么 | 冻结 md5（2026-12-31 建仓时） |
|:--|:--|:--|
| `smoke_prompts.jsonl` | 5 条冒烟 prompt（中文，覆盖解释 / 翻译 / 格式 / 代码 / 分类） | `6f60ad76c344a6537057be32a1ba8eb4` |
| `gate_report.schema.json` | `llm-eval-gatekeeper` 的门禁报告字段契约 | `dda3620f6a5f298ab4750edd988348cc` |
| `baseline/` | 门禁**基线报告**存放处（只增不改；当前为空，见该目录 README） | — |

## 2. 怎么用

```bash
# 冒烟基准默认就读这个 prompt 集（bench_smoke.py 的 --prompts 默认值）
python3 manu/tools/bench_smoke.py --base-url http://127.0.0.1:8080 --model <alias> \
  --prompts manu/eval/smoke_prompts.jsonl --n 5 --max-tokens 64 --out runs/bench/<ts>.json

# 校验冻结件没被偷改
md5sum manu/eval/smoke_prompts.jsonl manu/eval/gate_report.schema.json
```

## 3. 要改怎么办（不许原地改）

1. **新开版本文件**：`smoke_prompts_v2.jsonl`（或 `gate_report.schema.v2.json`），**保留 v1 原字节**；
2. **在 `manu/memory/` 留档**：新 md5 + 改动理由 + 生效日期 + 旧基线是否作废（铁律四：当轮回写）；
3. **门禁报告里写清用的是哪一版**（`prompts.path` + `prompts.md5` 字段就是干这个的）；
4. **跨版本数字不可直接比**：prompt 集变了 ⇒ `comparability.same_prompts_md5 = false`
   ⇒ 门禁只能给 `INCOMPARABLE`，要重跑基线才能比。

## 4. 为什么只有 5 条

冒烟的目的是**验证链路通**（端点 / 模板 / 流式 / 采样参数），不是评质量。
质量结论必须用**独立评测集**并单独留档（见 `llm-eval-gatekeeper` 的 L3 一节）；
把 5 条冒烟 prompt 当质量基线是明确禁止的用法。
