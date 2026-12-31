# manu/skills/ — 本工程专用 skill 索引（REGISTRY）

> **定位**：方法层（怎么做）。**事实层（做过什么 / 当前是什么）在 `manu/memory/`**，
> ⛔ 不要在 skill 里写实验历史，也不要在 memory 里写操作步骤。
> 唯一编辑源 = 本目录；部署副本由 `install_project_skills.sh` 生成（repo 级 + 用户级）。

---

## 1. 当前 Skill 速查

| # | Skill | 一句话能力 | 典型触发语 |
|:--|:--|:--|:--|
| 1 | `local-llm-deployer` | 在本机起 / 验 / 停一个本地 LLM 推理服务（资源闸门 + 线程钉死 + pidfile 下线） | 本地部署、起服务、跑起来、把这个 gguf 跑起来、健康检查、端口占用、503、停服务、下线 |
| 2 | `llm-quant-selector` | 从实测内存预算倒推该跑哪个模型、哪个量化档，收敛到两个可同源对比的候选 | 选哪个模型、用什么量化、Q4 还是 Q5、7B 能不能跑、内存够不够、GGUF 还是 AWQ、预算怎么算 |
| 3 | `llm-eval-gatekeeper` | 三级门禁（冒烟 / 单并发性能 / 冻结集质量）+ 同源可比自证 → PASS / FAIL / INCOMPARABLE | 评测、跑个分、门禁、验收、能不能上线、吞吐多少、TTFT、跟基线比、这个数字能信吗 |

## 2. 路由指南（先判问题类型，再选 skill）

| 用户在问 | 去哪个 skill | 不要去 |
|:--|:--|:--|
| 「帮我把模型跑起来 / 服务起不来 / 停掉」 | `local-llm-deployer` | 别用 gatekeeper 排障 |
| 「跑哪个模型 / 什么量化 / 跑得动吗」 | `llm-quant-selector` | 别在 deployer 里顺手选型 |
| 「测一下 / 跟上次比 / 能不能上线」 | `llm-eval-gatekeeper` | 别用 deployer 的健康检查冒充门禁 |
| 「工具脚本本身对不对」（无权重时） | `bash manu/tools/selftest_tools.sh`（mock 自检） | ⛔ mock 数字不许当性能结论 |
| 「环境是什么 / 之前结论是什么」 | `manu/memory/`（`memory_compact.md` → `rules.md` → `memory.md`） | 别翻 skill 找历史 |

## 3. 共同铁律（三个 skill 都受约束）

1. **任务边界**：只做用户交代的事；⛔ 禁止未授权的下载 / 起服务 / 推理 / 评测 / >5 min 重活。
2. **不量资源不干活**：先 `bash manu/tools/resource_gate.sh`（读数贴汇报）。
3. **线程钉死**：`OMP/MKL/OPENBLAS ≤ 4`，`--threads ≤ 4`；⛔ 不按 `nproc` 扇出。
4. **单机单服务**：同时只允许 1 个推理服务；换服务先 `stop_server.sh`。
5. **常驻写法**：`setsid nohup … > logs/<name>.log 2>&1 < /dev/null &` + pidfile；⛔ 不裸 `nohup &`、⛔ 不落 `/tmp`。
6. **口径随数字**：报数字必须带模型 md5 / 量化档 / ctx / threads / prompt 集 md5 / n / 采样参数。
7. **不越级对比、不加权求和**：跨量化档 / 跨 ctx / 跨并发不可直接比；多指标不合成总分。
8. **估算必须标注**：未实测的数字写「估算（未实测）」，⛔ 不许当实测写进 memory。
9. **密钥不进 argv / 日志 / 仓库**。
10. **禁止 `mmx-quota-router delegate`、禁止再起后台会话**（`max_depth = 1`）。

## 4. 命名与结构约束

- 目录名 = skill 名 = front matter 的 `name`：**kebab-case**（`local-llm-deployer`）。
- 每个 skill 目录**必须**有 `SKILL.md`；可选 `references/`（放长表格 / 速查卡）。
- front matter 必备：`name`、`description`（含**触发语**与 **Do NOT use it to …**）；
  中文可读性由 `descriptions.zh-Hans` / `displayNames.zh-Hans` 提供。
- 正文建议小节：硬边界 → Inputs to collect → Procedure → Output contract →
  Failure handling → Examples → 与其他 skill 的分工。
- ⛔ 不许把运行产物 / 日志 / 权重放进 skill 目录（仓库零数据）。

## 5. 安装与自检

```bash
bash manu/skills/install_project_skills.sh            # 部署（覆盖前 .bak_<ts> 备份）+ 逐文件 md5 校验
bash manu/skills/install_project_skills.sh --check    # 只比对不改；任何不一致 ⇒ 退出码 1
# 新会话里验证被发现（cwd = 本仓库根）：
codex debug prompt-input hi | tr ',' '\n' | grep -oE 'local-llm-deployer|llm-quant-selector|llm-eval-gatekeeper'
```

部署目标：`<repo>/.codex/skills/<name>/` + `${CODEX_HOME:-$HOME/.codex}/skills/<name>/`
（若 `~/.minimax/skills` 存在且可写，也一并部署）。
🔴 生效时机：`SKILL.md` 只在**新会话启动**时载入。

## 6. 维护流程（增 / 改 / 删）

1. **只改源**（本目录）；⛔ 禁止直接编辑 `.codex/skills/` 或 `~/.codex/skills/`。
2. 增删 skill ⇒ **同步改两处**：本文件 §1 速查表 + `install_project_skills.sh` 的 `SKILLS=(…)` 白名单。
3. 改完跑 `bash manu/skills/install_project_skills.sh`，**逐文件 md5 全绿**才算改完。
4. 副本与源不一致时**以源为准**，⛔ 不许反向覆盖源。
5. 方法变了而事实没变 ⇒ 只改 skill；结论 / 口径 / 数字变了 ⇒ 还要回写 `manu/memory/`。
