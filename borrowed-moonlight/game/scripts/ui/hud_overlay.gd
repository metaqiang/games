class_name HudOverlay
extends Control

## Native-resolution overlay for the pixel viewport. Only the outer-world
## inset is a render target. Labels, keycaps and icons stay on the UI canvas.
signal action_requested(action_id: String)
signal lesson_height_changed(fraction: float)

const MINT := Color("#88fbe4")
const MOONLIGHT := Color("#ffe5af")
const GLINT_TIME := 1.8
const PAPER := Color("#f0f7ff")
const SHADOW := Color("#09132bd9")
const INK := Color("#d7e5f5")
const EDGE := 34.0
const TOP := 36.0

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
		"....a......",
		"...a1......",
		"..a11......",
		".a111aaaa..",
		"a11111111a.",
		".1111bbb11a",
		"..11b....11",
		"...1b....11",
		"....b....bb"
	],
	"hint": [
		".11111111111.",
		"11.........11",
		"1...11......1",
		"1...1111....1",
		"1...111111..1",
		"1...1111....1",
		"1...11......1",
		"11.........11",
		".11111111111."
	],
	"menu": [
		".aa...aa.",
		"a11..a11.",
		"11b..11b.",
		"11b..11b.",
		"11b..11b.",
		"11b..11b.",
		"11b..11b.",
		"11b..11b.",
		"bb...bb.."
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
			var extra := 0.0
			if not InputGlyphs.using_touch and not disabled:
				extra = 72.0 if shortcut_label.length() > 1 else 44.0
				_keycap(Vector2(extra * 0.5 - 3.0, y), lit)
			var base: Vector2 = Vector2(18 + extra, y)
			_rows(action, base + Vector2(1, 2), 2, false, {"1": SHADOW})
			_rows(action, base, 2, false, {"1": PAPER if lit else MINT})
			_text(number, Vector2(43 + extra, y), 24, PAPER if lit else MINT, 42)
			_text(caption, Vector2(88 + extra, y), 24, MINT if lit else PAPER, size.x - 88 - extra)
		elif action in ["Q", "E"]:
			var left: bool = action == "Q"
			var x := size.x * 0.5
			var warmth := 1.0 if lit else 0.0
			var arc := {"1": PAPER.lerp(Color("#ffdf85"), warmth), "b": Color("#4382a1").lerp(Color("#b36d40"), warmth)}
			var tiles := {"a": MINT.lerp(Color("#fff5a7"), warmth), "b": Color("#2dbfae").lerp(Color("#ffba5a"), warmth), "c": Color("#29587b")}
			var shade := {"1": SHADOW, "a": SHADOW, "b": SHADOW, "c": SHADOW}
			var scale_px := 2
			for shadow: bool in [true, false]:
				var center := Vector2(x, y + 2 if shadow else y)
				_rows("turn", center, scale_px, left, shade if shadow else arc)
				_rows("board", center + Vector2(0, roundf(1.5 * scale_px)), scale_px, false, shade if shadow else tiles)
		else:
			var touch := InputGlyphs.using_touch
			var pitch := 3 if touch else 2
			var at := Vector2(size.x * 0.5 if touch else 18.0, y)
			var bevel := Color("#48afa6") if lit else Color("#8399b4")
			_rows(action, at + Vector2(0, pitch), pitch, false, {"1": SHADOW, "a": SHADOW, "b": SHADOW})
			_rows(action, at, pitch, false, {"1": ink, "a": PAPER, "b": bevel})
			if not touch:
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
# The final pullback can show the outer board while the cat stays inside.
var pip_reveal := 1.0
var pip_frame: PanelContainer
var pip_viewport: SubViewport
var pip_camera: Camera3D
var pip_board: BoardRenderer3D
var camera_offset: int = 0
var lbl_notice: Label
var _notice_timer: float = 0.0
var _is_demo: bool = false
var demo_paused := false
var demo_input := ""
var _last_state: Dictionary = {}
var _last_level_idx: int = 0
var _last_turn: float = 0.0
var _glint_time := GLINT_TIME
var _lesson_idx := -1
var _caption_rect := Rect2()
var _notice_rect := Rect2()
var _lesson_height := 0.0


func _ready() -> void:
	theme = UITheme.build_theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn_levels = _button("levels")
	btn_undo = _button("undo")
	btn_hint = _button("hint")
	_sync_replay_button()
	btn_menu = _button("menu")
	flank_left_btn = _button("Q")
	flank_right_btn = _button("E")
	flank_left_btn.hide()
	flank_right_btn.hide()
	lbl_steps = _label(24, Color("#d2eee9"))
	lbl_steps.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_banner = _label(30, MOONLIGHT)
	lbl_banner.add_theme_font_override("font", UITheme.get_font(true))
	lbl_subtitle = _label(24, Color("#b6ece6"))
	lbl_notice = _label(23, MINT)
	for caption: Label in [lbl_banner, lbl_subtitle, lbl_notice]:
		# Local ink stays legible above moving water and bright shop lights.
		# Keep the space between glyphs and around the text transparent.
		caption.add_theme_color_override("font_outline_color", Color("#09122bd9"))
		caption.add_theme_constant_override("outline_size", 3)
		caption.add_theme_color_override("font_shadow_color", Color("#030d21ed"))
		caption.add_theme_constant_override("shadow_offset_x", 0)
		caption.add_theme_constant_override("shadow_offset_y", 2)
		caption.add_theme_constant_override("shadow_outline_size", 2)
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		caption.hide()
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


# Keep the same layout from entry to clear. Allow long translations two lines.
func _caption_size(label: Label, available: float, preferred: int, minimum: int) -> Vector2:
	if not label.visible:
		return Vector2.ZERO
	var font := label.get_theme_font("font")
	var pixels := preferred
	var width := ceilf(font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x) + 8.0
	while width > available and pixels > minimum:
		pixels -= 2
		width = ceilf(font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x) + 8.0
	if label.get_theme_font_size("font_size") != pixels:
		label.add_theme_font_size_override("font_size", pixels)
	if width > available:
		# Leave room for the word straddling the midpoint in Latin scripts.
		width = minf(available, ceilf(width * 0.5) + pixels * 2.0)
		label.size.x = width
		if label.get_line_count() > 2:
			width = available
	label.size.x = width
	return Vector2(width, maxf(34, label.get_minimum_size().y))


func _arrange_captions(mid: float, width: float, bottom: float) -> void:
	var available := width - 40.0
	var headline := 30 if GameData.wide_glyphs() else 28
	var reading := _caption_size(lbl_banner, available, 28 if _is_demo else headline, 26)
	var controls := _caption_size(lbl_subtitle, available, 24, 22)
	var gap := 10.0 if lbl_subtitle.visible else 0.0
	var bounds := Vector2(maxf(reading.x, controls.x), reading.y + controls.y + gap)
	# Keep a quiet margin above the bottom edge at every screen density.
	var bottom_inset: float = 24.0 if _is_demo else 52.0
	var start: Vector2 = Vector2(mid, bottom - bounds.y - bottom_inset)
	_caption_rect = Rect2((start - Vector2(bounds.x * 0.5, 0)).round(), bounds).grow_individual(20, 6, 20, 6)
	if not lbl_banner.visible:
		_caption_rect = Rect2()
	_box(lbl_banner, mid - reading.x * 0.5, start.y + reading.y * 0.5, reading.x, reading.y)
	_box(lbl_subtitle, mid - controls.x * 0.5, start.y + reading.y + gap + controls.y * 0.5, controls.x, controls.y)
	# Only fixed lessons reserve space below the board. A replay's move
	# counter can change width on every step and must never move the camera.
	var fraction: float = 0.0
	if lbl_banner.visible and not _is_demo:
		fraction = (size.y - _caption_rect.position.y) / maxf(1.0, size.y)
	if not is_equal_approx(fraction, _lesson_height):
		_lesson_height = fraction
		lesson_height_changed.emit(fraction)
	queue_redraw()


# A blocked move or save warning must never displace the player's lesson.
func _arrange_notice(mid: float, width: float, top: float) -> void:
	if not lbl_notice.visible:
		return
	var available: float = minf(820.0, width * 0.64)
	if pip_frame.visible:
		available = minf(available, 2.0 * (mid - pip_frame.get_rect().end.x - 24.0))
	var extent: Vector2 = _caption_size(lbl_notice, available, 24, 20)
	_box(lbl_notice, mid - extent.x * 0.5, top + extent.y * 0.5, extent.x, extent.y)
	_notice_rect = lbl_notice.get_rect().grow_individual(14, 5, 14, 5)
	queue_redraw()


func _arrange() -> void:
	var cutout := InputGlyphs.safe_insets(size)
	var right: float = size.x - EDGE + 6.0 - cutout.z
	var top := (46.0 if InputGlyphs.using_touch else TOP) + cutout.y
	var hit := 76.0 if InputGlyphs.using_touch else 48.0
	var menu_width: float = 120.0 if btn_menu.shortcut_label.length() > 4 else 90.0
	_box(btn_menu, right - menu_width, top, menu_width, hit)
	_box(btn_hint, btn_menu.position.x - 84, top, 78, hit)
	var neighbor := btn_hint if btn_hint.visible else btn_menu
	_box(btn_undo, neighbor.position.x - 84, top, 78, hit)
	_box(lbl_steps, btn_undo.position.x - 182, top, 168, hit)
	var title_width: float = btn_levels.get_theme_font("font").get_string_size(btn_levels.caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	_box(btn_levels, EDGE - 8 + cutout.x, top, minf(lbl_steps.position.x - EDGE - cutout.x, title_width + 180), hit)
	var safe_width := size.x - cutout.x - cutout.z
	var mid := roundf(cutout.x + safe_width * 0.5)
	var bottom := size.y - cutout.w
	_arrange_captions(mid, minf(safe_width - 96, 1240), bottom)
	var cy: float = roundf(bottom - clampf(size.y * 0.085, 60.0, 84.0))
	if lbl_banner.visible:
		cy = minf(cy, _caption_rect.position.y - hit * 0.5 - 12.0)
	var reach := minf(safe_width * 0.5 - 102.0, 508.0)
	_box(flank_left_btn, mid - reach - 80, cy, 112, maxf(64, hit))
	_box(flank_right_btn, mid + reach - 32, cy, 112, maxf(64, hit))
	var below_header := top + hit * 0.5 + 6.0
	# Keep the outer map directly below the level name. A square board
	# can occupy the central screen-height-wide strip on narrow displays.
	var side_room := (size.x - size.y) * 0.5
	var margin := maxf(cutout.x + 8.0, clampf(side_room - 212.0, 14.0, EDGE))
	var map_width := clampf(side_room - margin - 8.0, 126.0, 240.0)
	var map_height := map_width * 0.8
	var map_top := below_header + 4.0
	_box(pip_frame, margin, map_top + map_height * 0.5, map_width, map_height)
	_arrange_notice(mid, safe_width, below_header + 4.0)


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


func _sync_replay_button() -> void:
	btn_hint.visible = GameData.developer_mode and not _is_demo
	btn_hint.disabled = not btn_hint.visible


func update_hud(level_idx: int, state: Dictionary, turn_steps: float, is_demo: bool) -> void:
	_last_level_idx = level_idx
	_last_state = state
	_last_turn = turn_steps
	_is_demo = is_demo
	_sync_replay_button()
	btn_menu.visible = not is_demo
	btn_levels.disabled = is_demo
	if state.is_empty():
		return
	var steps: int = int(state["steps"])
	btn_levels.number = GameData.puzzle_label(level_idx) if level_idx >= 0 else ""
	btn_levels.caption = GameData.level_name(GameData.chart_index(level_idx, level_idx == GameData.moon_idx))
	btn_undo.visible = steps > 0 and not is_demo
	lbl_steps.visible = btn_undo.visible
	lbl_steps.text = GameData.loc("%d 步", "%d move" if steps == 1 else "%d moves") % steps
	sync_pip(state, turn_steps)
	_refresh_buttons()
	_refresh_banner()


# Outer-island contacts still play here when the cat is inside a courtyard.
func sync_pip(state: Dictionary, turn_steps: float, anim_info: Dictionary = {}, anim_t: float = 1.0) -> void:
	pip_frame.visible = int(state["layer"]) == 1 and pip_reveal > 0.0
	pip_frame.scale = Vector2.ONE * maxf(0.001, pip_reveal)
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
	btn.accessibility_name = help
	btn.tooltip_text = "" if InputGlyphs.using_touch else "%s   %s" % [help, btn.shortcut_label]
	btn.queue_redraw()


func _refresh_buttons() -> void:
	_bind_cap(btn_levels, "levels", GameData.loc("选关", "Levels"))
	_bind_cap(btn_undo, "undo", GameData.loc("撤销", "Undo"))
	_bind_cap(btn_hint, "hint", GameData.loc("观看演示", "Watch replay"))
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
	lbl_notice.text = msg
	lbl_notice.visible = not msg.is_empty()
	_notice_timer = duration
	_arrange()


func clear_notice() -> void:
	_notice_timer = 0.0
	if lbl_notice.visible:
		lbl_notice.hide()
		lbl_notice.text = ""
		queue_redraw()


## Choose the rule once per board. Actions, time and completion never hide it.
func begin_lesson(idx: int) -> void:
	_lesson_idx = GameData.lesson_for(idx)
	_glint_time = GLINT_TIME if _lesson_idx < 0 or GameData.prefs.reduced else 0.0


func _level_lesson() -> String:
	if _last_state.is_empty() or _lesson_idx < 0:
		return ""
	return GameData.level_cue(_lesson_idx)


# Keep the rule in the headline when swapping keyboards, pads or touch.
func _lesson_controls() -> String:
	if _is_demo or not lbl_banner.visible:
		return ""
	if _lesson_idx == 0:
		return _move_controls()
	if _lesson_idx == 2:
		if InputGlyphs.using_touch:
			return GameData.loc("点任一箭头旋转棋盘", "Tap either arrow to rotate the board")
		return GameData.loc("按 %s 或 %s 旋转棋盘", "Press %s or %s to rotate the board") % [
				InputGlyphs.glyph("turn_l"), InputGlyphs.glyph("turn_r")]
	return ""


func _move_controls() -> String:
	if InputGlyphs.using_touch:
		return GameData.touch_label("swipe")
	var keys := InputGlyphs.glyph("move") if InputGlyphs.using_gamepad else GameData.loc("WASD  /  方向键", "WASD  /  Arrows")
	return "    ·    ".join([keys + "  " + GameData.loc("移动", "Move"),
			InputGlyphs.glyph("undo") + "  " + GameData.loc("撤销", "Undo"),
			InputGlyphs.glyph("reset") + "  " + GameData.loc("重玩", "Restart")])


func _replay_controls() -> String:
	var play := GameData.loc("继续", "Play") if demo_paused else GameData.loc("暂停", "Pause")
	var keys := [InputGlyphs.glyph("confirm"), InputGlyphs.glyph("reset"), InputGlyphs.glyph("menu")] if InputGlyphs.using_gamepad else [GameData.loc("空格", "Space"), "R", "Esc"]
	var total := String(GameData.play_board(_last_level_idx).solution).length()
	return GameData.loc("演示  %d / %d  %s   ·   %s %s   ·   %s 重播   ·   %s 返回", "Replay  %d / %d  %s   ·   %s %s   ·   %s Restart   ·   %s Exit") % [
			int(_last_state.steps), total, demo_input, keys[0], play, keys[1], keys[2]]


func _refresh_banner() -> void:
	lbl_banner.text = _replay_controls() if _is_demo else _level_lesson()
	lbl_banner.visible = not lbl_banner.text.is_empty()
	lbl_subtitle.text = _lesson_controls()
	lbl_subtitle.visible = not lbl_subtitle.text.is_empty()
	# The arrows are actual buttons on touchscreens, not desktop prompts.
	var touch_turn := InputGlyphs.using_touch and not _is_demo and not _last_state.is_empty()
	for btn: HudButton in [flank_left_btn, flank_right_btn]:
		btn.visible = touch_turn
		btn.disabled = not touch_turn
	_arrange()


func _scrim(y0: float, y1: float, a0: float, a1: float) -> void:
	var upper := Color(0.008, 0.022, 0.056, a0)
	var lower := Color(upper, a1)
	draw_polygon(PackedVector2Array([Vector2(0, y0), Vector2(size.x, y0),
			Vector2(size.x, y1), Vector2(0, y1)]), PackedColorArray([upper, upper, lower, lower]))


func _draw() -> void:
	_scrim(0.0, 94.0, 0.42, 0.0)
	if not lbl_banner.visible or _is_demo:
		return
	# Let the fade reach reading contrast by the first line, including
	# wrapped translations. Keep bright reflections above the lesson clear.
	var top := _caption_rect.position.y
	_scrim(top - 72.0, top - 44.0, 0.0, 0.07)
	_scrim(top - 44.0, top, 0.07, 0.40)
	_scrim(top, top + 20.0, 0.40, 0.48)
	_scrim(top + 20.0, size.y, 0.48, 0.64)
	# A single glint on entry, without animating the text.
	var line := lbl_banner.get_rect()
	var pulse := sin(PI * _glint_time / GLINT_TIME)
	var reach := roundf(4.0 + 3.0 * pulse)
	var tone := Color("#f4c989").lerp(Color("#fff2c4"), pulse)
	for x: float in [line.position.x - 12.0, line.end.x + 12.0]:
		var at := Vector2(x, line.get_center().y).round()
		for shadow: bool in [true, false]:
			var center := at + (Vector2(0, 2) if shadow else Vector2.ZERO)
			var ink := SHADOW if shadow else tone
			draw_rect(Rect2(center - Vector2(reach, 1), Vector2(reach * 2, 2)), ink)
			draw_rect(Rect2(center - Vector2(1, reach + 1), Vector2(2, reach * 2 + 2)), ink)
			draw_rect(Rect2(center - Vector2(2, 2), Vector2(4, 4)), ink)


func _on_refresh_labels(_lang: String) -> void:
	clear_notice()
	update_hud(_last_level_idx, _last_state, _last_turn, _is_demo)


func _on_device_changed(_is_gp: bool, _style: String) -> void:
	_refresh_buttons()
	_refresh_banner()


func _process(delta: float) -> void:
	if _glint_time < GLINT_TIME and is_visible_in_tree() and lbl_banner.visible:
		_glint_time = GLINT_TIME if GameData.prefs.reduced or _is_demo else minf(_glint_time + delta, GLINT_TIME)
		queue_redraw()
	if _notice_timer > 0.0:
		_notice_timer -= delta
		if _notice_timer <= 0.0:
			clear_notice()
