class_name LevelPickerUI
extends Control

## Mouse, keyboard and controller share the same course through the islands.
signal level_selected(level_idx: int)
signal closed()
signal home_requested()
signal island_previewed(island_idx: int)

var island_id: int = 0
var selected_level: int = 0

var bg_dim: ColorRect
var island_canvas: IslandMapCanvas
var lbl_island_title: Label
var lbl_island_sub: Label
var btn_back: Button
var btn_home: Button
var _back_to_title := false

var _arrival: Tween

# Let the just-cleared stone settle on-screen before the kitten takes off.
const DEPARTURE := 0.20
const TRAIL_TIME := 0.54
const SAIL_TIME := 0.80
const LANDING := 0.11
var _source := -1
var _destination := -1
var _elapsed := 0.0
var _duration := 0.0
var _branch_choice: Dictionary = {}


func _ease_in(after_clear: bool) -> void:
	if _arrival and _arrival.is_valid():
		_arrival.kill()
	pivot_offset = size * 0.5
	scale = Vector2.ONE
	modulate.a = 1.0
	if GameData.prefs["reduced"]:
		return
	scale = Vector2.ONE * (0.986 if after_clear else 0.954)
	modulate.a = 0.0 if after_clear else 0.24
	_arrival = create_tween().set_parallel()
	_arrival.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_arrival.tween_property(self, "scale", Vector2.ONE, 0.22)
	_arrival.tween_property(self, "modulate:a", 1.0, 0.28 if after_clear else 0.15)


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
			_refresh_shortcuts()
			island_canvas.queue_redraw()
	)


func _build_ui() -> void:
	bg_dim = ColorRect.new()
	bg_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_dim.color = Color(0.03, 0.05, 0.14, 0.76)
	add_child(bg_dim)

	var map_svc: SubViewportContainer = SubViewportContainer.new()
	map_svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map_svc.stretch = true
	map_svc.stretch_shrink = 2
	map_svc.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(map_svc)

	var map_vp: SubViewport = SubViewport.new()
	map_vp.transparent_bg = true
	map_vp.disable_3d = true
	map_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	map_svc.add_child(map_vp)

	island_canvas = IslandMapCanvas.new()
	island_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	island_canvas.stage_clicked.connect(func(idx: int) -> void:
		if is_travelling() or not is_zoomed() or GameData.island_for(idx) != island_id:
			return
		selected_level = idx
		refresh()
		confirm_selected()
	)
	island_canvas.island_clicked.connect(func(id: int) -> void:
		if not is_zoomed() and not is_travelling():
			jump_to_island(id)
			confirm_selected()
	)
	island_canvas.island_focused.connect(jump_to_island)
	island_canvas.sail_requested.connect(change_island)
	island_canvas.back_requested.connect(go_back)
	map_vp.add_child(island_canvas)
	island_canvas.set_process(false)

	# Home stays in the same place at both chart scales. Keep the lantern
	# counter on the opposite side and the island title centred.
	btn_home = _header_button("Home", go_home)
	btn_home.icon = _house_icon()
	btn_home.add_theme_constant_override("h_separation", 8)
	btn_back = _header_button("Back", go_back)

	var center_vb := VBoxContainer.new()
	add_child(center_vb)
	center_vb.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	center_vb.offset_top = 18
	center_vb.offset_bottom = 84
	center_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_vb.add_theme_constant_override("separation", 2)

	lbl_island_title = Label.new()
	lbl_island_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_island_title.add_theme_font_size_override("font_size", 24)
	center_vb.add_child(lbl_island_title)

	lbl_island_sub = Label.new()
	lbl_island_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_island_sub.add_theme_font_size_override("font_size", 16)
	center_vb.add_child(lbl_island_sub)
	resized.connect(_fit_header)
	_fit_header()


func _header_button(id: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.focus_mode = FOCUS_NONE
	button.add_theme_font_size_override("font_size", 18)
	button.pressed.connect(action)
	add_child(button)
	return button


func _house_icon() -> ImageTexture:
	var glyph := Image.create(22, 20, false, Image.FORMAT_RGBA8)
	var mint := Color("#9bf3df")
	for i in 6:
		for side in [-1, 1]:
			glyph.fill_rect(Rect2i(10 + side * i * 2, i * 2, 2, 4), mint)
	for x in [4, 16]:
		glyph.fill_rect(Rect2i(x, 10, 2, 10), mint)
	glyph.fill_rect(Rect2i(4, 18, 14, 2), mint)
	glyph.fill_rect(Rect2i(9, 12, 4, 6), Color("#ffda84"))
	return ImageTexture.create_from_image(glyph)


func _fit_header() -> void:
	var inset := InputGlyphs.safe_insets(size)
	var height := 58.0 if InputGlyphs.using_touch else 40.0
	btn_home.position = Vector2(28.0 + inset.x, 18.0 + inset.y)
	btn_home.size = Vector2(maxf(136, btn_home.get_combined_minimum_size().x + 10), height)
	btn_back.position = btn_home.position + Vector2(btn_home.size.x + 10, 0)
	btn_back.size = Vector2(maxf(112, btn_back.get_combined_minimum_size().x + 8), height)
	var heading := lbl_island_title.get_parent() as VBoxContainer
	var gap := maxf(330.0 + maxf(inset.x, inset.z), btn_back.get_rect().end.x + 12.0)
	heading.offset_left = gap
	heading.offset_right = -gap
	heading.offset_top = 18.0 + inset.y
	heading.offset_bottom = 84.0 + inset.y


func _open_map(idx: int, after_clear: bool, from_title: bool = false) -> void:
	_back_to_title = after_clear or from_title
	_end_trip()
	_branch_choice.clear()
	island_canvas.set_zoomed(false, true)
	selected_level = clampi(idx, 0, GameData.levels.size() - 1)
	island_id = GameData.island_for(selected_level)
	visible = true
	island_canvas.set_process(true)
	refresh()
	_ease_in(after_clear)


func open_for_level(current_level_idx: int, focus_level: bool = false, from_title: bool = false) -> void:
	_open_map(current_level_idx, false, from_title)
	if focus_level and GameData.is_island_unlocked(island_id):
		# Inside a puzzle the island should already be in focus on the
		# first frame. Keep the sea-to-island arrival for the title screen.
		_set_zoom(true, not from_title)


func is_zoomed() -> bool:
	return island_canvas.zoomed


func _set_zoom(enabled: bool, immediate: bool = false) -> void:
	island_canvas.set_zoomed(enabled, immediate)
	refresh()


func go_home() -> void:
	if visible and not is_travelling():
		home_requested.emit()


func go_back() -> void:
	if not visible or is_travelling():
		return
	if is_zoomed():
		_set_zoom(false)
	else:
		closed.emit()


func open_after_clear(completed_idx: int, destination_idx: int) -> void:
	_open_map(completed_idx, true)
	_source = selected_level
	_destination = clampi(destination_idx, 0, GameData.levels.size() - 1)
	_elapsed = 0.0
	var local := island_id == GameData.island_for(_destination)
	_duration = TRAIL_TIME if local else SAIL_TIME
	if local:
		_set_zoom(true, true)
	btn_home.disabled = true
	btn_back.disabled = true
	_process(0.0)


func is_travelling() -> bool:
	return _source >= 0


func _end_trip() -> void:
	_source = -1
	_destination = -1
	island_canvas.end_trip()
	lbl_island_title.modulate.a = 1.0
	lbl_island_sub.modulate.a = 1.0
	btn_home.disabled = false
	btn_back.disabled = false


func _process(delta: float) -> void:
	if not is_travelling():
		return
	_elapsed += delta
	var t := 1.0 if GameData.prefs["reduced"] else clampf((_elapsed - DEPARTURE) / _duration, 0.0, 1.0)
	var next_island := GameData.island_for(_destination)
	if t >= 0.5 and selected_level != _destination:
		var changed := island_id != next_island
		selected_level = _destination
		island_id = next_island
		refresh()
		if changed:
			island_previewed.emit(island_id)
	if GameData.prefs["reduced"] or _elapsed >= DEPARTURE + _duration + LANDING:
		_end_trip()
		if not is_zoomed() and GameData.is_island_unlocked(island_id):
			_set_zoom(true)
		return
	if next_island != GameData.island_for(_source):
		var ink := smoothstep(0.0, 0.19, absf(t - 0.5))
		lbl_island_title.modulate.a = ink
		lbl_island_sub.modulate.a = ink
	island_canvas.sample_trip(_source, _destination, t)


func close_picker() -> void:
	_end_trip()
	visible = false
	island_canvas.set_process(false)
	island_canvas.set_zoomed(false, true)


func change_island(delta: int) -> void:
	jump_to_island(posmod(island_id + delta, GameData.islands.size()))


func jump_to_island(target_id: int) -> void:
	var target := clampi(target_id, 0, GameData.islands.size() - 1)
	if is_travelling() or target == island_id:
		return
	if is_zoomed():
		island_canvas.set_zoomed(false)
	var prev := island_id
	island_id = target
	selected_level = island_id * GameData.PER_ISLAND
	AudioManager.play_sfx("menu")
	island_previewed.emit(island_id)
	refresh(signi(island_id - prev))


func navigate_dir(dx: int, dy: int) -> void:
	if is_travelling() or (dx == 0 and dy == 0):
		return
	if not is_zoomed():
		jump_to_island(island_canvas.next_port(Vector2(dx, dy)))
		return
	var next := _next_stop(dx, dy)
	if next == selected_level:
		return
	var step := next - selected_level
	selected_level = next
	AudioManager.play_sfx("step")
	refresh(step)


# Horizontal follows a route and remembers which arm of a fork was visited.
# Up/down can choose a branch at the fork or switch between its two stones.
func _next_stop(dx: int, dy: int) -> int:
	var parents := GameData.route_parents(selected_level)
	var exits := island_canvas.exits_from(selected_level)
	if dx == 0:
		var pair := exits
		if pair.size() < 2 and parents.size() == 1:
			pair = island_canvas.exits_from(parents[0])
		if pair.size() == 2:
			return pair[0] if dy < 0 else pair[1]
		return selected_level
	var choices := exits if dx > 0 else parents
	if choices.is_empty():
		return selected_level
	if choices.size() > 1:
		if _branch_choice.has(choices[0]):
			return _branch_choice[choices[0]]
		if dx < 0 and not GameData.is_cleared(choices[0]) and GameData.is_cleared(choices[1]):
			return choices[1]
	return choices[0]


func confirm_selected() -> void:
	if is_travelling() or not visible:
		return
	if selected_level < 0 or selected_level >= GameData.levels.size():
		return
	# Never let a second click/key during the camera move open a puzzle.
	if island_canvas.zoom_progress != float(is_zoomed()):
		return
	if not GameData.is_island_unlocked(island_id):
		island_canvas.indicate_lock()
		return
	if not is_zoomed():
		_set_zoom(true)
		return
	if not GameData.is_level_unlocked(selected_level):
		island_canvas.indicate_lock()
		return
	AudioManager.play_sfx("pick")
	level_selected.emit(selected_level)


func _refresh_shortcuts() -> void:
	# A second back action at the root would have the same destination.
	btn_back.visible = is_zoomed() or not _back_to_title
	var home_label := GameData.loc("返回首页", "Title screen")
	var home_key := InputGlyphs.glyph("home")
	btn_home.text = (home_key + "  " if InputGlyphs.using_gamepad else "") + home_label
	btn_home.accessibility_name = home_label
	btn_home.tooltip_text = "" if InputGlyphs.using_touch else home_key
	btn_back.tooltip_text = InputGlyphs.glyph("undo") if InputGlyphs.using_gamepad else "Esc"
	if InputGlyphs.using_touch:
		btn_back.tooltip_text = ""
	var prefix := btn_back.tooltip_text + "  " if InputGlyphs.using_gamepad else ""
	btn_back.text = prefix + (GameData.loc("群岛", "Map") if is_zoomed() else GameData.loc("返回", "Back"))
	_fit_header()


func refresh(sail_dir: int = 0) -> void:
	_refresh_shortcuts()
	var accent := Color(String(GameData.get_island(island_id).get("highlight", "#96ffe5")))
	lbl_island_title.text = GameData.island_name(island_id)
	lbl_island_sub.text = GameData.island_motif(island_id)
	lbl_island_sub.add_theme_color_override("font_color", accent)
	island_canvas.accessibility_name = "%s  %02d  %s" % [lbl_island_title.text, selected_level + 1, GameData.level_name(selected_level)]
	island_canvas.set_state(island_id, selected_level, sail_dir)
	if is_zoomed():
		var parents := GameData.route_parents(selected_level)
		if parents.size() == 1:
			var pair := island_canvas.exits_from(parents[0])
			if pair.size() == 2:
				_branch_choice[pair[0]] = selected_level
	if not GameData.is_island_unlocked(island_id):
		lbl_island_sub.text = GameData.loc("每解开一道新谜题，点亮一盏海灯", "Solve a new puzzle to light a lantern")
		lbl_island_sub.add_theme_color_override("font_color", Color("#c4cee1"))
		island_canvas.accessibility_name = lbl_island_title.text + "  " + island_canvas.lock_reason(island_id)
	elif not is_zoomed():
		island_canvas.accessibility_name = lbl_island_title.text + "  " + GameData.loc("放大", "Zoom in")
	elif not GameData.is_level_unlocked(selected_level):
		island_canvas.accessibility_name += "  " + GameData.level_lock_reason(selected_level)
