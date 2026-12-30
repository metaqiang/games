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
python3 borrowed-moonlight/tools/export.py --release
python3 borrowed-moonlight/tools/prepare_steam.py --release --verify-only
```

产物位于 `borrowed-moonlight/build/<平台>/<版本>/`（如 `build/steam/1.6.14/`），只存放 macOS 应用和带版本号的两端 ZIP（`Borrowed-Moonlight-macOS-<版本>.zip`、`Borrowed-Moonlight-Windows-x64-<版本>.zip`）。默认使用 `--platform steam --release --target all`，可加 `--target macos` 或 `--target windows` 单独导出。`--demo` 与 `--playtest` 等效，输出到 `build/<平台>/<版本>-demo/`（ZIP 以 `-<版本>-Demo.zip` 结尾），开放潮汐港和暮桥岛的第 01～18 关，另有 3 道试玩专属挑战和 7 座锁岛的动态预览。上面两条命令都换用 `--demo` 即可导出并复验公开试玩包。第五盏灯点亮后，在海图按 T 或手柄上方面键进入「未来航线」。同机首次开启无存档的正式版可继承相同档案的主线进度。[1.6.12 验收记录](borrowed-moonlight/docs/STEAM_RC_1_6_12.md)列出发布前待办。`--platform taptap-play` 预留独立目录。选择平台只改变本地路径。上传准备和可选 SDK 接入见 [Steam 指南](borrowed-moonlight/docs/STEAM_SETUP.md)。

## TapTap H5

在仓库根目录执行下列命令。构建使用 Python 3，安装 FontTools 后会自动裁剪像素字体。测试使用 Node.js 22 和 Godot 4.8。

```sh
python3 borrowed-moonlight/tools/export_h5.py
node --test borrowed-moonlight/h5/tests/*.test.cjs
node borrowed-moonlight/h5/tests/rules.test.cjs --godot
python3 -m http.server 8080 --bind 127.0.0.1 --directory borrowed-moonlight/build/taptap-h5/preview
```

浏览器访问 `http://127.0.0.1:8080`。上传包为 `borrowed-moonlight/build/taptap-h5/release/Borrowed-Moonlight-TapTap-H5.zip`，在开发者中心选 **H5** 类型，推荐竖屏。入口 `index.html` 在包根目录。上传后仍需通过 [TapTap 自测](https://developer.taptap.cn/minigameapidoc/dev/engine/h5-adaptation/) 检查宿主胶囊、安全区、声音和切后台恢复。

- [H5 客户端](borrowed-moonlight/h5/) 优先使用 WebGL 2 绘制棋盘、箱体与动态阴影，无法创建图形上下文时自动切换到 Canvas 2D。打包脚本会同步桌面版关卡、章节顺序、模型截面和音乐。改动 `puzzle_engine.gd` 后同步更新 `h5/rules.js`，重打包后运行上述两组测试。
- 白猫的动作图集已包含在源码中。更新桌面角色模型后，可在 `borrowed-moonlight` 下执行 `blender -b --factory-startup --python-exit-code 1 -P tools/bake_h5_cat.py` 重新烘焙，然后打包。
- 滑动一步、点击地面寻路或点相邻方块推动。桌面端支持方向键、WASD、Q/E、Z、R、H 和 Esc。分步演示与游玩存档隔离。
- 本机自动保存。每岛点亮五盏灯即可开启下一岛。当前版本没有账号登录、云存档、支付或广告，清除站点数据会清除进度。

## 开发约定

- 先读[工程规则](borrowed-moonlight/AGENTS.md)。保留未提交的修改、授权素材和玩家存档。按[职责](tools/studio/agents/)分工，每个共享文件由一人负责。
- 使用静态类型 GDScript，文件和变量用 `snake_case`，类和节点用 `PascalCase`。先用基础几何体验证玩法，再制作美术。Blender 5.3 模型配简单碰撞体。保留截图目录的 `.gdignore`。
- 在隔离副本中验证改动，检查脚本、自动游玩和错误日志。画面改动加 `--visual`，在 Metal 下逐帧检查并复测。付费服务先确认费用。
- [开发与验收](docs/STUDIO.md) · [编辑器与插件](tools/studio/EDITOR.md) · [工具来源](docs/UPSTREAM.md) · [工作区技能](.agents/skills/)
