extends Control

## Pixel illustrations share one integer-scaled canvas. The same skiff and
## answering lanterns return for the homecoming.
signal finished(ending: bool)
signal quay_covered

const LANDING_SECONDS := 1.52
const HANDOFF := 0.46
const LIFT_END := 2.68
var arrival := 1.0
var _bow_uv := Vector2.ZERO
var _moon_uv := Vector2.ZERO
var _landfall := 1.0
var _ink_alpha := 1.0
var _brush: Control
var _departing: Control
var _boat_zoom: float = 0.0
var _boat_origin: Vector2 = Vector2.ZERO
var _revealing: bool = false
var _reveal: Rect2 = Rect2()

# Echo the port's two working lights on the skiff, the skyline and the train.
# At dawn the sky warms, but the quay, bridge and windows keep their colours.
const Grid := preload("res://scripts/world/district_lights.gd")
const IslandArt := preload("res://scripts/ui/island_art.gd")
const IslandDialogue := preload("res://scripts/ui/island_dialogue.gd")
const NIGHT := Color("#091533")
const NEAR: Color = Grid.DEEP[0]
const STONE := Color("#305285")
const TEAL: Color = Grid.BUS[0]
const PEARL := Color("#fff7df")
const HONEY: Color = Grid.RELAY[0]
# Five opening captions lead into Tideport's localized illustration.
# The last line in DIALOGUE belongs to the separate homecoming sequence.
const PROLOGUE_PAGES: int = 5
const TIDEPORT_PAGE := PROLOGUE_PAGES
const DIALOGUE := [
	["月港的人造月亮，按分钟收费。", "In Moonport, light from the artificial moon is sold by the minute."],
	["上城买下了整夜。", "The upper city bought the whole night."],
	["可海里那一轮，谁也没付过钱。", "But no one ever paid for the moon in the sea."],
	["下城的摆渡人，用水晶捞起了一小片月光。", "A ferryman from the lower city caught a sliver of moonlight in a crystal."],
	["从此，水晶的影子里有了潮声。", "Ever since, you can hear the tide in a crystal’s shadow."],
	["天亮了。下城的月光账单上，写着零元。", "At dawn, the lower city’s bill for moonlight came to zero."],
]

# Page numbers change on input. The camera and the sea keep their own time.
# Anchor the small actions to entry, independent of time spent reading
# the previous page. Ambient waves and the turning moon never reset.
var _entered: PackedFloat64Array = PackedFloat64Array()
var _shot: float = 0.0
var _from_shot: float = 0.0
var _travel: float = 0.0
var _duration: float = 0.0
var _outgoing: Label
var _outgoing_alpha: float = 0.0
var page := 0
var clock := 0.0
var ending := false
var island_id := -1
var _font: Font
var _narration := Label.new()
var _still := false
var _weather_frozen := false
var _tick := -1
var _finger := -1
var _tap_start := Vector2.ZERO


func _ready() -> void:
	_brush = self
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	texture_filter = TEXTURE_FILTER_NEAREST
	_font = UITheme.get_font()
	_narration.name = "Narration"
	_narration.mouse_filter = MOUSE_FILTER_IGNORE
	_narration.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_narration.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_narration.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_narration.add_theme_font_override("font", _font)
	_narration.add_theme_color_override("font_color", PEARL)
	_narration.add_theme_color_override("font_shadow_color", NIGHT)
	_narration.add_theme_constant_override("shadow_offset_x", 0)
	_narration.add_theme_constant_override("shadow_offset_y", 2)
	_narration.add_theme_constant_override("line_spacing", 4)
	add_child(_narration)
	_outgoing = _narration.duplicate(0) as Label
	_outgoing.name = "PreviousLine"
	_outgoing.hide()
	add_child(_outgoing)
	resized.connect(_layout_narration)
	InputGlyphs.device_changed.connect(func(_pad: bool, _style: String) -> void: queue_redraw())
	hide()


func begin(is_ending: bool) -> void:
	island_id = -1
	ending = is_ending
	_set_page(PROLOGUE_PAGES if ending else 0)
	if ending:
		_enter_harbour()
	show()


func begin_island(id: int) -> void:
	if id < 0 or id >= IslandDialogue.LINES.zh.size():
		return
	island_id = id
	ending = false
	_set_page(0)
	_enter_harbour()
	show()


func _enter_harbour() -> void:
	if not _still:
		_landfall = 0.0
		_narration.modulate.a = 0.0


func begin_from_quay(bow_uv: Vector2, time := 0.0, moon_uv := Vector2(0.72, 0.22)) -> void:
	begin(false)
	_bow_uv = bow_uv
	_moon_uv = moon_uv
	clock = 0.0 if _still else time
	arrival = 0.0
	_narration.modulate.a = 0.0


func story_key() -> String:
	if island_id >= 0:
		return "island_%d" % island_id
	return "ending" if ending else "prologue"


func _set_page(i: int) -> void:
	if is_instance_valid(_departing):
		_departing.hide()
		_departing.queue_free()
		_departing = null
	_shot = float(i)
	_duration = 0.0
	_outgoing.hide()
	arrival = 1.0
	_landfall = 1.0
	_narration.modulate.a = 1.0
	clock = 0.0
	_entered.resize(DIALOGUE.size())
	_entered.fill(0.0)
	_tick = -1
	_finger = -1
	_still = GameData.prefs.reduced
	_weather_frozen = _still or not GameData.prefs.ambient
	_show_line(i)


func _show_line(i: int) -> void:
	page = i
	if island_id >= 0:
		accessibility_name = IslandDialogue.LINES[GameData.prefs.lang][island_id][i]
	elif not ending and i == TIDEPORT_PAGE:
		accessibility_name = IslandDialogue.LINES[GameData.prefs.lang][0][1]
	else:
		accessibility_name = GameData.loc(DIALOGUE[i][0], DIALOGUE[i][1])
	_narration.text = accessibility_name
	_layout_narration()
	queue_redraw()


func _layout_narration() -> void:
	if _narration.text.is_empty() or size.x <= 0:
		return
	# Place the line in negative space, above the page lights. Keep the
	# 12px pixel font on whole multiples even on high-density displays.
	var insets := InputGlyphs.safe_insets(size)
	var available := minf(1080, size.x - insets.x - insets.z - 80)
	var bottom := skip_rect().get_center().y - 56.0
	var top := maxf(size.y * 0.735, size.y * 0.5 + _pixel_scale() * 50.0)
	var label := _narration
	for pixels: int in [24, 20]:
		label.add_theme_font_size_override("font_size", pixels)
		var width := _font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
		label.size.x = available
		if width > available:
			label.size.x = minf(available, ceilf(width * 0.5) + pixels * 2.0)
			if label.get_line_count() > 2:
				label.size.x = available
		label.size.y = label.get_minimum_size().y
		if label.get_line_count() <= 2 and label.size.y <= bottom - top:
			break
	var middle := Vector2((size.x + insets.x - insets.z) * 0.5, (top + bottom) * 0.5)
	label.position = (middle - label.size * 0.5).round()


func _pixel_scale(extent := size) -> float:
	return maxf(2.0, floorf(minf(extent.x / 384.0, extent.y / 216.0)))


# Reuse the final island plate behind the stage name. The caller owns the
# target's draw pass. The active book keeps its own camera and weather.
func paint_shore(target: Control, shore: int, tide: float) -> void:
	if shore < 0 or shore >= IslandDialogue.LINES.zh.size():
		return
	var brush := _brush
	var homecoming := ending
	var alpha := _ink_alpha
	var clipped := _revealing
	var zoom := _boat_zoom
	_brush = target
	ending = false
	_ink_alpha = 1.0
	_revealing = false
	_boat_zoom = 0.0
	var centre := (target.size * 0.5).round()
	var px := _pixel_scale(target.size)
	target.draw_rect(Rect2(Vector2.ZERO, target.size), NIGHT)
	target.draw_set_transform(centre, 0.0, Vector2.ONE * px)
	IslandArt.paint(self, shore, 1.0, ceili(centre.x / px) + 2, tide)
	target.draw_set_transform(Vector2.ZERO)
	_brush = brush
	ending = homecoming
	_ink_alpha = alpha
	_revealing = clipped
	_boat_zoom = zoom


func skip() -> void:
	if not visible:
		return
	if arrival < HANDOFF:
		quay_covered.emit()
	arrival = 1.0
	hide()
	finished.emit(ending)


func _first_page() -> int:
	return PROLOGUE_PAGES if ending else 0


func _page_count() -> int:
	if island_id >= 0:
		return IslandDialogue.LINES.zh[island_id].size()
	if ending:
		return DIALOGUE.size() - PROLOGUE_PAGES
	return TIDEPORT_PAGE + 1


func is_last_page() -> bool:
	return page == _first_page() + _page_count() - 1


func _turn_to(target: int) -> void:
	if _still or ending:
		_set_page(target)
		return
	# Start at the visible position even on a rapid reversal. Do not rewind
	# waves, blinking windows or the rail when a reader changes direction.
	if absf(_shot - target) >= 1.0:
		_entered[target] = clock
	_from_shot = _shot
	_travel = 0.0
	_duration = clampf(0.56 + 0.42 * sqrt(absf(target - _shot)), 0.56, 1.40)
	if not _outgoing.visible or _narration.modulate.a > _outgoing.modulate.a:
		_outgoing.text = _narration.text
		_outgoing.add_theme_font_size_override("font_size", _narration.get_theme_font_size("font_size"))
		_outgoing.size = _narration.size
		_outgoing.position = _narration.position
		_outgoing.modulate.a = _narration.modulate.a
		_outgoing.show()
	_outgoing_alpha = _outgoing.modulate.a
	_narration.modulate.a = 0.0
	_show_line(target)


func _move_camera(dt: float) -> void:
	_travel = minf(_duration, _travel + dt)
	var u: float = _travel / _duration
	_shot = lerpf(_from_shot, float(page), smoothstep(0.0, 1.0, u))
	_outgoing.modulate.a = _outgoing_alpha * (1.0 - smoothstep(0.0, 0.29, u))
	_narration.modulate.a = smoothstep(0.29, 0.81, u)
	if u >= 0.29:
		_outgoing.hide()
	if u >= 1.0:
		_shot = float(page)
		_duration = 0.0


func previous_page() -> void:
	if visible and arrival >= 1.0 and page > _first_page():
		_turn_to(page - 1)


func next_page() -> void:
	# Accept skip at any point, but never page past a not-yet-readable line.
	if not visible or arrival < 1.0:
		return
	if is_last_page():
		if not _still and _duration == 0.0 and _landfall >= 1.0:
			_leave_harbour()
		skip()
	else:
		_turn_to(page + 1)


# Release input and save immediately. Only the illustration lingers over
# the chart during the first few frames of its own arrival animation.
func _leave_harbour() -> void:
	_departing = Control.new()
	_departing.mouse_filter = MOUSE_FILTER_IGNORE
	_departing.texture_filter = TEXTURE_FILTER_NEAREST
	get_parent().add_child(_departing)
	get_parent().move_child(_departing, get_index())
	_departing.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_departing.draw.connect(_paint_departure)
	var fade := _departing.create_tween()
	fade.tween_property(_departing, "modulate:a", 0.0, 0.34).set_trans(Tween.TRANS_SINE)
	fade.tween_callback(_departing.queue_free)


func _paint_departure() -> void:
	_brush = _departing
	_illustration((size * 0.5).round(), _pixel_scale())
	_brush = self


func advance(delta: float) -> void:
	if arrival < 1.0:
		var before := arrival
		var step := minf(delta, 0.1)
		if not _still:
			clock += step
		arrival = minf(1.0, arrival + step / (0.32 if _still else LANDING_SECONDS))
		if before < HANDOFF and arrival >= HANDOFF:
			quay_covered.emit()
		_narration.modulate.a = smoothstep(0.68, 0.94, arrival)
		if arrival == 1.0:
			_finger = -1 # A press made on the bridge cannot release onto the first line.
		queue_redraw()
		return
	# The clock animates the sea and characters only. Every illustration
	# remains on screen until the player gives a fresh confirmation.
	if _still:
		return
	var dt: float = minf(delta, 0.12)
	clock += dt
	if _landfall < 1.0:
		_landfall = minf(1.0, _landfall + dt / (0.48 if ending else 0.20))
		if _duration <= 0.0:
			_narration.modulate.a = smoothstep(0.25, 1.0, _landfall)
		queue_redraw()
	if _duration > 0.0:
		_move_camera(dt)
		queue_redraw()
	# With ambient effects disabled the illustrations can rest once the
	# scripted pickup, crystal lift or kitten entrance has finished.
	var paint_time := clock
	if _weather_frozen:
		var has_action := island_id < 0 and page >= 3
		paint_time = minf(_cue_age(page), LIFT_END + 1.0 / 24.0) if has_action else 0.0
	var tick := floori(paint_time * 24.0)
	if tick != _tick:
		_tick = tick
		queue_redraw()


func _skip_label() -> String:
	var glyph := InputGlyphs.glyph("undo") if InputGlyphs.using_gamepad else "Esc"
	var label := GameData.loc("  跳过", "  Skip")
	return label.strip_edges() if InputGlyphs.using_touch else glyph + label


func skip_rect() -> Rect2:
	var insets := InputGlyphs.safe_insets(size)
	var width := maxf(140, _font.get_string_size(_skip_label(), HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 40.0)
	return Rect2(size.x - insets.z - width - 28, size.y - insets.w - 80, width, 56)


func _next_label() -> String:
	var action := GameData.loc("继续游戏", "Continue") if is_last_page() else GameData.loc("下一页", "Next")
	var key: String = InputGlyphs.glyph("confirm") if InputGlyphs.using_gamepad else GameData.loc("空格", "Space")
	return action if InputGlyphs.using_touch else key + "   " + action


func _page_spans() -> Vector2:
	var prev := GameData.loc("上一页", "Previous")
	var left := _font.get_string_size(prev, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x if page > _first_page() else 0.0
	var right := _font.get_string_size(_next_label(), HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	return Vector2(left, right)


func _click(pos: Vector2) -> void:
	if skip_rect().has_point(pos):
		skip()
	elif absf(pos.y - skip_rect().get_center().y) <= 32.0 and page > _first_page():
		# Split the tappable footer at the gap between the localized labels.
		var spans := _page_spans()
		if pos.x < (size.x + spans.x - spans.y) * 0.5:
			previous_page()
		else:
			next_page()
	elif pos.x < size.x * 0.38:
		previous_page()
	else:
		next_page()


func accept(event: InputEvent) -> void:
	if not visible or event.is_echo() or event is InputEventMouse:
		return
	if event is InputEventScreenTouch:
		InputGlyphs.select_touch()
		if event.pressed and not event.canceled and _finger == -1:
			_finger = event.index
			_tap_start = event.position
		elif event.index == _finger:
			_finger = -1
			if not event.canceled and _tap_start.distance_to(event.position) <= 24.0:
				_click(event.position)
		return
	if not event.is_pressed():
		return
	if event is InputEventJoypadButton:
		InputGlyphs.select_pad(event.device)
		match event.button_index:
			JOY_BUTTON_B: skip()
			JOY_BUTTON_DPAD_LEFT: previous_page()
			JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_A: next_page()
	elif event is InputEventKey:
		match event.keycode:
			KEY_ESCAPE: skip()
			KEY_LEFT: previous_page()
			KEY_RIGHT, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER: next_page()


func _bar(x: float, y: float, w: float, h: float, c: Color) -> void:
	c.a *= _ink_alpha
	var rect: Rect2 = Rect2(roundf(x), roundf(y), roundf(w), roundf(h))
	if _boat_zoom > 0.0:
		var start: Vector2 = (_boat_origin + rect.position * _boat_zoom).round()
		rect = Rect2(start, (_boat_origin + rect.end * _boat_zoom).round() - start)
	if _revealing:
		rect = rect.intersection(_reveal)
	if rect.has_area():
		_brush.draw_rect(rect, c)


func _halo(x: float, y: float, r: int, c: Color) -> void:
	# Sample the large moon's falloff more finely than the little pier lamps.
	var layers: int = 12 if r > 36 else 6
	for k: int in range(layers, 0, -1):
		var q: float = float(k) / layers
		var radius: float = r * q
		var bands: int = clampi(roundi(radius * 0.34), 3, 23)
		var dy: float = radius / (bands + 0.5)
		var ink: Color = Color(c, c.a * (0.60 - 0.41 * q) / layers)
		for j: int in range(-bands, bands + 1):
			var w: float = roundf(radius * sqrt(1.0 - pow(j / (bands + 0.5), 2)))
			var top: float = roundf((j - 0.5) * dy)
			_bar(x - w, y + top, w * 2.0, roundf((j + 0.5) * dy) - top, ink)


func _star(x: float, y: float, r: int, c: Color) -> void:
	_bar(x - r, y, r * 2 + 1, 1, c)
	_bar(x, y - r, 1, r * 2 + 1, c)
	if r > 2:
		_bar(x - 1, y - 1, 3, 3, PEARL)


const BEACON: Color = Color("#ff8968")
const GLASS: Color = Color("#83dfff")
const TOWER_TINT: Array[Color] = [TEAL, GLASS, Color("#ff86bc"), GLASS]
# Left edge, height, width. Both banks and their reflections share this plan.
const SKYLINE: Array[Vector3i] = [
	Vector3i(-280, 68, 33), Vector3i(-229, 78, 29), Vector3i(-185, 44, 22),
	Vector3i(48, 38, 24), Vector3i(81, 72, 21), Vector3i(114, 88, 29),
	Vector3i(149, 56, 27), Vector3i(190, 77, 35),
]


func _skiff(x: float, y: float, t: float) -> void:
	# The keel and the cabin windows share the boat's origin even in the
	# close-up. Break their reflections into shorter strips towards shore.
	for j: int in 11:
		var drift := sin(t * 1.8 + j * 2.3) * (0.45 + j * 0.27)
		var fade := 1.0 - j / 11.0
		_bar(x - 17 + drift + j, y + 6 + j, 34 - 2 * j, 1, Color(NIGHT, 0.72 * fade))
		if j % 3 != 1:
			_bar(x - 9 + drift, y + 7 + j, 5 + j % 4, 1, Color(HONEY, 0.58 * fade))
			_bar(x + 13 + drift, y + 7 + j, 7 - j % 4, 1, Color(PEARL, 0.72 * fade))
	for i in 6:
		_bar(x - 19 + i, y + i, 39 - 2 * i, 1, NEAR)
	_bar(x - 19, y, 39, 1, HONEY)
	_bar(x - 13, y - 11, 24, 11, NEAR)
	_bar(x - 16, y - 12, 27, 2, STONE)
	_bar(x - 12, y - 9, 20, 4, NIGHT)
	_bar(x + 6, y - 9, 4, 4, GLASS)
	_bar(x - 12, y - 10, 21, 1, NIGHT)
	_bar(x - 13, y - 10, 1, 10, STONE)
	_bar(x - 10, y - 13, 4, 1, STONE)
	_bar(x - 15, y + 1, 14, 1, STONE)
	_bar(x - 10, y + 5, 22, 1, NIGHT)
	for i: int in 3:
		_bar(x + 1 + 4 * i, y + 1, 2, 1, GLASS)
	_bar(x - 6, y - 21, 1, 9, STONE)
	_bar(x - 6, y - 21, 2, 2, BEACON)
	_bar(x - 5, y - 16, 5, 1, STONE)
	_bar(x - 1, y - 16, 1, 4, STONE)
	_bar(x - 13, y + 3, 24, 1, TEAL)
	# Ferry cabin. Two lit windows echo the windows along the quay.
	for i: int in 2:
		var win: float = x - 10 + i * 6
		_bar(win, y - 9, 4, 5, Color("#eb975f"))
		_bar(win, y - 9, 4, 2, PEARL)
		_bar(win, y - 7, 4, 1, HONEY)
		_bar(win + 2, y - 9, 1, 5, Color("#77435a", 0.65))
		_bar(win, y - 3, 4, 1, Color(HONEY, 0.32))
	_bar(x + 3, y - 10, 2, 10, STONE)
	_bar(x + 5, y - 5, 4, 5, Color("#45608c"))
	_bar(x + 6, y - 9, 2, 1, PEARL)
	_bar(x + 6, y - 3, 1, 1, HONEY)
	_bar(x - 16, y - 12, 25, 1, GLASS)
	_bar(x + 15, y - 4, 2, 4, STONE)
	_bar(x + 16, y - 7, 1, 7, NEAR)
	_halo(x + 16, y - 7, 12, HONEY)
	_star(x + 16, y - 7, 2, PEARL)


func _scene_time() -> float:
	return 2.65 if _weather_frozen else clock


func _cue_age(index: int) -> float:
	# The ambient clock must never be compared with an entry timestamp.
	# A late page turn with frozen waves still has to finish its action.
	return 3.0 if _still else clock - _entered[index]


# Paint billows in silhouette, then light only the edge facing the moon.
# Three banks move at different speeds; the gap keeps the meter legible.
func _clouds(x: int, y: int, r: int, t: float, sky: Color) -> void:
	var rim := sky.lerp(PEARL if ending else GLASS, 0.67)
	var shade := sky.lerp(NIGHT, 0.61)
	for cloud: int in 6:
		var side: int = 1 if cloud % 2 else -1
		var bank: int = cloud / 2
		var drift := roundi(sin(t * (0.044 + 0.019 * bank) + cloud) * 11)
		var edge := x + side * (r + 26 + 43 * bank) + drift
		var floor_y: int = y + [19, 5, -23, -10, 24, 34][cloud]
		if ending and side > 0:
			floor_y += 23 # Keep the end credit in open sky.
		for i: int in 6:
			var span := 11 + posmod(cloud * 13 + i * 11, 18)
			var high := 4 + posmod(cloud * 13 + i * 7, 12)
			var u := edge + side * (i * 16 + 4)
			for j: int in range(0, high, 2):
				var q := float(j) / high
				var reach := roundi(span * sqrt(1.0 - q * q))
				var near := u - side * reach
				var top := floor_y - j - 1
				_bar(u - reach, top, 2 * reach, 2, Color(shade, 0.42))
				var lip := mini(2 * reach, 3 + roundi(q * q * 10))
				var light := 0.35 * (1.0 - i * 0.12) * (0.23 + q)
				_bar(near if side > 0 else near - lip, top, lip, 2, Color(rim, light))
		_bar(edge - 14 if side > 0 else edge - 93, floor_y + 1, 107, 1, Color(rim, 0.22))
		_bar(edge - 1 if side > 0 else edge - 31, floor_y + 4, 32, 1, Color(rim, 0.26))
	# Keep the shafts behind the skyline and off the water.
	for k: int in 3:
		var slope: float = [-1.34, 0.86, 1.25][k]
		for j: int in range(0, 49):
			var w := (2.0 + j * 0.22) * (0.36 if k == 1 else 1.0)
			var alpha := 0.094 * (1.0 - smoothstep(18.0, 48.0, j))
			_bar(x + slope * j - w, y + j, 2 * w, 1, Color(rim, alpha))


func _moon(x: int, y: int, r: int, t: float, power: float) -> void:
	var amber: Color = Color("#fff2cd") if ending else Color("#f7feff")
	var dark: Color = Color("#395583")
	_halo(x, y, roundi(r * (1.5 + power * 1.2)), GLASS)
	for j: int in range(-r, r + 1):
		var w: int = roundi(sqrt(r * r - j * j))
		var f: float = 0.5 + 0.5 * j / r
		var pearl: Color = amber.lerp(Color("#ffb774") if ending else Color("#90daff"), f * f)
		_bar(x - w, y + j, w * 2 + 1, 1, dark.lerp(pearl, power))
		# A bank of lit glass panels curves round the shaded limb. The
		# smooth, unmetered reflection in the pool has no fittings.
		var lip: int = roundi(w * (0.08 + 0.33 * f))
		_bar(x + w - lip, y + j, lip, 1, Color(HONEY if ending else GLASS, 0.37))
		if j % 4 == 0:
			_bar(x - w + 1, y + j, w * 0.62, 1, Color(PEARL, 0.54))
			_bar(x + w - lip, y + j, lip, 1, Color(STONE, 0.14))
		if j > 0 and j % 4 == 0:
			_bar(x - w, y + j, w * 2 + 1, 1, Color(NIGHT, 0.075))
	# A metered tick advances around the track in whole seconds. The same
	# hardware is still in the sky at dawn, but the meter has gone dark.
	if not ending:
		for i: int in 60:
			var angle: float = TAU * (i / 60.0 - 0.25)
			var hot: bool = posmod(floori(t) - i, 60) < 3
			if hot or i % 5 == 0 or r > 23:
				var u: float = x + cos(angle) * (r + 9)
				var v: float = y + sin(angle) * (r + 9)
				if i % 5 == 0 or hot:
					_bar(u, v, 2, 2, HONEY if hot else Color(GLASS, 0.76))
				else:
					_bar(u, v, 1, 1, Color(GLASS, 0.39))
	# A narrow orbital band and two service lights give away the mechanism.
	for i: int in range(-r - 5, r + 6):
		var h: int = roundi(sqrt((r + 5) * (r + 5) - i * i))
		for side: int in [-1, 1]:
			if posmod(i + 2 * r, 15) > 1:
				_bar(x + i, y + h * side, 1, 1, Color(GLASS, 0.47))
	for side: int in [-1, 1]:
		var phase: float = t * 0.13 + 0.65
		var u: float = x + cos(phase) * side * (r + 5)
		var v: float = y + sin(phase) * side * (r + 5)
		_bar(u - 2, v - 1, 5, 3, NEAR)
		_bar(u - 1, v - 1, 3, 1, HONEY)
		_bar(u, v, 1, 2, GLASS)


func _night_sky(width: int, h: int, x: int, t: float, dawn: float, y_moon: int, radius: int) -> void:
	var high: Color = Color("#071533").lerp(Color("#464987"), dawn)
	var low: Color = Color("#5bb6ed").lerp(Color("#ffbc8c"), dawn)
	_bar(-width, h - 220, width * 2, 64, high)
	for i: int in range(-156, 0, 3):
		_bar(-width, h + i, width * 2, 3, high.lerp(low, pow(1.0 + i / 156.0, 1.92)))
	for i: int in 118:
		var u: int = posmod(89 * i, width * 2) - width
		var y: int = h - 135 + posmod(17 * i * i + 63 * i, 110)
		var sparkle: Color = Color(PEARL, 0.35 + 0.23 * sin(i + t))
		if i % 17 == 0:
			_star(u, y, 1, sparkle)
		else:
			_bar(u, y, 1, 1, sparkle)
	_clouds(x, y_moon, radius, t, low)
	_moon(x, y_moon, radius, t, 1.0)
	for i: int in 14:
		var u: float = fposmod(139 * i + t * 1.2, width * 2 + 94.0) - width - 94
		_bar(u, h - 98 + i * 6, 33 + (i * 49) % 54, 1 + i % 2, Color(low, 0.12))


func _tower(x: int, base: int, height: int, w: int, seed: int, t: float) -> void:
	var y: int = base - height
	var face: Color = Color("#193862")
	var edge: Color = Color("#537fb1")
	var accent := TOWER_TINT[seed % TOWER_TINT.size()]
	var tier: int = w / 5
	if seed % 4 == 0:
		_bar(x + w - 3, y + 21, 9, height - 21, face)
		_bar(x + w + 4, y + 21, 3, height - 21, NEAR)
		_bar(x + w - 2, y + 21, 9, 2, edge)
		_bar(x + w + 2, y + 7, 1, 14, edge)
	elif seed % 4 == 2:
		_bar(x + tier + 5, y - 12, 4, 6, face)
		_bar(x - 5, y + 9, 8, height - 9, NEAR)
		_bar(x - 4, y + 9, 6, 1, edge)
		_bar(x - 4, y + 12, 1, height - 14, STONE)
	# Break up the blocks with a service shaft on the side in shadow.
	var lit_left := x > -53
	var shaft: int = x + w - tier if lit_left else x
	var lip: int = x if lit_left else x + w - 1
	_bar(x + tier, y - 7, w - 2 * tier, 7, face)
	_bar(x + tier, y - 8, w - 2 * tier, 1, edge)
	_bar(x + tier + 2, y - 16, 1, 9, edge)
	_bar(x + tier + 2, y - 17, 1, 2, Color(BEACON, 0.69 + 0.3 * sin(t * 2.0 + seed)))
	_bar(x, y, w, height, face)
	_bar(shaft, y, tier, height, NEAR)
	_bar(lip, y, 1, height, edge)
	_bar(lip, y, 1, height * 0.36, Color(GLASS, 0.64))
	_bar(shaft + 1, y + 2, 1, height - 2, Color(accent, 0.32))
	_bar(x + 1, y + 1, w - 2, 1, Color(accent, 0.86))
	var on: float = smoothstep(0.06, 0.95, _shot)
	for row: int in range(4, height - 4, 5):
		var power: float = 0.32 + 0.68 * smoothstep(0.0, 0.21, on * 1.25 - float(row) / height)
		var bank: int = x if lit_left else x + tier
		_bar(bank + 1, y + row, w - tier - 2, 3, Color(NIGHT, 0.61))
		_bar(bank + 2, y + row, w - tier - 3, 1, Color(accent, 0.22 * power))
		for col: int in range(3, w - tier - 1, 4):
			var k: int = posmod(23 * row + seed * 17 + col * 13, 11)
			if k < 6:
				_bar(bank + col, y + row, 2, 2 if k == 0 else 1, Color(PEARL if k < 3 else GLASS, power))
		if row % 20 == 4:
			_bar(x - 1, y + row + 3, w + 2, 1, edge)
	if height > 65:
		_bar(x - 2, y + 9, w + 4, 5, NIGHT)
		_bar(x - 1, y + 10, w + 3, 1, Color(accent, 0.68 + 0.30 * on))
		_bar(x + 4, y + 11, w - 5, 1, Color(PEARL, 0.52 * on))
		_halo(x + w * 0.5, y + 11, 23, Color("#67a6ff"))


# Ragged, slow-moving banks of vapour between the skyline and the quay.
# Reuse the same silvery air at night, warming only its sunward edge.
func _sea_fog(width: int, h: int, t: float, dawn: float) -> void:
	var tint := Color("#83d3ff").lerp(Color("#ffe7b5"), dawn)
	for row: int in 10:
		_bar(-width, h - 44 + row * 4, width * 2, 4, Color(tint, 0.018 * row))
	for i: int in 17:
		var reach: int = 16 + posmod(41 * i, 63)
		var x: float = fposmod(97 * i + (0.55 + 0.34 * (i % 3)) * t, 2 * width + 200) - width - 100
		var y: int = h - 29 - posmod(i * 43, 28)
		for layer: int in 4:
			var d: int = layer * 4
			_bar(x - reach - d, y + layer * 2, 2 * reach + 4 * d, 2, Color(tint, 0.054 - 0.011 * layer))


func _car_x(i: int, width: int, pan: int, t: float) -> int:
	return roundi(fposmod(t * 17.0 + width - 12 - 19 * i + pan, width * 2 + 120)) - width - 60


func _high_city(width: int, h: int, pan: int, t: float, dawn: float) -> void:
	var n: int = ceili((width + maxi(85, absi(pan))) / 12.0)
	for i: int in range(-n, n + 1):
		var seed: int = posmod(i * i * 47 + i * 119, 173)
		var x: int = i * 12 + seed % 4 + roundi(0.36 * pan)
		var height: int = 6 + seed % 12 + roundi(smoothstep(69, 164, absf(i * 12 + 43)) * (seed % 38))
		var ink: Color = Color("#36618e").lerp(Color("#a186a7"), dawn)
		_bar(x, h - height, 11, height, ink)
		_bar(x + 2, h - height - 3, 7, 4, ink)
		_bar(x + 2, h - height + 1, 7, 1, Color(GLASS, 0.22))
		_bar(x + 1 + seed % 6, h - 4, 2, 1, Color(PEARL, 0.5))
	# Keep the channel between the two banks open in both views of the bay.
	for i: int in SKYLINE.size():
		var tower := SKYLINE[i]
		_tower(tower.x + pan, h, tower.y, tower.z, i, t)
	_sea_fog(width, h, t, dawn)
	for i: int in range(-n, n + 1):
		var x: int = i * 14 + roundi(pan * 0.78)
		var top: int = h - 6 - posmod(i * 41, 9)
		_bar(x, top, 13, h - top, NEAR)
		_bar(x + 1, top - 2, 6, 2, STONE)
		_bar(x + 7, top + 3, 3, 1, HONEY if i % 4 == 0 else STONE)
		if i % 3 == 0:
			_bar(x + 1, top - 5, 1, 6, STONE)
			_bar(x - 1, top - 4, 5, 1, STONE)
		if i % 4 == 1:
			_bar(x + 3, top + 1, 2, h - top - 1, Color(STONE, 0.68))
			_bar(x + 2, top, 5, 1, Color(GLASS, 0.32))
	# Elevated railway, its wagons and their lit windows move as one.
	var rail: int = h - 19
	_bar(-width, rail, width * 2, 3, NEAR)
	_bar(-width, rail, width * 2, 1, Color(GLASS, 0.44))
	for i: int in range(-n, n + 1):
		var x: int = i * 32 + pan
		_bar(x, rail + 2, 3, 17, NEAR)
		_bar(x - 3, rail + 2, 9, 2, NEAR)
		_bar(x, rail + 5, 1, 10, STONE)
		for j: int in 5:
			_bar(x - 8 + j, rail + 3 + j, 3, 1, NEAR)
			_bar(x + 8 - j, rail + 3 + j, 3, 1, NEAR)
	for i: int in 4:
		var x := _car_x(i, width, pan, t)
		_bar(x, rail - 5, 18, 5, Color("#638eb7"))
		_bar(x, rail - 4, 17, 2, Color("#0d244e"))
		_bar(x, rail - 2, 18, 1, BEACON)
		for j: int in 4:
			_bar(x + 1 + j * 4, rail - 4, 3, 1, PEARL)
		if i == 0:
			_star(x + 18, rail - 2, 1, PEARL)


# A second, free moon. Leave dark seams between narrow slices of light;
# the real disc and its reflection remain vertically aligned throughout.
func _tide(width: int, h: int, x: int, pan: int, t: float, dawn: float) -> void:
	var sea: Color = Color("#205589").lerp(Color("#7189c0"), dawn)
	var light: Color = Color("#7bdffa").lerp(Color("#ffd298"), dawn)
	for i: int in range(0, 189, 3):
		_bar(-width, h + i, width * 2, 3, sea.lerp(NIGHT, smoothstep(-8, 135, i)))
	for i: int in 226:
		var depth: int = (i * 47 + 3) % 153
		var u: float = posmod(i * 131, width * 2) - width + 5 * sin(1.64 * t + i)
		_bar(u, h + depth, 4 + i % 17, 1, Color(GLASS if i % 3 else NIGHT, 0.05 + 0.05 * sin(t + i)))
	for i: int in 26:
		var u: float = x + sin(i * 8.0 + t) * (4 + i * 0.36)
		var w: int = 2 + i * 17 % 13
		_bar(u - w, h + 2 + i, w * 2, 1, Color(light, 0.2 + 0.16 * sin(0.94 * t + i)))
	# Foreshorten each building separately. The bright window band and
	# the dark shaft stay under the same tower in the shifted dawn shot.
	for i: int in SKYLINE.size():
		var tower := SKYLINE[i]
		var u := tower.x + pan
		if u + tower.z < -width - 12 or u > width + 12:
			continue
		var glow := TOWER_TINT[i % TOWER_TINT.size()]
		var count := roundi(0.42 * tower.y)
		for j: int in count:
			var wave: float = sin(t * 1.32 + i + j * 0.48) + 0.7 * sin(i * 1.41 + j * 2.17 - t)
			var fade := 1.0 - float(j) / count
			var left := u + wave * (1.5 + j * 0.14)
			_bar(left, h + 2 * j, tower.z, 2, Color(NIGHT, fade * 0.46))
			var bank := left + (3.0 if u > 0 else tower.z * 0.26)
			var shine := (0.27 + wave * 0.13) * fade
			_bar(bank, h + 2 * j, 4 + (j * 11) % 12, 1, Color(glow, shine))
			_bar(bank + 7 + wave, h + 2 * j + 1, 3 + (j * 7) % 9, 1, Color(PEARL, 0.57 * shine))
	for i: int in 4:
		var car := _car_x(i, width, pan, t)
		for j: int in 7:
			var drift := sin(t * 1.6 + 3.2 * j + i)
			_bar(car + drift * 3, h + 8 + 2 * j, 14 + drift * 4, 1,
					Color(PEARL if j % 2 else BEACON, 0.22 + drift * 0.11))
	# A shallow reflected shadow holds the viaduct against the water.
	for i: int in range(-ceili(width / 32.0), ceili(width / 32.0)):
		var x0: float = 32 * i + 2 * sin(t + i) + pan
		for j: int in 7:
			var d: float = 1.7 * sin(1.3 * j + t + i)
			_bar(x0 + d, h + j * 2, 16 + 2 * d, 2, Color(NIGHT, 0.31 - j * 0.043))
			if j < 3 and i % 3 == 0:
				_bar(x0 + d, h + 2 + j * 3, 6, 1, Color(HONEY, 0.29 - j * 0.09))
	var y: float = h + 35
	_halo(x, y, 40, light)
	# Seen from the shore the reflection is foreshortened. The viewer
	# meets its full disc only when looking down into the pool on page 3.
	for i: int in range(-12, 13):
		var wave: float = sin(t * 1.41 + i * 1.74) + 0.43 * sin(3 * t + i * 0.37)
		var r: float = sqrt(maxf(0, 1.0 - i * i / 144.0))
		var w: float = r * (25 + wave * 2.5)
		var centre: float = x + wave * (1.8 + (i + 32) * 0.055)
		var ink: Color = light.lerp(Color("#e3fdff"), 0.72 * r)
		_bar(centre - w, y + i, w * 2, 1, Color(ink, 0.52 + 0.14 * wave if i % 5 else 0.21))
		if i % 3 == 0:
			_bar(centre + w + 2, y + i, 6 + wave * 3, 1, Color(light, 0.6))
			_bar(centre - w - 7, y + i, 5 + wave, 1, Color(light, 0.46))
	for i: int in 22:
		var s: float = sin(1.5 * t + i * 1.78)
		var w: float = (20.0 + s * 8) * (1.0 - i * 0.034)
		_bar(x + 14 * s - w, y + 14 + i * 2, w * 2, 1, Color(light, 0.23 - i * 0.010))


# A staggered ribbon of homes just above the high tide mark. Warm light
# climbs from the quay to the upper windows on the last camera move.
func _low_city(h: int, pan: int, t: float) -> void:
	for i: int in 11:
		var x: int = pan + i * 26
		var y: int = h + 13 + posmod(i * 73, 13)
		var height: int = 17 + posmod(i * 17, 37)
		var roof: int = y - height
		_bar(x + 3, y, 3, 8, NIGHT)
		_bar(x + 21, y, 3, 8, NIGHT)
		_bar(x, roof, 26, height, Color("#1e315c"))
		_bar(x + 1, roof, 3, height, Color("#535e90"))
		_bar(x + 19, roof, 7, height, NEAR)
		_bar(x + 8, roof - 5, 14, 5, NEAR)
		_bar(x + 12, roof - 6, 9, 1, STONE)
		_bar(x + 13, roof - 10, 2, 4, STONE)
		_bar(x - 2, roof - 1, 30, 2, Color("#847da4"))
		_bar(x - 1, roof + 1, 29, 2, NIGHT)
		var lit: float = smoothstep(0.20 + i * 0.085, 0.63 + i * 0.085, _cue_age(page))
		for j: int in range(0, height - 7, 9):
			var lights: float = smoothstep(0.0, 0.36, lit * 1.34 - j / float(height))
			var row: int = y - j - 7
			_bar(x + 2, row + 5, 23, 1, Color("#4c5077"))
			for k: int in 3:
				var u: int = x + 5 + k * 6
				var hot: bool = (j + k * 7 + i) % 4 != 1
				var tone: Color = HONEY if k % 2 else Color("#ff935b")
				_bar(u, row, 4, 4, NIGHT.lerp(tone if hot else GLASS, lights * (0.90 if hot else 0.18)))
				_bar(u, row, 4, 1, Color(PEARL, lights * 0.78 if hot else 0.1))
		_bar(x - 2, y - 1, 30, 3, NIGHT)
		_bar(x, y, 28, 1, Color(HONEY, lit * 0.67))
		for j: int in 14:
			var u: float = x + 9 + 5 * sin(j + t + i)
			_bar(u, y + 4 + 2 * j, 4 + j * 7 % 11, 1, Color(HONEY, lit * 0.56 * (1.0 - j / 14.0)))
		if i % 2 == 1:
			_bar(x + 21, roof - 17, 1, 17, STONE)
			_bar(x + 18, roof - 14, 7, 1, STONE)
			_bar(x + 21, roof - 17, 1, 1, BEACON)
			for j: int in 53:
				var f: float = j / 52.0
				var next: int = h + 13 + posmod((i + 2) * 73, 13) - (17 + posmod((i + 2) * 17, 37))
				_bar(x + 21 + j, lerpf(roof, next, f) - 12 + 30 * f * (1 - f), 1, 1, NIGHT)
	# A loading ladder and a weathered landing at the end of the row.
	_bar(pan - 26, h + 13, 54, 3, NEAR)
	_bar(pan - 26, h + 13, 54, 1, STONE)
	for j: int in 3:
		_bar(pan - 24 + 10 * j, h + 10, 2, 15, NEAR)
		_bar(pan - 24 + 10 * j, h + 10, 2, 1, HONEY)


func _ferryman(t: float, lift: float) -> void:
	_skiff(0, 0, t)
	var shine: float = smoothstep(0.0, 0.42, lift)
	var v: float = lerpf(5.0, -9.0, lift)
	_bar(11, -8, 3, 8, NIGHT)
	_bar(10, -11, 5, 4, NIGHT)
	_bar(13, -10, 2, 2, Color("#ffdfaa"))
	_bar(14, -10, 1, 1, NIGHT)
	_bar(10, -8, 4, 1, BEACON)
	_bar(11, -7, 1, 5, STONE)
	_bar(9, -11, 7, 1, HONEY)
	_bar(11, -12, 4, 1, Color("#e99a6a"))
	_bar(12, -6, 5, 1, HONEY)
	var tip: float = v * 0.34 - 10
	for i: int in 15:
		_bar(13 + i, lerpf(-5, tip, i / 14.0), 1, 1, Color("#cd895d"))
	_bar(27, tip, 1, v - tip, Color("#92dcff"))
	if shine > 0.0:
		_halo(27, v, roundi(10 * shine), GLASS)
	for i: int in range(-3, 4):
		var r: int = 2 - roundi(absf(i) * 0.6)
		_bar(26 - r, v + i, 3 + 2 * r, 1, Color("#176692"))
		_bar(27 - r, v + i, 1 + 2 * r, 1, Color("#3fb3db").lerp(TEAL if i >= 0 else PEARL, shine))
	_bar(26, v - 1, 2, 2, Color(PEARL, 0.5 + 0.5 * shine))
	if shine > 0.0:
		var drop: float = fposmod(t * 0.93, 1.0)
		_bar(27, lerpf(v + 3, 6, drop * drop), 1, 1, Color(PEARL, shine))
		# One ripple for each falling drop. Only the crests facing the moon catch light.
		for i: int in 2:
			var age: float = (drop + i) * 0.5
			var r: float = 2 + 16 * sqrt(age)
			for j: int in 40:
				var a: float = TAU * j / 40.0
				var glint: float = maxf(0.0, sin(a * 3 + age * 4) + 0.4 * sin(a * 7 - age))
				var fade: float = glint * (1.0 - age) * shine
				_bar(27 + r * cos(a), 7 + 0.23 * r * sin(a), 1 + age, 1, Color(TEAL, fade * 0.62))


func _terrace(width: int, t: float) -> void:
	# No waterline here. Only the towers' crowns clear the cloud deck.
	var brass: Color = Color("#de9960")
	var velvet: Color = Color("#283f77")
	var wood: Color = Color("#111f45")
	var dusk: Color = Color("#8ec9fb")
	for j: int in range(-117, 24, 3):
		_bar(-width, j, 2 * width, 3, Color("#192b63").lerp(dusk, smoothstep(-104, 15, j)))
	for i: int in 74:
		var x: int = (i * 139) % 336 - 168
		var y: int = (i * 47) % 78 - 100
		_star(x, y, 1 if i % 9 == 0 else 0, Color(PEARL, 0.54 + 0.35 * sin(t + i)))
	_clouds(-39, -57, 30, t, dusk)
	_moon(-39, -57, 30, t, 1.0)
	for i: int in 31:
		var x: int = i * 12 - 179
		var h: int = 11 + (17 * i * i + 13 * i) % 33
		_bar(x, 10 - h, 11, h, Color("#496fb2"))
		_bar(x + 3, 6 - h, 5, 4, Color("#496fb2"))
		_bar(x + 2, 11 - h, 7, 1, Color(PEARL, 0.45))
	for i: int in 5:
		var x: int = [-152, -87, 10, 49, 118][i]
		var h: int = [71, 53, 49, 85, 67][i]
		var w: int = [25, 17, 20, 29, 22][i]
		_tower(x, 16, h, w, i + 2, t)
		_bar(x + w - 4, 16 - h, 1, h, Color(HONEY, 0.36))
		_bar(x + 2, 16 - h, 1, h, Color(PEARL, 0.34))
	# The sky lounge of the tallest building wraps around the spire.
	for j: int in range(-4, 5):
		var r: int = roundi(25.0 * sqrt(1.0 - j * j / 20.25))
		_bar(63 - r, -58 + j, r * 2, 2, NIGHT)
		_bar(63 - r, -59 + j, r * 2, 1, HONEY if j == -2 else Color("#4b72a5"))
	_bar(42, -55, 43, 1, PEARL)
	_bar(45, -54, 37, 1, HONEY)
	_star(63, -83, 2, HONEY)
	for layer: int in 3:
		var rim: Color = [Color("#ffcb90"), Color("#7adbd6"), Color("#769fe8")][layer]
		for i: int in 19:
			var x: float = fposmod(41 * i + t * (1.6 + layer) + 71 * layer, 400.0) - 208
			var y: int = -4 + layer * 11 - posmod(i * 29 + layer * 7, 13)
			for j: int in 4:
				_bar(x - 5 * j, y + 2 * j, 15 + j * 10, 14, rim.lerp(Color("#365790"), 0.17 + j * 0.14))
			_bar(x, y, 15, 1, Color(rim, 0.84))
			_bar(x - 5, y + 2, 10, 1, Color(rim, 0.68))
	# Three cars pass behind the window frames. The nose casts a moving
	# reflection on the rail even after the last cabin has left the glass.
	_bar(-175, -5, 350, 3, Color("#152a56"))
	_bar(-175, -5, 350, 1, Color(GLASS, 0.66))
	var age := t if _weather_frozen else _cue_age(1)
	for i: int in range(-1, 2):
		var nose: int = roundi(fposmod(40.0 * age - 43.0, 404.0)) + 404 * i
		if nose < -170 or nose > 294:
			continue
		_bar(nose - 134, -10, 91, 1, Color(BEACON, 0.6))
		_bar(nose - 151, -8, 54, 1, Color(GLASS, 0.54))
		for car: int in 3:
			var x: int = nose - 43 - 35 * car
			_bar(x - 1, -17, 36, 7, NIGHT)
			_bar(x, -19, 34, 10, Color("#95d8ee"))
			_bar(x, -18, 34, 5, Color("#1e3562"))
			_bar(x, -12, 34, 2, Color("#d87855"))
			_bar(x + 3, -9, 29, 2, NEAR)
			_bar(x + 6, -8, 22, 1, GLASS)
			for k: int in 6:
				_bar(x + 2 + k * 5, -17, 4, 3, PEARL if (k + car) % 3 else HONEY)
		for j: int in 5:
			_bar(nose - 10, -19 + 2 * j, 2 + j * 2, 2, NEAR if j in [1, 2] else PEARL)
		_bar(nose - 10, -12, 7, 2, BEACON)
		_halo(nose - 1, -10, 11, GLASS)
		_star(nose, -10, 1, PEARL)
		_bar(nose - 21, -5, 27, 1, PEARL)
	# Recessed glass, brass mullions and pleated curtains.
	_bar(-width, -220, width * 2, 118, wood)
	_bar(-width, -104, width * 2, 2, brass)
	_bar(-width, -100, width * 2, 1, HONEY)
	for side: int in [-1, 1]:
		_bar(101 * side - 3, -99, 6, 125, wood)
		_bar(101 * side - side * 3, -99, 1, 125, brass)
		_bar(101 * side + 1, -99, 1, 125, Color("#78546f"))
		_bar(166 if side == 1 else -width, -220, maxi(0, width - 166), 270, wood)
		for j: int in 43:
			var edge: int = 136 + roundi(25 * sin(j * 0.044))
			for k: int in 5:
				var x: int = edge + k * 9
				_bar(x if side == 1 else -x - 9, -108 + 4 * j, 9, 4, velvet.lerp(wood, k * 0.21))
				_bar(x if side == 1 else -x - 2, -108 + 4 * j, 2, 4, brass if k == 0 else Color("#4a5f97"))
		# Carry the amber wall panelling to the edges of wider screens.
		for j: int in range(203, width, 28):
			_bar(side * j, -100, 2, 123, Color(brass, 0.22))
			_bar(side * j + 2, -100, 3, 123, Color(NIGHT, 0.4))
			_bar(side * j, -70, 2, 13, HONEY)
			_halo(side * j, -63, 18, brass)
	for i: int in 5:
		_bar(-width, -118 - i * 14, width * 2, 1, Color(brass, 0.18 - i * 0.03))
	_bar(-width, 23, 2 * width, 197, wood)
	_bar(-161, 23, 322, 2, HONEY)
	_bar(-161, 26, 322, 3, Color("#4c5381"))
	# Brass seams converge toward the empty chair. Pendant lights and
	# window stiles continue as long, broken reflections on the floor.
	for j: int in range(30, 215, 2):
		var fade: float = 1.0 - smoothstep(35.0, 198.0, j)
		for side: int in [-1, 1]:
			var edge: float = (119 + 0.59 * j) * side
			_bar(edge, j, 2, 2, Color(brass, 0.53 * fade))
			_bar(edge + 5 * side, j, 1, 2, Color(brass, 0.23 * fade))
			_bar(side * (68 + j * 0.31), j, 2, 2, Color(NIGHT, 0.54 * fade))
		if j % 4 == 0:
			_bar(-142 - (j - 30) * 0.39, j, 17 + 3 * sin(j * 9.0), 1, Color(HONEY, 0.27 * fade))
			_bar(113 + (j - 30) * 0.41, j, 24 + 3 * sin(j * 5.0), 2, Color(NIGHT, 0.61 * fade))
	for j: int in [51, 80, 114, 156, 209]:
		_bar(-width, j, 2 * width, 1, Color(NIGHT, 0.48))
		_bar(-width, j + 1, 2 * width, 1, Color(brass, 0.09))
	for j: int in 13:
		_bar(-154 - 3 * j, 30 + 2 * j, 308 + 6 * j, 2, Color("#7879a4").lerp(wood, j / 13.0))
		_bar(-59 - 3 * j, 30 + 2 * j, 41 + 3 * j, 1, Color(PEARL, 0.37 - j * 0.027))
	# The moon and the three pendants break up on the polished floor.
	for j: int in range(29, 122):
		var glow: float = 1.0 - smoothstep(32, 118, j)
		var u: float = -41 + 0.47 * j
		_bar(u - 36, j, 58 + j * 0.43, 1, Color(GLASS, 0.095 * glow))
		_bar(u - 26, j, 16 + j * 0.2, 1, Color(PEARL, 0.057 * glow))
		for k: int in 3:
			var v: float = -130 + 26 * k - (j - 30) * 0.38
			_bar(v, j, 14 - 3 * k, 1, Color(HONEY, glow * (0.11 + 0.045 * sin(j * 1.33 + k))))
	# Hand-blown pendants and the curved velvet of an empty chaise.
	for i: int in 3:
		var x: int = [-137, -114, -88][i]
		var y: int = [-44, -65, -74][i]
		var r: int = [13, 9, 6][i]
		_bar(x, -101, 1, 100 + y, brass)
		_bar(x - 2, y - r - 3, 5, 5, HONEY)
		_halo(x, y, r * 3, HONEY)
		for j: int in range(-r, r + 1):
			var w: int = roundi(sqrt(r * r - j * j))
			_bar(x - w, y + j, 2 * w + 1, 1, PEARL.lerp(Color("#fa984e"), 0.5 + 0.5 * j / r))
		_bar(x - r + 1, y, r * 2 - 1, 1, PEARL)
	for x: int in [-151, -69]:
		_bar(x, 36, 4, 12, brass)
		_bar(x, 36, 1, 11, PEARL)
	for j: int in 12:
		var x: int = -164 + maxi(0, 3 - j) * 3
		var w: int = 45 + mini(j, 8) * 5
		_bar(x, -21 + 4 * j, w, 5, velvet)
		_bar(x + w - 3, -21 + 4 * j, 3, 4, Color("#b5704a"))
		_bar(x + w - 1, -21 + 4 * j, 1, 4, HONEY)
	_bar(-161, -21, 42, 2, Color("#ea975d"))
	for j: int in 3:
		for k: int in 3:
			var x: int = -154 + k * 13 + j % 2 * 6
			var y: int = -14 + 9 * j
			_bar(x - 2, y, 5, 2, Color("#19294f"))
			_bar(x, y, 2, 1, brass)
	_bar(-165, 18, 107, 21, velvet)
	_bar(-157, 17, 99, 3, Color("#ffb770"))
	_bar(-156, 20, 98, 6, Color("#a25749"))
	_bar(-157, 27, 99, 1, brass)
	_bar(-164, 37, 106, 2, wood)
	for j: int in 22:
		var w: int = mini(9, 5 + mini(j, 21 - j))
		_bar(-120 - w + floori(j / 4.0), -5 + j, 2 * w, 1, HONEY if j < 2 else Color("#ab5842"))
	_bar(-172, 8, 25, 28, Color("#455c90"))
	_bar(-171, 7, 23, 2, Color("#e59b5c"))
	_bar(-164, 15, 9, 2, brass)
	_bar(-161, 12, 3, 8, brass)
	_bar(-160, 14, 2, 4, HONEY)
	_star(-117, 5, 3, HONEY)
	_bar(-124, 13, 13, 1, Color("#753c3b"))
	_bar(-123, 14, 14, 3, Color("#753c3b"))
	_bar(-150, 10, 3, 24, velvet)
	# Steam rises from a porcelain cup on the low lacquer table.
	_bar(-29, 29, 5, 18, wood)
	_bar(-29, 29, 1, 18, HONEY)
	_bar(-38, 46, 23, 2, wood)
	_bar(-48, 26, 43, 4, wood)
	_bar(-47, 26, 41, 1, HONEY)
	_bar(-36, 24, 19, 2, PEARL)
	_bar(-32, 17, 10, 7, Color("#ffcc90"))
	_bar(-32, 17, 10, 1, PEARL)
	_bar(-32, 18, 2, 5, PEARL)
	_bar(-22, 18, 4, 4, PEARL)
	_bar(-22, 19, 3, 2, wood)
	for j: int in 13:
		_bar(-27 + sin(2.2 * t - j * 0.53) * 1.6, 15 - j, 2, 1, Color(PEARL, 0.78 - j * 0.053))
	# A fan of broad jade leaves catches the warm rim light.
	for i: int in 9:
		var dx: int = [-38, -32, -23, -9, 4, 17, 27, 35, 39][i]
		var dy: int = [21, 44, 62, 34, 73, 51, 63, 35, 18][i]
		for j: int in range(0, dy, 2):
			var f: float = float(j) / dy
			var x: float = 128 + dx * f * f
			var w: int = 1 + roundi(6.0 * sin(PI * pow(f, 1.7)))
			_bar(x - w, 23 - j, w * 2, 2, Color("#12436b") if i % 2 else Color("#142851"))
			_bar(x - w, 23 - j, w, 2, Color("#238890") if i % 2 else Color("#388f92"))
			_bar(x - w, 23 - j, 1, 2, Color(HONEY, 0.6))
	for j: int in 8:
		_bar(110 + j, 22 + j * 3, 36 - 2 * j, 3, Color("#784a45"))
		_bar(110 + j, 22 + j * 3, 8, 3, brass)
		_bar(111 + j, 22 + j * 3, 1, 3, HONEY)
	_bar(108, 21, 40, 3, HONEY)
	_bar(116, 46, 24, 2, brass)


# We look straight down through the lights reflected in the harbour.
# Fish pass between the lines of silver, breaking up the apparent disc.
func _mirror_pool(width: int, t: float) -> void:
	var deep: Color = Color("#0c315c")
	var blue: Color = Grid.SHALLOWS[0]
	for y: int in range(-220, 220, 3):
		var water: Color = NIGHT.lerp(deep, smoothstep(-156, -50, y)).lerp(blue, 0.32 * smoothstep(-144, -25, y))
		_bar(-width, y, width * 2, 3, water.lerp(NIGHT, 0.88 * smoothstep(-22, 124, y)))
	# Long broken streaks from the banks, with the central water left open.
	for i: int in 16:
		var bank: int = 1 if i % 2 == 0 else -1
		var x: int = bank * (80 + (47 * i) % maxi(132, width - 96))
		var tint: Color = [GLASS, Color("#ba9de9"), Color("#67d7db"), HONEY, Color("#3eb9fb")][i % 5]
		for j: int in 38:
			var bend: float = 5.0 * sin(j * 0.37 + 0.9 * t + i) + 2.0 * sin(t * 1.7 + j * 4.6)
			_bar(x + bend, -130 + (i * 51) % 90 + j * 3, 1 + (i * 5 + j * 11) % 16, 2,
					Color(tint, (0.21 + 0.11 * sin(1.2 * t + j)) * (1.0 - j / 38.0)))
	for i: int in 260:
		var u: float = posmod(i * 113, width * 2) - width + 4.0 * sin(i * 31 + t)
		var v: int = posmod(i * 71, 292) - 136
		_bar(u, v, 2 + (i * 29) % 24, 1, Color(GLASS if i % 3 else NIGHT, 0.13 + 0.11 * sin(i + 2.0 * t)))
	_halo(9, -26, 104, Color("#1487d3"))
	_halo(9, -26, 71, TEAL)
	for j: int in range(-49, 50):
		var sway: float = 2.0 * sin(0.22 * j - 1.3 * t) + sin(0.93 * j + 1.7 * t)
		var u: float = 9 + sway * (1.2 + 0.018 * j)
		var r: float = sqrt(2401 - j * j) * 1.15
		var ink: Color = Color("#58d1ff").lerp(Color("#f6fff2"), 1.0 - smoothstep(-33, 49, j))
		var ripple: float = sin(1.53 * j + 1.9 * t)
		_bar(u - r, j - 26, r * 2 + 1, 1, Color(ink, 0.88 + 0.11 * ripple))
		if j % 5 == 0 or ripple > 0.82:
			var shore: float = u + (r if j % 2 else -r)
			_bar(shore - 17 + 3 * sway, j - 26, 26 + 5 * sway, 1, Color(deep, 0.45))
			_bar(shore - 4, j - 25, 16 + 4 * ripple, 1, Color(PEARL, 0.7))
	for j: int in 21:
		var w: float = 12 + 7 * sin(t * 1.8 + j * 2.1)
		_bar(10 + 7 * sin(t + j * 71) - w, 25 + j * 2, 2 * w, 1, Color(TEAL, 0.64 - j * 0.03))
	var swim_time := t if _weather_frozen else _cue_age(2)
	for i: int in 8:
		var direction: int = 1 if i < 5 else -1
		var x: float = direction * (fposmod(swim_time * 9.0 + 245.0 - (i * 22) % 117, 470.0) - 235)
		var y: float = (-23 if i < 5 else -62) + (i * 17) % 28 + 4 * sin(0.83 * t + i)
		var fin: float = sin(4.0 * t + i)
		var shade: Color = Color("#0e2954", 0.92)
		_bar(x - 5, y, 10, 2, shade)
		_bar(x - 3, y - 1, 6, 4, shade)
		_bar(x - 2, y - 1, 4, 1, Color(GLASS, 0.54))
		for k: int in 3:
			_bar(x - (5 + k) * direction, y - k + fin * k, 1, 2 + 2 * k, shade)
		_bar(x + 3 * direction, y, 1, 1, PEARL)
	# Rain reaches the water in widening broken ellipses.
	for i: int in 14:
		var age: float = fposmod(i * 0.37 + t * 0.56, 1.0)
		var x: int = (71 * i + 21) % 340 - 170
		var y: int = (67 * i + 9) % 146 - 92
		var r: float = 2.0 + 21.0 * age
		for k: int in 40:
			var angle: float = k * TAU / 40.0
			var crest: float = 0.48 + 0.35 * sin(3 * angle + t) + 0.15 * sin(k + i)
			_bar(x + cos(angle) * r, y + sin(angle) * r * 0.39, 2, 1, Color(GLASS, crest * (1 - age)))
		if age < 0.13:
			_star(x, y, 2, PEARL)
	# Rain skirts the near edge of the harbour. Reflections from the
	# opposite side drift through the lower half of the frame.
	for j: int in 68:
		var x: float = 140 + 8 * sin(j * 0.35 - t * 0.84) + j * 0.5
		var w: float = 7 + sin(j * 7.0 + t) * 5
		_bar(x - w, 24 + j * 2, w * 2, 1, Color(BEACON, 0.23 + 0.19 * sin(j * 3.7 + t)))
		_bar(x + 16, 27 + j * 2, w, 1, Color(GLASS, 0.18))
	# The timber edge and the lighted end of a mooring post give scale.
	for j: int in range(-ceili(maxi(width - 190, 0) / 15.0), 6):
		var x: int = -190 + j * 15
		var y: int = -10 + j * 12
		_bar(x, y, 15, 220, NIGHT)
		_bar(x, y, 15, 2, STONE)
		_bar(x + 1, y + 3, 13, 214, NEAR)
		_bar(x + 4, y + 6, 2, 2, STONE)
		_bar(x + 5, y, 10, 1, Color(TEAL, 0.72))
		for k: int in 8:
			var v := y + 8 + posmod(j * 31 + k * 17, 105)
			var u := x + 1 + posmod(j * 11 + k * k, 12)
			_bar(u, v, 1 + k % 2, 3 + k % 6, Color(NIGHT if k % 3 else STONE, 0.54))
		_bar(x + 13, y + 3, 1, 12 + posmod(j, 4) * 5, Color(GLASS, 0.34))
		_bar(x + 1, y + 1, 10, 1, Color(PEARL, 0.24))
	_bar(-144, -4, 18, 43, NIGHT)
	_bar(-131, -4, 4, 43, STONE)
	_bar(-146, -6, 22, 5, STONE)
	for i: int in 3:
		_bar(-146, 15 + i * 3, 21, 2, Color("#9f6a62"))
	_bar(-142, -12, 14, 6, HONEY)
	_bar(-140, -13, 10, 5, PEARL)
	_halo(-135, -9, 26, HONEY)
	for j: int in 24:
		var dye := 1.0 - j / 24.0
		_bar(-124 + 4 * sin(1.7 * t + j), -2 + j, 5 + j % 7, 1, Color(HONEY, dye * 0.41))
		_bar(-127, 2 + j, 1, 1, Color(HONEY, dye * 0.74))
	for j: int in 24:
		_bar(-100 + 2 * sin(2.1 * t + j), 52 + 4 * j, 3 + j % 5, 1, Color(GLASS, 0.27 - 0.01 * j))
	for i: int in 64:
		var x: float = posmod(i * 139, width * 2) - width
		var y: float = fposmod(109 * i + t * 62, 218.0) - 133
		_bar(x, y, 1, 2 + i % 5, Color(GLASS, 0.12))


func _underpass(width: int, t: float) -> void:
	var steel: Color = Color("#334e89")
	var keel: Color = Color("#0a193e")
	var iron: Color = Color("#142e60")
	var rust: Color = Color("#b46150")
	var ember: Color = Color("#ffb25d")
	var water: Color = Color("#20639c")
	# The distant shore dissolves in mist. Keep the skiff in silhouette.
	for j: int in range(-108, -12, 3):
		_bar(-width, j, 2 * width, 3, Color("#172d68").lerp(Color("#59abd9"), smoothstep(-94, -8, j)))
	for i: int in 38:
		var x: int = i * 13 - 241
		var h: int = 4 + (i * 17 + 4) % 15
		_bar(x, -12 - h, 12, h, Color("#345884"))
		_bar(x + 3, -15 - h, 5, 4, Color("#345884"))
	for i: int in 18:
		var x: float = fposmod(i * 67 + t * 1.6, 413.0) - 251
		_bar(x, -17 - (i * 23) % 60, 48 + i % 6 * 7, 2, Color(GLASS, 0.05))
	for j: int in range(-12, 216, 3):
		_bar(-width, j, 2 * width, 3, water.lerp(NIGHT, smoothstep(-13, 178, j)))
	for i: int in 276:
		var y: int = (i * 59) % 173 - 12
		var x: float = posmod(i * 137, width * 2) - width + sin(i + 1.6 * t) * 4
		_bar(x, y, 3 + (i * 19) % 17, 1, Color(GLASS if i % 3 else NIGHT, 0.07 + 0.05 * sin(i + t)))
	# Houses on pilings. The loading platform and its shadow sit just
	# above the water, separated by a slit of reflected light.
	for i: int in 4:
		var x: int = 62 + 23 * i
		var y: int = [-26, -37, -31, -35][i]
		_bar(x + 2, -18, 3, 10, iron)
		_bar(x + 18, -18, 3, 10, iron)
		_bar(x, y, 21, -17 - y, iron)
		_bar(x + 16, y, 5, -17 - y, keel)
		_bar(x + 3, y - 4, 11, 4, iron)
		_bar(x + 6, y - 8, 2, 5, iron)
		_bar(x - 2, y - 1, 25, 2, keel)
		_bar(x - 2, y - 1, 24, 1, Color("#85caee"))
		_bar(x + 1, y + 1, 1, -18 - y, steel)
		for k: int in 2:
			var hot: Color = ember if (i + k) % 3 else rust
			_bar(x + 4 + 5 * k, y + 3, 4, 4, hot)
			_bar(x + 4 + 5 * k, y + 3, 4, 1, HONEY if k == 0 else hot)
		_bar(x, -20, 20, 3, keel)
		_bar(x + 1, -20, 14, 1, rust)
		_halo(x + 8, y + 4, 11, ember)
		for k: int in 10:
			var wave: float = 3 * sin(k * 1.3 + t * 2 + i)
			_bar(x - 1 + wave, -8 + k * 2, 22, 2, Color(iron, 0.7 - k * 0.06))
			_bar(x + 4 + 1.5 * wave, -8 + k * 2, 7, 1, Color(ember, 0.66 - k * 0.06))
	_bar(59, -17, 94, 2, keel)
	_bar(96, -53, 1, 15, iron)
	_bar(93, -49, 7, 1, iron)
	_bar(96, -53, 1, 1, BEACON)
	for j: int in 53:
		var f: float = j / 52.0
		_bar(96 + j, -51 + 45 * f * (1.0 - f), 1, 1, iron)
	# Only a diagonal shaft reaches the water. It scatters into thin
	# streaks below the keeper's line, with no second lunar disc.
	for y: int in range(-97, 20):
		var x: float = 34 - (y - 15) * 0.54
		var light: float = 0.6 + 0.4 * smoothstep(-90, -1, y)
		_bar(x - 33, y, 52, 1, Color(GLASS, 0.075 * light))
		_bar(x - 19, y, 27, 1, Color(GLASS, 0.22 * light))
		_bar(x - 13, y, 8, 1, Color(PEARL, 0.06 * light))
		_bar(x + 15, y, 3, 1, Color(GLASS, 0.14 * light))
	for i: int in 23:
		var y: float = fposmod(i * 31.0 + t * 6.0, 98.0) - 84
		var x: float = 16 + i * 11 % 34 - (y - 15) * 0.54
		_bar(x, y, 1, 1, Color(PEARL, 0.31 + 0.29 * sin(1.7 * t + i)))
	_halo(31, 19, 39, GLASS)
	for j: int in 24:
		var x: float = 31 + 6 * sin(1.7 * t + j) + (j * 17) % 21 - 10
		var w: int = 4 + j * 11 % 16
		_bar(x - w, 17 + j * 2, 2 * w, 1, Color(TEAL if j % 3 else GLASS, 0.52 - j * 0.021))
		if j % 3 == 1:
			_bar(x - w - 6, 17 + j * 2, 4, 1, Color(PEARL, 0.52 - j * 0.021))
	# Two staggered iron ribs frame the opening. The lower rib catches
	# the light behind the bridge, leaving the near face in deep indigo.
	_bar(-width, -220, width * 2, 118, keel)
	for side: int in [-1, 1]:
		for j: int in range(0, 162, 2):
			var x: int = j if side == 1 else -j - 2
			var y: int = -13 - roundi(78 * sqrt(maxf(0, 1.0 - j * j / 20736.0)))
			var front: int = -13 - roundi(87 * sqrt(maxf(0, 1.0 - j * j / 25600.0)))
			_bar(x, -108, 2, y + 108, iron)
			_bar(x, y - 3, 2, 3, steel)
			_bar(x, y - 1, 2, 1, Color("#65a1df"))
			_bar(x, -108, 2, front + 108, keel)
			_bar(x, front - 4, 2, 2, steel)
			if j % 16 == 2:
				_bar(x, front, 2, y - front, keel)
				_bar(x, front + 2, 1, 1, Color("#87c6fa"))
		# Glimpses of the next span beyond the two main piers.
		_bar(160 if side == 1 else -width, -220, maxi(width - 160, 0), 150, keel)
		for j: int in range(160, width, 2):
			var x: int = j if side == 1 else -j - 2
			var y: int = -16 - roundi(56 * sqrt(maxf(0, 1.0 - pow(maxf(0, 230 - j) / 60.0, 2.0))))
			_bar(x, -89, 2, y + 89, keel)
			_bar(x, y - 2, 2, 2, iron)
		_bar(178 if side == 1 else -width, -72, maxi(width - 178, 0), 84, Color(keel, 0.5))
		_bar(159 if side == 1 else -178, -59, 5, 29, iron)
		_bar(161 if side == 1 else -175, -59, 1, 28, steel)
		for j: int in 3:
			_bar(157 if side == 1 else -180, -57 + j * 10, 9, 2, steel)
		_bar(159 if side == 1 else -178, -71, 5, 13, iron)
		_bar(156 if side == 1 else -181, -71, 11, 3, steel)
		_bar(108 if side == 1 else -122, -220, 1, 107, iron)
		for j: int in 54:
			var f: float = j / 53.0
			_bar(108 + j if side == 1 else -122 - j, -114 + 44 * f + 39 * f * (1.0 - f), 1, 2, iron)
		var edge: int = 141 if side == 1 else -178
		_bar(edge, -35, 37, 45, keel)
		_bar(edge, -35, 37, 3, steel)
		_bar(edge + 2, -31, 33, 1, iron)
		_bar(142 if side == 1 else -150, -32, 8, 39, steel)
		_bar(150 if side == 1 else -155, -32, 5, 39, iron)
		for j: int in 6:
			_bar(edge + 1, -28 + j * 6, 35, 1, Color(NIGHT, 0.57))
		_bar(edge - 4, 6, 45, 10, keel)
		_bar(edge - 4, 6, 45, 2, steel)
		for j: int in 6:
			_bar(edge - 1 + 7 * j, 10, 4, 2, rust if j % 2 else Color("#8f645c"))
		for j: int in 21:
			var dx: float = 4 * sin(j * 1.26 + t * 1.8)
			_bar(edge - 3 + dx, 16 + 2 * j, 42, 2, Color(keel, 0.93 - j * 0.04))
			_bar(edge + dx * 2, 17 + 2 * j, 18, 1, Color(steel, 0.65 - j * 0.03))
		_bar(edge - 9, 16, 57, 1, Color(GLASS, 0.53))
	# Loose cables, copper collars and two oil lamps hung at different
	# lengths. The chains pivot at the rib and the reflections follow.
	for side: int in [-1, 1]:
		for j: int in 87:
			var f: float = j / 86.0
			_bar(side * (60 + j), -89 + 43 * f + 77 * f * (1.0 - f), 1, 2, keel)
		var anchor: int = side * 125
		var y: int = -26 if side < 0 else -48
		var sway: float = 1.6 * sin(1.22 * t + side)
		var x: float = anchor + sway
		for j: int in range(-64, y - 6, 2):
			_bar(anchor - 1 + sway * (j + 64.0) / (y + 64.0), j, 2, 2, keel)
		_halo(x, y, 26, ember)
		_bar(x - 3, y - 10, 7, 4, keel)
		_bar(x - 5, y - 7, 11, 14, keel)
		_bar(x - 7, y - 6, 15, 2, rust)
		_bar(x - 4, y - 4, 9, 9, ember)
		_bar(x - 2, y - 3, 5, 7, HONEY)
		_bar(x - 1, y - 2, 3, 5, PEARL)
		_bar(x - 6, y + 5, 13, 1, rust)
		_bar(x - 3, y + 7, 7, 2, keel)
		_halo(x, y, 12, HONEY)
		for j: int in 72:
			var u: float = x + sin(j * 1.54 + 1.9 * t) * 4 + side * 0.37 * j
			var gleam: float = (0.37 + 0.21 * sin(j * 0.88 - t * 1.3)) * (1.0 - j / 72.0)
			_bar(u - 4, 4 + 2 * j, 9 + j % 3, 1, Color(ember, gleam))
			if j % 4 == 1:
				_bar(u, 5 + 2 * j, 4, 1, Color(HONEY, gleam))


# The projection is cast from the crystal foot, along the direction of
# the window light. Every filament is clipped to that same silhouette.
func _tidal_shadow(t: float, bloom: float) -> void:
	for j: int in range(-3, 48):
		var depth: float = clampf(j / 44.0, 0.0, 1.0)
		var facet: float = minf(1.0, minf((j + 3.0) / 18.0, (48.0 - j) / 19.0))
		var wave: float = sin(j * 0.75 - t * 1.74) + 0.6 * sin(j * 2.33 + t * 2.06)
		var centre: float = -27 + 2.31 * j + (4.0 + wave * 1.3) * depth
		var radius: float = (33.0 + 9 * depth) * facet
		var lit: float = bloom * (1.0 - smoothstep(0.56 * bloom, 0.56 * bloom + 0.63, depth))
		var y: int = j + 13
		var dark: float = 0.67 - 0.44 * depth
		var edge: float = 1.0 + 3.4 * depth
		var base: Color = Color("#06142f").lerp(Color("#046884"), lit)
		# The dark contact at the foot softens with distance. The plank
		# seams and the grain stay visible through the refracted water.
		for k: int in 3:
			var spread: float = k * edge
			_bar(centre - radius - spread, y, 2 * (radius + spread), 1, Color(base, facet * dark * (0.55 - k * 0.15)))
		if lit <= 0.0:
			continue
		var seam: float = 0.55 if posmod(y + 4, 11) == 10 else 1.0
		var gain: float = lit * facet * seam
		_bar(centre - radius, y, 2 * radius, 1, Color(TEAL, gain * (0.18 + 0.05 * wave)))
		# Two refracted fans drift apart, intersect and break into light.
		for k: int in 4:
			var a: float = t * (1.15 if k % 2 else -0.86) + j * 0.29 + k * 2.63
			var current: float = 0.74 * sin(a + 0.5 * sin(t + j * 0.7)) + wave * 0.09
			var glint: float = pow(0.5 + 0.5 * sin(j * 0.94 + k * 31.0 + 1.81 * t), 3.0)
			var span: float = radius * (0.08 + glint * 0.33)
			var x: float = centre + current * (radius - span)
			_bar(x - span, y, 2 * span, 1, Color(TEAL, gain * (0.24 + glint * 0.41)))
			if glint > 0.47:
				_bar(x - span * 0.45, y, span * 0.8, 1, Color(PEARL, gain * glint * 0.66))
		for side: int in [-1, 1]:
			var rim: float = maxf(0, sin(0.45 * j + t * side + wave * 0.31))
			_bar(centre + side * radius - 3, y, 6, 1, Color(TEAL, 0.46 * gain * rim))
			_bar(centre + side * radius + 5 * side, y, 4, 1, Color(GLASS, 0.19 * gain * rim))
	# The same shoal seen in the moon's reflection slips through the light.
	for k: int in 2:
		var phase: float = fposmod(0.108 * t + 0.18 * k, 1.0)
		var x: float = 9 + phase * 49 + k * 11
		var y: float = 31 + phase * 7 + k * 7 + sin(phase * PI)
		var alpha: float = bloom * smoothstep(0.0, 0.25, phase) * (1 - smoothstep(0.74, 1.0, phase))
		var ink: Color = Color("#082f51", alpha * 0.7)
		_bar(x - 4, y, 10, 1, ink)
		_bar(x - 2, y - 1, 6, 3, ink)
		_bar(x - 6, y - 1 + sin(5 * t + k), 2, 3, ink)
		_bar(x + 2, y - 1, 2, 1, Color(PEARL, alpha * 0.68))


# Cut quartz seen through rain. The three long faces share a moving
# reflection, but refract it at different angles on either side of the ridge.
func _quartz(t: float, bloom: float) -> void:
	var tilt: float = 0.5 + 0.5 * sin(t * 0.82)
	for j: int in range(76):
		var y: int = j - 53
		var u: float = j / 75.0
		var taper: float = clampf(minf(j / 19.0, (76 - j) / 17.0), 0, 1)
		var x: float = -27 - 4 * u
		var l: float = roundf(x - 25 * taper)
		var r: float = roundf(x + 27 * taper)
		var a: float = roundf(x - taper * (14 - 4 * u))
		var b: float = roundf(x + taper * (2 + 11 * u))
		var facet: float = 1.0 - smoothstep(0, 31, absf(j - 14))
		var pulse: float = 0.5 + 0.5 * sin(j * 0.17 + t * 0.92)
		var lit: Color = Color("#1884ad").lerp(Color("#acf7fa"), facet)
		var core: Color = Color("#064675").lerp(Color("#1fbbcf"), facet + 0.19 * pulse)
		var far: Color = Color("#0a284f").lerp(Color("#126899"), facet + 0.21 * pulse)
		var gleam: float = maxf(0.0, 1.0 - absf(j - 56 - 4 * tilt) / 21.0)
		_bar(l, y, a - l, 1, lit.lerp(TEAL, gleam * 0.56))
		_bar(a, y, b - a, 1, core.lerp(TEAL, gleam * bloom * 0.44))
		_bar(b, y, r - b + 1, 1, far)
		# Offset bevels and the pavilion catch the same light as the sea.
		if j < 28:
			_bar(l, y, (r - l) * (1 - j / 28.0), 1, Color(PEARL, 0.68))
			_bar(b, y, (r - b) * (1 - j / 28.0), 1, Color(GLASS, 0.83))
		if j >= 26 and j < 56:
			var slash: float = (j - 26) / 30.0
			_bar(a, y, slash * (b - a), 1, Color(TEAL, 0.17 + 0.18 * pulse))
			_bar(b + (r - b) * (1 - slash), y, 2, 1, Color(GLASS, 0.43))
		if j > 46:
			_bar(l, y, (b - l) * (j - 46) / 30.0, 1, Color("#05345c", 0.65))
			_bar(b, y, (r - b) * (j - 46) / 30.0, 1, Color(TEAL, 0.49))
		if j > 29 and j < 67:
			var ripple: float = sin(j * 0.58 - t * 1.9)
			_bar(a + 2 + ripple * 2, y, 4 + 3 * pulse, 1, Color(PEARL, 0.32 * pow(pulse, 5)))
		_bar(l, y, 2, 1, Color(PEARL, 0.27 + 0.71 * facet))
		_bar(a, y, 1, 1, Color(PEARL, 0.42 * pulse))
		_bar(b, y, 1, 1, Color(GLASS, 0.83 * tilt))
		_bar(r, y, 1, 1, Color(TEAL, 0.56))
	_bar(-43, -28, 2, 13, Color(PEARL, 0.65))
	_star(-50, -36, 2 + roundi(tilt * 2), PEARL)
	_halo(-46, -33, 22, GLASS)
	_halo(-14, 5, 14, TEAL)


# A sloping window of light, the crystal on the cabin's battered table
# and a little sea moving *inside* its shadow.
# The stowaway hears the tide before the ferryman notices the prints.
# Mask the kitten with the logbooks so the ears break the silhouette first.
func _cabin_kitten(age: float, bloom: float) -> void:
	var rise := 1.0 if _still else smoothstep(1.08, 1.88, age)
	if rise <= 0.0:
		return
	var x := 139 - roundi(4.0 * rise)
	var y := 11 - roundi(31.0 * rise)
	var blink := not _weather_frozen and fposmod(age - 2.8, 4.7) < 0.13
	IslandArt.Plate.hood(self, x, y, true, blink)
	# Only the upper folds of the scarf clear the logbook. Cold light from
	# the crystal picks out the near seam, leaving the hood lining dark.
	_bar(x - 12, y + 8, 24, 5, Color("#8a3430"))
	_bar(x - 10, y + 7, 17, 2, Color("#dd6438"))
	_bar(x + 5, y + 6, 7, 2, Color("#c54b2e"))
	_bar(x - 4, y + 9, 6, 1, HONEY)
	_bar(x - 5, y + 10, 2, 3, HONEY)
	_bar(x - 15, y - 4, 2, 10, Color(TEAL, bloom * 0.55))
	_bar(x - 13, y + 6, 6, 2, Color(TEAL, bloom * 0.45))


func _cabin(width: int, t: float) -> void:
	var wood: Color = Color("#253962")
	var copper: Color = Color("#c97948")
	var hull: Color = Color("#17294c")
	_bar(-width, -220, width * 2, 440, hull)
	for i: int in range(-110, 1, 2):
		_bar(-164, i, 330, 2, NIGHT.lerp(Color("#457cb6"), smoothstep(-106, -24, i)))
	_moon(-108, -71, 15, t, 0.88)
	for i: int in 14:
		var x: int = i * 25 - 171
		var h: int = (i * 71) % 37 + 17
		_bar(x, -h, 24, h, STONE)
		_bar(x + 4, -h - 3, 13, 4, STONE)
		for k: int in 9:
			var hot: bool = (k * 7 + i) % 9 < 3
			_bar(x + 4 + 6 * (k % 3), 3 - h + floori(k / 3.0) * 7, 3, 3,
					Color(HONEY if hot else GLASS, 0.8 if hot else 0.22))
	for i: int in 98:
		var x: int = (i * 127) % 324 - 162
		var y: float = fposmod(t * (8 + i % 21) + i * 41, 96) - 104
		_bar(x, y, 1, 1 + i % 7, Color(GLASS, 0.25))
		_bar(x, y + i % 7, 1, 1, Color(PEARL, 0.59))
	# The window, finger joints and the rivets on the inside of the hull.
	_bar(-width, -220, width * 2, 117, wood)
	_bar(-width, -103, width * 2, 9, NIGHT)
	for side: int in [-1, 1]:
		for i: int in range(192, width, 48):
			var rib: int = side * (i + 13)
			_bar(rib, -94, 7, 77, NIGHT)
			_bar(rib + 1, -94, 2, 77, STONE)
			for j: int in 4:
				_bar(rib + 1, -86 + 18 * j, 2, 2, copper)
	_bar(-width, -112, width * 2, 2, Color(copper, 0.31))
	for x: int in [-173, -82, 74, 153]:
		_bar(x, -103, 15, 91, NIGHT)
		_bar(x + 1, -98, 9, 87, wood)
		_bar(x + 13, -94, 2, 76, Color("#557eb3"))
		for j: int in 4:
			_bar(x + 4, -89 + j * 23, 3, 3, STONE)
			_bar(x + 4, -89 + j * 23, 2, 1, Color("#6ca3d4"))
	_bar(-width, -17, width * 2, 19, NIGHT)
	_bar(-width, -17, width * 2, 2, STONE)
	_bar(-width, -13, width * 2, 7, wood)
	for j: int in 21:
		_bar(-width, -4 + j * 11, width * 2, 10, wood.lerp(NEAR, smoothstep(0.0, 11.0, j)))
		_bar(-width, -4 + j * 11, width * 2, 1, Color(copper, lerpf(0.28, 0.05, smoothstep(3.0, 7.0, j))))
		for k: int in 16:
			_bar(posmod(47 * k + j * 141, width * 2) - width, -3 + j * 11 + k % 7,
					5 + posmod(k * j * 3, 25), 1, Color(NIGHT, 0.32))
	# An old marine receiver. Its warm tuning needle barely moves.
	_bar(-161, -37, 63, 54, NIGHT)
	_bar(-158, -40, 57, 53, copper)
	_bar(-154, -37, 55, 51, Color("#825666"))
	_bar(-151, -34, 50, 46, NIGHT)
	_bar(-149, -30, 46, 9, Color("#e08455"))
	_bar(-148, -29, 44, 4, HONEY)
	for j: int in 14:
		_bar(-146 + j * 3, -29, 1, 2 + j % 3, copper)
	_bar(-125 + 3 * sin(t * 0.8), -30, 1, 9, PEARL)
	for j: int in 8:
		_bar(-147, -17 + j * 3, 28, 1, STONE)
	for j: int in 2:
		_bar(-114, -15 + j * 12, 8, 8, wood)
		_bar(-113, -16 + j * 12, 6, 2, copper)
	_bar(-146, -69, 1, 29, STONE)
	_bar(-147, -70, 3, 2, HONEY)
	_halo(-125, -26, 33, HONEY)
	var age := _cue_age(4)
	var bloom := smoothstep(0.66, 2.08, age)
	_cabin_kitten(age, bloom)
	# The ferry log with a loose ticket between the covers.
	for i: int in 3:
		var x: int = 115 + [0, 9, -6][i]
		var y: int = 11 - i * 10
		_bar(x, y, 70, 10, NIGHT)
		_bar(x, y, 68, 2, copper if i != 1 else STONE)
		_bar(x + 5, y + 3, 63, 5, Color("#b57559"))
		_bar(x + 6, y + 6, 62, 1, Color("#86524d"))
		_bar(x + 3, y + 1, 11, 1, Color(TEAL, 0.74 * bloom))
		_bar(x + 4, y + 3, 34, 1, Color(PEARL, 0.42))
		_bar(x + 47, y + 5, 13, 1, Color(NIGHT, 0.43))
	_bar(140, -4, 12, 15, Color("#e89957"))
	_bar(140, -4, 12, 2, HONEY)
	_bar(140, 8, 12, 1, Color("#a95a51"))
	for j: int in 4:
		_bar(141 + j * 3, 4, 1, 2, Color("#a95a51"))
	_bar(142, 0, 5, 2, PEARL)
	if age > 1.83:
		for paw: int in [123, 143]:
			_bar(paw, -9, 8, 4, Color("#82aacf"))
			_bar(paw + 1, -11, 6, 6, Color("#e5f5ff"))
			_bar(paw + 3, -7, 1, 2, Color("#97c5e1"))
	# The moon outside the port lights the quartz first and then the desk.
	var swing: float = sin(0.92 * t) * 2
	for j: int in range(-72, 23):
		var mid: float = -108 + (j + 72) * 1.04 + swing
		var alpha: float = smoothstep(-72, -34, j) * (1.0 - smoothstep(4, 23, j))
		for k: int in 5:
			var r: float = (11 + k * 6) * (1 + j * 0.009)
			_bar(mid - r, j, r * 2, 1, Color(GLASS, alpha * (0.093 - k * 0.017)))
		_bar(mid - 18, j, 3, 1, Color(PEARL, 0.052 * alpha))
		_bar(mid + 26, j, 6, 1, Color(TEAL, 0.056 * alpha))
	# Light from the radio, and the log's cast shadow against the planks.
	for j: int in 22:
		var shine: float = pow(1.0 - j / 22.0, 2)
		_bar(-151 - j * 0.63, 17 + j, 50, 1, Color(copper, 0.36 * shine))
		_bar(108 + j, 20 + j, 77 + j, 1, Color(NIGHT, 0.43 * shine))
	_halo(-28, -14, 63, Color("#2788c2"))
	# A little light spills off the glass onto the dark wood.
	for j: int in range(-26, 27):
		var falloff: float = 1.0 - pow(j / 27.0, 2.0)
		var u: float = 26 + 1.62 * j
		for k: int in 5:
			var w: float = (21 + 10 * k) * sqrt(falloff)
			_bar(u - w, 34 + j, 2 * w, 1, Color(TEAL, falloff * bloom * 0.033))
	_tidal_shadow(t, bloom)
	_quartz(t, bloom)
	for j: int in 26:
		var u: float = fposmod(j * 43 + t * 4, 100)
		var v: float = fposmod(j * 31 + t * 3, 89)
		_bar(u - 96 + v * 0.65, v - 76, 1, 1, Color(PEARL, 0.27 + 0.23 * sin(t + j * 9)))


# The old lower quay is still unlit when the ferry sets out. Leave an
# open channel between the rail viaduct and the broken fender piles.
func _old_berth(width: int, h: int, t: float) -> void:
	var concrete := Color("#24497a")
	var trim := Grid.STONE[0]
	var foot := h + 33
	var x := 101
	# River mist separates the dark crane cable from the rail behind it.
	for j: int in range(-13, 12):
		var opacity := 0.21 * (1.0 - smoothstep(1.0, 13.0, absf(j)))
		_bar(-width, h - 11 + j * 2, 2 * width, 2, Color(GLASS, opacity))
	if x >= width:
		return
	_bar(x, foot, width - x, 7, NIGHT)
	_bar(x, foot, width - x, 1, trim)
	for i: int in range(x + 5, width, 28):
		_bar(i, foot + 7, 6, 4, NIGHT)
		_bar(i, foot + 7, 1, 4, concrete)
		for j: int in 9:
			var wave := sin(2.1 * t + i + 3.2 * j) * 3.0
			_bar(i + wave, foot + 11 + j * 2, 9, 2, Color(NIGHT, 0.56 - j * 0.06))
			_bar(i - 2 + wave, foot + 24 + j * 2, 4, 1, Color(trim, 0.34 - j * 0.04))
	# A disused crane and its slack hoist stand out against the fog.
	_bar(x + 26, foot - 56, 6, 54, NIGHT)
	_bar(x + 26, foot - 56, 1, 54, concrete)
	_bar(x + 26, foot - 58, 2, 2, Color(BEACON, 0.65 + 0.26 * sin(t)))
	_bar(x - 16, foot - 42, 68, 4, NIGHT)
	_bar(x - 16, foot - 42, 67, 1, trim)
	_bar(x + 39, foot - 41, 12, 10, NIGHT)
	_bar(x + 40, foot - 39, 4, 7, STONE)
	for j: int in 15:
		_bar(x + 26 - j * 3, foot - 56 + j, 4, 1, NIGHT)
		_bar(x + 31 + j, foot - 56 + j, 2, 1, NIGHT)
	_bar(x - 8, foot - 38, 1, 24, NIGHT)
	_bar(x - 9, foot - 15, 3, 4, NIGHT)
	_bar(x - 9, foot - 15, 2, 1, concrete)
	_bar(x + 17, foot - 38, 11, 9, NIGHT)
	_bar(x + 18, foot - 37, 6, 4, concrete)
	_bar(x + 18, foot - 37, 6, 1, trim)
	# Offset roof plates, vent openings and an exposed cable.
	_bar(x + 22, foot - 17, maxi(0, width - x - 22), 17, NEAR)
	_bar(x + 22, foot - 17, 8, 17, concrete)
	_bar(x + 29, foot - 16, 1, 16, NIGHT)
	_bar(x + 41, foot - 22, 16, 5, NEAR)
	_bar(x + 19, foot - 18, maxi(0, width - x - 19), 3, NIGHT)
	_bar(x + 19, foot - 18, maxi(0, width - x - 19), 1, trim)
	for i: int in range(x + 34, width, 15):
		_bar(i, foot - 12, 10, 7, NIGHT)
		_bar(i, foot - 11, 2, 5, STONE)
		_bar(i + 4, foot - 11, 5, 1, concrete)
	for i: int in 40:
		var k := i / 39.0
		_bar(x + 58 + i, foot - 15 + 21 * k * (1 - k), 1, 1, NIGHT)
	for i: int in [x + 2, x + 14, x - 18, x - 30]:
		var bottom := foot + 2 + (9 if i > x else i % 13)
		_bar(i, bottom - 16, 4, 16, NIGHT)
		_bar(i, bottom - 16, 1, 12, concrete)
		_bar(i, bottom - 16, 4, 1, trim)
		_bar(i - 1, bottom - 12, 6, 2, NEAR)
		for j: int in 5:
			_bar(i + 1.5 * sin(t * 2 + j * 3.6), bottom + j * 2, 5 + j, 1, Color(NIGHT, 0.51 - j * 0.09))


# The same bollard frames departure and homecoming. Its empty glass
# finally catches in the chain of lamps that runs down the lower quay.
func _quay_lamp(width: int, t: float) -> void:
	var x := 46 - width
	var foot := 68
	var power := smoothstep(1.04, 1.68, _cue_age(page)) if ending else 0.0
	var copper := Color("#b26b5a")
	for j: int in 13:
		var u := x + 15 + j * 4
		var y := foot + 8 + j * 2
		_bar(-width, y, u + width, 2, NEAR)
		_bar(-width, y + 1, u + width, 1, Color(STONE, 0.52))
		_bar(u - 6, y, 7, 1, Color(GLASS, 0.56))
	_bar(-width, foot + 34, x + 68 + width, 160, NIGHT)
	# The rope hangs against open water and meets the top of the post.
	for j: int in 47:
		var y := foot - 8 - 0.61 * j + 8.0 * sin(PI * j / 46.0)
		_bar(x - j, y, 1, 3, NIGHT)
		_bar(x - j, y, 1, 1, STONE)
	_bar(x - 10, foot - 19, 21, 36, NIGHT)
	_bar(x + 5, foot - 16, 6, 32, NEAR)
	_bar(x + 10, foot - 16, 1, 32, STONE)
	for j: int in 3:
		_bar(x - 12, foot - 9 + j * 3, 25, 2, Color("#5f4c62"))
		_bar(x + 4, foot - 9 + j * 3, 9, 1, copper)
	_bar(x - 13, foot - 20, 27, 4, NIGHT)
	_bar(x - 13, foot - 20, 27, 1, STONE.lerp(HONEY, power))
	_bar(x - 8, foot - 39, 17, 19, NIGHT)
	_bar(x - 6, foot - 37, 13, 15, NEAR.lerp(HONEY, power))
	_bar(x + 3, foot - 37, 3, 15, STONE.lerp(PEARL, power))
	_bar(x - 4, foot - 24, 9, 2, NIGHT)
	_bar(x - 10, foot - 40, 21, 4, NIGHT)
	_bar(x - 10, foot - 40, 21, 1, STONE)
	_bar(x - 5, foot - 43, 11, 3, NEAR)
	_bar(x - 1, foot - 45, 3, 2, STONE)
	if power > 0.0:
		_bar(x - 2, foot - 31, 5, 8, Color(PEARL, power))
		_halo(x, foot - 29, 24, Color(HONEY, power))
		for j: int in 12:
			_bar(x - 8 - j, foot + 18 + j, 23 + j, 1, Color(HONEY, power * (0.47 - 0.038 * j)))


# The lens leaves the arch, follows the bow and settles on the bay.
# Use the live anchors, including the narrow-screen crop and tidal bob.
func _quay_point(uv: Vector2) -> Vector2:
	return (size * uv - (size * 0.5).round()) / _pixel_scale()


func _moon_position() -> Vector2:
	if ending:
		return Vector2(-83, -81)
	var berth := Vector2(-53, -61)
	if _still or arrival >= 1.0:
		return berth
	return _quay_point(_moon_uv).lerp(berth, smoothstep(0.20, 0.92, arrival))


func _bow_position(t: float) -> Vector2:
	var berth := Vector2(-55, 18 + sin(t * 1.46))
	if _still or arrival >= 1.0:
		return berth
	return _quay_point(_bow_uv).lerp(berth, smoothstep(0.10, 0.84, arrival))


func _bay(width: int, t: float) -> void:
	var h: int = -14 if ending else 6
	var moon := _moon_position().round()
	var radius := 29
	var pan := -40 if ending else int(moon.x) + 53
	if arrival < 1.0 and not _still:
		var opening_radius := size.y * 0.176 / _pixel_scale()
		radius = roundi(lerpf(opening_radius, 29.0, smoothstep(0.13, 0.87, arrival)))
	var dawn := lerpf(0.34, 1.0, smoothstep(0.0, 1.64, _cue_age(page))) if ending else 0.0
	_night_sky(width, h, int(moon.x), t, dawn, int(moon.y), radius)
	_high_city(width, h, pan, t, dawn)
	_tide(width, h, int(moon.x), pan, t, dawn)
	if ending:
		_low_city(h, 42, t)
		_boat(-35, 7, 1.44, t, 1.0)
	else:
		_old_berth(width, h, t)
		if _still or arrival >= 1.0:
			_skiff(-71, 25 + sin(t * 1.46), t)
	_quay_lamp(width, t)


func _boat(x: int, y: int, zoom: float, t: float, lift: float) -> void:
	_boat_origin = Vector2(x, y + sin(t * 1.46))
	_boat_zoom = zoom
	_ferryman(t, lift)
	if ending:
		# Home, asleep next to the mast. Bob with the same hull as the boat.
		var sail := Color("#dce9e6")
		_bar(-4, -16, 12, 4, Color("#142f43"))
		_bar(-3, -17, 8, 3, Color("#326c79"))
		_bar(-5, -17, 10, 1, Color("#d95a33"))
		_bar(2, -18, 7, 5, sail)
		_bar(2, -20, 1, 3, sail)
		_bar(8, -20, 1, 3, sail)
		_bar(4, -19, 3, 1, PEARL)
		_bar(3, -17, 5, 3, NIGHT)
		_bar(4, -16, 1, 1, HONEY)
		_bar(6, -16, 1, 1, HONEY)
		_bar(1, -14, 7, 1, Color("#d95a33"))
		_bar(2, -13, 1, 1, BEACON)
		_bar(-5, -14, 2, 3, sail)
		_bar(-5 + roundi(sin(t * 1.8)), -11, 2, 2, sail)
	_boat_zoom = 0.0


func _scene(index: int, width: int, t: float) -> void:
	if not ending and index == TIDEPORT_PAGE:
		# The paw prints, pickup and first steps now share a single page.
		# Reveal the pier first, then let the kitten move once the mist clears.
		var walk := smoothstep(0.72, 1.92, _cue_age(TIDEPORT_PAGE))
		IslandArt.paint(self, 0, walk, width, t)
		return
	match index:
		0, PROLOGUE_PAGES:
			_bay(width, t)
		1:
			_terrace(width, t)
		2:
			_mirror_pool(width, t)
		3:
			_underpass(width, t)
			var lift: float = smoothstep(0.87, LIFT_END, _cue_age(3))
			_boat(-50, 0, 3.0, t, lift)
		4:
			_cabin(width, t)


# Split the two drawings behind a moving bank of mist. No frame grab,
# timer or texture swap. A reversal retraces the exact same boundary.
func _turn_scene(index: int, part: float, width: int, height: int, t: float) -> void:
	var sideways: bool = index >= 2
	var reverse: bool = index in [1, 2]
	var span: int = width if sideways else height
	var radius: int = 51 if sideways else 36
	var edge: int = roundi((part * 2.0 - 1.0) * (span + radius)) * (-1 if reverse else 1)
	var a: int = edge if reverse else -span
	var length: int = span - edge if reverse else edge + span
	_reveal = Rect2(a, -height, length, 2 * height) if sideways else Rect2(-width, a, 2 * width, length)
	_revealing = true
	if length > 0:
		_bar(-width, -height, 2 * width, 2 * height, NIGHT)
		_scene(index + 1, width, t)
	_revealing = false
	var shade: Color = [Color("#365993"), Color("#245f9c"), Color("#112c57"), Color("#194578"), Color("#173957")][index]
	for i: int in range(-radius, radius, 2):
		var opacity: float = 1.0 - smoothstep(3.0, radius, absi(i))
		var ink: Color = Color(shade.lerp(NIGHT, smoothstep(0, radius, absi(i))), opacity)
		if sideways:
			_bar(edge + i, -height, 2, 2 * height, ink)
		else:
			_bar(-width, edge + i, 2 * width, 2, ink)
	for i: int in 88:
		var delta: float = sin(i * 2.75 + t * 0.63) * (i % 26)
		var pos: float = posmod(i * 139, 2 * (height if sideways else width)) - (height if sideways else width)
		var glint: Color = Color(PEARL if i % 7 == 0 else GLASS, 0.28 + 0.22 * sin(i * 3.7 + t))
		if sideways:
			_bar(edge + delta, pos, 1, 1 + i % 6, glint)
		else:
			_bar(pos, edge + delta, 1 + i % 9, 1, glint)


# The cabin has one owner at a time. Move its origin with the bow lamp,
# keeping the mast, windows and all their reflections in the same frame.
func _crossing(centre: Vector2, px: float) -> void:
	var t := _scene_time()
	var lamp := _bow_position(t)
	var zoom := lerpf(0.54, 1.0, smoothstep(0.09, 0.82, arrival))
	var light := 1.0 - smoothstep(0.06, 0.81, arrival)
	draw_set_transform((centre + lamp * px).round(), 0.0, Vector2.ONE * (zoom * px))
	if light > 0.0:
		_halo(0, 0, 42, Color(HONEY, light))
		_halo(0, 0, 22, Color(HONEY, light))
	_skiff(-16, 7, t)
	for i in 14:
		var glint := sin(i * 7.28 + 1.3 * t)
		var breadth := 3.0 + i % 7
		_bar(glint * (1 + i * 0.48) - 0.5 * breadth, 14 + i * 2,
				breadth, 1, Color(HONEY, light * (0.57 - i * 0.04)))
	draw_set_transform(Vector2.ZERO)


func _draw() -> void:
	if not visible:
		return
	var centre := (size * 0.5).round()
	var px := _pixel_scale()
	if _still and arrival < 1.0:
		# Short stationary dissolve. No tracking, zoom or moving light.
		if arrival >= HANDOFF:
			_illustration(centre, px)
		var veil := smoothstep(0.0, HANDOFF, arrival) * (1.0 - smoothstep(HANDOFF, 0.96, arrival))
		draw_rect(Rect2(Vector2.ZERO, size), Color(NIGHT, veil))
	else:
		if ending and _landfall < 1.0:
			# Carry the last level's blue veil into the first light of dawn.
			draw_rect(Rect2(Vector2.ZERO, size), Color(NIGHT, 0.26 * (1.0 - _landfall)))
		_ink_alpha = smoothstep(0.0, HANDOFF, arrival) * smoothstep(0.0, 1.0, _landfall)
		if _ink_alpha > 0.0:
			_illustration(centre, px)
		_ink_alpha = 1.0
		if arrival < 1.0:
			_crossing(centre, px)
	# A page control should only be offered as the line becomes readable.
	_ink_alpha = smoothstep(0.82, 1.0, arrival) * smoothstep(0.32, 1.0, _landfall)
	if _ink_alpha > 0.0:
		_footer(centre, px)
	_ink_alpha = 1.0


func _illustration(centre: Vector2, scale_px: float) -> void:
	var t := _scene_time()
	var width := ceili(centre.x / scale_px) + 2
	_brush.draw_rect(Rect2(Vector2.ZERO, size), Color(NIGHT, _ink_alpha * _ink_alpha))
	_brush.draw_set_transform(centre, 0.0, Vector2.ONE * scale_px)
	if island_id >= 0:
		IslandArt.paint(self, island_id, _shot, width, t)
	else:
		var index: int = floori(_shot)
		_scene(index, width, t)
		if not ending and _shot > index:
			_turn_scene(index, _shot - index, width, ceili(centre.y / scale_px) + 2, t)
	_brush.draw_set_transform(Vector2.ZERO)


func _footer(centre: Vector2, scale_px: float) -> void:
	draw_set_transform(Vector2.ZERO)
	var button := skip_rect()
	var y := button.get_center().y
	var pages: int = _page_count()
	var local_page: int = page - _first_page()
	# Only small unboxed lights and legends sit over the illustration.
	if pages > 1:
		var rail: float = y - 36.0
		for i: int in pages:
			var x: float = centre.x + (i - 0.5 * (pages - 1)) * 22
			_bar(x - 2, rail - 2, 4, 4, Color(GLASS, 0.49))
		var marker: float = centre.x + (_shot - 0.5 * (pages - 1)) * 22
		_bar(marker - 5, rail - 2, 10, 4, HONEY)
		_bar(marker - 2, rail - 5, 4, 10, PEARL)
	if ending and is_last_page():
		var credit := GameData.loc("制作人  ·  Finbone", "Created by Finbone")
		_caption(credit, centre.x, centre.y - 83 * scale_px, 24, PEARL)
	var back: String = GameData.loc("上一页", "Previous")
	var active: bool = local_page > 0
	var prompt := _next_label()
	var spans := _page_spans()
	var left_span := spans.x
	var right_span := spans.y
	var gap: float = 24.0
	var anchor: float = centre.x + (left_span - right_span) * 0.5
	var prev_colour: Color = Color("#c0ddfb")
	if active:
		_caption(back, anchor - gap - left_span * 0.5, y, 20, prev_colour)
	else:
		anchor = centre.x - gap - right_span * 0.5 - 8
	_caption(prompt, anchor + gap + right_span * 0.5, y, 20, TEAL)
	for i: int in 4:
		if active:
			_bar(anchor - gap - left_span - 14 - i * 2, y - 7 + 2 * i, 2, 14 - 4 * i, prev_colour)
		_bar(anchor + gap + right_span + 12 + i * 2, y - 7 + 2 * i, 2, 14 - 4 * i, TEAL)
	_caption(_skip_label(), button.get_center().x, y, 20, Color("#c0ddfb"))


func _caption(line: String, x: float, y: float, px: int, ink: Color) -> void:
	var base: Vector2 = Vector2(x - 0.5 * size.x, y + px * 0.34).round()
	draw_string(_font, base + Vector2(0, 2), line, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, Color(NIGHT, _ink_alpha))
	draw_string(_font, base, line, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, Color(ink, _ink_alpha))
