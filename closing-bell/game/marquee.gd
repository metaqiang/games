extends RefCounted
## The closing auction. The brass bell in the painting is a working control.
const DEALER = preload("res://dealer.png")
const DAWN = preload("res://daybreak.png")
const TYPE = preload("res://wordmark.png")
const Finbone = preload("res://finbone.gd")
const Pix = preload("res://pixel_ui.gd")
const Epiphany = preload("res://epiphany.gd")
const FOIL := Color("ffd56e")
const LIGHT := Color("fff7dc")
const INK := Color("101e39")
const LABELS := {"new": "开始游戏", "resume": "继续游戏", "archive": "收藏图鉴"}
static var _studio_fish: ImageTexture

static func actions(running: bool) -> Array[String]:
	var items: Array[String] = ["new", "archive"]
	if running: items.push_front("resume")
	return items

static func ending(d: Node2D, r: Rect2, dawn: bool) -> void:
	var w := r.size.y * DEALER.get_width() / DEALER.get_height()
	var plate := Rect2(r.end.x - w + maxf(0, w - r.size.x) * 0.20, r.position.y, w, r.size.y)
	d.draw_texture_rect(DAWN if dawn else DEALER, plate, false)
	var veil := Color("031819")
	var x := maxf(plate.position.x + 135.0, r.position.x + 530.0)
	d.draw_polygon(PackedVector2Array([r.position, Vector2(x, r.position.y), Vector2(x, r.end.y), Vector2(r.position.x, r.end.y)]),
			PackedColorArray([veil, Color(veil, 0), Color(veil, 0), veil]))

# Camera window in normalized illustration coordinates, shared by the shader
# and interactions. Preserve the bell, skyline and space for the left menu.
static func crop(view: Vector2) -> Vector4:
	var ratio := view.aspect() / (16.0 / 9.0)
	var w := clampf(ratio, .80, 1.)
	var h := clampf(1./ratio, .74, 1.)
	return Vector4((1.-w)*.68, (1.-h)*.58, w, h)

static func _hall(d: Node2D, t: float) -> void:
	var size: Vector2 = d.viewport_size()
	var uv := crop(size)
	var plate := size / Vector2(uv.z, uv.w)
	var origin: Vector2 = -d.position - plate*Vector2(uv.x, uv.y)
	var center := origin + Vector2(.735,.596)*plate
	var glint := origin + Vector2(.816,.49)*plate
	var bell := Rect2(origin + Vector2(.574,.427)*plate, Vector2(.323,.4)*plate)
	d.zones["ring"] = bell
	var shape := Rect2(origin + Vector2(.693,.34)*plate,Vector2(.085,.087)*plate)
	d.zones["knob"] = shape
	# Dust in the shaft of light. No simulated motion in reduced-motion mode.
	for i in 56:
		var x := .426+fposmod(i*.2617 + .014*sin(t*.41 + i),.55)
		var y := fposmod(i*i*.17341-t*(.009+.002*(i%4)), .86)
		var point := (origin + Vector2(x,y)*plate).round()
		var side := 3 if i % 4 == 0 else 2
		d.draw_rect(Rect2(point,Vector2.ONE*side), Color(LIGHT,.34+.27*sin(t+i*1.77)))
	var focus: bool = d.hover in ["ring","knob"] or d.moon_link >= 0
	var sparkle := (1.0 if focus else 0.32) * (.75+.25*sin(t*3.7))
	Pix.star(d, glint.x, glint.y, 12*sparkle, 23*sparkle, LIGHT)
	var hit: float = d.title_ring - d.STRIKE
	if hit > 0 and hit < 0.49 and not d.calm:
		d.draw_arc(center, 58+358*sqrt(hit),0,TAU,96,Color(FOIL,.92-1.84*hit),2,true)
	# An optional crescent embossed in the upper corner links to the bell.
	var moon := Vector2(53, 48)-d.position
	d.zones["moon"] = Rect2(moon-Vector2.ONE*27,Vector2.ONE*54)
	var lit: bool = d.hover == "moon" or d.moon_link >= 0
	Pix.disc(d, moon.x, moon.y, 14, LIGHT if lit else Color(FOIL,.74))
	Pix.disc(d, moon.x+6, moon.y-6, 12, Color("071227"))
	if lit: Pix.star(d, moon.x+10, moon.y-9, 3, 6, LIGHT)
	if d.moon_link >= 0:
		var goal := moon.lerp(center, 1.0 if d.calm else smoothstep(0., .45, d.moon_link))
		d.draw_line(moon, goal, Color(FOIL,.72),1.5,true)
		Pix.star(d, goal.x, goal.y, 9, 12, LIGHT)

static func _language(d: Node2D, center: Vector2) -> void:
	var r := Rect2(center-Vector2(106,26),Vector2(212,52))
	d.zones["language"] = r
	d.key_caps["language"]=true
	var dy := 1. if d.holding_key and d.press_key=="language" else 0.
	var ink: Color = FOIL if d.hover == "language" else LIGHT
	var text:String=d.Languages.NAMES[d.Languages.CODES.find(d.locale)]
	var width:=minf(150.,d.bold.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x+4.)
	var globe := center + Vector2(-width*.5-7,dy)
	d.draw_circle(globe, 12, ink, false, 1.6, true)
	d.draw_set_transform(globe, 0, Vector2(.49,1))
	d.draw_circle(Vector2.ZERO, 12, ink, false, 2, true)
	d.draw_set_transform_matrix(Transform2D.IDENTITY)
	d.draw_line(globe-Vector2(12,0),globe+Vector2(12,0),ink,1.6,true)
	d._mid(text,globe.x+23,center.y+7+dy,width,19,ink,d.bold)

static func _menu(d: Node2D, cx: float) -> void:
	var running: bool = d._running()
	var entries := actions(running)
	var y: float = (353. if running else 386.) - d._offset*.15
	var step := 77. if running else 85.
	for i in entries.size():
		var id := entries[i]
		var selected: bool = d.title_index == i
		var label: String = "重新开局" if running and id == "new" else LABELS[id]
		var r := Rect2(cx-172, y-32, 344, 64)
		d.zones[id] = r
		var dy := 0.0
		if selected:
			dy = Pix.key(d,id,r,Pix.BRASS,9,true)
			for sign_x: int in [-1,1]:
				var x := cx + 143*sign_x
				# Echo the three price bars embossed on the case.
				for j in 3:
					var h := 7. if j==1 else 3.5
					d.draw_rect(Rect2(x+(j-1)*5,y+dy-h,2,2*h),INK)
		else:
			# Keep the other destinations on the same bank of keys.
			dy = Pix.key(d,id,r,Color("1c324e"),9)
		if id == "resume":
			d._mid(label,cx-151,y+1+dy,302,24,INK if selected else LIGHT,d.face)
			d._mid("第 %02d 夜    ·    $%d" % [d.game.day, d.game.capital],cx-144,y+21+dy,288,16,INK if selected else FOIL,d.bold)
		else:
			d._mid(label,cx-136,y+10+dy,272,27,INK if selected else LIGHT,d.face)
		y += step
	y = 674. + d._offset*.24
	_language(d, Vector2(cx, y))
	for i in 2:
		var id := "help" if i==0 else "menu"
		var p := Vector2(cx+(-144 if i==0 else 144),y)
		var ink := FOIL if d.hover == id else LIGHT
		var r := Rect2(p-Vector2(27,26), Vector2(54,52))
		d.zones[id] = r
		p.y += Pix.key(d,id,r,Pix.HOLLOW,9)
		if i == 0: d.Preferences._icon(d, "teaching", p, ink)
		else: Pix.gear(d,p,ink)
		if d.hover == id: d._mid("玩法练习" if i == 0 else "设置",p.x-92,y+59,184,18,LIGHT,d.bold)

static func paint(d: Node2D) -> void:
	var r: Rect2 = d._bounds()
	var cx := maxf(r.position.x+320, r.position.x+.221*r.size.x)
	var mark := Rect2(cx-303, 102-d._offset*.52,606,202)
	_hall(d,d._now())
	d.zones["deal"] = mark.grow(-8)
	d.draw_texture_rect(TYPE,mark,false)
	_menu(d,cx)
	if _studio_fish == null: _studio_fish = ImageTexture.create_from_image(Finbone.fish())
	var p := Vector2(r.position.x+47,r.end.y-48)
	var ink := Color("f6e4c5c8")
	d.draw_texture_rect(_studio_fish, Rect2(p, Vector2(23,23)),false,ink)
	d._text("Finbone   /   v%s" % ProjectSettings.get_setting("application/config/version"), p.x+34,p.y+17,14,ink,d.ui)
	Epiphany.paint_seal(d,r)

static func companion(d: Node2D) -> void:
	if d.overlay == "menu": _language(d, Vector2(1074,722))
