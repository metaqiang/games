class_name LevelPickerUI
extends Control

## Explore the archipelago, then walk from lamp to lamp on a puzzle grid.
signal level_selected(level_idx: int)
signal closed()
signal location_changed()
signal voyage_started()
signal voyage_finished()
signal island_confirmed()
signal island_previewed(island_idx: int)

const Grid := preload("res://scripts/world/district_lights.gd")

var island_id: int = 0
var selected_level: int = 0

var bg_dim: ColorRect
var island_canvas: IslandMapCanvas
var lbl_island_title: Label
var btn_back: Button
var _return_to_board := false
var _last_landing: Dictionary = {}

var _arrival: Tween
var _crossing: Tween
var _sailing := false
var _next_lamp := -1
var _veil := ColorRect.new()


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
	island_canvas.step_requested.connect(navigate_dir)
	island_canvas.stage_clicked.connect(func(idx: int) -> void:
		if idx == station_level():
			confirm_selected()
	)
	island_canvas.island_clicked.connect(func(id: int) -> void:
		if not is_zoomed():
			jump_to_island(id)
			confirm_selected()
	)
	island_canvas.island_focused.connect(jump_to_island)
	island_canvas.sail_requested.connect(change_island)
	# Rasterize the harbour at the full UI resolution, retaining the
	# half-scale chart coordinates used for text, projection and hit tests.
	var sync_chart := func() -> void:
		var quality := bool(GameData.prefs.graphics_high)
		map_svc.stretch_shrink = 1 if quality else 2
		map_vp.size_2d_override = Vector2i(map_svc.size * 0.5).max(Vector2i.ONE)
		map_vp.size_2d_override_stretch = true
	map_svc.resized.connect(sync_chart)
	visibility_changed.connect(sync_chart)
	map_vp.add_child(island_canvas)
	island_canvas.set_process(false)
	# Visibility does not propagate through a SubViewport. Suspend the
	# little board explicitly when closing the chart or returning to play.
	visibility_changed.connect(func() -> void:
		if is_instance_valid(island_canvas) and not is_visible_in_tree():
			island_canvas.enable_preview(false)
	)

	btn_back = _header_button("Back", go_back)

	var center_vb := VBoxContainer.new()
	add_child(center_vb)
	center_vb.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	center_vb.offset_top = 18
	center_vb.offset_bottom = 84
	center_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_vb.add_theme_constant_override("separation", 0)

	lbl_island_title = Label.new()
	lbl_island_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_island_title.add_theme_font_size_override("font_size", 32)
	lbl_island_title.add_theme_color_override("font_color", Color("#fff0cb"))
	center_vb.add_child(lbl_island_title)

	_veil.name = "SeaMist"
	_veil.color = Color(Grid.DEEP[0], 0.0)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_veil)
	resized.connect(_fit_header)
	_fit_header()


func _header_button(id: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.focus_mode = FOCUS_NONE
	for state: String in ["normal", "hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.add_theme_color_override("font_color", Color("#a9c2d5"))
	button.add_theme_color_override("font_hover_color", Color("#fff0be"))
	button.add_theme_color_override("font_pressed_color", Color("#ffdb89"))
	button.add_theme_font_size_override("font_size", 18)
	button.pressed.connect(action)
	add_child(button)
	return button


func _fit_header() -> void:
	var inset := InputGlyphs.safe_insets(size)
	var height := 58.0 if InputGlyphs.using_touch else 40.0
	btn_back.position = Vector2(32.0 + inset.x, 18.0 + inset.y)
	var font := btn_back.get_theme_font("font")
	var label_width := font.get_string_size(btn_back.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	btn_back.size = Vector2(maxf(112.0, ceilf(label_width) + 8.0), height)
	var heading := lbl_island_title.get_parent() as VBoxContainer
	var gap := maxf(330.0 + maxf(inset.x, inset.z), btn_back.get_rect().end.x + 12.0)
	heading.offset_left = gap
	heading.offset_right = -gap
	heading.offset_top = 12.0 + inset.y
	heading.offset_bottom = 84.0 + inset.y


func _open_map(idx: int, after_clear: bool, from_title: bool = false) -> void:
	_skip_flight()
	_cancel_crossing()
	_return_to_board = not (after_clear or from_title)
	_last_landing.clear()
	island_canvas.set_zoomed(false, true)
	selected_level = clampi(idx, 0, GameData.levels.size() - 1)
	island_id = GameData.island_for(selected_level)
	visible = true
	island_canvas.set_process(true)
	refresh()
	island_canvas.enable_preview(GameData.is_public_demo())
	_ease_in(after_clear)


func open_for_level(current_level_idx: int, focus_level: bool = false, from_title: bool = false) -> void:
	_open_map(current_level_idx, false, from_title)
	if focus_level and GameData.is_island_unlocked(island_id):
		_set_zoom(true, not from_title)


# The save already points to lamp 01. Only the camera travels, so closing
# during the reveal cannot strand the player between the sea and the quay.
func introduce_archipelago() -> void:
	if not visible or not is_zoomed() or GameData.prefs.reduced:
		return
	if _arrival and _arrival.is_valid():
		_arrival.kill()
	scale = Vector2.ONE
	modulate.a = 1.0
	island_canvas.first_flight = true
	_flight(0.0)
	_arrival = create_tween()
	_arrival.tween_method(_flight, 0.0, 2.65, 2.65)
	_arrival.tween_callback(_land_camera)


func _flight(t: float) -> void:
	if GameData.prefs.reduced:
		t = 2.65
	_veil.color = Color(Grid.DEEP[0], 1.0 - smoothstep(0.0, 0.72, t))
	var zoom := smoothstep(1.30, 2.65, t)
	island_canvas._zoom_phase = clampf((t - 1.30) / 1.35, 0.0, 1.0)
	island_canvas.zoom_progress = zoom
	lbl_island_title.modulate.a = smoothstep(0.63, 0.92, zoom)
	btn_back.modulate.a = lbl_island_title.modulate.a
	island_canvas.queue_redraw()


func _land_camera() -> void:
	_flight(2.65)
	island_canvas.first_flight = false


func _skip_flight() -> bool:
	if not island_canvas.first_flight:
		return false
	if _arrival and _arrival.is_valid():
		_arrival.kill()
	_land_camera()
	return true


func is_zoomed() -> bool:
	return island_canvas.zoomed


func _set_zoom(enabled: bool, immediate: bool = false) -> void:
	island_canvas.set_zoomed(enabled, immediate)
	refresh()


func station_level() -> int:
	return island_canvas.station_level()


# Level is the last visited lamp, including while the cat is on a plain
# slab. The sea chart saves the highlighted island separately from home.
func _lamp_snapshot(idx: int) -> Dictionary:
	var lamp := island_canvas.lamp_cell(idx)
	return {"level": idx, "zoom": true, "x": lamp.x, "y": lamp.y}


func snapshot() -> Dictionary:
	# A close during a chapter voyage resumes at its destination. The
	# puzzle checkpoint is independent, so this cannot unlock a stop.
	if _next_lamp >= 0:
		return _lamp_snapshot(_next_lamp)
	if not is_zoomed() and not _last_landing.is_empty():
		var map := _last_landing.duplicate()
		map["level"] = selected_level
		map["home"] = _last_landing.level
		map["zoom"] = false
		return map
	var at := island_canvas.safe_cell() if is_zoomed() else island_canvas.lamp_cell(selected_level)
	return {"level": selected_level, "zoom": is_zoomed(), "x": at.x, "y": at.y}


func restore_position(data: Dictionary) -> void:
	_cancel_crossing()
	var level := clampi(int(data.get("level", selected_level)), 0, GameData.levels.size() - 1)
	var home := level
	if typeof(data.get("home")) in [TYPE_FLOAT, TYPE_INT] and is_finite(data.home):
		home = clampi(int(data.home), 0, GameData.levels.size() - 1)
	var valid_home := GameData.is_in_edition(home) and GameData.is_island_unlocked(GameData.island_for(home))
	if not valid_home:
		home = 0
	# The highlighted shore can belong to the full game. Only the
	# separately saved home lamp determines where the cat can stand.
	var id := GameData.island_for(level)
	var zoom := bool(data.get("zoom", true)) and GameData.is_island_unlocked(id)
	var at := island_canvas.lamp_cell(level if zoom else home)
	if zoom or valid_home:
		at = Vector2i(int(data.get("x", at.x)), int(data.get("y", at.y)))
	island_canvas.set_zoomed(false, true)
	_last_landing = {"level": home, "zoom": true, "x": at.x, "y": at.y}
	if zoom:
		_land_on(level, at, true)
	else:
		island_id = id
		selected_level = level
		refresh()


func _land_on(level: int, at: Vector2i, immediate := false) -> void:
	island_id = GameData.island_for(level)
	selected_level = level
	refresh()
	island_canvas.set_zoomed(true, immediate)
	island_canvas.stand(at)
	if station_level() >= 0:
		selected_level = station_level()
	refresh()


func return_to_island() -> void:
	if not visible or is_zoomed():
		return
	var last := selected_level if _last_landing.is_empty() else int(_last_landing.level)
	var at := island_canvas.lamp_cell(last)
	if not _last_landing.is_empty():
		at = Vector2i(_last_landing.x, _last_landing.y)
	if not GameData.is_island_unlocked(GameData.island_for(last)):
		last = 0
		at = island_canvas.lamp_cell(last)
	var previous := island_id
	_land_on(last, at)
	if previous != island_id:
		island_previewed.emit(island_id)
	location_changed.emit()


func go_back() -> void:
	_skip_flight()
	if not visible:
		return
	if is_zoomed():
		_cancel_crossing()
		_last_landing = snapshot()
		_set_zoom(false)
		location_changed.emit()
	elif _return_to_board:
		closed.emit()
	else:
		return_to_island()


func open_after_clear(completed_idx: int, first: bool = false) -> void:
	if not GameData.is_in_edition(completed_idx):
		return
	_open_map(completed_idx, true)
	_set_zoom(true, true)
	if not first:
		return
	island_canvas.kindle(completed_idx)
	var trip := _next_voyage(completed_idx)
	if not trip.is_empty():
		_begin_voyage(trip.level, trip.course)


# Window close during celebration, before the chart is visible.
func chart_after_clear(completed_idx: int) -> Dictionary:
	var trip := _next_voyage(completed_idx)
	return {} if trip.is_empty() else _lamp_snapshot(trip.level)


func _next_voyage(completed_idx: int) -> Dictionary:
	if not GameData.is_in_edition(completed_idx) or not GameData.is_cleared(completed_idx):
		return {}
	var origin := GameData.island_for(completed_idx)
	# A fork can be left unfinished when the player reaches the far lamp.
	# Both leaving there and later collecting the last light are milestones.
	if completed_idx % GameData.PER_ISLAND != GameData.PER_ISLAND - 1 \
			and GameData.island_cleared_count(origin) != GameData.PER_ISLAND:
		return {}
	# Use chart order, not save IDs. The second island is internally 2.
	for chapter in range(GameData.island_number(origin), GameData.CHAPTERS.size()):
		var port: int = GameData.CHAPTERS[chapter]
		if not GameData.is_in_edition(port * GameData.PER_ISLAND) or not GameData.is_island_unlocked(port):
			continue
		var course := island_canvas.course_to(origin, port)
		if course.is_empty():
			continue
		for stop in GameData.PER_ISLAND:
			var idx := port * GameData.PER_ISLAND + stop
			if not GameData.is_cleared(idx) and GameData.is_level_unlocked(idx):
				return {"level": idx, "course": course}
	return {}


func _begin_voyage(level: int, course: Array[int]) -> void:
	_next_lamp = level
	_sailing = true
	voyage_started.emit()
	if GameData.prefs.reduced:
		_land_voyage()
		_finish_crossing()
		return
	island_canvas.voyage = course
	var legs := float(course.size() - 1)
	_crossing = create_tween()
	_crossing.tween_interval(0.56) # Let the wick catch before drawing back.
	_crossing.tween_method(_voyage_zoom, 1.0, 0.0, 0.55)
	_crossing.tween_property(island_canvas, "voyage_progress", legs, 0.38 + 0.23 * legs)
	_crossing.tween_callback(_land_voyage)
	_crossing.tween_method(_voyage_zoom, 0.0, 1.0, 0.60)
	_crossing.tween_callback(_finish_crossing)


func _voyage_zoom(t: float) -> void:
	island_canvas._zoom_phase = t
	island_canvas.zoom_progress = smoothstep(0.0, 1.0, t)
	lbl_island_title.modulate.a = smoothstep(0.60, 0.90, island_canvas.zoom_progress)
	btn_back.modulate.a = lbl_island_title.modulate.a
	island_canvas.queue_redraw()


func _land_voyage() -> void:
	if selected_level == _next_lamp:
		return
	_land_on(_next_lamp, island_canvas.lamp_cell(_next_lamp))
	island_previewed.emit(island_id)
	location_changed.emit()


func close_picker() -> void:
	_skip_flight()
	_cancel_crossing()
	visible = false
	island_canvas.set_process(false)
	island_canvas.set_zoomed(false, true)


func change_island(delta: int) -> void:
	var chapter: int = GameData.CHAPTERS.find(island_id)
	# Shoulder buttons cycle through the included chapters. Directional
	# navigation still lets players inspect every locked harbour.
	for step in range(1, GameData.CHAPTERS.size() + 1):
		var id: int = GameData.CHAPTERS[posmod(chapter + delta * step, GameData.CHAPTERS.size())]
		if GameData.is_in_edition(id * GameData.PER_ISLAND):
			jump_to_island(id)
			return


func jump_to_island(target_id: int) -> void:
	_skip_flight()
	var target := clampi(target_id, 0, GameData.islands.size() - 1)
	if sailing() or target == island_id:
		return
	if is_zoomed():
		_last_landing = snapshot()
		island_canvas.set_zoomed(false)
	var prev := island_id
	island_id = target
	selected_level = island_id * GameData.PER_ISLAND
	AudioManager.play_sfx("menu")
	island_previewed.emit(island_id)
	refresh(signi(island_id - prev))
	location_changed.emit()


func navigate_dir(dx: int, dy: int) -> void:
	if _skip_flight():
		return
	if not visible or sailing() or (dx == 0 and dy == 0):
		return
	if not is_zoomed():
		jump_to_island(island_canvas.next_port(Vector2(dx, dy)))
		return
	if not island_canvas.step(Vector2i(dx, dy)):
		return
	if station_level() >= 0:
		selected_level = station_level()
	AudioManager.play_sfx("step")
	if island_canvas.at_departure():
		_cross_to(island_canvas.pier_destination())
		return
	refresh()
	location_changed.emit()


func sailing() -> bool:
	return _sailing


func _cross_to(id: int) -> void:
	var heading := (IslandMapCanvas.HARBOURS[id] - IslandMapCanvas.HARBOURS[island_id]).normalized()
	_sailing = true
	voyage_started.emit()
	if GameData.prefs.reduced:
		_arrive(id)
		_finish_crossing()
		return
	_crossing = create_tween()
	_crossing.tween_interval(IslandMapCanvas.WALK_TIME)
	_crossing.tween_method(_mist.bind(heading), 0.0, 1.0, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_crossing.tween_callback(_arrive.bind(id))
	_crossing.tween_method(_mist.bind(-heading), 1.0, 0.0, 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_crossing.tween_callback(_finish_crossing)


func _mist(t: float, heading: Vector2) -> void:
	island_canvas.drift = heading * (54.0 * t)
	# Both ends of a crossing meet on the same blue channel at full cover.
	var district := int(GameData.get_island(island_id).previous_id)
	var mist := Grid.DEEP[district].lerp(Grid.DEEP[0], smoothstep(0.12, 0.98, t))
	_veil.color = Color(mist, smoothstep(0.0, 0.92, t))


func _arrive(id: int) -> void:
	# Never commit a checkpoint on the departure trigger. Wait until the
	# avatar and selection both refer to the far shore, then save once.
	if not GameData.is_island_unlocked(id):
		_back_from_tip()
		return
	var at := island_canvas.landing(id, island_id)
	_last_landing.clear()
	_land_on(id * GameData.PER_ISLAND, at, true)
	AudioManager.play_sfx("menu")
	island_previewed.emit(island_id)
	location_changed.emit()


func _back_from_tip() -> void:
	if island_canvas.at_departure():
		island_canvas.stand(island_canvas.cell)
		refresh()


func _cancel_crossing() -> void:
	if not sailing():
		return
	if _crossing and _crossing.is_valid():
		_crossing.kill()
	_back_from_tip()
	_finish_crossing()


func _finish_crossing() -> void:
	_next_lamp = -1
	island_canvas.voyage.clear()
	island_canvas.voyage_progress = 0.0
	lbl_island_title.modulate.a = 1.0
	btn_back.modulate.a = 1.0
	_mist(0.0, Vector2.ZERO)
	_sailing = false
	voyage_finished.emit()


func confirm_selected() -> void:
	if _skip_flight():
		return
	if _next_lamp >= 0:
		# A single confirm may finish the journey, never enter the puzzle.
		_crossing.kill()
		_land_voyage()
		_voyage_zoom(1.0)
		_finish_crossing()
		return
	if not visible or sailing():
		return
	if selected_level < 0 or selected_level >= GameData.levels.size():
		return
	# Never let a second click/key during the camera move open a puzzle.
	if island_canvas.zoom_progress != float(is_zoomed()):
		return
	if not GameData.is_in_edition(selected_level) or not GameData.is_island_unlocked(island_id):
		island_canvas.indicate_lock()
		return
	if not is_zoomed():
		island_confirmed.emit()
		if not _last_landing.is_empty() and GameData.island_for(_last_landing.level) == island_id:
			return_to_island()
		else:
			_set_zoom(true)
			location_changed.emit()
		return
	if station_level() != selected_level:
		return
	if not GameData.is_level_unlocked(selected_level):
		island_canvas.indicate_lock()
		return
	AudioManager.play_sfx("pick")
	level_selected.emit(selected_level)


func _refresh_shortcuts() -> void:
	# Confirming a harbour on the overview already returns to that island.
	btn_back.visible = is_zoomed()
	btn_back.tooltip_text = InputGlyphs.glyph("menu") if is_zoomed() and not InputGlyphs.using_touch else ""
	var prefix := "" if btn_back.tooltip_text.is_empty() else "[" + btn_back.tooltip_text + "]  "
	btn_back.text = prefix + GameData.loc("群岛", "Map") if is_zoomed() else ""
	_fit_header()


func refresh(sail_dir: int = 0) -> void:
	_refresh_shortcuts()
	lbl_island_title.visible = is_zoomed()
	lbl_island_title.text = GameData.island_name(island_id)
	island_canvas.set_state(island_id, selected_level, sail_dir)
	if not GameData.is_island_unlocked(island_id):
		island_canvas.accessibility_name = lbl_island_title.text + "  " + GameData.island_lock_reason(island_id)
		if GameData.is_public_demo() and not is_zoomed() and not GameData.is_in_edition(island_id * GameData.PER_ISLAND):
			island_canvas.accessibility_name += "  " + GameData.preview_title(island_id)
	elif not is_zoomed():
		island_canvas.accessibility_name = lbl_island_title.text + "  " + GameData.loc("放大", "Zoom in")
	elif island_canvas.pier_destination() >= 0:
		var id := island_canvas.pier_destination()
		island_canvas.accessibility_name = GameData.island_name(id)
		if not GameData.is_island_unlocked(id):
			island_canvas.accessibility_name += "  " + GameData.island_lock_reason(id)
	elif station_level() < 0:
		island_canvas.accessibility_name = lbl_island_title.text
	else:
		island_canvas.accessibility_name = "%s  %02d  %s" % [lbl_island_title.text, GameData.level_number(selected_level), GameData.level_name(selected_level)]
		if not GameData.is_level_unlocked(selected_level):
			island_canvas.accessibility_name += "  " + GameData.level_lock_reason(selected_level)
		elif GameData.is_cleared(selected_level):
			island_canvas.accessibility_name += GameData.loc("  ·  已解开", "  ·  Solved")
