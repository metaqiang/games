extends RefCounted

## The sheet uses the menu artwork. Only the open sheet owns pointer input.
const INK := Color("12282d")
const MID := Color("574d3a")
const EDGE := Color("a37a466c")
const TEAL := Color("095851")
const VERMILION := Color("9c3925")
const IVORY := Color("ffefca")

static func _icon(d: Node2D, which: String, c: Vector2, color: Color) -> void:
	d.draw_set_transform(c)
	match which:
		"mute":
			d.draw_colored_polygon(PackedVector2Array([
				Vector2(-15,-5),Vector2(-9,-5),Vector2(0,-13),
				Vector2(0,13),Vector2(-9,5),Vector2(-15,5)
			]),color)
			for i in 2:
				d.draw_arc(Vector2.ZERO,8+i*6,-0.8,0.8,16,color,2.3,true)
		"music":
			d._line(-6,7,-6,-10,color,2.6)
			d._line(10,3,10,-14,color,2.6)
			d._line(-6,-9,10,-13,color,4.7)
			d.draw_circle(Vector2(-10,8),5,color)
			d.draw_circle(Vector2(6,5),5,color)
		"full":
			for v in [Vector2(-1,-1),Vector2(-1,1),Vector2(1,-1),Vector2(1,1)]:
				d._line(v.x*5,v.y*11,v.x*14,v.y*11,color,2.6)
				d._line(v.x*13,v.y*11,v.x*13,v.y*3,color,2.6)
		"calm":
			for i in 3:
				var a := -9.0+i*9
				d.draw_polyline(PackedVector2Array([Vector2(a-4,9),Vector2(a+3,0),Vector2(a-4,-9)]),Color(color,0.4+0.3*i),2.9,true)
		"teaching":
			for s in [-1,1]:
				d.draw_polyline(PackedVector2Array([Vector2(0,-9),Vector2(5*s,-12),Vector2(14*s,-12),Vector2(14*s,10),Vector2(6*s,10),Vector2(0,13),Vector2(0,-9)]),color,2,true)
			d._line(-10,-5,-5,-5,color,2)
			d._line(5,-5,10,-5,color,2)
		"palette_toggle":
			for s in [-1,1]:
				d.draw_polyline(PackedVector2Array([Vector2(-13*s,-5*s),Vector2(13*s,-5*s),Vector2(6*s,-12*s)]),color,2.8,true)
	d.draw_set_transform_matrix(Transform2D.IDENTITY)

static func _row(d: Node2D,id: String,text: String,y: float) -> bool:
	var lit: bool = d.hover==id
	var r := Rect2(119,y-27,531,55)
	d.zones[id] = r
	if lit: d._wash(r,Color("fff3ceee"),2)
	_icon(d,id,Vector2(151,y),VERMILION if lit else INK)
	d._text(text,189,y+8,24,INK,d.bold)
	d._line(130,y+29,634,y+28,EDGE,1.2)
	return lit

static func _switch(d: Node2D,id: String, text: String, state: bool, y: float, shortcut: String) -> void:
	var lit := _row(d,id,text,y)
	var x := 131.0
	if shortcut!="":
		d._mid(shortcut,x+292,y+6,55,17,MID,d.mono)
	d._right("开" if state else "关",x+414,y+7,47,20,TEAL if state else MID,d.bold)
	var p := Vector2(x+445,y)
	var col := TEAL if state else Color("8a806b")
	d._box(p.x,p.y-15,42,30,col)
	for j in 2: d.draw_circle(p+Vector2(42*j,0),15,col,true,-1,true)
	var u := 1.0 if state else 0.0
	if d.last_switch==id and not d.calm:
		u = lerpf(1-u,u,smoothstep(0,0.16,d.clock-d.switched_at))
	var knob := p + Vector2(42*u,0)
	d.draw_circle(knob+Vector2(0,1),12.5,Color("00000052"),true,-1,true)
	d.draw_circle(knob,12,IVORY,true,-1,true)
	if lit: d.draw_circle(knob,5,VERMILION,true,-1,true)

static func _sheet(d: Node2D, title: String, extra: float = 0) -> float:
	var h: float = d._offset*0.42
	# Single sheet with offset backing paper, a punched stub and a torn edge.
	var a: float = 1 if d.calm else smoothstep(0,0.24,d.clock-d.menu_opened)
	var y := 98.0-extra*0.5+(1-a)*20-h*0.32
	var body := Rect2(76,y,616,614+extra)
	d._wash(Rect2(81,y+10,618,612+extra),Color("875932"),5)
	d._wash(Rect2(65,y+6,616,615+extra),Color("d0b484"),4)
	d._paper(body,Color("f7deb0"))
	d._line(95,y+9,94,body.end.y-12,Color("b4472e87"),1.6)
	d._line(100,y+8,98,body.end.y-12,Color("b4472e59"),1.3)
	d._text(title,131,y+87,52,INK,d.face,355)
	var lit: bool = d.hover=="close"
	d.zones["close"]=Rect2(497,y+33,158,63)
	d._right("返回",569,y+74,74,19,VERMILION if lit else MID,d.bold)
	d._wash(Rect2(581,y+49,56,34),VERMILION if lit else INK)
	d._mid("Esc",581,y+72,56,16,IVORY,d.mono)
	d._line(130,y+115,638,y+113,INK,2.3)
	d._line(132,y+120,634,y+118,EDGE,1)
	for i in 48:
		var x := 86.0+i*12.65
		d._line(x,y+483,x+6,y+482,Color("825e3a99"),1.5)
	for x in [76,692]:
		d.draw_circle(Vector2(x,y+482),9,Color("122328"),true,-1,true)
	return y

static func _candle(d: Node2D,x: float,top: float,w: float,h: float,color: Color) -> void:
	var wick := w*0.38
	d._line(x,top-wick,x,top+h+wick,color,maxf(1.5,w*0.08))
	d._wash(Rect2(x-w/2,top,w,h),color,w*0.048)
	if w>20:
		d._line(x-w/2+3,top+3,x+w/2-3,top+1,Color("fff9e499"),1.6)
		for i in 4:
			var xx := x-w/2+6+9*i
			d._line(xx,top+10,xx+3,top+h-5,Color("071b212a"),1.5)

static func _label(green: bool) -> String:
	return "绿涨红跌" if green else "红涨绿跌"

static func _palette_row(d: Node2D,y: float) -> void:
	var lit := _row(d,"palette_toggle","涨跌颜色",y)
	var green: bool = d.green_up
	d._wash(Rect2(461,y-22,172,44),TEAL if lit else INK,1.6)
	_candle(d,486,y-9,10,19,d.COOL if green else d.HOT)
	_candle(d,503,y-8,10,13,d.HOT if green else d.COOL)
	d._mid(_label(green),519,y+7,104,21,IVORY,d.bold)

static func paint(d: Node2D) -> void:
	var home: bool = d.screen=="title"
	var y := _sheet(d,"设置",0 if home else 72)
	if not home:
		d._text(d.game.setup_label(),267,y+82,20,MID,d.bold,218)
	var full: bool = DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN,DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	_switch(d,"mute","全部声音",not d.muted,y+149,"M")
	_switch(d,"music","背景音乐",d.music_on,y+207,"")
	_switch(d,"full","全屏显示",full,y+265,"F")
	_switch(d,"calm","减少动态效果",d.calm,y+323,"")
	_switch(d,"teaching","前四夜引导",d.teaching,y+381,"G")
	_palette_row(d,y+439)
	var row := y+(517 if home else 509)
	var style := "chosen" if home else "paper"
	d._button("controls","操作说明",130,row,160,58,style,21)
	d._button("help","玩法练习   H",304,row,160,58,style,21)
	var exit_x := 478.0
	if not home:
		d._button("deck","牌库",478,row,160,58,style,21)
		row += 80
		exit_x = 430
		d._button("title","保存并返回首页",130,row,281,61,"chosen",21)
	var exit_lit: bool = d.hover=="quit"
	var exit_rect := Rect2(exit_x,row,638-exit_x,60)
	d.zones["quit"] = exit_rect
	d._mid("退出游戏",exit_x,row+37,exit_rect.size.x,21,VERMILION if exit_lit else MID,d.bold)
	if exit_lit:
		var cx := exit_rect.get_center().x
		d._line(cx-48,row+47,cx+48,row+45,VERMILION,2)

## Both quotes are identical so the choice changes only the colour convention.
static func _sample(d: Node2D,x: float,y: float,green: bool) -> void:
	var id := "green_up" if green else "red_up"
	var lit: bool = d.hover==id
	var up: Color = d.COOL if green else d.HOT
	var down: Color = d.HOT if green else d.COOL
	d.zones[id] = Rect2(x,y,241,288)
	if lit and not d.calm: y -= 4
	d._paper(Rect2(x,y,241,288),INK)
	d._wash(Rect2(x+4,y+202,233,82),d.GOLD if lit else IVORY,1.7)
	d._line(x+20,y+135,x+62,y+135,d.FRAME,1.6)
	d._line(x+91,y+56,x+149,y+56,d.FRAME,1.6)
	d._line(x+179,y+115,x+221,y+115,d.FRAME,1.6)
	_candle(d,x+76,y+56,40,79,up)
	_candle(d,x+164,y+56,40,59,down)
	d._mid("+4",x+36,y+186,80,26,up,d.mono)
	d._mid("−3",x+124,y+186,80,26,down,d.mono)
	d._wash(Rect2(x+26,y+226,34,34),INK)
	d._mid("2" if green else "1",x+26,y+250,34,20,IVORY,d.mono)
	d._mid(_label(green),x+69,y+254,146,31,INK,d.face)

static func palette(d: Node2D) -> void:
	var y := _sheet(d,"选择涨跌颜色")
	_sample(d,130,y+154,false)
	_sample(d,397,y+154,true)
	d._mid("可在设置中更改",130,y+553,508,23,MID,d.ui)
