extends RefCounted
## Navigation and the painted bell share one layout at every aspect ratio.
const ART = preload("res://midnight.png")
const TITLE = preload("res://masthead.png")
const FOIL := Color("e9b96f")
const LIGHT := Color("ffe2aa")
const MUTED := Color("cabc9d")
const LABELS := {"new":"开始游戏","resume":"继续游戏","daily":"每日同局"}
const TOOLS := {"help":"玩法练习","menu":"设置","quit":"退出游戏"}

static func actions(running: bool) -> Array[String]:
	var items: Array[String]=["new","daily"]
	if running: items.push_front("resume")
	return items

static func _art_rect(r: Rect2) -> Rect2:
	var scale := maxf(r.size.y/ART.get_height(),minf(r.size.x,1620)/ART.get_width())
	var size := ART.get_size()*scale
	var xy := r.get_center()-size*0.5
	xy.x=maxf(xy.x,r.end.x-size.x)
	return Rect2(xy,size)

static func background(d: Node2D,r: Rect2) -> void:
	var art := _art_rect(r)
	d.draw_rect(r,Color("030b0a"))
	d.draw_texture_rect(ART,art,false)
	if art.position.x>r.position.x or art.position.x<r.position.x-40:
		var x := maxf(art.position.x,r.position.x)
		var shadow := Color("030b0a") if art.position.x>r.position.x else Color("030b0ada")
		d.draw_polygon(PackedVector2Array([
			Vector2(x,r.position.y),Vector2(660,r.position.y),Vector2(660,r.end.y),Vector2(x,r.end.y)
		]),PackedColorArray([shadow,Color(shadow,0),Color(shadow,0),shadow]))
	if d.calm: return
	# Dust in the window light. No animation runs over the controls.
	for i in 45:
		var t: float = d.clock*(0.006+0.001*(i%5))
		var u := fposmod(i*0.371+t,1.0)
		var p := art.position+art.size*Vector2(0.375+0.36*fposmod(i*0.2351,1.0),1.0-u)
		var a := 0.31*absf(sin(i*13.5+t*132))*sin(u*PI)
		d.draw_circle(p+Vector2(13*sin(i+t*31),0),0.65+(i%4)*0.31,Color(LIGHT,a),true,-1,true)

static func _star(d: Node2D,p: Vector2,w: float,h: float,c: Color) -> void:
	d.draw_colored_polygon(PackedVector2Array([
		p-Vector2(w,0),p-Vector2(w*0.19,h*0.21),p-Vector2(0,h),
		p+Vector2(w*0.19,-h*0.21),p+Vector2(w,0),p+Vector2(w*0.19,h*0.21),
		p+Vector2(0,h),p+Vector2(-w*0.19,h*0.21)]),c)

static func _bell(d: Node2D,r: Rect2) -> void:
	var art := _art_rect(r)
	var knob := art.position+art.size*Vector2(0.6665,0.651)
	var p := art.position+art.size*Vector2(0.665,0.79)
	var k := art.size.x/1440.0
	var box := Rect2(p-Vector2(159,132)*k,Vector2(318,254)*k)
	d.zones["ring"]=box.intersection(r.grow(-2))
	var focus: bool = d.hover=="ring"
	var t: float = d.title_ring-d.STRIKE
	if focus or (t>=0 and t<=0.52):
		_star(d,knob+Vector2(18,-4)*k,10*k,(14+2*cos(d._now()*4))*k,LIGHT)
	if d.calm or t<0 or t>=0.52: return
	for i in 2:
		var u := clampf((t-i*0.09)*2.4,0,1)
		if u<=0: continue
		for side in [0.0,PI]:
			d.draw_arc(p,(137+63*sqrt(u))*k,side-0.46,side+0.46,32,Color(LIGHT,1-u),2.3*k,true)

static func _crest(d: Node2D, center: Vector2) -> void:
	d.draw_set_transform(center)
	for sign_x in [-1,1]:
		for i in 3:
			var x: float = (34+4*i)*sign_x
			var y := 4+i*5
			var end: float = (161-36*i)*sign_x
			d._line(x,y,end,y,Color(FOIL,0.9-i*0.18),1.15)
		_star(d,Vector2(175*sign_x,4),5,7,FOIL)
	for i in 17:
		var a := PI+PI*i/16
		var v := Vector2.from_angle(a)
		d.draw_line(v*29,v*(36 if i%2==0 else 32),Color(FOIL,0.75),1.2,true)
	for i in 5:
		var x := (i-2)*9
		var h: int = [6,10,17,10,6][i]
		d._line(x,11-h*1.7,x,17,FOIL,1.2)
		d._box(x-2.4,11-h*1.4,4.8,h*1.4,FOIL)
	d.draw_set_transform_matrix(Transform2D.IDENTITY)

static func _menu(d: Node2D,cx: float) -> void:
	var running: bool=d._running()
	var entries := actions(running)
	for i in entries.size():
		var id := entries[i]
		var label: String="重新开局" if running and id=="new" else LABELS[id]
		var main := i==0
		var focus: bool = d.hover==id or (not entries.has(d.hover) and d.title_index==i)
		var y: float = 416.0+i*65+14*(1-d._step(0.08+i*0.045,0.32))
		var width := 317 if main else 270
		d.zones[id]=Rect2(cx-width*0.5,y-30,width,59)
		if focus:
			var nudge := 3*sin(d._now()*3.5)
			for sign_x in [-1,1]:
				var mark := Vector2(cx+sign_x*((102 if main else 86)+nudge),y)
				_star(d,mark,9,6,FOIL)
				d.draw_line(mark+Vector2(10*sign_x,0),mark+Vector2(42*sign_x,0),Color(FOIL,0.68),1.15,true)
		d._mid(label,cx-97,y+(12 if main else 10),194,36 if main else 28,LIGHT if focus else MUTED,d.face)
		if d.hover==id and id=="resume":
			var info := "第 %02d 夜   $%d"%[d.game.day,d.game.capital]
			info+="  ·  "+d.game.setup_label()
			d._mid(info,cx-157,366,314,17,MUTED,d.bold)

static func _tool(d: Node2D,id: String,c: Vector2) -> void:
	var lit: bool = d.hover==id
	var tint := LIGHT if lit else MUTED
	d.zones[id]=Rect2(c-Vector2(26,26),Vector2(52,52))
	if lit:
		d.draw_circle(c,21,Color("dfb56b21"),true,-1,true)
		d._mid(TOOLS[id],c.x-67,c.y+47,134,16,LIGHT,d.bold)
	match id:
		"help":
			d.Preferences._icon(d,"teaching",c,tint)
		"menu":
			for i in 8:
				var v := Vector2.from_angle(TAU*i/8)
				d.draw_line(c+v*9,c+v*13,tint,4,true)
			d.draw_circle(c,8.5,tint,false,3,true)
			d.draw_circle(c,2.3,tint,true,-1,true)
		"quit":
			d.draw_arc(c,10, -1.03,PI+1.03,36,tint,2.5,true)
			d.draw_line(c+Vector2(0,-14),c+Vector2(0,0),tint,2.6,true)

static func paint(d: Node2D) -> void:
	var r: Rect2=d._bounds()
	var cx := 321.0
	var y: float = 241.0+14*(1-d._step(0,0.48))
	_crest(d,Vector2(cx,y-106))
	var stamp := Rect2(cx-252,y-61,504,123)
	d.draw_texture_rect(TITLE,Rect2(stamp.position+Vector2(3,6),stamp.size),false,Color("00000089"))
	d.draw_texture_rect(TITLE,stamp,false)
	for side in [-1,1]:
		d._line(cx+side*15,y+87,cx+side*216,y+87,Color("d6a766aa"))
	_star(d,Vector2(cx,y+87),10,6,FOIL)
	_menu(d,cx)
	for i in 3: _tool(d,TOOLS.keys()[i],Vector2(cx-74+i*74,643))
	if d.best>0 and d.hover=="ring":
		d._mid("最高 $%d    通关 %d 次"%[d.best,d.victories],cx-162,725,324,17,MUTED,d.bold)
	_bell(d,r)
	var version := "v%s"%ProjectSettings.get_setting("application/config/version")
	var p := r.end-Vector2(30,23)
	for offset in [Vector2(-1,0),Vector2(1,0),Vector2(0,-1),Vector2(0,1),Vector2(1,2)]:
		d._right(version,p.x+offset.x,p.y+offset.y,115,15,Color("090805db"),d.mono)
	d._right(version,p.x,p.y,115,15,Color("f5e6cd"),d.mono)
