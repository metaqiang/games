class_name TitleScreen
extends Control

## A playable opening shot. The caller owns held-key repeat, pause and story
## routing. Only the cat's arrival at the second lantern opens the prologue.
signal action_requested(action: String)

const STEP_SECONDS := 0.14
const PERIOD := 8.8
const HAN_SCALE := 0.78
const LATIN_SCALE := 0.93
const CREAM := Color("#fff5d5")
const MINT := Color("#97ffe4")
const GOLD := Color("#ffdc87")
const City := preload("res://scripts/ui/title_city.gd")
const Stage := preload("res://scripts/ui/title_stage.gd")
const STEPS := Stage.STEPS
const VISTA := preload("res://assets/ui/moonrise.png")
const LOGO_ZH := preload("res://assets/ui/drop_zh.svg")
const CAPTION := preload("res://assets/ui/drop_caption.svg")
const LOGO_EN := preload("res://assets/ui/drop_en.svg")
const GLOW_MARGIN := 32
const MOON := City.MOON / Vector2(City.WIDTH, City.HEIGHT)
const BOAT := Vector2(0.59, 0.619)


var active := false
var step_index := 0
var _frozen := false
var _arrived := false
var _walked := 0.0
var _idle_time := 0.0
var _guide := Label.new()
var _clock := 0.0
var _vista: Rect2
var _stage := Stage.new()
var _light: GradientTexture2D
var _wash: GradientTexture2D
static var _night: ImageTexture
static var _city: ImageTexture
static var _penumbra: ImageTexture
static var _corona: ImageTexture


func _ready() -> void:
	var grade := ShaderMaterial.new()
	grade.shader = preload("res://shaders/title_moonwell.gdshader")
	grade.set_shader_parameter("harbour_tide", City.Grid.SHALLOWS[0])
	material = grade
	add_child(_stage)
	if _night == null:
		_night = ImageTexture.create_from_image(_night_mask())
		_city = ImageTexture.create_from_image(City.new().skyline())
	_light = GradientTexture2D.new()
	_light.width = 96
	_light.height = 96
	_light.fill = GradientTexture2D.FILL_RADIAL
	_light.fill_from = Vector2(0.5, 0.5)
	_light.fill_to = Vector2(1, 0.5)
	_light.gradient = Gradient.new()
	_light.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.28), Color(1, 1, 1, 0)])
	_light.gradient.offsets = PackedFloat32Array([0.0, 0.46, 1.0])
	_wash = GradientTexture2D.new()
	_wash.width = 256
	_wash.height = 1
	_wash.fill_to = Vector2.RIGHT
	_wash.gradient = Gradient.new()
	_wash.gradient.colors = PackedColorArray([City.INK, Color(City.INK, 0.0)])
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process(false)
	resized.connect(_layout)
	_guide.name = "WalkPrompt"
	_guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_guide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_guide.add_theme_font_override("font", UITheme.get_font())
	_guide.add_theme_font_size_override("font_size", 24)
	_guide.add_theme_color_override("font_color", CREAM)
	_guide.add_theme_color_override("font_outline_color", Color("#04142c"))
	_guide.add_theme_constant_override("outline_size", 5)
	add_child(_guide)
	_guide.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_guide.offset_top = -74
	_guide.offset_bottom = -24
	GameData.language_changed.connect(func(_lang: String) -> void:
		_refresh_guide()
		queue_redraw()
	)
	InputGlyphs.device_changed.connect(func(_pad: bool, _style: String) -> void: _refresh_guide())


func _refresh_guide() -> void:
	var key := "LS →" if InputGlyphs.using_gamepad else "→"
	var walk := GameData.loc("按住 %s 前进", "Hold %s to walk") % key
	var menu := InputGlyphs.glyph("menu") + "  " + GameData.loc("暂停", "Pause")
	_guide.text = walk + "      ·      " + menu
	if not InputGlyphs.using_gamepad:
		_guide.text += "      ·      Tab  " + GameData.language_name()


# Confirm never bypasses the bridge. It reveals the control immediately.
func show_walk_prompt() -> void:
	if active and not _frozen:
		_idle_time = 3.0


func present() -> void:
	step_index = 0
	_walked = 0.0
	_idle_time = 0.0
	_guide.hide()
	_refresh_guide()
	_clock = 0.0
	_arrived = false
	active = true
	show()
	freeze(false)
	_layout()


func dismiss() -> void:
	active = false
	freeze(true)
	hide()
	_stage.render_target_update_mode = SubViewport.UPDATE_DISABLED


func freeze(value: bool) -> void:
	if value != _frozen:
		queue_redraw()
	_frozen = value
	if value:
		_guide.hide()
	set_process(active and not value and not _arrived)
	_stage.cat.set_process(active and not value and not _arrived)


func move_step(direction: Vector2i) -> void:
	if not active or _frozen or _arrived or direction.y != 0:
		return
	var target := clampi(step_index + signi(direction.x), 0, STEPS)
	if target != step_index:
		step_index = target
		_idle_time = 0.0
		_guide.hide()
		AudioManager.play_sfx("step")


func _process(delta: float) -> void:
	if not active or _frozen or _arrived:
		return
	_clock += delta
	_idle_time += delta
	_guide.visible = _idle_time >= 2.0 and not InputGlyphs.using_touch
	if _guide.visible:
		_guide.modulate.a = 1.0 if GameData.prefs.reduced else smoothstep(2.0, 2.4, _idle_time)
	_walked = move_toward(_walked, float(step_index), delta / STEP_SECONDS)
	_pose()
	if _walked >= STEPS:
		_arrived = true
		freeze(true)
		action_requested.emit("prologue")


func _layout() -> void:
	if size.y <= 0 or size.x <= 0:
		return
	_stage.size = Vector2i(roundi(540 * size.x / size.y), 540)
	if active:
		_pose()


func _pose() -> void:
	var progress := _walked / STEPS
	_stage.pose(_walked, progress, int(signf(step_index - _walked)), GameData.prefs.reduced)
	# A little parallax against the far shore. The moon stays in view even at 4:3.
	var aspect := float(VISTA.get_width()) / VISTA.get_height()
	var height := clampf(size.x / aspect, size.y * 1.027, size.y * 1.034)
	var art := Vector2(height * aspect, height).round()
	var margin := size.x - art.x
	var left := margin * (0.63 + progress * 0.11) if margin < 0 else margin
	_vista = Rect2(Vector2(left, (size.y - art.y) * 0.5).round(), art)
	queue_redraw()


func _point(uv: Vector2) -> Vector2:
	return (_vista.position + _vista.size * uv).round()


func _spark(pos: Vector2, radius: float, ink: Color) -> void:
	var r := maxf(1.0, roundf(radius))
	draw_rect(Rect2((pos - Vector2(1, r)).round(), Vector2(2, 2 * r)), ink)
	draw_rect(Rect2((pos - Vector2(r - 1, 1)).round(), Vector2(2 * r - 2, 2)), ink)
	if r >= 6:
		draw_rect(Rect2((pos - Vector2(3, 3)).round(), Vector2(6, 6)), ink)
		draw_rect(Rect2((pos - Vector2(1, 1)).round(), Vector2(2, 2)), Color.WHITE)


func _glow(at: Vector2, width: float, height: float, colour: Color) -> void:
	var extent := Vector2(width, height)
	draw_texture_rect(_light, Rect2((at - extent).round(), extent * 2.0), false, colour)


func _logo_rect(chinese: bool) -> Rect2:
	var mark := LOGO_ZH if chinese else LOGO_EN
	var extent := mark.get_size() * 0.5
	var centre := Vector2(0, -22 if chinese else 16)
	return Rect2((centre - extent * 0.5).round(), extent)


# Derive the near and far glow once from the opaque parts of the mark.
# The 32 px margin keeps the rim soft, including at the stroke terminals.
static func _moonlight() -> void:
	var letters := LOGO_ZH.get_image()
	letters.convert(Image.FORMAT_RGBA8)
	var margin := Vector2i.ONE * (GLOW_MARGIN * 2)
	var extent := letters.get_size() + margin * 2
	var sheet := Image.create_empty(extent.x, extent.y, false, Image.FORMAT_RGBA8)
	sheet.blit_rect(letters, Rect2i(Vector2i.ZERO, letters.get_size()), margin)
	for _step in 3:
		sheet.shrink_x2()
	sheet.resize(42, 21, Image.INTERPOLATE_BILINEAR)
	for y in sheet.get_height():
		for x in sheet.get_width():
			sheet.set_pixel(x, y, Color(Color.WHITE, sheet.get_pixel(x, y).a))
	_penumbra = ImageTexture.create_from_image(sheet)
	sheet.resize(18, 9, Image.INTERPOLATE_BILINEAR)
	_corona = ImageTexture.create_from_image(sheet)


# A brass and enamel skiff above the English masthead. Its hull leaves
# a gap between the two wakes for the falling drop.
func _title_skiff(centre: Vector2, age: float, opacity: float) -> void:
	var brass := Color(GOLD, opacity)
	var lamp := Color(CREAM, opacity)
	var glass := Color(MINT, opacity)
	var blue := Color("#79c8e0", opacity)
	var hull := Color("#103352", opacity)
	_glow(centre, 52, 38, Color("#63baff", 0.16 * opacity))
	var boat := centre + Vector2(0, roundf(1.5 * sin(age * TAU / PERIOD)))
	var keel := [brass, hull, hull, blue]
	for j in 4:
		draw_rect(Rect2(boat + Vector2(-27 + 2 * j, 3 + 2 * j), Vector2(58 - 4 * j, 2)),
				keel[j])
	draw_rect(Rect2(boat + Vector2(-19, -9), Vector2(29, 12)), brass)
	draw_rect(Rect2(boat + Vector2(-17, -7), Vector2(25, 10)), hull)
	draw_rect(Rect2(boat + Vector2(-23, -11), Vector2(36, 2)), lamp)
	draw_rect(Rect2(boat + Vector2(-11, -23), Vector2(2, 12)), brass)
	draw_rect(Rect2(boat + Vector2(-18, -23), Vector2(7, 4)), Color("#ff9c6a", opacity))
	draw_rect(Rect2(boat + Vector2(-14, -19), Vector2(3, 2)), Color("#ff9c6a", opacity))
	for i in 3:
		var pane := boat + Vector2(-15 + i * 8, -5)
		draw_rect(Rect2(pane, Vector2(5, 6)), glass if i == 2 else brass)
		draw_rect(Rect2(pane, Vector2(5, 3)), lamp)
	draw_rect(Rect2(boat + Vector2(24, -6), Vector2(2, 9)), brass)
	var point := boat + Vector2(25, -8)
	_glow(point, 18, 18, Color(GOLD, opacity * (0.36 + 0.09 * sin(age * 2.4))))
	_spark(point, 5.0, lamp)
	for side: int in [-1, 1]:
		for i in 3:
			var reach := roundf(65.0 - 18.0 * i + 3.0 * sin(age * 1.8 + side + i))
			var wake := centre + Vector2(side * (reach * 0.5 + 8.0), 12 + 4 * i)
			draw_rect(Rect2(wake - Vector2(reach * 0.5, 0.0), Vector2(reach, 1)),
					Color(blue, opacity * (0.76 - i * 0.19)))


# The crescent sits in the open foot of 月.
func _title_moon(centre: Vector2, time: float, opacity: float) -> void:
	var light := 0.89 + 0.10 * sin(time * TAU / PERIOD)
	_glow(centre, 51, 44, Color("#79deeb", 0.15 * light * opacity))
	draw_crescent(self, centre, time, opacity)


static func draw_crescent(target: CanvasItem, centre: Vector2, time: float, opacity := 1.0) -> void:
	var light := 0.89 + 0.10 * sin(time * TAU / PERIOD)
	# Left edge and width in three-pixel cells, top to bottom.
	const CRESCENT := [
		[-2, 2], [-4, 3], [-5, 3], [-5, 3], [-6, 4], [-6, 4],
		[-6, 5], [-5, 5], [-5, 6], [-4, 9], [-3, 7], [-2, 4]
	]
	for row in CRESCENT.size():
		var span: Array = CRESCENT[row]
		var col := CREAM.lerp(GOLD, float(row) / 11.0)
		target.draw_rect(Rect2(centre.x + 3 * span[0], centre.y + 3 * (row - 6), 3 * span[1], 3), Color(col, light * opacity))
	var star := centre + Vector2(9, -6)
	var ink := Color(CREAM, opacity * (0.75 + 0.25 * cos(time * TAU / 4.4)))
	target.draw_rect(Rect2(star - Vector2(1, 5), Vector2(2, 10)), ink)
	target.draw_rect(Rect2(star - Vector2(4, 1), Vector2(8, 2)), ink)


# The reflected bead gathers, falls and sets the lettering alight.
func _title_bead(base: Vector2, t: float, depth: float, opacity: float) -> void:
	var fall := smoothstep(0.52, 1.22, t)
	var onset := 0.65 + 0.35 * smoothstep(0.0, 0.55, t)
	var radius := onset * (1.0 - smoothstep(1.13, 1.24, t))
	if t > 3.1:
		fall = 0.0
		radius = 0.65 * smoothstep(3.1, PERIOD * 0.5, t)
	if radius > 0.08:
		var at := base + Vector2(0, radius * 9 + (depth - radius * 9) * fall * fall)
		_glow(at, 18, 20, Color("#69ffed", 0.20 * radius * opacity))
		for j in 8:
			var width := maxi(1, roundi(float([1, 2, 3, 4, 5, 5, 4, 2][j]) * radius))
			var ink := MINT.lerp(Color("#5ab2d2"), float(j) / 8.0)
			draw_rect(Rect2(at.x - width, roundf(at.y + (2 * j - 7) * radius), 2 * width, ceilf(2 * radius)), Color(ink, opacity))
		if radius > 0.55:
			draw_rect(Rect2(at.round() + Vector2(-2, 1), Vector2(2, 2)), Color(CREAM, opacity))
	var age := t - 1.17
	for ring in 2:
		var u := (age - 0.27 * ring) / 1.4
		if u <= 0.0 or u >= 1.0:
			continue
		var rx := (1.0 - (1.0 - u) * (1.0 - u)) * depth * 0.82
		for side in [-1, 1]:
			for j in 6:
				var angle := PI * j / 5.0
				var point := Vector2(rx * sin(angle) * side, depth + 0.15 * rx * cos(angle))
				draw_rect(Rect2((base + point).round(), Vector2(2 + j % 3, 1)), Color(MINT, 0.8 * (1 - u) * opacity))


func _logo(opacity: float) -> void:
	var chinese: bool = GameData.prefs.lang in ["zh", "zh_TW"]
	var mark := LOGO_ZH if chinese else LOGO_EN
	var box := _logo_rect(chinese)
	var motion: bool = GameData.prefs.ambient and not GameData.prefs.reduced
	var age := _clock if motion else 1.0
	var t := fposmod(age, PERIOD * 0.5) if motion else 0.52
	var ornament := Vector2(0, 80 if chinese else -63)
	_glow(box.get_center(), 240, 118, Color("#277fae", opacity * 0.07))
	if chinese:
		if _penumbra == null:
			_moonlight()
		var reflected := smoothstep(1.1, 1.4, t) * (1.0 - smoothstep(1.5, 2.4, t))
		var radiance := 0.95 + 0.07 * sin(age * TAU / PERIOD) + 0.17 * reflected
		var halo := box.grow(GLOW_MARGIN)
		draw_texture_rect(_corona, halo, false, Color("#568cff", 0.55 * radiance * opacity))
		draw_texture_rect(_penumbra, halo, false, Color("#85e1ff", 0.53 * radiance * opacity))
		_title_moon(box.position + Vector2(294, 125), age, opacity)
	else:
		_title_skiff(ornament, age, opacity)
		_title_bead(ornament + Vector2(0, 15), t, 24, opacity)

	# The two glyphs brighten in sequence without shifting against the glow.
	# One soft band of reflected light travels across the strokes.
	var edges := [0, 192, 384] if chinese else [0, 384]
	var sweep := lerpf(box.position.x - 20, box.end.x + 55, clampf((t - 1.16) / 2.0, 0, 1))
	var strength := smoothstep(1.13, 1.32, t) * (1.0 - smoothstep(2.94, 3.27, t))
	for i in edges.size() - 1:
		var settle := smoothstep(0.0, 0.65, age - 0.067 * i)
		var lift := 0.0 if chinese else 3.0 * roundf(2.0 * (1.0 - settle))
		var rect := Rect2(box.position + Vector2(edges[i], lift), Vector2(edges[i + 1] - edges[i], box.size.y))
		var uv := Rect2(Vector2(2 * edges[i], 0), rect.size * 2.0)
		var value := opacity * (0.62 + 0.38 * settle)
		var tone := Color(0.975, 0.99, 1.0, value) if chinese else Color(Color.WHITE, value)
		if not chinese:
			# Keep the crossbars clear where the arch meets the skyline.
			draw_texture_rect(mark, Rect2(rect.position + Vector2(1, 4), rect.size), false,
					Color("#031434", value * 0.88))
		draw_texture_rect_region(mark, rect, uv, tone)
	# Light is painted through the letter masks, never onto the background.
	if strength > 0.0:
		for j in range(-8, 9):
			var x := 3.0 * roundf((sweep - box.position.x) / 3.0) + j * 6
			var end := minf(box.size.x, x + 6)
			x = maxf(x, 0.0)
			if x >= end:
				continue
			var band := Rect2(x, 0, end - x, box.size.y)
			var gleam := strength * (1.0 - smoothstep(0.0, 9.0, absf(j)))
			draw_texture_rect_region(mark, Rect2(box.position + band.position, band.size),
					Rect2(band.position * 2, band.size * 2), Color(1.7, 1.38, 1.12, 0.96 * gleam * opacity))
	if chinese:
		var extent := CAPTION.get_size() * 0.25
		var colour := Color(Color("#b5d5de"), opacity * (0.6 + 0.4 * smoothstep(0.3, 1.0, age)))
		draw_texture_rect(CAPTION, Rect2((ornament - extent * 0.5).round(), extent), false, colour)
		for side in [-1, 1]:
			var p := ornament + Vector2(side * 135.0, 0)
			draw_rect(Rect2(p.x - (36 if side < 0 else 0), p.y, 36, 1), Color("#80b3bf", opacity * 0.53))
			draw_rect(Rect2(p.x - 1, p.y - 1, 3, 3), Color("#f9ce91", opacity))


static func _night_mask() -> Image:
	const RES := Vector2i(320, 180)
	var shade := Image.create_empty(RES.x, RES.y, false, Image.FORMAT_RGBA8)
	for y in RES.y:
		for x in RES.x:
			var uv := (Vector2(x, y) + Vector2(0.5, 0.5)) / Vector2(RES)
			var moon := ((uv - MOON) * Vector2(1.7778, 1.0)).length()
			var dark := 0.35 - 0.15 * (1.0 - smoothstep(0.17, 0.46, moon))
			dark *= 0.17 + 0.83 * smoothstep(0.149, 0.238, moon)
			# Narrow the reflection towards the foot of the harbour.
			var width := 0.082 + 0.088 * maxf(0.0, uv.y - 0.61)
			var path := 1.0 - smoothstep(0.002, width, absf(uv.x - 0.666))
			dark *= 1.0 - 0.54 * path * smoothstep(0.55, 0.63, uv.y)
			dark *= 0.50 + 0.50 * smoothstep(0.31, 0.5, uv.x)
			# The near lamp moves with the quay, so only protect distant lights here.
			var lamp := ((uv - BOAT) * Vector2(1, 0.55)).length()
			lamp = minf(lamp, uv.distance_to(Vector2(0.57, 0.29)) * 1.24)
			lamp = minf(lamp, uv.distance_to(Vector2(0.831, 0.54)) * 1.65)
			dark *= 0.29 + 0.71 * smoothstep(0.0, 0.034, lamp)
			shade.set_pixel(x, y, Color(City.INK, dark))
	return shade


# The last commuter train is visible through a gap above the old quay.
func _city_lights(t: float) -> void:
	var cell: Vector2 = _vista.size / Vector2(City.WIDTH, City.HEIGHT)
	draw_set_transform(_vista.position, 0.0, cell)
	# Stars appear only in the opening between the arch and the crane.
	for i: int in 34:
		var pos := Vector2(362 + posmod(i * 59, 167), 5 + posmod(i * 37, 105))
		if pos.distance_squared_to(City.MOON) > 77.0 * 77.0:
			draw_rect(Rect2(pos, Vector2.ONE), Color(City.PEARL, 0.46 + 0.21 * sin(i + t)))
	_glow(Vector2(326, 90), 35, 66, Color(City.GLASS, 0.16))
	_glow(Vector2(566, 110), 33, 38, Color(City.GLASS, 0.13 + 0.03 * cos(t * 1.3)))
	_glow(Vector2(448, 200), 118, 33, Color(City.GLASS, 0.18))
	_glow(Vector2(498, 211), 70, 22, Color(City.ICE, 0.12))
	for i: int in 3:
		var x: float = fposmod(49.0 + t * 18.0 - 16.0 * i, 264.0) + 316.0
		var fade: float = smoothstep(370, 395, x) * (1.0 - smoothstep(478, 493, x))
		if fade > 0.0:
			var at: Vector2 = Vector2(roundf(x), City.TRACK - 5)
			draw_rect(Rect2(at, Vector2(15, 5)), Color(City.INK, fade))
			draw_rect(Rect2(at + Vector2(0, 3), Vector2(15, 1)), Color(City.SIGNAL, fade))
			for pane: int in 4:
				draw_rect(Rect2(at + Vector2(2 + 3 * pane, 1), Vector2(2, 1)), Color(City.PEARL, fade))
			if i == 0:
				_glow(at + Vector2(14, 2), 10, 4, Color(City.ICE, fade * 0.63))
	# Three illuminated seconds pass the same way around the metering ring
	# as in the prologue. The two small service lamps drift independently.
	for i: int in 3:
		var angle: float = TAU * ((floorf(t) - i) / 60.0 - 0.25)
		var tick: Vector2 = (City.MOON + Vector2.from_angle(angle) * 74.0).round()
		draw_rect(Rect2(tick - Vector2.ONE, Vector2(2, 2)), City.AMBER)
	for side: int in [-1, 1]:
		var lamp: Vector2 = (City.MOON + Vector2.from_angle(t * 0.13 + 0.65) * 68.0 * side).round()
		draw_rect(Rect2(lamp - Vector2(3, 2), Vector2(7, 4)), City.INK)
		draw_rect(Rect2(lamp - Vector2(2, 2), Vector2(5, 1)), City.AMBER)
		draw_rect(Rect2(lamp - Vector2.ONE, Vector2(2, 2)), City.GLASS)
	# Night signs bleed into the tide in broken, pixel-wide reflections.
	for i: int in 32:
		var x: float = 321 if i % 2 == 0 else 523
		var ink: Color = City.GLASS if i % 2 == 0 else City.ICE
		var p: Vector2 = Vector2(x + 11.0 * sin(3.32 * i + t * 0.8), 215 + i * 0.91).round()
		draw_rect(Rect2(p, Vector2(2 + i % 7, 1)), Color(ink, 0.29 + 0.14 * sin(i + t)))
	draw_set_transform(Vector2.ZERO)


func _rain(t: float) -> void:
	if not GameData.prefs.ambient or GameData.prefs.reduced:
		return
	for i: int in 119:
		var age: float = fposmod(i * 0.737 + t * (0.64 + 0.11 * (i % 4)), 1.0)
		var x: float = fposmod(i * 0.613 - 0.069 * age, 1.0)
		var p: Vector2 = (Vector2(x, age) * size).round()
		var a: float = (0.09 + 0.03 * cos(i * 2.34)) * smoothstep(0.03, 0.29, age)
		var end: Vector2 = p + Vector2(-1 - (i % 2), 7 + i % 6)
		draw_line(p, end, Color(City.ICE, a), 1.0)


func _lights(t: float) -> void:
	# Lights stay attached to their actual windows and their reflections.
	_glow(_point(MOON), 214, 203, Color("#f7fffa", 0.07 + 0.036 * sin(t * 0.74)))
	# Sparse reflected glints along the moon path, with no camera displacement.
	for i in 34:
		var uv := Vector2(0.669 + 0.092 * sin(i * 27.2) * (0.34 + 0.015 * i), 0.627 + 0.0103 * i)
		var pulse := maxf(0, sin(t * (1.8 + 0.32 * (i % 3)) + float(i) * 4.39))
		if pulse > 0.28:
			var p := _point(uv) + Vector2(4 * sin(i * 0.3 + t), 0)
			draw_rect(Rect2(p.round(), Vector2((5 + i % 12) * pulse, 2)), Color(CREAM, pulse * 0.48))
	for i in 20:
		var at := _point(Vector2(0.38 + 0.59 * fposmod(i * 0.618, 1.0), 0.15 + 0.77 * fposmod(i * 0.366, 1.0)))
		at += Vector2(6 * sin(i + 0.38 * t), 11 * sin(i * 1.5 + t * 0.29))
		var power := 0.5 + 0.45 * sin(i * 1.41 + t * 1.2)
		_glow(at, 10, 10, Color(GOLD, power * 0.31))
		draw_rect(Rect2(at.round(), Vector2(2, 2)), Color(CREAM, power))


# Use the far harbour as a backdrop. Continue the reflection behind the
# freestanding quay with a narrow mirrored strip of sea from beneath the moon.
func _sea_strip(x: float, y: float, w: float, h: float) -> void:
	var extent := Vector2(w, h)
	var target := Rect2(_point(Vector2(x, y)), (_vista.size * extent).ceil() * Vector2(-1, 1))
	var sample_rect := Rect2(Vector2(x - w, y) * VISTA.get_size(), extent * VISTA.get_size())
	draw_texture_rect_region(VISTA, target, sample_rect, Color("#def0ff"))


# The same cabin, running lights and narrow keel are seen in the first shot.
# The next shot inherits the moving bow, moon and illuminated second marks.
func _bow(t: float) -> Vector2:
	return _point(BOAT) + Vector2.DOWN * roundf(sin(t * 1.46) * _vista.size.y / City.HEIGHT)


func harbour_time() -> float:
	# Match the keeper's stationary sea when ambient motion is disabled.
	return _clock if GameData.prefs.ambient and not GameData.prefs.reduced else 2.65


func moon_uv() -> Vector2:
	return _point(MOON) / size


func bow_light_uv() -> Vector2:
	return _bow(harbour_time()) / size


func _ferry(t: float) -> void:
	var px := maxf(2.0, floorf(minf(size.x / 384.0, size.y / 216.0))) * 0.54
	draw_set_transform(_bow(t), 0.0, Vector2.ONE * px)
	for i: int in 6:
		draw_rect(Rect2(-35 + i, 7 + i, 39 - 2 * i, 1), City.INK)
	draw_rect(Rect2(-35, 7, 39, 1), City.AMBER)
	draw_rect(Rect2(-29, 10, 24, 1), City.ICE)
	draw_rect(Rect2(-29, -4, 24, 11), City.Grid.DEEP[0])
	draw_rect(Rect2(-22, -14, 1, 9), City.SKYLIGHT)
	draw_rect(Rect2(-22, -14, 2, 2), City.SIGNAL)
	draw_rect(Rect2(-32, -5, 27, 2), City.SKYLIGHT)
	draw_rect(Rect2(-32, -5, 25, 1), City.GLASS)
	draw_rect(Rect2(-28, -2, 20, 4), City.INK)
	draw_rect(Rect2(-10, -2, 4, 4), City.GLASS)
	for i: int in 2:
		draw_rect(Rect2(-26 + 6 * i, -2, 4, 5), Color("#eb975f"))
		draw_rect(Rect2(-26 + 6 * i, -2, 4, 2), City.PEARL)
	draw_rect(Rect2(0, 0, 1, 7), City.INK)
	_spark(Vector2.ZERO, 2.0, City.PEARL)
	for i: int in 6:
		var shift: float = roundf(sin(t * 1.42 + 3.71 * i) * 4.0)
		draw_rect(Rect2(-31 + shift + i, 14 + i * 2, 29 - 3 * i, 1), Color(City.INK, 0.46 - 0.06 * i))
		draw_rect(Rect2(-26 + shift + 2 * i, 14 + i * 2, 5 + i % 4, 1), Color(City.AMBER, 0.61 - 0.09 * i))
	draw_set_transform(Vector2.ZERO)


func _boat_light(t: float) -> void:
	var pulse: float = 0.24 + 0.04 * sin(t * 2.4 + BOAT.x * 15.0) + 0.013 * sin(t * 5.2)
	_glow(_bow(t), 46, 41, Color(GOLD, pulse))
	var answer := smoothstep(9.0, 11.8, _walked)
	if answer <= 0.0:
		return
	var unit := _vista.size.y / 764.0
	var bow := _bow(t)
	var shine := answer * (0.92 + 0.08 * sin(t * 2.1))
	_glow(bow, 89 * unit, 70 * unit, Color("#ffb457", 0.37 * shine))
	_glow(bow, 24 * unit, 31 * unit, Color("#ffdd86", 0.68 * shine))
	_spark(bow, 4.0 * unit, Color(CREAM, shine))
	# Short warm reflections gather under the sail, within the waterline.
	for i in 9:
		var shift := sin(i * 7.28 + 1.3 * t)
		var length := (5 + (i * 13) % 18) * unit
		var at := bow + Vector2((i + 4) * shift, 9 + 3 * i) * unit
		draw_rect(Rect2((at - Vector2(length * 0.5, 0)).round(), Vector2(length, 2 * unit)),
			Color(GOLD, shine * (0.56 - 0.045 * i)))


func _quay_lights(t: float) -> void:
	var unit := size.y / 720.0
	for lamp: Vector3 in Stage.LAMPS:
		var p := size * _stage.project(lamp)
		var power := 0.48 + 0.045 * sin(3.3 * t) + 0.017 * sin(6.7 * t)
		if lamp.x > 0:
			var call := smoothstep(7.0, 9.0, _walked)
			power += call * (0.36 - 0.31 * smoothstep(9.0, 11.6, _walked))
		_glow(p, 128 * unit, 123 * unit, Color("#ff993e", power * 0.65))
		_glow(p, 42 * unit, 56 * unit, Color("#ffd677", power))
		_glow(p, 17 * unit, 28 * unit, Color(CREAM, 0.88))
	for i in range(-8, 14, 3):
		var p := size * _stage.project(Vector3(i, 1.91, -12.32))
		_glow(p, 28 * unit, 25 * unit, Color(GOLD, 0.33 + 0.08 * sin(i + t * 1.3)))
	# Drift above the ivy, near enough to pass in front of the pier.
	var face := size * _stage.project(_stage.cat.position + Vector3.UP * 0.69 * Stage.CAT_SCALE)
	for i in 17:
		var at := Vector3(i - 6.1 + 0.25 * sin(i + 0.84 * t), 1.61 + 0.46 * (1.0 + sin(2.4 * i + t * 0.6)), -10.1)
		var p := size * _stage.project(at)
		var pulse := 0.48 + 0.45 * sin(2.1 * i + 1.9 * t)
		pulse *= smoothstep(64 * unit, 98 * unit, p.distance_to(face))
		_glow(p, 14 * unit, 14 * unit, Color(GOLD, pulse * 0.4))
		_spark(p, unit * (2.0 + pulse * 1.7), Color(CREAM, pulse))


func _wayfinder(t: float) -> void:
	# Two sparks lean towards the next stone. No keyboard-only instruction.
	if step_index > 0 or _walked > 0:
		return
	var at := (size * _stage.project(Stage.PATH + Vector3(0.87, 0.39, 0.0))).round()
	var pixel := maxf(2.0, roundf(size.y / 220.0))
	for arrow in 2:
		var p := at + Vector2((arrow * 4 + sin(t * 3.4)) * pixel, 0)
		var pulse := 0.83 + 0.16 * sin(t * 3.4 - arrow * 1.1)
		_glow(p, pixel * 9, pixel * 8, Color(MINT, pulse * 0.2))
		for j in range(-3, 4):
			var tip := (p + Vector2(-absi(j), j) * pixel).round()
			draw_rect(Rect2(tip, Vector2(pixel * 2, pixel)), Color(CREAM, pulse))


func _draw() -> void:
	if not visible:
		return
	draw_rect(Rect2(Vector2.ZERO, size), City.INK)
	draw_texture_rect(VISTA, _vista, false, Color("#def0ff"))
	_sea_strip(0.717, 0.562, 0.072, 0.055)
	_sea_strip(0.708, 0.614, 0.098, 0.105)
	_sea_strip(0.70, 0.699, 0.136, 0.301)
	draw_texture_rect(_night, _vista, false)
	draw_texture_rect(_city, _vista, false)
	if _vista.position.x > 0:
		draw_texture_rect(_wash, Rect2(_vista.position.x, 0, 240, size.y), false)
	var narrow: float = 1.0 - smoothstep(1.25, 1.74, size.aspect())
	if narrow > 0.0:
		draw_texture_rect(_wash, Rect2(size.x * 0.24, 0, size.x * 0.36, size.y), false, Color(Color.WHITE, narrow * 0.75))
	var time := harbour_time()
	_city_lights(time)
	_lights(time)
	# The story paints the ferry from this same frame onward. Keeping a
	# second hull in the background would leave a ghost in its wake.
	if not _arrived or GameData.prefs.reduced:
		_ferry(time)
		_boat_light(time)
	draw_texture_rect(_stage.get_texture(), Rect2(Vector2.ZERO, size), false)
	_quay_lights(time)
	_rain(time)
	if _frozen:
		return
	_wayfinder(time)
	var opacity := 1.0 - smoothstep(7.0, 11.0, _walked)
	if opacity <= 0.0:
		return
	var chinese: bool = GameData.prefs.lang in ["zh", "zh_TW"]
	var scale_factor := (HAN_SCALE if chinese else LATIN_SCALE) * minf(size.x / 1080.0, size.y / 600.0)
	# Leave the left lantern bracket clear of the long foot of the M.
	var anchor := Vector2(0.31, 0.30) if chinese else Vector2(0.292, 0.258)
	var centre := size * (anchor - Vector2(_walked * 0.010, 0))
	draw_set_transform(centre.round(), 0.0, Vector2.ONE * scale_factor)
	_logo(opacity)
	draw_set_transform(Vector2.ZERO)
