extends RefCounted
## Enamel order console. Draw in local coordinates, register targets on the desk.
const ORIGIN := Vector2(1031,257)
const WIDTH := 356.0
const CENTER := WIDTH*0.5
const BRASS := Color("c79a59")
const LIGHT := Color("f3d49a")
const TYPE := Color("fff0cf")
const MUTED := Color("b8beb2")
const INK := Color("101a20")
const SHADOW := Color("080f16")
const KEYS := ["long","short","one","two"]
const LABELS := ["押涨","押跌","单倍","双倍"]

static func _zone(d: Node2D, id: String, r: Rect2) -> bool:
	d.zones[id] = Rect2(ORIGIN+r.position,r.size)
	return d.hover==id

# Cut the four corners and shade from the lamp at the upper left.
static func _plate(d: Node2D, r: Rect2, cut: float, light: Color, dark: Color) -> void:
	var a := r.position
	var b := r.end
	var mid := light.lerp(dark,0.56)
	d.draw_polygon(PackedVector2Array([
		Vector2(a.x+cut,a.y), Vector2(b.x-cut,a.y), Vector2(b.x,a.y+cut),
		Vector2(b.x,b.y-cut), Vector2(b.x-cut,b.y), Vector2(a.x+cut,b.y),
		Vector2(a.x,b.y-cut), Vector2(a.x,a.y+cut)
	]),PackedColorArray([light,mid,mid,dark,dark,mid,mid,light]))

static func _case(d: Node2D, h: float) -> void:
	var face := Rect2(0,0,WIDTH,h)
	for i in 5:
		_plate(d,Rect2(4,8,WIDTH,h).grow(i*1.6),14,Color("04040520"),Color("04040744"))
	_plate(d,Rect2(0,4,WIDTH,h),14,Color("392713"),Color("1f1009"))
	_plate(d,face,14,Color("f2ce89"),Color("724322"))
	_plate(d,face.grow(-2),13,Color("6d522d"),Color("352014"))
	_plate(d,face.grow(-4),12,Color("23343d"),Color("08101b"))
	_plate(d,face.grow(-9),12,Color("ae8954"),Color("68452a"))
	_plate(d,face.grow(-10),11,Color("20303a"),Color("0a1421"))
	for x in [19.0,WIDTH-19]:
		for y in [19.0,h-19]:
			var p := Vector2(x,y)
			d.draw_circle(p,4,SHADOW,true,-1,true)
			d.draw_circle(p,3,BRASS,true,-1,true)
			d._line(x-2,y+1,x+2,y-1,Color("4c351e"),1.2)

static func _wings(d: Node2D, y: float, gap: float) -> void:
	for side in [-1,1]:
		var x: float = CENTER+side*gap
		for i in 3:
			var end: float = x+side*(CENTER-gap-36-i*13)
			d._line(x+side*9,y+i*4,end,y+i*4,Color(BRASS,0.72-0.16*i))
		d.draw_colored_polygon(PackedVector2Array([
			Vector2(x-4,y),Vector2(x,y-5),Vector2(x+4,y),Vector2(x,y+5)
		]),BRASS)

static func _choice(d: Node2D, i: int, active: bool) -> void:
	var r := Rect2(26+i%2*155,67+(i>>1)*58,149,49)
	var over := _zone(d,KEYS[i],r)
	var cue: bool = d.cue_target==KEYS[i]
	var p := r.position
	_plate(d,r.grow(2),5,SHADOW,Color("40505a"))
	if cue:
		_plate(d,r.grow(2),5,TYPE,d.GOLD)
	if active:
		_plate(d,r,4,Color("f0ce87"),Color("bd8a4a"))
		_plate(d,r.grow(-1.5),3,Color("384039") if over else Color("303834"),Color("17252a"))
		d._line(p.x+6,p.y+1,p.x+143,p.y+1,LIGHT,2)
	else:
		_plate(d,r,4,Color("2b414c") if over or cue else Color("14202a"),SHADOW)
	var dot := p+Vector2(13,24.5)
	d.draw_circle(dot,5.2,SHADOW,true,-1,true)
	d.draw_circle(dot,3.3,d.GOLD if active else Color("4e605f"),true,-1,true)
	if active:
		d.draw_circle(dot,7,Color("ffbc5932"),true,-1,true)
		d.draw_circle(dot-Vector2.ONE,1.25,TYPE,true,-1,true)
	d._text(LABELS[i],p.x+23,p.y+31,19,TYPE if active or over or cue else MUTED,d.bold)
	if i<2:
		# The buttons describe the orders, without ranking their payouts.
		var c: Color = d.up_color if i==0 else d.down_color
		var sign_y := 1 if i==0 else -1
		var end := p+Vector2(129,24-9*sign_y)
		d.draw_polyline([p+Vector2(94,24+8*sign_y),p+Vector2(105,24-sign_y),
			p+Vector2(114,24+4*sign_y),end],c,2.5,true)
		d._line(end.x-9,end.y,end.x,end.y,c,2.5)
		d._line(end.x,end.y+9*sign_y,end.x,end.y,c,2.5)
	else:
		d._right("$%d / 点"%(i-1),r.end.x-13,p.y+30,64,16,LIGHT if active else MUTED,d.bold)

static func _controls(d: Node2D, q: Dictionary, simple: bool) -> void:
	var heading := "委 托" if q.bell_bonus==0 else "金铃  +$6"
	if d.reel>=0:
		heading = "收盘中" if d.counting() else "已成交"
	elif d.cue_target in KEYS:
		heading = d.lesson[0]
	var gap := clampf(d.face.get_string_size(heading,HORIZONTAL_ALIGNMENT_LEFT,-1,24).x*0.5+18,56,125)
	_wings(d,38,gap)
	d._mid(heading,CENTER-gap+10,47,gap*2-20,24,LIGHT,d.face)
	if simple:
		var over := _zone(d,"choices",Rect2(200,72,128,53))
		d.draw_polyline(PackedVector2Array([Vector2(35,106),Vector2(48,92),Vector2(58,100),Vector2(74,83)]),d.up_color,3,true)
		d._line(61,83,74,83,d.up_color,3)
		d._line(74,83,74,96,d.up_color,3)
		d._text("押涨",88,107,26,TYPE,d.face)
		d._text("单倍",151,105,17,MUTED,d.ui)
		d._right("更改押法",316,105,100,18,TYPE if over else LIGHT,d.bold)
		d._line(244,113,316,113,LIGHT if over else BRASS,1.5 if over else 1)
		d._line(28,139,328,139,Color(BRASS,0.6))
		return
	if d.reel>=0:
		var order := ("押涨" if d.side==1 else "押跌")+"    /    "+("单倍" if d.stake==1 else "双倍")
		d._mid(order,28,113,300,29,TYPE,d.face)
		var count: int = d.game.deltas.size()
		var step := 280.0/count
		for i in count:
			d._box(41+i*step,148,step-6,5,BRASS if i<=d.tick else d.FRAME)
	else:
		var active := [d.side==1,d.side==-1,d.stake==1,d.stake==2]
		for i in 4: _choice(d,i,active[i])
	var warning := "第 %d 根停手"%(q.exit+1) if q.liquidated else "亏 %d 点停手"%q.stop
	d._text(warning,29,202,17,d.HOT if q.liquidated else MUTED,d.bold if q.liquidated else d.ui,168)
	if q.fee>0: d._right("手续费 $%d"%q.fee,327,202,125,17,MUTED,d.ui)
	d._line(27,219,329,219,Color(BRASS,0.55))

static func _sealed(d: Node2D, simple: bool, h: float) -> void:
	var cy := (255.0 if simple else 295.0)+(h-520)*0.5
	var available: bool = d.game.difficulty==d.Market.STANDARD and d.checked_order.is_empty()
	if available:
		var r := Rect2(60,cy-29,236,56)
		var enabled: bool = d.can_check_order()
		var lit := enabled and _zone(d,"check_order",r)
		var ink := LIGHT if enabled else MUTED
		d._mid("每夜限一次",30,cy-45,296,17,TYPE,d.ui)
		_plate(d,r.grow(2),6,TYPE if lit else BRASS,BRASS if lit else INK)
		_plate(d,r,5,Color("39545a") if lit else Color("203e45"),Color("11232d"))
		d._mid("试算本单",80,cy+8,140,24,ink,d.bold)
		var key := Rect2(232,cy-15,32,29)
		d.draw_rect(key,ink,false,1.3)
		d._mid("V",key.position.x,cy+6,key.size.x,18,ink,d.mono)
		var hint := "只对当前委托有效" if enabled else "先落牌或取消选择"
		d._mid(hint,25,cy+56,306,17,MUTED,d.ui)
	else:
		# A brass padlock distinguishes a sealed order from a zero payout.
		var center := Vector2(CENTER,cy-28)
		d.draw_arc(center,10,PI,TAU,24,BRASS,4,true)
		_plate(d,Rect2(center-Vector2(17,1),Vector2(34,23)),3,LIGHT,BRASS)
		d.draw_circle(center+Vector2(0,8),3,INK,true,-1,true)
		d._line(center.x,center.y+8,center.x,center.y+15,INK,3)
		d._mid("收盘揭晓",25,cy+31,306,28,TYPE,d.face)
		var note := "挑战模式不提供试算" if d.game.difficulty==d.Market.CHALLENGE else "本夜已用过试算"
		d._mid(note,25,cy+58,306,17,MUTED,d.ui)
	d._line(27,h-149,329,h-149,Color(BRASS,0.55))
	if d.game.day%4==0:
		d._text("本夜查账目标",29,h-112,18,MUTED,d.ui)
		d._right("$%d"%d.game.target,327,h-111,146,24,LIGHT,d.mono)
	else:
		var repeats: int = d.game.streak+1 if d.stake==2 else 0
		d._text("下夜双倍手续费",29,h-112,18,MUTED,d.ui)
		d._right("$%d"%d.game.margin_fee(repeats),327,h-111,110,24,LIGHT,d.mono)


static func _payout(d: Node2D, q: Dictionary, simple: bool, h: float) -> void:
	if d.reel<0 and not d.quote_known():
		_sealed(d,simple,h)
		return
	var y := (207.0 if simple else 256.0)+(h-520)*0.5
	var counting: bool = d.counting()
	var amount: int = d.tally_amount() if counting else q.pnl
	d._mid("行情累计" if counting else "净收益",78,y,200,21,TYPE,d.bold)
	if not q.details.is_empty() and d.selected<0 and d.reel<0:
		var over := _zone(d,"details",Rect2(246,y-27,83,38))
		d._right("明细",303,y-1,50,17,TYPE if over else LIGHT,d.ui)
		d.draw_polyline(PackedVector2Array([Vector2(310,y-14),Vector2(317,y-7),Vector2(310,y)]),TYPE if over else BRASS,1.6,true)
	var time: float = d.clock-d.impact_at
	if d.reel>=0: time = d.reel-d.STRIKE-(d.tick if counting else q.exit+1)*d.BEAT
	var pop := 0.0 if d.calm else sin(clampf(time/(0.115 if counting else 0.21),0,1)*PI)
	var size := (81 if simple else 60)+roundi(pop*(4 if counting else 7))
	var base := y+(102 if simple else 72)
	d._mid(d._money(amount),25,base+3,306,size,SHADOW,d.mono)
	d._mid(d._money(amount),25,base,306,size,d._amount_color(amount),d.mono)
	if d.selected>=0:
		d._mid("只计已出的牌",27,base+30,302,17,MUTED,d.ui)
	elif d.reel<0 and not simple and q.extra!=0:
		var bonuses := PackedStringArray()
		for entry: Dictionary in q.details:
			if entry.name!="手续费": bonuses.append(entry.name+" "+d._money(entry.value))
		var note: String = "    ".join(bonuses) if bonuses.size()<=2 else "奖罚合计 "+d._money(q.extra)
		d._mid(note,25,base+30,306,17,LIGHT if q.extra>0 else d.HOT,d.bold)
	if counting:
		d._line(27,h-149,329,h-149,Color(BRASS,0.55))
		d._mid("第 %d 根  /  共 %d 根"%[maxi(1,d.tick+1),d.game.candles],28,h-112,300,18,MUTED,d.ui)
		return
	var audit: bool = d.game.day%4==0
	var risk: bool = q.capital<=0 or (audit and q.capital<d.game.target)
	d._line(27,h-149,329,h-149,Color(BRASS,0.55))
	d._text("收盘后",29,h-112,18,MUTED,d.ui)
	if audit:
		var result := "达标" if not risk else "差 $%d · 将出局"%(d.game.target-q.capital)
		d._mid(result,90,h-112,141,16,d.HOT if risk else LIGHT,d.bold)
	d._right("$%d"%q.capital,327,h-111,95 if audit else 205,24,d.HOT if risk else TYPE,d.mono)

static func _button(d: Node2D, h: float) -> void:
	var r := Rect2(26,h-86,304,56)
	var over: bool = d.reel<0 and _zone(d,"settle",r.grow(3))
	var cancel: bool = d.selected>=0
	var cue: bool = d.cue_target=="settle"
	_plate(d,r.grow(3),10,SHADOW,Color("342619"))
	if over and not d.calm: r.position.y-=2
	var tint := Color("fbe1a6") if over or cue else Color("edb45b")
	var dark: bool = cancel or d.reel>=0
	_plate(d,r,8,Color("465965") if dark else tint.lightened(0.31),Color("21333d") if dark else tint.darkened(0.18))
	_plate(d,r.grow(-4),6,BRASS if dark else Color("8b4b21"),Color("87592b"))
	_plate(d,r.grow(-5),5,Color("344651") if dark else tint.lightened(0.25),INK if dark else tint.darkened(0.1))
	var label := ("点击跳过" if d.reel>=0.2 else "收盘中") if d.reel>=0 else ("取消选牌" if cancel else "敲钟收盘")
	d._mid(label,36,r.get_center().y+9,284,26,TYPE if dark else INK,d.face)

static func paint(d: Node2D, q: Dictionary) -> void:
	var h: float = 520+d._offset*0.8
	var simple: bool = d._simple_ticket()
	d.draw_set_transform(ORIGIN)
	_case(d,h)
	_controls(d,q,simple)
	_payout(d,q,simple,h)
	_button(d,h)
	d.draw_set_transform_matrix(Transform2D.IDENTITY)
