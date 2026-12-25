class_name HudOverlay
extends Control

## Native-resolution overlay for the pixel viewport. Only the outer-world
## inset is a render target. Labels, keycaps and icons stay on the UI canvas.
signal action_requested(action_id: String)

const MINT := Color("#88fbe4")
const PAPER := Color("#f0f7ff")
const SHADOW := Color("#09132bd9")
const INK := Color("#d7e5f5")
const EDGE := 34.0
const TOP := 46.0

# Reuse the bitmap silhouettes from the project's HTML controls.
const ICONS := {
	"levels": [
		"111101111",
		"100101111",
		"100101111",
		"111101111",
		".........",
		"111101111",
		"111101001",
		"111101001",
		"111101111"
	],
	"undo": [
		"...1.......",
		"..11.......",
		".11........",
		"11111111...",
		"111111111..",
		".11....111.",
		"..11....11.",
		"...1.....11",
		".........11"
	],
	"hint": [
		"...11111...",
		"..11...11..",
		".11.....11.",
		".1...1...1.",
		".1..111..1.",
		".1...1...1.",
		"..1.....1..",
		"...11.11...",
		"...11111...",
		"...........",
		"...11111...",
		"....111...."
	],
	"menu": [
		"111..111",
		"111..111",
		"111..111",
		"111..111",
		"111..111",
		"111..111",
		"111..111",
		"111..111",
		"111..111"
	],
	"orbit": [
		"..............111......",
		"...............111.....",
		"................111....",
		".....111111111111111...",
		"...111111111111111111..",
		"..111...........111....",
		".111......aa.....11....",
		".11.....aaaaaa....1....",
		"11.....aaaaaaaa........",
		"11.....bbbaaacc........",
		"11.....bbbbcccc.....cc.",
		".11....bbbbcccc.....cc.",
		".111...bbbbcccc....ccc.",
		"..111....bbcc.....ccc..",
		"...1111..........ccc...",
		".....1111......cccc....",
		"........bbbbbbcc......."
	],
}


class HudButton extends Button:
	var action: String
	var shortcut_label: String
	var caption: String
	var number: String
	var coach := 0.0

	func _init(id: String) -> void:
		action = id
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		flat = true
		for state_name in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			add_theme_stylebox_override(state_name, StyleBoxEmpty.new())

	func _rows(key: String, center: Vector2, d: int, mirror: bool, colors: Dictionary) -> void:
		var rows: Array = ICONS[key]
		var columns: int = rows[0].length()
		var start: Vector2 = (center - Vector2(columns, rows.size()) * (0.5 * d)).round()
		for y in rows.size():
			var row: String = rows[y]
			var x: int = 0
			while x < columns:
				var first: int = x
				var tone: String = row[x]
				x += 1
				while x < columns and row[x] == tone:
					x += 1
				if colors.has(tone):
					var u: int = columns - x if mirror else first
					draw_rect(Rect2(start + Vector2(u, y) * d, Vector2(x - first, 1) * d), colors[tone])

	func _text(value: String, start: Vector2, font_size: int, color: Color, space: float, centered: bool = false) -> void:
		var f: Font = get_theme_font("font")
		var offset: Vector2 = Vector2(0.0, roundf((f.get_ascent(font_size) - f.get_descent(font_size)) * 0.5))
		var align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT
		draw_string(f, start + offset + Vector2(1, 2), value, align, space, font_size, SHADOW)
		draw_string(f, start + offset, value, align, space, font_size, color)

	func _keycap(center: Vector2, lit: bool) -> void:
		var font_size: int = 16 if shortcut_label.length() > 2 else 18
		var tw: float = get_theme_font("font").get_string_size(shortcut_label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var w: float = maxf(30.0, ceilf((tw + 12.0) * 0.5) * 2.0)
		var p: Vector2 = (center - Vector2(w * 0.5, 13)).round()
		var border: Color = MINT if lit else Color("#7183a4")
		var surface: Color = Color("#205354") if lit else Color("#162238")
		if coach > 0.0:
			# Four stepped corners point at the actual key, including a live
			# shoulder-button glyph if the player picks up a controller.
			var gold := Color("#ffdf85", coach)
			border = border.lerp(Color("#fff3bd"), coach)
			surface = surface.lerp(Color("#81512b"), coach)
			for side in [-1, 1]:
				for edge in [-1, 1]:
					var tip := center + Vector2((w * 0.5 + 5) * side, 18 * edge)
					draw_rect(Rect2(tip - Vector2(4 * side, 0) - Vector2(5, 1), Vector2(10, 2)), gold)
					draw_rect(Rect2(tip - Vector2(0, 3 * edge) - Vector2(1, 3), Vector2(2, 6)), gold)
		draw_rect(Rect2(p + Vector2(2, 3), Vector2(w - 4, 26)), SHADOW)
		draw_rect(Rect2(p + Vector2(2, 0), Vector2(w - 4, 26)), border)
		draw_rect(Rect2(p + Vector2(0, 2), Vector2(w, 22)), border)
		draw_rect(Rect2(p + Vector2(2, 2), Vector2(w - 4, 22)), surface)
		draw_rect(Rect2(p + Vector2(4, 21), Vector2(w - 8, 2)), Color("#429994") if lit else Color("#394c66"))
		_text(shortcut_label, p + Vector2(0, 12), font_size, PAPER if lit or coach > 0 else INK, w, true)

	func _draw() -> void:
		var lit: bool = is_hovered() or button_pressed
		var y: float = roundf(size.y * 0.5) + (2.0 if button_pressed else 0.0)
		var ink: Color = MINT if lit else INK
		if action == "levels":
			var base: Vector2 = Vector2(18, y)
			_rows(action, base + Vector2(1, 2), 2, false, {"1": SHADOW})
			_rows(action, base, 2, false, {"1": PAPER if lit else MINT})
			_text(number, Vector2(43, y), 24, PAPER if lit else MINT, 42)
			_text(caption, Vector2(88, y), 24, MINT if lit else PAPER, size.x - 88)
		elif action in ["Q", "E"]:
			var left: bool = action == "Q"
			var x: float = size.x - 32.0 if left else 32.0
			var warmth := 1.0 if lit else coach
			_rows("orbit", Vector2(x, y + 2), 2, left, {"1": SHADOW, "b": SHADOW, "c": SHADOW})
			_rows("orbit", Vector2(x, y), 2, left, {
				"1": PAPER.lerp(Color("#ffdf85"), warmth), "a": MINT.lerp(Color("#fff5a7"), warmth),
				"b": Color("#2dbfae").lerp(Color("#ffba5a"), warmth), "c": Color("#4382a1").lerp(Color("#b36d40"), warmth)})
			_keycap(Vector2(x + (-54.0 if left else 54.0), y), lit)
		else:
			_rows(action, Vector2(18, y + 2), 2, false, {"1": SHADOW})
			_rows(action, Vector2(18, y), 2, false, {"1": ink})
			_keycap(Vector2(roundf((36.0 + size.x) * 0.5), y), lit)


var btn_levels: HudButton
var btn_undo: HudButton
var btn_hint: HudButton
var btn_menu: HudButton
var flank_left_btn: HudButton
var flank_right_btn: HudButton
var lbl_steps: Label
var lbl_banner: Label
var lbl_subtitle: Label
var pip_frame: PanelContainer
var pip_viewport: SubViewport
var pip_camera: Camera3D
var pip_board: BoardRenderer3D
var _notice_text: String = ""
var _notice_timer: float = 0.0
var _is_demo: bool = false
var demo_paused := false
var demo_input := ""
var _last_state: Dictionary = {}
var _last_level_idx: int = 0
var _last_turn: float = 0.0
var _teach_turn := false
var _coach_time := 0.0
var _coach_fade := 0.0
var _lesson_height := -1
var _lesson_landed := false
var _lesson_origin := Vector2.ZERO
const COUNT_TIME := 0.65
var _lesson_time := 0.0


func _ready() -> void:
	theme = UITheme.build_theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn_levels = _button("levels")
	btn_undo = _button("undo")
	btn_hint = _button("hint")
	btn_menu = _button("menu")
	flank_left_btn = _button("Q")
	flank_right_btn = _button("E")
	lbl_steps = _label(24, Color("#d2eee9"))
	lbl_steps.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_banner = _label(24, PAPER)
	lbl_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_subtitle = _label(18, Color("#b9cede"))
	_build_pip_viewport()
	GameData.language_changed.connect(_on_refresh_labels)
	InputGlyphs.device_changed.connect(_on_device_changed)
	resized.connect(_arrange)
	_arrange()


func _button(action: String) -> HudButton:
	var btn := HudButton.new(action)
	btn.name = "Hud" + action.capitalize()
	btn.pressed.connect(func() -> void: action_requested.emit(action))
	add_child(btn)
	return btn


func _label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	add_child(label)
	return label


func _box(control: Control, x: float, cy: float, w: float, h: float) -> void:
	control.position = Vector2(x, cy - h * 0.5).round()
	control.size = Vector2(w, h).round()


func _arrange() -> void:
	var right: float = size.x - EDGE + 6.0
	var menu_width: float = 120.0 if btn_menu.shortcut_label.length() > 4 else 90.0
	_box(btn_menu, right - menu_width, TOP, menu_width, 48)
	_box(btn_hint, btn_menu.position.x - 84, TOP, 78, 48)
	_box(btn_undo, btn_hint.position.x - 84, TOP, 78, 48)
	_box(lbl_steps, btn_undo.position.x - 182, TOP, 168, 48)
	var title_width: float = btn_levels.get_theme_font("font").get_string_size(btn_levels.caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	_box(btn_levels, EDGE - 8, TOP, minf(lbl_steps.position.x - EDGE, title_width + 108), 48)
	var mid: float = roundf(size.x * 0.5)
	var cy: float = size.y - clampf(size.y * 0.085, 56.0, 84.0)
	var reach: float = minf(0.337 * size.x, 346.0)
	_box(flank_left_btn, mid - reach - 80, cy, 112, 64)
	_box(flank_right_btn, mid + reach - 32, cy, 112, 64)
	var width: float = minf(size.x - 96.0, 956.0) if _is_demo else reach * 2.0 - 88.0
	if _lesson_height >= 0:
		# Keep the illustration and both lines centred as a group between Q and E.
		var text_width := 0.0
		for label: Label in [lbl_banner, lbl_subtitle]:
			var font := label.get_theme_font("font")
			var pixels := label.get_theme_font_size("font_size")
			text_width = maxf(text_width, ceilf(font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x))
		width = minf(width - 72.0, text_width + 6.0)
		_lesson_origin = Vector2(mid - width * 0.5 - 36, cy + 20).round()
		mid += 36.0
	_box(lbl_banner, mid - width * 0.5, cy - (15.0 if lbl_subtitle.visible else 0.0), width, 76)
	_box(lbl_subtitle, mid - width * 0.5, cy + 18, width, 32)
	queue_redraw()
	# Keep the outer map directly below the level name. A square board
	# can occupy the central screen-height-wide strip on narrow displays.
	var side_room := (size.x - size.y) * 0.5
	var margin := clampf(side_room - 212.0, 14.0, EDGE)
	var map_width := clampf(side_room - margin - 8.0, 126.0, 240.0)
	var map_height := map_width * 0.8
	_box(pip_frame, margin, TOP + 34.0 + map_height * 0.5, map_width, map_height)


func _build_pip_viewport() -> void:
	pip_frame = PanelContainer.new()
	pip_frame.add_theme_stylebox_override("panel", UITheme.make_panel_style("subtle", 5, 5))
	pip_frame.visible = false
	pip_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(pip_frame)
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pip_frame.add_child(svc)
	pip_viewport = SubViewport.new()
	pip_viewport.size = Vector2i(104, 86)
	pip_viewport.own_world_3d = true
	pip_viewport.transparent_bg = true
	pip_viewport.msaa_3d = Viewport.MSAA_DISABLED
	pip_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	pip_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	svc.add_child(pip_viewport)

	var pip_env: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#0c142c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#8fb0db")
	env.ambient_light_energy = 0.95
	pip_env.environment = env
	pip_viewport.add_child(pip_env)

	var pip_light: DirectionalLight3D = DirectionalLight3D.new()
	pip_light.rotation_degrees = Vector3(-52.0, 28.0, 0.0)
	pip_light.light_energy = 1.15
	pip_viewport.add_child(pip_light)

	pip_camera = Camera3D.new()
	pip_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	pip_viewport.add_child(pip_camera)
	pip_camera.look_at_from_position(Vector3(4.5, 11.5, 10.5), Vector3.ZERO, Vector3.UP)

	pip_board = BoardRenderer3D.new()
	pip_board.layer_index = 0
	pip_board.is_miniature = true
	pip_viewport.add_child(pip_board)


func setup_pip_level(state: Dictionary, island_idx: int) -> void:
	if (state["worlds"] as Array).size() > 1:
		pip_board.rebuild_for_level(state, island_idx)


func begin_level(level_idx: int, history: Array[Dictionary]) -> void:
	_teach_turn = level_idx == 2
	if _teach_turn:
		for prior: Dictionary in history:
			if prior.get("_command", "") in ["Q", "E"]:
				_teach_turn = false
				break
	_coach_time = 0.0
	_coach_fade = 0.0
	_set_coach(1.0 if _teach_turn else 0.0)


func _set_coach(strength: float) -> void:
	if is_equal_approx(flank_left_btn.coach, strength):
		return
	for btn: HudButton in [flank_left_btn, flank_right_btn]:
		btn.coach = strength
		btn.queue_redraw()


func update_hud(level_idx: int, state: Dictionary, turn_steps: float, is_demo: bool) -> void:
	_last_level_idx = level_idx
	_last_state = state
	_last_turn = turn_steps
	_is_demo = is_demo
	for control: Control in [btn_hint, btn_menu, flank_left_btn, flank_right_btn]:
		control.visible = not is_demo
	btn_levels.disabled = is_demo
	if state.is_empty():
		return
	if _teach_turn and not is_demo and level_idx == 2 and not is_zero_approx(turn_steps):
		_teach_turn = false
		_coach_fade = flank_left_btn.coach
		if GameData.prefs["reduced"]:
			_set_coach(0.0)
	if is_demo or level_idx != 2:
		_set_coach(0.0)
	var steps: int = int(state["steps"])
	btn_levels.number = "%02d" % (level_idx + 1)
	btn_levels.caption = GameData.level_name(level_idx)
	btn_undo.visible = steps > 0 and not is_demo
	lbl_steps.visible = btn_undo.visible
	lbl_steps.text = GameData.loc("%d 步" % steps, "%d move" % steps if steps == 1 else "%d moves" % steps)
	sync_pip(state, turn_steps)
	_refresh_buttons()
	_refresh_banner()


# Outer-island contacts still play here when the cat is inside a courtyard.
func sync_pip(state: Dictionary, turn_steps: float, anim_info: Dictionary = {}, anim_t: float = 1.0, reveal: float = 1.0) -> void:
	pip_frame.visible = int(state["layer"]) == 1 and reveal > 0.0
	pip_frame.scale = Vector2.ONE * maxf(0.001, reveal)
	if pip_frame.visible:
		var outer: Dictionary = state["worlds"][0]
		var yaw: float = -turn_steps * PI * 0.5 + CameraRig.BASE_AZIMUTH_OFFSET
		var w: float = float(outer["w"])
		var h: float = float(outer["h"])
		var wide: float = absf(cos(yaw)) * w + absf(sin(yaw)) * h
		var deep: float = absf(sin(yaw)) * w + absf(cos(yaw)) * h
		var peak: float = float((outer["z"] as Array).max())
		var target := Vector3(0.0, peak * 0.38 + 0.24, 0.0)
		pip_camera.size = maxf(wide * 0.81, deep * 0.86 + (peak + 1.2) * 0.67) + 0.72
		pip_camera.position = target + Vector3(sin(yaw) * 12.0, 19.9, cos(yaw) * 12.0)
		pip_camera.look_at(target, Vector3.UP)
		pip_board.sync_state(state, anim_info, anim_t, false)


func _bind_cap(btn: HudButton, key: String, help: String) -> void:
	btn.shortcut_label = InputGlyphs.glyph(key)
	btn.tooltip_text = "%s   %s" % [help, btn.shortcut_label]
	btn.queue_redraw()


func _refresh_buttons() -> void:
	_bind_cap(btn_levels, "levels", GameData.loc("选关", "Levels"))
	_bind_cap(btn_undo, "undo", GameData.loc("撤销", "Undo"))
	_bind_cap(btn_hint, "hint", GameData.loc("提示", "Hint"))
	_bind_cap(btn_menu, "menu", GameData.loc("暂停", "Pause"))
	_bind_cap(flank_left_btn, "turn_l", GameData.loc("向左转", "Turn left"))
	_bind_cap(flank_right_btn, "turn_r", GameData.loc("向右转", "Turn right"))


func show_notice(msg: String, duration: float = 2.6) -> void:
	_notice_text = msg
	_notice_timer = duration
	_refresh_banner()


func clear_notice() -> void:
	_notice_text = ""
	_notice_timer = 0.0
	_refresh_banner()


func _refresh_banner() -> void:
	var opening: bool = int(_last_state.get("steps", 0)) == 0 and not _is_demo and _notice_text.is_empty()
	var cue: String = ""
	var old_height := _lesson_height
	_lesson_height = -1
	_lesson_landed = false
	if _is_demo:
		var play := GameData.loc("继续", "Play") if demo_paused else GameData.loc("暂停", "Pause")
		var keys := [InputGlyphs.glyph("confirm"), InputGlyphs.glyph("reset"), InputGlyphs.glyph("menu")] if InputGlyphs.using_gamepad else [GameData.loc("空格", "Space"), "R", "Esc"]
		var step := int(_last_state.get("steps", 0))
		var total := String(GameData.get_level(_last_level_idx).solution).length()
		cue = GameData.loc("演示  %d / %d  %s   ·   %s %s   ·   %s 重播   ·   %s 返回", "Replay  %d / %d  %s   ·   %s %s   ·   %s Restart   ·   %s Exit") % [step, total, demo_input, keys[0], play, keys[1], keys[2]]
	elif not _notice_text.is_empty():
		cue = _notice_text
	elif not _last_state.is_empty() and GameData.get_level(_last_level_idx).get("teach_shadow", false) and PuzzleEngine.remaining(_last_state) > 0:
		cue = _shadow_lesson()
		if _lesson_height != old_height:
			reveal_shadow_lesson()
	elif _teach_turn or (opening and bool(GameData.get_level(_last_level_idx).get("teach", false))):
		cue = GameData.level_cue(_last_level_idx)
	elif _last_level_idx == 26 and int(_last_state.get("steps", 0)) == 1:
		var room: Dictionary = _last_state.worlds[0]
		if int(room.echo) >= 0 and int(room.pending) >= 0:
			if PuzzleEngine.echo_step(room) == int(room.echo):
				cue = GameData.loc("前面没路，水滴会停一拍", "No path ahead. The drop will skip a beat.")
			else:
				var dir := PuzzleEngine.as_screen(_last_state, int(room.pending))
				var word: String = {"U": GameData.loc("上", "up"), "R": GameData.loc("右", "right"),
					"D": GameData.loc("下", "down"), "L": GameData.loc("左", "left")}[dir]
				cue = GameData.loc("再走一步，水滴就会向%s走", "Move again. The drop will go %s.") % word
	lbl_banner.text = cue
	lbl_banner.visible = not cue.is_empty()
	var color: Color = MINT if not _notice_text.is_empty() and not _is_demo else PAPER
	lbl_banner.add_theme_color_override("font_color", color)
	lbl_banner.add_theme_font_size_override("font_size", 18 if cue.length() > (80 if GameData.is_en() else 44) else 24)
	lbl_subtitle.visible = _lesson_height >= 0 or (opening and _last_level_idx == 0 and int(_last_state.get("view", 0)) == 0)
	if lbl_subtitle.visible and _last_level_idx == 0:
		lbl_subtitle.text = GameData.loc("按 D、→ 或点击水晶", "Press D or →, or click the crystal")
		if InputGlyphs.using_gamepad:
			lbl_subtitle.text = GameData.loc("向右推左摇杆，或按十字键 →", "Tilt the left stick right or press D-Pad Right")
	_arrange()


# Use the same resolved projection as the board, including a missed landing.
func _shadow_lesson() -> String:
	var room: Dictionary = _last_state.worlds[0]
	var crystal := int(room.b)
	_lesson_height = int(room.z[crystal])
	for path in PuzzleEngine.projections(_last_state):
		if int(path.i) == crystal:
			_lesson_landed = true
			break
	var h := _lesson_height
	if h == 0:
		lbl_subtitle.text = GameData.loc("水晶仍能直接碰到火块灭火", "Touch a flame with the crystal to put it out.")
		return GameData.loc("水晶落地，水影消失", "On the ground · No water shadow")
	if not _lesson_landed:
		lbl_subtitle.text = GameData.loc("那里没有平地，接不住水影", "The shadow needs level ground to land on.")
		return GameData.loc("台高 %d 层，第 %d 格落空" % [h, h], "Height %d  ·  No landing on tile %d" % [h, h])
	if _last_level_idx == 3 and h == 1:
		lbl_subtitle.text = GameData.loc("矮了一层，水影也近了一格", "One level lower, one tile closer.")
	else:
		lbl_subtitle.text = GameData.level_cue(_last_level_idx)
	return GameData.loc("台高 %d 层，水影落在第 %d 格" % [h, h],
		"Height %d  ·  Reach %d %s" % [h, h, "tile" if h == 1 else "tiles"])


func reveal_shadow_lesson() -> void:
	if _lesson_landed:
		_lesson_time = COUNT_TIME if GameData.prefs.reduced else 0.0
		queue_redraw()


func _draw() -> void:
	if _lesson_height >= 0:
		_draw_shadow_lesson()


# Pixel side view. Each stone under the crystal adds one tile along the floor.
# The only bright pool is on the last tile. A gap never lights up.
func _draw_shadow_lesson() -> void:
	var foot := _lesson_origin + Vector2((2 - _lesson_height) * 9, 0)
	var light := 1.0 if GameData.prefs.reduced else clampf(_lesson_time / COUNT_TIME, 0.0, 1.0)
	for i in range(_lesson_height + 1):
		var base := foot + Vector2(i * 18, 0)
		var end := i == _lesson_height and i > 0
		if end and not _lesson_landed:
			for x in [0, 6, 12]:
				draw_rect(Rect2(base + Vector2(x, 0), Vector2(4, 2)), Color("#758ca5"))
			continue
		var lit := _lesson_landed and i > 0 and light * _lesson_height >= i - 0.5
		draw_rect(Rect2(base, Vector2(16, 6)), Color("#1c807f") if end else Color("#32445e"))
		draw_rect(Rect2(base, Vector2(16, 2)), MINT if end or (lit and light < 1.0) else Color("#88a6bf"))
		if end:
			draw_rect(Rect2(base + Vector2(2, -2), Vector2(12, 2)), MINT)
			draw_rect(Rect2(base + Vector2(5, -4), Vector2(6, 2)), PAPER if lit else MINT)
	for i in _lesson_height:
		var stone := foot - Vector2(0, (i + 1) * 18)
		draw_rect(Rect2(stone, Vector2(16, 16)), Color("#455f80"))
		draw_rect(Rect2(stone, Vector2(14, 14)), Color("#7498b4"))
		var counting := _lesson_landed and light < 1.0 and int(light * _lesson_height) == i
		draw_rect(Rect2(stone, Vector2(16, 2)), MINT if counting else Color("#c2dfef"))
	var top := foot - Vector2(0, (_lesson_height + 1) * 18)
	draw_rect(Rect2(top + Vector2(0, 2), Vector2(16, 14)), Color("#0a899b"))
	draw_rect(Rect2(top + Vector2(0, 2), Vector2(14, 12)), Color("#19d4ce"))
	draw_rect(Rect2(top + Vector2(2, 0), Vector2(12, 2)), MINT)
	draw_rect(Rect2(top + Vector2(6, 4), Vector2(2, 8)), PAPER)
	draw_rect(Rect2(top + Vector2(4, 8), Vector2(6, 4)), PAPER)
	draw_rect(Rect2(top + Vector2(8, 6), Vector2(2, 2)), PAPER)


func _on_refresh_labels(_lang: String) -> void:
	_notice_text = ""
	update_hud(_last_level_idx, _last_state, _last_turn, _is_demo)


func _on_device_changed(_is_gp: bool, _style: String) -> void:
	_refresh_buttons()
	_refresh_banner()


func _process(delta: float) -> void:
	if _lesson_landed and _lesson_time < COUNT_TIME and is_visible_in_tree():
		var rate := _lesson_height * 2.0 / COUNT_TIME
		var count := int(_lesson_time * rate)
		_lesson_time = COUNT_TIME if GameData.prefs.reduced else _lesson_time + delta
		if count != int(_lesson_time * rate):
			queue_redraw()
	if _last_level_idx == 2 and not _is_demo and is_visible_in_tree():
		if _teach_turn:
			_coach_time = fposmod(_coach_time + delta, 1.9)
			_set_coach(1.0 if GameData.prefs["reduced"] else 0.72 + 0.28 * cos(TAU * _coach_time / 1.9))
		elif _coach_fade > 0.0:
			_coach_fade = move_toward(_coach_fade, 0.0, 1.0 if GameData.prefs["reduced"] else delta / 0.28)
			_set_coach(_coach_fade)
	if _notice_timer > 0.0:
		_notice_timer -= delta
		if _notice_timer <= 0.0:
			clear_notice()
