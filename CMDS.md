# CMDS.md — llm-local-deploy 命令手册

> 每条命令都可直接复制执行（**cwd = 本仓库根**）。
> 🔴 标 **【需授权】** 的命令会下载 / 起常驻服务 / 跑推理，**必须用户当轮明确授权**才允许执行（铁律 〇之三）。
> 标 **【未验证】** 的是候选命令：本机尚未执行过（缺二进制 / 缺 pip / 缺 cmake，见 `manu/memory/env_host_20261231.md`）。

## env（本机，2026-12-31 实测）

```bash
# 事实快照：12 逻辑核 i5-10500 / ~15.3 GB RAM / 无 GPU / 无 docker / 无 pip / 无 cmake
nproc; free -m | head -2; uptime
command -v llama-server ollama vllm docker cmake python3 git rsync   # 预期：只有 python3 / git / rsync
```

## 资源闸门（起任何服务 / 评测前必跑）

```bash
bash manu/tools/resource_gate.sh              # 打印 available / swap / load / nproc / GPU 读数 + 判定
bash manu/tools/resource_gate.sh --json       # 同上，机器可读（写进汇报用）
# 退出码：0 放行（含 🟡 警告）/ 1 🔴 拒绝（available<2048MB 或 load≥nproc）/ 2 用法错误
```

## 装推理引擎（本机缺二进制；两条候选路径，均【需授权】+【未验证】）

```bash
# 路径 A：官方预编译二进制（推荐；不需要 cmake）
#   1) 从 llama.cpp 的 GitHub Releases 下载对应平台压缩包并解包到 engines/llama.cpp/
#   2) 把解包出的 bin 目录加进 PATH，或用环境变量指给启动脚本：
#      export LLAMA_SERVER_BIN="$PWD/engines/llama.cpp/bin/llama-server"
#   🔴 engines/ 是大件产物，已在 .gitignore 里；本仓库不跟踪任何引擎二进制。

# 路径 B：源码编译（本机有 gcc/g++/make，但**缺 cmake** ⇒ 需先装 cmake）
#   cmake -B build -DGGML_NATIVE=ON && cmake --build build -j 4 --target llama-server
#   🔴 -j 钉 4（铁律二：禁止按 nproc 扇出）

# 路径 C（GPU 机器才考虑）：vLLM —— 本机无 GPU 且无 pip，**当前不可用**
#   python3 -m pip install vllm   # 需要先有 pip；本机 python3 3.14.4 无 pip 模块
```

## 拿模型权重（【需授权】+【未验证】；候选，尺寸为估算，实测为准）

```bash
# 候选小模型（CPU + Q4_K_M 起步；文件名为常见命名，下载前请以仓库实际文件列表为准）
#   Qwen/Qwen2.5-1.5B-Instruct-GGUF      约 1.1 GB（估算）
#   Qwen/Qwen2.5-3B-Instruct-GGUF        约 2.0 GB（估算）
#   Qwen/Qwen2.5-7B-Instruct-GGUF        约 4.7 GB（估算，本机 available≈5 GB ⇒ 风险高）
# 下载方式（需 huggingface-cli，本机当前没有 ⇒ 先装或改用浏览器/curl 手动落盘）：
#   huggingface-cli download Qwen/Qwen2.5-1.5B-Instruct-GGUF <文件名>.gguf --local-dir models/
#   🔴 token 只走 ~/.cache/huggingface 或 .env，⛔ 不进 argv / 日志 / 仓库（铁律九）
# 落盘后立刻登记：md5 + 文件大小 + 来源 → manu/memory/models_<YYYYMMDD>.md
md5sum models/*.gguf
```

## 起服务（llama.cpp，单机单服务）

```bash
# 【需授权】常驻启动（内部先跑资源闸门；setsid nohup + pidfile + 日志落 logs/）
bash manu/tools/serve_llama_cpp.sh \
  --model models/<模型>.gguf \
  --port 8080 \
  --ctx 4096 \
  --threads 4 \
  --alias local-chat

# 前台调试（不加 --daemon，Ctrl-C 即停；日志直接打屏）
bash manu/tools/serve_llama_cpp.sh --model models/<模型>.gguf --port 8080 --ctx 2048 --threads 4 --foreground

# 退出码：0 起好 / 2 用法 / 3 资源闸门拒绝 / 4 缺 llama-server 或模型文件 / 5 端口被占
```

## 健康检查（服务起来后立刻跑）

```bash
python3 manu/tools/healthcheck.py --base-url http://127.0.0.1:8080
python3 manu/tools/healthcheck.py --base-url http://127.0.0.1:8080 --model local-chat --timeout 120
# 退出码：0 PASS / 1 FAIL / 2 用法
```

## 冒烟基准（单并发；【需授权】）

```bash
python3 manu/tools/bench_smoke.py \
  --base-url http://127.0.0.1:8080 \
  --model local-chat \
  --prompts manu/eval/smoke_prompts.jsonl \
  --n 5 --max-tokens 64 \
  --out runs/bench/$(date +%Y%m%d_%H%M%S).json
# 报告含：每条 prompt 的 TTFT / 总时长 / 生成 token 数 / tok·s⁻¹ + median + n + 口径字段
```

## 下线（幂等；只杀 pidfile 里的进程）

```bash
bash manu/tools/stop_server.sh --pidfile logs/llm_server_8080.pid
# 退出码：0 已停或本来就没在跑 / 1 pidfile 指向的进程不是本工程起的服务（拒绝杀）/ 2 用法
```

## skill 部署与校验

```bash
bash manu/skills/install_project_skills.sh            # 源 → .codex/skills + ~/.codex/skills（覆盖前 .bak_<ts> 备份）
bash manu/skills/install_project_skills.sh --check    # 只比对不改；任何 md5 不一致 ⇒ 退出码 1
# 新会话里验证被发现（cwd = 本仓库根）：
codex debug prompt-input hi | tr ',' '\n' | grep -oE 'local-llm-deployer|llm-quant-selector|llm-eval-gatekeeper'
```

## memory 维护（回写触发器：结论/口径/缺陷定性/交付件/旧数字作废/交接/结构变化 ⇒ 当轮必须写）

```bash
sed -n '1,60p' manu/memory/memory_compact.md     # 5 分钟卡
sed -n '1,120p' manu/memory/rules.md             # 铁律正文
grep -n '^## ' manu/memory/memory.md             # 主档章节
md5sum manu/eval/smoke_prompts.jsonl             # 冻结件 md5（改动必须留档）
```

## git（本仓库 local identity 已配；全局 identity 仍未配置）

```bash
git status --porcelain
git log -1 --stat                        # 首次提交内容
git ls-files | wc -l                     # 只应是源（md / sh / py / json / jsonl）
git check-ignore -v logs/ runs/ .idea/   # 确认中间产物被忽略
```

🔴 **永不提交**：`logs/`、`runs/`、`models/`、`engines/`、`.env`、`__pycache__/`、`.idea/`（已在 `.gitignore`）。
提交前自检：`git diff --cached --name-only` 里出现 `.log` / `.pid` / `.gguf` / `pycache` ⇒ 停下修 `.gitignore`。
