extends Node

## Run in the disposable profile created by tools/studio/native_check.py.
var failed := 0
var game: Node


func check(ok: bool, why: String) -> void:
	if not ok:
		failed += 1
		if failed <= 10:
			printerr("Campaign failure: ", why)


func button(id: String) -> Button:
	return game.modals.content_vb.find_child(id, true, false) as Button


func press(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	get_viewport().push_input(ev, true)
	ev.pressed = false
	get_viewport().push_input(ev, true)


func _ready() -> void:
	if DisplayServer.get_name() != "headless" or not OS.get_user_data_dir().get_file().begins_with("qa-"):
		get_tree().quit(1)
		return
	var store := GameData.store
	var previous := GameData.prefs
	GameData.store = GameData.Store.new()
	GameData.store.directory = "user://qa-%d/" % Time.get_ticks_usec()
	GameData.load_save()
	check(not GameData.developer_mode, "developer mode on at launch")
	for i in 50:
		check(GameData.is_level_unlocked(i) == (i < 10), "new profile access %d" % i)
	var slide := StageTransition.new()
	add_child(slide)
	check(GameData.LANTERNS == [0, 0, 4, 4, 12, 12, 21, 21, 29, 36], "island progression changed")
	for i in 36:
		GameData.record_win(i, 100)
		GameData.record_win(i, 3)
		check(GameData.cleared_count() == i + 1, "repeated award")
		for k in 10:
			check(GameData.is_island_unlocked(k) == (i + 1 >= GameData.LANTERNS[k]), "island threshold")
		if i + 1 in [4, 12, 21]:
			var first_island := GameData.LANTERNS.find(i + 1)
			for locale in ["zh", "en"]:
				GameData.prefs.lang = locale
				slide.celebrate(i, false, true)
				check(slide.caption.contains(GameData.island_name(first_island)) and
						slide.caption.contains(GameData.island_name(first_island + 1)), "missing second branch")
				check(slide._width(slide.caption, 24, 1) < 1200, "branch announcement too wide")
			GameData.prefs.lang = "zh"
		if i < 35:
			check(not GameData.is_level_unlocked(45), "premature frost island")
	check(GameData.is_level_unlocked(45) and not GameData.is_level_unlocked(49), "36 should open 46–49 only")
	GameData.record_win(49, 0)
	check(not GameData.is_cleared(49), "locked final bypass")
	for i in [45, 46, 48]:
		GameData.record_win(i, 1)
	check(GameData.cleared_count() == 39 and not GameData.is_level_unlocked(49), "39 lights")
	check(GameData.is_level_unlocked(GameData.resume_level()), "resume pointed at locked final")
	GameData.record_win(36, 1)
	check(GameData.is_level_unlocked(49) and GameData.just_opened_finale(36), "global condition last")
	# Verify every combination of the four trials, including dense saves with
	# enough lights from earlier islands but no local experience.
	for earlier in range(35, 46):
		for mask in 16:
			GameData.prefs.record = {}
			for i in earlier:
				GameData.prefs.record[str(i)] = true
			var local := 0
			for k in 4:
				if mask & (1 << k):
					GameData.prefs.record[str(45 + k)] = true
					local += 1
			check(GameData.is_level_unlocked(49) == (earlier + local >= 40 and local >= 2), "final truth table")
	GameData.prefs.record = {}
	for i in 39:
		GameData.prefs.record[str(i)] = true
	GameData.record_win(48, 1)
	check(not GameData.is_level_unlocked(49), "40 lights but one local clear")
	GameData.record_win(46, 1)
	check(GameData.just_opened_finale(46), "local condition last")
	slide.celebrate(46, false, true)
	check(slide.caption.contains("50"), "no final unlock notice")
	GameData.record_win(47, 1)
	check(not GameData.just_opened_finale(47), "double final notice")
	GameData.load_save()
	check(GameData.is_level_unlocked(49), "final unlock not saved")
	slide.queue_free()
	GameData.store.directory = "user://qa-%d/" % Time.get_ticks_usec()
	GameData.load_save()
	GameData.record_win(9, 4)
	check(GameData.resume_level() == 8, "locked destination")
	game = preload("res://scenes/main.tscn").instantiate()
	add_child(game)
	game.set_process(false)
	game._request_level(49)
	game.start_level(49)
	check(not game.transition.visible and game.state.is_empty(), "locked scene shortcut")
	game.start_level(0)
	game.execute_world_key("R")
	for tick in 80:
		game._process(0.05)
	var prior: Dictionary = game.state.duplicate(true)
	var profile := GameData.store.read(GameData.Store.PROGRESS)
	game._handle_action("hint")
	check(button("hint_one") == null and button("hint_demo") == null, "spoiler in first clue")
	button("hint_strategy").pressed.emit()
	check(button("hint_demo") == null, "spoiler in second clue")
	game._handle_action("hint_demo")
	check(not game._demo_active, "direct replay bypass")
	game.modals.close_modal()
	game._handle_action("settings")
	button("developer_mode").pressed.emit()
	check(GameData.developer_mode and GameData.is_level_unlocked(49), "developer switch")
	game.modals.close_modal()
	game.start_level(0)
	game.execute_world_key("R")
	for tick in 60:
		if not game._busy:
			break
		game._process(0.10)
	game.execute_world_key("R")
	game._handle_action("hint")
	button("hint_demo").pressed.emit()
	check(not game.modals.visible and not game._demo_active, "win covered by replay menu")
	check(game.is_win and GameData.store.read(GameData.Store.PROGRESS) == profile, "test play leaked a win")
	for i in 50:
		game.start_level(i)
		var snapshot: Dictionary = game.state.duplicate(true)
		var records: Dictionary = GameData.prefs.duplicate(true)
		game._handle_action("hint")
		button("hint_demo").pressed.emit()
		check(game._demo_active and not game.modals.is_open(), "missing replay %d" % i)
		if i == 0:
			press(KEY_SPACE)
			game._process(1.0)
			check(game._demo_paused and not game._busy, "pause")
			press(KEY_SPACE)
			game._process(1.0)
			press(KEY_R)
			check(game._demo_active and game.state == snapshot and not game._busy, "rewind")
		var complete := false
		for tick in 1200:
			game._process(0.11)
			game.camera_rig._process(0.11)
			complete = complete or (game.is_win and PuzzleEngine.remaining(game.state) == 0)
			if not game._demo_active:
				break
		check(complete and not game._demo_active and not game.is_win, "incomplete replay %d" % (i + 1))
		check(game.state == snapshot and game.history.is_empty() and GameData.prefs == records, "replay side effects %d" % i)
		await get_tree().process_frame
	game._handle_action("settings")
	button("developer_mode").pressed.emit()
	check(not GameData.developer_mode and not GameData.is_level_unlocked(49), "lock restoration")
	check(game._at_title and game.state.is_empty(), "dev board still active")
	game.modals.close_modal()
	game._title_action("play")
	check(game.state == prior and game.history.size() == 1, "normal game restoration")
	check(GameData.store.read(GameData.Store.PROGRESS) == profile, "normal checkpoint overwritten")
	GameData.developer_mode = true
	GameData.save_progress()
	GameData.load_save()
	check(not GameData.developer_mode, "sticky developer preference")
	ProjectSettings.set_setting("wsf/steam/app_id", 1234)
	game._handle_action("settings")
	GameData.developer_mode = true
	check(not GameData.developer_mode and button("developer_mode") == null, "Steam test tools visible")
	ProjectSettings.set_setting("wsf/steam/app_id", null)
	game.modals.close_modal()
	for lang in ["zh", "en"]:
		GameData.prefs.lang = lang
		for i in 50:
			var first := GameData.level_nudge(i)
			var second := GameData.level_hint(i)
			check(first != second and first.length() > 5 and second.length() > 5, "duplicate or missing clue")
			for panel in ["hint", "strategy"]:
				game.modals.open_modal(panel, i)
				await get_tree().process_frame
				await get_tree().process_frame
				check(button("hint_demo") == null and game.modals.card.size.y <= 500, "clue panel %s %d" % [lang, i])
	game.queue_free()
	GameData.store = store
	GameData.prefs = previous
	print("Checked island branches, 176 finale combinations, 50 replays, 200 clue panels and saved progress.")
	if failed == 0:
		print("CAMPAIGN CHECK PASSED")
	get_tree().quit(1 if failed else 0)
