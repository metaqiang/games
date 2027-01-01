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
	var target := _button(id)
	if target == null:
		_check(false, "Missing %s on %s" % [id, menus.current_modal])
		return
	target.grab_focus()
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
		if action in ["graphics", "sound", "keyboard", "gamepad", "language", "achievements",
				"new_game", "load_game", "clue"]:
			menus.open_modal(action, 0)
	)
	for language in ["zh", "en"]:
		GameData.prefs["lang"] = language
		for window in [Vector2i(1280, 720), Vector2i(1600, 1000), Vector2i(2520, 1080)]:
			get_window().size = window
			await _check_modals()
			await _check_islands()
	_check_harbour()
	_check_map_order()
	_check_migration(clean)
	await _check_progression()
	GameData.prefs = clean.duplicate(true)
	await _check_title()
	await _check_after_clear()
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
	_check(_button("toggle_lang") == null and _button("title") == null and _button("help") == null, "Unexpected pause actions")
	_check(_button("hint") == null and _button("hint_demo") == null, "Pause exposed a hint or replay")
	var credit := menus.content_vb.find_child("StudioCredit", true, false)
	var version := str(ProjectSettings.get_setting("application/config/version"))
	var labels := credit.find_children("*", "Label", false, false) if credit != null else []
	_check(labels.size() == 1 and labels[0].text == "Finbone   ·   v" + version,
			"Pause must identify the studio and current release")
	_check(menus._focus_buttons.size() <= 11, "Pause has too many entries")
	menus.cycle_focus(1)
	_check(menus._focused_name() == "levels", "Levels needs the second row")
	menus.cycle_focus(1)
	_check(menus._focused_name() == "clue", "Puzzle clue must follow Levels")
	menus.confirm_focused()
	await _settle()
	var clue := menus.card.find_child("ClueText", true, false) as Label
	_check(clue != null and clue.text == GameData.level_nudge(0), "Clue must contain only a nudge")
	_check(menus._focused_name() == "back", "Clue should default to Back")
	_activate("deeper")
	await _settle()
	clue = menus.card.find_child("ClueText", true, false) as Label
	_check(clue.text == GameData.level_hint(0) and menus._focused_name() == "back", "Opt-in second clue")
	menus.confirm_focused()
	_check(menus._focused_name() == "clue", "Clue lost its parent focus")
	menus.cycle_focus(1)
	_check(menus._focused_name() == "language", "Unexpected row before language")
	for leaf: String in ["settings", "controls", "vibration", "developer_mode", "saves"]:
		_check(_button(leaf) == null, "Unexpected top-level entry " + leaf)
	_activate("sound")
	await _settle()
	_check(menus.current_modal == "sound", "Missing sound category")
	for id: String in ["master_vol", "bgm_vol", "sfx_vol"]:
		_check(menus._focused_name() == id and get_viewport().gui_get_focus_owner() is HSlider, "Wrong sound control " + id)
		menus.cycle_focus(1)
	_check(menus._focused_name() == "back", "Sound contains unrelated entries")
	menus.go_back()
	_check(menus.current_modal == "pause" and menus._focused_name() == "sound", "Sound lost parent focus")
	var original_lang := String(GameData.prefs.lang)
	_activate("language")
	await _settle()
	_check(menus._focused_name() == "lang_" + original_lang, "Language chooser lost selection")
	_activate("lang_" + ("en" if original_lang == "zh" else "zh"))
	await _settle()
	_check(menus._focused_name() == "language", "Language switch lost focus")
	_activate("language")
	_activate("lang_" + original_lang)
	_activate("graphics")
	await _settle()
	_check(menus.current_modal == "graphics", "Missing graphics category")
	var graphics := menus._focus_buttons.map(func(item: Control) -> String: return item.name)
	_check(graphics == ["anim_speed", "graphics_high", "ambient", "reduced", "fullscreen", "back"], "Graphics controls or order")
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
	_check(menus._focused_name() == "fullscreen", "Reduced motion changed graphics navigation")
	menus.go_back()
	await _settle()
	_check(menus._focused_name() == "graphics", "Return lost graphics focus")
	_check(not GameData.prefs.has("vibration") and not InputGlyphs.has_method("rumble"), "Obsolete gamepad feedback")
	_check(not GameData.store.read(GameData.Store.SETTINGS).has("vibration"), "Retired gamepad preference persisted")
	menus.open_modal("controls", 0)
	_check(menus.current_modal == "pause", "Retired controls category still opens")
	for page: String in ["keyboard", "gamepad"]:
		_activate(page)
		await _settle()
		_check(menus.current_modal == page and menus._focused_name() == "back", "Missing " + page)
		_activate("back")
		_check(menus.current_modal == "pause" and menus._focused_name() == page, "Lost pause focus after " + page)
	var can_load := GameData.slot_summaries().any(func(slot: Dictionary) -> bool: return slot.used)
	_check((_button("load_game") != null) == can_load, "Wrong load availability")
	_activate("new_game")
	await _settle()
	_check(menus.current_modal == "new_game", "Missing new game slots")
	menus.go_back()
	_check(menus.current_modal == "pause" and menus._focused_name() == "new_game", "Slots lost parent focus")
	_check(_button("developer") == null, "Public developer button")
	menus.open_modal("developer", 0)
	_check(menus.current_modal == "pause" and not GameData.developer_mode, "Unexpected developer submenu")
	var order := menus._focus_buttons.map(func(b: Button): return b.name)
	for enabled in [true, false]:
		menus._toggle_developer()
		await _settle()
		_check(menus.current_modal == "pause" and menus._focused_name() == "new_game", "Developer lost pause focus")
		_check(menus._focus_buttons.map(func(b: Button): return b.name) == order, "Pause items changed")
		var fish := menus.content_vb.find_child("StudioFish", true, false) as TextureRect
		_check(GameData.developer_mode == enabled and fish and (fish.self_modulate != Color.WHITE) == enabled, "Developer profile indicator")
	var prior := menus._focused_name()
	_button("achievements").pressed.emit()
	for page: int in 2:
		await _settle()
		_check(menus._help_page == page, "Achievement page")
		_activate("next_page")
	menus.go_back()
	_check(menus._focused_name() == prior, "Return lost achievement focus")
	menus.close_modal()
	var slide := StageTransition.new()
	add_child(slide)
	for i in GameData.levels.size():
		slide.introduce(i)
		_check(slide.heading == GameData.level_name(i) and not slide.heading.is_empty(), "Wrong title")
		_check(slide.caption == (GameData.loc("第 %02d 关", "LEVEL %02d") % GameData.level_number(i)), "Wrong number")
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


func _check_harbour() -> void:
	var saved: Dictionary = GameData.prefs.duplicate(true)
	var slide: StageTransition = StageTransition.new()
	add_child(slide)
	var first: int = GameData.CHAPTERS[1] * GameData.PER_ISLAND
	GameData.prefs.record = {"0": true, str(first): true, str(first + 2): true}
	GameData.prefs.reduced = false
	slide.celebrate(first + 2, false, true)
	_check(slide.heading == GameData.island_name(GameData.CHAPTERS[1]), "Harbour used display order for saves")
	_check(slide._lamp_strength(0) == 1.0 and slide._lamp_strength(1) == 0.0
			and slide._lamp_strength(2) == 0.0, "Unread branch lit before the drop")
	slide.elapsed = 0.55
	_check(slide._lamp_strength(2) > 0.0 and slide._lamp_strength(2) < 1.0, "Drop did not light its lamp")
	slide.elapsed = 0.85
	_check(slide._lamp_strength(2) == 1.0 and slide._lamp_strength(1) == 0.0, "Wrong branch lit")
	slide.celebrate(first + 2, false, false)
	_check(slide._lamp_strength(2) == 1.0 and slide.caption.contains(GameData.level_name(first + 2)), "Replay repeated an award")
	GameData.prefs.reduced = true
	slide.celebrate(first + 2, false, true)
	_check(slide._lamp_strength(2) == 1.0, "Animation still running in reduced motion")
	for lang: String in GameData.Store.LANGUAGE_NAMES:
		GameData.prefs.lang = lang
		GameData.prefs.record = {}
		GameData.prefs.session = {"moons": {}}
		for shore: int in GameData.CHAPTERS:
			for stop: int in GameData.PER_ISLAND:
				var idx: int = shore * GameData.PER_ISLAND + stop
				GameData.prefs.record[str(idx)] = true
				var home: bool = stop == GameData.PER_ISLAND - 1
				slide.celebrate(idx, home, true)
				var count: int = GameData.prefs.record.size()
				_check(slide._lamps.size() == GameData.PER_ISLAND and slide._lamps.count(true) == stop + 1
						and slide.caption.begins_with(GameData.loc("点亮第 %d 盏海灯", "Lantern %d lit") % count),
						"Wrong lantern count at %d in %s" % [count, lang])
				_check(slide._width(slide.caption, 24, 1) <= 1200, "Clipped clear caption " + lang)
				if home:
					_check(slide.accessibility_name.contains(GameData.island_resident(shore)), "Lost resident on unlock " + lang)
		_check(slide.heading == GameData.island_name(8), "An early ALL CLEAR at 81 in " + lang)
		for offset: int in GameData.voyage_ids.size():
			var id := GameData.voyage_ids[offset]
			var stop := GameData.levels.size() + offset
			GameData.moon_idx = id
			GameData.prefs.session.moons[str(id)] = true
			slide.introduce(id, true)
			_check(slide.heading == GameData.level_name(stop) and slide.caption.contains(str(stop + 1)), "Wrong intro " + lang)
			slide.celebrate(id, false, true)
			_check(slide._lamps.count(true) == offset % 9 + 1 and slide._width(slide.caption, 24, 1) <= 1200, "Offshore count or width " + lang)
			if offset in [2, 11]:
				_check(slide.caption.contains(GameData.island_name(GameData.island_for(stop) + 1)), "Missing passage " + lang)
		GameData.moon_idx = -1
		_check(slide.heading == GameData.loc("全部通过", "ALL CLEAR"), "Missing final celebration " + lang)
	slide.queue_free()
	GameData.prefs = saved


func _check_islands() -> void:
	GameData.developer_mode = true
	picked = -1
	var last := GameData.trail_stops.size() - 1
	picker.open_for_level(last)
	picker.confirm_selected()
	_check(picker.is_zoomed() and picked == -1, "Map launched a level before zooming")
	picker.confirm_selected()
	_check(picked == last, "Last level unavailable")
	await _settle()
	var rect := get_viewport().get_visible_rect()
	var back := picker.btn_back.get_global_rect()
	var title := picker.lbl_island_title.get_global_rect()
	_check(picker.btn_back.visible and not picker.find_child("FarSide", true, false), "Obsolete alternate action on chart")
	_check(absf(title.get_center().x - rect.get_center().x) <= 1, "Header off-centre")
	_check(picker.lbl_island_title.visible, "Local trail lost the island title")
	_check(rect.encloses(back) and not back.intersects(title), "Clipped map header")
	for island: int in GameData.CHART_ORDER:
		picker.change_island(1)
		await get_tree().process_frame
		_check(picker.island_id == island and picker.selected_level == island * GameData.PER_ISLAND, "Island skip")
		_check(picker.lbl_island_title.text == GameData.island_name(island), "Stale island title")
		_check(picker.btn_back.get_global_rect().position == back.position and rect.encloses(picker.btn_back.get_global_rect()), "Back button moved")
		_check(not picker.lbl_island_title.visible, "Overview repeats the island name in the header")
	picker.jump_to_island(0)
	picker.confirm_selected()
	picker.navigate_dir(1, 0)
	picker.confirm_selected()
	_check(picked == last and picker.station_level() == -1, "path activated a puzzle")
	picker.navigate_dir(1, 0)
	picker.confirm_selected()
	_check(picked == 1, "Island selection mismatch")
	picker.close_picker()
	GameData.developer_mode = false


func _check_map_order() -> void:
	GameData.developer_mode = true
	# Every lamp and its four neighbours must use the same walk grid.
	for level in GameData.levels.size():
		picker.open_for_level(level, true)
		_check(picker.station_level() == level, "Lamp entry mismatch " + str(level))
		var origin := picker.island_canvas.cell
		var walkable := 0
		for dir: Vector2i in [Vector2i.DOWN, Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT]:
			picker.navigate_dir(dir.x, dir.y)
			if picker.island_canvas.cell == origin:
				continue
			walkable += 1
			_check(picker.island_canvas.cell == origin + dir, "Step crossed a tile")
			picker.navigate_dir(-dir.x, -dir.y)
			_check(picker.station_level() == level, "Step back lost lamp")
		_check(walkable > 0, "Isolated lamp")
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
	previous["vibration"] = true
	previous["master_vol"] = 0.35
	previous["reduced"] = false
	_check(GameData.store.write(GameData.Store.SETTINGS, previous), "Cannot load legacy camera preferences")
	GameData.load_save()
	_check(not GameData.prefs.has("orbit_camera") and GameData.prefs.master_vol == 0.35 and not GameData.save_failed, "Previous device settings failed migration")
	_check(not GameData.prefs.has("vibration"), "Retired gamepad setting loaded")
	GameData.save_progress()
	var path: String = GameData.store.directory.path_join(GameData.Store.SETTINGS)
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(not saved.has("vibration") and saved.get("master_vol") == 0.35, "Legacy setting persisted or lost volume")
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
	_check(GameData.prefs.retired.has("41") and not GameData.is_cleared(5 * GameData.PER_ISLAND + 1), "Replaced mirror solved an echo puzzle")
	_legacy_save({"level": 9, "record": {"2": true, "50": true}, "bests": {"2": 5, "50": 1, "79": 0}})
	_check(GameData.is_cleared(2) and not GameData.is_cleared(GameData.levels.size() - 1), "Legacy placeholder counted")
	GameData.prefs = clean.duplicate(true)
	GameData.load_save()
	_check(GameData.is_cleared(2), "Migration not persisted")
	_legacy_save({"level": 48, "record": {}, "bests": {}})
	_check(GameData.get_level(GameData.prefs.level).legacy_id == 49 and GameData.resume_level() == 0, "Legacy visit or lock lost")
	GameData.prefs = clean.duplicate(true)
	GameData.save_progress()


func _check_landing(main: Node, height: int, cell: int) -> void:
	var crystal := int(main.state.worlds[0].b)
	var target := -1
	for ray in PuzzleEngine.projections(main.state):
		if ray.i == crystal:
			_check(ray.span == height - main.state.worlds[0].z[ray.j], "Drop and reach disagree")
			target = ray.j
	_check(main.state.worlds[0].z[crystal] == height and target == cell, "Wrong shadow at %d" % cell)


func _check_shadow_lesson(main: Node) -> void:
	var hud: HudOverlay = main.hud
	var lang: String = GameData.prefs.lang
	for language in ["zh", "en"]:
		GameData.prefs.lang = language
		for idx in [1, 2, 3]:
			main.start_level(idx)
			_check(hud.lbl_banner.visible and hud.lbl_banner.text == GameData.level_cue(idx), "Missing shadow rule")
			_check(main.board_outer.teach_reach == (idx == 3) and main.board_outer.teach_shadow, "Missing shadow lesson")
			_check(hud.lbl_subtitle.visible == (idx == 2), "Only L3 adds turn controls to the shadow lesson")
			var headline := hud.lbl_banner.get_theme_font_size("font_size")
			_check(headline >= 26 and headline <= 30, "Shadow lesson size")
			_check(hud._caption_rect.position.y >= hud.size.y * 0.65, "Shadow lesson outside the lower strip")
	GameData.prefs.lang = lang
	main.start_level(0)
	_check(hud.lbl_subtitle.text.contains("Z") and hud.lbl_subtitle.text.contains("R"), "Missing first controls")
	var first_controls := hud.lbl_subtitle.text
	main._open_menu("pause")
	main._process(15.0)
	_check(hud.lbl_subtitle.visible, "Pause hid the first controls")
	main.modals.close_modal()
	main._process(120.0)
	_check(hud.lbl_banner.visible and hud.lbl_subtitle.visible and hud.lbl_banner.modulate.a == 1.0
			and hud.lbl_subtitle.modulate.a == 1.0, "First lesson faded while idle")
	main._restart_level()
	_check(hud.lbl_banner.text == GameData.level_cue(0) and hud.lbl_subtitle.text == first_controls, "Retry lost the first controls")
	main.start_level(1)
	var lesson := hud.lbl_banner.text
	var strip := hud._caption_rect
	main.execute_world_key("U")
	_finish_action(main)
	_check(hud.lbl_banner.text == lesson and lesson == GameData.level_cue(1), "L2 changed after pushing fire")
	main.undo_move()
	_finish_action(main)
	main.execute_world_key("Q")
	_finish_action(main)
	_check_landing(main, 1, -1)
	hud.show_notice("test")
	_check(hud.lbl_notice.visible and hud.lbl_notice.text == "test" and hud._notice_rect.end.y < strip.position.y,
			"A notice must occupy its own space")
	_check(hud.lbl_banner.visible and hud.lbl_banner.text == lesson and hud._caption_rect == strip, "Notice replaced L2")
	hud._process(3.0)
	_check(not hud.lbl_notice.visible and hud.lbl_banner.text == lesson, "Notice expiry changed the lesson")
	main.undo_move()
	_finish_action(main)
	_check(hud._caption_rect == strip and hud.lbl_banner.text == lesson, "Undo shifted the L2 caption")
	main.start_level(2)
	var rotate := hud.lbl_banner.text
	strip = hud._caption_rect
	for key in "UR":
		main.execute_world_key(key)
		_finish_action(main)
	_check_landing(main, 2, 41)
	main.undo_move()
	_finish_action(main)
	_check_landing(main, 2, 49)
	for key in "QQ":
		main.execute_world_key(key)
		_finish_action(main)
	_check_landing(main, 2, -1)
	_check(hud.lbl_banner.visible and hud.lbl_banner.text == rotate and hud._caption_rect == strip, "Gap removed L3")
	for i in 2:
		main.undo_move()
		_finish_action(main)
	_check_landing(main, 2, 49)
	main.execute_world_key("R")
	_finish_action(main)
	_check_landing(main, 2, 41)
	main.execute_world_key("Q")
	_finish_action(main)
	_check(PuzzleEngine.remaining(main.state) == 3 and hud.lbl_banner.text == rotate, "First fire replaced turn lesson")
	main.undo_move()
	_finish_action(main)
	_check(hud.lbl_banner.text == rotate, "Undo replaced turn lesson")
	main.start_level(3)
	var reach_rule := hud.lbl_banner.text
	strip = hud._caption_rect
	_check_landing(main, 2, 39)
	for key in "RRQDR":
		main.execute_world_key(key)
		_finish_action(main)
		_check(hud.lbl_banner.text == reach_rule and hud._caption_rect == strip, "Height lesson shifted on the ridge")
	_check(main.state.view == 3, "Unexpected L4 orientation")
	_check_landing(main, 2, 34)
	main.execute_world_key("U")
	_finish_action(main)
	_check_landing(main, 1, 24)
	_check(hud.lbl_banner.text == reach_rule and not hud.lbl_subtitle.visible, "Drop replaced the fixed height rule")
	main.undo_move()
	_finish_action(main)
	_check_landing(main, 2, 34)
	_check(hud.lbl_banner.text == reach_rule and hud._caption_rect == strip, "Undo moved the height lesson")
	main._restart_level()
	_finish_action(main)
	_check_landing(main, 2, 39)
	_check(hud.lbl_banner.text == reach_rule and main.board_outer.teach_reach, "Retry lost the height lesson")
	# Check the short impact first on a fresh board. Doing it after
	# clearing the far bank would legitimately record a win on this visit.
	main.start_level(3)
	for key: String in "RRDRUQ":
		main.execute_world_key(key)
		_finish_action(main)
	_check_landing(main, 1, 24)
	main.execute_world_key("Q")
	for tick in 60:
		if main._cur_phase.get("type") == "link":
			break
		main._process(1.0 / 60.0)
	_check(main._cur_phase.get("type") == "link" and hud.lbl_banner.text == GameData.level_cue(3), "L4 lost the height rule at impact")
	if main._cur_phase.get("type") == "link":
		var wave: Dictionary = main._cur_phase.op.frame.waves[0]
		_check(wave.shadow and wave.meet == null and wave.to == 14, "Short shadow must land directly on a flame")
	_finish_action(main)
	_check(PuzzleEngine.remaining(main.state) == 5, "Short impact should only clear the near bank")
	main.undo_move()
	_finish_action(main)
	_check_landing(main, 1, 24)
	for idx: int in [3, 4, 6, 7, 8, 11, 27]:
		var teaches := idx not in [4, 8]
		main.start_level(idx)
		_check((main.board_outer.teach_reach) == (idx == 3), "Height cue outlived the lesson")
		for language: String in GameData.Store.LANGUAGE_NAMES:
			GameData.prefs.lang = language
			hud._on_device_changed(InputGlyphs.using_gamepad, InputGlyphs.pad_style)
			var expected := GameData.level_cue(idx) if teaches else ""
			_check(hud.lbl_banner.visible == teaches and hud.lbl_banner.text == expected and not hud.lbl_subtitle.visible,
					"Wrong rule on L%d in %s" % [GameData.level_number(idx), language])
		GameData.prefs.lang = lang
		main.execute_world_key(String(GameData.get_level(idx).solution)[0])
		_finish_action(main)
		main.undo_move()
		_finish_action(main)
		_check(hud.lbl_banner.visible == teaches, "Undo changed a fixed lesson")
	main.start_level(5)
	main._process(7.2)
	_check(hud.lbl_banner.visible and hud.lbl_banner.text == GameData.level_cue(5), "Missing ice rule on L6")
	for idx: int in [6, 7, 20, 22]:
		main.start_level(idx)
		_check(hud.lbl_banner.visible == (GameData.lesson_for(idx) >= 0)
				and hud.lbl_banner.text != GameData.level_cue(5), "Ice lesson moved to L%d" % GameData.level_number(idx))
	for idx in range(12, 18):
		main.start_level(idx)
		_check(not hud.lbl_banner.visible, "Unrequested court hint on L%d" % (idx + 1))


func _prepare_turn(main: Node) -> void:
	main.start_level(2)
	for key in "UR":
		main.execute_world_key(key)
		_finish_action(main)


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
			var rule: Label = hud.lbl_banner
			var caption: Label = hud.lbl_subtitle
			_check(rule.visible and rule.text == GameData.level_cue(2), "Controls replaced the L3 rule")
			_check(caption.visible and caption.position.y >= rule.get_rect().end.y, "Turn controls must follow the rule")
			_check(rule.get_theme_font_size("font_size") > caption.get_theme_font_size("font_size")
					and caption.get_theme_font_size("font_size") >= 22, "L3 rule must be the most prominent text")
			for key in [hud.flank_left_btn, hud.flank_right_btn]:
				_check(key.visible == InputGlyphs.using_touch and key.disabled != key.visible, "Unexpected on-screen turn control")
				if InputGlyphs.using_touch:
					_check(caption.text == GameData.loc("点任一箭头旋转棋盘", "Tap either arrow to rotate the board"), "Wrong touch cue")
				else:
					_check(not key.shortcut_label.is_empty() and caption.text.contains(key.shortcut_label), "Missing " + key.shortcut_label)
			if language == "zh" and device == "keyboard":
				_check(rule.text.contains("旋转") and rule.text.contains("月光") and rule.text.contains("不变"), "Missing L3 rotation rule")
				_check(caption.text == "按 Q 或 E 旋转棋盘", "Wrong L3 keyboard instruction")
	GameData.prefs.lang = lang
	InputGlyphs.using_gamepad = pad
	InputGlyphs.using_touch = touch
	InputGlyphs.pad_style = style
	hud._on_device_changed(pad, style)
	var cue := hud.lbl_banner.text
	var keys: String = hud.lbl_subtitle.text
	var bounds := hud._caption_rect
	_prepare_turn(main)
	main._start_demo()
	_check(main._demo_active and hud.lbl_banner.text != cue and not hud.lbl_subtitle.visible, "Replay controls missing")
	main.execute_world_key("Q")
	_finish_action(main)
	main._stop_demo(true)
	_check(hud.lbl_banner.text == cue and hud.lbl_subtitle.text == keys and hud.lbl_notice.visible,
			"Returning from solution replay replaced turn lesson")
	hud.clear_notice()
	main.execute_world_key("E")
	_finish_action(main)
	_check(hud.lbl_banner.visible and hud.lbl_banner.text == cue and hud._caption_rect == bounds, "L3 caption changed on E")
	main.undo_move()
	_finish_action(main)
	_check(hud.lbl_banner.text == cue and hud._caption_rect == bounds, "Undo moved turn lesson")
	main.start_level(2)
	_check(hud.lbl_banner.text == cue and hud._caption_rect == bounds, "Retry moved turn lesson")


func _check_inspection(main: Node) -> void:
	var hud: HudOverlay = main.hud
	main.start_level(3)
	main.camera_rig.adjust_zoom(-0.30)
	main.camera_rig._process(0.1)
	_check(hud.lbl_banner.text == GameData.level_cue(3) and not hud.lbl_subtitle.visible, "Zoom changed the height lesson")
	main.camera_rig.inspect(1)
	main.camera_rig.recenter()
	_check(hud.lbl_banner.text == GameData.level_cue(3) and main.state.steps == 0, "Inspection changed L4")


func _check_rescue(main: Node) -> void:
	# Pressure Drop. Leave the other bank burning, then walk the crystal
	# down to sea level. A turn alone or an intercepted ray must stay quiet.
	main.start_level(3)
	var rule: String = main.hud.lbl_banner.text
	for key in "RRDR":
		main.execute_world_key(key)
		_finish_action(main)
	main._process(8.0)
	_check(not main.hud.lbl_notice.visible, "L04 offered to rewind a viable path")
	for key in "ULUQQRE":
		main.execute_world_key(key)
		_finish_action(main)
	_check(main.state.worlds[0].b == 24 and PuzzleEngine.remaining(main.state) == 5, "L04 wrong east bank")
	main._process(2.0)
	_check(not main.hud.lbl_notice.visible, "L04 interrupted an active exploration")
	main._process(2.2)
	_check(main.hud.lbl_notice.visible and main.hud.lbl_notice.text.contains("7")
			and main.hud.lbl_banner.text == rule and main.history.size() == 11, "L04 lost the optional rescue")
	main._handle_action("menu")
	main._handle_action("clue")
	_check(main.modals.rescue_steps == 7 and main.modals._focused_name() == "back", "L04 unsafe rescue")
	main.modals.cycle_focus(1)
	main.modals.confirm_focused()
	_check(main.state == PuzzleEngine.replay(GameData.get_level(3), "RRDR").state
			and main.history.size() == 4, "L04 did not restore the last viable fork")
	main._process(10.0)
	_check(not main.hud.lbl_notice.visible, "L04 stale fork notice")

	# L37 puts out three fires on the second left push, but there is no
	# route to the other three. Two turns later we need the first push back.
	main.start_level(36)
	for key in "LLQQ":
		main.execute_world_key(key)
		_finish_action(main)
	var trapped: Dictionary = main.state
	_check(PuzzleEngine.remaining(trapped) == 3, "Missing misleading clear in Mirror lesson")
	_check(main.lagoon._fires == 3 and main.board_outer._reflections.visible_instance_count == 4, "Stale quay after quench")
	main._handle_action("menu")
	main._handle_action("clue")
	_check(main.modals.rescue_steps == 3 and main.modals._focused_name() == "back", "Wrong fork or unsafe default")
	main.modals.confirm_focused()
	_check(main.state == trapped and main.history.size() == 4, "Reading the clue changed the board")
	main._handle_action("clue")
	main.modals.cycle_focus(1)
	main.modals.confirm_focused()
	_check(not main.modals.is_open() and not main._busy and main.state == PuzzleEngine.replay(GameData.get_level(36), "L").state
			and main.history.size() == 1 and main.camera_rig.current_turn == 0, "Wrong rewind checkpoint")
	_check(main.board_outer._reflections.visible_instance_count == 7, "Rewind lost a fire reflection")
	_check(main.lagoon._fires == 6, "Rewind left the quay half lit")
	_check(GameData.rescue_distance(36, main.history) == 0, "Still reporting a dead end after rewind")
	main.undo_move()
	_finish_action(main)
	_check(main.state.steps == 0, "Rewind discarded the earlier undo stack")
	# A pending command already has a history checkpoint. Don't let an old
	# commit reapply the losing move when the modal is dismissed.
	main.start_level(26)
	main.execute_world_key("R")
	_finish_action(main)
	var safe: Dictionary = main.state
	main.execute_world_key("R")
	main._handle_action("menu")
	main._handle_action("clue")
	_check(main.modals.rescue_steps == 1, "L18 missed pending second push")
	main._handle_action("rescue")
	_finish_action(main)
	_check(main.state == safe and main.history.size() == 1 and main._phases.is_empty(), "Pending push survived rewind")
	for example: Array in [[25, "RU"], [25, "REEU"], [50, "RQU"]]:
		main.start_level(example[0])
		for key in example[1]:
			main.execute_world_key(key)
			_finish_action(main)
		_check(GameData.rescue_distance(example[0], main.history) == 0, "Recovery route marked as blocked")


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
		var teaches: bool = GameData.lesson_for(idx) >= 0
		var opening: String = main.hud.lbl_banner.text
		_check(main.hud.lbl_banner.visible == teaches and opening.is_empty() != teaches, "Wrong cue on L%d" % (idx + 1))
		main._process(30.0)
		_check(main.hud.lbl_banner.visible == teaches and main.hud.lbl_banner.text == opening
				and main.hud.lbl_banner.modulate.a == 1.0, "Idle changed the rule on L%d" % (idx + 1))
		main.hud.btn_levels.pressed.emit()
		_check(main.picker.is_zoomed() and main.picker.island_id == GameData.island_for(idx) and main.picker.selected_level == idx,
				"In-game map should open at L%d on the current island" % (idx + 1))
		main.picker.go_back()
		_check(main.picker.visible and not main.picker.is_zoomed(), "Back should reveal island overview")
		main.picker.go_back()
		_check(not main.picker.visible and main.level_idx == idx and main.hud.visible, "Back lost active level")
		_check(not main.hud.flank_left_btn.visible and not main.hud.flank_right_btn.visible, "Turn keys visible at level start %d" % idx)
	_check_shadow_lesson(main)
	get_window().size = Vector2i(1280, 720)
	await _settle()
	_check_turn_lesson(main)
	_check_inspection(main)
	_check_rescue(main)
	_check(GameData.cleared_count() == 0, "Visiting levels awarded progress")
	GameData.developer_mode = false
	GameData.prefs.reduced = false
	GameData.record_win(0, 2)
	GameData.record_win(1, 6)
	main.start_level(2)
	var cue: String = main.hud.lbl_banner.text
	for key in "QQQ":
		main.execute_world_key(key)
		_finish_action(main)
		main.hud._process(0.45)
		_check(main.hud.lbl_banner.visible and main.hud.lbl_banner.text == cue, "Lost turn caption")
	_check(PuzzleEngine.remaining(main.state) == 9 and main.state.steps == 3, "Turning alone extinguished fire")
	GameData.load_save()
	main.start_level(2, true)
	_check(main.state.steps == 3 and main.hud.lbl_banner.text == cue, "Load lost L3 instruction")
	GameData.record_win(2, 91)
	GameData.load_save()
	_check(GameData.is_cleared(2) and GameData.cleared_count() == 3, "Replay duplicated progress")
	GameData.prefs.reduced = true
	_prepare_turn(main)
	main.hud._process(0.41)
	_check(main.hud.lbl_banner.visible and main.hud.lbl_banner.text == cue, "Cleared puzzle lost its lesson")
	var moon: Basis = main.biome_env.moon_light.global_basis
	var caption := GameData.loc("旋转棋盘", "Rotate board")
	_check(main.hud.flank_left_btn.tooltip_text.begins_with(caption), "Q should explain board rotation")
	_check(main.hud.flank_right_btn.tooltip_text.begins_with(caption), "E should explain board rotation")
	await _key(KEY_Q)
	_finish_action(main)
	_check(main.state.view == 1 and main.state.steps == 3, "Q key must rotate the board counterclockwise")
	_check(main.biome_env.moon_light.global_basis.is_equal_approx(moon), "The moon moved with the board")
	await _key(KEY_E)
	_finish_action(main)
	_check(main.state.view == 0 and main.state.steps == 4, "E key must rotate the board clockwise")
	_check(main.hud.lbl_banner.text == cue, "Q/E input hid L3 lesson")
	GameData.record_win(3, 5)
	main.start_level(4)
	_check(not GameData.is_island_unlocked(2), "Bridge island opened before the shadow lessons")
	GameData.record_win(4, 9)
	main._request_level(2 * GameData.PER_ISLAND)
	_check(not main.story.visible and main.transition.visible, "First island visit interrupted by a scene")
	_finish_intro(main)
	_check(main.level_idx == 2 * GameData.PER_ISLAND and not main.picker.visible, "Next island unavailable")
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


func _pad(code: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = code
		event.pressed = down
		get_viewport().push_input(event, true)
		await get_tree().process_frame


func _check_shortcuts(panel: ModalManager, expected: Dictionary) -> void:
	var ids := ["close", "reset", "levels", "achievements", "graphics", "sound", "keyboard", "gamepad", "language", "new_game", "load_game", "quit"]
	for id: String in ids:
		var button := panel.content_vb.find_child(id, true, false) as Button
		var key: Label = button.get_node_or_null("Shortcut") as Label if button else null
		_check(button != null and (key != null and key.is_visible_in_tree()) == expected.has(id), "Pause shortcut visibility: " + id)
		if key and key.is_visible_in_tree():
			_check(key.text == expected.get(id, "") and key.mouse_filter == Control.MOUSE_FILTER_IGNORE
					and key.focus_mode == Control.FOCUS_NONE, "Wrong or interactive pause shortcut: " + id)


func _confirm(control: Control) -> void:
	_check(control != null and control.is_visible_in_tree(), "Missing menu control")
	if control:
		control.grab_focus()
		await _key(KEY_ENTER)


func _blocked_mouse(control: Control) -> void:
	_check(control.get_mouse_filter_with_override() == Control.MOUSE_FILTER_IGNORE, "Unexpected hover target " + str(control.name))
	var pos := control.get_global_rect().get_center()
	var move := InputEventMouseMotion.new()
	move.position = pos
	get_viewport().push_input(move, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = pos
		event.pressed = down
		get_viewport().push_input(event, true)
		await get_tree().process_frame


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
	for pair: Array in [["zh_CN", "zh"], ["zh-Hant", "zh_TW"], ["zh_HK", "zh_TW"], ["zh-Hans-HK", "zh"],
			["pt-BR", "pt_BR"], ["de_AT.UTF-8", "de"], ["ja", "ja"], ["nl_NL", "en"], ["", "en"]]:
		_check(GameData.initial_language(pair[0]) == pair[1], "Wrong language for " + pair[0])
	_check(not title._guide.visible, "Starting frame must leave the quay clear")
	await _key(KEY_ENTER)
	_check(title._guide.visible and title._guide.text.contains("→") and title._guide.text.contains("Tab"),
			"Confirm must reveal movement and language controls")
	_check(title.active and title.visible and main.state.is_empty(), "Startup entered a level")
	_check(not main.hud.visible and not main.pixel_container.visible, "Board visible behind title")
	_check(title.find_children("*", "Button", true, false).is_empty(), "Old title choices remained")
	await _key(KEY_TAB)
	_check(main.modals.current_modal == "language", "Quick language")
	await _key(KEY_ESCAPE)
	await _key(KEY_RIGHT)
	_check(title.step_index == 1 and not title._guide.visible, "Guide stayed after walking")
	await _key(KEY_ESCAPE)
	await _key(KEY_RIGHT)
	_check(main.modals.current_modal == "pause" and title.step_index == 1, "Pause did not freeze quay")
	_check(main.modals._focused_name() == "close", "A horizontal press accidentally changed menu actions")
	await _key(KEY_ESCAPE)
	await _key(KEY_LEFT)
	_check(title.step_index == 0, "Turn back on the quay")
	var held := InputEventKey.new()
	held.keycode = KEY_D
	held.pressed = true
	get_viewport().push_input(held, true)
	for tick in 32:
		main._process(0.1)
		title._process(0.1)
		if main.story.visible:
			break
	held.pressed = false
	get_viewport().push_input(held, true)
	_check(main.story.visible and not main.picker.visible, "Walk to the prologue")
	await _key(KEY_ESCAPE)
	_check(main.picker.visible and main.picker.station_level() == 0, "Prologue should land at 01")
	main._process(0.5)
	_check(main.picker.station_level() == 0, "Held input leaked across prologue")
	_check(GameData.story_seen("prologue") and GameData.story_seen("island_0"),
			"Esc did not skip the full opening")
	_check(not main.story.visible and main.picker.is_zoomed() and not main.transition.visible and main.state.is_empty(),
			"Skipping the prologue opened another scene or started 01")
	await _blocked_mouse(main.picker.btn_back)
	for key in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		await _key(KEY_ESCAPE)
		_check(not main.picker.is_zoomed() and not main.picker.btn_back.visible, "Redundant Back on overview")
		await _key(key)
		_check(main.picker.is_zoomed() and main.picker.station_level() == 0 and main.picker.btn_back.visible,
				"Confirm on overview should land back at the same lamp")
	for code in [KEY_Q, KEY_E]:
		await _key(code)
		_check(main.picker.is_zoomed() and main.picker.selected_level == 0 and main.picker.island_id == 0, "Rotation shortcut leaked into island view")
	await _key(KEY_L)
	for code in [KEY_E, KEY_Q]:
		await _key(code)
		_check(not main.picker.is_zoomed() and main.picker.selected_level == 0 and main.picker.island_id == 0, "Rotation shortcut leaked into chart")
	await _key(KEY_RIGHT)
	_check(not main.picker.is_zoomed() and main.picker.island_id == 2, "Right should reveal the next harbour")
	await _key(KEY_ENTER)
	_check(not main.picker.is_zoomed() and main.state.is_empty(), "Entered the bridge island before the lessons")
	for idx in GameData.lights_required(2):
		GameData.record_win(idx, String(GameData.get_level(idx).solution).length())
	main.picker.refresh()
	# Both approaches point along a walkable fork at the destination.
	# Keep the previous direction pressed beyond the repeat delay.
	main.picker.jump_to_island(3)
	held.keycode = KEY_UP
	held.pressed = true
	get_viewport().push_input(held, true)
	await _key(KEY_ENTER)
	main._process(0.5)
	var bridge_start: int = 2 * GameData.PER_ISLAND
	_check(main.picker.station_level() == bridge_start and not main.transition.visible,
			"Held key walked past the first lamp on the bridge island")
	held.pressed = false
	get_viewport().push_input(held, true)
	_check(main.story.visible and main.story.story_key() == "island_2", "Missing bridge arrival")
	main._process(0.25)
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	main.picker.jump_to_island(1)
	var down: InputEventJoypadButton = InputEventJoypadButton.new()
	down.button_index = JOY_BUTTON_DPAD_DOWN
	down.pressed = true
	get_viewport().push_input(down, true)
	await _pad(JOY_BUTTON_A)
	main._process(0.5)
	_check(main.picker.station_level() == bridge_start and not main.transition.visible,
			"Held D-pad walked past the first lamp on the bridge island")
	down.pressed = false
	get_viewport().push_input(down, true)
	for direction: Key in [KEY_UP, KEY_UP, KEY_RIGHT, KEY_RIGHT]:
		await _key(direction)
	var second: int = bridge_start + 1
	_check(main.picker.station_level() == second, "Missed upper bridge fork")
	await _key(KEY_ENTER)
	_check(not main.transition.visible and main.state.is_empty(), "Skipped the bridge introduction")
	GameData.record_win(second - 1, 8)
	main.picker.refresh()
	main.picker.island_canvas.stage_clicked.emit(second)
	_check(not main.story.visible, "Bridge selection played an interlude")
	_check(main.transition.visible and main.transition.index == second, "Selection skipped the level name")
	await _key(KEY_Q)
	await _key(KEY_SPACE)
	_finish_intro(main)
	_check(main.history.is_empty() and not main._busy, "Input leaked through level title")
	_check(main.level_idx == second and main.hud.visible and main.pixel_container.visible, "Bridge island entry")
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
	for code: Key in [KEY_SLASH, KEY_I]:
		await _key(code)
		_check(not main.modals.is_open() and main.state == state, "Retired shortcut changed gameplay")
	await _key(KEY_ESCAPE)
	_check(main.modals.current_modal == "pause", "Pause did not open")
	var keyboard := {"close": "Esc", "reset": "R", "achievements": "J", "levels": "L", "language": "Tab"}
	_check_shortcuts(main.modals, keyboard)
	for code: Key in [KEY_SLASH, KEY_I]:
		await _key(code)
		_check(main.modals.current_modal == "pause" and main.modals._focused_name() == "close",
				"Retired shortcut changed pause menu")
	for page: String in ["keyboard", "language", "graphics"]:
		if page == "language":
			await _key(KEY_TAB)
		else:
			main.modals.content_vb.find_child(page, true, false).grab_focus()
			await _key(KEY_ENTER)
		_check(main.modals.current_modal == page, "Pause selection missed " + page)
		await _key(KEY_ESCAPE)
		_check(main.modals.current_modal == "pause" and main.modals._focused_name() == page, "Lost pause focus after " + page)
	await _key(KEY_J)
	_check(main.modals.current_modal == "achievements", "Missing J shortcut")
	await _key(KEY_ESCAPE)
	_check(main.modals._focused_name() == "graphics", "Achievement shortcut moved cursor")
	var language: String = GameData.prefs.lang
	main.modals.content_vb.find_child("language", true, false).grab_focus()
	await _key(KEY_LEFT)
	_check(GameData.prefs.lang != language and main.modals._focused_name() == "language", "Inline language switch or focus")
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	_check(GameData.prefs.lang == language and main.modals._focused_name() == "language", "Pad language switch or focus")
	main._stick_move(Vector2.RIGHT, 0.1)
	var adjacent: String = GameData.prefs.lang
	main._stick_move(Vector2.RIGHT, 0.5)
	_check(adjacent != language and adjacent == GameData.prefs.lang, "Holding the stick scrolled through languages")
	main._stick_move(Vector2.LEFT, 0.1)
	main._stick_move(Vector2.ZERO, 0.1)
	_check(language == GameData.prefs.lang, "Could not return to previous language")
	main.modals.content_vb.find_child("graphics", true, false).grab_focus()
	InputGlyphs.select_pad(0)
	_check_shortcuts(main.modals, {"close": InputGlyphs.glyph("menu"), "reset": InputGlyphs.glyph("reset"),
			"achievements": InputGlyphs.glyph("hint"),
			"levels": InputGlyphs.glyph("levels")})
	_check(main.modals._focused_name() == "graphics", "Gamepad switch moved pause focus")
	await _pad(JOY_BUTTON_DPAD_DOWN)
	for page: String in ["keyboard", "gamepad"]:
		await _pad(JOY_BUTTON_DPAD_DOWN)
		_check(main.modals._focused_name() == page, "Cannot reach " + page + " with gamepad")
		await _pad(JOY_BUTTON_A)
		_check(main.modals.current_modal == page, "Gamepad could not open " + page)
		await _pad(JOY_BUTTON_B)
		_check(main.modals.current_modal == "pause" and main.modals._focused_name() == page, "Gamepad lost focus after " + page)
	InputGlyphs.select_touch()
	_check_shortcuts(main.modals, {})
	_check(main.modals._focused_name() == "gamepad", "Touch switch moved pause focus")
	await _key(KEY_SHIFT)
	_check_shortcuts(main.modals, keyboard)
	await _key(KEY_L)
	_check(main.picker.is_zoomed() and main.picker.selected_level == second and not main.modals.is_open(), "L missed current island from pause")
	main.picker.go_back()
	main.picker.go_back()
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	_check(not main.modals.is_open() and not title.active and main.state == state, "Pause return reset play")
	await _key(KEY_ESCAPE)
	await _confirm(main.modals.content_vb.find_child("close", true, false))
	_check(not title.active and main.hud.visible and main.pixel_container.visible, "Pause resume")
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
	_check(not main.title_screen.active and main.hud.visible and not main.transition.visible, "Save did not boot into play")
	_check(main.level_idx == second and main.state == before_push and main.history.size() == 1, "Wrong saved board or history")
	await _key(KEY_ESCAPE)
	await _key(KEY_R)
	_check(not main.modals.is_open() and main.state.steps == 0 and main.history.is_empty(), "R did not restart from pause")
	await _key(KEY_E)
	_finish_action(main)
	await _pad(JOY_BUTTON_START)
	_check(main.modals.current_modal == "pause" and main.state.steps == 1, "Gamepad pause lost turn")
	await _pad(JOY_BUTTON_X)
	_check(not main.modals.is_open() and main.state.steps == 0 and main.history.is_empty(), "Gamepad restart from pause")
	await _pad(JOY_BUTTON_START)
	await _pad(JOY_BUTTON_BACK)
	_check(main.picker.is_zoomed() and main.picker.selected_level == second and not main.modals.is_open(), "Gamepad levels from pause")
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	main.queue_free()
	await _settle()


func _check_after_clear() -> void:
	var game: Node = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	game.set_process(false)
	GameData.prefs.reduced = false
	GameData.prefs.lang = "zh"
	game.start_level(0)
	for key: String in String(GameData.get_level(0).solution):
		game.execute_world_key(key)
		_finish_action(game)
	_check(game.transition.heading == GameData.island_name(0) and not game.transition.caption.is_empty()
			and not game.modals.visible, "Missing harbour or clear lettering")
	_check(GameData.is_cleared(0) and GameData.resume_level() == 0, "Map progress not committed")
	game._process(0.05)
	await _key(KEY_ENTER)
	_finish_intro(game)
	_check(game.picker.visible and game.picker.is_zoomed() and game.picker.selected_level == 0, "Clear should stay at the solved level")
	for tick in 60:
		game._process(1.0 / 30.0)
	_check(game.picker.selected_level == 0 and game.picker.station_level() == 0,
			"Map advanced or blocked navigation after clear")
	await _key(KEY_RIGHT)
	_check(game.picker.station_level() == -1, "Skipped path")
	await _key(KEY_RIGHT)
	_check(game.picker.selected_level == 1 and GameData.resume_level() == 0, "Manual choice should not replace saved position")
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
	for key: String in String(GameData.get_level(0).solution):
		game.execute_world_key(key)
		_finish_action(game)
	_finish_intro(game)
	_check(game.picker.selected_level == 0 and GameData.resume_level() == 0, "Replay must stay at the solved level")
	await _key(KEY_ESCAPE)
	_check(not game.picker.is_zoomed() and not game.modals.is_open(), "Esc skipped the chart")
	await _key(KEY_ESCAPE)
	_check(game.modals.current_modal == "pause" and not game.modals.can_resume, "Solved board offered as suspended")
	await _key(KEY_ESCAPE)
	_check(not game.modals.is_open() and not game.picker.is_zoomed(), "Closing pause restored the island instead of the chart")
	await _key(KEY_L)
	game._save_before_quit()
	GameData.load_save()
	game._resume_journey()
	for frame in 60:
		if game.picker.island_canvas.zoom_progress == 1.0:
			break
		await get_tree().process_frame
	_check(game.picker.is_zoomed() and game.picker.selected_level == 0 and game.state.is_empty(), "Continue after clear")
	await _key(KEY_ENTER)
	_finish_intro(game)
	_check(game.level_idx == 0 and not game.is_win and game.hud.visible, "Replay after Continue")
	game._handle_action("levels")
	await _key(KEY_L)
	await _key(KEY_RIGHT)
	await _key(KEY_L)
	_check(game.picker.station_level() == 0, "L did not return from a locked preview")
	_check(game.picker.island_canvas._arrival_layout(true).verb == GameData.loc("重玩", "Restart"),
			"Solved stop must show Restart")
	# Confirm is intentionally gated during the 0.42 s camera move.
	if game.picker.island_canvas.zoom_progress < 1.0:
		game._handle_key_press(KEY_ENTER)
		_check(game.picker.visible and not game.transition.visible, "Accidental confirmation during zoom")
		game.picker.island_canvas._process(1.0)
	await _key(KEY_ENTER)
	# Entering a level always replays the intro and starts from the initial state.
	_finish_intro(game)
	_check(not game.picker.visible and game.hud.visible and game.level_idx == 0 and game.state.steps == 0,
			"Failed to return to replay")
	game._save_before_quit()
	GameData.load_save()
	game._resume_journey()
	_check(game.hud.visible and not game.picker.visible and game.state.steps == 0,
			"Restarting a completed puzzle at step zero must restore the board")
	game.queue_free()
	await _settle()
