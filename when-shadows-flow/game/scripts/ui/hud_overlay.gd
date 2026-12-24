class_name HudOverlay
extends Control

## Sleek PC HUD for Shadow Flows:
## - Top-left: Stage number, bilingual name, island badge, live step counter + ★★★ par preview
## - Top-right: Moonlight compass & turn status (+1 step on elevated / Free on flat!) + action buttons
## - Bottom-left: Live 3D Picture-in-Picture Outer Island viewport when inside Golden Courtyard
## - Bottom-center: Contextual cue / toast notification + dynamic Keyboard/Gamepad legend bar

signal action_requested(action_id: String)

var top_left_panel: PanelContainer
var lbl_stage: Label
var lbl_island: Label
var lbl_steps: Label
var lbl_par_stars: Label

var top_right_bar: HBoxContainer
var flank_left_btn: Button
var flank_right_btn: Button
var lbl_moon_status: Label
var btn_undo: Button
var btn_reset: Button
var btn_hint: Button
var btn_levels: Button
var btn_menu: Button

var pip_frame: PanelContainer
var pip_title: Label
var pip_viewport: SubViewport
var pip_camera: Camera3D
var pip_board: BoardRenderer3D

var banner_panel: PanelContainer
var lbl_banner: Label
var demo_panel: PanelContainer
var lbl_demo: Label
var legend_panel: PanelContainer
var lbl_legend: Label

var _notice_text: String = ""
var _notice_timer: float = 0.0
var _cue_text: String = ""
var _is_demo: bool = false
var _last_state: Dictionary = {}
var _last_level_idx: int = 0


func _ready() -> void:
	theme = UITheme.build_theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_top_left()
	_build_top_right()
	_build_pip_viewport()
	_build_bottom_bars()
	GameData.language_changed.connect(_on_refresh_labels)
	InputGlyphs.device_changed.connect(_on_device_changed)


func _build_top_left() -> void:
	top_left_panel = PanelContainer.new()
	top_left_panel.position = Vector2(16, 14)
	top_left_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style("dark", 12.0, 8.0))
	add_child(top_left_panel)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	top_left_panel.add_child(vb)

	var row1: HBoxContainer = HBoxContainer.new()
	row1.add_theme_constant_override("separation", 10)
	vb.add_child(row1)

	lbl_stage = Label.new()
	lbl_stage.add_theme_font_size_override("font_size", 24)
	row1.add_child(lbl_stage)

	lbl_island = Label.new()
	lbl_island.add_theme_font_size_override("font_size", 12)
	lbl_island.add_theme_color_override("font_color", Color("#93f5e0"))
	lbl_island.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row1.add_child(lbl_island)

	var row2: HBoxContainer = HBoxContainer.new()
	row2.add_theme_constant_override("separation", 12)
	vb.add_child(row2)

	lbl_steps = Label.new()
	lbl_steps.add_theme_font_size_override("font_size", 12)
	lbl_steps.add_theme_color_override("font_color", Color("#dbe7ff"))
	row2.add_child(lbl_steps)

	lbl_par_stars = Label.new()
	lbl_par_stars.add_theme_font_size_override("font_size", 12)
	lbl_par_stars.add_theme_color_override("font_color", Color("#ffd973"))
	row2.add_child(lbl_par_stars)


func _build_top_right() -> void:
	var anchor: Control = Control.new()
	anchor.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	anchor.offset_left = -740
	anchor.offset_right = -16
	anchor.offset_top = 14
	anchor.offset_bottom = 54
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(anchor)

	top_right_bar = HBoxContainer.new()
	top_right_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	top_right_bar.alignment = BoxContainer.ALIGNMENT_END
	top_right_bar.add_theme_constant_override("separation", 6)
	anchor.add_child(top_right_bar)

	# Compact Moonlight Compass Pixel Pill
	var moon_panel: PanelContainer = PanelContainer.new()
	moon_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style("brass", 10.0, 6.0))
	top_right_bar.add_child(moon_panel)

	lbl_moon_status = Label.new()
	lbl_moon_status.add_theme_font_size_override("font_size", 12)
	lbl_moon_status.add_theme_color_override("font_color", Color("#ffe499"))
	lbl_moon_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	moon_panel.add_child(lbl_moon_status)

	btn_undo = _make_hud_btn("undo", "undo")
	btn_reset = _make_hud_btn("reset", "reset")
	btn_hint = _make_hud_btn("hint", "hint")
	btn_levels = _make_hud_btn("levels", "levels")
	btn_menu = _make_hud_btn("menu", "menu")
	for b in [btn_undo, btn_reset, btn_hint, btn_levels, btn_menu]:
		top_right_bar.add_child(b)

	# Flanking Island-Side Pixel Orbital Turn Controls (echoing demo.html!)
	flank_left_btn = Button.new()
	flank_left_btn.focus_mode = Control.FOCUS_NONE
	flank_left_btn.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	flank_left_btn.offset_left = 18
	flank_left_btn.offset_right = 88
	flank_left_btn.offset_top = -32
	flank_left_btn.offset_bottom = 32
	flank_left_btn.add_theme_font_size_override("font_size", 12)
	flank_left_btn.pressed.connect(func() -> void: action_requested.emit("Q"))
	add_child(flank_left_btn)

	flank_right_btn = Button.new()
	flank_right_btn.focus_mode = Control.FOCUS_NONE
	flank_right_btn.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	flank_right_btn.offset_left = -88
	flank_right_btn.offset_right = -18
	flank_right_btn.offset_top = -32
	flank_right_btn.offset_bottom = 32
	flank_right_btn.add_theme_font_size_override("font_size", 12)
	flank_right_btn.pressed.connect(func() -> void: action_requested.emit("E"))
	add_child(flank_right_btn)


func _make_hud_btn(label_text: String, action_id: String) -> Button:
	var b: Button = Button.new()
	b.text = label_text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 12)
	b.pressed.connect(func() -> void: action_requested.emit(action_id))
	return b


func _build_pip_viewport() -> void:
	pip_frame = PanelContainer.new()
	pip_frame.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	pip_frame.offset_left = 16
	pip_frame.offset_bottom = -52
	pip_frame.offset_right = 236
	pip_frame.offset_top = -256
	pip_frame.add_theme_stylebox_override("panel", UITheme.make_panel_style("brass", 8.0, 6.0))
	pip_frame.visible = false
	add_child(pip_frame)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	pip_frame.add_child(vb)

	pip_title = Label.new()
	pip_title.add_theme_font_size_override("font_size", 12)
	pip_title.add_theme_color_override("font_color", Color("#ffe08a"))
	pip_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(pip_title)

	var svc: SubViewportContainer = SubViewportContainer.new()
	svc.stretch = true
	svc.stretch_shrink = 2
	svc.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	svc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	svc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(svc)

	pip_viewport = SubViewport.new()
	pip_viewport.size = Vector2i(104, 86)
	pip_viewport.own_world_3d = true
	pip_viewport.transparent_bg = false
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
	pip_camera.fov = 34.0
	pip_viewport.add_child(pip_camera)
	pip_camera.look_at_from_position(Vector3(4.5, 11.5, 10.5), Vector3.ZERO, Vector3.UP)

	pip_board = BoardRenderer3D.new()
	pip_board.layer_index = 0
	pip_board.is_miniature = true
	pip_viewport.add_child(pip_board)


func _build_bottom_bars() -> void:
	# Contextual Toast / Mechanic Cue Banner (compact crisp pixel pill!)
	banner_panel = PanelContainer.new()
	banner_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	banner_panel.offset_left = -250
	banner_panel.offset_right = 250
	banner_panel.offset_top = -94
	banner_panel.offset_bottom = -52
	banner_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style("dark", 12.0, 8.0))
	banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_panel.visible = false
	add_child(banner_panel)

	lbl_banner = Label.new()
	lbl_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_banner.add_theme_font_size_override("font_size", 24)
	banner_panel.add_child(lbl_banner)

	# Auto-Solution Demo Banner
	demo_panel = PanelContainer.new()
	demo_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	demo_panel.offset_left = -240
	demo_panel.offset_right = 240
	demo_panel.offset_top = 66
	demo_panel.offset_bottom = 104
	demo_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style("brass", 10.0, 6.0))
	demo_panel.visible = false
	add_child(demo_panel)

	lbl_demo = Label.new()
	lbl_demo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_demo.add_theme_font_size_override("font_size", 12)
	lbl_demo.add_theme_color_override("font_color", Color("#fff4c4"))
	demo_panel.add_child(lbl_demo)

	# Bottom PC / Gamepad Live Controls Pixel Legend Bar
	legend_panel = PanelContainer.new()
	legend_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	legend_panel.offset_left = -460
	legend_panel.offset_right = 460
	legend_panel.offset_top = -42
	legend_panel.offset_bottom = -10
	legend_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style("subtle", 10.0, 4.0))
	legend_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(legend_panel)

	lbl_legend = Label.new()
	lbl_legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_legend.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_legend.add_theme_font_size_override("font_size", 12)
	lbl_legend.add_theme_color_override("font_color", Color("#b8cbe6"))
	legend_panel.add_child(lbl_legend)


func setup_pip_level(state: Dictionary, island_idx: int) -> void:
	if pip_board != null and (state["worlds"] as Array).size() > 1:
		pip_board.rebuild_for_level(state, island_idx)
		var outer: Dictionary = state["worlds"][0]
		var span: float = maxf(float(outer["w"]), float(outer["h"]))
		var d: float = clampf(span * 1.65 + 2.8, 7.5, 16.5)
		pip_camera.position = Vector3(d * 0.28, d * 0.78, d * 0.72)
		pip_camera.look_at(Vector3.ZERO, Vector3.UP)


func update_hud(level_idx: int, state: Dictionary, turn_steps: float, is_demo: bool) -> void:
	_last_level_idx = level_idx
	_last_state = state
	_is_demo = is_demo
	if state.is_empty():
		return

	var island_idx: int = int(level_idx / 8)
	var steps: int = int(state["steps"])
	var par: Vector2i = GameData.par_thresholds(level_idx)
	var cur_stars: int = GameData.rate_run(steps, level_idx)
	var has_relief: bool = bool(state.get("has_relief", false))

	lbl_stage.text = "%02d · %s" % [level_idx + 1, GameData.level_name(level_idx)]
	lbl_island.text = "[%s]" % GameData.island_name(island_idx)

	var star_str: String = "★★★" if cur_stars == 3 else ("★★☆" if cur_stars == 2 else "★☆☆")
	lbl_steps.text = GameData.loc("步数 %d" % steps, "Moves %d" % steps)
	lbl_par_stars.text = "%s  (%s ≤ %d)" % [star_str, GameData.loc("三星", "3★"), par.x]
	lbl_par_stars.add_theme_color_override("font_color", Color("#ffd973") if cur_stars == 3 else (Color("#9ad6ff") if cur_stars == 2 else Color("#b8bfd4")))

	# Moonlight compass indicator
	var moon_arrows: Array[String] = ["↓", "←", "↑", "→"]
	var view_i: int = int(state["view"]) % 4
	var moon_sym: String = moon_arrows[view_i]
	if has_relief:
		lbl_moon_status.text = GameData.loc("☾ 转月 %s (+1)" % moon_sym, "☾ Moon %s (+1)" % moon_sym)
		lbl_moon_status.add_theme_color_override("font_color", Color("#ffe48c"))
	else:
		lbl_moon_status.text = GameData.loc("◎ 视角 %s (免费)" % moon_sym, "◎ View %s (Free)" % moon_sym)
		lbl_moon_status.add_theme_color_override("font_color", Color("#8ff5e0"))

	# Live 3D Courtyard PiP visibility & camera rotation sync!
	var in_courtyard: bool = int(state["layer"]) == 1
	pip_frame.visible = in_courtyard
	if in_courtyard and pip_board != null:
		pip_title.text = GameData.loc("外部小岛实况", "Outer Island Live")
		var outer: Dictionary = state["worlds"][0]
		var span: float = maxf(float(outer["w"]), float(outer["h"]))
		var dist: float = clampf(span * 1.65 + 2.8, 7.5, 16.5)
		var yaw: float = -turn_steps * PI * 0.5 + 0.28
		pip_camera.position = Vector3(sin(yaw) * dist * 0.68, dist * 0.78, cos(yaw) * dist * 0.68)
		pip_camera.look_at(Vector3.ZERO, Vector3.UP)
		pip_board.sync_state(state, {}, 1.0, false)

	demo_panel.visible = is_demo
	lbl_demo.text = GameData.loc("自动解法演示中 · 按 [%s] 或点击返回你的进度" % InputGlyphs.glyph("undo"), "Solution Demo · Press [%s] or click to return" % InputGlyphs.glyph("undo"))

	var lv: Dictionary = GameData.get_level(level_idx)
	_cue_text = GameData.level_cue(level_idx) if (bool(lv.get("teach", false)) or level_idx == 0) and steps == 0 else ""
	_refresh_buttons_and_legend()
	_refresh_banner()


func show_notice(msg: String, duration: float = 2.6) -> void:
	_notice_text = msg
	_notice_timer = duration
	_refresh_banner()


func clear_notice() -> void:
	_notice_text = ""
	_notice_timer = 0.0
	_refresh_banner()


func _refresh_banner() -> void:
	if _is_demo:
		banner_panel.visible = false
		return
	var txt: String = _notice_text if not _notice_text.is_empty() else _cue_text
	banner_panel.visible = not txt.is_empty()
	if banner_panel.visible:
		lbl_banner.text = txt
		lbl_banner.add_theme_color_override("font_color", Color("#89f5db") if not _notice_text.is_empty() else Color("#f4f8ff"))


func _refresh_buttons_and_legend() -> void:
	flank_left_btn.text = "↶\n" + InputGlyphs.glyph("turn_l")
	flank_right_btn.text = "↷\n" + InputGlyphs.glyph("turn_r")
	btn_undo.text = "%s [%s]" % [GameData.loc("撤销", "Undo"), InputGlyphs.glyph("undo")]
	btn_reset.text = "%s [%s]" % [GameData.loc("重开", "Reset"), InputGlyphs.glyph("reset")]
	btn_hint.text = "%s [%s]" % [GameData.loc("提示", "Hint"), InputGlyphs.glyph("hint")]
	btn_levels.text = "%s [%s]" % [GameData.loc("群岛", "Atlas"), InputGlyphs.glyph("levels")]
	btn_menu.text = "%s [%s]" % [GameData.loc("菜单", "Menu"), InputGlyphs.glyph("menu")]

	var has_relief: bool = bool(_last_state.get("has_relief", false))
	var turn_lbl: String = GameData.loc("转月", "Turn Moon") if has_relief else GameData.loc("转视角", "Rotate")
	lbl_legend.text = "%s %s  ·  %s %s  ·  %s %s  ·  %s %s  ·  %s %s" % [
		InputGlyphs.glyph("move"), GameData.loc("移动", "Move"),
		InputGlyphs.glyph("turn"), turn_lbl,
		InputGlyphs.glyph("peek"), GameData.loc("自由观察", "Free Look"),
		InputGlyphs.glyph("zoom"), GameData.loc("缩放", "Zoom"),
		InputGlyphs.glyph("undo") + "/" + InputGlyphs.glyph("reset"), GameData.loc("撤销/重开", "Undo/Reset")
	]


func _on_refresh_labels(_lang: String) -> void:
	update_hud(_last_level_idx, _last_state, 0.0, _is_demo)


func _on_device_changed(_is_gp: bool, _style: String) -> void:
	_refresh_buttons_and_legend()


func _process(delta: float) -> void:
	if _notice_timer > 0.0:
		_notice_timer -= delta
		if _notice_timer <= 0.0:
			_notice_text = ""
			_refresh_banner()
