# 《收盘之前》声音设计

「全部声音」或 M 键控制总开关。「背景音乐」单独控制配乐，关闭后仍可听到牌张、键帽和收盘铃。两项设置分别存档。游戏没有循环雨声。

## 首页与牌桌

两段原创器乐录音由 Sound 生成。首页的[开场曲](game/audio/opening-bell.ogg)是 90 BPM 的三拍子，弱音小号先奏，钢琴和颤音琴接过旋律，最后由更低的管乐回应。24 小节共 48 秒。入座和返回首页各有半秒交叉淡化。

[牌桌主曲](game/audio/ticker-room.ogg)以 96 BPM、4/4 拍走完 64 小节，共 160 秒。每八小节换一次重心。钢琴与低音提琴开头，低音单簧管、颤音电吉他和鼓刷依次进入。第 33 小节鼓刷退出，给钢琴留出空间。尾段回到开头的和声。

[播放脚本](game/score.gd)用 `AudioStreamSynchronized` 同步三条 48 kHz 立体声轨道。第一次入座从主曲第 5 小节起，较快听到单簧管。回首页再入座时轮换起始乐段，不消耗游戏随机数。换夜、开地图和看牌库都不重启音乐。关掉音乐再打开时，同一场景会续播。

- [机械节奏](game/audio/fast-tape.ogg)使用纸张、印章、走带声和从首页采样的颤音琴。选牌、出牌与签约逐步带入节奏，选路时收轻。
- [风险声部](game/audio/margin-call.ogg)把首页弱音小号的长音移到低音区，加入错开的八度回应与低频脉冲。双倍、四倍、密约和查账夜有不同的强度。混音只读取玩家已知的状态。开启「减少动态效果」会淡出这一声部，同时收轻机械节奏。
- 敲钟时三轨一起降低音量，给铜铃与逐根报数留出空间。CRT 和地图打开期间，旋律在低音量下延续。手机 H5 仍使用单条预混 MP3，取主曲和机械节奏。

## 桌面音效

[foley.gd](game/foley.gd) 在启动时合成短音效。每种声音同时只保留一个播放实例，使用独立随机数，不影响行情或抽牌。

- 指针掠过桌上的纸张时有轻微翻页声。选牌后移过不同列会响起擦牌声。落牌时，印章的音调随改动的 K 线数量调整。
- 首夜没有提前停手时，第一张牌让合计恰好达到 +11，金铃响一声。第二张牌让合计恰好达到 +15，金铃连响。
- 敲钟后逐根报数，棘轮声随结算进度和每根盈亏改变。普通盈利夜响起钱币落盘声，重抽奖励时响起洗牌声。

## 重新导出配乐

游戏已带齐四个 Ogg Vorbis 文件，运行时无需原始录音。要重新制作机械节奏和风险声部，在仓库根目录使用 Godot 4.8、Python 3、NumPy 和 FFmpeg。默认保留两段主曲，直接从首页 Ogg 取样。

```sh
samples="$(mktemp -d)"
godot --headless --path closing-bell/game --script "$PWD/closing-bell/tools/print_foley.gd" -- "$samples"
python3 closing-bell/tools/cut_score.py "$samples"
godot --headless --path closing-bell/game --import
godot --headless --path closing-bell/game --script "$PWD/closing-bell/tests/test_score.gd"
```

如需重新剪辑全部配乐，在上面的 Python 命令后加 `--masters DIR`。该目录需包含本次录音的 `title.wav`（52 秒）和 `night.wav`（166 秒）。[制作脚本](tools/cut_score.py)按乐句调整响度，在下一次强拍前剪出循环，随后重建两条附加音轨。原始录音保存在制作机的 `.studio-local/closing-bell/night-session/`，不随游戏分发。
