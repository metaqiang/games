extends Node

## Exercise the real controls in isolation through tools/studio/native_check.py.
var menus := ModalManager.new()
var picker := LevelPickerUI.new()
var failures := 0
var checks := 0
var picked := -1


func _check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 12:
			printerr("FAIL: ", detail)


func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var viewport := get_viewport().get_visible_rect()
	if menus.is_open():
		var rect := menus.card.get_global_rect()
		_check(viewport.encloses(rect), "Card clipped: %s %s" % [menus.current_modal, rect])
		_check(rect.get_center().distance_to(viewport.get_center()) < 1.5, "Card is off-centre")
		_check(get_viewport().gui_get_focus_owner() in menus._focus_buttons, "Modal lost focus")
		for child in menus.content_vb.find_children("*", "Control", true, false):
			_check(rect.encloses(child.get_global_rect()), "Clipped control: %s" % child.name)


func _button(id: String) -> Button:
	return menus.content_vb.find_child(id, true, false) as Button


func _activate(id: String) -> void:
	_button(id).grab_focus()
	menus.confirm_focused()


func _ready() -> void:
	if DisplayServer.get_name() != "headless" or not OS.get_user_data_dir().get_file().begins_with("qa-"):
		printerr("Run via tools/studio/native_check.py in an isolated save directory.")
		get_tree().quit(1)
		return
	var original := GameData.prefs.duplicate(true)
	GameData.prefs["reduced"] = true
	GameData.prefs["record"] = {}
	GameData.prefs["level"] = 0
	GameData.prefs["started"] = false
	var clean := GameData.prefs.duplicate(true)
	add_child(menus)
	add_child(picker)
	picker.level_selected.connect(func(i: int) -> void: picked = i)
	menus.action_triggered.connect(func(action: String) -> void:
		if action in ["settings", "help", "achievements"]:
			menus.open_modal(action, 0)
		elif action == "hint_strategy":
			menus.open_modal("strategy", 0)
	)
	for language in ["zh", "en"]:
		GameData.prefs["lang"] = language
		for window in [Vector2i(1280, 720), Vector2i(1600, 1000), Vector2i(2520, 1080)]:
			get_window().size = window
			await _check_modals()
			await _check_islands()
	_check_map_order()
	_check_migration(clean)
	await _check_progression()
	GameData.prefs = clean.duplicate(true)
	await _check_title()
	await _check_trip()
	var suite: Node = preload("res://tests/test_profile.gd").new()
	add_child(suite)
	failures += await suite.verify()
	suite.queue_free()
	GameData.prefs = original
	GameData.save_progress()
	print("Menu checks %d, failures %d" % [checks, failures])
	if failures == 0:
		print("MENU CHECK PASSED")
	get_tree().quit(0 if not failures else 1)


func _check_modals() -> void:
	menus.open_modal("pause", 0)
	await _settle()
	_check(menus._focused_name() == "close", "Resume needs initial focus")
	_check(_button("toggle_lang") == null and _button("title") != null, "Unexpected pause actions")
	_activate("settings")
	await _settle()
	_check(menus._focused_name() == "master_vol", "Volume should have initial focus")
	var original_lang := String(GameData.prefs.lang)
	_activate("language")
	await _settle()
	_check(menus._focused_name() == "lang_" + original_lang, "Language chooser lost selection")
	_activate("lang_" + ("en" if original_lang == "zh" else "zh"))
	await _settle()
	_check(menus._focused_name() == "language", "Language switch lost focus")
	_activate("language")
	_activate("lang_" + original_lang)
	_activate("ambient")
	await _settle()
	_check(menus._focused_name() == "ambient", "Toggle lost focus")
	_check(_button("orbit_camera") == null, "Obsolete lighting mode still available")
	_activate("reduced")
	_check(not GameData.prefs.reduced and menus._focused_name() == "reduced", "Reduced motion lost focus")
	menus.cycle_focus(1)
	_check(menus._focused_name() == "fullscreen", "Controller cannot reach fullscreen")
	_check(not GameData.store.read(GameData.Store.SETTINGS).has("orbit_camera"), "Obsolete rotation mode saved")
	_check(not GameData.store.read(GameData.Store.PROGRESS).has("orbit_camera"), "Cloud slot contains camera preference")
	_activate("reduced")
	_check(GameData.prefs.reduced, "Could not restore reduced motion")
	menus.cycle_focus(1)
	_check(menus._focused_name() == "fullscreen", "Reduced motion changed settings navigation")
	menus.go_back()
	await _settle()
	_check(menus._focused_name() == "settings", "Return lost settings focus")
	_activate("help")
	for page in 4:
		await _settle()
		_check(menus._help_page == page, "Help page mismatch")
		_activate("next_page")
	menus.go_back()
	_check(menus._focused_name() == "help", "Return lost help focus")
	_activate("achievements")
	for page: int in 2:
		await _settle()
		_check(menus._help_page == page, "Achievement page")
		_activate("next_page")
	menus.go_back()
	_check(menus._focused_name() == "achievements", "Return lost achievement focus")
	menus.close_modal()
	menus.open_modal("hint", 0)
	await _settle()
	_activate("hint_strategy")
	await _settle()
	menus.go_back()
	_check(menus._focused_name() == "hint_strategy", "Return lost clue focus")
	menus.close_modal()
	var slide := StageTransition.new()
	add_child(slide)
	for i in GameData.levels.size():
		slide.introduce(i)
		_check(slide.heading == GameData.level_name(i) and not slide.heading.is_empty(), "Wrong title")
		_check(slide.caption == (GameData.loc("第 %02d 关", "LEVEL %02d") % (i + 1)), "Wrong number")
		_check(slide._width(slide.heading, slide._title_size, slide._tracking()) < get_viewport().get_visible_rect().size.x - 80, "Title clipped")
		var loaded := 0
		for frame in 70:
			if slide.advance(1.0/30.0) == StageTransition.Event.LOAD_BOARD:
				loaded += 1
				_check(is_equal_approx(slide.cover(), 1.0), "Exposed a board during loading")
		_check(loaded == 1 and not slide.visible, "Opening did not finish")
	slide.celebrate(4, true)
	_check(slide.caption.contains(GameData.island_resident(0)), "Missing returning island resident")
	_check(not slide.heading.contains("★") and not slide.heading.contains("步"), "Unexpected grade")
	slide.queue_free()


func _check_islands() -> void:
	GameData.developer_mode = true
	picked = -1
	picker.open_for_level(99)
	picker.confirm_selected()
	_check(picker.is_zoomed() and picked == -1, "Map launched a level before zooming")
	picker.confirm_selected()
	_check(picked == 99, "Last level unavailable")
	await _settle()
	var rect := get_viewport().get_visible_rect()
	var back := picker.btn_back.get_global_rect()
	var title := picker.lbl_island_title.get_global_rect()
	var subtitle := picker.lbl_island_sub.get_global_rect()
	var home := picker.btn_home.get_global_rect()
	_check(picker.find_children("*", "Button", true, false).size() == 2, "Map needs Home and Back")
	_check(picker.btn_home.visible and rect.encloses(home) and not home.intersects(back) and not home.intersects(title), "Home clipped or overlaps island header")
	_check(absf(title.get_center().x - rect.get_center().x) <= 1, "Header off-centre")
	_check(absf(subtitle.get_center().x - rect.get_center().x) <= 1, "Motif off-centre")
	_check(rect.encloses(back) and not back.intersects(title), "Clipped map header")
	for island in GameData.islands.size():
		picker.change_island(1)
		await get_tree().process_frame
		_check(picker.island_id == island and picker.selected_level == island * GameData.PER_ISLAND, "Island skip")
		_check(picker.lbl_island_title.text == GameData.island_name(island), "Stale island title")
		_check(picker.btn_back.get_global_rect() == back, "Back button moved")
		_check(picker.btn_home.get_global_rect() == home and picker.btn_home.visible, "Home moved while sailing")
		_check(picker.lbl_island_title.get_global_rect() == title and picker.lbl_island_sub.get_global_rect() == subtitle, "Map header moved")
	picker.jump_to_island(0)
	picker.confirm_selected()
	picker.navigate_dir(1, 0)
	picker.confirm_selected()
	_check(picked == 1, "Island selection mismatch")
	picker.close_picker()
	GameData.developer_mode = false


func _check_map_order() -> void:
	GameData.developer_mode = true
	var canvas := picker.island_canvas
	picker.open_for_level(0)
	for island in GameData.islands.size():
		picker.jump_to_island(island)
		picker.confirm_selected()
		_check(picker.is_zoomed(), "No local route")
		var path: Array[Vector2] = canvas._chart_data(island).path
		_check(path.size() == GameData.PER_ISLAND, "Missing stops on island %d" % island)
		var first := island * GameData.PER_ISLAND
		for stop in path.size():
			_check(picker.selected_level == first + stop, "Directional input skipped a stop")
			var parents := GameData.route_parents(first + stop)
			for idx in parents:
				var start := path[idx - first]
				var end := path[stop]
				var midway := canvas._trail_point(start, end, idx - first, 0.5)
				_check(start.x < midway.x and midway.x < end.x, "Trail runs backwards on island %d" % island)
			var upper := (stop == 1 and island > 0) or stop == 6
			if upper:
				_check(path[stop].y < path[stop + 1].y, "Fork points down to a higher stop")
				picker.navigate_dir(0, 1)
			else:
				picker.navigate_dir(1, 0)
		_check(picker.island_id == island and picker.selected_level == (island + 1) * GameData.PER_ISLAND - 1, "Local route crossed the sea")
	picker.close_picker()
	GameData.developer_mode = false


func _legacy_save(raw: Dictionary) -> void:
	var file := FileAccess.open(GameData.SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(raw))
	file.close()
	GameData.load_save()


func _check_migration(clean: Dictionary) -> void:
	var previous := GameData._settings()
	previous["orbit_camera"] = false
	previous["master_vol"] = 0.35
	previous["reduced"] = false
	_check(GameData.store.write(GameData.Store.SETTINGS, previous), "Cannot load legacy camera preferences")
	GameData.load_save()
	_check(not GameData.prefs.has("orbit_camera") and GameData.prefs.master_vol == 0.35 and not GameData.save_failed, "Previous device settings failed migration")
	GameData.prefs = clean.duplicate(true)
	GameData.save_progress()
	# Simulate an actual checksummed eight-per-island save. Retained slot 04
	# becomes 02, 03 is a zero-move win and 08 is archived, not reassigned.
	var old := {"format": 2, "progression_version": 1, "level": 3, "started": true, "legacy_island": 2,
		"record": {"2": true, "7": true}, "bests": {"2": 0, "7": 4}, "best_stars": {"2": 3, "7": 2},
		"session": {"level": 3, "layout": GameData.Store.signature(GameData.get_level(1)), "moves": "U"},
		"achievements": {"FIRST_CLEAR": true}}
	old = JSON.parse_string(JSON.stringify(old))
	old.checksum = JSON.stringify(old).sha256_text()
	_legacy_save(old)
	for attempt in 2:
		_check(GameData.resume_level() == 1 and not GameData.restore_session(1).is_empty(), "Lost relocated checkpoint")
		_check(GameData.is_cleared(2) and GameData.cleared_count() == 1, "Old completion not retained")
		_check(GameData.prefs.retired.get("7", false) == true, "Removed level not archived")
		_check(not GameData.prefs.has("bests") and not GameData.prefs.has("best_stars"), "Kept old grades")
		GameData.load_save()
	_legacy_save({"level": 41, "record": {"41": true}, "bests": {"41": 5}, "best_stars": {"41": 3}})
	_check(GameData.prefs.retired.has("41") and not GameData.is_cleared(51), "Replaced mirror solved an echo puzzle")
	_legacy_save({"level": 9, "record": {"2": true, "50": true}, "bests": {"2": 5, "50": 1, "79": 0}})
	_check(GameData.is_cleared(2) and not GameData.is_cleared(99), "Legacy placeholder counted")
	GameData.prefs = clean.duplicate(true)
	GameData.load_save()
	_check(GameData.is_cleared(2), "Migration not persisted")
	_legacy_save({"level": 48, "record": {}, "bests": {}})
	_check(GameData.prefs.level == 60 and GameData.resume_level() == 0, "Legacy visit or lock lost")
	GameData.prefs = clean.duplicate(true)
	GameData.save_progress()


func _check_shadow_lesson(main: Node) -> void:
	var hud: HudOverlay = main.hud
	var lang: String = GameData.prefs.lang
	for language in ["zh", "en"]:
		GameData.prefs.lang = language
		for idx in [1, 2, 3]:
			main.start_level(idx)
			var h := 1 if idx == 1 else 2
			if language == "zh":
				_check(hud.lbl_banner.get_theme_font_size("font_size") == 28, "Height readout should use the large lesson font")
			_check(hud._lesson_landed and hud._lesson_height == h, "Missing starting water shadow")
			_check(hud.lbl_banner.text.count(str(h)) == 2, "Height and distance must both be visible")
			_check(hud._lesson_origin.x > hud.flank_left_btn.get_rect().end.x, "Diagram covers turn key")
			for label: Label in [hud.lbl_banner, hud.lbl_subtitle]:
				var font := label.get_theme_font("font")
				var width := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
				_check(width <= label.size.x and label.get_rect().end.x < (hud.flank_right_btn.position.x if label == hud.lbl_banner else hud.size.x - 14.0), "Height lesson clipped: " + label.text)
	GameData.prefs.lang = lang
	main.start_level(1)
	var crystal := (main.board_outer as BoardRenderer3D)._water_node
	var water: Vector2 = main.camera_rig.camera.unproject_position(crystal.global_position + Vector3.UP * 0.5) * main.pixel_container.scale
	var tip := hud.lbl_subtitle.get_rect()
	_check(hud.lbl_subtitle.visible and absf(tip.get_center().x - water.x) < 3.0 and tip.end.y < water.y and water.y - tip.end.y < 140.0, "L2 cue must be just above the crystal")
	main.execute_world_key("U")
	_finish_action(main)
	_check(not hud.lbl_subtitle.visible and hud.lbl_banner.visible, "L2 first fire push should retire only the action cue")
	main.undo_move()
	_finish_action(main)
	_check(hud.lbl_subtitle.visible and hud.lbl_subtitle.get_rect() == tip, "Undo first push must restore L2 cue")
	main.execute_world_key("Q")
	_finish_action(main)
	_check(hud._lesson_height == 1 and not hud._lesson_landed, "A ledge at the crystal’s own height must not catch its shadow")
	main.undo_move()
	_finish_action(main)
	_check(hud._lesson_landed, "Undo must restore the one-tile pool")
	hud.show_notice("test")
	_check(hud._lesson_height == -1 and not hud.lbl_subtitle.visible and hud.lbl_banner.text == "test", "Lesson hides notice")
	hud.clear_notice()
	_check(hud._lesson_height == 1, "Lesson missing after notice")
	hud.update_hud(1, main.state, 0, true)
	_check(hud._lesson_height == -1 and not hud.lbl_subtitle.visible, "Lesson covers replay")
	# Pushing right keeps the crystal two high, but the adjacent
	# step now receives the shadow one level down and one tile away.
	main.start_level(2)
	var cue := hud.lbl_subtitle.text
	for key in "UR":
		main.execute_world_key(key)
		_finish_action(main)
	_check(main.state.steps == 2 and hud._lesson_height == 2 and hud._lesson_landed and hud._lesson_reach == 1, "L3 right push should land on step 1")
	_check(hud.lbl_subtitle.visible and not hud.lbl_subtitle.text.is_empty() and hud.lbl_subtitle.text != cue, "L3 step landing needs an explanation")
	for language: String in GameData.Store.LANGUAGE_NAMES:
		GameData.prefs.lang = language
		hud._on_device_changed(InputGlyphs.using_gamepad, InputGlyphs.pad_style)
		var label := hud.lbl_subtitle
		var font := label.get_theme_font("font")
		var width := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
		_check(hud.flank_left_btn.coach > 0.0 and hud.flank_right_btn.coach > 0.0 and not hud._turn_prompt(), "L3 needs both keys and the step hint")
		_check(width <= label.size.x and label.get_rect().end.x <= hud.size.x - 14.0, "Step explanation clipped: " + label.text)
	GameData.prefs.lang = lang
	main.undo_move()
	_finish_action(main)
	_check(hud._lesson_landed and hud.lbl_subtitle.text == cue, "L3 undo must restore the landing and cue")
	main.start_level(3)
	for key in "RUUERQ":
		main.execute_world_key(key)
		_finish_action(main)
	_check(main.state.view == 0 and hud._lesson_height == 2 and hud._lesson_landed, "Missing long shadow before drop")
	main.execute_world_key("R")
	for tick in 60:
		if main._cur_phase.get("type") == "link":
			break
		main._process(1.0 / 60.0)
	_check(main._busy and hud._lesson_height == 1 and hud._lesson_landed, "Do not wait for the last flame before updating reach")
	if main._cur_phase.get("type") == "link":
		var wave: Dictionary = main._cur_phase.op.frame.waves[0]
		_check(wave.shadow and wave.meet == null and wave.to == 42, "Short shadow must land directly on a flame")
	_finish_action(main)
	_check(main.state.steps == 7 and hud._lesson_height == 1 and hud._lesson_landed, "Dropping should shorten the shadow")
	main.undo_move()
	_finish_action(main)
	_check(main.state.steps == 6 and hud._lesson_height == 2 and hud._lesson_landed, "Undo did not restore the high perch")
	main.start_level(4)
	_check(hud._lesson_height == -1 and not hud.lbl_subtitle.visible, "Leave L5 for the player to solve")


func _check_turn_lesson(main: Node) -> void:
	var hud: HudOverlay = main.hud
	var lang: String = GameData.prefs.lang
	var pad := InputGlyphs.using_gamepad
	var touch := InputGlyphs.using_touch
	var style := InputGlyphs.pad_style
	main.start_level(2)
	for language: String in GameData.Store.LANGUAGE_NAMES:
		GameData.prefs.lang = language
		for device: String in ["keyboard", "xbox", "ps", "nintendo", "touch"]:
			InputGlyphs.using_gamepad = device in ["xbox", "ps", "nintendo"]
			InputGlyphs.using_touch = device == "touch"
			InputGlyphs.pad_style = device if InputGlyphs.using_gamepad else style
			hud._on_device_changed(InputGlyphs.using_gamepad, InputGlyphs.pad_style)
			var heading := hud.lbl_subtitle
			var left := hud.flank_left_btn
			var right := hud.flank_right_btn
			_check(hud._turn_prompt() and heading.visible and heading.get_rect().end.y < hud.lbl_banner.position.y, "Turn caption must stay near the crystal")
			if InputGlyphs.using_touch:
				_check(heading.text == GameData.loc("点任一箭头旋转棋盘", "Tap either arrow to rotate the board"), "Wrong touch cue")
			else:
				for key: String in [left.shortcut_label, right.shortcut_label]:
					_check(not key.is_empty() and heading.text.contains(key), "Turn prompt disagrees with key: " + key)
			_check(hud._lesson_origin.x >= left.get_rect().end.x + 8.0, "Turn key covers shadow diagram")
			for label: Label in [heading, hud.lbl_banner]:
				var font := label.get_theme_font("font")
				var width := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
				_check(width <= label.size.x and label.get_rect().end.x <= (right.position.x - 8.0 if label == hud.lbl_banner else hud.size.x - 14.0), "Turn prompt clipped: " + label.text)
	GameData.prefs.lang = lang
	InputGlyphs.using_gamepad = pad
	InputGlyphs.using_touch = touch
	InputGlyphs.pad_style = style
	hud._on_device_changed(pad, style)
	var reduced := bool(GameData.prefs.reduced)
	var bounds := hud.flank_left_btn.get_rect()
	GameData.prefs.reduced = false
	hud._process(0.8)
	var low := hud.flank_left_btn.coach
	hud._process(0.8)
	_check(low > 0.0 and low < hud.flank_left_btn.coach and hud.flank_left_btn.coach == hud.flank_right_btn.coach, "Q and E should pulse together")
	GameData.prefs.reduced = true
	hud._process(0.8)
	_check(hud.flank_left_btn.coach == 1.0 and hud.flank_right_btn.coach == 1.0, "Reduced motion should keep both keys steady")
	_check(bounds == hud.flank_left_btn.get_rect(), "Key pulsing moved the button")
	GameData.prefs.reduced = reduced
	hud.show_notice("test")
	_check(not hud._turn_prompt(), "Turn lesson obscures a notice")
	hud.clear_notice()
	_check(hud._turn_prompt(), "Missing turn prompt after notice")
	main.execute_world_key("E")
	_finish_action(main)
	_check(not hud._turn_prompt() and hud.flank_left_btn.coach == 0.0, "Turn prompt lingered after E")
	main.undo_move()
	_finish_action(main)
	_check(not hud._turn_prompt(), "Undo revived the tutorial")


# L4 is about dropping one level. Camera inspection is optional and must
# never compete with the water-shadow cue, even after a device change.
func _check_drop_lesson(main: Node) -> void:
	var hud: HudOverlay = main.hud
	var lang: String = GameData.prefs.lang
	var pad := InputGlyphs.using_gamepad
	var touch := InputGlyphs.using_touch
	main.start_level(3)
	for language: String in GameData.Store.LANGUAGE_NAMES:
		GameData.prefs.lang = language
		for device: String in ["pad", "touch", "mouse"]:
			InputGlyphs.using_gamepad = device == "pad"
			InputGlyphs.using_touch = device == "touch"
			hud._on_device_changed(InputGlyphs.using_gamepad, InputGlyphs.pad_style)
			_check(hud.lbl_subtitle.visible and hud.lbl_subtitle.text == GameData.level_cue(3), "Missing L4 drop cue " + language)
			_check(hud.lbl_banner.visible and hud._lesson_height == 2 and hud._lesson_reach == 2, "L4 height readout lost")
			for node in hud.get_children():
				if node is Label and node.visible:
					_check(node in [hud.lbl_banner, hud.lbl_subtitle], "Unrelated prompt during L4: " + node.text)
	GameData.prefs.lang = lang
	InputGlyphs.using_gamepad = pad
	InputGlyphs.using_touch = touch
	hud._on_device_changed(pad, InputGlyphs.pad_style)
	hud.show_notice("test")
	_check(not hud.lbl_subtitle.visible and hud.lbl_banner.text == "test", "L4 cue covers notice")
	hud.clear_notice()
	main.camera_rig.adjust_zoom(-0.30)
	main.camera_rig._process(0.1)
	_check(hud.lbl_subtitle.visible and hud.lbl_banner.visible, "Zoom hid L4 cue")
	main.camera_rig.inspect(1)
	main.camera_rig.recenter()
	_check(hud.lbl_subtitle.text == GameData.level_cue(3) and main.state.steps == 0, "Inspection changed the L4 lesson")


func _check_progression() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.set_process(false)
	for window in [Vector2i(1280, 960), Vector2i(1280, 720), Vector2i(1600, 1000), Vector2i(2520, 1080)]:
		get_window().size = window
		await _settle()
		var map: Rect2 = main.hud.pip_frame.get_rect()
		var area: Vector2 = main.hud.size
		if area.aspect() >= 1.6:
			_check(map.size.x > 184 and map.size.y > 148, "Small courtyard map")
		_check(map.position.y > main.hud.btn_levels.get_rect().end.y, "Map covers the level name")
		_check(map.end.x < (area.x - area.y) * 0.5, "Map overlaps the main board")
	GameData.developer_mode = true
	for idx in GameData.levels.size():
		main.start_level(idx)
		_check(main.level_idx == idx and not main.picker.visible, "Developer cannot enter room %d" % idx)
		_check((main.hud._lesson_height >= 0) == (idx in [1, 2, 3]), "Unexpected height guide on L%d" % (idx + 1))
		main.hud.btn_levels.pressed.emit()
		_check(main.picker.is_zoomed() and main.picker.island_id == GameData.island_for(idx) and main.picker.selected_level == idx,
				"In-game map should open at L%d on the current island" % (idx + 1))
		main.picker.go_back()
		_check(main.picker.visible and not main.picker.is_zoomed(), "Back should reveal island overview")
		main.picker.go_back()
		_check(not main.picker.visible and main.level_idx == idx and main.hud.visible, "Back lost active level")
		_check((main.hud.flank_left_btn.coach > 0) == (idx == 2), "Turn coaching outside level 3")
		_check(main.hud.flank_left_btn.coach == main.hud.flank_right_btn.coach, "Unpaired turn coaching")
	_check_shadow_lesson(main)
	get_window().size = Vector2i(1280, 720)
	await _settle()
	_check_turn_lesson(main)
	_check_drop_lesson(main)
	_check(GameData.cleared_count() == 0, "Visiting levels awarded progress")
	GameData.developer_mode = false
	GameData.prefs.reduced = false
	GameData.record_win(0, 2)
	GameData.record_win(1, 6)
	main.start_level(2)
	var cue: float = main.hud.flank_left_btn.coach
	for frame in 17:
		main.hud._process(1.0 / 60.0)
	_check(absf(cue - main.hud.flank_left_btn.coach) > 0.025, "No pulse on first turn")
	for key in "QQQ":
		main.execute_world_key(key)
		_finish_action(main)
		main.hud._process(0.45)
		_check(main.hud.flank_left_btn.coach == 0 and main.hud.flank_right_btn.coach == 0, "Turn cue stayed after input")
	_check(not main.is_win and main.state.steps == 3, "Turning alone should leave a puzzle")
	GameData.record_win(2, 91)
	GameData.load_save()
	_check(GameData.is_cleared(2) and GameData.cleared_count() == 3, "Replay duplicated progress")
	GameData.prefs.reduced = true
	main.start_level(2)
	main.hud._process(0.41)
	_check(main.hud.flank_left_btn.coach == 1.0, "Reduced motion should keep cue steady")
	var guide: Vector2 = main.hud.current_cast
	var caption := GameData.loc("旋转棋盘", "Rotate board")
	_check(main.hud.flank_left_btn.tooltip_text.begins_with(caption), "Q should explain board rotation")
	_check(main.hud.flank_right_btn.tooltip_text.begins_with(caption), "E should explain board rotation")
	await _click(main.hud.flank_left_btn)
	_finish_action(main)
	_check(main.state.view == 1 and main.state.steps == 1, "Left HUD button must rotate the board counterclockwise")
	_check(main.hud.current_cast.is_equal_approx(guide), "The moon guide moved with the board")
	await _click(main.hud.flank_right_btn)
	_finish_action(main)
	_check(main.state.view == 0 and main.state.steps == 2, "Right HUD button must rotate the board clockwise")
	_check(main.hud.flank_left_btn.coach == 0.0 and main.hud.flank_right_btn.coach == 0.0, "Click failed to dismiss turn cue")
	main.start_level(4)
	main._request_level(10)
	_finish_intro(main)
	_check(main.level_idx == 10 and not main.picker.visible, "Next island unavailable")
	main.queue_free()
	await _settle()


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		get_viewport().push_input(event, true)
		await get_tree().process_frame
	await _settle()


func _click(control: Control) -> void:
	_check(control != null and control.is_visible_in_tree(), "Missing clickable control")
	if control == null:
		return
	var pos := control.get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = pos
		event.pressed = down
		get_viewport().push_input(event, true)
		await get_tree().process_frame
	await _settle()


func _finish_action(main: Node) -> void:
	for tick in 120:
		if not main._busy:
			return
		main._process(1.0 / 30.0)
	_check(not main._busy, "Gameplay did not settle")


func _finish_intro(main: Node) -> void:
	for frame in 120:
		if not main.transition.visible:
			return
		main._process(1.0/60.0)
	_check(false, "Stuck on level name")


func _check_title() -> void:
	get_window().size = Vector2i(1280, 720)
	GameData.prefs["lang"] = "zh"
	GameData.save_progress()
	var scene := load("res://scenes/main.tscn") as PackedScene
	var main := scene.instantiate()
	add_child(main)
	await _settle()
	var title: TitleScreen = main.title_screen
	_check(title.active and title.visible and main.state.is_empty(), "Startup entered a level")
	_check(not main.hud.visible and not main.pixel_container.visible, "Board visible behind title")
	_check(title.get_node("play").accessibility_name == "开始游戏", "New game label")

	_check(not title.get_node("levels").visible, "two buttons lead to the same map")
	await _key(KEY_TAB)
	_check(main.modals.current_modal == "language", "Title language shortcut")
	for column in 3:
		main.modals._focus_buttons[column].grab_focus()
		main._emit_stick_dir("U")
		_check(main.modals._focused_name() == "back", "Language grid missed back")
		main._emit_stick_dir("D")
		_check(main.modals._focus_buttons[column].has_focus(), "Language grid lost column")
	await _key(KEY_ESCAPE)
	await _click(title.get_node("language"))
	_check(main.modals.current_modal == "language", "Title language click")
	await _click(main.modals.content_vb.find_child("lang_en", true, false))
	_check(not main.modals.is_open() and title.get_node("play").accessibility_name == "Play", "Quick language")
	await _click(title.get_node("language"))
	await _click(main.modals.content_vb.find_child("lang_zh", true, false))
	await _key(KEY_RIGHT)
	await _key(KEY_ENTER)
	_check(main.modals.current_modal == "settings", "Title settings did not open")
	await _click(main.modals.content_vb.find_child("language", true, false))
	await _click(main.modals.content_vb.find_child("lang_en", true, false))
	_check(title.get_node("play").accessibility_name == "Play", "Stale title language")
	await _key(KEY_ESCAPE)
	_check(not main.modals.is_open() and title.active and main.state.is_empty(), "Settings lost title")
	await _click(title.get_node("play"))
	_check(main.story.visible and not main.picker.visible and main.story.page == 0, "Missing first journey")
	await _key(KEY_ENTER)
	_check(main.story.visible and main.story.page == 1 and not main.picker.visible, "Skipped two story pages")
	await _key(KEY_ESCAPE)
	_check(main.picker.visible and not title.active, "Title did not yield to level selection")
	_check(main.picker.selected_level == 0 and main.picker.island_id == 0, "First map destination")
	_check(not main.transition.visible and not main.hud.visible and main.state.is_empty(), "First map auto-started")
	await _key(KEY_RIGHT)
	_check(main.picker.selected_level == 1, "Could not explore before first puzzle")
	await _key(KEY_ESCAPE)
	_check(main.picker.visible and not main.picker.is_zoomed() and main.picker.selected_level == 1, "Back should reveal the chart")
	_check(not main.picker.btn_back.visible and main.picker.btn_home.visible, "Redundant title buttons")
	await _key(KEY_ESCAPE)
	_check(title.active and not main.picker.visible and main.state.is_empty(), "Level picker lost title")
	_check(not GameData.prefs["started"], "Browsing menus created a game")

	await _key(KEY_ENTER)
	_check(main.picker.visible and main.picker.selected_level == 0, "Play should return to 01")
	for code in [KEY_Q, KEY_E]:
		await _key(code)
		_check(main.picker.is_zoomed() and main.picker.selected_level == 0 and main.picker.island_id == 0, "Rotation shortcut leaked into island view")
	await _key(KEY_ESCAPE)
	for code in [KEY_E, KEY_Q]:
		await _key(code)
		_check(not main.picker.is_zoomed() and main.picker.selected_level == 0 and main.picker.island_id == 0, "Rotation shortcut leaked into chart")
	await _key(KEY_RIGHT)
	_check(not main.picker.is_zoomed() and main.picker.island_id == 1, "Right should reveal the next harbour")
	await _key(KEY_ENTER)
	await _key(KEY_RIGHT)
	await _key(KEY_ENTER)
	_check(not main.transition.visible and main.state.is_empty(), "Branch entered before its first stop")
	GameData.record_win(10, 7)
	main.picker.refresh()
	main.picker.island_canvas.stage_clicked.emit(11)
	_check(main.transition.visible and main.transition.index == 11, "Selection skipped the level name")
	await _key(KEY_Q)
	await _key(KEY_SPACE)
	_finish_intro(main)
	_check(main.history.is_empty() and not main._busy, "Input leaked through level title")
	_check(main.level_idx == 11 and main.hud.visible and main.pixel_container.visible, "Level 12 entry")
	_check(not main.picker.visible and not title.active, "Overlay blocked gameplay")
	if main.state.is_empty():
		_check(false, "Selecting a level did not load the board")
		main.queue_free()
		return

	# E still maps to the clockwise turn for every puzzle, including old saves.
	await _key(KEY_E)
	_finish_action(main)
	var before_push: Dictionary = main.state.duplicate(true)
	main.execute_world_key("U")
	_finish_action(main)
	var state: Dictionary = main.state.duplicate(true)
	var history: Array = main.history.duplicate(true)
	var turn: float = main.continuous_turn
	_check(history.size() == 2 and state["steps"] == 2 and turn != 0.0, "Expected one push and one turn")
	await _key(KEY_ESCAPE)
	_check(main.modals.current_modal == "pause", "Pause did not open")
	await _key(KEY_ESCAPE)
	_check(not main.modals.is_open() and not title.active and main.state == state, "Pause return reset play")
	await _key(KEY_ESCAPE)
	await _click(main.modals.content_vb.find_child("title", true, false))
	_check(title.active and not main.modals.is_open() and not main.pixel_container.visible, "Pause lost title")
	_check(title.get_node("play").accessibility_name == "Continue", "Missing Continue on title")
	_check(title.get_node("levels").visible, "Missing level selection after entering a puzzle")
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = JOY_BUTTON_A
		event.pressed = down
		get_viewport().push_input(event, true)
		await get_tree().process_frame
	_check(not title.active and main.hud.visible and main.pixel_container.visible, "Gamepad Continue")
	_check(main.state == state and main.history == history and main.continuous_turn == turn, "Continue reset progress")
	await _key(KEY_Z)
	_check(main.state == before_push and main.history.size() == 1, "Undo after Continue")
	main.queue_free()
	await _settle()

	# A fresh scene must restore the remaining turn and its undo checkpoint.
	GameData.prefs["started"] = false
	GameData.prefs["level"] = 0
	GameData.load_save()
	main = scene.instantiate()
	add_child(main)
	await _settle()
	_check(main.title_screen.active and main.state.is_empty(), "Save bypassed title")
	_check(main.title_screen.get_node("play").accessibility_name == "Continue", "Lost save on launch")
	await _key(KEY_ENTER)
	_check(main.level_idx == 11 and main.state == before_push and main.history.size() == 1, "Wrong saved board or history")
	main.queue_free()
	await _settle()


func _check_trip() -> void:
	var game: Node = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	game.set_process(false)
	GameData.prefs.reduced = false
	GameData.prefs.lang = "zh"
	game.start_level(0)
	for key in "RR":
		game.execute_world_key(key)
		_finish_action(game)
	_check(game.transition.heading == "通过" and not game.modals.visible, "Missing clear lettering")
	_check(GameData.is_cleared(0) and GameData.resume_level() == 1, "Map progress not committed")
	game._process(0.05)
	await _key(KEY_ENTER)
	for tick in 60:
		game._process(1.0 / 30.0)
		if game.picker.visible:
			break
	_check(game.picker.visible and game.picker.is_travelling(), "No automatic trip")
	await _key(KEY_HOME)
	_check(game.picker.visible and game.picker.btn_home.disabled and game.is_win, "Home bypassed automatic trip")
	await _key(KEY_ENTER)
	await _key(KEY_ESCAPE)
	_check(game.picker.visible and game.level_idx == 0, "Trip leaked input")
	for tick in 40:
		game._process(1.0 / 30.0)
		game.picker._process(1.0 / 30.0)
	_check(game.picker.selected_level == 1, "Wrong destination")
	await _key(KEY_ENTER)
	_check(game.transition.visible and game.transition.index == 1 and game.picker.visible, "Picker cut directly to board")
	var seen_black := false
	for tick in 110:
		game._process(1.0 / 60.0)
		if game.level_idx == 1 and not seen_black:
			seen_black = true
			_check(game.transition.cover() == 1.0 and not game.picker.visible, "Uncovered level load")
	_check(seen_black and not game.transition.visible and game.level_idx == 1 and not game.is_win and game.history.is_empty(), "Map did not land on a fresh board")
	game.start_level(0)
	for key in "RR":
		game.execute_world_key(key)
		_finish_action(game)
	for tick in 90:
		game._process(1.0 / 30.0)
		game.picker._process(1.0 / 30.0)
	await _key(KEY_ESCAPE)
	_check(game.picker.visible and not game.picker.is_zoomed(), "Back skipped the chart after a clear")
	await _key(KEY_ESCAPE)
	_check(game._at_title and game.state.is_empty() and game.level_idx == 1, "Back left a finished board active")
	game.title_screen.action_requested.emit("play")
	_finish_intro(game)
	_check(game.level_idx == 1 and not game.is_win and game.hud.visible, "Continue after clear")
	# The direct button must perform the same cleanup even from a different island.
	game.start_level(0)
	for key in "RR":
		game.execute_world_key(key)
		_finish_action(game)
	for tick in 90:
		game._process(1.0 / 30.0)
		game.picker._process(1.0 / 30.0)
	game.picker.change_island(1)
	game.picker.confirm_selected()
	await _click(game.picker.btn_home)
	_check(game.title_screen.active and not game.picker.visible and not game.is_win and game.state.is_empty(), "Home kept a solved board")
	_check(game.level_idx == 1 and game.history.is_empty(), "Map cursor replaced the next stage")
	game._title_action("play")
	_finish_intro(game)
	_check(game.level_idx == 1 and game.hud.visible and not game.is_win, "Home did not resume the next stage")
	game.queue_free()
	await _settle()
