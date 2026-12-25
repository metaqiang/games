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


func check_landings() -> void:
	# A replay must advance exactly once even on a fully cleared slot.
	GameData.prefs.record = {}
	for i in GameData.levels.size():
		GameData.prefs.record[str(i)] = true
	for idx in [0, 6, 9, 11, 19, 98, 99]:
		GameData.record_win(idx, 3)
		GameData.load_save()
		check(GameData.resume_level() == mini(idx + 1, 99), "replay destination L%d" % (idx + 1))
		check(GameData.cleared_count() == 100 and GameData.prefs.session.is_empty(), "replay altered lanterns or checkpoint")
	# An older checkpoint may have entered a fork without its shared parent.
	GameData.prefs.record = {}
	GameData.prefs.level = 11
	GameData.record_win(11, 3)
	check(not GameData.is_level_unlocked(12) and GameData.resume_level() == 13, "legacy landing bypassed branch lock")
	# On a short route, the last lamp on shore four can be the very one
	# that opens shore five. Count it before deciding where the cat lands.
	for prior in [7, 8]:
		GameData.prefs.record = {}
		for i in prior:
			GameData.prefs.record[str(i)] = true
		for idx in [30, 31, 33, 34, 35, 36, 38, 39]:
			GameData.record_win(idx, 3)
		GameData.load_save()
		check(GameData.is_level_unlocked(40) == (prior == 8), "L41 island lock")
		check(GameData.resume_level() == (40 if prior == 8 else 37), "L40 border landing")
	# With neither enough lights nor all local stops solved, a clear at 99
	# should offer another open trial instead of admitting the player to 100.
	GameData.prefs.record = {}
	for i in 59:
		GameData.prefs.record[str(i)] = true
	for idx in [90, 91, 93, 94, 95, 96, 98]:
		GameData.record_win(idx, 3)
	GameData.load_save()
	check(not GameData.is_level_unlocked(99) and GameData.resume_level() == 97, "locked finale landing")


func check_interrupted_ending() -> void:
	var level := GameData.get_level(99)
	var solution := String(level.solution)
	for interruption in ["undo", "retry", "quit", "film"]:
		GameData.store.directory = "user://qa-%d/" % Time.get_ticks_usec()
		GameData.load_save()
		GameData.prefs.reduced = true
		GameData.prefs.started = true
		GameData.prefs.level = 99
		for i in 99:
			GameData.prefs.record[str(i)] = true
		GameData.prefs.session = {"level": 99, "layout": GameData.Store.signature(level), "moves": solution.left(-1)}
		game = preload("res://scenes/main.tscn").instantiate()
		add_child(game)
		game.set_process(false)
		game.start_level(99, true)
		var prior: Dictionary = game.state.duplicate(true)
		game.execute_world_key(solution[-1])
		if interruption != "quit":
			for tick in 60:
				if not game._busy:
					break
				game._process(0.1)
			check(game.is_win and game.transition.visible, "missing first finale clear")
			match interruption:
				"undo": press(KEY_Z)
				"retry": press(KEY_R)
				"film":
					for tick in 35:
						game._process(0.1)
					check(game.story.visible and game.story.ending, "first ending missing")
		game._save_before_quit()
		game.free()
		GameData.load_save()
		check(GameData.is_cleared(99) and GameData.ending_pending(), interruption + " lost ending")
		check(GameData.switch_slot(1, true) and not GameData.ending_pending(), "ending leaked into new slot")
		GameData.load_save()
		check(GameData.switch_slot(0, false), "could not reload finale")
		game = preload("res://scenes/main.tscn").instantiate()
		add_child(game)
		game.set_process(false)
		game._title_action("play")
		check(game.story.visible and game.story.ending and not game.picker.visible, "Continue missed ending")
		game.story.skip()
		GameData.load_save()
		check(not GameData.ending_pending(), "finished ending still pending")
		if interruption == "undo":
			check(game.state == prior and game.history.size() == solution.length() - 1, "ending lost undo checkpoint")
			game.execute_world_key(solution[-1])
			for tick in 60:
				game._process(0.1)
			check(game.picker.visible and not game.story.visible, "ending replayed after acknowledgement")
		else:
			check(game.picker.visible and game.picker.selected_level == 99, "missing finale map")
		game.free()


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
	for i in 100:
		check(GameData.is_level_unlocked(i) == (i in [0, 10]), "new profile access %d" % i)
	# Test both sides of every fork independently, even when the sibling
	# has never been visited. A merge cannot be passed by previewing it.
	for first in range(0, 100, 10):
		GameData.prefs.record = {}
		for previous_island in first:
			GameData.prefs.record[str(previous_island)] = true
		for fork in [first, first + 5]:
			if fork == 0:
				check(GameData.route_parents(2) == [1] and GameData.route_parents(4) == [3], "lesson order")
				continue
			GameData.prefs.record[str(fork)] = true
			var join: int = fork + 3
			check(not GameData.is_level_unlocked(join), "bypassed fork")
			check(GameData.level_lock_reason(join).contains("%02d" % (fork + 2)) and GameData.level_lock_reason(join).contains("%02d" % (fork + 3)), "branch lock text")
			for choice in [fork + 1, fork + 2]:
				check(GameData.is_level_unlocked(choice), "fork failed to grant both routes")
				GameData.prefs.record[str(choice)] = true
				check(GameData.is_level_unlocked(join), "either branch must open join")
				GameData.prefs.record.erase(str(choice))
	GameData.prefs.record = {}
	var slide := StageTransition.new()
	add_child(slide)
	check(GameData.LANTERNS == [0, 0, 6, 6, 16, 16, 30, 30, 46, 59], "island progression changed")
	for i in 59:
		GameData.record_win(i, 100)
		GameData.record_win(i, 3)
		check(GameData.cleared_count() == i + 1, "repeated award")
		for k in 10:
			check(GameData.is_island_unlocked(k) == (i + 1 >= GameData.LANTERNS[k]), "island threshold")
		if i + 1 in [6, 16, 30]:
			var first_island := GameData.LANTERNS.find(i + 1)
			for locale in ["zh", "en"]:
				GameData.prefs.lang = locale
				slide.celebrate(i, false, true)
				check(slide.caption.contains(GameData.island_name(first_island)) and
						slide.caption.contains(GameData.island_name(first_island + 1)), "missing second branch")
				check(slide._width(slide.caption, 24, 1) < 1200, "branch announcement too wide")
			GameData.prefs.lang = "zh"
		if i < 58:
			check(not GameData.is_level_unlocked(90), "premature frost island")
	check(GameData.is_level_unlocked(90) and not GameData.is_level_unlocked(99), "59 should open the first frost trial")
	GameData.record_win(99, 0)
	check(not GameData.is_cleared(99), "locked final bypass")
	for i in range(59, 67):
		GameData.record_win(i, 1)
	for i in [90, 91, 92, 93]:
		GameData.record_win(i, 1)
	check(GameData.cleared_count() == 71 and not GameData.is_level_unlocked(99), "71 lights")
	check(GameData.is_level_unlocked(GameData.resume_level()), "resume pointed at locked final")
	GameData.record_win(67, 1)
	check(GameData.is_level_unlocked(99) and GameData.just_opened_finale(67), "global condition last")
	# Verify every combination of the nine trials, including dense saves with
	# enough lights from earlier islands but no local experience.
	for earlier in range(62, 75):
		for mask in 512:
			GameData.prefs.record = {}
			for i in earlier:
				GameData.prefs.record[str(i)] = true
			var local := 0
			for k in 9:
				if mask & (1 << k):
					GameData.prefs.record[str(90 + k)] = true
					local += 1
			check(GameData.is_level_unlocked(99) == (earlier + local >= 72 and local >= 4), "final truth table")
	GameData.prefs.record = {}
	for i in 69:
		GameData.prefs.record[str(i)] = true
	for i in [90, 91, 92]:
		GameData.record_win(i, 1)
	check(not GameData.is_level_unlocked(99), "72 lights but only three local clears")
	GameData.record_win(93, 1)
	check(GameData.just_opened_finale(93), "local condition last")
	slide.celebrate(93, false, true)
	check(slide.caption.contains("100"), "no final unlock notice")
	GameData.record_win(94, 1)
	check(not GameData.just_opened_finale(94), "double final notice")
	GameData.load_save()
	check(GameData.is_level_unlocked(99), "final unlock not saved")
	check_landings()
	check_interrupted_ending()
	slide.queue_free()
	GameData.store.directory = "user://qa-%d/" % Time.get_ticks_usec()
	GameData.load_save()
	GameData.record_win(19, 4)
	check(GameData.resume_level() == 0 and not GameData.is_cleared(19), "locked destination")
	game = preload("res://scenes/main.tscn").instantiate()
	add_child(game)
	game.set_process(false)
	game._request_level(99)
	game.start_level(99)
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
	check(GameData.developer_mode and GameData.is_level_unlocked(99), "developer switch")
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
	for i in 100:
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
	check(not GameData.developer_mode and not GameData.is_level_unlocked(99), "lock restoration")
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
	for lang in GameData.Store.LANGUAGE_NAMES:
		GameData.prefs.lang = lang
		for i in 100:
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
	print("Checked island branches, 6656 finale combinations, 100 replays, 2400 clue panels and saved progress.")
	if failed == 0:
		print("CAMPAIGN CHECK PASSED")
	get_tree().quit(1 if failed else 0)
