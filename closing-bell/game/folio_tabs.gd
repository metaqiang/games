extends Node2D
## One engraved index on the folded map and on both open pages.
const Pix = preload("res://pixel_ui.gd")
const SIDE := Vector2(264, 54)
const ETCH := Color("30200e")
const FACE := Color("d9aa63")
var desk: Node2D
var keys := false
var last := ""

func invalidate() -> void:
	var state := str(desk.locale,desk.game.has_piles()) if keys else str(desk.locale, desk.game.has_routes(), desk.hover, desk.holding_key)
	if last == state: return
	last = state
	get_viewport().render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()

func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * 3)
	if not keys:
		_paint(self, desk, "")
		return
	# Monochrome engraving plate shared by the direction and leverage keys.
	draw_rect(Rect2(0,0,288,160),Color.BLACK)
	for i in 2:
		_print_key("押涨" if i==0 else "押跌",i*96,52,25,desk.bold)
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

static func _mark(c: Node2D, at: Vector2, map: bool, ink: Color) -> void:
	if map:
		c.draw_polyline(PackedVector2Array([at+Vector2(-9,-7),at+Vector2(0,7),at+Vector2(9,-7)]), ink, 2.1, true)
		for offset in [Vector2(0,7),Vector2(-9,-7),Vector2(9,-7)]:
			c.draw_circle(at+offset, 3.3, ink, true, -1, true)
	else:
		c.draw_rect(Rect2(at+Vector2(-5,-10),Vector2(14,17)),ink,false,2)
		c.draw_polyline(PackedVector2Array([at+Vector2(-10,-6),at+Vector2(-10,11),at+Vector2(4,11)]),ink,2)
		Pix.diamond(c, at.x+2, at.y-2, 3.5, ink)

static func _paint(c: Node2D, d: Node2D, page: String) -> void:
	var both: bool = d.game.has_routes()
	var hover: String = "map" if d.hover == "sheet" else d.hover
	var r := Rect2(Vector2.ZERO, SIDE)
	if page.is_empty(): c.draw_rect(r, ETCH)
	Pix.rounded(c,r,FACE,6,ETCH,2)
	Pix.rounded(c,r.grow(-5),Color.TRANSPARENT,3,Color("976737"),1)
	if both: c.draw_line(Vector2(132,9),Vector2(132,45),ETCH,1.6)
	for x in [12,252]:
		c.draw_circle(Vector2(x,27),3.3,ETCH)
		c.draw_line(Vector2(x-1,28),Vector2(x+1,26),FACE,1.1)
	for id in (["map","deck"] if both else ["deck"]):
		var map: bool = id=="map"
		var x := (20 if map else 138) if both else 79
		var lit: bool = hover==id or (page=="itinerary" if map else page=="deck")
		var ink := Color("872611") if lit else ETCH
		if lit:
			c.draw_line(Vector2(x+4,44),Vector2(x+102,44),ink,2.5)
		var glint:=Color("ffebb292")
		_mark(c,Vector2(x+16,28),map,glint)
		_mark(c,Vector2(x+16,27),map,ink)
		var label: String = d.tr_text("路线" if map else "牌库")
		var size := 24
		while size>11 and d.bold.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x>74: size-=1
		var at:=Vector2(x+33,27+roundi(size*.34))
		c.draw_string(d.bold,at+Vector2(.3,1.2),label,HORIZONTAL_ALIGNMENT_CENTER,74,size,glint)
		c.draw_string(d.bold,at,label,HORIZONTAL_ALIGNMENT_CENTER,74,size,ink)

static func pages(d: Node2D) -> void:
	if d.screen!="trade" or not d.game.has_routes(): return
	var at := Vector2(882,72)
	d.draw_set_transform(at)
	_paint(d,d,d.overlay)
	d.draw_set_transform_matrix(Transform2D.IDENTITY)
	var other := "deck" if d.overlay=="itinerary" else "map"
	d.zones[other] = Rect2(at+Vector2(132 if other=="deck" else 0,0),Vector2(132,54))
	d.key_caps[other] = true
