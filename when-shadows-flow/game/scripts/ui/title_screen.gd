class_name TitleScreen
extends Control

## The cave lives in the scene below this overlay. All title art uses the
## same logical pixels as the HUD, independent of the 3D rendering budget.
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
const PAW := [
	"..ddd..",
	".dwwwd.",
	"dwwwwwd",
	"dwpwpwd",
	"dswpwwd",
	".dswwd.",
	".dswwd.",
	"..swwd.",
	"...sd.."
]

var active := false
var selected := 0
var _has_save := false
var _active_slot: String = ""
var _buttons: Array[Button] = []
var _font: Font
var _clock := 0.0
var _last_tick := -1
var _transition: Tween
var _stick_held := false
var _stick := Vector2.ZERO
var _logo_at := Vector2.ZERO
var _shore := Vector2.ZERO
var _cursor_y := 0.0
var _gesture := 1.0
var _greeting := 1.0
var _light: GradientTexture2D
var _wash: GradientTexture2D


func _ready() -> void:
	theme = UITheme.build_theme()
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
	_wash.fill_to = Vector2(1, 0)
	_wash.width = 128
	_wash.height = 1
	_wash.gradient = Gradient.new()
	_wash.gradient.colors = PackedColorArray([Color("#060f2bb0"), Color("#060f2ba0"), Color("#060f2b00")])
	_wash.gradient.offsets = PackedFloat32Array([0.0, 0.44, 1.0])
	_font = get_theme_font("font", "Button")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process(false)
	for i in ACTIONS.size():
		var button := Button.new()
		button.name = ACTIONS[i]
		button.focus_mode = Control.FOCUS_NONE
		button.flat = true
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for style in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			button.add_theme_stylebox_override(style, StyleBoxEmpty.new())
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
		add_child(button)
	resized.connect(_layout)
	GameData.language_changed.connect(func(_lang: String) -> void: _refresh())
	GameData.settings_changed.connect(_apply_motion)
	_refresh()


func _layout() -> void:
	# Keep the menu and island composed as a pair on widescreen displays.
	var mid := (size * 0.5).round()
	var spread := clampf(size.x * 0.228, 288.0, 408.0)
	var menu := mid + Vector2(-spread, -14)
	_logo_at = menu - Vector2(0, 152)
	_shore = mid + Vector2(spread - 38, 206)
	var pitch: int = 66 - 6 * (_buttons.size() - 4)
	if not _active_slot.is_empty():
		_logo_at.y -= 16
		menu.y += 12
	if size.y >= 1070 and size.y > size.x * 0.80:
		_logo_at = mid - Vector2(0, 430)
		_shore = mid + Vector2(0, 139)
		menu = mid + Vector2(0, 256)
		pitch = mini(pitch, 47)
	_shore = _shore.round()
	for i in _buttons.size():
		var button := _buttons[i]
		button.size = Vector2(284, pitch - 4)
		button.position = (menu + Vector2(0, pitch * i) - button.size * 0.5).round()
	_cursor_y = _buttons[selected].get_rect().get_center().y
	pivot_offset = mid
	queue_redraw()


func _refresh() -> void:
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
	_gesture = 1.0
	_greeting = 1.0
	_refresh()
	visible = true
	for button in _buttons:
		button.disabled = false
		button.mouse_filter = MOUSE_FILTER_STOP
	_apply_motion()
	if not GameData.prefs["reduced"]:
		scale = Vector2.ONE * 0.966
		modulate.a = 0.0
		_transition = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		_transition.tween_property(self, "scale", Vector2.ONE, 0.38)
		_transition.tween_property(self, "modulate:a", 1.0, 0.24)


func dismiss() -> void:
	if not active:
		return
	active = false
	for button in _buttons:
		button.disabled = true
		button.mouse_filter = MOUSE_FILTER_IGNORE
	set_process(false)
	if _transition and _transition.is_valid():
		_transition.kill()
	if GameData.prefs["reduced"]:
		visible = false
		return
	_transition = create_tween().set_parallel().set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_transition.tween_property(self, "scale", Vector2.ONE * 1.028, 0.16)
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
		_gesture = 1.0
		_greeting = 1.0
		_cursor_y = _buttons[selected].get_rect().get_center().y
	queue_redraw()


func _choose(index: int) -> void:
	var next := posmod(index, _buttons.size())
	if active and selected != next:
		selected = next
		if GameData.prefs["reduced"]:
			_cursor_y = _buttons[selected].get_rect().get_center().y
		else:
			_gesture = 0.0
		queue_redraw()


func _activate(index: int) -> void:
	if active:
		_choose(index)
		action_requested.emit(String(_buttons[selected].name))


func handle_input(event: InputEvent) -> void:
	if not active:
		return
	# Optional greeting. The ordinary play action is never behind this.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var local: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		if not GameData.prefs["reduced"] and Rect2(_shore + Vector2(-4, -326), Vector2(170, 176)).has_point(local):
			_greeting = 0.0
			_gesture = 0.0
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_LEFT, KEY_UP, KEY_A, KEY_W: _choose(selected - 1)
			KEY_RIGHT, KEY_DOWN, KEY_D, KEY_S: _choose(selected + 1)
			KEY_TAB: _choose(selected + (-1 if event.shift_pressed else 1))
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: _activate(selected)
			KEY_ESCAPE: _choose(0)
	elif event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT: _choose(selected - 1)
			JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT: _choose(selected + 1)
			JOY_BUTTON_A, JOY_BUTTON_START: _activate(selected)
			JOY_BUTTON_B: _choose(0)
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
	_cursor_y = lerpf(_cursor_y, _buttons[selected].get_rect().get_center().y, 1.0 - exp(-delta * 25.0))
	var tick := int(_clock * 30.0)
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


func _pixel(x: float, y: float, w: float, h: float, ink: Color) -> void:
	draw_rect(Rect2(_shore + Vector2(x, y).round() * 4.0, Vector2(w, h).round() * 4.0), ink)


func _title_line(word: String, centre: Vector2, px: int, track: float) -> void:
	var widths := PackedFloat32Array()
	var total := -track
	for ch in word:
		var w := _font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		widths.append(w)
		total += w + track
	var x := centre.x - total * 0.5
	for i in word.length():
		var pos := Vector2(x + widths[i] * 0.5, centre.y)
		var cyan := word[i] == "流" or (word.ends_with("FLOW") and i >= word.length() - 4)
		var shade := Color("#137285") if cyan else Color("#886251")
		_ink(word[i], pos + Vector2(3, 9), px, NAVY)
		_ink(word[i], pos + Vector2(0, 5), px, shade)
		_ink(word[i], pos, px, MINT if cyan else CREAM)
		x += widths[i] + track


func _logo() -> void:
	var p := _logo_at.round()
	if GameData.is_en():
		_title_line("WHEN", p - Vector2(0, 65), 36, 9)
		_title_line("SHADOWS FLOW", p, 72, 1)
	else:
		_title_line("影子会流", p - Vector2(0, 10), 108, 14)
	# Broken reflections under the letters share the rhythm of the spring.
	for side: int in [-1, 1]:
		var edge := p + (Vector2(side * 96, -65) if GameData.is_en() else Vector2(side * 258, -4))
		_spark(edge, 9.0 + sin(_clock * 1.8 + side), GOLD)
		_spark(edge + Vector2(16 * side, -15), 4, MINT)
		for j in 6:
			var length := 32 + (j * 23) % 51
			var slide := sin(_clock + 1.9 * j + side) * 6.0
			var x := side * (28 + (j * 65) % 138 + slide + (length if side < 0 else 0))
			draw_rect(Rect2(p + Vector2(roundf(x), 67 + j * 3), Vector2(length, 2)), Color(MINT, 0.31 - j * 0.04))
	_spark(p + Vector2(0, 72), 7, GOLD)


func _moon() -> void:
	# Behind the spring, warm moonlight grades down into a flooded cave.
	var at := _shore + Vector2(0, -288)
	_glow(at, 318, 322, Color("#5cf8d94d"))
	for row in range(-47, 48):
		var half := floorf(sqrt(47.0 * 47.0 - row * row))
		if half < 2:
			continue
		var t := (row + 47.0) / 94.0
		var colour := Color("#ffedc9").lerp(Color("#6bd5c8"), smoothstep(0.0, 0.74, t))
		colour.a = 0.96 - 0.93 * smoothstep(0.0, 0.82, t)
		_pixel(-half, -72 + row, half * 2.0, 1, colour)
		if row < 8 and (row < -32 or row % 11 > -9):
			for side: int in [-1, 1]:
				_pixel(half * side + (-1 if side == 1 else 0), -72 + row, 1, 1, Color(CREAM, 0.42 - 0.35 * t))
	# Gaps between the reeds pick up bars of cold mist.
	for i in 13:
		var side := -1.0 if i % 2 else 1.0
		var x := side * (19.0 + (i * 11) % 36 + sin(_clock * 0.28 + i) * 3)
		var length := 9 + (i * 23) % 29
		_pixel(x - length * 0.5, -61 - (i * 7) % 44, length, 1 + i % 2, Color("#9ce4d934"))
	_spark(at + Vector2(-28, -106), 11 + sin(_clock), Color("#fffbdd"))


func _ledge(x: int, y: int, w: int) -> void:
	# Long vertical fractures tie each piece of slate into the water.
	_pixel(x, y, w, -y, Color("#101e3a"))
	for i in range(1, w - 3, 5):
		var h := 2 + posmod(i * 37 + (i * i) + 13 + x, -y - 2)
		_pixel(x + i, y + 1, 4, -y - 1, Color("#102843"))
		_pixel(x + i, y + 1, 4, h, Color("#193955"))
		_pixel(x + i, y + 1, 1, h * 0.68, Color("#266074"))
		_pixel(x + i, y + 1, 4, h * 0.52, Color("#27516b"))
	_pixel(x, y, w, 3, Color("#367987"))
	_pixel(x + 1, y - 2, w - 2, 2, Color("#60b7b1"))
	_pixel(x + 3, y - 3, w - 6, 1, Color("#a0ded0"))
	for i in range(1, w - 3, 4):
		_pixel(x + i, y - 1, 3, 1, Color("#5ed6b9"))
		_pixel(x + i, y + 1, 3, 1 + (i * 3) % 7, Color("#2c8a86"))


func _reed(x: int, y: int, height: int, warm: bool) -> void:
	var shift := roundi(sin(_clock * 1.3 + x) * 0.68)
	_pixel(x, y - height + 3, 1, height, Color("#207274"))
	_pixel(x + shift, y - height, 1, 4, Color("#48b29f"))
	_pixel(x + 1, y - 4, 2, 1, Color("#55ab80"))
	_pixel(x + 2, y - 6, 2, 2, Color("#69c894"))
	_pixel(x - 2, y - 6, 2, 2, Color("#388a79"))
	var hue := GOLD if warm else MINT
	var cap := _shore + Vector2(x + shift, y - height) * 4.0
	_glow(cap, 24, 28, Color(hue, 0.28))
	_pixel(x - 1 + shift, y - height, 3, 2, hue)
	_pixel(x + shift, y - height - 1, 1, 2, CREAM)


func _spring() -> void:
	_ledge(-73, -15, 36)
	_ledge(-45, -28, 37)
	_ledge(-12, -35, 58)
	_ledge(45, -22, 24)
	_ledge(58, -9, 19)
	for sprig in [Vector3i(-71, -16, 10), Vector3i(-68, -16, 6),
				Vector3i(-41, -29, 9), Vector3i(-10, -36, 12), Vector3i(-5, -36, 8),
				Vector3i(41, -35, 10), Vector3i(49, -23, 8), Vector3i(56, -23, 17), Vector3i(62, -23, 13)]:
		_reed(sprig.x, sprig.y, sprig.z, sprig.z % 3 == 1)
	# Hairline veins and moss spill between the carved stones.
	for i in 22:
		var stem := -10 + posmod(i * 13, 55)
		var length := 2 + posmod(i * 17, 11)
		_pixel(stem, -34, 1, length, Color("#275b67"))
		if length > 5:
			_pixel(stem + 1, -36 + length, 1, 1, Color("#409884"))
			_pixel(stem - 1, -38 + length, 2, 1, Color("#33877a"))
	for i in 8:
		_pixel(5 + i * 4, -13 + (i * 17) % 12, 2 + i % 4, 1, Color("#24506b"))
	# A continuous curtain below the lip, with descending glints on top.
	_pixel(-34, -29, 16, 31, Color("#178db4"))
	_pixel(-34, -30, 15, 30, Color("#24d8cc9d"))
	_pixel(-34, -30, 16, 1, MINT)
	for i in 13:
		var x := -34 + posmod(i * 7, 16)
		_pixel(x, -29, 1, 30, Color(MINT, 0.15 + 0.07 * (i % 4)))
		var phase := fposmod(_clock * 1.14 + i * 0.38, 1.0)
		_pixel(x, -29 + 31 * phase, 1, minf(4.0 + (i % 4), 31.0 * (1.0 - phase)), Color(MINT, 0.85))
	# A single pool grounds the island and carries the reflected light.
	_glow(_shore - Vector2(91, 5), 146, 44, Color("#46ebe977"))
	for i in 54:
		var x := posmod(i * 67, 176) - 79 + 2.2 * sin(_clock + 0.91 * i)
		var y := posmod(i * 3, 19)
		var tint := MINT if x < 0 else Color("#8eb5d7")
		_pixel(x, y, 1 + i % 11, 1, Color(tint, 0.32 - 0.013 * y))
	for i in 21:
		var w := 24.0 - i * 0.9
		var start := -26.0 - w * 0.5 + 5.0 * sin(1.3 * i + _clock * 1.6)
		if i % 3 != 1:
			_pixel(start, i, w, 1, Color(MINT, 0.55 - i * 0.023))
	for i in 11:
		var t := fposmod(i * 0.21 + _clock * 1.2, 1.0)
		var x := -26.0 + (1 if i % 2 else -1) * (4 + t * i)
		_pixel(x, -sin(PI * t) * (2 + i % 5), 1 + i % 2, 1, Color.WHITE)
	_ripple(-26, 0, fposmod(_clock * 0.75, 1.0))


func _ripple(x: int, y: int, t: float) -> void:
	var w := 8.0 + t * 22
	var c := Color(MINT, 0.63 * (1.0 - t))
	for side: int in [-1, 1]:
		_pixel(x - w * 0.75, y + side * roundf(w / 6.0), w * 1.5, 1, c)
		_pixel(x - w, y + side * roundf(w / 10.0), w * 0.25, 1, c)
		_pixel(x + w * 0.75, y + side * roundf(w / 10.0), w * 0.25, 1, c)
# The spring tells a short story without interrupting the menu. The beam
# lands on slate first, then water fills its shadow, then the ember fades.
func _shadow_time() -> float:
	return 2.13 if GameData.prefs["reduced"] else fposmod(_clock, 6.8)


func _shadow_pool(x: float, y: float, water: float) -> void:
	var shade := Color("#08142e").lerp(Color("#118998"), water)
	for i in range(-3, 4):
		var half := 14 - absi(i) * 3
		_pixel(x - half, y + i, 2 * half, 1, shade)
		var edge := Color("#315b75").lerp(MINT, water)
		for sign_x: int in [-1, 1]:
			_pixel(x + sign_x * (half - 1) - 1, y + i, 2, 1, edge)


func _ember(x: float, floor_y: float, flame: float) -> void:
	if flame < 0.04:
		return
	var cx := roundf(x)
	var unit := roundf(10.0 * flame)
	var y := floor_y - 1.55 * unit
	_glow(_shore + Vector2(cx, y) * 4.0, 83, 79, Color(1.0, 0.29, 0.14, 0.62 * flame))
	# Cut the cap and two shaded faces from the same isometric grid.
	for i in int(unit):
		var rise := floorf(i * 0.5)
		for side: int in [-1, 1]:
			var col := cx + (i if side > 0 else -1 - i)
			_pixel(col, y - (unit - i + 1) * 0.5, 1, (unit - i + 1) * 0.5, Color("#ffab69"))
			_pixel(col, y, 1, unit, Color("#c23458") if side > 0 else Color("#fa574b"))
			_pixel(col, y, 1, (unit - i) * 0.5, Color("#ff8761"))
			_pixel(col, y + unit, 1, (unit - i) * 0.5, Color("#972a52") if side > 0 else Color("#e94248"))
			_pixel(col, y + rise - unit * 0.5, 1, 1, Color("#ffe297"))
			_pixel(col, y + unit * 0.5 - rise, 1, 1, Color("#ffefae") if side < 0 else Color("#ff9774"))
	_pixel(cx - unit, y, 1, unit, Color("#ff9174"))
	if unit >= 8:
		# A small tongue of white fire on the forward face.
		const WIDTHS := [1, 2, 2, 4, 5, 5, 3]
		for j in 7:
			var off := -1 if j < 3 else 0
			_pixel(cx - 5 + off - floorf(WIDTHS[j] * 0.5), y + 5 + j, WIDTHS[j], 1, CREAM)
		_pixel(cx - 4, y + 7, 1, 1, CREAM)
		_pixel(cx - 6, y + 10, 2, 2, GOLD)
		for i in 4:
			var t := fposmod(_clock * 0.78 + i * 0.23, 1.0)
			_pixel(cx + 4 * i - 6 + 1.3 * sin(i + t * 6), y - 4 - 11 * t, 1, 1 + int(i == 1), Color(GOLD, 1.0 - t))


func _flowing_shadow(crystal_y: float) -> float:
	var t := _shadow_time()
	var reach := smoothstep(0.38, 1.82, t) - smoothstep(3.76, 5.12, t)
	var front := smoothstep(1.65, 2.54, t)
	var wet := smoothstep(2.30, 2.55, t) - smoothstep(4.14, 5.62, t)
	var heat := 1.0 - smoothstep(2.43, 2.86, t) + smoothstep(5.38, 6.28, t)
	var start := Vector2(-26, crystal_y + 7)
	var end := Vector2(lerpf(-26.0, -57.0, reach), lerpf(-30.0, -17.0, reach))
	var depth := roundi(end.y - start.y)
	for i in (depth if reach > 0.0 else 0):
		var s := float(i) / depth
		var x := lerpf(start.x, end.x, s)
		var half := roundf(9.0 + 4.0 * s)
		var flow := smoothstep(s - 0.09, s + 0.025, front)
		var colour := Color("#091931").lerp(Color("#1fc6c9"), flow)
		colour.a = reach * (0.08 + 0.52 * s)
		_pixel(x - half, start.y + i, half * 2, 1, colour)
		_pixel(x - half + 2, start.y + i, half * 2 - 4, 1, Color(MINT, 0.13 * flow * reach))
		if reach > 0 and flow > 0:
			var glint := fposmod(s - t * 0.91, 0.26)
			if glint < 0.045:
				_pixel(x - half * 0.65, start.y + i, half, 1, Color(MINT, reach * flow * 0.38))
	if reach > 0.05:
		_shadow_pool(end.x, end.y, wet)
	if wet > 0.0:
		_glow(_shore + Vector2(-57, -18) * 4, 87, 65, Color(MINT, wet * 0.48))
	_ember(-57, -17, heat)
	if t > 1.55 and t < 2.46:
		var p := start.lerp(end, front)
		_glow(_shore + p * 4, 30, 24, Color(MINT, 0.43))
		_pixel(p.x - 2, p.y - 1, 5, 3, MINT)
		_pixel(p.x - 1, p.y - 3, 3, 6, MINT)
		_pixel(p.x, p.y - 4, 1, 2, Color.WHITE)
		_pixel(p.x - 1, p.y - 1, 2, 2, CREAM)
	if t > 2.41 and t < 3.64:
		var u := (t - 2.41) / 1.23
		_ripple(-57, -17, u)
		for i in 10:
			var j := -1 if i % 2 == 0 else 1
			var dx := j * (3.0 + u * (8 + posmod(i * 7, 16)))
			var lift := sin(PI * sqrt(u)) * (9 + posmod(i * 11, 18))
			_pixel(-57 + dx, -17 - lift, 1 + i % 2, 2, Color(MINT if i % 3 else CREAM, 1 - u))
		for i in 6:
			_pixel(-64 + 3 * i + sin(u * 7 + i) * 2, -25 - (15 + 2 * i) * u, 3, 2, Color(CREAM, sin(u * PI) * 0.44))
	return reach


func _crystal() -> void:
	var y := -65.0 + roundf(sin(_clock * 1.9) * 1.6)
	var x := -26.0
	var at := _shore + Vector2(x, y) * 4.0
	_glow(at, 92, 94, Color("#47ffdcc5"))
	var reach := _flowing_shadow(y)
	# The spring below the crystal keeps running between casts.
	_pixel(-34, -31, 16, 1, Color("#206e84"))
	for i in 6:
		_pixel(x - 8 + i, y + 6, 16 - 2 * i, -37 - y, Color("#4ffff5", 0.09 * (1.0 - reach)))
	var fall := fposmod(0.55 + _clock * 5.0 / 6.8, 1.0)
	if reach < 0.55:
		if fall < 0.72:
			var t := fall / 0.72
			var drop := lerpf(y + 7, -32.0, t * t)
			_pixel(x - 1, drop - 2, 2, 3, MINT)
			_pixel(x, drop - 1, 1, 2, CREAM)
			_pixel(x, drop - 5, 1, 1, Color("#83fff3b8"))
		else:
			var t := (fall - 0.72) / 0.28
			_ripple(-26, -31, t)
			for side: int in [-1, 1]:
				_pixel(-26 + side * t * 11, -31 - 6 * sin(t * PI), 1, 1, MINT)
	# Three faces and a white droplet identify the same piece as in play.
	for i in 7:
		var w := (i + 1) * 2.0
		_pixel(x - w, y - 17 + i, w * 2.0, 1, Color("#c7ffea") if i < 2 else Color("#86f5e5"))
		_pixel(x - w, y + 11 - i, w * 2.0, 1, Color("#08749a"))
	_pixel(x - 14, y - 10, 28, 15, Color("#0b97ae"))
	for i in 14:
		var inset := floorf(i / 2)
		_pixel(x - 14 + i, y - 11 + inset, 1, 16, Color("#0bb5b8"))
		_pixel(x + i, y - 5 - inset, 1, 16, Color("#077990"))
		_pixel(x - 14 + i, y - 11 + inset, 1, 1, Color("#effff6"))
		_pixel(x + i, y - 5 - inset, 1, 1, Color("#64f4e7"))
		_pixel(x - 14 + i, y + 4 + inset, 1, 1, Color("#21dcda"))
		_pixel(x + i, y + 10 - inset, 1, 1, Color("#08babb"))
	# A travelling glint rolls over the bevel.
	for i in 8:
		_pixel(x + 3 + i, y + 2 - i, 2, 2, Color("#3cdce638"))
		_pixel(x - 8 + i, y - 9 - floorf(i * 0.5), 4, 1, Color("#ffffff6f"))
	var shine := fposmod(_clock * 0.32, 1.0)
	if shine < 0.38:
		_pixel(x + 1 + floorf(shine * 28), y - 4 - floorf(shine * 14), 2, 13, Color("#49dbef59"))
	_pixel(x - 14, y - 10, 1, 14, MINT)
	_pixel(x - 1, y - 4, 1, 14, Color("#5fedee"))
	_pixel(x + 13, y - 11, 1, 15, Color("#18c5cb"))
	for i in 8:
		var width := mini(3, int(i * 0.5)) if i < 7 else 2
		_pixel(x - 8 - width, y - 5 + i, 1 + width * 2, 1, Color.WHITE)
	_pixel(x - 10, y, 1, 1, Color("#0da89f"))
	_pixel(x - 9, y + 1, 2, 1, Color("#0da89f"))
	_spark(at + Vector2(-51, -42), 8.0 + sin(_clock * 2.8) * 2.0, Color.WHITE)
func _cat(feet: Vector2) -> void:
	var cast := _shadow_time()
	var wave := sin(_gesture * PI) if _gesture < 1.0 else pow(maxf(0.0, cos(_clock * 1.45)), 8.0)
	var lift := roundf(sin(_clock * 2.5) * 2.0 + wave * 3.0 - 3.0 * sin(PI * clampf((cast - 2.56) / 0.73, 0.0, 1.0)))
	var blink := (cast > 2.69 and cast < 3.28) or (_greeting > 0.09 and _greeting < 0.74) or fposmod(_clock, 4.65) > 4.5 or (_gesture > 0.39 and _gesture < 0.55)
	# Keep the tail tip in slow motion while its base stays tucked behind the feet.
	for outline in [true, false]:
		for i in 14:
			var t := float(i) / 13.0
			var curl := t * t * (0.5 + sin(_clock * 2.8) * 0.2)
			var tail := feet + Vector2(29.0 + roundf(91.0 * t - 67.0 * curl), -19.0 - roundf(53.0 * t * t))
			if outline:
				draw_rect(Rect2(tail, Vector2(20, 20)), FUR.d)
			else:
				draw_rect(Rect2(tail + Vector2(4, 4), Vector2(12, 12)), FUR.w)
	if _greeting < 1.0:
		var pos := feet + Vector2(4, -186 - roundf(36 * _greeting))
		var ink := Color(Color("#ffa296"), sin(_greeting * PI))
		_glow(pos, 42, 42, Color(ink, ink.a * 0.4))
		for row in 5:
			draw_rect(Rect2(pos + Vector2(-15 + 3 * row, 3 * row), Vector2(30 - 6 * row, 4)), ink)
		for side: int in [-1, 1]:
			draw_rect(Rect2(pos + Vector2(side * 7 - 5, -5), Vector2(10, 5)), ink)
	var origin := feet - Vector2(96, KITTEN.size() * 6)
	for y in KITTEN.size():
		var line: String = KITTEN[y]
		var x := 0
		while x < line.length():
			var first := x
			var code := line[x]
			x += 1
			while x < line.length() and line[x] == code:
				x += 1
			if code == ".":
				continue
			var ink: Color = FUR[code]
			var offset := lift if y < 21 else 0.0
			if code == "e" and blink:
				ink = FUR.w
			var corner := origin + Vector2(first * 6, y * 6 + offset)
			draw_rect(Rect2(corner, Vector2((x - first) * 6, 6 + (5 if y == 20 else 0))), ink)
	if blink:
		for eye in [7, 20]:
			var start := origin + Vector2(eye * 6, 78 + lift)
			draw_rect(Rect2(start + Vector2(6, -6), Vector2(18, 6)), FUR.e)
			draw_rect(Rect2(start, Vector2(6, 6)), FUR.e)
			draw_rect(Rect2(start + Vector2(24, 0), Vector2(6, 6)), FUR.e)
	# On focus change, dab a paw towards the dripping spring.
	for y in PAW.size():
		var paw := feet + Vector2(-81 - roundf((8 - y) * (0.75 + wave * 2.4)), -80 + y * 6)
		for x in PAW[y].length():
			var tone: String = PAW[y][x]
			if tone != ".":
				draw_rect(Rect2(paw + Vector2(x * 6, 0), Vector2(6, 6)), FUR[tone])


func _actions() -> void:
	var drift := roundf(sin(_clock * 2.4) * 2.0)
	if not _active_slot.is_empty():
		_ink(_active_slot, _buttons[0].get_rect().get_center() - Vector2(0, 42), 18, MINT)
	for i in _buttons.size():
		var b := _buttons[i]
		var centre := b.get_rect().get_center()
		var hot := i == selected
		var px := 36 if hot else 28
		var tint := CREAM if hot else Color("#c9e2eb")
		if hot:
			if b.button_pressed:
				tint = MINT
				centre.y += 2
			_glow(centre, 164, 55, Color("#4edbcc4a"))
		_ink(b.accessibility_name, centre + Vector2(1, 3), px, NAVY)
		_ink(b.accessibility_name, centre, px, tint)
	var cursor := Vector2(_buttons[selected].get_rect().get_center().x, roundf(_cursor_y))
	var inset: float = maxf(104.0, _font.get_string_size(_buttons[selected].accessibility_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x * 0.5 + 25.0)
	for side: int in [-1, 1]:
		var p := cursor + Vector2((inset + drift) * side, 0)
		_glow(p, 25, 25, Color("#ffd38d73"))
		_spark(p, 9, GOLD)
		for k in 3:
			var x := side * (15 + 10 * k)
			draw_rect(Rect2(p + Vector2(x, -1), Vector2(5 - k, 2)), Color(MINT, 0.83 - 0.2 * k))


func _draw() -> void:
	if not visible:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color("#04112d2b"))
	draw_texture_rect(_wash, Rect2(0, 0, size.x * 0.66, size.y), false)
	_moon()
	_spring()
	_crystal()
	if _gesture < 1.0:
		_ripple(20, 6, _gesture)
	_pixel(-1, -38, 38, 1, Color("#174466"))
	_cat(_shore + Vector2(80, -148))
	for i in 15:
		var t := _clock * (0.49 + 0.12 * (i % 3)) + 7.6 * i
		var side := -1 if i % 2 == 0 else 1
		var p := _shore + Vector2(side * (161 + (i * 53) % 125), -114 - (i * 43) % 294)
		_spark(p + Vector2(6 * sin(t), 8 * cos(t)), 3.8 + sin(t * 2.2), GOLD if i % 3 == 0 else MINT)
	_logo()
	_actions()
