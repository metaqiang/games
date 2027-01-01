# 交易室新局设计 · CB7

## 为什么要有两堆牌

《Dominion》第二版在清理阶段补五张牌，牌不够时把弃牌洗回来。玩家能记住刚见过什么，也能判断哪些牌还在等自己。[发行商规则第 5 页](https://www.riograndegames.com/wp-content/uploads/2016/09/Dominion2E.pdf#page=5)

本作每夜只出零至两张，开局七张中拿五张。若第一夜去了金库，第二夜一定会先拿到第一夜未见的两张，再从刚洗好的五张里补三张。这让查看牌堆对下一步有用。点行情机下方的牌堆可以查看组成。牌库按持有顺序列出卡牌，保留抽取顺序的悬念。

第一夜保证有「翻面」，并验证存在能拿金铃的走法。新拿、换入和升级的牌在下一夜保证出现。发到手里后打乱位置，所有未打出的牌都可以先用。局码决定洗牌结果，读档、悬停、翻页和画面特效均不改变发牌。

## 让路线决定成长方式

《Slay the Spire》把路线选择和构筑结合起来，桌游规则中的休息点允许玩家选择强化一张牌。[游戏介绍](https://store.steampowered.com/app/646570/Slay_the_Spire/) [桌游规则第 9 页](https://contentiongames.com/_images/STS_KS_Rulebook.pdf#page=9)

《Balatro》通过牌型、强化和 Joker 的组合创造不同得分方式。[发行商介绍](https://www.playstack.com/games/balatro/)

在交易室，第 1、5、9 夜结束后有三个立即生效的选择。金库给 $8，交易所可以换掉一张不常用的牌，印务局可以升级一张自己已有的牌。印务局从未升级的牌中抽出三种候选，盖章后每次打出加 $5。第二次打出时累计奖金就超过金库的 $8。升级不扩大牌库，奖金只跟随这张牌，藏品的效果仍作用于整局。升级不享受新牌的 $14，奖金不乘杠杆。撤回出牌时同步取消奖金。

收盘后点击地图可达节点直接进入，悬停或方向键可以先看效果。交易过程中打开地图仅供查询。花连胜点或覆盖旧局仍需确认。

## 如何区分三档杠杆

以下只计算未触线、无其他奖罚、无连续加费时的净收益。以做多为例。

| 有利点数 | 单倍 | 双倍 | 四倍 |
| ---: | ---: | ---: | ---: |
| 6 | $6 | $4 | −$32 |
| 15 | $15 | $22 | $4 |
| 30 | $30 | $52 | $64 |

基础费分别为 $0、$8、$56。单倍与双倍在 8 点持平，双倍与四倍在 24 点持平。四倍途中累计亏 2 点就提前收盘。连续杠杆次数记为 n，双倍收费 8 + 10n，四倍收费 56 + 35n。单倍会清零 n。减免和停手线修正会显示在 CRT 上。

[平衡脚本](../tests/balance.gd)按四种策略各跑标准难度、每夜五根、种子 1 至 100 的对局。费用较低的初版让按当夜净收益选择的策略几乎跳过了双倍。调整后，同一策略的单倍、双倍、四倍使用率分别为 28.1%、48.2%、23.7%。这组数据衡量脚本的选档行为，玩家的实际选择还有待试玩验证。

| 自动策略 | 通过三次查账 |
| --- | ---: |
| 抽样比较 | 71 / 100 |
| 逐步选择当夜收益最高的操作 | 95 / 100 |
| 枚举两次出牌 | 100 / 100 |
| 逐步选择并比较密约 | 100 / 100 |

## 复查

在 games 根目录运行。最后两项需要图形窗口。

```sh
godot --headless --path closing-bell/game --script ../tests/test_piles.gd
godot --headless --path closing-bell/game --script ../tests/test_run_inputs.gd
godot --headless --path closing-bell/game --script ../tests/balance.gd -- 100
godot --path closing-bell/game --windowed --resolution 640x360 --audio-driver Dummy --script ../tests/test_rain_desk.gd
godot --path closing-bell/game --windowed --resolution 640x360 --audio-driver Dummy --script ../tests/test_transitions.gd
```
