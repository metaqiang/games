# games 开发与验收

《一滴月影》的主工程位于 `a-drop-of-shadow/game/project.godot`。运行、测试和导出都使用原生 Godot 工程。另一个项目 voxel-keep 使用自己的场景、存档和构建参数。下面的命令从仓库根目录运行。

## 运行游戏

```sh
godot --path a-drop-of-shadow/game
```

首次克隆或更新资源后先运行 `godot --headless --path a-drop-of-shadow/game --import`。《一滴月影》1.0.0 全屏启动。宽屏首页左侧为标题与菜单，右侧是白猫守望的月港。月亮落下一滴月影，在海面漾开涟漪。未开启「减少动态效果」时，点击白猫可打招呼。首次开始或创建新存档时，播放可跳过的码头序章，镜头推近晴潮岛，白猫在 01 等候。选关先点岛，再点关，右键或 Esc 逐层返回。已有进度后出现「新游戏」，默认选空槽。多个存档可从「切换存档」进入，三个槽位共享成就和设备设置。重启后选择继续游戏会按已保存的操作序列恢复棋局、棋盘朝向与撤销记录，布局变化或序列无效时回到本关起点。

关卡中按 I 调整高清画面、环境光效和减少动态效果，F 切换全屏。方向键和 WASD 按屏幕方向移动。左键点击可达空格行走，点击相邻方块尝试推动。Q 逆时针转动中央棋盘 90°，E 顺时针转 90°，手柄用左右肩键。开启「减少动态效果」后棋盘瞬间切换朝向。按住左键或右键拖动可观察，短拖松开回弹，横向长拖松开转过 90°，也可用 Shift+Q/E 换面。C 回正，触控板捏合、滚轮或 + / - 缩放。Z 撤销，R 重玩，L 选关，H 打开提示。

## 试玩进度与关卡

1.0.0 共 10 座岛，每岛 10 关。每道谜题首次解开时点亮一盏海灯。重玩和撤销后再次过关都不重复计数。新存档直接开放晴潮岛和暮照岭。累计 6、16、30 盏时各开放两座岛，46 盏开放烬石岛，59 盏开放霜镜岛。第 100 关需要累计 72 盏，且在第 91～99 关中解开任意四关。这四盏灯计入总数。

从编辑器运行时，「设置 → 开发者模式」每次启动默认关闭。打开后临时开放 100 关，进入任意关按 H 或手柄提示键，选「观看演示」。回放用当前关卡的真实棋盘与动画，底部显示屏幕方向与进度。空格或点击暂停和继续，R 重播，Esc 返回原棋局。测试进度不会覆盖正常存档或上传成就。关闭模式后回到标题，选择「继续游戏」恢复原来的进度。设置了 Steam AppID 或带有 `retail` 特性的构建隐藏测试开关并阻止启动演示。

每关只保存是否解开。每次 Q/E 转动与成功移动各计 1 步，Z 依次回退朝向或移动，拖动观察与缩放不计步。旧档的通关记录按所属版本转换。可在[存档迁移](../a-drop-of-shadow/docs/STEAM_SETUP.md)中查看升级细节。

第 12 关可以把火块推落到水晶上。高处的水晶也能落到火块上。原方向输入 `UULDRDLLL` 或 `ULLLRRRULDDLL`，两条路线都能完成。核对堆叠时仅上方的方块移动，灭火、撤销和重放时下方物体保持在原格。

第 52 至 60 关的地图字符 `T` 表示回声水滴，`B` 仍是真水晶。水滴在小猫成功移动时执行上一次移动的世界方向。第一步只记录，转动和失败输入不推进。水滴遇阻会消耗这一拍，碰到同格火块后触发正常连锁。求解时要区分水滴位置和待执行方向，地图修改后同步检查[关卡表](../a-drop-of-shadow/game/data/levels.json)与[提示表](../a-drop-of-shadow/game/data/routes.json)。

重算解法与提示时可运行以下只读检查。默认覆盖第 81 至 90 关以及第 95、99、100 关。可在命令末尾加 `-- 81 99` 指定关卡。只有显式附加 `--write` 才会改写关卡和路径数据。

```sh
godot --headless --path a-drop-of-shadow/game --script "$PWD/a-drop-of-shadow/tools/solve_bombs.gd"
```

## 本机与选型

2026-12-24 检测到 macOS 27.0.1、arm64、Apple M4、10 核 CPU、8 核 GPU 和 Metal。16 GB 统一内存由 CPU 与 GPU 共享，没有另一个独立的 16 GB 显存池。安装后磁盘可用空间约 18 GiB。保留 Godot 4.8 stable 和 Blender 5.3.1。没有切换引擎、改系统包管理器或引入云端 API。详见 [15 个候选仓库的核对记录](UPSTREAM.md)。

Python 3.14.3 可用。安装器要求 Python 3.11 以上。使用 ChatGPT 自带 Codex CLI 0.180.0-alpha.5 和 Node 24.22.3，绕开当前 Homebrew Node 缺失的动态库。本机运行环境提供 Playwright 1.62.1 和 `@napi-rs/canvas`，仅在处理外部历史原型时使用。

## 项目专用 Codex

```sh
python3 tools/studio/install_skills.py
python3 tools/studio/provision_editor.py install
python3 tools/studio/provision_editor.py check
python3 tools/studio/codex_studio.py check
python3 tools/studio/codex_studio.py smoke
python3 tools/studio/codex_studio.py launch
```

- 安装器把 5 个技能和 10 份角色配置复制到 git 忽略的 `.studio-local/codex`。它会核对同名文件，遇到不一致时停止。上游与许可随 `tools/studio/skills` 中的各项保存。已有 `.agents/skills` 的 22 项保持原样。专用配置的 Codex 技能列表返回 36 项，包含内置项，0 个载入错误。
- 新增 `blender-modeler`、`blender-materials`、`blender-lighting`、`godot-build-export`、`godot-signals-groups`。导出游戏与导出 Blender 模型有不同入口。默认安装避开工作区只读的 `.agents` 与 `.codex`。普通会话可直接按项目指令读仓库内的 SKILL.md。专用配置在新进程生效，初次启动可能需要登录。不会复制个人凭据。
- 启动器优先使用本地 uv 缓存的指定版本，缺包时通过 uvx 解析固定版本。通过进程参数给 Codex 注入本机 MCP，退出后不影响其他项目。可以用 `launch --use-default-home` 复用已有登录，但它不会自动加载专用目录下新增的角色和技能。不要把项目账号或密钥提交进仓库。
- `check` 核对 Codex 能否读出服务配置。`smoke` 只做协议初始化与列举工具，可能启动 Godot 后端。实测 Godot AI 4.6.2 返回 47 个工具，Blender MCP 2.7.0 返回 14 个，Codex 只启用 3 个本地工具。实时编辑前须核对场景与目标工程。详见 [EDITOR.md](../tools/studio/EDITOR.md)。
- 现有编辑器插件已经复制到目标工程，默认不随工程启动。选用实时编辑时只为目标项目启用，并排除编辑器插件的导出。命令行灰盒、原生测试及资产导入不依赖 MCP 连接。

## 资源链路

```sh
out="$(mktemp -d)/arch"
python3 tools/studio/blender_bridge.py --out "$out" --accent '#54e8ce' --power 75
python3 tools/studio/blender_bridge.py --spec "$out/model.json" --out "${out}-warm" --accent '#ff9d55' --power 40
```

先用灰盒验证可走区域、尺寸、交互和通关，再修改独立副本的 model.json。桥接器用工厂设置、离线模式和 CPU 渲染，在新输出目录写入 .blend、双视角 PNG、GLB 与碰撞清单。实测样例在 Godot 读回的边界为 2.5 × 3 × 0.75，2676 个三角形、6 个碰撞盒。确认接触面、统一比例、遮挡和材质后，才把验收通过的资产放入各游戏的 assets。样例没有放入正式关卡。

```sh
blender -b --factory-startup --python-exit-code 1 -P a-drop-of-shadow/tools/build_sprout.py
blender -b --factory-startup --python-exit-code 1 -P a-drop-of-shadow/tools/build_icon.py
godot --headless --path a-drop-of-shadow/game --import
```

仅在重建像素猫或图标时运行以上 Blender 命令。桌面图标以 `a-drop-of-shadow/art/moonwake.png` 为母版，打包尺寸由 macOS 的 Swift 与 Core Graphics 生成。最后一条命令加 `-- --app-only` 只更新 PNG、ICNS 和 ICO，加 `-- --marker-only` 只重建透明选关标记。为兼容现有引用，模型和图标仍使用 `sprout_toy.glb` 和 `sprout_icon.png`。角色动作由 `game/scripts/world/sprout_actor.gd` 驱动，标题页在 `game/scripts/ui/title_screen.gd` 中叠绘月港原画 `moonrise.png`、中英文像素字标 `drop_zh.svg`、`drop_en.svg`、副标题 `drop_caption.svg`、灯火与水纹。

转动中央棋盘时，外景、镜头和月光保持原位。每个光源只显示一格水影或火影。按台高数出最远一格，优先落到地面。若那格是高台，沿途的箱顶也能接住影子，条件是水平距离等于高差。有多个落点时取最远的一个。没有合适的台面时只留淡光，越界和空洞不显示。在第 3、5、21 关分别检查水影数量及其落点。检查四个朝向的地标稳定性、浅水与石台交界、水火光束落点、穿门分段和镜面短光晕。墙体按单位立方体逐层建模。检查撞击前最后一格的周围八格，只有炸弹同层的火块和石块会被击中。上层方块完整下落一格，撤销时逐层还原。分别复测关闭环境光效和减少动态效果。

需要重建美术对照图或环形全景时，可单独运行下面的命令。第一条读取游戏的网格截面、符号和 GLB，在 Blender 中近似光照并输出 `material-study.png`。第二条使用已有图集与固定种子，默认输出到工程的背景目录，也可在脚本名后传入临时目录用于校验。系统 Node 在这台 Mac 上缺少动态库，这里使用已安装的独立运行时和 `@napi-rs/canvas`。

```sh
blender -b --factory-startup -t 6 --python-exit-code 1 -P a-drop-of-shadow/tools/render_materials.py -- --final
"$HOME/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/bin/node" a-drop-of-shadow/tools/build_panoramas.cjs
```

## 导出 macOS 和 Windows

Windows 启动器用 Zig 0.14.1 交叉编译，Clang 在本机运行启动参数与错误处理测试。本项目已将编译工具隔离在 .studio-local 下。新环境可在仓库根目录运行 `python3 -m pip install --only-binary=:all: --no-deps --target .studio-local/zig-0.14.1 ziglang==0.14.1`，也可用环境变量 `ZIG` 指定编译器的绝对路径。

在 macOS 上从仓库根目录分别运行两个脚本。它们使用独立副本、隔离存档和 Godot 4.8 stable 模板，先重新导入资源并核对标题和全屏设置。优先查找 `.studio-local/godot/4.8.stable/`，其次查找 Godot 标准模板目录。模板来自 [Godot 4.8 官方下载](https://godotengine.org/download/archive/4.8-stable/)。

```sh
python3 a-drop-of-shadow/tools/export_macos.py
python3 a-drop-of-shadow/tools/export_windows.py
```

输出位于 `a-drop-of-shadow/build/`。两份 ZIP 均包含 `Notices.txt`，脚本会打印各自的 SHA-256。两个导出脚本都用 [verify_release.gd](../a-drop-of-shadow/tools/verify_release.gd) 检查解压后的资源包，验证标题、两级选关、全部 100 关加载、第 2～4 关水影距离、降层撤销和水流、第 5 关双影相遇、第 12 关左推后的提示路线、第 32 关门侧推墙和第 35 关高差。

| 平台与模板 | 压缩包 | 脚本检查范围 |
| --- | --- | --- |
| macOS · `macos.zip` | `A-Drop-of-Shadow-macOS.zip` | 解包检查应用名称、本地签名与 arm64、x86_64 架构，用隔离旧档无界面启动应用，覆盖旧版 80 个关卡索引到新版 100 关的迁移。 |
| Windows x64 · `windows_release_x86_64.exe` | `A-Drop-of-Shadow-Windows-x64.zip` | 检查模板摘要、ZIP、PE 架构和图标。在本机用无界面 Godot 打开解压出的 PCK，逐关加载 100 关。 |

macOS 另保留 `A Drop of Shadow.app`，采用本地临时签名，尚未使用 Developer ID 签名或公证。Windows 完整解压后双击根目录的 `A Drop of Shadow.exe`。保留 `runtime/engine.exe`、`runtime/engine.pck` 和根目录声明文件。启动器相对自身定位运行时，原样转交参数，等待游戏退出并返回退出码。资源包与运行时同名配对。入口体积降低，完整发行包仍包含原生引擎。Windows 脚本在本机模拟 Win32 API，未运行原生 EXE。发布前需在各目标系统实测启动、图形、输入、音频与存档，并复核签名。

## 音频

工程在 `game/assets/audio/` 下保留 10 条岛屿音乐和 13 个音效文件，包含炸弹音效 `sfx/blast.wav`。AudioManager 管理切岛、循环与独立音量。Q/E 转动保持安静。回归测试隔离播放，听感另行验收。新增原创音乐或音效默认使用 Sound，付费前取得同意，记录授权与来源后再导入。

## 开发与交付

1. 策划写明要验证的玩家选择、输入、失败和撤销条件。技术负责人确定场景入口、资源路径、信号、状态与存档兼容性。
2. 游戏逻辑和关卡人员用正式引擎回放灰盒。美术、建模和音频在玩法通过后接入。每个共享文件只指定一名写入者，其他人用只读副本验收。
3. 角色定义在 [agents](../tools/studio/agents) 中。按职责调用 game_designer、technical_architect、gameplay_programmer、level_designer、voxel_modeler、pixel_art_director、audio_designer、balance_designer、performance_engineer、visual_qa。提交给集成者时列出接口变化、可重放输入、覆盖范围及失败日志。
4. 性能与 QA 复查取景、光影、触控、手柄、切换界面、低画质和减少动态效果。用发布硬件查看逐帧耗时和显存预算。只把真实硬件采样报告为帧率。交付前复测发现的问题。

## 自动化回归与视觉检查

```sh
python3 tools/studio/native_check.py --project a-drop-of-shadow
python3 tools/studio/native_check.py
python3 tools/studio/native_check.py --project a-drop-of-shadow --visual --output .studio-local/captures
```

- 原生检查在临时副本中隔离进度、音频及编辑器插件。《一滴月影》逐项核对导入、编译、100 关解法与提示、取景、拾取、撤销和回放。`test_slots.gd` 和 `test_profiles_ui.gd` 核对三存档、失败恢复和标题操作，`test_campaign.gd` 与 `test_archipelago.gd` 核对终关门槛、分支与地图输入。另用 `check_physics.gd` 检查实体占位、逐层爆破、金院和终岛分支，用 `test_pagination.gd` 检查中英分页与连续操作。`test_push_rules.gd` 检查双向落块和堵门，`test_echo_rules.gd` 检查回声延迟、穿门、连锁和存档。涉及自动加载单例的脚本以干净工程内的 `test_compile_all` 与场景测试为准。
- `test_menus.gd` 检查标题、设置、选关、暂停与继续，复核历史、方向、通关标记、第三关转向提示和旧档迁移。`test_motion.gd` 检查正式操作、进出途中撤销、自动开图、白猫前进和地图撤销。运行器同时检查错误文本与成功标记。
- `--visual` 需要可用的桌面图形会话。复核标题、选关、设置、胜利、金院、镜面和爆破，观察不同画质与减少动态效果。无界面测试、离线预览和 PCK 检查无法验证 GPU 显示、实机帧率或 Windows 原生启动。

## 可选的历史原型对照

仓库不提供网页原型。仅在已持有可信的独立 HTML 旧版本时使用以下命令，把 `HTML` 设为实际文件路径。这些工具会执行文件中的脚本，均要求显式传入 `--html`。跳过本节即可完成原生开发和打包。

```sh
NODE="$HOME/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/bin/node"
HTML="/absolute/path/to/trusted-prototype.html"
"$NODE" tools/studio/web_check.cjs --html "$HTML" --mode playwright
"$NODE" tools/studio/web_check.cjs --html "$HTML" --mode canvas
"$NODE" a-drop-of-shadow/tools/export_backdrops.cjs --html "$HTML"
"$NODE" a-drop-of-shadow/tools/export_sprout.cjs --html "$HTML"
```

Playwright 使用临时浏览器上下文，阻止外部请求。Canvas 只检查旧原型逻辑、触控和绘制。两项导出脚本只提取旧洞窟图集和二维角色帧。默认结果写入独立临时目录，可用 `--out` 指定尚未创建的输出目录。这些结果不替换原生全景或三维角色。
