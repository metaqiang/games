extends RefCounted
## The draft uses the same stock, indices and cut brass as the trading desk.
const Market = preload("res://market.gd")
const Hand = preload("res://hand.gd")
const Ticket = preload("res://order_ticket.gd")
const CARD := Rect2(-145,-200,290,400)
const FOIL := Color("dfb674")
const TYPE := Color("fff0cf")
const ENAMEL := Color("10202a")

static func _wings(d: Node2D, x: float, y: float, half: float, tint: Color) -> void:
	for side: int in [-1,1]:
		var start := x+side*half
		Hand._diamond(d,start,y,5,tint)
		for n in 3:
			d._line(start+side*10,y+n*4,start+side*(75-14*n),y+n*4,Color(tint,0.85-n*0.23))

static func _result(d: Node2D, y: float) -> void:
	var g = d.game
	var pnl: int = g.last.pnl
	var title := "第 %02d 夜收盘"%g.day if g.day%4 else "%s · 过关"%g.boss
	d._text(title,162,y+67,35,TYPE,d.face,330)
	d._right("资金  $%d  /  $%d"%[g.capital,g.target],1278,y+64,353,25,TYPE,d.bold)
	d._line(162,y+86,1278,y+86,Color(FOIL,0.65))
	var pop := 0.0 if d.calm or g.rerolled else sin(PI*clampf(d.elapsed/0.33,0,1))
	d._mid(d._money(pnl),485,y+72,470,56+roundi(pop*8),d._amount_color(pnl),d.mono)
	d._mid(d._breakdown(g.last),90,y+117,1260,19,TYPE,d.ui)
	_wings(d,720,y+165,110,FOIL)
	d._mid("选一件奖励",563,y+178,314,34,TYPE,d.face)

static func _print(d: Node2D, item: Dictionary, i: int, lit: bool) -> void:
	var relic: bool = item.kind=="relic"
	var ink := TYPE if relic else Hand.INK
	var trim := FOIL if relic else Hand.BRASS
	var suit: Color = d.GOLD if relic else Hand.RUBY
	var stock := Color("fff3d4") if lit else Color("f6e5bf")
	if relic: stock = Color("164447") if lit else Color("0b3135")
	for k in 4:
		Hand._sheet(d,Rect2(-142+k,-194+k*2,290,400).grow(3*k),Color("01030834"))
	if lit:
		for k in 4: Hand._sheet(d,CARD.grow(4+k*4),Color("ffc15226"))
		Hand._sheet(d,CARD.grow(4),TYPE)
	Hand._sheet(d,Rect2(-145,-196,290,400),Color("825d39"))
	Hand._sheet(d,CARD,FOIL)
	Hand._sheet(d,CARD.grow(-2),stock)
	d.draw_rect(CARD.grow(-10),trim,false,1.3,true)
	d._box(-100,-180,200,200,trim)
	d._item_tile(item,-98,-178,196)
	d._mid(str(i+1),-134,-153,34,26,suit,d.mono)
	Hand._diamond(d,-117,-136,8,suit)
	d._line(-117,-116,-117,10,trim)
	d._line(117,-170,117,-47,trim)
	Hand._diamond(d,117,-31,7,suit)
	d._mid("藏" if relic else "手",100,-7,34,18,suit,d.bold)
	d._mid("品" if relic else "牌",100,15,34,18,suit,d.bold)
	_wings(d,0,55,52,trim)
	d._mid(item.name,-51,67,102,39,ink,d.face)
	var lines: PackedStringArray = item.desc.split("\n")
	for j in lines.size():
		d._mid(lines[j],-127,(99 if lines.size()>1 else 111)+j*25,254,20,ink,d.ui)
	var footer := Rect2(-129,139,258,44)
	if relic:
		Ticket._plate(d,footer,6,Color("ffdfa2"),FOIL)
	else:
		Ticket._plate(d,footer,6,Color("aa3e28"),Color("782518"))
	var note := "本局自动生效" if relic else "+$%d   ·   下夜必抽"%Market.CARD_CASH
	d._mid(note,-125,168,250,19,ENAMEL if relic else TYPE,d.bold)

static func _pick(d: Node2D, i: int, y: float) -> void:
	var id := "pick%d"%i
	var lit: bool = d.hover==id
	var t: float = d._step(i*0.064,0.33)
	var lift := smoothstep(0.0,0.11,d.clock-d.hover_at)*11.0 if lit and not d.calm else 0.0
	# Keep every moving pick clear of the reroll control, even on frame one.
	var p := Vector2(720+(i-1)*347,y+5*abs(i-1)+21*(1-t)-lift)
	d.zones[id] = Rect2(p+CARD.position,CARD.size+Vector2(0,lift))
	var angle := (i-1)*(0.025+0.048*(1-t))
	if lit and not d.calm: angle += clampf((d.pointer.x-p.x)/145,-1,1)*0.023
	# Turn over the replacement hand in sequence, preserving the target of
	# each slot throughout the animation and leaving keyboard selection live.
	if d.game.rerolled and not d.calm:
		var reveal := clampf((d.elapsed-i*0.055)/0.295,0.0,1.0)
		var width := maxf(0.018,absf(cos(PI*reveal)))
		p.y -= 14*sin(PI*reveal)
		if reveal<0.5:
			d.draw_set_transform(p,angle,Vector2(290.0/184.0*width,400.0/242.0))
			Hand._shadow(d,0)
			Hand._back(d,true)
			d.draw_set_transform_matrix(Transform2D.IDENTITY)
			return
		d.draw_set_transform(p,angle,Vector2(width,1.0+0.025*sin(PI*reveal)))
	else:
		d.draw_set_transform(p,angle)
	_print(d,d.game.rewards[i],i,lit)
	d.draw_set_transform_matrix(Transform2D.IDENTITY)

static func _streak(d: Node2D, y: float) -> void:
	var g = d.game
	var count: int = g.win_chain
	var cost := Market.REROLL_COST
	var ready: bool = g.can_reroll()
	var rect := Rect2(770,y-30,278,60)
	var lit: bool = ready and d.hover=="reroll"
	Ticket._plate(d,Rect2(375,y-38,690,76),10,Color("471f1394"),Color("180c0def"))
	d._line(396,y-38,1044,y-38,Color(FOIL,0.54))
	d._line(396,y+38,1044,y+38,Color(FOIL,0.54))
	for i in cost:
		var x := 418+32*i
		var filled := i<count
		var glow := 0.0 if d.calm or not filled else 0.5+0.5*sin(d.clock*3+i*0.3)
		if filled: d.draw_circle(Vector2(x,y),19,Color(FOIL,0.08+glow*0.09),true,-1,true)
		Hand._diamond(d,x,y,17,FOIL)
		Hand._diamond(d,x,y,15,ENAMEL)
		if filled: Hand._diamond(d,x,y,11,FOIL.lerp(TYPE,glow))
	d._text("连胜点   %d"%count,488,y-3,23,TYPE,d.bold)
	d._text("每夜限一次，可留到下夜" if lit else "盈利 +1，未盈利清零",488,y+24,17,d.PAPER,d.ui)
	if ready:
		d.zones["reroll"] = rect
		Ticket._plate(d,rect,8,TYPE if lit else Color("ffe0a1"),Color("d89c48"))
		d.draw_rect(rect.grow(-5),Hand.BRASS,false,1,true)
		d._text("重抽",792,y+9,25,ENAMEL,d.face)
		d._text("消耗 %d 点"%cost,864,y+7,18,ENAMEL,d.bold)
		d.draw_rect(Rect2(986,y-16,32,32),ENAMEL)
		d._mid("R",986,y+7,32,18,TYPE,d.mono)
	else:
		var hint := "今夜已重抽" if g.rerolled else "再赢 %d 夜可重抽"%(cost-count)
		d._line(760,y-22,760,y+22,Color(FOIL,0.66))
		d._mid(hint,770,y+8,278,22,FOIL,d.bold)

static func paint(d: Node2D) -> void:
	var offset: float = d._offset
	_result(d,-offset*0.6)
	var baseline := 415.0 if d.game.bells else 453.0
	for i in d.game.rewards.size():
		_pick(d,i,baseline)
	if d.game.bells: _streak(d,693+offset*0.6)
	if d.game.day%4==3:
		var act: int = d.game.act-1
		var note := "下夜 · %s     %s     目标 $%d"%[Market.BOSS_NAMES[act],Market.BOSS_RULES[act],d.game.target]
		d._mid(note,64,773+offset*0.83,1312,20,TYPE,d.bold)
	d._table_menu()
