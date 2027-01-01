extends RefCounted
## Inventory with draw, hand and discard membership.
const Pix = preload("res://pixel_ui.gd")
const RULE := Color("a5c6bb46")
const THREAD := Color("edc58150")

static func paint(d: Node2D) -> void:
	var r := Rect2(93, 45, 1254, 720)
	var title := "我的牌库"
	if d.game.has_piles(): title = d.tr_text(title)+"  %d"%d.game.deck.size()
	Pix.enamel(d, r)
	var x := r.position.x
	var y := r.position.y
	var end := r.end.x
	# Pixel pennant bookmark with 3 mini candles
	d.draw_rect(Rect2(x + 51, y - 3, 42, 78), d.GOLD)
	d.draw_rect(Rect2(x + 51, y + 75, 15, 9), d.GOLD)
	d.draw_rect(Rect2(x + 78, y + 75, 15, 9), d.GOLD)
	for i in 3:
		var at := x + 60 + i * 12
		var base: float = y + [48, 54, 42][i]
		d.draw_rect(Rect2(at, base - 21, 3, 27), d.INK)
		d.draw_rect(Rect2(at - 3, base - 15, 9, 15), d.INK)
	d._text(title, x + 117, y + 69, 36, d.PAPER, d.face, 223)
	d._button("close", "返回   Esc", end - 186, y + 27, 144, 51, "bare", 21)
	d.draw_rect(Rect2(x + 48, y + 99, r.size.x - 93, 1.5), THREAD)
	_collection(d)

static func _counts(d: Node2D) -> void:
	var sizes := [d.game.hand.size(),d.game.draw_pile.size(),d.game.discard_pile.size()]
	for i in sizes.size():
		var x := 445+i*141
		var color: Color = d.GOLD if i==0 else d.DIM
		d._right(["手牌","抽牌堆","弃牌堆"][i],x+92,106,96,19,color,d.bold)
		d._mid(str(sizes[i]),x+96,109,32,27,color,d.mono)

static func _collection(d: Node2D) -> void:
	var count: int = d.game.deck.size()
	var rows := clampi(ceili(count / 2.0), 3, 8)
	var step := 392.0 / rows
	var size := minf(60, step - 9)
	var piles: bool = d.game.has_piles()
	var upgraded := false
	if piles: _counts(d)
	else: d._text(d.tr_text("今夜")+"  %d / %d"%[d.game.hand.size(), count],528,110,24,d.GOLD,d.bold,275)
	d.draw_rect(Rect2(720, 171, 3, 363), RULE)
	# Inventory order only. Use pile membership as a label, never enumerate
	# the live draw pile or imply which card will leave it first.
	for i in count:
		var item: Dictionary = d.game.deck[i]
		if item.get("upgraded",false): upgraded = true
		var slot: int = d.game.hand.find(item)
		var x := 144 if i < rows else 747
		var cy := 157 + (i % rows + 0.5) * step
		if slot >= 0:
			Pix.rounded(d, Rect2(x - 6, cy - step * 0.5 + 3, 552, step - 6), Color("edc5811c"), 3.0)
		d._item_tile(item, x, cy - size * 0.5, size)
		if slot >= 0:
			d.draw_rect(Rect2(x, cy - size * 0.5, size, size), d.GOLD, false, 3.0)
			d.draw_rect(Rect2(x+461,cy-13,80,26),d.GOLD)
			d._mid("手牌" if piles else "今夜",x+465,cy+6,72,16,d.INK,d.bold)
		elif piles:
			var pile := "弃牌堆" if item in d.game.discard_pile else "抽牌堆"
			d._mid(pile,x+461,cy+6,80,16,d.DIM,d.bold)
		var at := x + size + 15
		d._text(d.Hand.label(d,item),at,cy+8,22,d.GOLD if slot>=0 else d.PAPER,d.bold,121)
		var lines: PackedStringArray = d.tr_text(d.Hand.description(item)).split("\n")
		for k in lines.size():
			var baseline := cy + 7 + (k - (lines.size()-1) * 0.5) * 21
			d._text(lines[k], at+132,baseline,19,d.IVORY if slot>=0 else d.DIM,d.ui,303-size)
	d.draw_rect(Rect2(144, 561, 1158, 3), THREAD)
	d._text(d.tr_text("藏品")+"   "+str(d.game.relics.size()), 144, 603, 22, d.GOLD, d.bold, 242)
	if upgraded:
		var note: String = d.tr_text("升级")+"   ·   "+d.tr_text("每次打出，结算 +$%d" % d.game.UPGRADE_BONUS)
		d._right("+   "+note,1292,603,810,20,d.GOLD,d.bold)
	if piles and d.game.relics.is_empty() and d.teaching:
		var rule: String = d.tr_text("收盘后，手牌进入弃牌堆")+"   ·   "+d.tr_text("抽完后，重洗弃牌堆再抽")
		d._mid(rule,156,682,1128,20,d.DIM,d.ui)
	for i in d.game.relics.size():
		var item: Dictionary = d.game.relics[i]
		var x: int = 144 + 231 * i
		if i > 0:
			d.draw_rect(Rect2(x - 3, 624, 3, 102), RULE)
		d._item_tile(item, x + 57, 615, 45)
		d._text(item.name, x + 114, 643, 21, d.PAPER, d.bold, 107)
		var parts: PackedStringArray = d.tr_text(d.Hand.description(item)).split("\n")
		for k in parts.size():
			d._mid(parts[k], x + 6, 687 + 27 * k, 215, 18, d.DIM, d.ui)
