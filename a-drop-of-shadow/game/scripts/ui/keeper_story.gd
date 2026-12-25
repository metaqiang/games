extends Control

## A continuous view from the jetty. The same skiff, broken lens and answering
## lanterns appear again at the end. All timings belong to the scene, not a save.
signal finished(ending: bool)

const NIGHT := Color("#09132d")
const NEAR := Color("#101e39")
const STONE := Color("#263e5b")
const TEAL := Color("#6ef3d7")
const PEARL := Color("#fff3ce")
const HONEY := Color("#ffc76e")
const DIALOGUE := [
	["每晚，白猫都跳着同一支舞，给妈妈的船引路。", "Every night, the little cat danced in the lantern light to guide Mum’s boat home."],
	["今夜，落星点燃了群岛。海灯全灭了。", "Tonight a falling star set the islands ablaze. Every beacon went dark."],
	["「等等……水晶的影子里，有水！」", "“Wait… there’s water in the crystal’s shadow!”"],
	["「我来灭火，点亮海灯。妈妈，跟着光走！」", "“I’ll put out the fires and relight the beacons. Mum, follow the lights!”"],
	["海雾里，船头的小灯闪了两下。", "Through the mist, a little light blinked twice at the bow."],
	["这一次，码头上有两只猫在跳舞。", "This time, two cats danced on the jetty."],
]
const LENGTHS := [3.8, 3.65, 3.35, 4.15, 3.65, 5.0]
var page := 0
var clock := 0.0
var ending := false
var _font: Font
var _still := false
var _tick := -1


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	texture_filter = TEXTURE_FILTER_NEAREST
	_font = UITheme.get_font()
	hide()


func begin(is_ending: bool) -> void:
	ending = is_ending
	_still = GameData.prefs.reduced
	_set_page(4 if ending else 0)
	show()


func _set_page(i: int) -> void:
	page = i
	clock = 0.0
	_tick = -1
	accessibility_name = GameData.loc(DIALOGUE[i][0], DIALOGUE[i][1])
	queue_redraw()


func skip() -> void:
	if not visible:
		return
	hide()
	finished.emit(ending)


func _next() -> void:
	if page == 3 or page == 5:
		skip()
	else:
		_set_page(page + 1)


func advance(delta: float) -> void:
	clock += minf(delta, 0.12)
	if clock >= LENGTHS[page]:
		_next()
	elif floori(clock * 24.0) != _tick:
		_tick = floori(clock * 24.0)
		queue_redraw()


func accept(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if event is InputEventJoypadButton:
		InputGlyphs.select_pad(event.device)
	var key: Key = event.keycode if event is InputEventKey else KEY_NONE
	var pad: JoyButton = event.button_index if event is InputEventJoypadButton else JOY_BUTTON_INVALID
	if key == KEY_ESCAPE or pad == JOY_BUTTON_B or (event is InputEventMouseButton and (
			event.button_index == MOUSE_BUTTON_RIGHT or (event.button_index == MOUSE_BUTTON_LEFT
			and event.position.y > size.y - 68 and event.position.x > size.x - 190))):
		skip()
	elif key in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_RIGHT] or pad == JOY_BUTTON_A or (
			event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		_next()


func _bar(x: float, y: float, w: float, h: float, c: Color) -> void:
	draw_rect(Rect2(roundf(x), roundf(y), roundf(w), roundf(h)), c)


func _halo(x: float, y: float, r: int, c: Color) -> void:
	for k in range(6, 0, -1):
		var radius := float(r * k) / 6.0
		for band in range(-4, 5):
			var w := roundf(radius * sqrt(1.0 - band * band / 20.25))
			_bar(x - w, y + roundf((band - 0.5) * radius / 4.5), w * 2.0,
				roundf((band + 0.5) * radius / 4.5) - roundf((band - 0.5) * radius / 4.5), Color(c, 0.065))


func _star(x: float, y: float, r: int, c: Color) -> void:
	_bar(x - r, y, r * 2 + 1, 1, c)
	_bar(x, y - r, 1, r * 2 + 1, c)
	if r > 2:
		_bar(x - 1, y - 1, 3, 3, PEARL)


func _sea(width: int, t: float, dusk: float) -> void:
	var mist := Color("#487fa1").lerp(Color("#b46870"), dusk)
	if page == 5:
		mist = Color("#db967f")
	for i in 46:
		_bar(-width, -121 + i * 3, width * 2, 3, NIGHT.lerp(mist, pow(i / 45.0, 1.65)))
	for i in 97:
		var x := posmod(i * 139, 452) - 226
		var y := -105 + posmod(i * 31, 87)
		_star(x, y, 1 if i % 11 == 0 else 0, Color(PEARL, 0.46 + 0.28 * sin(t * 1.7 + i)))
	_halo(-100, -47, 40, TEAL)
	for y in range(-17, 18):
		var r := roundi(sqrt(306.0 - y * y))
		_bar(-100 - r, -47 + y, 2 * r, 1, PEARL.lerp(HONEY, (y + 17) / 46.0))
	for i in range(-width, width, 4):
		var h := roundf(24 + 15 * cos(i * 0.039) + 5 * sin(i * 0.18) + 2 * cos(i * 1.02))
		_bar(i, 14 - h, 4, h, Color("#243e63").lerp(mist, 0.28))
	for i in 13:
		var x := -228 + 38 * i
		var h := 9 + posmod(13 * i, 22)
		for k in 6:
			_bar(x - 23 + 3 * k, 10 - 3 * k, 46 - k * 6, 5, NEAR)
		_bar(x - 2, -2 - h, 5, h, NEAR)
		_bar(x - 4, -1 - h, 9, 2, NEAR)
		_bar(x - 2, -6 - h, 5, 4, NEAR)
		if page == 0 or ending or (page == 1 and dusk < 0.45):
			_halo(x, -4 - h, 9, HONEY)
			_bar(x - 1, -5 - h, 3, 3, HONEY)
		elif dusk > 0.3:
			_flame(x, -4 - h, t + i, dusk)
	for i in 32:
		_bar(-width, 14 + i * 3, width * 2, 3, Color("#245376").lerp(NIGHT, minf(i / 15.0, 1.0)))
		var r := 4 + (i % 4) * 4
		_bar(-100 - r + 4 * sin(t + i), 14 + i * 2, r * 2, 1, Color(PEARL, maxf(0.0, 0.48 - i * 0.02)))
	for i in 123:
		_bar(posmod(i * 89, width * 2) - width + 4 * sin(t + i), 15 + i * 7 % 54,
			2 + i * 13 % 14, 1, Color(TEAL if i % 7 else HONEY, 0.18))


func _flame(x: float, y: float, t: float, strength: float) -> void:
	_halo(x, y, 13, Color("#ff773a"))
	for k in range(-3, 4):
		var h := roundf((10 - absi(k) * 2 + 2.5 * sin(t * 8.0 + k * 2.1)) * strength)
		_bar(x + k, y - h, 1, h, Color("#ff7444"))
		_bar(x + k, y - h * 0.5, 1, h * 0.5, HONEY)


func _skiff(x: float, y: float, light: bool) -> void:
	for i in 6:
		_bar(x - 19 + i, y + i, 39 - 2 * i, 1, NEAR)
	_bar(x - 19, y, 39, 1, HONEY)
	_bar(x - 4, y - 35, 2, 35, NIGHT)
	_bar(x - 3, y - 35, 10, 3, Color("#ff9272"))
	for i in 12:
		_bar(x - 5 - i, y - 29 + i * 2, i + 1, 2, Color("#90bfc9"))
		_bar(x - 1, y - 27 + i * 2, 2 + i, 2, Color("#ffe1ad"))
	_bar(x + 16, y - 7, 1, 7, NEAR)
	if light:
		_halo(x + 16, y - 7, 12, HONEY)
		_star(x + 16, y - 7, 2, PEARL)
		_bar(x + 12, y + 7, 6, 1, HONEY)


func _tower(lit: bool) -> void:
	for i in 10:
		var w := 9 + i
		_bar(122 - w, -36 + 9 * i, w * 2, 9, STONE)
		_bar(122 - w, -36 + 9 * i, 5, 9, Color("#577490"))
		_bar(122 + w - 6, -36 + 9 * i, 6, 9, NEAR)
		_bar(122 - w, -36 + 9 * i, w * 2, 1, NEAR)
		_bar(120, -32 + 9 * i, 3, 4, HONEY if lit and i % 3 == 1 else NEAR)
	for i in 3:
		_bar(103 + 3 * i, -40 + 2 * i, 38 - i * 6, 2, NEAR)
	_bar(109, -58, 26, 18, STONE)
	for i in 3:
		_bar(111 + i * 8, -55, 6, 13, HONEY if lit else NIGHT)
	for i in 9:
		_bar(104 + 2 * i, -58 - 2 * i, 36 - 4 * i, 2, NEAR)
	_bar(121, -80, 2, 8, HONEY)
	_star(121, -81, 2, PEARL)
	if lit:
		_halo(122, -49, 29, HONEY)
		_star(122, -49, 5, PEARL)
		for i in 24:
			_bar(98 - i * 10, -52 - i, 10, 6 + i * 2, Color(PEARL, 0.18 - i * 0.007))


func _cat(x: int, y: int, dance: float, coat: Color) -> void:
	var sway := roundi(dance * 3.0)
	var hop := roundi(absf(dance) * 4.0)
	for row in TitleScreen.KITTEN.size():
		var pixels: String = TitleScreen.KITTEN[row]
		for col in pixels.length():
			var key := pixels[col]
			if key != ".":
				var c: Color = coat if key == "w" else TitleScreen.FUR[key]
				_bar(x - 16 + col + sway, y - 29 + row - hop, 1, 1, c)
	for side in [-1, 1]:
		var paw := y - 9.0 - hop - maxf(0, side * dance) * 8.0
		_bar(x + sway + side * 10 - 2, paw, 5, 5, NEAR)
		_bar(x + sway + side * 10 - 1, paw, 3, 4, coat)


func _draw() -> void:
	if not visible:
		return
	var t := 2.65 if _still else clock
	var scale_px := maxf(2.0, floorf(minf(size.x / 384.0, size.y / 216.0)))
	var centre := (size * 0.5).round()
	var width := ceili(centre.x / scale_px) + 2
	draw_rect(Rect2(Vector2.ZERO, size), NIGHT)
	draw_set_transform(centre, 0.0, Vector2.ONE * scale_px)
	var fall := smoothstep(0.0, 1.08, t)
	var dusk := 0.0
	if page == 1:
		dusk = smoothstep(0.74, 1.28, t)
	elif page == 2:
		dusk = 1.0
	elif page == 3:
		# Only the jetty light comes back. The islands need the player.
		dusk = 1.0 - 0.58 * smoothstep(0.25, 2.4, t)
	_sea(width, t, dusk)
	_tower(dusk < 0.45 or (page == 3 and t >= 0.46))
	if page == 1 and fall < 1.0:
		for i in 38:
			_bar(122 * fall - i * 3, -108 + 59 * fall - i * 1.45, 5, 2, Color(HONEY, 1.0 - i / 38.0))
		_star(122 * fall, -108 + 59 * fall, 6, PEARL)
	var boat := -71.0 if not ending else lerpf(-71.0, 33.0, smoothstep(0.6, 3.5, t) if page == 4 else 1.0)
	_skiff(boat, 25 + 2 * sin(t * 2.4), page != 4 or _still or (t > 0.34 and t < 0.63) or t > 1.06)
	for i in range(-1, 12):
		_bar(26 + 18 * i, 48, 12, 26, NIGHT)
		_bar(25 + 18 * i, 44, 17, 5, STONE)
		_bar(25 + 18 * i, 43, 17, 1, Color("#90a9ba"))
	_bar(8, 50, width, 2, NEAR)
	if page in [2, 3]:
		_halo(19, 23, 23, TEAL)
		for i in 24:
			var w := 2 + roundi((12 - absf(12 - i)) * 0.57)
			_bar(19 - w, 10 + i, w, 1, TEAL)
			_bar(19, 10 + i, w, 1, Color("#31a5b3"))
		_star(16, 20, 3, PEARL)
		var flow := 1.0 if page == 3 else smoothstep(0.44, 2.10, t)
		_bar(19 - 56 * flow, 40, 56 * flow, 3, TEAL)
		for i in 6:
			_bar(18 - 54 * flow + 9 * sin(t * 3.0 + i), 39 - i * 2, 3, 1, TEAL)
		if flow < 0.98:
			_flame(-37, 42, t, 1.0 - flow * flow)
	var dance := sin(t * 6) if page in [0, 3, 5] and not _still else 0.0
	_cat(60, 42, dance, Color.WHITE)
	if page == 5:
		_cat(26, 42, -dance, Color("#ffdeb0"))
	draw_set_transform(Vector2.ZERO)
	for band in 32:
		var y := centre.y + (52 + band) * scale_px
		_bar(0, y, size.x, scale_px + 1, Color(NIGHT, band / 31.0))
	_bar(0, centre.y + 84 * scale_px, size.x, size.y, NIGHT)
	var text_y := minf(size.y - 109, centre.y + 84 * scale_px)
	var opacity := 1.0 if _still else smoothstep(0.0, 0.26, clock)
	var px := 36 if GameData.wide_glyphs() else 30
	while _font.get_string_size(accessibility_name, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > size.x - 100:
		px -= 2
	_caption(accessibility_name, centre.x, text_y, px, Color(PEARL, opacity))
	if page == 5:
		var credit := "MetaFinch     /     " + GameData.loc("制作人  ·  Metaqiang", "Created by Metaqiang")
		_caption(credit, centre.x, text_y + 45, 24, Color(TEAL, opacity))
	else:
		for i in (2 if ending else 4):
			_bar(centre.x + (i - (0.5 if ending else 1.5)) * 22 - 5, text_y + 38, 10, 4, TEAL if page % 4 == i else STONE)
	var skip_text := ("B" if InputGlyphs.using_gamepad else "Esc") + GameData.loc("  跳过", "  Skip")
	_caption(skip_text, size.x - 92, size.y - 33, 20, Color("#abc3d4"))


func _caption(line: String, x: float, y: float, px: int, ink: Color) -> void:
	draw_string(_font, Vector2(x - 0.5 * size.x, y + px * 0.34).round(), line, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, ink)
