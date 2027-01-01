# 《收盘之前》0.9.0 上线前检查

本次产物为本地候选包，尚未上传 Steam 或 TapTap。[四屏实机对照](../build/review/sheet.png) · [36 秒无声演示](../build/review/Closing-Bell-tutorial.mp4) · [手机竖屏](../build/taptap-h5/screens/trade-390.png)

## 检查依据

在 X 搜索 Game Jam 相关技能时，原帖正文无法直接读取，线索来自 [X 帖的公开收录](https://aigamehot.com/items/a6pqu06sdqanvbui48o9x7mrb)（[原帖](https://x.com/YikunChen1983/status/2131171897069166657)）。按技能库原文把首次启动、操作说明、胜负和重试、独立解包运行作为可玩性检查，再单列商店和平台验证。参见 [Game Jam](https://raw.githubusercontent.com/gamedev-skills/awesome-gamedev-agent-skills/main/skills/workflows/game-jam/SKILL.md) 与 [Steam Publish](https://raw.githubusercontent.com/gamedev-skills/awesome-gamedev-agent-skills/main/skills/workflows/steam-publish/SKILL.md)。

## 已修复并复查

| 环节 | 结果 |
| --- | --- |
| 首页到牌桌 | 铜铃可直接开局，行情纸带、蓝金窗光和带票号的交易券贯穿主局、奖励和静桌。桌面主菜单与手机信息流保留各自入口。 |
| 操作与学习 | 首夜金铃接受不同的两步解法。第二步按需提示，签约后保留已选牌并清空旧落点。撤销先取消手中选择。重抽和追赏标明消耗与用途，二次确认才扣点。 |
| 收盘 | 触及停手线后余下柱子变暗。明细依次列出有效行情、押涨跌、倍率、奖惩。核对只计到触线柱、末柱触线和反向押注，收盘前不显示结算收入。 |
| 存档 | 桌面写入后保留副本。隔离测试中在追赏已扣点、收盘报数中、选完奖励后三次中断进程，再损坏主档。恢复到第 4 夜、资金 $207，追赏和奖励各入账一次。 |
| 全屏 | 从 macOS 发行资源包启动，首页和牌桌实测均为 2940 × 1912，窗口、画面、显示器三者一致。[首页原图](../build/review/fullscreen-title.png) · [牌桌原图](../build/review/fullscreen.png) |

## 验证覆盖

- Godot 4.8 的 20 个测试脚本全部通过。覆盖 18 种难度和列数组合的 180 次回放、560 次指针点击、174 项全屏快捷键检查、8 道残局的 228 次尝试及 12 种语言的 26,770 项检查。复跑命令见 [桌面说明](../README.md#运行验证与打包)。
- [桌面打包脚本](../tools/export.py) 从 macOS、Windows ZIP 分别解包，核对文件、启动与资源，再逐包运行对局流程、40 项存档恢复和 537 项结算信息检查。Windows 资源包在 macOS 的 Godot 中运行。
- [H5 回归](../h5/README.md#回归测试) 在独立目录解压最终 ZIP，离线使用 Chrome 模拟触摸，验证 12 夜、重试、12 种语言、两套涨跌色、横竖屏与 8 道残局。另对照桌面与 H5 的 72 局、1,818 个规则状态。

## 正式发布前待确认

1. 在 Windows x64 真机从 Steam 测试分支安装并验证启动、窗口切换、离线续玩及升级旧存档。macOS 当前为通用包，使用本机临时签名，未做 Developer ID 签名和公证。当前未接入 Steamworks。对照商店页面逐项验证实际承诺的功能，再提交审核。[Valve 审核流程](https://partner.steamgames.com/doc/store/review_process)
2. 在 TapTap 客户端的 iOS 和 Android 设备复测信息流上下滑、切后台恢复、安全区、首次触摸解锁音频和低端机帧率。
3. 分别请首次接触的玩家和各语言母语者盲测。观察首夜能否自行完成两次出牌，第二夜能否说清签约条件、停手后哪些柱子计入，以及花两点会得到什么。记录第一次犹豫或误触，不提前讲解。
4. 按最终随包素材复核使用权和 Steam 内容调查。清点 [交易所大厅及两张结局插画](../art/press.md)、[Sound 生成的首页音乐及《借月》音源](../AUDIO.md)、辅助生成的玩家可见文本和翻译。按实际使用情况填写预生成内容，并核对商店素材。[Valve 内容调查](https://partner.steamgames.com/doc/gettingstarted/contentsurvey)

## 本次 ZIP 校验值

重新打包后须重新计算 SHA-256。以下记录对应本次构建。

| 产物 | SHA-256 |
| --- | --- |
| [macOS 通用包](../build/steam/0.9.0/Closing-Bell-macOS-0.9.0.zip) | `d1ddf24bfae529a51e8f8bbba84771ffa8a80ed55f3dc91d6a6bd06f5ae2b4a4` |
| [Windows x64](../build/steam/0.9.0/Closing-Bell-Windows-x64-0.9.0.zip) | `ffd1db42ea5a177fa6574a254d69ea67d2905e5d112ab03dddae01fdb41570bb` |
| [TapTap H5](../build/taptap-h5/release/Closing-Bell-TapTap-H5.zip) | `9f154151fa98932b5344492efde01f762c0049941e0d1b17d176e3225fd27f11` |
