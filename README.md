# llm-local-deploy — LLM 本地部署工程

> **一句话**：在本机把开源 LLM 跑成**可复现、可验收、可下线**的本地推理服务（OpenAI 兼容接口），
> 全流程钉住资源、端口、线程与口径；**事实进 `manu/memory/`，方法进 `manu/skills/`**。
>
> **当前状态（2026-12-31 建仓）**：仓库骨架 + 记忆库 + 3 个专用 skill + 工具脚本已就位；
> **尚未下载任何权重、尚未起任何服务**（未获授权不自启动下载/推理）。

---

## 1. 为什么是 `manu/` 这一层

沿用 `qlib` / `ultralytics` 两个工程的既有约定（全局 `~/.codex/AGENTS.md` 里
「工程专属 skill：源 `<repo>/manu/skills/<name>/`」那条口径），本仓库把自研层统一放在 `manu/`：

| 路径 | 是什么 | 写什么 |
|:--|:--|:--|
| `AGENTS.md` | 工程入口规则（不可协商约束 / 必读顺序 / 环境 / 资源闸门） | 纪律，不写实验历史 |
| `CMDS.md` | 可复制的命令手册 | 「怎么跑」 |
| `manu/memory/` | **事实层**（本仓库自己的 memory） | 状态、实测数字、结论、缺陷定性、交接 |
| `manu/skills/` | **方法层**（本仓库专用 skill 的唯一编辑源） | SOP、判别标准、验收契约 |
| `manu/tools/` | 工具脚本（资源闸门 / 起停服务 / 健康检查 / 冒烟基准 / 工具自检） | 可执行源 |
| `manu/eval/` | **冻结**的冒烟 prompt 集 + 门禁报告契约 | 输入真值（改动需留档） |
| `manu/docs/` | 设计与拓扑说明 | 文档 |
| `.codex/skills/` | skill 的 **repo 级部署副本**（由安装脚本生成，勿手改） | 产物，不手改 |

## 2. 目录地图

```
llm-local-deploy/
├── AGENTS.md                      # 工程入口规则
├── README.md                      # 本文件
├── CMDS.md                        # 命令手册（env / gate / serve / health / bench / stop / skills）
├── .gitignore                     # 仓库零数据（权重 / 日志 / 产物一律不入库）
├── .gitattributes                  # 钉住 memory 与冻结件行尾，防 md5 假漂移
├── manu/
│   ├── memory/                    # 事实层
│   │   ├── README.md              # 记忆库入口（有什么 / 写哪 / 怎么找 / 怎么验）
│   │   ├── memory.md              # 主索引 + 活章（当前口径 / 状态 / 结论 / 导航表）
│   │   ├── memory_compact.md      # 5 分钟上手卡
│   │   ├── rules.md               # 铁律正文
│   │   ├── env_host_20261231.md   # 本机环境实测（CPU-only / 内存 / 缺哪些二进制）
│   │   ├── handoff_template.md    # 交接摘要模板（≤40 行）
│   │   └── archive/               # 历史分卷（只增不改）
│   ├── skills/                    # 方法层（唯一编辑源）
│   │   ├── REGISTRY.md            # skill 索引 + 路由 + 写 skill 规约
│   │   ├── install_project_skills.sh   # 白名单双部署 + 逐文件 md5 校验（--check）
│   │   ├── local-llm-deployer/SKILL.md     # 起服务 / 健康检查 / 下线
│   │   ├── llm-quant-selector/SKILL.md     # 选模型 + 选量化档（预算 → 参数 → 量化）
│   │   └── llm-eval-gatekeeper/SKILL.md    # 三级门禁 + 同源可比 + 报告契约
│   ├── tools/
│   │   ├── resource_gate.sh       # 起服务前资源闸门（available / load / swap / GPU）
│   │   ├── serve_llama_cpp.sh     # llama.cpp 服务启动模板（钉线程 / 端口 / 常驻写法）
│   │   ├── serve_vllm.sh          # vLLM 启动模板（仅 GPU 机器；本机无 GPU 会直接拒绝）
│   │   ├── stop_server.sh         # 按 pidfile 幂等下线（校验 cmdline 防误杀）
│   │   ├── healthcheck.py         # /health + /v1/models + 一次 chat 冒烟（纯标准库）
│   │   ├── bench_smoke.py         # 单并发 TTFT / 吞吐冒烟（纯标准库）
│   │   ├── mock_openai_server.py  # mock OpenAI 服务（**只做工具自检**，不是模型/基准）
│   │   └── selftest_tools.sh      # 工具链自检：mock 起服务 → healthcheck → bench → 下线
│   ├── eval/
│   │   ├── README.md              # 冻结件说明 + 改动留档流程
│   │   ├── smoke_prompts.jsonl    # 冻结冒烟 prompt 集（5 条）
│   │   ├── gate_report.schema.json# 门禁报告字段契约
│   │   └── baseline/              # 门禁基线报告（只增不改；建仓时为空）
│   └── docs/design.md             # 部署拓扑 + 决策记录入口
└── .codex/skills/                 # 部署副本（脚本生成）
```

## 3. 5 分钟上手

```bash
# 0) 先读 5 分钟卡 + 铁律
sed -n '1,80p' manu/memory/memory_compact.md
sed -n '1,120p' manu/memory/rules.md

# 1) 看本机资源闸门（起任何服务前必跑）
bash manu/tools/resource_gate.sh

# 2) 部署 skill（repo 级 + 用户级双部署，逐文件 md5 校验）
bash manu/skills/install_project_skills.sh
bash manu/skills/install_project_skills.sh --check
```

⚠️ **本机当前没有 `llama-server` / `ollama` / `vllm` / `docker`（2026-12-31 实测）**，
所以「起服务」这一步在装好推理引擎之前**必然停在缺二进制**——这是设计好的失败模式
（脚本不会自作主张下载或编译）。完整命令见 `CMDS.md`。

## 4. 三条最容易踩的线

1. **不量资源不起服务**：`bash manu/tools/resource_gate.sh` 读数必须贴进汇报；
   `available < 2 GB` 或 `load ≥ nproc` ⇒ 脚本直接拒绝（退出码 1）。
2. **不做未授权的重活**：下载权重、起常驻服务、跑评测（>5 min）都要**当轮明确授权**。
3. **不越级对比**：换模型 / 换量化档 / 换 ctx 的对比必须先自证「同源可比」，
   判据由 `llm-eval-gatekeeper` 统一给出，**绝不加权求和**多指标。
