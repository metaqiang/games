extends RefCounted
## The trading room shares one flat enamel finish. Preserve the legacy grid
## helpers for the printed symbols on cards and the paper tape.
const PX := 3.0
const INK := Color("101912")
const PEARL := Color("fff2d1")
const SOFT := Color("cfc5aa")
const HOLLOW := Color("0b1511")
const CAP := Color("1b211a")
const BRASS := Color("e7bb76")
const RIM := Color("b58a4b")
const GILT := Color("ffd997")
const KEY_FACE := Color("141813")
const KEY_HOT := Color("3b2c18")
static var _grain: ImageTexture

# Generate the leather once. Its local seed must never advance the run RNG.
static func _leather() -> ImageTexture:
	if _grain == null:
		var random := RandomNumberGenerator.new()
		random.seed = 871102
		var image := Image.create(128,128,false,Image.FORMAT_RGBA8)
		for y in 128:
			for x in 128:
				var value := random.randf() - 0.5
				image.set_pixel(x,y,Color(Color("e2c98b"),value * 0.066) if value > 0 else Color(Color.BLACK,-value * 0.28))
		_grain = ImageTexture.create_from_image(image)
	return _grain

static func enamel(d: CanvasItem, rect: Rect2) -> void:
	rounded(d, rect, Color("0b110e"), 12, Color("835d34"), 2, 16)
	rounded(d, rect.grow(-5), Color("11251c"), 8, RIM, 1)
	d.draw_texture_rect(_leather(), rect.grow(-9), true)
	rounded(d, rect.grow(-13), Color.TRANSPARENT, 3, Color("d7ab655e"))
	for u in [-1,1]:
		for v in [-1,1]:
			var corner := rect.get_center() + (rect.size * 0.5 - Vector2(13,13)) * Vector2(u,v)
			d.draw_circle(corner, 7, Color("402716"), true, -1, true)
			d.draw_circle(corner, 5, BRASS, true, -1, true)
			d.draw_line(corner+Vector2(-3,3),corner+Vector2(3,-3),Color("51331d"),1.5,true)

# Direction is already encoded in the signed value and color. A solid body
# keeps thin candles readable at fractional display scales.
static func candle(d: Node2D, body: Rect2, base: Color, _negative: bool, _faded := false) -> void:
	d.draw_rect(body, base)


static func snap(v: float) -> float:
	return roundf(v / PX) * PX

static func snap_vec(p: Vector2) -> Vector2:
	return Vector2(snap(p.x), snap(p.y))

static func snap_rect(r: Rect2) -> Rect2:
	var x0 := snap(r.position.x)
	var y0 := snap(r.position.y)
	var x1 := snap(r.end.x)
	var y1 := snap(r.end.y)
	return Rect2(x0, y0, maxf(PX, x1 - x0), maxf(PX, y1 - y0))

# Reuse the same antialiased contour for paper stock, keys and inlaid wells.
# Cache by finish only. A translated label or a stretched window costs no new style.
static var _styles: Dictionary = {}

static func rounded(d: CanvasItem, r: Rect2, fill: Color, radius: float, border: Color = Color.TRANSPARENT, stroke: float = 1.0, shadow: float = 0.0) -> void:
	var corner := clampi(roundi(radius), 0, floori(minf(r.size.x, r.size.y) * 0.5))
	var weight := roundi(stroke) if border.a > 0.0 else 0
	var key := [fill, corner, border, weight, shadow]
	var style: StyleBoxFlat = _styles.get(key)
	if style == null:
		style = StyleBoxFlat.new()
		style.bg_color = fill
		style.set_corner_radius_all(corner)
		style.corner_detail = clampi(corner, 3, 12)
		style.anti_aliasing = true
		style.anti_aliasing_size = 0.8
		if weight > 0:
			style.border_color = border
			style.set_border_width_all(weight)
		if shadow > 0:
			style.shadow_color = Color("020704b6")
			style.shadow_size = ceili(shadow)
			style.shadow_offset = Vector2(0, shadow * 0.54)
		if _styles.size() >= 192: _styles.clear()
		_styles[key] = style
	d.draw_style_box(style, r)

# Backing for a legacy ledger page. Keep small windows and large sheets in
# the same palette, without a gradient mesh or shader.
static func satin(d: CanvasItem, r: Rect2, radius: float, _top: Color, _bottom: Color) -> void:
	rounded(d, r, Color("11251c"), radius)
	d.draw_texture_rect(_leather(), r.grow(-9), true)

# The label and boundary travel together, the target never moves. Bright caps
# are reserved for selected controls whose existing labels are in dark ink.
static func key(d: Node2D, id: String, r: Rect2, color: Color, radius: float = 7.0, active: bool = false) -> float:
	d.key_caps[id] = true
	var hot: bool = d.hover == id
	var lit: bool = hot or (d.cue_target == id and not id.is_empty())
	var travel := 0.0
	if d.press_key == id:
		if d.holding_key: travel = 1.0 if hot else 0.0
		else: travel = 1.0 - smoothstep(0.035, 0.145, d.clock - d.key_at)
	var offset := 0.0 if d.calm else travel * 1.5
	var bright := color.get_luminance() > 0.36
	var shade := KEY_HOT if lit or active else KEY_FACE
	if bright: shade = GILT if lit else BRASS
	if travel > 0.5: shade = shade.darkened(0.14)
	var face := Rect2(r.position + Vector2(0,offset),r.size)
	var rim := GILT if lit or active else RIM
	var plaque:=r.size.y>=48. and r.size.x>=138.
	rounded(d,face,shade,minf(4 if plaque else 6,radius),rim,2 if lit else 1)
	if plaque:
		var foil:=Color("583b1d85") if bright else Color("c69c594c")
		rounded(d,face.grow(-4.),Color.TRANSPARENT,2.,foil)
		d.draw_texture_rect(_leather(),face.grow(-5.),true,Color(1.,1.,1.,.57))
	return offset

# All labelled commands use the same geometry, including older "bare" links.
# Reserve room for the focus marker only if the button can afford it.
static func button(d: Node2D, id: String, label: String, r: Rect2, style: String = "", size: int = 20) -> void:
	d.zones[id] = r
	var focus: bool = d.hover == id or (d.cue_target == id and not id.is_empty())
	var primary := style in ["action","active","paper"]
	var selected := style == "chosen"
	var dy := key(d,id,r,BRASS if primary else KEY_FACE,7,selected)
	var ink := INK if primary else (PEARL if focus else Color("f7e6c3"))
	var center := r.get_center()+Vector2(0,dy)
	var marker := r.size.x >= 208 and not primary
	var pad := 28.0 if marker else 9.0
	if (focus or selected) and marker:
		var p := Vector2(r.position.x + 17.0, center.y)
		d.draw_colored_polygon(PackedVector2Array([p+Vector2(0,-5),p+Vector2(5,0),p+Vector2(0,5),p+Vector2(-5,0)]),GILT)
	var text_width := r.size.x - 2.0*pad
	var font: Font = d.face if r.size.y >= 56 and r.size.x >= 150 else d.bold
	# Show Esc as a keycap on the generous footer, and keep short compact
	# dialog labels translatable as a single string in every language.
	if label.ends_with("  Esc") and r.size.x >= 240:
		var action: String = d.tr_text(label).trim_suffix("Esc").strip_edges()
		var span := minf(text_width - 64,font.get_string_size(action,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x + 4)
		var start := center.x - 0.5 * (span + 62)
		d._mid(action,start,center.y + size * 0.35,span,size,ink,font)
		var box := Rect2(start + span + 14, center.y-13,48,26)
		rounded(d,box,KEY_FACE,3,Color("987244"))
		d._mid("Esc",box.position.x,center.y + 6,box.size.x,16,BRASS,d.ui)
		return
	var length := font.get_string_size(d.tr_text(label),HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	var height := floori(minf(size,size * text_width / maxf(1,length)))
	d._mid(label,r.position.x+pad,center.y+height*0.35,text_width,size,ink,font)

static func panel(d: CanvasItem, r: Rect2, fill: Color, border: Color) -> void:
	d.draw_rect(r, fill)
	if border != fill:
		d.draw_rect(r.grow(-0.75), border, false, 1.5, true)

static func gear(d: CanvasItem, p: Vector2, color: Color) -> void:
	d.draw_circle(p, 8.0, color, false, 3, true)
	for i in 8:
		var v := Vector2.from_angle(i * PI / 4)
		d.draw_line(p + v * 8, p + v * 12, color, 3.5, true)
	d.draw_circle(p, 2, color, true, -1, true)

## Pixel-crisp stepped diamond (zero anti-aliased subpixel fuzz).
static func diamond(d: CanvasItem, cx: float, cy: float, r: float, color: Color) -> void:
	var c:=Vector2(cx,cy)
	var u:=Vector2(r,0)
	var v:=Vector2(0,r*1.18)
	d.draw_colored_polygon(PackedVector2Array([c-u,c-v,c+u,c+v]),color)
	d.draw_polyline(PackedVector2Array([c-u,c-v,c+u,c+v,c-u]),color,.85,true)

## Pixel-crisp 4-point Art-Deco sparkle star.
static func star(d: CanvasItem, cx: float, cy: float, w: float, h: float, color: Color) -> void:
	var x := snap(cx)
	var y := snap(cy)
	var hw := maxf(PX, snap(w))
	var hh := maxf(PX, snap(h))
	d.draw_rect(Rect2(x - hw, y - PX * 0.5, hw * 2.0, PX), color)
	d.draw_rect(Rect2(x - PX * 0.5, y - hh, PX, hh * 2.0), color)
	if hw >= PX * 2.0 and hh >= PX * 2.0:
		d.draw_rect(Rect2(x - PX * 1.5, y - PX * 1.5, PX * 3.0, PX * 3.0), color)

## Pixel-crisp filled disc built from horizontal scan rows (no anti-aliased circle blur!).
static func disc(d: CanvasItem, cx: float, cy: float, radius: float, color: Color, step := PX) -> void:
	var rx := snap(cx)
	var ry := snap(cy)
	var n := maxi(1, roundi(radius / step))
	for j in range(-n, n + 1):
		var dy := j * step
		var dx2 := radius * radius - dy * dy
		if dx2 < 0.0:
			continue
		var hw := maxf(step * 0.5, floorf(sqrt(dx2) / step + 0.35) * step)
		d.draw_rect(Rect2(rx - hw, ry + dy - step * 0.5, hw * 2.0, step), color)

## Subtle checkerboard pixel dither band inside a rectangle (for authentic 16-bit texture!).
static func dither_strip(d: CanvasItem, r: Rect2, color: Color, step := PX * 2.0) -> void:
	var s := snap_rect(r)
	var cols := int(s.size.x / step)
	var rows := int(s.size.y / step)
	for ry in rows:
		for rx in cols:
			if (rx + ry) % 2 == 0:
				d.draw_rect(Rect2(s.position.x + rx * step, s.position.y + ry * step, PX, PX), color)

## Crisp pixel dashed horizontal line.
static func hdash(d: CanvasItem, x0: float, x1: float, y: float, color: Color, dash := 9.0, gap := 6.0, h := PX) -> void:
	var sy := snap(y)
	var cur := snap(x0)
	var limit := snap(x1)
	while cur < limit:
		var w := minf(dash, limit - cur)
		d.draw_rect(Rect2(cur, sy, w, h), color)
		cur += dash + gap
