class_name LevelPickerUI
extends Control

## Faithful PC Recreation of demo.html's Iconic Archipelago Level Picker:
## - Primary Mode: Scenic Floating Island Adventure Trail (IslandMapCanvas) with distinct island coastlines,
##   rivers/waterfalls, 10 unique monuments, curved stepping-stone path, bouncing SpringBud pawn,
##   awakening resident spirits, and bottom 10-island miniature sea-route navigation strip!
## - Secondary Mode: All-80 Miniature Board Thumbnail Grid Overview (toggle via Y / Tab / button)!
## - Full Mouse, Keyboard, and Gamepad support!

signal level_selected(level_idx: int)
signal closed()
signal island_previewed(island_idx: int)

var island_id: int = 0
var overview_mode: bool = false
var selected_level: int = 0

var bg_dim: ColorRect
var island_canvas: IslandMapCanvas
var lbl_island_title: Label
var lbl_island_sub: Label
var lbl_total_stars: Label
var btn_back: Button
var btn_toggle_mode: Button

var overview_wrap: MarginContainer
var overview_grid: GridContainer
var _overview_buttons: Dictionary = {}


func _ready() -> void:
	theme = UITheme.build_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build_ui()
	GameData.language_changed.connect(func(_l: String) -> void:
		if visible:
			refresh()
	)
	InputGlyphs.device_changed.connect(func(_g: bool, _s: String) -> void:
		if visible:
			refresh()
	)


func _build_ui() -> void:
	bg_dim = ColorRect.new()
	bg_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_dim.color = Color(0.03, 0.05, 0.14, 0.76)
	add_child(bg_dim)

	# 1. Scenic Floating Island Canvas wrapped in Pixel SubViewportContainer (stretch_shrink=2, NEAREST)
	# so the floating island landmass, waterfall, trees, monuments, SpringBud pawn & resident critters
	# render in 100% cohesive crisp pixel art matching demo.html's islandRaster!
	var map_svc: SubViewportContainer = SubViewportContainer.new()
	map_svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map_svc.stretch = true
	map_svc.stretch_shrink = 2
	map_svc.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(map_svc)

	var map_vp: SubViewport = SubViewport.new()
	map_vp.transparent_bg = true
	map_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	map_svc.add_child(map_vp)

	island_canvas = IslandMapCanvas.new()
	island_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	island_canvas.stage_clicked.connect(func(idx: int) -> void:
		selected_level = idx
		confirm_selected()
	)
	island_canvas.island_clicked.connect(func(isl_i: int) -> void:
		jump_to_island(isl_i)
	)
	island_canvas.sail_requested.connect(func(d: int) -> void:
		change_island(d)
	)
	map_vp.add_child(island_canvas)

	# 2. All-80 Compact Thumbnail Grid Overview (hidden unless toggled!)
	overview_wrap = MarginContainer.new()
	overview_wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overview_wrap.add_theme_constant_override("margin_left", 36)
	overview_wrap.add_theme_constant_override("margin_right", 36)
	overview_wrap.add_theme_constant_override("margin_top", 84)
	overview_wrap.add_theme_constant_override("margin_bottom", 24)
	overview_wrap.visible = false
	add_child(overview_wrap)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	overview_wrap.add_child(scroll)

	overview_grid = GridContainer.new()
	overview_grid.columns = 10
	overview_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	overview_grid.add_theme_constant_override("h_separation", 8)
	overview_grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(overview_grid)

	# 3. Clean Floating Top Header (matches demo.html seaHeader!)
	var header_m: MarginContainer = MarginContainer.new()
	header_m.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	header_m.offset_bottom = 100
	header_m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_m.add_theme_constant_override("margin_left", 28)
	header_m.add_theme_constant_override("margin_right", 28)
	header_m.add_theme_constant_override("margin_top", 18)
	add_child(header_m)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_m.add_child(header)

	btn_back = Button.new()
	btn_back.custom_minimum_size = Vector2(126, 40)
	btn_back.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	btn_back.pressed.connect(func() -> void: closed.emit())
	header.add_child(btn_back)

	var center_vb: VBoxContainer = VBoxContainer.new()
	center_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_vb.add_theme_constant_override("separation", 2)
	header.add_child(center_vb)

	lbl_island_title = Label.new()
	lbl_island_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_island_title.add_theme_font_size_override("font_size", 24)
	center_vb.add_child(lbl_island_title)

	lbl_island_sub = Label.new()
	lbl_island_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_island_sub.add_theme_font_size_override("font_size", 12)
	center_vb.add_child(lbl_island_sub)

	var right_hb: HBoxContainer = HBoxContainer.new()
	right_hb.add_theme_constant_override("separation", 12)
	right_hb.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	header.add_child(right_hb)

	lbl_total_stars = Label.new()
	lbl_total_stars.add_theme_font_size_override("font_size", 24)
	lbl_total_stars.add_theme_color_override("font_color", Color("#ffdf7a"))
	lbl_total_stars.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	right_hb.add_child(lbl_total_stars)

	btn_toggle_mode = Button.new()
	btn_toggle_mode.custom_minimum_size = Vector2(126, 36)
	btn_toggle_mode.add_theme_font_size_override("font_size", 12)
	btn_toggle_mode.pressed.connect(toggle_overview_mode)
	right_hb.add_child(btn_toggle_mode)


func open_for_level(current_level_idx: int) -> void:
	selected_level = clampi(current_level_idx, 0, GameData.levels.size() - 1)
	island_id = int(selected_level / 8)
	overview_mode = false
	visible = true
	refresh()


func close_picker() -> void:
	visible = false


func change_island(delta: int) -> void:
	island_id = (island_id + delta + 10) % 10
	selected_level = island_id * 8
	AudioManager.play_sfx("menu")
	island_previewed.emit(island_id)
	island_canvas.set_state(island_id, selected_level, delta)
	refresh()


func jump_to_island(target_id: int) -> void:
	var prev: int = island_id
	island_id = clampi(target_id, 0, 9)
	selected_level = island_id * 8
	AudioManager.play_sfx("menu")
	island_previewed.emit(island_id)
	island_canvas.set_state(island_id, selected_level, 1 if island_id > prev else -1)
	refresh()


func toggle_overview_mode() -> void:
	overview_mode = not overview_mode
	AudioManager.play_sfx("menu")
	refresh()


func navigate_dir(dx: int, dy: int) -> void:
	if overview_mode:
		var next_idx: int = clampi(selected_level + dx + dy * 10, 0, GameData.levels.size() - 1)
		if next_idx != selected_level:
			selected_level = next_idx
			island_id = int(selected_level / 8)
			AudioManager.play_sfx("step")
			_focus_overview()
	else:
		# Left/Right or Up/Down traces the winding adventure path 01..08 seamlessly across islands!
		var step: int = -1 if (dx < 0 or dy < 0) else 1
		var next_i: int = clampi(selected_level + step, 0, GameData.levels.size() - 1)
		if next_i != selected_level:
			var next_isl: int = int(next_i / 8)
			selected_level = next_i
			if next_isl != island_id:
				var s_dir: int = 1 if next_isl > island_id else -1
				island_id = next_isl
				island_previewed.emit(island_id)
				island_canvas.set_state(island_id, selected_level, s_dir)
			else:
				island_canvas.set_state(island_id, selected_level, 0)
			AudioManager.play_sfx("step")
			refresh()


func confirm_selected() -> void:
	AudioManager.play_sfx("pick")
	level_selected.emit(selected_level)


func refresh() -> void:
	btn_back.text = "◀ %s [%s]" % [GameData.loc("返回", "Back"), InputGlyphs.glyph("undo")]
	lbl_total_stars.text = "★ %d / %d" % [GameData.total_stars(), GameData.levels.size() * 3]
	btn_toggle_mode.text = "%s [%s]" % [
		GameData.loc("群岛地图", "Islands") if overview_mode else GameData.loc("80 关总览", "All 80"),
		InputGlyphs.glyph("hint")
	]

	island_canvas.visible = not overview_mode
	overview_wrap.visible = overview_mode

	if not overview_mode:
		var isl: Dictionary = GameData.get_island(island_id)
		var accent: Color = Color(String(isl.get("highlight", "#96ffe5")))
		var clr_n: int = GameData.island_cleared_count(island_id)
		var st_n: int = GameData.island_stars(island_id)
		lbl_island_title.text = GameData.island_name(island_id)
		lbl_island_sub.text = "✦  %s  ·  %d/8 %s  ·  ★ %d/24  ✦" % [
			GameData.island_motif(island_id), clr_n, GameData.loc("已通", "Clear"), st_n
		]
		lbl_island_sub.add_theme_color_override("font_color", accent)
		island_canvas.set_state(island_id, selected_level, 0)
	else:
		lbl_island_title.text = GameData.loc("80 关全图总览", "All 80 Stages Overview")
		lbl_island_sub.text = GameData.loc("点击任意缩略图立即启程，按 %s 返回浮岛地图" % InputGlyphs.glyph("hint"), "Select any stage thumbnail — press %s for Island Map" % InputGlyphs.glyph("hint"))
		lbl_island_sub.add_theme_color_override("font_color", Color("#9ae6ff"))
		_rebuild_overview_grid()
		_focus_overview()


func _rebuild_overview_grid() -> void:
	for ch in overview_grid.get_children():
		ch.queue_free()
	_overview_buttons.clear()
	for idx in range(GameData.levels.size()):
		var isl_i: int = int(idx / 8)
		var accent: Color = Color(String(GameData.get_island(isl_i).get("highlight", "#96ffe5")))
		var cleared: bool = GameData.is_cleared(idx)
		var stars: int = GameData.stars_at(idx)

		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(106, 78)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_stylebox_override("normal", UITheme.make_panel_style("brass" if cleared else "dark", 4.0, 4.0))

		var vb: VBoxContainer = VBoxContainer.new()
		vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 2)
		btn.add_child(vb)

		var pv: StageMapPreview = StageMapPreview.new()
		pv.level_idx = idx
		pv.accent_color = accent
		pv.size_flags_vertical = Control.SIZE_EXPAND_FILL
		pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(pv)

		var star_s: String = "★★★" if stars == 3 else ("★★☆" if stars == 2 else ("★☆☆" if stars == 1 else ""))
		var lbl: Label = Label.new()
		lbl.text = "%02d %s" % [idx + 1, star_s if not star_s.is_empty() else GameData.level_name(idx)]
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color("#ffe07d") if stars == 3 else Color("#e6f0ff"))
		vb.add_child(lbl)

		var cap_idx: int = idx
		btn.pressed.connect(func() -> void:
			selected_level = cap_idx
			confirm_selected()
		)
		overview_grid.add_child(btn)
		_overview_buttons[idx] = btn


func _focus_overview() -> void:
	if _overview_buttons.has(selected_level):
		var b: Button = _overview_buttons[selected_level]
		if is_instance_valid(b):
			b.grab_focus()
