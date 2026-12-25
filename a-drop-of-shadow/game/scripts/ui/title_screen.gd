class_name TitleScreen
extends Control

## The moon sheds a drop into the harbour. The wordmark echoes the ripple,
## and all interactive points are anchored to the same artwork rectangle.
signal action_requested(action: String)

const ACTIONS := ["play", "levels", "new_game", "load_game", "settings", "quit"]
const CREAM := Color("#fff5d5")
const MINT := Color("#97ffe4")
const NAVY := Color("#0b1934")
const GOLD := Color("#ffdc87")
const FUR := {
	"d": Color("#101831"), "e": Color("#111424"), "w": Color.WHITE,
	"s": Color("#b6cfdf"), "p": Color("#ffa4a5")
}
const KITTEN := [
	"......dd................dd......",
	".....dwwd..............dwwd.....",
	".....dwwwd............dwwwd.....",
	".....dwpwwd..........dwwpwd.....",
	"....dswppwwddddddddddwwppwsd....",
	"....dswpppwwwwwwwwwwwwpppwsd....",
	"....dswppwwwwwwwwwwwwwwppwsd....",
	"....dswwwwwwwwwwwwwwwwwwwwsd....",
	"...dwwwwwwwwwwwwwwwwwwwwwwwwd...",
	"...dwwwwwwwwwwwwwwwwwwwwwwwwd...",
	"..dwwwwweeewwwwwwwwwweeewwwwwd..",
	"..dwwwweweeewwwwwwwweweeewwwwd..",
	"..dwwwweeeeewwwwwwwweeeeewwwwd..",
	"..dwwwweeeeewwwwwwwweeeeewwwwd..",
	"..dswwweeeeewwwwwwwweeeeewwwsd..",
	"..dswppweeewwwwppwwwweeewppwsd..",
	"...dsppwwwwwdwwddwwdwwwwwppsd...",
	"....dsswwwwwwddwwddwwwwwwssd....",
	".....dsswwwwwwwwwwwwwwwwssd.....",
	".......dssssssssssssssssd.......",
	".......dswddddddddddddwss.......",
	".......dwswwwwwwwwwwwwsws.......",
	"......dswwwwswwwwwwwwwwssd......",
	"......dswwwwswwwwwwwwwwssd......",
	"......dswwwwswwwwwwwwwwwsd......",
	"......dsswwsswwwwwwwwwwwsd......",
	"......dswwwwwwwwwwwwwwwwsd......",
	"......dwwwwwwsssssswwwwwwd......",
	"......dwwwwssddddddsswwwwd......",
	".......dddddd......dddddd......."
]
const VISTA := preload("res://assets/ui/moonrise.png")
const LOGO_ZH := preload("res://assets/ui/drop_zh.svg")
const CAPTION := preload("res://assets/ui/drop_caption.svg")
const LOGO_EN := preload("res://assets/ui/drop_en.svg")
const MOON := Vector2(0.719, 0.23)
const CAT := Vector2(0.762, 0.649)
const LANDING := Vector2(0.66, 0.826)
const IMPACT := 1.72
const PERIOD := 8.8
const BOAT := Vector2(0.572, 0.626)
const FINCH := [
	"...........xx...",
	"..xx......xxxx..",
	"...xxx...xxxxxxx",
	"....xxxxxxxxx...",
	".....xxxxxxx....",
	".....xxxxxx.....",
	"...xxx..x.......",
	".xx............."
]

var active := false
var selected := 0
var _has_save := false
var _active_slot: String = ""
var _buttons: Array[Button] = []
var _language: Button
var _font: Font
var _clock := 0.0
var _last_tick := -1
var _transition: Tween
var _stick_held := false
var _stick := Vector2.ZERO
var _vista: Rect2
var _column := 0.0
var _heading := 0.0
var _safe := Rect2()
var _title_start := 0.0
var _cast_start := 0.0
var _splash := LANDING
var _gesture := 1.0
var _greeting := 1.0
var _light: GradientTexture2D
var _wash: GradientTexture2D
static var _night: ImageTexture


func _ready() -> void:
	theme = UITheme.build_theme()
	if _night == null:
		_night = ImageTexture.create_from_image(_night_mask())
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
	_wash.gradient.colors = PackedColorArray([Color("#010b23"), Color("#010b2300")])
	_font = get_theme_font("font", "Button")
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process(false)
	for action: String in ACTIONS + ["language"]:
		var button := Button.new()
		button.name = action
		button.focus_mode = Control.FOCUS_NONE
		button.flat = true
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for style in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			button.add_theme_stylebox_override(style, StyleBoxEmpty.new())
		add_child(button)
		if action == "language":
			_language = button
			button.mouse_entered.connect(queue_redraw)
			button.mouse_exited.connect(queue_redraw)
			button.pressed.connect(_open_language)
			continue
		button.mouse_entered.connect(func() -> void:
			if button in _buttons:
				_choose(_buttons.find(button))
		)
		button.button_down.connect(queue_redraw)
		button.button_up.connect(queue_redraw)
		button.pressed.connect(func() -> void:
			if button in _buttons:
				_activate(_buttons.find(button))
		)
		_buttons.append(button)
	resized.connect(_layout)
	InputGlyphs.device_changed.connect(func(_pad: bool, _style: String) -> void: queue_redraw())
	GameData.language_changed.connect(func(_lang: String) -> void: _refresh())
	GameData.settings_changed.connect(_apply_motion)
	_refresh()


func _layout() -> void:
	var padding := InputGlyphs.safe_insets(size)
	_safe = Rect2(Vector2(padding.x, padding.y), size - Vector2(padding.x + padding.z, padding.y + padding.w))
	# At 4:3 crop the sides, at 21:9 extend the shaded cloister. Neither the
	# kitten nor the top of the moon may disappear beyond the player's screen.
	var aspect := float(VISTA.get_width()) / VISTA.get_height()
	var height := clampf(size.x / aspect, size.y, size.y * 1.10)
	var art := Vector2(height * aspect, height).round()
	var start := size.x - art.x
	_vista = Rect2(Vector2(start * 0.34 if start < 0 else start, (size.y - art.y) * 0.5).round(), art)
	var empty_width := _point(Vector2(0.395, 0.0)).x - _safe.position.x
	_column = roundf(_safe.position.x + maxf(207, empty_width * 0.5))
	_heading = roundf(_safe.position.y + _safe.size.y * 0.255)
	var label := _language.accessibility_name
	var label_width := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
	_language.size = Vector2(minf(282, ceilf(label_width) + 108), 48)
	_language.position = Vector2(_safe.end.x - _language.size.x - 24, 20 + _safe.position.y)
	var pitch := clampf((_safe.size.y * 0.43) / _buttons.size(), 46.0, 62.0)
	var first := _heading + 145.0 + maxf(0, (5 - _buttons.size()) * 14.0)
	first = minf(first, _safe.end.y - 122 - pitch * (_buttons.size() - 1))
	for i in _buttons.size():
		var button := _buttons[i]
		button.size = Vector2(346, pitch - 2)
		button.position = (Vector2(_column, first + i * pitch) - button.size * 0.5).round()
	queue_redraw()


func _point(uv: Vector2) -> Vector2:
	return (_vista.position + _vista.size * uv).round()


func _open_language() -> void:
	if active:
		action_requested.emit("language")


func _refresh() -> void:
	_language.accessibility_name = GameData.language_name()
	var start := GameData.loc("继续游戏", "Continue") if _has_save else GameData.loc("开始游戏", "Play")
	var labels: Array[String] = [start, GameData.loc("选关", "Levels"), GameData.loc("新游戏", "New game"),
			GameData.loc("切换存档", "Load game"), GameData.loc("设置", "Settings"), GameData.loc("退出游戏", "Quit game")]
	var show_saves: bool = _has_save and not GameData.developer_mode
	_active_slot = ""
	if show_saves:
		var slots: Array[Dictionary] = GameData.slot_summaries()
		var used: int = 0
		for i in slots.size():
			if slots[i].used:
				used += 1
				if slots[i].active:
					_active_slot = GameData.loc("存档 %d  ·  %02d  %s", "Save %d  ·  %02d  %s") % [
							i + 1, int(slots[i].level) + 1, GameData.level_name(slots[i].level)]
		if used < 2:
			_active_slot = ""
	_buttons.clear()
	for i in ACTIONS.size():
		var button: Button = get_node(ACTIONS[i])
		button.accessibility_name = labels[i]
		# Before the first puzzle, Play already goes to the island chart.
		button.visible = not ((ACTIONS[i] == "levels" and GameData.is_new_journey())
				or (ACTIONS[i] == "new_game" and not show_saves)
				or (ACTIONS[i] == "load_game" and _active_slot.is_empty()))
		if button.visible:
			_buttons.append(button)
	selected = mini(selected, _buttons.size() - 1)
	_layout()


func present(has_save: bool) -> void:
	_has_save = has_save
	selected = 0
	_stick = Vector2.ZERO
	_stick_held = false
	active = true
	_title_start = _clock
	_cast_start = _clock
	_splash = LANDING
	_gesture = 1.0
	_greeting = 1.0
	_refresh()
	visible = true
	for button in _buttons + [_language]:
		button.disabled = false
		button.mouse_filter = MOUSE_FILTER_STOP
	_apply_motion()
	if not GameData.prefs["reduced"]:
		modulate.a = 0.0
		_transition = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		_transition.tween_property(self, "modulate:a", 1.0, 0.24)


func dismiss() -> void:
	if not active:
		return
	active = false
	for button in _buttons + [_language]:
		button.disabled = true
		button.mouse_filter = MOUSE_FILTER_IGNORE
	set_process(false)
	if _transition and _transition.is_valid():
		_transition.kill()
	if GameData.prefs["reduced"]:
		visible = false
		return
	_transition = create_tween().set_parallel().set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_transition.tween_property(self, "modulate:a", 0.0, 0.16)
	_transition.chain().tween_callback(hide)


func _apply_motion() -> void:
	if not active:
		return
	if _transition and _transition.is_valid():
		_transition.kill()
	scale = Vector2.ONE
	modulate.a = 1.0
	set_process(not GameData.prefs["reduced"])
	if GameData.prefs["reduced"]:
		_clock = 0.0
		_title_start = 0.0
		_cast_start = 0.0
		_gesture = 1.0
		_greeting = 1.0
	queue_redraw()


func _choose(index: int) -> void:
	var next := posmod(index, _buttons.size())
	if active and selected != next:
		selected = next
		if not GameData.prefs["reduced"]:
			_gesture = 0.0
		queue_redraw()


func _activate(index: int) -> void:
	if active:
		_choose(index)
		action_requested.emit(String(_buttons[selected].name))


func handle_input(event: InputEvent) -> void:
	if not active:
		return
	# Optional greeting and water demonstration. Both leave the menu responsive.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var local: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		if GameData.prefs["reduced"]:
			return
		var uv := (local - _vista.position) / _vista.size
		if (local - _point(CAT)).length() < _vista.size.y * 0.108:
			_greeting = 0.0
			_cast_start = _clock
			_splash = LANDING
		elif (local - _point(MOON)).length() < _vista.size.y * 0.17 or (local - _point(BOAT)).length() < _vista.size.y * 0.07:
			_cast_start = _clock
			_splash = LANDING
		elif uv.x > 0.45 and uv.x < 0.71 and uv.y > 0.66:
			_cast_start = _clock - IMPACT
			_splash = uv
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_LEFT, KEY_UP, KEY_A, KEY_W: _choose(selected - 1)
			KEY_RIGHT, KEY_DOWN, KEY_D, KEY_S: _choose(selected + 1)
			KEY_TAB: _open_language()
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: _activate(selected)
			KEY_ESCAPE: _choose(0)
	elif event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT: _choose(selected - 1)
			JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT: _choose(selected + 1)
			JOY_BUTTON_A, JOY_BUTTON_START: _activate(selected)
			JOY_BUTTON_B: _choose(0)
			JOY_BUTTON_Y: _open_language()
	elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		_stick[event.axis] = event.axis_value
		if _stick.length() < 0.3:
			_stick_held = false
		elif not _stick_held and absf(event.axis_value) > 0.64:
			_stick_held = true
			_choose(selected + signi(roundi(event.axis_value)))


func _process(delta: float) -> void:
	_clock += delta
	_gesture = minf(1.0, _gesture + delta * 1.25)
	_greeting = minf(1.0, _greeting + delta)
	var tick := int(_clock * 20.0)
	if tick != _last_tick:
		_last_tick = tick
		queue_redraw()


func _ink(text: String, centre: Vector2, px: int, colour: Color) -> void:
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var offset := (_font.get_ascent(px) - _font.get_descent(px)) * 0.5
	draw_string(_font, (centre + Vector2(-w * 0.5, offset)).round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, colour)


func _spark(pos: Vector2, radius: float, ink: Color) -> void:
	var r := roundf(radius)
	draw_rect(Rect2((pos - Vector2(1, r)).round(), Vector2(2, 2 * r)), ink)
	draw_rect(Rect2((pos - Vector2(r - 1, 1)).round(), Vector2(2 * r - 2, 2)), ink)
	if r >= 6:
		draw_rect(Rect2((pos - Vector2(3, 3)).round(), Vector2(6, 6)), ink)
		draw_rect(Rect2((pos - Vector2(1, 1)).round(), Vector2(2, 2)), Color.WHITE)


func _glow(at: Vector2, width: float, height: float, colour: Color) -> void:
	var extent := Vector2(width, height)
	draw_texture_rect(_light, Rect2((at - extent).round(), extent * 2.0), false, colour)


const GLOBE := [
	"00011111000",
	"00100100100",
	"01001010010",
	"10010001001",
	"10010001001",
	"11111111111",
	"10010001001",
	"10010001001",
	"01001010010",
	"00100100100",
	"00011111000",
]


func _fit(label: String, maximum: int, width: float) -> int:
	var px := maximum
	while px > 12 and _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
	return px


func _language_button() -> void:
	var hot := _language.is_hovered() or _language.button_pressed
	var tone := MINT if hot else CREAM
	var box := _language.get_rect()
	draw_rect(box.grow_individual(0, -4, 0, -4), Color("#06113096"))
	draw_rect(box.grow_individual(-4, 0, -4, 0), Color("#06113096"))
	var at := box.position + Vector2(13, 13)
	for row in GLOBE.size():
		for col in GLOBE[row].length():
			if GLOBE[row][col] == "1":
				draw_rect(Rect2(at + Vector2(col, row) * 2, Vector2(2, 2)), tone)
	var label := _language.accessibility_name
	_ink(label, box.get_center() - Vector2(6, 0), _fit(label, 21, box.size.x - 108), tone)
	if InputGlyphs.using_touch:
		return
	var keyboard := not InputGlyphs.using_gamepad
	var shortcut := "Tab" if keyboard else InputGlyphs.glyph("hint")
	var key := box.get_center() + Vector2(box.size.x * 0.5 - 31, 0)
	draw_rect(Rect2(key - Vector2(21, 13), Vector2(42, 26)), Color("#182944b3"))
	_ink(shortcut, key, 18, MINT)


func _spaced(word: String, centre: Vector2, px: int, gap: float, ink: Color) -> void:
	var widths := PackedFloat32Array()
	var total := -gap
	for ch in word:
		var w := _font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		widths.append(w)
		total += w + gap
	var left := centre.x - total * 0.5
	for i in word.length():
		_ink(word[i], Vector2(left + widths[i] * 0.5, centre.y), px, ink)
		left += widths[i] + gap


# Both marks are drawn at twice their display size. Keep every cut on an
# integer pixel and use the same fixed layout for all animation frames.
func _logo_rect(chinese: bool) -> Rect2:
	var mark := LOGO_ZH if chinese else LOGO_EN
	var extent := mark.get_size() * 0.5
	var centre := Vector2(_column, _heading + (-14 if chinese else 16))
	return Rect2((centre - extent * 0.5).round(), extent)


# The moon and its reflection share a centre column with the first stroke.
func _title_moon(base: Vector2, time: float) -> void:
	var light := 0.89 + 0.10 * sin(time * TAU / PERIOD)
	var centre := base - Vector2(0, 29)
	_glow(centre, 51, 44, Color("#79deeb", 0.15 * light))
	# Left edge and width in three-pixel cells, top to bottom.
	const CRESCENT := [
		[-2, 2], [-4, 3], [-5, 3], [-5, 3], [-6, 4], [-6, 4],
		[-6, 5], [-5, 5], [-5, 6], [-4, 9], [-3, 7], [-2, 4]
	]
	for row in CRESCENT.size():
		var span: Array = CRESCENT[row]
		var col := CREAM.lerp(GOLD, float(row) / 11.0)
		draw_rect(Rect2(centre.x + 3 * span[0], centre.y + 3 * (row - 6), 3 * span[1], 3), Color(col, light))
	var star := centre + Vector2(9, -6)
	var ink := Color(CREAM, 0.75 + 0.25 * cos(time * TAU / 4.4))
	draw_rect(Rect2(star - Vector2(1, 5), Vector2(2, 10)), ink)
	draw_rect(Rect2(star - Vector2(4, 1), Vector2(8, 2)), ink)


# The reflected bead gathers, falls and sets the lettering alight.
func _title_bead(base: Vector2, t: float, depth: float) -> void:
	var fall := smoothstep(0.52, 1.22, t)
	var onset := 0.65 + 0.35 * smoothstep(0.0, 0.55, t)
	var radius := onset * (1.0 - smoothstep(1.13, 1.24, t))
	if t > 3.1:
		fall = 0.0
		radius = 0.65 * smoothstep(3.1, PERIOD * 0.5, t)
	if radius > 0.08:
		var at := base + Vector2(0, radius * 9 + (depth - radius * 9) * fall * fall)
		_glow(at, 18, 20, Color("#69ffed", 0.20 * radius))
		for j in 8:
			var width := maxi(1, roundi(float([1, 2, 3, 4, 5, 5, 4, 2][j]) * radius))
			var ink := MINT.lerp(Color("#5ab2d2"), float(j) / 8.0)
			draw_rect(Rect2(at.x - width, roundf(at.y + (2 * j - 7) * radius), 2 * width, ceilf(2 * radius)), ink)
		if radius > 0.55:
			draw_rect(Rect2(at.round() + Vector2(-2, 1), Vector2(2, 2)), CREAM)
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
				draw_rect(Rect2((base + point).round(), Vector2(2 + j % 3, 1)), Color(MINT, 0.8 * (1 - u)))


func _logo() -> void:
	var chinese: bool = GameData.prefs.lang in ["zh", "zh_TW"]
	var mark := LOGO_ZH if chinese else LOGO_EN
	var box := _logo_rect(chinese)
	var motion: bool = GameData.prefs.ambient and not GameData.prefs.reduced
	var age := maxf(0, _clock - _title_start) if motion else 1.0
	var t := fposmod(age, PERIOD * 0.5) if motion else 0.52
	var source := box.position + (Vector2(42, 57) if chinese else Vector2(272, 19))
	_glow(box.get_center(), 240, 118, Color("#277fae12"))
	if chinese:
		_title_moon(source, age)
	_title_bead(source, t, 35 if chinese else 33)

	# The title settles once on opening. One soft band of reflected light
	# travels across the strokes after each impact. No repeated bobbing.
	var edges := [0, 84, 183, 273, 384] if chinese else [0, 54, 114, 180, 237, 306, 384]
	var sweep := lerpf(source.x if chinese else box.position.x - 20, box.end.x + 55, clampf((t - 1.16) / 2.0, 0, 1))
	var strength := smoothstep(1.13, 1.32, t) * (1.0 - smoothstep(2.94, 3.27, t))
	for i in edges.size() - 1:
		var settle := smoothstep(0.0, 0.65, age - 0.067 * i)
		var lift := 3.0 * roundf(2.0 * (1.0 - settle)) if not chinese or i != 0 else 0.0
		var rect := Rect2(box.position + Vector2(edges[i], lift), Vector2(edges[i + 1] - edges[i], box.size.y))
		var uv := Rect2(Vector2(2 * edges[i], 0), rect.size * 2.0)
		var value := 0.62 + 0.38 * settle
		draw_texture_rect_region(mark, rect, uv, Color(0.90, 0.94, 1.0, value))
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
					Rect2(band.position * 2, band.size * 2), Color(1.7, 1.38, 1.12, 0.96 * gleam))
	var extent := Vector2(280, 16) if chinese else Vector2(144, 16)
	var at := Vector2(_column, _heading + (61 if chinese else -44))
	var colour := Color("#b5d5de") if chinese else CREAM
	colour.a = 0.6 + 0.4 * smoothstep(0.3, 1.0, age)
	draw_texture_rect_region(CAPTION, Rect2((at - extent * 0.5).round(), extent),
			Rect2(0, 0, 1120 if chinese else 576, 64), colour)
	for side in [-1, 1]:
		var start := 152.0 if chinese else 86.0
		var rail := 26.0 if chinese else 47.0
		var p := at + Vector2(side * start, 0)
		draw_rect(Rect2(p.x - (rail if side < 0 else 0.0), p.y, rail, 1.0), Color("#80b3bf88"))
		draw_rect(Rect2(p.x - 1, p.y - 1, 3, 3), Color("#f9ce91"))


func _signature() -> void:
	var anchor := Vector2(_column, _safe.end.y - 41)
	var at := (anchor + Vector2(-76, -10)).floor()
	for j in FINCH.size():
		for i in FINCH[j].length():
			if FINCH[j][i] == "x":
				draw_rect(Rect2(at + Vector2(i, j) * 2, Vector2(2, 2)), Color("#b2c9cd"))
	_spaced("MetaFinch", anchor + Vector2(19, 0), 20, 2, Color("#b2c9cd"))


func _actions() -> void:
	_language_button()
	for i in _buttons.size():
		var b := _buttons[i]
		var centre := b.get_rect().get_center()
		var hot := i == selected
		var px := _fit(b.accessibility_name, 32 if hot else 26, b.size.x - 74)
		if b.button_pressed:
			centre.y += 2
		if hot:
			var half := _font.get_string_size(b.accessibility_name, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5
			_glow(centre, half + 94, 35, Color("#3998cb32"))
			var drift := sin(_clock * 2.1) * 1.5 + (1.0 - _gesture) * 5
			for side in [-1, 1]:
				var tip := (centre + Vector2((half + 21 + drift) * side, 0)).round()
				_glow(tip, 18, 18, Color("#ffb64838"))
				# Small reflected lozenges echo the bead on the title.
				for row in 5:
					var radius := 5.0 - absf(row - 2) * 2.0
					draw_rect(Rect2(tip.x - radius, tip.y - 5 + row * 2, radius * 2, 2), GOLD if row < 3 else MINT)
				for j in 4:
					var p := tip + Vector2(side * (8 + 6 * j) - 3, 0)
					draw_rect(Rect2(p, Vector2(6, 1)), Color(GOLD, 0.72 - 0.17 * j))
		_ink(b.accessibility_name, centre, px, CREAM if hot else Color("#a9c3d7"))
	if not _active_slot.is_empty():
		_ink(_active_slot, Vector2(_column, _safe.end.y - 86), _fit(_active_slot, 18, 385), Color("#90aebf"))
	_signature()


# A single low-resolution light mask in painting coordinates. It is sampled
# with a linear filter over the pixel art, never over the type or controls.
static func _night_mask() -> Image:
	const RES := Vector2i(320, 180)
	var shade := Image.create_empty(RES.x, RES.y, false, Image.FORMAT_RGBA8)
	for y in RES.y:
		for x in RES.x:
			var uv := (Vector2(x, y) + Vector2(0.5, 0.5)) / Vector2(RES)
			var moon := ((uv - MOON) * Vector2(1.7778, 1.0)).length()
			var dark := 0.51 - 0.21 * (1.0 - smoothstep(0.17, 0.46, moon))
			dark *= 0.17 + 0.83 * smoothstep(0.149, 0.238, moon)
			# Narrow the reflection towards the foot of the harbour.
			var width := 0.082 + 0.088 * maxf(0.0, uv.y - 0.61)
			var path := 1.0 - smoothstep(0.002, width, absf(uv.x - 0.666))
			dark *= 1.0 - 0.54 * path * smoothstep(0.55, 0.63, uv.y)
			dark *= 0.50 + 0.50 * smoothstep(0.31, 0.5, uv.x)
			# Protect the ship lantern, the tower, and two lamps in the arcade.
			var lamp := minf(((uv - BOAT) * Vector2(1, 0.55)).length(),
					((uv - Vector2(0.939, 0.39)) * Vector2(1, 0.55)).length())
			lamp = minf(lamp, uv.distance_to(Vector2(0.57, 0.29)) * 1.24)
			lamp = minf(lamp, uv.distance_to(Vector2(0.831, 0.54)) * 1.65)
			dark *= 0.29 + 0.71 * smoothstep(0.0, 0.034, lamp)
			# The left ear catches moonlight while the body faces away.
			var rim := ((uv - Vector2(0.734, 0.60)) * Vector2(1.0, 0.54)).length()
			dark *= 0.47 + 0.53 * smoothstep(0.005, 0.052, rim)
			shade.set_pixel(x, y, Color(0.006, 0.016, 0.095, dark))
	return shade


func _lights(t: float) -> void:
	# Lights stay attached to their actual windows and their reflections.
	for loc: Vector2 in [Vector2(0.939, 0.39), Vector2(0.57, 0.29), Vector2(0.831, 0.54), BOAT]:
		var power := 0.24 + 0.04 * sin(t * 2.4 + loc.x * 15.0) + 0.013 * sin(t * 5.2)
		_glow(_point(loc), 46, 41, Color(GOLD, power))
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
	if _greeting < 1.0:
		var star := _point(CAT) + Vector2(32, -41 - 48 * _greeting)
		var flash := sin(_greeting * PI)
		_glow(star, 42, 42, Color(GOLD, flash * 0.6))
		_spark(star, 12 * flash + 1, Color(GOLD, flash))


func _drop(t: float) -> void:
	# A bead collects under the moon, falls with acceleration, and sends
	# rings through the moon path. Anchors are in the painted sea's coordinates.
	var age := t - _cast_start
	var phase := fposmod(age, PERIOD)
	var landing := _splash if age < PERIOD else LANDING
	if GameData.prefs.reduced or not GameData.prefs.ambient:
		phase = IMPACT + 0.5
		landing = LANDING
	var from := _point(Vector2(0.711, 0.369))
	var to := _point(landing)
	var k := _vista.size.y / 720.0
	if phase < IMPACT:
		var falling := maxf(0, (phase - 0.6) / (IMPACT - 0.6))
		var at := Vector2(lerpf(from.x, to.x, falling), lerpf(from.y, to.y, falling * falling))
		var r := k * smoothstep(0, 0.54, phase)
		if r < 0.05:
			return
		_glow(at, 27 * r, 34 * r, Color("#87fff694"))
		var row := (2.0 + falling) * r
		for j in 10:
			var w := float([1, 2, 3, 4, 6, 7, 7, 7, 5, 3][j]) * r
			var xy := (at + Vector2(-w, (j - 6) * row)).round()
			draw_rect(Rect2(xy, Vector2(w * 2, row).ceil()), MINT)
			if j < 9 and w > r:
				var ink := NAVY.lerp(Color("#157b95"), pow(j / 9.0, 3))
				draw_rect(Rect2(xy + Vector2(r, 0).round(), Vector2(w * 2 - r * 2, row).ceil()), ink)
		draw_rect(Rect2((at + Vector2(-4, -2) * r).round(), Vector2(2, 3) * r), CREAM)
		return
	var elapsed := phase - IMPACT
	if elapsed > 2.7:
		return
	_glow(to, 115 * k, 32 * k, Color(MINT, 0.48 * maxf(0, 1.0 - elapsed)))
	for ring in 3:
		var u := (elapsed - ring * 0.20) / 2.25
		if u <= 0.0 or u >= 1.0:
			continue
		var radius := (1.0 - (1.0 - u) * (1.0 - u)) * 128.0 * k
		for j in 40:
			var angle := TAU * j / 40
			var loc := to + Vector2(cos(angle), sin(angle) * 0.19) * radius
			var w := maxf(2.0, radius * 0.15 * absf(sin(angle)))
			var opacity := (1.0 - u) * (0.85 if j % 3 else 0.53)
			draw_rect(Rect2((loc - Vector2(w / 2.0, 0)).round(), Vector2(ceilf(w), 2)), Color(MINT, opacity))


func _draw() -> void:
	if not visible:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color("#010b23"))
	draw_texture_rect(VISTA, _vista, false)
	draw_texture_rect(_night, _vista, false)
	if _vista.position.x > 0:
		draw_texture_rect(_wash, Rect2(_vista.position.x, 0, 240, size.y), false)
	var time := _clock if GameData.prefs.ambient and not GameData.prefs.reduced else 0.0
	_lights(time)
	_drop(time)
	_logo()
	_actions()
