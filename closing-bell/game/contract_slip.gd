extends Node2D
## Carbon copy on the brass rest. Redraw the paper only when the type changes.
var desk: Node2D
var last := ""
var offered := false
var met := false
const INK := Color("301b10")
const OXBLOOD := Color("791e10")
const RULE := Color("926336")

func invalidate(visible_offer:bool,fulfilled:bool)->void:
	offered=visible_offer
	met=fulfilled
	var g=desk.game
	var state:=str([desk.locale,g.day,g.contract,g.signed_contract,g.bounty_active,
			g.used.is_empty(),offered,met,desk.hover=="contract"])
	if last==state: return
	last=state
	get_viewport().render_target_update_mode=SubViewport.UPDATE_ONCE
	queue_redraw()

func _line(label:String,r:Rect2,size:int,font:Font,col:Color)->void:
	var text:String=desk.tr_text(label).replace("\n"," ")
	while size>13 and font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x>r.size.x: size-=1
	draw_string(font,r.position+Vector2(0,size*.34),text,HORIZONTAL_ALIGNMENT_CENTER,r.size.x,size,col)

func _draw()->void:
	var g=desk.game
	var sheet:=Rect2(0,0,420,284)
	draw_rect(sheet,Color("ebd6ac"))
	draw_rect(sheet.grow(-10.),RULE,false,2.)
	draw_rect(sheet.grow(-15.),RULE,false,1.)
	_line("Nº  %02d"%g.day,Rect2(24,38,95,0),19,desk.mono,RULE)
	_line("1989",Rect2(302,38,95,0),19,desk.mono,RULE)
	draw_line(Vector2(24,56),Vector2(396,56),RULE,1.5)
	if offered:
		var c:Dictionary=g.contract
		var prize:int=c.reward+(g.BOUNTY_PRIZE if g.bounty_active else 0)
		_line("密约",Rect2(104,38,212,0),25,desk.face,OXBLOOD)
		var body:=TextParagraph.new()
		body.width=364.
		body.alignment=HORIZONTAL_ALIGNMENT_CENTER
		body.break_flags=TextServer.BREAK_MANDATORY|TextServer.BREAK_WORD_BOUND|TextServer.BREAK_ADAPTIVE
		var text:String=desk.tr_text(c.rule)
		for size in range(36,14,-1):
			body.clear()
			body.add_string(text,desk.face,size)
			if body.get_size().y<=83.: break
		body.draw(get_canvas_item(),Vector2(28,101-body.get_size().y*.5),INK)
		var amounts:String=desk.tr_text("出 1 张")+"    +$%d / −$%d"%[prize,c.penalty]
		_line(amounts,Rect2(25,166,370,0),30,desk.bold,OXBLOOD)
		draw_line(Vector2(26,192),Vector2(394,192),RULE,1.6)
		var action:="撤约" if g.signed_contract else "签约"
		var ink:=OXBLOOD if desk.hover=="contract" else INK
		if not g.used.is_empty():
			action="已履约" if met else "未履约"
			ink=Color("204332") if met else OXBLOOD
		var x:=160. if g.signed_contract else 210.
		draw_line(Vector2(x-106,252),Vector2(x+106,252),ink,2.)
		_line(action,Rect2(x-105,223,210,0),34,desk.face,ink)
		if not g.signed_contract:
			for side in [-1,1]:
				var center:=Vector2(x+side*125,225)
				draw_colored_polygon(PackedVector2Array([center+Vector2(side*8,8),
					center+Vector2(side*8,-8),center-Vector2(side*4,0)]),ink)
	else:
		for row in 9:
			draw_line(Vector2(24,74+row*22),Vector2(396,74+row*22),RULE,1.)
		for x in [86,263,330]:
			draw_line(Vector2(x,56),Vector2(x,256),RULE,1.6)
	draw_texture_rect(preload("res://hand.gd")._grain(),sheet,false)
