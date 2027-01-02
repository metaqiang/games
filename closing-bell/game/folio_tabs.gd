extends Node2D
## The two small printing plates on the left of the desk.
const CITY := preload("res://financial_district.png")
var desk: Node2D
var keys := false
var last := ""

func invalidate() -> void:
	var state := str(desk.locale,desk.game.has_piles()) if keys else str(desk.locale,desk.controls.pad)
	if last == state: return
	last = state
	get_viewport().render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()

func _draw() -> void:
	if not keys:
		_map()
		return
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * 3)
	# Monochrome engraving plate shared by the direction and leverage keys.
	draw_rect(Rect2(0,0,288,160),Color.BLACK)
	for i in 2:
		_print_key("押涨" if i==0 else "押跌",i*96,54,25,desk.bold)
	for i in 3:
		if i==2 and not desk.game.has_piles():
			_print_key("–",192,132,24,desk.mono)
			break
		var rate:=1<<i
		_print_key("×%d"%rate,i*96,126,26,desk.mono)
		_print_key("$%d/点"%rate,i*96,148,19,desk.bold)

func _print_key(source:String, x:int, y:int, size:int, font:Font)->void:
	var label:String=desk.tr_text(source)
	while size>11 and font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x>86: size-=1
	draw_string(font,Vector2(x+5,y),label,HORIZONTAL_ALIGNMENT_CENTER,86,size,Color.WHITE)

func _map() -> void:
	var stock:=Rect2(0,0,720,390)
	var ink:=Color("402718")
	draw_rect(stock,Color("edc681"))
	draw_texture_rect_region(CITY,stock.grow(-17),Rect2(314,146,969,556),Color(1.,1.,1.,.68))
	draw_rect(stock.grow(-16),ink,false,3.)
	draw_rect(stock.grow(-24),ink,false,1.5)
	# A single winding survey trace and a small compass rose on the fold.
	var trail:=PackedVector2Array([Vector2(56,310),Vector2(198,264),Vector2(284,298),
		Vector2(369,182),Vector2(484,214),Vector2(589,89)])
	draw_polyline(trail,Color("fad99a"),13.,true)
	for i in trail.size()-1:
		draw_dashed_line(trail[i],trail[i+1],Color("862817"),8.,18.,true,true)
	var centre:=Vector2(593,285)
	draw_circle(centre,56,Color("ecd192"))
	draw_circle(centre,51,ink,false,4.,true)
	for i in 8:
		var tip:=Vector2.from_angle(i*TAU/8.)
		var side:=tip.orthogonal()*11.
		draw_colored_polygon([centre-side,centre+tip*(68. if i%2==0 else 37.),centre+side],ink)
	draw_circle(centre,9,Color("f1ce91"))
	for x in [240,480]:
		draw_line(Vector2(x-3,0),Vector2(x-3,390),Color("4d281449"),6.)
		draw_line(Vector2(x+2,0),Vector2(x+2,390),Color("ffebb78a"),4.)
	var label:String=desk.tr_text("行程")
	var size:=88
	while size>27 and desk.face.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x>210: size-=2
	draw_rect(Rect2(45,44,310,125),Color("f1d395"))
	draw_rect(Rect2(49,48,302,117),ink,false,3.)
	draw_string(desk.face,Vector2(60,107+size*.34),label,HORIZONTAL_ALIGNMENT_CENTER,210,size,ink)
	draw_string(desk.mono,Vector2(275,126),"↓" if desk.controls.pad else "R",HORIZONTAL_ALIGNMENT_CENTER,60,51,Color("8e2d18"))
