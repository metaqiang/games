# 借月 · Borrowed Moonlight

Finbone 的 3D 解谜游戏。推动水晶、转动棋盘，借月光扑灭九座岛上的火。共 81 关。

[游戏设计](borrowed-moonlight/docs/GAME_DESIGN_BRIEF.md) · [关卡图鉴](borrowed-moonlight/docs/level_atlas.html) · [试玩信](borrowed-moonlight/docs/playtest/README.pdf) · [剧情短片](borrowed-moonlight/media/prologue.mp4) · [品牌素材](borrowed-moonlight/art/branding/)

## 运行与打包

在仓库根目录执行。首次运行使用 Godot 4.8 导入资源。

```sh
godot --headless --path borrowed-moonlight/game --import
godot --path borrowed-moonlight/game
python3 tools/studio/native_check.py
```

在 macOS 上安装对应的导出模板后，按需打包。

```sh
python3 borrowed-moonlight/tools/export_macos.py --demo
python3 borrowed-moonlight/tools/export_windows.py --demo
```

产物位于 `borrowed-moonlight/build/<平台>/<版本>/`，只存放 macOS 应用和两端的 ZIP。默认使用 `--platform steam --release`。`--demo` 与 `--playtest` 等效。`--platform taptap-play` 预留独立目录。选择平台只改变本地路径。上传准备和可选 SDK 接入见 [Steam 指南](borrowed-moonlight/docs/STEAM_SETUP.md)。

## 开发约定

- 先读[工程规则](borrowed-moonlight/AGENTS.md)。保留未提交的修改、授权素材和玩家存档。按[职责](tools/studio/agents/)分工，每个共享文件由一人负责。
- 使用静态类型 GDScript，文件和变量用 `snake_case`，类和节点用 `PascalCase`。先用基础几何体验证玩法，再制作美术。Blender 5.3 模型配简单碰撞体。保留截图目录的 `.gdignore`。
- 在隔离副本中验证改动，检查脚本、自动游玩和错误日志。画面改动加 `--visual`，在 Metal 下逐帧检查并复测。付费服务先确认费用。
- [开发与验收](docs/STUDIO.md) · [编辑器与插件](tools/studio/EDITOR.md) · [工具来源](docs/UPSTREAM.md) · [工作区技能](.agents/skills/)
