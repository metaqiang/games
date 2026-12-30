extends RefCounted
## Loose leaves from the midnight exchange. The desk owns focus and input.
const Market = preload("res://market.gd")
const BLUE := Color("102632")
const RULE := Color("55706e")
const THREAD := Color("c5a76f9c")

static func paint(d: Node2D) -> void:
	var wide: bool = d.overlay=="deck"
	var r := Rect2(92, 44, 1256, 722) if wide else Rect2(409, 113, 622, 584)
	var title := "我的牌库" if wide else "另开一局？"
	d._paper(r, BLUE)
	var x := r.position.x
	var y := r.position.y
	var end := r.end.x
	# Faint spine, double gilt frame and a bookmark cut like a price pennant.
	d._box(x+8,y+7,13,r.size.y-15,Color("07161c78"))
	d.draw_rect(r.grow(-11),THREAD,false,1.2)
	d._line(x+17,y+17,x+17,r.end.y-17,THREAD)
	d.draw_colored_polygon(PackedVector2Array([
		Vector2(x+52,y-4), Vector2(x+94,y-5), Vector2(x+93,y+85),
		Vector2(x+73,y+72), Vector2(x+51,y+85)
	]),d.GOLD)
	for i in 3:
		var at := x+63+i*10
		var base: float = y+[49,54,43][i]
		d._line(at,base-21,at,base+5,d.INK,1.5)
		d._box(at-3,base-16,6,16,d.INK)
	d._text(title,x+119,y+70,38,d.PAPER,d.face)
	d._button("close","返回   Esc",end-183,y+29,141,49,"",18)
	d._line(x+49,y+101,end-44,y+101,THREAD)
	match d.overlay:
		"deck": _collection(d)
		"confirm": _restart(d)

static func _collection(d: Node2D) -> void:
	var count: int = d.game.deck.size()
	var rows := clampi(ceili(count/2.0),3,8)
	var step := 392.0/rows
	var size := minf(64,step-7)
	d._text("%d 张" % count,406,110,21,d.DIM,d.bold)
	d._line(720,171,720,534,RULE)
	for i in count:
		var item: Dictionary = d.game.deck[i]
		var slot: int = d.game.hand.find(item)
		var x := 145 if i<rows else 748
		var cy := 157 + (i%rows+0.5)*step
		if slot>=0:
			d._wash(Rect2(x-4,cy-step*0.5+2,551,step-4),Color("edb85612"))
		d._item_tile(item,x,cy-size*0.5,size)
		if slot >= 0:
			d.draw_rect(Rect2(x,cy-size*0.5,size,size),d.GOLD,false,1.4)
			d._wash(Rect2(x+487,cy-15,53,30),d.GOLD)
			d._mid("今夜",x+487,cy+6,53,17,d.INK,d.bold)
		var at := x+size+14
		d._text(item.name,at,cy+7,21,d.GOLD if slot >= 0 else d.PAPER,d.bold)
		d._text(item.desc.replace("\n","，"),at+61,cy+7,19,d.IVORY if slot>=0 else d.DIM,d.ui,(401 if slot>=0 else 461)-size)
	d._line(143,562,1304,562,THREAD)
	d._text("藏品   %d / %d" % [d.game.relics.size(),Market.MAX_RELICS],145,603,23,d.COOL,d.bold)
	if d.game.relics.is_empty():
		d._text("收盘时可选，整局有效。",145,682,21,d.PAPER,d.ui)
		return
	for i in d.game.relics.size():
		var item: Dictionary = d.game.relics[i]
		var x: int = 143+233*i
		if i > 0:
			d._line(x-3,623,x-3,724,RULE)
		d._item_tile(item,x+60,614,44)
		d._text(item.name,x+116,643,21,d.PAPER,d.bold)
		var parts: PackedStringArray = item.desc.split("\n")
		for k in parts.size():
			d._mid(parts[k],x+6,687+28*k,215,18,d.DIM,d.ui)

static func _restart(d: Node2D) -> void:
	d._tile(14,673,246,94)
	d._mid("目前进度    第 %d 夜    ·    资金 $%d" % [d.game.day,d.game.capital],450,395,540,24,d.GOLD,d.bold)
	d._mid("开始新局会覆盖这份存档，无法恢复。",450,454,540,22,d.PAPER,d.ui)
	d._mid("最高资金、通关次数和设置都会保留。",450,497,540,19,d.DIM,d.ui)
	d._button("cancel_confirm","保留原局",459,568,245,65)
	d._button("confirm","开始每日同局" if d.next_daily else "开始新局",735,568,245,65,"action")
