# 《收盘之前》声音设计 · 0.8.0

已移除循环雨声。只想听操作音效时，在设置中关闭「背景音乐」即可，首页和牌桌空闲时都会安静下来。「全部声音」或 M 键控制总开关，两个开关分别存档。

## 首页主题曲

首页循环播放 [opening-bell.ogg](game/audio/opening-bell.ogg)。这首 48 秒的原创摇摆乐由 Sound 生成，完整录音转为 48 kHz 立体声 Ogg Vorbis。打开设置或选择涨跌配色时，音乐降低音量，旋律继续。入局和返回首页时，两段配乐用半秒交叉淡入淡出。

## 牌桌的两条同步音轨

牌桌配乐每 80 秒循环一次。低音和琴键交替响起。每打一张牌，纸声和机械敲击就更靠前。签密约、下双倍时节奏更密。敲钟结算时，音乐退到铜铃和逐根报数声后面。

`game/score.gd` 用 Godot 的 `AudioStreamSynchronized` 同时播放两条立体声轨。两轨均为 96 BPM、4/4 拍、32 小节。

- `ticker-room.ogg` 是底层，用 Finbone《借月》的 `isle_4.mp3`、`isle_6.mp3` 和 `isle_8.mp3` 中约半秒的片段，经过滤波、移调和重新编排制成。
- `fast-tape.ogg` 叠加琴键和机械节奏。印章、翻纸和走带声取自本作的音效。两轨从同一拍开始，随局势调节音量。

## 桌面音效

[foley.gd](game/foley.gd) 在启动时合成 15 种音效，按操作和结算事件单次播放。每种声音同时只保留一个播放实例，音效使用独立随机数，不影响行情或抽牌。

- 选牌后移过不同列会响起轻微的擦牌声。落牌时，印章的音调随改动的 K 线数量调整。
- 首夜没有提前停手时，第一张牌让合计恰好达到 +11，金铃响一声。第二张牌让合计恰好达到 +15，金铃连响。
- 敲钟后逐根报数，棘轮声随结算进度和每根盈亏改变。普通盈利夜响起钱币落盘声，重抽奖励时响起洗牌声。

## 重新导出牌桌配乐

游戏已内置全部配乐。以下步骤仅供重新混音，需在仓库根目录使用 Godot 4.8、Python 3、NumPy、FFmpeg 和同仓库的《借月》音频素材。`cut_score.py` 只替换牌桌的两条 OGG，首页曲保持原样。

```sh
samples="$(mktemp -d)"
godot --headless --path closing-bell/game --script "$PWD/closing-bell/tools/print_foley.gd" -- "$samples"
python3 closing-bell/tools/cut_score.py "$samples"
godot --headless --path closing-bell/game --import
```
