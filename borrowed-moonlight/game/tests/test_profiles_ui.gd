extends Node

## Real quay, modal, transition and puzzle on a disposable player profile.
var game: Node
var failures := 0
var checks := 0


func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 15:
			printerr("Profiles UI failure: ", why)


func key(code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.pressed = pressed
		get_viewport().push_input(ev, true)


func pad(code: JoyButton) -> void:
	for pressed in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = code
		ev.pressed = pressed
		get_viewport().push_input(ev, true)


func page(id: String) -> void:
	if game.picker.visible and game.picker.is_zoomed():
		key(KEY_ESCAPE)
		check(not game.picker.is_zoomed() and not game.modals.is_open(), "walk back before " + id)
	key(KEY_ESCAPE)
	check(game.modals.current_modal == "pause", "pause before " + id)
	check(game.modals.content_vb.find_child("saves", true, false) == null, "save submenu still visible")
	activate(id)


func frames() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if game.modals.is_open():
		var card: Rect2 = game.modals.card.get_global_rect()
		check(get_viewport().get_visible_rect().encloses(card), "cropped modal")
		for child in game.modals.content_vb.find_children("*", "Control", true, false):
			check(card.grow(1.0).encloses(child.get_global_rect()), "control outside card " + str(child.name))


func finish() -> void:
	for tick in 150:
		if not game.transition.visible and not game._busy:
			return
		game._process(0.05)
	check(false, "transition never settled")


func activate(id: String) -> void:
	var control: Control = game.modals.content_vb.find_child(id, true, false)
	check(control != null, "missing " + id)
	if control != null:
		control.grab_focus()
		key(KEY_ENTER)


func check_arrival(context: String) -> void:
	var opening := context in ["first confirm", "empty slot", "retry", "replacement"]
	if opening:
		check(game.title_screen.active and not game.story.visible, context + " missing quay")
		for i in TitleScreen.STEPS:
			key(KEY_RIGHT)
			game.title_screen._process(0.2)
	check(game.story.visible == opening, context + " wrong prologue state")
	if opening:
		check(game.story._narration.is_visible_in_tree() and not game.story._narration.text.is_empty(),
				context + " missing prologue caption")
		check(not game.picker.visible and game.state.is_empty(), "gameplay beneath prologue")
		if context == "first confirm":
			# Finish the quay handoff before reading the six-page opening.
			for frame in 20:
				game._process(0.1)
			for page_index in 6:
				check(game.story.visible and game.story.story_key() == "prologue"
						and game.story.page == page_index and game.story.is_last_page() == (page_index == 5)
						and not game.picker.visible, "wrong opening page %d" % (page_index + 1))
				key(KEY_ENTER)
		elif context == "empty slot":
			pad(JOY_BUTTON_B)
		elif context == "retry":
			for frame in 180:
				game._process(0.1)
			check(game.story.visible and game.story.page == 0, "prologue auto-advanced")
			key(KEY_ESCAPE)
		else:
			key(KEY_ESCAPE)
	# Allow a deferred landfall to fire, including after a reload or slot change.
	game._process(0.3)
	check(not game.story.visible and GameData.story_seen("prologue") and GameData.story_seen("island_0"),
			context + " did not finish the opening in one visit")
	check(game.picker.visible and game.picker.is_zoomed() and game.picker.island_id == 0
			and game.picker.selected_level == 0 and game.picker.station_level() == 0,
			context + " did not open the first stop")
	check(not game.title_screen.active and not game.modals.is_open() and not game.transition.visible,
			context + " left an overlay or skipped the chart")
	check(game.state.is_empty() and game.history.is_empty() and not game.hud.visible and not game.pixel_container.visible,
			context + " exposed a board before confirmation")


func reboot() -> void:
	game._save_before_quit()
	game.free()
	GameData.load_save()
	game = preload("res://scenes/main.tscn").instantiate()
	add_child(game)
	game.set_process(false)


func check_puzzle_chart(before: Dictionary) -> void:
	var cursor: int = game.level_idx
	var checkpoint: Dictionary = GameData.prefs.session.duplicate(true)
	var stack: Array = game.history.duplicate(true)
	for source in ["pause", "keyboard", "shortcut", "pad"]:
		match source:
			"pause":
				key(KEY_ESCAPE)
				activate("levels")
			"keyboard": key(KEY_L)
			"shortcut":
				key(KEY_ESCAPE)
				key(KEY_L)
			"pad": pad(JOY_BUTTON_BACK)
		var map: LevelPickerUI = game.picker
		check(map.visible and map.is_zoomed() and map.island_canvas.zoom_progress == 1.0, source + " skipped the island")
		check(map.island_id == GameData.island_for(cursor) and map.selected_level == cursor and map.station_level() == cursor,
				source + " lost the current stop")
		check(not game.hud.visible and not game.modals.is_open(), source + " left an overlay")
		if source == "pad":
			pad(JOY_BUTTON_B)
		else:
			key(KEY_BACKSPACE)
		check(map.visible and not map.is_zoomed() and map.selected_level == cursor, source + " skipped the overview")
		if source == "pad":
			pad(JOY_BUTTON_B)
		else:
			key(KEY_BACKSPACE)
		check(not map.visible and game.hud.visible and game.state == before and game.history == stack and GameData.prefs.session == checkpoint,
				source + " chart reset the puzzle")


func run_profile(language: String, window: Vector2i) -> void:
	GameData.store = GameData.Store.new()
	GameData.store.directory = "user://qa-%d/" % Time.get_ticks_usec()
	GameData.load_save()
	GameData.prefs.lang = language
	GameData.prefs.sfx_enabled = false
	GameData.prefs.reduced = true
	get_window().size = window
	game = preload("res://scenes/main.tscn").instantiate()
	add_child(game)
	game.set_process(false)
	await frames()
	check_arrival("first confirm")
	key(KEY_RIGHT)
	key(KEY_ENTER)
	check(game.picker.station_level() == -1 and not game.transition.visible, "path entered a puzzle")
	var midway: Dictionary = game.picker.snapshot()
	reboot()
	check(game.picker.snapshot() == midway and game.picker.station_level() == -1, "lost path tile")
	key(KEY_RIGHT)
	key(KEY_ENTER)
	check(not GameData.is_level_unlocked(1) and game.state.is_empty(), "preview unlocked a lamp")
	key(KEY_L)
	key(KEY_RIGHT)
	reboot()
	check(not game.picker.is_zoomed() and game.picker.island_id == 2, "lost overview selection")
	key(KEY_L)
	check(game.picker.station_level() == 1, "lost point of departure")
	key(KEY_A)
	key(KEY_A)
	check_arrival("return before first puzzle")
	check(GameData.story_seen("prologue") and GameData.cleared_count() == 0, "browsing altered progress")
	for i in [0, 1, 2, 3, 4]:
		GameData.record_win(i, 7)
	# Returning to the overview must cancel the repeat from the local walk.
	var held := InputEventKey.new()
	held.keycode = KEY_RIGHT
	held.pressed = true
	get_viewport().push_input(held, true)
	key(KEY_BACKSPACE)
	game._process(0.35)
	held.pressed = false
	get_viewport().push_input(held, true)
	check(not game.picker.is_zoomed() and game.picker.island_id == 0, "held walk changed overview focus")
	key(KEY_RIGHT)
	key(KEY_ENTER)
	# Both presses may arrive in the same frame as the zoom. The western
	# jetty must not ferry us straight back before the first island story.
	pad(JOY_BUTTON_DPAD_LEFT)
	pad(JOY_BUTTON_DPAD_LEFT)
	game._process(0.05)
	check(game.story.visible and game.story.story_key() == "island_2"
			and game.picker.station_level() == 18, "left Duskbridge before its story")
	game._process(0.25)
	pad(JOY_BUTTON_B)
	for i in [18, 19]:
		GameData.record_win(i, 7)
	game.start_level(20)
	game.execute_world_key("Q")
	finish()
	var before: Dictionary = game.state.duplicate(true)
	check(game.history.size() == 1, "seed undo")
	check_puzzle_chart(before)
	var rim: Color = game.biome_env.rim_light.light_color
	key(KEY_L)
	key(KEY_L)
	key(KEY_Q)
	check(game.picker.island_id == 2 and game.state == before, "Q changed map")
	key(KEY_LEFT)
	key(KEY_ENTER)
	check(game.picker.is_zoomed() and game.picker.island_id == 0, "overview action started puzzle")
	reboot()
	check(game.picker.is_zoomed() and game.picker.island_id == 0 and game.state.is_empty(), "reboot lost preview")
	check(GameData.slot_summaries()[0].level == 20, "chart cursor displaced suspended puzzle in save picker")
	page("resume_level")
	finish()
	check(game.biome_env.rim_light.light_color == rim, "preview lighting leaked")
	check(game.state == before and game.history.size() == 1, "preview changed the suspended puzzle")
	var menu: ModalManager = game.modals
	page("new_game")
	await frames()
	check(menu.current_modal == "new_game" and menu._focused_name() == "slot_1", "first empty slot")
	key(KEY_L)
	check(menu.current_modal == "new_game" and not game.picker.visible, "level shortcut leaked through modal")
	activate("slot_0")
	await frames()
	check(menu.current_modal == "overwrite" and menu._focused_name() == "back", "unsafe default")
	key(KEY_ENTER)
	check(menu.current_modal == "new_game" and menu._focused_name() == "slot_0", "cancel and focus")
	pad(JOY_BUTTON_B)
	check(menu.current_modal == "pause" and menu._focused_name() == "new_game" and game.state == before, "cancel changed board or focus")
	activate("new_game")
	pad(JOY_BUTTON_A)
	check_arrival("empty slot")
	check(GameData.prefs.started and GameData.store.active_slot == 1, "new selection was not committed")
	game._save_before_quit()
	GameData.load_save()
	game._resume_journey()
	check(GameData.store.active_slot == 1 and not game.title_screen.active, "new selection lost on return")
	check_arrival("continue before first puzzle")
	key(KEY_ENTER)
	check(game.transition.visible and game.transition.index == 0, "new game bypassed intro")
	finish()
	check(game.level_idx == 0 and not game.title_screen.active and game.history.is_empty() and game.continuous_turn == 0, "fresh board")
	check(GameData.cleared_count() == 0 and GameData.store.active_slot == 1, "new progress")
	check(GameData.prefs.achievements.has("FIRST_CLEAR") and GameData.prefs.lang == language, "shared unlocks or settings lost")
	# Entering the board counts as starting, even before the first move.
	GameData.load_save()
	check(not GameData.prefs.session.get("arrival", false), "arrival flag persisted after entering 01")
	page("load_game")
	activate("slot_0")
	finish()
	page("load_game")
	activate("slot_1")
	finish()
	check(not game.picker.visible and not game.title_screen.active and game.level_idx == 0 and game.history.is_empty(),
			"unmoved puzzle incorrectly treated as an unstarted journey")
	game.execute_world_key("R")
	finish()
	var second: Dictionary = game.state.duplicate(true)
	page("load_game")
	await frames()
	check(menu._focused_name() == "slot_0", "load target")
	key(KEY_ENTER)
	finish()
	check(game.state == before and game.history.size() == 1 and GameData.cleared_count() == 7, "slot one turn or progress lost")
	game.undo_move()
	finish()
	check(game.state == PuzzleEngine.initial(GameData.get_level(20)), "slot one undo")
	page("new_game")
	GameData.store.blocked[GameData.Store.PROGRESS] = true
	activate("slot_2")
	await frames()
	check(menu.current_modal == "slot_error" and GameData.store.active_slot == 0, "failure changed slot")
	check(GameData.is_cleared(0) and GameData.slot_summaries()[2].used == false, "failure reset progress")
	key(KEY_ESCAPE)
	check(game._save_warning.is_visible_in_tree(), "slot error dismissed the persistent save warning")
	GameData.store.blocked.clear()
	activate("slot_2")
	check_arrival("retry")
	check(not game._save_warning.visible, "slot retry left the save warning visible")
	check(GameData.store.active_slot == 2 and GameData.cleared_count() == 0, "retry")
	page("new_game")
	check(menu._focused_name() == "back", "full profile defaults to overwrite")
	activate("slot_0")
	activate("overwrite")
	check_arrival("replacement")
	check(game.level_idx == 0 and GameData.store.active_slot == 0 and GameData.cleared_count() == 0, "explicit replacement")
	GameData.load_save()
	page("load_game")
	activate("slot_2")
	# Switching slots now takes place on the chart. Restore that exact
	# checkpoint, including the home lamp behind it.
	check(game.picker.visible and not game.picker.is_zoomed() and game.picker.island_id == 0,
			"inactive slot did not remember the chart")
	key(KEY_L)
	check_arrival("resume inactive slot before first puzzle")
	page("load_game")
	activate("slot_1")
	check(not game.picker.visible and not game.transition.visible, "existing puzzle reopened chart or intro")
	finish()
	check(game.state == second, "replacing slot 1 damaged slot 2")
	key(KEY_ESCAPE)
	for k: Key in [KEY_M, KEY_O, KEY_P, KEY_N]:
		key(k)
	check(not GameData.developer_mode, "incorrect code accepted")
	for k: Key in [KEY_M, KEY_O, KEY_O, KEY_N]:
		key(k)
	check(GameData.developer_mode and not GameData.switch_slot(0, true), "developer changed normal profile")
	check(menu.current_modal == "pause" and menu._focused_name() == "close", "developer toggle must keep focus")
	check(menu.content_vb.find_child("new_game", true, false) and menu.content_vb.find_child("load_game", true, false), "slot actions moved")
	for b: JoyButton in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_SHOULDER]:
		pad(b)
	check(not GameData.developer_mode and game.state == second, "controller did not restore normal puzzle")
	check(menu.current_modal == "pause" and menu._focused_name() == "close", "controller lost focus after restore")
	for k: Key in [KEY_M, KEY_O, KEY_O, KEY_N]:
		key(k)
	activate("load_game")
	check(not GameData.developer_mode and menu.current_modal == "load_game", "slot access must restore normal profile")
	menu.close_modal()
	GameData.load_save()
	check(not GameData.developer_mode and GameData.store.active_slot == 1, "relaunch active save")
	check(GameData.restore_session(0).get("state") == second and GameData.prefs.lang == language, "cold restore")
	# A v4 save can point to a level that now has a higher light cost.
	# Continuing previews the lock. It must never autosave a different puzzle.
	game.state = {}
	GameData.prefs.level = 80
	GameData.prefs.session = {"level": 80, "layout": GameData.Store.signature(GameData.get_level(80)), "moves": "Q"}
	GameData.prefs.record = {}
	for i in 24:
		GameData.prefs.record[str(i)] = true
	GameData.save_progress()
	game._resume_journey()
	check(game.picker.visible and not game.picker.is_zoomed() and game.picker.selected_level == 80 and not game.transition.visible,
			"locked continue skipped overview")
	key(KEY_ESCAPE)
	check(game.modals.current_modal == "pause" and not game.modals.can_resume, "locked preview allowed resuming")
	GameData.load_save()
	check(GameData.prefs.level == 80 and GameData.prefs.session.moves == "Q", "locked continue erased checkpoint")
	# A charted island can still have one locked puzzle. Focus that stop
	# so the player sees both remaining finale conditions.
	for i in range(24, 54):
		GameData.prefs.record[str(i)] = true
	GameData.prefs.record["54"] = true
	GameData.prefs.record["63"] = true
	game._resume_journey()
	check(game.picker.visible and game.picker.is_zoomed() and game.picker.selected_level == 80,
			"locked finale needs its own destination")
	key(KEY_ENTER)
	check(not game.transition.visible and GameData.prefs.session.moves == "Q", "opened locked finale")
	game.queue_free()
	await get_tree().process_frame


func _ready() -> void:
	if DisplayServer.get_name() != "headless" or not OS.get_user_data_dir().get_file().begins_with("qa-"):
		get_tree().quit(1)
		return
	for window in [Vector2i(1280, 720), Vector2i(1280, 960), Vector2i(2520, 1080)]:
		for language in ["zh", "en"]:
			await run_profile(language, window)
	print("Profile UI checks %d, failures %d" % [checks, failures])
	if failures == 0:
		print("PROFILE UI CHECK PASSED")
	get_tree().quit(1 if failures else 0)
