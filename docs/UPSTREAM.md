# 游戏开发工具选型记录

核对日期为 2026-12-24。使用完整的仓库地址核对项目说明、安装入口和根许可证。链接指向上游，摘要值为本次读取的 README 文件 Git blob 前八位，第 7 项取插件说明。文件摘要只标识核对时的说明文档，不代表已安装的版本。表中许可针对仓库代码，模型权重、音源和第三方素材另行核对。

| 序号 | 官方仓库与说明 | 许可文件 | 主要条件 | 本项目决定 |
|---:|---|---|---|---|
| 1 | [Donchitos/Claude-Code-Game-Studios](https://github.com/Donchitos/Claude-Code-Game-Studios) · [说明 18425010](https://github.com/Donchitos/Claude-Code-Game-Studios/blob/HEAD/README.md) | [MIT](https://github.com/Donchitos/Claude-Code-Game-Studios/blob/HEAD/LICENSE) | Git、Claude Code、Python 3，设置和钩子依赖 Python。 | 参考策划、评审和验收分工。保留 Codex 工作流，不导入 Claude 钩子。 |
| 2 | [gamedev-skills/awesome-gamedev-agent-skills](https://github.com/gamedev-skills/awesome-gamedev-agent-skills) · [说明 bcdafeca](https://github.com/gamedev-skills/awesome-gamedev-agent-skills/blob/HEAD/README.md) | [Apache-2.0](https://github.com/gamedev-skills/awesome-gamedev-agent-skills/blob/HEAD/LICENSE) | 支持选择单项 Agent Skills。Godot 部分针对 4.8。 | 已保留原有的脚本、测试、物理和 UI 支持，新增导出与信号两项。 |
| 3 | [rehan-remade/universal-modder](https://github.com/rehan-remade/universal-modder) · [说明 7d762b13](https://github.com/rehan-remade/universal-modder/blob/HEAD/README.md) | [MIT](https://github.com/rehan-remade/universal-modder/blob/HEAD/LICENSE) | Git、Python 3.10+、FFmpeg。3D 转图集还用 Blender，可选 fal。 | 面向已有游戏改装。本项目直接读取自有源码，无需注入或解包。 |
| 4 | [htdt/godogen](https://github.com/htdt/godogen) · [说明 79f2495a](https://github.com/htdt/godogen/blob/HEAD/README.md) | [MIT](https://github.com/htdt/godogen/blob/HEAD/LICENSE.md) | 可用 Node.js 安装，部分生成任务需图像或 3D API 密钥。 | 沿用原有引擎和画面参考，跳过全量工具及云生成。 |
| 5 | [nexu-io/opengame](https://github.com/nexu-io/opengame) · [说明 64ada37d](https://github.com/nexu-io/opengame/blob/HEAD/README.md) | [Apache-2.0](https://github.com/nexu-io/opengame/blob/HEAD/LICENSE) | Node.js 22.18+，提供独立 CLI、MCP 及技能分支。 | 与现有决策、脚本和场景编辑入口重叠，暂不增加第二套项目管理。 |
| 6 | [CoplayDev/unity-mcp](https://github.com/CoplayDev/unity-mcp) · [说明 b2563e15](https://github.com/CoplayDev/unity-mcp/blob/HEAD/README.md) | [MIT](https://github.com/CoplayDev/unity-mcp/blob/HEAD/LICENSE) | Unity 编辑器内通过包管理器导入 MCPForUnity 并连接客户端。 | 没有 Unity 项目，跳过。 |
| 7 | [hi-godot/godot-ai](https://github.com/hi-godot/godot-ai) · [说明 8b269669](https://github.com/hi-godot/godot-ai/blob/HEAD/plugin/addons/godot_ai/README.md) | [MIT](https://github.com/hi-godot/godot-ai/blob/HEAD/LICENSE) | 运行中的 Godot 4.x 编辑器、配套插件和本地后端。 | 复用固定的 4.6.2。已校验插件副本和客户端握手，编辑器按需启用。 |
| 8 | [EpicGames/unreal-engine-skills-for-claude-code-plugin](https://github.com/EpicGames/unreal-engine-skills-for-claude-code-plugin) · [说明 44c8dd3e](https://github.com/EpicGames/unreal-engine-skills-for-claude-code-plugin/blob/HEAD/README.md) | [MIT](https://github.com/EpicGames/unreal-engine-skills-for-claude-code-plugin/blob/HEAD/LICENSE) | 运行中的 Unreal Editor、ModelContextProtocol、AllToolsets 和 Bash。 | 没有 Unreal 项目，跳过。 |
| 9 | [ZSeven-W/dsh-game-studio](https://github.com/ZSeven-W/dsh-game-studio) · [说明 56359bc4](https://github.com/ZSeven-W/dsh-game-studio/blob/HEAD/README.md) | [MIT](https://github.com/ZSeven-W/dsh-game-studio/blob/HEAD/LICENSE) | DeepSeek Harness ≥0.2.1、Node.js ≥24.11，浏览器测试用 Chrome 或 Edge。 | 沿用 Godot 与 Codex 原生测试。 |
| 10 | [ahujasid/mcp-for-blender](https://github.com/ahujasid/mcp-for-blender) · [说明 83576526](https://github.com/ahujasid/mcp-for-blender/blob/HEAD/README.md) | [GPL-3.0](https://github.com/ahujasid/mcp-for-blender/blob/HEAD/LICENSE) | Blender ≥3.0、Python ≥3.10、uv，编辑器插件配套本机 MCP。 | 复用本机插件及 2.7.0 Python 桥。Codex 只开放场景检查、视图和本地 Python。 |
| 11 | [arjun988/blender-skills](https://github.com/arjun988/blender-skills) · [说明 819a8f29](https://github.com/arjun988/blender-skills/blob/HEAD/README.md) | [MIT](https://github.com/arjun988/blender-skills/blob/HEAD/LICENSE) | Blender、技能目录和可选的 MCP 工作流。 | 在既有 7 项基础上增加建模、材质、灯光。保留上游参考资料及许可证。 |
| 12 | [scenario-labs/skills](https://github.com/scenario-labs/skills) · [说明 2fd06e56](https://github.com/scenario-labs/skills/blob/HEAD/README.md) | [MIT](https://github.com/scenario-labs/skills/blob/HEAD/LICENSE) | 部分工作流需要 Scenario 账号、在线服务或专用扩展。 | 不注册、不传素材、不使用计费工具。 |
| 13 | [ACE-Music/ACE-Step-1.5](https://github.com/ACE-Music/ACE-Step-1.5) · [说明 a19dd2d6](https://github.com/ACE-Music/ACE-Step-1.5/blob/HEAD/README.md) | [MIT](https://github.com/ACE-Music/ACE-Step-1.5/blob/HEAD/LICENSE) | Python 3.11–3.12，需权重和推理资源。可选 MPS，内存与图形共用。 | 当前有 10 首岛屿曲和 12 个音效。保留现有音源，未装模型、下载权重或合成。 |
| 14 | [microsoft/playwright](https://github.com/microsoft/playwright) · [说明 004d25f3](https://github.com/microsoft/playwright/blob/HEAD/README.md) | [Apache-2.0](https://github.com/microsoft/playwright/blob/HEAD/LICENSE) | Node.js、Playwright 与对应浏览器。 | 仅用于显式传入的外部历史 HTML。独立浏览器上下文与 Canvas 模式均为可选对照工具。 |
| 15 | [op7418/guizang-game-skill](https://github.com/op7418/guizang-game-skill) · [说明 f803968a](https://github.com/op7418/guizang-game-skill/blob/HEAD/README.md) | [AGPL-3.0](https://github.com/op7418/guizang-game-skill/blob/HEAD/LICENSE) | Node.js ≥18，Three.js / WebGL 网页项目开发。 | 当前目标为原生 Godot，未引入网页运行时。 |

## 安装与集成资料

- [Godot AI 客户端配置](https://github.com/hi-godot/godot-ai/blob/HEAD/docs/client-configuration.md) 与 [Blender MCP](https://github.com/ahujasid/mcp-for-blender#installation)
- [游戏开发技能安装说明](https://github.com/gamedev-skills/awesome-gamedev-agent-skills/blob/HEAD/docs/INSTALLATION.md) 与 [Blender 技能目录](https://github.com/arjun988/blender-skills/tree/HEAD/.claude/skills)
- [Playwright 测试](https://playwright.dev/docs/intro)、[Unity MCP 官方文档](https://coplaydev.github.io/unity-mcp/) 与 [Scenario 安装说明](https://github.com/scenario-labs/skills/blob/HEAD/INSTALL.md)
- [Codex 技能](https://developers.openai.com/codex/skills/)、[项目代理](https://developers.openai.com/codex/subagents/) 和 [MCP 客户端](https://developers.openai.com/codex/mcp/)

本机记录及重现命令见 [STUDIO.md](STUDIO.md)。仅选用组件做了本机兼容性测试，其他候选项为文档审查。
