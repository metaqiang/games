# AI 游戏开发工具链配置与 15 项目调研报告

## 1. 本机硬件与环境检测结果

- **操作系统**：macOS 27.0.1（Apple Silicon ARM64）
- **处理器 / GPU**：Apple M4（10 核：4 性能核 + 6 能效核），Apple Metal 集成 GPU
- **内存 / 统一显存**：16 GB Unified Memory
- **可用磁盘空间**：约 24 GB（安装 Godot + Blender 后约余 22 GB）— **磁盘空间偏紧，是选型关键约束**
- **AI 编程工具**：Google Antigravity（支持 `AGENTS.md`/`GEMINI.md`、`.agents/skills/`、`~/.gemini/config/mcp_config.json` 与并行子代理）
- **已就绪软件与版本**：
  - `godot`: `4.8.stable.official`（`/Applications/Godot.app` -> `/opt/homebrew/bin/godot`）
  - `blender`: `5.3.1`（`/Applications/Blender.app` -> `/opt/homebrew/bin/blender`）
  - `python3`: `3.14.3`（含 `Pillow`、`NumPy`）
  - `uv` / `uvx`: `0.8.14`（`/Users/metaqiang/.local/bin/uvx`）
  - `git`: `2.54.0`、`ffmpeg`、Homebrew `7.0.21`
- **检测到的本机环境异常**：Homebrew 的 `node`（25.8.0）缺少 `/opt/homebrew/opt/llhttp/lib/libllhttp.9.3.dylib` 动态库（因 `llhttp` 已升级至 `9.4.3`）。本套 Godot + Python/`uv` 工具链已规避对 `npx` 的强依赖；若后续需要使用 Node/npx，可执行 `brew reinstall node` 修复。

---

## 2. 15 个 GitHub 开源项目逐一调研与筛选决策

> 决策原则：**不盲目安装全部 15 个项目**；单引擎聚焦 **Godot 4.8** + **3D 像素风**；优先**免费、本地、轻量**；付费 API 明确告知费用且默认不接入。

| # | 项目名称 | GitHub 仓库 | 许可证 | 真实安装/接入方式（核验自 README） | 本次决策 | 决策理由 |
|---|---|---|---|---|---|---|
| 1 | Claude-Code-Game-Studios | `Donchitos/Claude-Code-Game-Studios` | MIT | `git clone` 模板 + `.claude/` 工作室工作流 | **借鉴精简落地** | 核验 README 发现其主要面向 Claude Code 与浏览器原型（Godot 路由尚未实战验证）；已提炼其多层工作室分工与验收机制落地为 Antigravity `AGENTS.md` + `docs/STUDIO_ARCHITECTURE.md` |
| 2 | awesome-gamedev-agent-skills | `gamedev-skills/awesome-gamedev-agent-skills` | Apache-2.0 | `npx skills add` 或复制 `skills/` 子目录 | **按需采用 Godot 子集** | 已从真实仓库复制 8 个 Godot 专属技能 + 4 个核心学科技能（`game-feel`/`game-visuals`/`camera-systems`/`audio-design`）至 `.agents/skills/`，剔除 Unity/Unreal/Roblox 噪音 |
| 3 | Universal Modder | `rehan-remade/universal-modder` | MIT | 插件安装 + `uv` + 可选 Fal 付费 API | **跳过** | 专用于逆向和修改既有 PC 游戏制作 Mod，不适用于全新原创 Godot 游戏开发 |
| 4 | Godogen | `htdt/godogen` | MIT | 复制 `skills/engine-guide` 至 `.agents/skills/`（Antigravity 必须复制而非软链） | **核心采用** | 原生适配 **Antigravity + Godot 4**，提供关键的无头检查、macOS `--write-movie` 录帧及静默陷阱指南；**未启用**其付费云端 API（OpenAI/Gemini/xAI/Tripo） |
| 5 | OpenGame | `nexu-io/opengame` | Apache-2.0 | Node 22+ / Git LFS 克隆启动 Web Studio | **跳过** | 偏向 Web/Playable Ads 小游戏工作室，与原生 Godot 3D 像素风目标不匹配 |
| 6 | Unity MCP | `CoplayDev/unity-mcp` | MIT | Unity Package Manager Git URL + `uv` | **跳过** | Unity 专用（遵循单引擎原则，不同时安装多引擎） |
| 7 | Godot AI | `hi-godot/godot-ai` | MIT | `addons/godot_ai` 插件 + `uvx --from godot-ai==4.6.2 godot-ai attach --port 8642 --ws-port 9500` | **核心采用** | 已部署 v4.6.2 插件至 `game/addons/godot_ai/`、预热 `uvx` 缓存，并写入 Antigravity `~/.gemini/config/mcp_config.json`（v4 使用安全 stdio attach 桥接，非旧版裸 HTTP） |
| 8 | Epic 官方 Unreal 插件 | `EpicGames/unreal-engine-skills-for-claude-code-plugin` | MIT | Claude Code 插件市场 + UE 5.8+ Unreal MCP | **跳过** | UE5 体积超 100 GB，远超本机 24 GB 可用磁盘且非目标引擎 |
| 9 | DSH Game Studio | `ZSeven-W/dsh-game-studio` | MIT | `dsh plugin add @zseven-w/dsh-game-studio` | **跳过** | DeepSeek Harness 单文件 HTML 网页游戏原型插件，非 Godot 原生管线 |
| 10 | Blender MCP | `ahujasid/mcp-for-blender` | GPL-3.0 | `uvx mcp-for-blender` + `blender_mcp.py` 插件（端口 9876） | **核心采用** | 已安装并启用 `blender_mcp.py` 至 Blender 5.3 用户偏好，预热 `uvx mcp-for-blender` v2.7.0，并写入 Antigravity `mcp_config.json` |
| 11 | Blender Skills | `arjun988/blender-skills` | MIT | 复制 `.claude/skills/` 对应子目录至 `.agents/skills/` | **按需采用子集** | 已引入 7 个高相关 3D 像素/低模与 Godot 导出技能（`voxel-style`、`pixel-art-style`、`lowpoly-style`、`godot-export`、`asset-optimization`、`collision-proxy`、`qa-review`） |
| 12 | Scenario Skills | `scenario-labs/skills` | MIT（技能）/ 商业付费（API） | `https://mcp.scenario.com/mcp`（OAuth/API Key） | **暂不安装（付费 API）** | 技能仓免费，但通过 Scenario MCP 生成图像/3D/音频需消耗商业订阅 Credits；遵循本地免费优先原则，如需接入请先授权 |
| 13 | ACE-Step 1.5 | `ACE-Music/ACE-Step-1.5` | MIT / 开源 | `git clone` + `uv sync` + `uv run acestep`（Apple Silicon MLX 支持） | **暂缓安装（磁盘 10GB）** | 免费开源且支持 M4 MLX，但模型权重+环境需约 **10 GB** 磁盘（本机仅余 24 GB）。3D 像素风优先使用零权重、零费用的本地 Python 8-bit/16-bit Chiptune 合成器；下方保留完整安装命令供按需启用 |
| 14 | Playwright | `microsoft/playwright` | Apache-2.0 | `npm init playwright@latest` + `npx playwright install` | **跳过（原生引擎）** | 网页游戏测试工具；本次为原生 Godot 4.8 游戏，改用 Godot 原生无头单测 + `--write-movie` 模拟操作截图闭环（若导出 HTML5 版再启用） |
| 15 | Guizang Game Skill | `op7418/guizang-game-skill` | AGPL-3.0 | 克隆并导入 `SKILL.md` | **跳过** | 面向 Three.js 单 HTML 网页游戏，且 AGPL-3.0 具强传染性，与 Godot 原生管线不符 |

---

## 3. 已落地的工具链配置与调用方式

### 3.1 Antigravity 全局 MCP 配置（`~/.gemini/config/mcp_config.json`）
仓库模板见 [tools/mcp_config.json](../tools/mcp_config.json)，已通过 `python3 tools/install_mcp_config.py` 合并写入 `~/.gemini/config/mcp_config.json`：
- **`godot-ai`**：打开 Godot 4.8 编辑器加载 `game/project.godot`（`godot_ai` 插件已启用），Antigravity 重载 MCP 后即可通过 stdio attach 直接操作场景树、节点、材质、脚本与运行测试。
- **`blender-mcp`**：打开 Blender 5.3.1，在 3D 视口按 `N` -> **MCP for Blender** 面板即可确认监听 `localhost:9876`（插件已自动启用），供 Antigravity 实时建模与材质调节；无界面批处理时也可直接运行 `blender --background --python <script.py>`。

### 3.2 Antigravity 工作区持久化指令与 Skills
- 持久化规则见 [AGENTS.md](../../AGENTS.md) 和 [GEMINI.md](../../GEMINI.md)。
- 已安装 Skills（共 21 个，全部实体复制至 `.agents/skills/`）：
  - 核心流水线：`pixel3d-studio-pipeline`、`engine-guide`
  - Godot 工程：`godot-3d-essentials`、`godot-gdscript`、`godot-nodes-scenes`、`godot-physics`、`godot-shaders`、`godot-audio`、`godot-ui-control`、`godot-gdscript-headless-testing`
  - 游戏学科：`game-feel`、`game-visuals`、`camera-systems`、`audio-design`
  - Blender 3D 像素/导出：`blender-voxel-style`、`blender-pixel-art-style`、`blender-lowpoly-style`、`blender-godot-export`、`blender-asset-optimization`、`blender-collision-proxy`、`blender-qa-review`

### 3.3 常用自动化命令
```bash
# 1. 启动可玩 Demo
godot --path game

# 2. 在 Godot 编辑器中打开（自动加载 Godot AI MCP 插件）
godot --editor --path game

# 3. 批量用 Blender 5.3 重新生成 3D 体素像素风 .glb 资产
blender --background --python tools/blender_models/generate_voxel_assets.py

# 4. 重新生成 16x16/32x32 像素贴图与 8-bit/16-bit Chiptune BGM/SFX
python3 tools/art_gen/generate_pixel_textures.py
python3 tools/audio_gen/generate_chiptune_audio.py

# 5. 运行全套自动化质检（数值平衡蒙特卡洛 CI + 导入 + 编译检查 + 31 项单测 + 三层肉鸽实机录帧）
python3 tools/balance/simulate_balance.py
python3 tools/qa/run_qa_suite.py --tag steam_final --frames 760
```

### 3.3.1 数值策划与无头平衡 CI/CD（吸收 Headless Game Balance / Mechflow / Game Balance Check 范式）
- **单一数据源**：`game/data/balance_config.json` 统一管理玩家三段连斩倍率、冲刺暴击、弹反伤害、1–3 层怪物成长、Boss 数值、木箱掉心概率、8 张肉鸽祝福卡增益与 `S/A/B/C` 评级阈值，Godot 运行时（`BalanceDB`）与无头仿真脚本完全共享同一配置。
- **蒙特卡洛仿真与回归门禁**：`python3 tools/balance/simulate_balance.py` 基于固定随机种子批量跑 2,100 局（新手/熟练/高手 3 档操作模型 + 全部 8 张祝福卡公平度对比），输出 `tools/balance/balance_report.json` 与可视化曲线图 `tools/balance/balance_curves.png`；若出现难度断层、Boss 过脆/过肉、回血通胀或某张祝福卡超模/废卡，自动以非零退出码拦截提交。
- **外部数值工具延伸参考**：若后续扩展复杂 MMO/卡牌经济网，可按需接入 `nitzangames/headless-game-balance`、`Yalton/mechflow`（YAML + MCP 参数寻优）、`NVlabs/Skill2Env`（Game Balance Check / Game Economy Designer）与 `FlorianRupp/GEEvo`；当前轻量实战已内化为 `.agents/skills/game-balance-designer/SKILL.md` 与零依赖本地 Python CI。

### 3.4 可选扩展：按需安装 ACE-Step 1.5（本地 AI 音乐）
当磁盘空间充裕（建议预留 ≥12 GB）且需要写实/管弦/人声音乐时，可按官方 README 启用：
```bash
git clone https://github.com/ACE-Music/ACE-Step-1.5.git ~/tools/ACE-Step-1.5
cd ~/tools/ACE-Step-1.5
uv sync
uv run acestep-api   # 本地 REST API，支持 Apple Silicon MLX
```

---

## 4. 故障排查手册（Troubleshooting）

1. **Antigravity 看不到新配置的 MCP 工具**
   - 在 Antigravity UI 点击 `... > MCP Servers` 刷新或重启客户端；确认 `~/.gemini/config/mcp_config.json` 中 `uvx` 使用了绝对路径 `/Users/metaqiang/.local/bin/uvx`。
2. **Godot 4.8 在 macOS 使用 `--write-movie` 报错 `Parameter "t" is null`**
   - 严禁同时传 `--headless` 与 `--write-movie`。macOS 录帧必须在图形窗口模式运行，如 `godot --path game --write-movie screenshots/run/frame.png --fixed-fps 30 --quit-after 240`。
3. **macOS 下 Godot 致命错误导致进程挂起不退出**
   - Godot 在 macOS 遇致命错误会弹出 `NSAlert` 弹窗阻塞退出。所有自动化脚本必须包裹超时保护（如 Python `subprocess.run(..., timeout=90)`）。
4. **GDScript 运行时报错但进程退出码为 `0`**
   - 必须检查 stderr/stdout 日志中的 `SCRIPT ERROR` 与 `ERROR:`，并用 `godot --path game --headless --check-only --script <file>` 做前置静态类型门禁。
5. **Antigravity 无法识别 `.agents/skills/` 下的符号链接**
   - Antigravity 会跳过项目 `.agents/skills/` 内的 symlink 目录，务必使用 `cp -R` 实体复制。
6. **Homebrew `node` 报错 `libllhttp.9.3.dylib not loaded`**
   - 若后续需要运行 `npx` / Node 工具，执行 `brew reinstall node` 即可恢复动态库链接。
