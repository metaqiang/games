# games 开发与验收

[《借月》](../README.md)的主工程位于 `borrowed-moonlight/game/project.godot`。运行、测试和导出都使用原生 Godot 工程。下面的命令从仓库根目录运行。

## 运行游戏

```sh
godot --path borrowed-moonlight/game
```

首次克隆或更新资源后先运行 `godot --headless --path borrowed-moonlight/game --import`。《借月》默认全屏启动。新档从月港石桥出发，按住向右键走到桥尾触发序章，登岛后逐格走到海灯旁确认进入。关内按 L 看本岛，再按 L 看群岛，按 Esc 可调整图形、声音和语言，查看键盘和手柄操作，或选择「新游戏」和「加载游戏」。桌面版隐藏光标，禁用鼠标。Tab 切换语言。重开直接回到所选存档的岛上格子、群岛或棋局，保存朝向与撤销记录。

按 Esc 进入图形设置，调整高清画面、环境光效和减少动态效果，F 切换全屏。方向键和 WASD 按屏幕方向移动。朝相邻的可推方块移动就会推动它。Q 逆时针转动中央棋盘 90°，E 顺时针转 90°，手柄用左右肩键。开启「减少动态效果」后棋盘瞬间切换朝向。Shift+Q/E 单独调整视角，C 回正，+ / - 缩放。Z 撤销，R 重玩，L 选关。未过关时误按 R，可在下一次有效操作前按 Z 恢复原棋局。撤销成功时场景变灰后恢复，伴随一声倒放的水滴声。手动重玩时波纹向外扩散。开启「减少动态效果」后跳过这两种特效。

## 试玩进度与关卡

《借月》由 Metaqiang 开发。全图 9 座岛，每岛 9 关。首通每关点亮一盏海灯，重玩或撤销后再次过关都不重复计数。首通岛尾或补齐本岛海灯时，自动前往下一座有可玩谜题的岛，停在海灯旁等待确认。重玩不换岛。第 6 关引入冰面，第 10 关引入普通影桥，第 19 关引入金院。金院中的方块不能向外投影。第 55 关在极光礁引入能载猫转向的金边影桥。终关要求 58 盏海灯和至少 4 道霜镜岛试炼。详见[群岛关卡设计](../borrowed-moonlight/docs/ISLANDS.md)。

第 3 关说明月光方向固定，第 4 关通过水晶降层展示影长变化。光每前进一格下降一层，低台可提前接影，遇到挡光的方块就截停。第 5 关把两团火一同推向水影。有教学的关卡始终在画面下方显示同一条提示。序章和第 81 关归航剧情均为手动翻页的 2D 像素画，空格或回车继续，Esc 跳过。每个存档槽独立记录，体验时关闭开发者模式。

编辑器、Demo 和正式版每次启动都默认关闭开发者模式。暂停菜单没有公开开关。在暂停菜单依次按 `M O O N` 或手柄肩键 `LB RB RB LB`，相邻按键间隔不超过 2 秒。右下角的鱼标变金表示开启，重复输入即可关闭。关闭时关内的 H 和手柄上方面键无效，底部自动教学保留。暂停时可选择「本关线索」看一条观察提示。打开后仅临时开放本版关卡（Demo 两岛 18 关和三道独立挑战，正式版 81 关），进入任意关按 H 或手柄上方面键直接播放解法。回放用当前关卡的真实棋盘与动画，底部显示屏幕方向与进度。空格或手柄确认键暂停和继续，R 重播，Esc 返回原棋局。测试进度不会覆盖正常存档或上传成就。关闭模式后直接恢复原来的进度。

每关只保存是否解开。每次 Q/E 转动与成功移动各计 1 步，Z 依次回退朝向或移动，独立观察与缩放不计步。旧档的通关记录按所属版本转换。可在[存档迁移](../borrowed-moonlight/docs/STEAM_SETUP.md)中查看升级细节。

第 8 关可以练习落块。可用 `test_push_rules.gd` 里的独立棋局验证火块落到水晶、水晶落到火块两种情况。核对堆叠时仅上方的方块移动，灭火、撤销和重放时下方物体保持在原格。

第 49、50、53、54、75 关的地图字符 `T` 表示回声水滴，`B` 仍是真水晶。水滴在小猫成功移动时执行上一次移动的世界方向。第一步只记录，转动和失败输入不推进。水滴遇阻会消耗这一拍，碰到同格火块后触发正常连锁。求解时要区分水滴位置和待执行方向，地图修改后同步检查[关卡表](../borrowed-moonlight/game/data/levels.json)与[提示表](../borrowed-moonlight/game/data/routes.json)。

重算解法与提示时可运行以下只读检查。默认覆盖第 64 至 72 关以及第 80、81 关。可在命令末尾加 `-- 64 80` 指定关卡。只有显式附加 `--write` 才会改写关卡和路径数据。

```sh
godot --headless --path borrowed-moonlight/game --script "$PWD/borrowed-moonlight/tools/solve_bombs.gd"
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

先用灰盒验证可走区域、尺寸、交互和通关，再修改独立副本的 model.json。桥接器用工厂设置、离线模式和 CPU 渲染，在新输出目录写入 .blend、双视角 PNG、GLB 与碰撞清单。实测样例在 Godot 读回的边界为 2.5 × 3 × 0.75，2676 个三角形、6 个碰撞盒。确认接触面、统一比例、遮挡和材质后，才把验收通过的资产放入 `borrowed-moonlight/game/assets/`。样例没有放入正式关卡。

```sh
blender -b --factory-startup --python-exit-code 1 -P borrowed-moonlight/tools/build_sprout.py
blender -b --factory-startup --python-exit-code 1 -P borrowed-moonlight/tools/build_moon_dial.py
blender -b --factory-startup --python-exit-code 1 -P borrowed-moonlight/tools/build_icon.py
godot --headless --path borrowed-moonlight/game --import
```

仅在重建像素猫或图标时运行以上 Blender 命令。桌面图标以 `borrowed-moonlight/art/moonwake.png` 为母版，打包尺寸由 macOS 的 Swift 与 Core Graphics 生成。最后一条命令加 `-- --app-only` 只更新 PNG、ICNS 和 ICO，加 `-- --marker-only` 只重建透明选关标记。模型使用 `sprout_toy.glb`。桌面端统一使用 `rain_icon` 的 PNG、ICNS 和 ICO 资源。角色动作由 `game/scripts/world/sprout_actor.gd` 驱动，开场桥面由 `tools/build_moonwalk.py` 生成， `game/scripts/ui/title_screen.gd` 中叠绘月港原画 `moonrise.png`、中英文像素字标 `drop_zh.svg`、`drop_en.svg`、副标题 `drop_caption.svg`、灯火与水纹。

转动中央棋盘时，外景、镜头和月光保持原位。所有关卡的初始布局都应在四个朝向保留每一块火。第 3 关全程提示转动棋盘，第 5 关组合成排推火与转向。每个高台光源至多投出一格影子。光每前进一格下降一层，首个与光线齐平的台面或方块顶面接影。高出的墙面截断光束，墙后不接影。光可以跨过空洞，落空或越界不灭火。第 8 关按 Q、←、↓，左列只应出现一格火影，推火后仍有 9 块火。第 28 关验证落点处的矮台接住水影。检查四个朝向的地标稳定性、浅水与石台交界、水火光束落点、穿门分段和镜面短光晕。墙体按单位立方体逐层建模。检查撞击前最后一格的周围八格，只有炸弹同层的火块和石块会被击中。上层方块完整下落一格，撤销时逐层还原。分别复测关闭环境光效和减少动态效果。

需要重建美术对照图或环形全景时，可单独运行下面的命令。第一条读取游戏的网格截面、符号和 GLB，在 Blender 中近似光照并输出 `borrowed-moonlight/docs/screens/material-study.png`。第二条使用已有图集与固定种子，默认输出到工程的背景目录，也可在脚本名后传入临时目录用于校验。系统 Node 在这台 Mac 上缺少动态库，这里使用已安装的独立运行时和 `@napi-rs/canvas`。

```sh
blender -b --factory-startup -t 6 --python-exit-code 1 -P borrowed-moonlight/tools/render_materials.py -- --final
"$HOME/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/bin/node" borrowed-moonlight/tools/build_panoramas.cjs
```

## 导出 macOS 和 Windows

在 macOS 上从仓库根目录运行统一导出脚本。脚本从 `game/project.godot` 读取版本号，使用独立副本、隔离存档和 Godot 4.8 stable 模板，先重新导入资源并核对标题和全屏设置。优先查找 `.studio-local/godot/4.8.stable/`，其次查找 Godot 标准模板目录。模板来自 [Godot 4.8 官方下载](https://godotengine.org/download/archive/4.8-stable/)。

```sh
python3 borrowed-moonlight/tools/export.py
```

脚本默认使用 `--platform steam --release --target all`，可加 `--target macos` 或 `--target windows` 只导出单端。加 `--demo` 或兼容参数 `--playtest` 导出试玩版。脚本只在临时副本中启用 `playtest`，仓库中的正式预设保持不变。

| 本地分类 | Demo | 正式版 |
| --- | --- | --- |
| `--platform steam` | `borrowed-moonlight/build/steam/<版本>-demo/` | `borrowed-moonlight/build/steam/<版本>/` |
| `--platform taptap-play`（预留） | `borrowed-moonlight/build/taptap-play/<版本>-demo/` | `borrowed-moonlight/build/taptap-play/<版本>/` |

`--platform` 只决定本地输出目录。脚本不接入平台 SDK，也不会上传游戏。各版本目录只存放 macOS 的 `.app` 和带版本号的两端 `.zip`。完整说明见[《借月》项目首页](../README.md)。

```sh
python3 borrowed-moonlight/tools/export.py --demo
```

公开试玩按操作系统分发 `-<版本>-Demo.zip`，仅含潮汐港和暮桥岛。双语试玩信单独分发，运行 `python3 borrowed-moonlight/tools/demo_letter.py` 生成 `borrowed-moonlight/docs/playtest/README.pdf`，需要 ReportLab 和 macOS 自带的宋体、Baskerville。剧情短片保存在 `borrowed-moonlight/media/prologue.mp4`，关卡图鉴保存在 `borrowed-moonlight/docs/level_atlas.html`。

Demo 和正式版都会验证开发者模式默认关闭、暂停菜单隐藏快捷键可用、临时解锁包内全部关卡、该版本最后一关演示可用，以及关闭后恢复原进度。

Demo 另验 18 关实际回放、5 盏灯开启第二岛和「未来航线」、三道挑战解法与主线恢复、试玩结算与补齐分支、七个 5 秒锁岛预览、商店按钮配置，以及 macOS 存档隔离。隔离检查还穷举挑战的所有可达局面，检查正式版首次导入和保护已有存档。

macOS 压缩包只含应用程序。引擎、第三方库与字体声明随两端的游戏资源打入 `res://Notices.txt`，脚本会打印各自的 SHA-256。两端导出都用 [verify_release.gd](../borrowed-moonlight/tools/verify_release.gd) 检查解压后的资源包。正式版验证标题、暂停快捷键、两级选关、全部 81 关加载、第 2～4 关水影距离、降层撤销和水流、第 5 关成排推火、第 8 关落块、金院内外场景、通关留在原地、第 29 关穿环和第 47～51 关的留影与回声。

| 平台与模板 | 正式版压缩包 | 脚本检查范围 |
| --- | --- | --- |
| macOS · `macos.zip` | `Borrowed-Moonlight-macOS-<版本>.zip` | 解包检查应用名称、本地签名与 arm64、x86_64 架构，用隔离旧档无界面启动应用，覆盖旧版 80 个关卡索引到新版 81 关的迁移。 |
| Windows x64 · `windows_release_x86_64.exe` | `Borrowed-Moonlight-Windows-x64-<版本>.zip` | 检查模板摘要、ZIP 根目录清单、CRC、PE 架构、产品信息及六种尺寸的图标。用本机无界面 Godot 打开解压出的 PCK，逐关加载 81 关。 |

macOS 另保留 `Borrowed Moonlight.app`，采用本地临时签名，尚未使用 Developer ID 签名或公证。导出脚本在临时模板中把图标文件名与 ICNS 内容关联，同步更新 CFBundleIconFile 后再由 Godot 签名。更换图标时递增 macOS 构建号，保留包标识和存档目录。实机开启游戏模式，检查通知、程序坞与访达显示的都是深蓝底的白猫抱月图标。

Windows x64 独立版使用 Godot 标准导出模板。ZIP 根目录只有 `Borrowed Moonlight.exe` 和 `Borrowed Moonlight.pck`。完整解压后双击 EXE 启动。移动游戏时请一起移动这两个文件，保持 EXE 和 PCK 同名、同目录。Steam 版需要额外的原生库，见 [Steam 专用工程](../borrowed-moonlight/docs/STEAM_SETUP.md)。

本机对 Windows EXE 只做静态检查。发布前需在各目标系统实测启动、图形、输入、音频与存档，并复核签名。

## 音频

工程在 `game/assets/audio/` 下保留 10 条岛屿音乐和 13 个音效文件，包含炸弹音效 `sfx/blast.wav`。AudioManager 管理切岛、循环与独立音量。Q/E 转动保持安静。回归测试隔离播放，听感另行验收。新增原创音乐或音效默认使用 Sound，付费前取得同意，记录授权与来源后再导入。

## 开发与交付

1. 策划写明要验证的玩家选择、输入、失败和撤销条件。技术负责人确定场景入口、资源路径、信号、状态与存档兼容性。
2. 游戏逻辑和关卡人员用正式引擎回放灰盒。美术、建模和音频在玩法通过后接入。每个共享文件只指定一名写入者，其他人用只读副本验收。
3. 角色定义在 [agents](../tools/studio/agents) 中。按职责调用 game_designer、technical_architect、gameplay_programmer、level_designer、voxel_modeler、pixel_art_director、audio_designer、balance_designer、performance_engineer、visual_qa。提交给集成者时列出接口变化、可重放输入、覆盖范围及失败日志。
4. 性能与 QA 复查取景、光影、触控、手柄、切换界面、低画质和减少动态效果。用发布硬件查看逐帧耗时和显存预算。只把真实硬件采样报告为帧率。交付前复测发现的问题。

## 自动化回归与视觉检查

```sh
python3 tools/studio/native_check.py
python3 tools/studio/native_check.py --project borrowed-moonlight --visual --output .studio-local/captures
```

- 原生检查在临时副本中隔离进度、音频及编辑器插件。《借月》逐项核对导入、编译、81 关解法与提示、取景、拾取、撤销和回放。`test_slots.gd` 和 `test_profiles_ui.gd` 核对三存档、失败恢复和标题操作，`test_campaign.gd` 与 `test_archipelago.gd` 核对终关门槛、分支与地图输入。另用 `check_physics.gd` 检查实体占位、逐层爆破、金院和终岛分支，用 `test_pagination.gd` 检查中英分页与连续操作。`test_push_rules.gd` 检查双向落块和堵门，`test_echo_rules.gd` 检查回声延迟、穿门、连锁和存档。涉及自动加载单例的脚本以干净工程内的 `test_compile_all` 与场景测试为准。
- `test_menus.gd` 检查标题、设置、选关、暂停与继续，复核历史、方向、通关标记、第三关转向提示和旧档迁移。`test_motion.gd` 检查正式操作、进出途中撤销、自动开图、原地停留和地图撤销。`test_story.gd` 检查翻页、跳过和剧情记录。运行器同时检查错误文本与成功标记。
- `--visual` 需要可用的桌面图形会话。复核标题、选关、设置、胜利、金院、镜面和爆破，观察不同画质与减少动态效果。无界面测试、离线预览和 PCK 检查无法验证 GPU 显示、实机帧率或 Windows 原生启动。

## 可选的历史原型对照

仓库不提供网页原型。仅在已持有可信的独立 HTML 旧版本时使用以下命令，把 `HTML` 设为实际文件路径。这些工具会执行文件中的脚本，均要求显式传入 `--html`。跳过本节即可完成原生开发和打包。

```sh
NODE="$HOME/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/bin/node"
HTML="/absolute/path/to/trusted-prototype.html"
"$NODE" tools/studio/web_check.cjs --html "$HTML" --mode playwright
"$NODE" tools/studio/web_check.cjs --html "$HTML" --mode canvas
"$NODE" borrowed-moonlight/tools/export_backdrops.cjs --html "$HTML"
"$NODE" borrowed-moonlight/tools/export_sprout.cjs --html "$HTML"
```

Playwright 使用临时浏览器上下文，阻止外部请求。Canvas 只检查旧原型逻辑、触控和绘制。两项导出脚本只提取旧洞窟图集和二维角色帧。默认结果写入独立临时目录，可用 `--out` 指定尚未创建的输出目录。这些结果不替换原生全景或三维角色。
