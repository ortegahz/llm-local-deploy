# manu/memory/ — 本仓库记忆库（入口说明）

> **一句话**：`memory.md` 是**入口 + 活章**；历史正文在 `archive/`（只增不改）；
> **方法去 `manu/skills/`，不要写进 memory**。
> 本文件回答四件事：**这库有什么 / 新条目写哪 / 怎么找 / 怎么验**。

---

## 1. 体系总览

| 路径 | 是什么 | 写什么 |
|:--|:--|:--|
| `memory.md` | **主索引 + 活章** | 当前口径 / 铁律速览 / 状态快照 / 关键真值 / 结论登记 / 未验证清单 / 导航表 / 专题档清单 |
| `memory_compact.md` | **5 分钟上手卡** | 新会话 5 分钟建立上下文 |
| `rules.md` | **铁律正文** | 不可协商约束全文，动手前必读 |
| `archive/` | **历史分卷** | 活章超窗后整节切入，**只增不改**（见该目录 README） |
| `<主题>_<YYYYMMDD>.md` | **专题档** | 单一主题深挖（一次环境实测、一次事故、一次交付） |
| `handoff_template.md` | 交接模板 | 交接摘要（成品 ≤ 40 行） |
| `manu/skills/` | **方法层** | 「怎么做」：SOP、判别标准、验收契约 |

## 2. 新条目写哪里

| 你要写的东西 | 写到哪 | 怎么写 |
|:--|:--|:--|
| **新章节**（今天做了什么 / 结论变了） | `memory.md` 活章 | 追加 `## §NNN（日期）· 标题`，**同时在导航表加一行** |
| **专题深挖**（一个主题） | `manu/memory/<主题>_<YYYYMMDD>.md` | 独立文件，并在 `memory.md` 专题档清单登记 |
| **铁律**（新增 / 改判） | `rules.md` | 追加到对应小节；同步在 `memory.md` 铁律速览补一行 |
| **SOP / 方法 / 判据** | `manu/skills/<name>/SKILL.md` | **不写进 memory**；在 `manu/skills/REGISTRY.md` 登记 |
| **数字 / 结论 / 缺陷定性 / 交付件 / 旧数字作废** | `memory.md` + 必要时专题档 | **当轮回写**，不许留到下一轮 |
| **交接** | `manu/memory/handoff_<日期>_<主题>.md` | 用 `handoff_template.md`，≤ 40 行 |

🔴 **回写触发器**（命中任一条 ⇒ 当轮必须写）：结论变 / 口径变 / 缺陷定性 / 交付件变 /
旧数字作废 / 要交接 / 工程结构变。**没变就别重写**（memory 是事实源，噪声稀释真值）。

## 3. 怎么找

| 你要找 | 去哪 |
|:--|:--|
| 当前状态 / 最新结论 | `memory.md` §2 状态快照 + §4 结论登记 |
| 某个数字的口径 | `memory.md` §3 关键真值；细节去对应专题档 |
| 某条纪律的正文 | `rules.md`（`memory.md` §1 只有速览） |
| 历史细节 | `memory.md` 导航表 → `archive/NN_*.md` 的具体节（**只读那一节**） |
| 怎么做（起服务 / 选型 / 门禁） | `manu/skills/REGISTRY.md` → 对应 `SKILL.md` |

## 4. 怎么验（自检）

```bash
# 结构：主档章节是否齐
sed -n '1,40p' manu/memory/memory_compact.md
grep -n '^## ' manu/memory/memory.md

# 冻结件没被偷改
md5sum manu/eval/smoke_prompts.jsonl manu/eval/gate_report.schema.json

# skill 源与部署副本一致
bash manu/skills/install_project_skills.sh --check

# 数字是否带口径（人工核对）：模型 md5 / 量化档 / ctx / threads / prompt md5 / n / 采样参数
```

🔴 **memory 里的每个数字都必须能回答「怎么来的」**：脚本相对路径 + 可复制命令 + 执行机 + 产物路径。
拿不出口径的数字 ⇒ 标「未验证」或删掉，⛔ 不许留在 memory 里当结论。
