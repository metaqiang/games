# 按需连接本机编辑器

在仓库根目录执行以下命令。常规游戏运行和灰盒测试无需启用编辑器插件。仅在可信项目中使用实时连接，操作前先保存场景。两端均使用本机回环地址，不向局域网开放端口。

## Godot

1. 关闭正在使用同一项目的编辑器。运行以下命令，准备《借月》的插件并校验文件。

   ```sh
   python3 tools/studio/provision_editor.py install
   python3 tools/studio/provision_editor.py check
   ```

   脚本从 Git 历史读取固定的树对象 `2ec5d0651f31793306e897057daf455692f52145`，核验 Godot AI 4.6.2 和随附的 MIT 许可。浅克隆若缺少该对象，先用 `git fetch --unshallow` 获取完整历史，再重新执行安装和校验。

   本地副本位于 `borrowed-moonlight/game/addons/godot_ai`，已由 Git 忽略。安装不会启用插件。已有不同文件时会停止，先检查本地改动再处理。升级时同步核对安装脚本中的树标识和启动器中的版本。

2. 需要实时连接时，确认 `uv` 在 PATH 内，使用 Godot 4.7 以上的 4.x 版本。通过终端关闭该次编辑器进程的遥测。

   ```sh
   GODOT_AI_DISABLE_TELEMETRY=true DISABLE_TELEMETRY=true godot --editor --path borrowed-moonlight/game
   ```

3. 在 **Project → Project Settings → Plugins** 手动启用 **Godot AI**。此操作会修改 `project.godot`，也可能首次下载 Python 依赖。检查 Godot AI 面板的 **Settings**，使 HTTP 和 WebSocket 分别使用 `127.0.0.1:8642`、`127.0.0.1:9500`。启动器已提供 Codex 配置，无需在 **Clients & Tools** 写入全局配置。结束后取消启用，检查项目差异，避免提交本机插件引用。

## Blender

本机 Blender 5.3 的插件目录已有 **MCP for Blender** 2.11。编辑器插件与启动器中的 Python 桥接器 `mcp-for-blender==2.7.0` 版本独立。

1. 在 **Edit → Preferences → Add-ons** 查找插件。它默认可自动启动服务，若已连接先在 3D 视图按 **N**，打开 **MCP for Blender** 并点击 **Disconnect**。
2. 将插件的 **Bind Address** 设为 `127.0.0.1`，**Port** 设为 `9876`。关闭 **Allow Remote Connections**、**Auto-Start Server** 和 **Allow Telemetry**。启动器的环境变量只影响桥接进程。
3. 需要连接时在同一侧栏点击 **Connect to MCP server**，结束后点击 **Disconnect**。不要接入未审查的 Python 脚本或启用付费服务。

## Codex

另开终端，在仓库根目录运行以下命令。

```sh
python3 tools/studio/codex_studio.py check
python3 tools/studio/codex_studio.py launch
```

`check` 仅验证配置。`launch` 使用项目的 `.studio-local/codex`，需要现有登录环境时可用 `launch --use-default-home`。可选的 `smoke` 仅验证 MCP 初始化和工具列表，可能启动本机 Godot AI 后端。首次连接先让 Codex 只读核对 Godot 项目路径和 Blender 场景名称，再允许写入。若目标不符，关闭无关项目并确认端口所属进程。

```sh
lsof -nP -iTCP:8642 -iTCP:9500 -iTCP:9876 -sTCP:LISTEN
```
