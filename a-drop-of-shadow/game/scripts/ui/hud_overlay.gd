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
const ARROWS := ["↑", "→", "↓", "←"]

# Two-pixel stamps at the reference canvas size.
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
	"turn": [
		"................111......",
		".................111.....",
		"..................111....",
		"......1111111111111111...",
		"....1111111111111111111..",
		"...111............111....",
		"..11.............111.....",
		".111.............11......",
		".11......................",
		"11.....................bb",
		"11.....................bb",
		"11.....................bb",
		".11...................bb.",
		".111.................bbb.",
		"..111...............bbb..",
		"....111...........bbb....",
		"......111bbbbbbbbbb......",
		".........bbbbbbb........."
	],
	"board": [
		"......aa......",
		"....aaaaaa....",
		"..b..aaaa..b..",
		"bbbbb.aa.bbbbb",
		"bbbbbb..bbbbbb",
		"ccbbb.aa.bbbcc",
		"..c..aaaa..c..",
		"....aaaaaa....",
		".....caac.....",
		"......cc......"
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

	# Pulse only the existing shortcuts. Keep the cap and hit area centred
	# so the prompt can disappear without moving either control.
	func _lesson_key(center: Vector2, lit: bool) -> void:
		var glow := 1.0 if lit else coach
		var w := 38 + 2 * roundi(6 * glow)
		var h := w - 4
		var p := center.round() - Vector2(w, h) * 0.5
		var px := (20 if shortcut_label.length() > 1 else 24) + 2 * roundi(4 * glow)
		var rim := Color("#75cfc6").lerp(Color("#fff1ae"), glow)
		var face := Color("#132943").lerp(Color("#23515b"), glow)
		draw_rect(Rect2(p + Vector2(2, 3), Vector2(w - 4, h)), SHADOW)
		draw_rect(Rect2(p + Vector2(2, 0), Vector2(w - 4, h)), rim)
		draw_rect(Rect2(p + Vector2(0, 2), Vector2(w, h - 4)), rim)
		draw_rect(Rect2(p + Vector2(2, 2), Vector2(w - 4, h - 4)), face)
		draw_rect(Rect2(p + Vector2(4, h - 5), Vector2(w - 8, 2)), rim.darkened(0.4))
		_text(shortcut_label, Vector2(p.x, center.y - 1), px, PAPER.lerp(rim, glow), w, true)

	func _keycap(center: Vector2, lit: bool) -> void:
		if coach > 0.0:
			_lesson_key(center, lit)
			return
		var font_size: int = 16 if shortcut_label.length() > 2 else 18
		var tw: float = get_theme_font("font").get_string_size(shortcut_label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var w: float = maxf(30.0, ceilf((tw + 12.0) * 0.5) * 2.0)
		var p: Vector2 = (center - Vector2(w * 0.5, 13)).round()
		var border: Color = MINT if lit else Color("#7183a4")
		var surface: Color = Color("#205354") if lit else Color("#162238")
		draw_rect(Rect2(p + Vector2(2, 3), Vector2(w - 4, 26)), SHADOW)
		draw_rect(Rect2(p + Vector2(2, 0), Vector2(w - 4, 26)), border)
		draw_rect(Rect2(p + Vector2(0, 2), Vector2(w, 22)), border)
		draw_rect(Rect2(p + Vector2(2, 2), Vector2(w - 4, 22)), surface)
		draw_rect(Rect2(p + Vector2(4, 21), Vector2(w - 8, 2)), Color("#429994") if lit else Color("#394c66"))
		_text(shortcut_label, p + Vector2(0, 12), font_size, PAPER if lit else INK, w, true)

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
			if InputGlyphs.using_touch:
				x = size.x * 0.5
			var warmth := 1.0 if lit else (coach if InputGlyphs.using_touch else 0.0)
			var arc := {"1": PAPER.lerp(Color("#ffdf85"), warmth), "b": Color("#4382a1").lerp(Color("#b36d40"), warmth)}
			var tiles := {"a": MINT.lerp(Color("#fff5a7"), warmth), "b": Color("#2dbfae").lerp(Color("#ffba5a"), warmth), "c": Color("#29587b")}
			var shade := {"1": SHADOW, "a": SHADOW, "b": SHADOW, "c": SHADOW}
			var scale_px := 3 if coach > 0.0 and InputGlyphs.using_touch else 2
			for shadow: bool in [true, false]:
				var center := Vector2(x, y + 2 if shadow else y)
				_rows("turn", center, scale_px, left, shade if shadow else arc)
				_rows("board", center + Vector2(0, roundf(1.5 * scale_px)), scale_px, false, shade if shadow else tiles)
			if InputGlyphs.using_touch:
				return
			_keycap(Vector2(x + (-54.0 if left else 54.0), y), lit)
		else:
			if InputGlyphs.using_touch:
				_rows(action, Vector2(size.x * 0.5, y + 3), 3, false, {"1": SHADOW})
				_rows(action, Vector2(size.x * 0.5, y), 3, false, {"1": ink})
				return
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
var camera_offset: int = 0
var current_cast := Vector2.DOWN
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
var _lesson_height := -1
var _lesson_reach := -1
var _lesson_landed := false
var _lesson_tile := -1
var _opening_fires: Array = []
var lesson_camera: Camera3D
var lesson_board: BoardRenderer3D
var _cue_anchor := Vector2.INF
var _cue_transform := Transform3D.IDENTITY
var _cue_unit := 0.0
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
	lbl_banner.add_theme_color_override("font_outline_color", Color("#091931"))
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


func over_control(point: Vector2) -> bool:
	for button: Control in [btn_levels, btn_undo, btn_hint, btn_menu, flank_left_btn, flank_right_btn, pip_frame]:
		if button.is_visible_in_tree() and button.get_global_rect().has_point(point):
			return true
	return false


func _fit_caption(label: Label, available: float, preferred: int, minimum: int) -> float:
	# Shape the actual translated line, including fallback fonts and input glyphs.
	var font := label.get_theme_font("font")
	var pixels := preferred
	var width := ceilf(font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x)
	while width > available and pixels > minimum:
		pixels -= 2
		width = ceilf(font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x)
	if label.get_theme_font_size("font_size") != pixels:
		label.add_theme_font_size_override("font_size", pixels)
	return width


func _arrange() -> void:
	var cutout := InputGlyphs.safe_insets(size)
	var right: float = size.x - EDGE + 6.0 - cutout.z
	var top := TOP + cutout.y
	var hit := 76.0 if InputGlyphs.using_touch else 48.0
	var menu_width: float = 120.0 if btn_menu.shortcut_label.length() > 4 else 90.0
	_box(btn_menu, right - menu_width, top, menu_width, hit)
	_box(btn_hint, btn_menu.position.x - 84, top, 78, hit)
	_box(btn_undo, btn_hint.position.x - 84, top, 78, hit)
	_box(lbl_steps, btn_undo.position.x - 182, top, 168, hit)
	var title_width: float = btn_levels.get_theme_font("font").get_string_size(btn_levels.caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	_box(btn_levels, EDGE - 8 + cutout.x, top, minf(lbl_steps.position.x - EDGE - cutout.x, title_width + 108), hit)
	var mid: float = roundf(size.x * 0.5)
	var cy: float = size.y - cutout.w - clampf(size.y * 0.085, 56.0, 84.0)
	var reach: float = minf(0.337 * size.x, 346.0)
	_box(flank_left_btn, mid - reach - 80, cy, 112, maxf(64, hit))
	_box(flank_right_btn, mid + reach - 32, cy, 112, maxf(64, hit))
	var width: float = minf(size.x - 96.0, 956.0) if _is_demo else reach * 2.0 - 88.0
	if _lesson_height >= 0:
		width -= 72.0
	var beside_crystal := _lesson_height >= 0 and lbl_subtitle.visible and is_instance_valid(lesson_board) \
			and is_instance_valid(lesson_board._water_node) and is_instance_valid(lesson_camera)
	var stacked := lbl_subtitle.visible and not beside_crystal
	var available := (width - 6.0) * (1.0 if _lesson_height >= 0 or stacked else 1.75)
	var text_width := _fit_caption(lbl_banner, available, 28 if _lesson_height >= 0 else 24, 18)
	lbl_banner.add_theme_constant_override("outline_size", 2 if _lesson_height >= 0 else 0)
	var hint_width := _fit_caption(lbl_subtitle, width - 6.0, 20 if beside_crystal else 18, 14) + 6.0 if lbl_subtitle.visible else 0.0
	if stacked:
		text_width = maxf(text_width, hint_width - 6.0)
	if _lesson_height >= 0:
		# Centre only the height diagram and measurement between the turn keys.
		width = minf(width, text_width + 6.0)
		_lesson_origin = Vector2(mid - width * 0.5 - 36, cy + 20).round()
		mid += 36.0
	var banner_y := cy - (15.0 if stacked else 0.0)
	_box(lbl_banner, mid - width * 0.5, banner_y, width, 76)
	lbl_subtitle.add_theme_constant_override("outline_size", 2 if beside_crystal else 0)
	lbl_subtitle.add_theme_color_override("font_outline_color", Color("#091931"))
	_box(lbl_subtitle, mid - hint_width * 0.5, cy + 18, hint_width, 32)
	_cue_anchor = Vector2.INF
	if beside_crystal:
		_place_crystal_hint()
	queue_redraw()
	# Keep the outer map directly below the level name. A square board
	# can occupy the central screen-height-wide strip on narrow displays.
	var side_room := (size.x - size.y) * 0.5
	var margin := maxf(cutout.x + 8.0, clampf(side_room - 212.0, 14.0, EDGE))
	var map_width := clampf(side_room - margin - 8.0, 126.0, 240.0)
	var map_height := map_width * 0.8
	_box(pip_frame, margin, top + hit * 0.5 + 10.0 + map_height * 0.5, map_width, map_height)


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
	# The fire-pushing tip is relevant until the player changes the cluster.
	# Comparing the board also handles a restored game and a full undo.
	_opening_fires = PuzzleEngine.initial(GameData.get_level(level_idx)).worlds[0].c if level_idx == 1 else []
	_teach_turn = level_idx == 2
	if _teach_turn:
		for prior: Dictionary in history:
			if prior.get("_command", "") in ["Q", "E"]:
				_teach_turn = false
				break
	_coach_time = 0.0
	_set_coach(1.0 if _teach_turn else 0.0)


func _set_coach(strength: float) -> void:
	if is_equal_approx(flank_left_btn.coach, strength):
		return
	for btn: HudButton in [flank_left_btn, flank_right_btn]:
		btn.coach = strength
		btn.queue_redraw()
	queue_redraw()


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
	if is_demo or not _teach_turn or level_idx != 2:
		_set_coach(0.0)
	elif flank_left_btn.coach == 0.0:
		_set_coach(1.0)
	var steps: int = int(state["steps"])
	btn_levels.number = "%02d" % (level_idx + 1)
	btn_levels.caption = GameData.level_name(level_idx)
	btn_undo.visible = steps > 0 and not is_demo
	lbl_steps.visible = btn_undo.visible
	lbl_steps.text = GameData.loc("%d 步", "%d move" if steps == 1 else "%d moves") % steps
	sync_pip(state, turn_steps)
	_refresh_buttons()
	_refresh_banner()


# Outer-island contacts still play here when the cat is inside a courtyard.
func sync_pip(state: Dictionary, turn_steps: float, anim_info: Dictionary = {}, anim_t: float = 1.0, reveal: float = 1.0) -> void:
	pip_frame.visible = int(state["layer"]) == 1 and reveal > 0.0
	pip_frame.scale = Vector2.ONE * maxf(0.001, reveal)
	if pip_frame.visible:
		var outer: Dictionary = state["worlds"][0]
		var board_turn := camera_offset + turn_steps
		var yaw: float = -board_turn * PI * 0.5 + CameraRig.BASE_AZIMUTH_OFFSET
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
	btn.tooltip_text = "" if InputGlyphs.using_touch else "%s   %s" % [help, btn.shortcut_label]
	btn.queue_redraw()


func _refresh_buttons() -> void:
	_bind_cap(btn_levels, "levels", GameData.loc("选关", "Levels"))
	_bind_cap(btn_undo, "undo", GameData.loc("撤销", "Undo"))
	_bind_cap(btn_hint, "hint", GameData.loc("提示", "Hint"))
	_bind_cap(btn_menu, "menu", GameData.loc("暂停", "Pause"))
	_bind_turn(flank_left_btn, "turn_l", -1)
	_bind_turn(flank_right_btn, "turn_r", 1)


func _bind_turn(btn: HudButton, key: String, spin: int) -> void:
	var direction := GameData.loc("向左转", "Turn left") if spin < 0 else GameData.loc("向右转", "Turn right")
	_bind_cap(btn, key, GameData.loc("旋转棋盘", "Rotate board") + "  ·  " + direction + " 90°")
	if InputGlyphs.using_touch:
		return
	if InputGlyphs.using_gamepad:
		btn.tooltip_text += GameData.loc("\n右摇杆 转动视角   ·   R3 回正", "\nRight stick  Rotate view   ·   R3  Recenter")
	else:
		btn.tooltip_text += GameData.loc("\nShift + Q/E 转动视角   ·   C 回正", "\nShift + Q/E  Rotate view   ·   C  Recenter")


func show_notice(msg: String, duration: float = 2.6) -> void:
	_notice_text = msg
	_notice_timer = duration
	_refresh_banner()


func clear_notice() -> void:
	_notice_text = ""
	_notice_timer = 0.0
	_refresh_banner()


func _refresh_banner() -> void:
	var opening: bool = not _last_state.is_empty() and int(_last_state.get("steps", 0)) == 0 and not _is_demo and _notice_text.is_empty()
	var cue: String = ""
	var old_height := _lesson_height
	var old_reach := _lesson_reach
	_lesson_reach = -1
	_lesson_height = -1
	_lesson_landed = false
	_lesson_tile = -1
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
		if _lesson_height != old_height or _lesson_reach != old_reach:
			reveal_shadow_lesson()
	elif GameData.get_level(_last_level_idx).has("moon") and _last_level_idx == 90 and not _last_state.is_empty():
		if int(_last_state.view) % 2 == 0:
			cue = GameData.loc("月冰亮时会滑，转动棋盘让它变暗", "Bright moon ice is slippery. Turn the board to dim it.")
		else:
			cue = GameData.loc("月冰暗了，方块能在月牙上停住", "Dark moon ice stops blocks on the crescent.")
	elif _teach_turn or (opening and bool(GameData.get_level(_last_level_idx).get("teach", false))):
		cue = GameData.level_cue(_last_level_idx)
	elif GameData.get_level(_last_level_idx).get("legacy_id") == 42 and int(_last_state.get("steps", 0)) == 1:
		var room: Dictionary = _last_state.worlds[0]
		if int(room.echo) >= 0 and int(room.pending) >= 0:
			if PuzzleEngine.echo_step(room) == int(room.echo):
				cue = GameData.loc("前面没路，水滴会停一拍", "No path ahead. The drop will skip a beat.")
			else:
				var word := _direction_word(_screen_direction(int(room.pending)))
				cue = GameData.loc("再走一步，水滴就会向%s走", "Move again. The drop will go %s.") % word
	if _turn_prompt():
		lbl_subtitle.text = GameData.loc("点任一箭头旋转棋盘", "Tap either arrow to rotate the board") if InputGlyphs.using_touch else (
				GameData.loc("按 %s 或 %s 旋转棋盘", "Press %s or %s to rotate the board") % [InputGlyphs.glyph("turn_l"), InputGlyphs.glyph("turn_r")])
	var hint_color := Color("#bdfff1") if _lesson_height >= 0 else Color("#b9cede")
	lbl_subtitle.add_theme_color_override("font_color", Color("#ffdf89") if _turn_prompt() else hint_color)
	lbl_banner.text = cue
	lbl_banner.visible = not cue.is_empty()
	var color: Color = MINT if not _notice_text.is_empty() and not _is_demo else PAPER
	lbl_banner.add_theme_color_override("font_color", color)
	lbl_subtitle.visible = (_lesson_height >= 0 and not lbl_subtitle.text.is_empty()) or (opening and _last_level_idx == 0 and int(_last_state.get("view", 0)) == 0)
	if lbl_subtitle.visible and _last_level_idx == 0:
		var push := _screen_direction(1)
		if InputGlyphs.using_touch:
			lbl_subtitle.text = GameData.touch_label("swipe") + "  " + ARROWS[push]
		elif InputGlyphs.using_gamepad:
			var word := _direction_word(push)
			lbl_subtitle.text = GameData.loc("向%s推左摇杆，或按十字键 %s",
				"Tilt the left stick %s or press D-Pad %s") % [word, word.capitalize() if GameData.is_en() else ARROWS[push]]
		else:
			lbl_subtitle.text = GameData.loc("按 %s、%s 或点击水晶", "Press %s or %s, or click the crystal") % ["WDSA"[push], ARROWS[push]]
	_arrange()


func _screen_direction(world_dir: int) -> int:
	var key := PuzzleEngine.as_screen(_last_state, world_dir, true, camera_offset)
	return PuzzleEngine.DIRS.find(key)


func _direction_word(dir: int) -> String:
	return GameData.loc(["上", "右", "下", "左"][dir], ["up", "right", "down", "left"][dir])


# Use the same resolved projection as the board, including a missed landing.
func _shadow_lesson() -> String:
	var room: Dictionary = _last_state.worlds[0]
	var crystal := int(room.b)
	_lesson_height = int(room.z[crystal])
	_lesson_reach = _lesson_height
	for path in PuzzleEngine.projections(_last_state):
		if int(path.i) == crystal:
			_lesson_landed = true
			_lesson_tile = int(path.j)
			_lesson_reach = int(path.span)
			break
	var h := _lesson_height
	if h == 0:
		lbl_subtitle.text = GameData.loc("水晶仍能直接碰到火块灭火", "Touch a flame with the crystal to put it out.")
		return GameData.loc("水晶落地，水影收回脚下", "Ground level · Shadow under the crystal")
	if not _lesson_landed:
		lbl_subtitle.text = GameData.loc("换个方向，找能接住水影的台面", "Turn the board to find a surface for the shadow.")
		return GameData.loc("台高 %d 层，第 %d 格落空", "Height %d  ·  No landing on tile %d") % [h, h]
	if _lesson_reach < h:
		lbl_subtitle.text = GameData.loc("近处的台阶低一层，接住了水影", "The step catches the shadow one level down.")
	elif (_last_level_idx == 1 and room.c != _opening_fires) or (_last_level_idx == 2 and not _teach_turn):
		lbl_subtitle.text = ""
	elif _last_level_idx == 3 and h == 1:
		lbl_subtitle.text = GameData.loc("矮了一层，水影也近了一格", "One level lower, one tile closer.")
	else:
		lbl_subtitle.text = GameData.level_cue(_last_level_idx)
	return GameData.loc("台高 %d 层，水影落在第 %d 格",
		"Height %d  ·  Reach %d tile" if _lesson_reach == 1 else "Height %d  ·  Reach %d tiles") % [h, _lesson_reach]


func reveal_shadow_lesson() -> void:
	if _lesson_landed:
		_lesson_time = COUNT_TIME if GameData.prefs.reduced else 0.0
		queue_redraw()


func _place_crystal_hint() -> void:
	if not is_instance_valid(lesson_camera) or not is_instance_valid(lesson_board._water_node):
		return
	# The camera renders into a reduced-resolution viewport. Keep the text
	# on the full-resolution canvas, anchored to the animated crystal.
	var scale_to_hud := size / lesson_camera.get_viewport().get_visible_rect().size
	var crystal := lesson_board._water_node.global_position + Vector3.UP * 0.5
	var anchor := (lesson_camera.unproject_position(crystal) * scale_to_hud).round()
	var unit := size.y / lesson_camera.size
	var pose := lesson_camera.global_transform.affine_inverse() * lesson_board.global_transform
	if _cue_anchor == anchor and _cue_transform.is_equal_approx(pose) and is_equal_approx(_cue_unit, unit):
		return
	_cue_anchor = anchor
	_cue_transform = pose
	_cue_unit = unit
	var room: Dictionary = _last_state.worlds[0]
	var avoid: Array[Rect2] = []
	for cell in room.c.size():
		if room.c[cell] <= 0 and cell != room.p and cell != _lesson_tile:
			continue
		var height := 0.0 if cell == _lesson_tile else 0.5
		var world := lesson_board.to_global(lesson_board.cell_to_local(room, cell)) + Vector3.UP * height
		var center := lesson_camera.unproject_position(world) * scale_to_hud
		var radius := Vector2(0.65, 0.58 if height == 0.0 else 0.86) * unit
		avoid.append(Rect2(center - radius, radius * 2.0).grow(6))
	# First try the space directly over the crystal. When the camera faces
	# a row of flames, slide the text towards the nearest clear margin.
	var inset := InputGlyphs.safe_insets(size)
	var top := btn_levels.get_rect().end.y + 18.0
	var area := Rect2(18.0 + inset.x, top, size.x - 36.0 - inset.x - inset.z,
			lbl_banner.position.y - top - 6.0)
	var half := lbl_subtitle.size * 0.5
	var gap := unit * 0.84 + half.y + 10.0
	var best := INF
	var target := anchor - Vector2(0, gap)
	for dy in [-gap, -gap - unit, gap, gap + unit, 0.0, area.position.y - anchor.y, area.end.y - anchor.y]:
		var y := clampf(anchor.y + dy, area.position.y + half.y, area.end.y - half.y)
		var choices: Array[float] = [anchor.x]
		for rect in avoid:
			if y + half.y > rect.position.y and y - half.y < rect.end.y:
				choices.append(rect.position.x - half.x - 1.0)
				choices.append(rect.end.x + half.x + 1.0)
		if absf(y - anchor.y) < gap - 1.0:
			choices.append(anchor.x + half.x + unit * 0.78)
			choices.append(anchor.x - half.x - unit * 0.78)
		for x in choices:
			var center := Vector2(clampf(x, area.position.x + half.x, area.end.x - half.x), y)
			if absf(center.y - anchor.y) < gap - 1.0 and absf(center.x - anchor.x) < half.x + unit * 0.74:
				continue
			var cost := center.distance_squared_to(target)
			if cost >= best:
				continue
			var box := Rect2((center - half).round(), lbl_subtitle.size)
			var clear := true
			for rect in avoid:
				if box.intersects(rect):
					clear = false
					break
			if clear:
				best = cost
				lbl_subtitle.position = box.position
				if best < 1.0:
					return
	if not is_finite(best):
		# On very narrow screens the board can span the whole safe area.
		lbl_subtitle.position = Vector2(clampf(anchor.x - half.x, area.position.x, area.end.x - half.x * 2.0), top).round()


func sync_light(camera: Camera3D) -> void:
	if _lesson_height >= 0 and lbl_subtitle.is_visible_in_tree() and is_instance_valid(lesson_board):
		_place_crystal_hint()
	# The moon is fixed in world space, even while the playfield turns.
	var basis := camera.global_basis
	var axis := Vector2(basis.x.z, -basis.y.z).normalized()
	if current_cast.is_equal_approx(axis):
		return
	current_cast = axis
	queue_redraw()


# No button frame or surrounding compass. A warm crescent marks the source
# and a blue, stepped arrow points down the same grid line as a water shadow.
func _draw_moon() -> void:
	var origin := Vector2(roundf(size.x * 0.5), btn_levels.get_rect().get_center().y)
	var length := 34.0
	const START := [4, 2, 1, 1, 0, 0, 0, 0, 1, 1, 2, 4]
	const END := [7, 5, 4, 4, 4, 4, 5, 7, 12, 11, 10, 8]
	for shade: bool in [true, false]:
		var at := origin + (Vector2(0, 2) if shade else Vector2.ZERO)
		for row in START.size():
			var p := at + Vector2(START[row] * 2 - 12, row * 2 - 12)
			var gold := Color("#fff2ae") if row < 9 else Color("#ffca71")
			draw_rect(Rect2(p, Vector2((END[row] - START[row]) * 2, 2)), SHADOW if shade else gold)
		var spark := SHADOW if shade else PAPER
		draw_rect(Rect2(at + Vector2(4, -10), Vector2(2, 10)), spark)
		draw_rect(Rect2(at + Vector2(1, -6), Vector2(8, 2)), spark)
		var head := SHADOW if shade else MINT
		for step in range(14, int(length) + 1, 2):
			var p := at + (current_cast * step).snapped(Vector2(2, 2))
			var ink := head if shade else Color("#328bc6").lerp(head, (step - 14.0) / (length - 14.0))
			draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), ink)
		for side: int in [-1, 1]:
			for k in 5:
				var tip := current_cast * (length - 2 * k) + current_cast.orthogonal() * (side * 2 * k)
				var p := at + tip.snapped(Vector2(2, 2))
				draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), head)


func _turn_prompt() -> bool:
	# Preserve the explanation for a step or a miss while Q and E pulse.
	return _teach_turn and not _is_demo and _last_level_idx == 2 and _lesson_landed and _lesson_reach == _lesson_height


func _draw() -> void:
	if not _last_state.is_empty():
		_draw_moon()
	if _lesson_height >= 0:
		_draw_shadow_lesson()


# Draw the receiving surface at its real height. Only the difference
# between it and the crystal contributes to the reach.
func _draw_shadow_lesson() -> void:
	var foot := _lesson_origin + Vector2((2 - _lesson_reach) * 9, 0)
	var light := 1.0 if GameData.prefs.reduced else clampf(_lesson_time / COUNT_TIME, 0.0, 1.0)
	var rise := _lesson_height - _lesson_reach
	for i in range(_lesson_reach + 1):
		var base := foot + Vector2(i * 18, 0)
		var end := i == _lesson_reach and i > 0
		if end and rise > 0:
			for row in rise:
				base.y -= 18
				draw_rect(Rect2(base + Vector2(0, 6), Vector2(16, 16)), Color("#455f80"))
				draw_rect(Rect2(base + Vector2(0, 6), Vector2(14, 14)), Color("#7498b4"))
		if end and not _lesson_landed:
			for x in [0, 6, 12]:
				draw_rect(Rect2(base + Vector2(x, 0), Vector2(4, 2)), Color("#758ca5"))
			continue
		var lit := _lesson_landed and i > 0 and light * _lesson_reach >= i - 0.5
		draw_rect(Rect2(base, Vector2(16, 6)), Color("#1c807f") if end else Color("#32445e"))
		draw_rect(Rect2(base, Vector2(16, 2)), MINT if end or (lit and light < 1.0) else Color("#88a6bf"))
		if end:
			draw_rect(Rect2(base + Vector2(2, -2), Vector2(12, 2)), MINT)
			draw_rect(Rect2(base + Vector2(5, -4), Vector2(6, 2)), PAPER if lit else MINT)
	for i in _lesson_height:
		var stone := foot - Vector2(0, (i + 1) * 18)
		draw_rect(Rect2(stone, Vector2(16, 16)), Color("#455f80"))
		draw_rect(Rect2(stone, Vector2(14, 14)), Color("#7498b4"))
		var counting := _lesson_landed and light < 1.0 and rise + int(light * _lesson_reach) == i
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
	if _teach_turn and not _is_demo and is_visible_in_tree():
		if GameData.prefs.reduced:
			_set_coach(1.0)
		else:
			_coach_time = fposmod(_coach_time + delta, 1.6)
			_set_coach(0.60 + 0.40 * cos(TAU * _coach_time / 1.6))
	if _notice_timer > 0.0:
		_notice_timer -= delta
		if _notice_timer <= 0.0:
			clear_notice()
