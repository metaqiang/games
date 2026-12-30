extends RefCounted

const Preferences = preload("res://preferences.gd")


static func paint(d: Node2D) -> void:
	var y := Preferences._sheet(d, "开局设置")
	d._text("游戏难度", 130, y+156, 23, Preferences.INK, d.bold)
	d._right("↑ ↓  切换", 638, y+155, 126, 18, Preferences.MID, d.bold)
	for i in d.Market.DIFFICULTIES.size():
		var style := "chosen" if i == d.next_difficulty else "paper"
		d._button("difficulty%d"%i, d.Market.DIFFICULTIES[i], 130+i*174, y+171, 160, 51, style, 22)

	d._text("每夜 K 线数量", 130, y+261, 23, Preferences.INK, d.bold)
	d._right("← →  调整", 638, y+260, 126, 18, Preferences.MID, d.bold)
	var count: int = d.Market.MAX_CANDLES - d.Market.MIN_CANDLES + 1
	var step := 520.0 / count
	for i in count:
		var n: int = d.Market.MIN_CANDLES + i
		var style := "chosen" if n == d.next_candles else "paper"
		d._button("candles%d"%n, str(n), 130+i*step, y+276, step-12, 51, style, 23)

	d._text("查账目标", 130, y+370, 23, Preferences.INK, d.bold)
	d._right("起始资金  $%d"%d.Market.INITIAL, 638, y+369, 237, 18, Preferences.MID, d.bold)
	d._line(130, y+383, 638, y+382, Preferences.EDGE, 1.5)
	var goals: Array[int] = d.Market.targets_for(d.next_difficulty, d.next_candles)
	for i in goals.size():
		var x := 130+i*174
		if i > 0:
			d._line(x-7, y+397, x-7, y+456, Preferences.EDGE, 1.5)
		d._mid("第 %d 夜"%((i+1)*4), x, y+413, 160, 18, Preferences.MID, d.bold)
		var ink := Preferences.VERMILION if i == goals.size()-1 else Preferences.INK
		d._mid("$%d"%goals[i], x, y+453, 160, 31, ink, d.mono)

	d._text("随机行情均可通关", 130, y+540, 20, Preferences.INK, d.bold)
	d._text(d.Market.QUOTE_RULES[d.next_difficulty], 130, y+569, 19, Preferences.MID, d.ui)
	d._button("begin_run", "开始游戏", 374, y+516, 264, 66, "chosen", 23)
