extends RefCounted
## The fronts, foil backs and draw pile share the same local print plate.
const CARD := Rect2(-92,-121,184,242)
const INK := Color("102321")
const RUBY := Color("a93721")
const FOIL := Color("dfb674")
const BRASS := Color("97733e")
const NIGHT := Color("0a2426")
const RULES := {
	"flip": "涨跌反转",
	"double": "幅度翻倍，最多 9",
	"echo": "复制到右边一根",
	"follow": "左右两根跟随\n这根的涨跌方向",
	"pivot": "从这根起\n涨跌全部反转",
	"mirror": "幅度比这根小的\n涨跌都反转",
	"limit": "这根幅度变 9\n右边一根翻面",
	"rally": "同方向的每根\n幅度都加 2",
	"absorb": "加上右边的幅度\n右边幅度降至 1",
	"invert": "翻面后\n复制到右边一根",
	"front": "移到最前，幅度 +4",
	"spread": "复制到左右两根",
	"pair": "这根和右边一根\n幅度都翻倍",
	"damp": "反方向的每根\n幅度都变 1",
	"ends": "复制到开头和末尾",
	"twins": "和左边一起翻面\n幅度各加 3",
	"fix": "这根和右边一根\n同向，幅度都变 6",
}

static var _stock: Dictionary[Color, StyleBoxFlat] = {}

static func _sheet(d: Node2D, rect: Rect2, color: Color) -> void:
	if not _stock.has(color):
		var box := StyleBoxFlat.new()
		box.set_corner_radius_all(9)
		box.bg_color = color
		_stock[color] = box
	d.draw_style_box(_stock[color],rect)

static func _diamond(d: Node2D, x: float, y: float, r: float, tint: Color) -> void:
	d.draw_colored_polygon(PackedVector2Array([
		Vector2(x-r*0.76,y),Vector2(x,y-r),Vector2(x+r*0.76,y),Vector2(x,y+r)]),tint)

static func _shadow(d: Node2D, lift: float) -> void:
	for i in 5:
		var offset := Vector2(2+i*0.8,4.0+i+lift*0.36)
		_sheet(d,Rect2(CARD.position+offset,CARD.size).grow(i*1.5),Color("03070827"))
	_sheet(d,Rect2(-91,-118,184,242),Color("745533"))
	_sheet(d,Rect2(-92,-119.5,184,242),Color("c3a46c"))

static func _back(d: Node2D, lit: bool) -> void:
	var foil := Color("ffe0a1") if lit else FOIL
	_sheet(d,CARD,foil)
	_sheet(d,CARD.grow(-2),Color("154142") if lit else NIGHT)
	d.draw_rect(CARD.grow(-9),foil,false,1.5,true)
	d.draw_rect(CARD.grow(-14),Color(foil,0.54),false,1.0,true)
	for sx in [-1,1]:
		for sy in [-1,1]:
			for i in 3:
				var span := 31+i*6
				d._line((76-span)*sx,106*sy,76*sx,(106-span)*sy,foil,1.5)
			_diamond(d,66*sx,96*sy,5,foil)
		_diamond(d,0,90*sx,7,foil)
	# The gilt rays terminate in the three candles of the exchange insignia.
	for i in 48:
		var v := Vector2.from_angle(TAU*i/48)
		var ray := Vector2(68,81) if i%2==0 else Vector2(55,65)
		d.draw_line(v*45,v*ray,Color(foil,0.68),1.4,true)
	for radius in [36,41]:
		d.draw_arc(Vector2.ZERO,radius,0,TAU,64,foil,1.6,true)
	for i in 3:
		var x := (i-1)*14.0
		var y := (1-i)*5.0
		d._line(x,y-17,x,y+17,foil,1.8)
		d._box(x-4,y-10,8,20,foil)

static func _front(d: Node2D, idx: int, lit: bool, locked: bool, muted: bool) -> void:
	var card: Dictionary = d.game.hand[idx]
	var sheet := Color("fff3d4") if lit else Color("f6e5bf")
	if muted: sheet = Color("dbcaa7")
	if locked: sheet = Color("a9ab94")
	_sheet(d,CARD,sheet)
	d.draw_rect(CARD.grow(-6),Color("896133cb"),false,1.2,true)
	d._box(-65,-110,130,130,BRASS)
	d._item_tile(card,-64,-109,128,Color("94a09a") if locked else Color.WHITE)
	# The keyboard index sits in the margin of the print.
	var ink := INK if idx==1 else RUBY
	d._mid(str(idx+1),-85,-89,20,19,ink,d.mono)
	_diamond(d,-75,-77,5.5,ink)
	for s in [-1,1]:
		var x: int = 75*s
		d._line(x,-45+21*s,x,-45-50*s,Color("96764392"))
		_diamond(d,x,-45-55*s,3.3,BRASS)
		d._line(40*s,46,67*s,46,BRASS)
		_diamond(d,72*s,46,4,BRASS)
	_diamond(d,75,-13,5.5,ink)
	d._mid(str(idx+1),65,14,20,19,ink,d.mono)
	d._mid(card.name,-40,57,80,31,INK,d.face)
	var lines := str(RULES.get(card.id,card.desc)).split("\n")
	for i in lines.size():
		d._mid(lines[i],-78,(93 if lines.size()==1 else 81)+i*21,156,17,INK,d.ui)

static func _card(d: Node2D, idx: int, baseline: float) -> void:
	var id := "card%d"%idx
	var used: bool = idx in d.game.used
	var locked: bool = used or d.game.used.size()>=d.game.play_limit() or d.reel>=0
	var focus: bool = not locked and (d.selected==idx or d.cue_target==id)
	var hover: bool = d.hover==id and not locked and d.selected<0
	var reach := smoothstep(0,0.13,d.clock-d.hover_at) if hover else 0.0
	var lift := 0.0 if d.calm else (16.0 if focus else reach*11)
	var deal: float = 1.0-d._step(idx*0.045,0.36)
	var p := Vector2(317+211*idx,baseline+6*abs(idx-1)+deal*19-lift)
	if not locked:
		# Keep the resting bottom edge live during hover and selection.
		d.zones[id] = Rect2(p+CARD.position,CARD.size+Vector2(0,lift))
	var angle := (idx-1)*(0.038+0.07*deal)
	if not d.calm:
		angle += clampf((d.pointer.x-p.x)/92,-1,1)*reach*0.035
	var flip: bool = used and idx==d.turned_card and not d.calm
	var turn := clampf((d.clock-d.turning_at)/0.30,0,1) if flip else 1.0
	p.y -= sin(PI*turn)*12
	d.draw_set_transform(p,angle,Vector2(maxf(0.018,absf(cos(PI*turn))),1.0+sin(PI*turn)*0.04))
	_shadow(d,lift)
	if focus:
		for i in 4:
			_sheet(d,CARD.grow(5+i*3.1),Color("ffb02c27"))
		_sheet(d,CARD.grow(3),d.GOLD)
		_sheet(d,CARD.grow(1.4),BRASS)
	if used and turn>=0.5:
		_back(d,false)
	else:
		var muted: bool = d.selected>=0 and not focus
		_front(d,idx,focus or hover,locked,muted)
	d.draw_set_transform_matrix(Transform2D.IDENTITY)

static func _pile(d: Node2D, baseline: float) -> void:
	var lit: bool = d.hover=="pile"
	var at := Vector2(131,baseline-11)
	if d.reel<0: d.zones["pile"] = Rect2(at-Vector2(62,82),Vector2(124,193))
	d.draw_set_transform(at,-0.096,Vector2(0.60,0.60))
	_shadow(d,0)
	for i in range(6,0,-1):
		_sheet(d,Rect2(-92+i,-121+i*3,184,242),Color("704a2a") if i%2==0 else Color("c5aa75"))
	if lit and not d.calm:
		d.draw_set_transform(at-Vector2(0,5),-0.055,Vector2(0.60,0.60))
	_back(d,lit)
	d.draw_set_transform_matrix(Transform2D.IDENTITY)
	d._mid("牌库  %d"%d.game.deck.size(),67,at.y+108,128,17,d.GOLD if lit else d.PAPER,d.bold)

static func _plays(d: Node2D, baseline: float) -> void:
	var count: int = d.game.play_limit()
	var left: int = count-d.game.used.size()
	var y := baseline-28
	var x := 917
	for i in count:
		var cx := x+(i-(count-1)*0.5)*31
		_diamond(d,cx,y,14,FOIL)
		_diamond(d,cx,y,12,NIGHT)
		if i<left: _diamond(d,cx,y,8.5,d.GOLD)
	d._mid("可出 %d 张"%left if left else "已出完",x-60,y+44,120,18,d.PAPER,d.bold)
	if d.reel>=0 or d.game.used.is_empty(): return
	var spot := Rect2(x-58,y+68,116,47)
	d.zones["undo"] = spot
	var lit: bool = d.hover=="undo" or d.cue_target=="undo"
	d.draw_rect(spot,FOIL if lit else NIGHT)
	d.draw_rect(spot,FOIL,false,1.4)
	d._mid("撤回",x-51,y+98,64,18,INK if lit else d.PAPER,d.bold)
	d.draw_rect(Rect2(x+17,y+79,26,25),INK if lit else FOIL,false,1.0)
	d._mid("Z",x+17,y+97,26,15,INK if lit else FOIL,d.mono)

static func paint(d: Node2D) -> void:
	var baseline: float = 651+d._offset*0.8
	_pile(d,baseline)
	_plays(d,baseline)
	for idx in 3:
		_card(d,idx,baseline)
