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
			not g.has_played(),offered,met,desk.hover=="contract"])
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
		var hovered: bool = desk.hover == "contract" and not g.has_played()
		var seal_center := Vector2(345., 229.)
		# Dotted notary baseline for the signature block.
		for step in range(28, 290, 9):
			draw_line(Vector2(step, 250), Vector2(minf(step + 4., 290.), 250), Color(RULE, .55), 1.3)
		if not g.signed_contract:
			# Dashed wax-seal imprint target aligned with the 3D seal mesh.
			var ring_col := OXBLOOD if hovered else Color(RULE, .78)
			if hovered:
				draw_circle(seal_center, 27., Color(OXBLOOD, .19), true, -1., true)
				draw_circle(seal_center, 18., Color(OXBLOOD, .32), false, 1.2, true)
			for seg in 16:
				var a0 := TAU * seg / 16.
				var a1 := a0 + TAU * .034
				draw_arc(seal_center, 28., a0, a1, 5, ring_col, 1.8 if hovered else 1.4, true)
			draw_circle(seal_center, 21., Color(ring_col, .52), false, 1., true)
			# Small engraved cross-nib mark inside the target.
			for s in [-1., 1.]:
				draw_line(seal_center + Vector2(-7. * s, -7.), seal_center + Vector2(7. * s, 7.), Color(ring_col, .58 if hovered else .36), 1.4, true)
			var ink := OXBLOOD if hovered else INK
			_line("签约", Rect2(28, 224, 260, 0), 33, desk.face, ink)
		else:
			# Fountain-pen signature flourish across the ledger baseline.
			var sig := PackedVector2Array([
				Vector2(48, 246), Vector2(64, 222), Vector2(76, 242), Vector2(96, 219),
				Vector2(114, 241), Vector2(138, 229), Vector2(158, 243), Vector2(194, 232),
				Vector2(236, 239), Vector2(274, 234)
			])
			draw_polyline(sig, Color("26140c", .84), 2.3, true)
			draw_line(Vector2(60, 247), Vector2(262, 241), Color("26140c", .42), 1.2, true)
			if not g.has_played():
				if hovered:
					for seg in 16:
						var a0 := TAU * seg / 16.
						draw_arc(seal_center, 31., a0, a0 + TAU * .03, 4, OXBLOOD, 1.7, true)
				_line("撤约", Rect2(28, 212, 256, 0), 22, desk.bold, OXBLOOD if hovered else Color(RULE, .85))
			else:
				var stamp_col := Color("1f4a36") if met else OXBLOOD
				var stamp_text := "已履约" if met else "未履约"
				draw_set_transform(Vector2(158., 228.), -0.055)
				var box := Rect2(-78., -20., 156., 40.)
				draw_rect(box, Color(stamp_col, .08))
				draw_rect(box, stamp_col, false, 2.2, true)
				draw_rect(box.grow(-4.), Color(stamp_col, .72), false, 1., true)
				_line(stamp_text, Rect2(-72., 2., 144., 0), 26, desk.face, stamp_col)
				draw_set_transform_matrix(Transform2D.IDENTITY)
	else:
		for row in 9:
			draw_line(Vector2(24,74+row*22),Vector2(396,74+row*22),RULE,1.)
		for x in [86,263,330]:
			draw_line(Vector2(x,56),Vector2(x,256),RULE,1.6)
	draw_texture_rect(preload("res://hand.gd")._grain(),sheet,false)
