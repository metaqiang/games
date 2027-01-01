# 《收盘之前》1.0.1 桌面发行候选版

[macOS 与 Windows 发行包](../build/steam/1.0.1/) · [实机录屏](../build/review/1.0.1/closing-bell.mp4) · [测试日志](../build/review/1.0.1/qa/)

## 画面与交互

- [首页](../build/review/1.0.1/title.png)、[交易桌](../build/review/1.0.1/teach.png)、[交易所](../build/review/1.0.1/exchange.png)均取自 macOS 发行包中的 PCK。Godot 离屏渲染的场景与输出实测均为 3840 × 2160。另有 [Mac 原生全屏设置页](../build/review/1.0.1/settings.png)。
- 参考《借月》的像素预算，3D 以最高约 829 万像素渲染。1080p 窗口的场景先以 2560 × 1440 渲染。3840 × 2160 窗口使用原生像素，超宽屏按面积等比缩放。UI 布局仍采用 1440 × 810 设计坐标。CRT 独立渲染为 2100 × 1200，每张牌为 640 × 832。
- 使用印刷字体 [Noto Serif](https://github.com/google/fonts/tree/main/ofl/notoserif)、[Noto Serif SC](https://github.com/google/fonts/tree/main/ofl/notoserifsc)、[Noto Serif KR](https://github.com/google/fonts/tree/main/ofl/notoserifkr)。[重建脚本](../tools/print_fonts.sh)校验字体和许可证的哈希。电子屏沿用 Moonquay、Ark Pixel、VT323。导出脚本汇总声明至包内的 Notices.txt。
- [录屏](../build/review/1.0.1/closing-bell.mp4)以固定步长输出，1920 × 1080，24 帧每秒，388 帧，无音轨。局码为 `CB6-1-5-2026`。视频用于查看镜头与出牌顺序，无法据此推断 4K 实时帧率。

## K 线稳定性

[逐帧对照](../build/review/1.0.1/qa/candles.png)从左往右、从上往下展示原盘、瞄准第五根、瞄准第一根、翻面中途、翻面完成和第二张牌结算。瞄准时，金框与数值显示将要改动的列。落牌或撤回时，在开局确定的坐标系里用 0.34 秒过渡。每一根的开盘价等于前一根的收盘价，因此前序列被改写时，后序未改动的柱子会随累计值一起平移，保持原来的涨跌方向和高度。开启「减少动态效果」跳过插值。

## 验证结果

- macOS 和 Windows 压缩包里的资源分别通过 13 组自动检查。Mac 上验证了通用包架构、签名和启动。Windows 验证了可执行文件格式，使用 Mac 上的 Godot 运行其 PCK。
- [K 线专项测试](../tests/test_tape_motion.gd)通过 91,087 项断言，覆盖 3 到 8 根、每种牌、每个落点、第二次出牌的范围、插值与撤回。另有 180 局生成及回放、8 个残局、12 种语言、鼠标拖放、键盘与模拟手柄回归。
- Mac 本地 3D 场景与交互测试通过 358 项检查。发行包启动、窗口化和恢复全屏均通过，原生全屏下窗口、帧缓冲区与 3D 场景一致，均为 2940 × 1846。

## 发行边界

本轮更新 Steam 桌面候选版，未改变 TapTap H5 或关卡数值。尚未实测 Windows 原生执行、实体手柄、4K 显示器上的实时帧率或 Steam 客户端。Mac 采用临时签名，未公证。没有上传或提交商店审核。其他发行前核对项沿用 [1.0.0 记录](preflight-1.0.0.md)。

| 压缩包 | SHA-256 |
| --- | --- |
| Closing-Bell-macOS-1.0.1.zip | `d6f704864b4600d4e58c4ae33d318fba7ef0b288950a141a237f2c7556bbee16` |
| Closing-Bell-Windows-x64-1.0.1.zip | `36a382481b75a8260b263eb2c8c37e39be8f1c9816e6bc3417b8a1f4809e6000` |
