# manu/eval/baseline/ — 门禁基线报告（冻结）

> 基线报告是**小体积可审计证据文本**，允许入库；运行产物（`runs/gate/`）不入库。
> 🔴 **只增不改**：要更新基线就新开文件（`<name>_<YYYYMMDD>.json`），旧基线留档不覆盖。

## 放什么

一份合格基线 = `llm-eval-gatekeeper` 产出、且**通过 `manu/eval/gate_report.schema.json`
全部必填字段**的 `gate_report.json`（含 `model_file.md5` 与 `prompts.md5`）。

## 当前状态（2026-12-31 建仓）

**空** —— 本仓库尚未部署任何模型、尚未产生任何基线。
第一份基线必须来自一次真实服务 + 真实权重的完整三级门禁，且汇报里带资源读数。

## 怎么用

```bash
# 与基线比之前，先自证同源可比（llm-eval-gatekeeper §3）
md5sum manu/eval/baseline/<name>.json manu/eval/smoke_prompts.jsonl
```

`comparability.*` 任一项为 false ⇒ 门禁只能给 `INCOMPARABLE`，不许给 PASS/FAIL 结论。
