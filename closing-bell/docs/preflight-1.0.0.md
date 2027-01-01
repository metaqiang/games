# 《收盘之前》1.0.0 桌面发行候选版

[本机构建](../build/steam/1.0.0/) · [实机片段](../build/review/1.0.0/closing-bell.mp4) · [实机画面](../build/review/1.0.0/) · [测试日志](../build/review/1.0.0/qa/)

## 画面与操作

本次预览从 macOS 发行包里的 PCK 加载真实场景，在独立存档中以固定时间步播放。视频为 1440 × 810、24 帧、13.75 秒，录制时关闭音频。演示局码为 `CB6-1-5-2026`。测试截图有独立布置的界面状态，不是连续回放。桌面版保留 CB5 旧局。TapTap H5 0.10 使用 CB5，未随桌面版升级。

- [首页](../build/review/1.0.0/title.png)与[交易桌](../build/review/1.0.0/teach.png)共用 3D 场景。行情机与卡面用贴图显示文字与图形。全幅地图和图册为二维交互页面。
- [分叉地图](../build/review/1.0.0/fork.png)先预览后确认。左侧图册的[路线](../build/review/1.0.0/map.png)和[牌库](../build/review/1.0.0/binder.png)可以互相切换。交易中按 R 或 Tab 切页，再按一次合上。
- [设置](../build/review/1.0.0/menu.png)与[手柄操作](../build/review/1.0.0/pad_help.png)采用统一界面。选牌支持点选、拖拽和按键。只想试牌可以先看屏幕预览，取消选牌或撤回后再敲钟。
- 中文用《借月》共用的 [Ark Pixel](https://github.com/TakWolf/ark-pixel-font)，英文使用 Moonquay。数字行情用 [VT323](https://github.com/google/fonts/tree/main/ofl/vt323)，收盘盈亏和结局资金用 [Press Start 2P](https://github.com/google/fonts/tree/main/ofl/pressstart2p)。首页保留绘制的英文标识。导出时把字体授权和引擎声明合并进包内的 `res://Notices.txt`。

## 本机验证

环境为 Apple M4、macOS、Godot 4.8 stable，采用隔离的测试目录。测试条件与复现命令见 [README](../README.md) 和 [导出脚本](../tools/export.py)。

| 项目 | 范围和结果 |
| --- | --- |
| macOS 与 Windows 发行包 | 从各自压缩包取出 PCK，在 Mac 上分别运行 12 组自动检查，全部通过。macOS 可执行文件还通过本机无窗口启动和签名检查 |
| 显示与操作 | macOS 发行包资源通过 333 项图形交互检查。全屏渲染和窗口可用区域均为 2940 × 1846。切换窗口后可以恢复全屏 |
| 完整对局 | 鼠标点选与拖放、纯键盘分别完成同一局。每次 12 夜，49 次操作，出牌 18 次，重载 2 次，最终资金均为 $716。共 797 项检查通过 |
| 手柄 | 76 项模拟按键检查通过，含完整对局。未接入实体手柄 |
| 语言 | 12 种语言，30,212 项自动检查通过。未完成各语言母语审校 |
| 关卡 | 源码版 3 种难度 × 6 种根数 × 10 个种子，180 局都找到通关路径并成功回放。38 局按既定规则更换了内部行情候选。该测试不衡量玩家的实际胜率和游玩时长 |

## 发布前仍待完成

1. 在 Windows x64 上原生启动并测试显卡、全屏、输入与读档。本机只校验了 Windows 程序格式、压缩包及其 PCK。Mac 包包含 arm64 和 x86_64，使用临时签名，未做 Developer ID 签名与公证。
2. 在实体手柄和目标硬件上复测，结合新玩家的实际首局与多局反馈调整引导和难度。
3. 核对[美术](../art/press.md)和[声音](../AUDIO.md)记录，按实际使用的预生成 AI 素材填写 [Steamworks 内容调查](https://partner.steamgames.com/doc/gettingstarted/contentsurvey)。本次只生成本地构建，未上传 Steam、配置商店或提交审核。上线前需在对应 App ID 下配置启动项和平台内容库，解压后使用 [SteamPipe](https://partner.steamgames.com/doc/sdk/uploading) 在测试分支验收。

## SHA-256

| 压缩包 | 本次构建 |
| --- | --- |
| Closing-Bell-macOS-1.0.0.zip | `4413f54e57c66abe65401b7ba7402857f556d1b1eb9d102efc10cb3ae37642f8` |
| Closing-Bell-Windows-x64-1.0.0.zip | `2cc0c3cb00874bf02f729d7617740195baa7b1450f3697c1aa2524b78688a52a` |
