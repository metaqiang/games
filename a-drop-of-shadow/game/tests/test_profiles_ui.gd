extends Node

## Real title, modal, transition and puzzle on a disposable player profile.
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


func click(node: Control) -> void:
	check(node != null and node.is_visible_in_tree(), "not clickable")
	if node == null:
		return
	var point := node.get_global_rect().get_center()
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.position = point
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		get_viewport().push_input(ev, true)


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
	var opening := context in ["first click", "empty slot", "retry", "replacement"]
	check(game.story.visible == opening, context + " wrong prologue state")
	if opening:
		check(not game.picker.visible and game.state.is_empty(), "gameplay beneath prologue")
		if context == "empty slot":
			pad(JOY_BUTTON_B)
		elif context == "retry":
			for frame in 180:
				game._process(0.1)
		else:
			key(KEY_ESCAPE)
	check(game.picker.visible and game.picker.is_zoomed() and game.picker.island_id == 0 and game.picker.selected_level == 0,
			context + " did not open the first stop")
	check(not game.title_screen.active and not game.modals.is_open() and not game.transition.visible,
			context + " left an overlay or skipped the chart")
	check(game.state.is_empty() and game.history.is_empty() and not game.hud.visible and not game.pixel_container.visible,
			context + " exposed a board before confirmation")


func leave_island() -> void:
	key(KEY_ESCAPE)
	check(game.picker.visible and not game.picker.is_zoomed(), "island back skipped overview")
	key(KEY_ESCAPE)
	check(game.title_screen.active and not game.picker.visible, "overview did not return to title")


func check_puzzle_chart(before: Dictionary) -> void:
	var cursor: int = game.level_idx
	var checkpoint: Dictionary = GameData.prefs.session.duplicate(true)
	var stack: Array = game.history.duplicate(true)
	for source in ["pause", "keyboard", "hud", "pad"]:
		match source:
			"pause":
				key(KEY_ESCAPE)
				activate("levels")
			"keyboard": key(KEY_L)
			"hud": click(game.hud.btn_levels)
			"pad": pad(JOY_BUTTON_BACK)
		var map: LevelPickerUI = game.picker
		check(map.visible and map.is_zoomed() and map.island_canvas.zoom_progress == 1.0, source + " skipped the island")
		check(map.island_id == GameData.island_for(cursor) and map.selected_level == cursor and map.island_canvas._last_open_level == cursor,
				source + " lost the current stop")
		check(not game.hud.visible and not game.modals.is_open(), source + " left an overlay")
		if source == "pad":
			pad(JOY_BUTTON_B)
		else:
			key(KEY_ESCAPE)
		check(map.visible and not map.is_zoomed() and map.selected_level == cursor, source + " skipped the overview")
		if source == "pad":
			pad(JOY_BUTTON_B)
		else:
			key(KEY_ESCAPE)
		check(not map.visible and game.hud.visible and game.state == before and game.history == stack and GameData.prefs.session == checkpoint,
				source + " chart reset the puzzle")


func check_map_home(before: Dictionary, rim: Color) -> void:
	# Browse Sunwake 02 while Hillside Rain is still in progress.
	var checkpoint: Dictionary = GameData.prefs.session.duplicate(true)
	var stack: Array = game.history.duplicate(true)
	var turn: float = game.continuous_turn
	var music := [GameData.prefs.bgm_enabled, GameData.prefs.bgm_vol]
	key(KEY_L)
	game.picker.jump_to_island(0)
	key(KEY_ENTER)
	key(KEY_RIGHT)
	check(game.picker.is_zoomed() and game.picker.selected_level == 1 and game.cavern._island == 0,
			"wrong island preview before Home")
	check(game.picker.btn_home.is_visible_in_tree(), "missing Home at island scale")
	game.picker.btn_home.pressed.emit()
	for source in ["button", "keyboard", "pad"]:
		check(game.title_screen.active and game._at_title and not game.picker.visible and not game.hud.visible,
				source + " did not go straight home")
		check(game.level_idx == 11 and GameData.prefs.level == 11 and GameData.prefs.session == checkpoint,
				source + " saved a preview instead of the puzzle")
		if source == "pad":
			break
		game._title_action("levels")
		check(game.picker.visible and game.picker.is_zoomed() and game.picker.selected_level == 1,
				"Levels lost the selected stop")
		if source == "button":
			key(KEY_HOME)
		else:
			key(KEY_ESCAPE)
			check(game.picker.visible and not game.picker.is_zoomed() and game.picker.btn_home.is_visible_in_tree(),
					"missing Home on overview")
			pad(JOY_BUTTON_Y)
	game._title_action("play")
	check(not game._at_title and game.hud.visible and not game.transition.visible and game.state == before,
			"Continue entered a preview or restarted the puzzle")
	check(game.history == stack and game.continuous_turn == turn, "Home lost undo history or orientation")
	check(game.cavern._island == 1 and game.cavern._level == 1 and game.biome_env.rim_light.light_color == rim,
			"Continue kept the preview scenery")
	check([GameData.prefs.bgm_enabled, GameData.prefs.bgm_vol] == music, "Home modified music settings")
	game.undo_move()
	finish()
	check(game.state == PuzzleEngine.initial(GameData.get_level(11)), "undo failed after returning home")
	game.execute_world_key("Q")
	finish()
	check(game.state == before and GameData.prefs.session == checkpoint, "replaying the turn changed the checkpoint")


func check_title_layout(title: TitleScreen) -> void:
	var frame := Rect2(Vector2.ZERO, title.size)
	for point in [TitleScreen.MOON, TitleScreen.BOAT, TitleScreen.CAT]:
		check(frame.has_point(title._point(point)), "title artwork cropped")
	var language := title._language.get_rect()
	check(frame.encloses(language), "language switch cropped")
	for chinese in [true, false]:
		var mark := title._logo_rect(chinese)
		check(mark.size.x == 384 and mark.size.y == (108 if chinese else 78), "wordmark pixel grid changed")
		check(frame.encloses(mark) and not mark.intersects(language), "wordmark clipped or obscured")
		check(mark.end.y + 3.0 < title._buttons[0].position.y, "wordmark covers first action")
	var bottom := 0.0
	for button in title._buttons:
		var box := button.get_rect()
		check(frame.encloses(box) and box.position.y >= bottom and not box.intersects(language),
				"title action clipped or overlapping: " + button.name)
		bottom = box.end.y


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
	var title: TitleScreen = game.title_screen
	check_title_layout(title)
	var menu: ModalManager = game.modals
	check(not title.get_node("new_game").visible and not title.get_node("load_game").visible, "duplicate initial actions")
	check(not title.get_node("levels").visible, "duplicate initial chart action")
	click(title.get_node("play"))
	await frames()
	check_arrival("first click")
	game.picker.btn_home.pressed.emit()
	check(title.active and not game.picker.visible and not GameData.prefs.started, "first stop home started a puzzle")
	game._title_action("play")
	check_arrival("return before first puzzle")
	leave_island()
	await frames()
	check(title.active and not game.picker.visible and not GameData.prefs.started, "first chart return")
	check(not FileAccess.file_exists(GameData.store.directory.path_join(GameData.Store.PROGRESS)), "browsing created a save")
	GameData.record_win(0, 2)
	GameData.record_win(10, 7)
	game.start_level(11)
	game.execute_world_key("Q")
	finish()
	var before: Dictionary = game.state.duplicate(true)
	check(game.history.size() == 1, "seed undo")
	check_puzzle_chart(before)
	var rim: Color = game.biome_env.rim_light.light_color
	game._show_title()
	await frames()
	check(title.get_node("levels").visible, "returning player lost level select")
	click(title.get_node("levels"))
	check(game.picker.visible and not game.picker.is_zoomed() and game.picker.island_id == 1, "title chart did not open overview")
	key(KEY_Q)
	check(game.picker.island_id == 1 and game.state == before, "Q changed the map or suspended puzzle")
	key(KEY_LEFT)
	check(game.picker.island_id == 0, "chart preview did not switch island")
	key(KEY_ENTER)
	check(game.picker.is_zoomed() and not game.transition.visible, "overview action started puzzle")
	leave_island()
	game._title_action("play")
	check(game.biome_env.rim_light.light_color == rim, "preview lighting leaked into resumed puzzle")
	check_map_home(before, rim)
	game._show_title()
	await frames()
	check(game.state == before and game.history.size() == 1, "preview changed the active puzzle")
	check(title.get_node("new_game").visible and not title.get_node("load_game").visible, "one save menu")
	click(title.get_node("new_game"))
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
	check(not menu.is_open() and game.state == before, "cancel changed board")
	game._title_action("new_game")
	pad(JOY_BUTTON_A)
	check_arrival("empty slot")
	check(GameData.prefs.started and GameData.store.active_slot == 1, "new selection was not committed")
	leave_island()
	GameData.load_save()
	check(title.active and GameData.store.active_slot == 1 and GameData.prefs.session.get("arrival", false),
			"new selection lost on return")
	key(KEY_ENTER)
	check_arrival("continue before first puzzle")
	key(KEY_ENTER)
	check(game.transition.visible and game.transition.index == 0, "new game bypassed intro")
	finish()
	check(game.level_idx == 0 and not game._at_title and game.history.is_empty() and game.continuous_turn == 0, "fresh board")
	check(GameData.cleared_count() == 0 and GameData.store.active_slot == 1, "new progress")
	check(GameData.prefs.achievements.has("FIRST_CLEAR") and GameData.prefs.lang == language, "shared unlocks or settings lost")
	# Entering the board counts as starting, even before the first move.
	GameData.load_save()
	check(not GameData.prefs.session.get("arrival", false), "arrival flag persisted after entering 01")
	game._show_title()
	game._title_action("load_game")
	activate("slot_0")
	finish()
	game._show_title()
	game._title_action("load_game")
	activate("slot_1")
	finish()
	check(not game.picker.visible and not game._at_title and game.level_idx == 0 and game.history.is_empty(),
			"unmoved puzzle incorrectly treated as an unstarted journey")
	game.execute_world_key("R")
	finish()
	var second: Dictionary = game.state.duplicate(true)
	game._show_title()
	await frames()
	check(title.get_node("load_game").visible, "missing load action")
	check_title_layout(title)
	click(title.get_node("load_game"))
	await frames()
	check(menu._focused_name() == "slot_0", "load target")
	key(KEY_ENTER)
	finish()
	check(game.state == before and game.history.size() == 1 and GameData.cleared_count() == 2, "slot one turn or progress lost")
	game.undo_move()
	finish()
	check(game.state == PuzzleEngine.initial(GameData.get_level(11)), "slot one undo")
	game._show_title()
	game._title_action("new_game")
	GameData.store.blocked[GameData.Store.PROGRESS] = true
	activate("slot_2")
	await frames()
	check(menu.current_modal == "slot_error" and GameData.store.active_slot == 0, "failure changed slot")
	check(GameData.is_cleared(0) and GameData.slot_summaries()[2].used == false, "failure reset progress")
	GameData.store.blocked.clear()
	key(KEY_ESCAPE)
	activate("slot_2")
	check_arrival("retry")
	check(GameData.store.active_slot == 2 and GameData.cleared_count() == 0, "retry")
	leave_island()
	game._title_action("new_game")
	check(menu._focused_name() == "back", "full profile defaults to overwrite")
	activate("slot_0")
	activate("overwrite")
	check_arrival("replacement")
	check(game.level_idx == 0 and GameData.store.active_slot == 0 and GameData.cleared_count() == 0, "explicit replacement")
	leave_island()
	GameData.load_save()
	game._title_action("load_game")
	activate("slot_2")
	check_arrival("resume inactive slot before first puzzle")
	leave_island()
	game._title_action("load_game")
	activate("slot_1")
	check(not game.picker.visible and not game.transition.visible, "existing puzzle reopened chart or intro")
	finish()
	check(game.state == second, "replacing slot 1 damaged slot 2")
	game._show_title()
	game._title_action("settings")
	activate("developer_mode")
	check(GameData.developer_mode and not title.get_node("new_game").visible and not title.get_node("load_game").visible, "developer actions")
	check(not GameData.switch_slot(0, true), "developer changed normal profile")
	key(KEY_ESCAPE)
	game._title_action("new_game")
	check(not menu.is_open(), "developer title bypass")
	GameData.load_save()
	check(not GameData.developer_mode and GameData.store.active_slot == 1, "relaunch active save")
	check(GameData.restore_session(0).get("state") == second and GameData.prefs.lang == language, "cold restore")
	# A v4 save can point to a level that now has a higher light cost.
	# Continuing previews the lock. It must never autosave a different puzzle.
	game.state = {}
	GameData.prefs.level = 99
	GameData.prefs.session = {"level": 99, "layout": GameData.Store.signature(GameData.get_level(99)), "moves": "Q"}
	GameData.prefs.record = {}
	for i in 24:
		GameData.prefs.record[str(i)] = true
	GameData.save_progress()
	game._show_title()
	game._title_action("play")
	check(game.picker.visible and not game.picker.is_zoomed() and game.picker.selected_level == 99 and not game.transition.visible,
			"locked continue skipped overview")
	key(KEY_ESCAPE)
	check(title.active and not game.picker.visible, "locked preview did not exit to title")
	GameData.load_save()
	check(GameData.prefs.level == 99 and GameData.prefs.session.moves == "Q", "locked continue erased checkpoint")
	# A charted island can still have one locked puzzle. Focus that stop
	# so the player sees both remaining finale conditions.
	for i in range(24, 59):
		GameData.prefs.record[str(i)] = true
	game._title_action("play")
	check(game.picker.visible and game.picker.is_zoomed() and game.picker.selected_level == 99,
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
