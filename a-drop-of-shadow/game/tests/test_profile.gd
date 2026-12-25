extends Node

## Called by the isolated menu suite. Never run against a real player profile.
const Store = preload("res://scripts/core/save_store.gd")
const Bridge = preload("res://scripts/core/steam_bridge.gd")
var failures: int = 0
var checkpoints: int = 0
var pad_events: int = 0


class SteamDouble:
	extends RefCounted
	signal user_stats_stored(app: int, result: int)
	var calls: int = 0
	var saved: int = 0
	var account: int = 17
	var allow_writes: bool = false

	func steamInitEx(_app: int, _callbacks: bool) -> Dictionary:
		return {"status": 0}

	func getSteamID() -> int:
		return account

	func getAppID() -> int:
		return 123456

	func run_callbacks() -> void:
		pass

	func getAchievement(id: String) -> Dictionary:
		return {"ret": true, "achieved": id == "SHADOW" or calls > 0}

	func setAchievement(_id: String) -> bool:
		calls += 1
		return true

	func storeStats() -> bool:
		saved += 1
		return allow_writes


func _check(condition: bool, detail: String) -> void:
	if not condition:
		failures += 1
		if failures <= 10:
			printerr("Profile check failed: ", detail)


func _write(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _check_bridge() -> void:
	var steam: Bridge = Bridge.new()
	var api: SteamDouble = SteamDouble.new()
	_check(not steam.attach(api, 111111), "wrong AppID")
	_check(steam.attach(api, 123456) and steam.account_id == 17, "initialization")
	steam.enqueue("SHADOW")
	steam.enqueue("MEETING")
	steam.enqueue("MEETING")
	steam.pump(0.1)
	_check(api.calls == 1 and api.saved == 1, "duplicate or remote unlock")
	api.allow_writes = true
	api.account = 18
	steam.pump(21.0)
	_check(api.calls == 1, "cross-account submission")
	api.account = 17
	steam.pump(0.1)
	api.user_stats_stored.emit(123456, 2)
	steam.pump(21.0)
	_check(api.calls == 3 and api.saved == 3, "retry after server failure")
	api.user_stats_stored.emit(123456, 1)
	steam.pump(25.0)
	_check(api.calls == 3 and steam._pending.is_empty(), "duplicate submission after ACK")


func _check_storage() -> void:
	GameData.store.select_account(1001)
	var path: String = GameData.store.directory.path_join(Store.PROGRESS)
	DirAccess.make_dir_recursive_absolute(GameData.store.directory)
	_write(path, JSON.stringify({"record": {"0": true}, "level": 10, "bests": {"0": 2},
			"lang": "en", "graphics_high": false, "master_vol": 0.4}))
	GameData.load_save()
	var original: String = FileAccess.get_file_as_string(path)
	var raw: Dictionary = JSON.parse_string(original)
	_check(raw.get("format") == Store.VERSION and not raw.has("lang") and not raw.has("graphics_high"), "legacy split")
	_check(GameData.is_en() and GameData.is_cleared(0) and GameData.cleared_count() == 1 and GameData.prefs["achievements"].has("FIRST_CLEAR"), "legacy profile")
	GameData.prefs["level"] = 10
	GameData.save_progress()
	_write(path, "{invalid")
	GameData.load_save()
	_check(GameData.store.recovered and GameData.resume_level() == 12 and not GameData.save_failed, "backup")
	_check(GameData.is_en() and not GameData.prefs["graphics_high"], "local settings")
	_check(FileAccess.get_file_as_string(path) == original, "corrupt primary not repaired")
	var damaged: String = original.replace('"level":12', '"level":23')
	_check(original != damaged, "tamper case did not change level")
	_write(path, damaged)
	GameData.load_save()
	_check(GameData.resume_level() == 12, "digest mismatch")
	var future: String = '{"format":999}'
	_write(path, future)
	GameData.load_save()
	GameData.save_progress()
	_check(GameData.save_failed and FileAccess.get_file_as_string(path) == future, "future schema overwritten")
	GameData.store.select_account(1002)
	GameData.load_save()
	_check(not GameData.prefs["started"] and GameData.prefs["graphics_high"], "new account inherited data")
	GameData.prefs["master_vol"] = 0.25
	GameData.save_progress()
	_write(GameData.store.directory.path_join(Store.PROGRESS), original)
	GameData.load_save()
	_check(GameData.resume_level() == 12 and GameData.is_cleared(0) and GameData.cleared_count() == 1, "cloud transfer")
	_check(GameData.prefs["master_vol"] == 0.25 and GameData.prefs["graphics_high"], "cloud overwrote device settings")


func _check_completion_upgrade() -> void:
	# The last 50-puzzle build used five stops per island. In particular,
	# an echo puzzle must retain its own win even if its predecessor is archived.
	GameData.store.select_account(1005)
	DirAccess.make_dir_recursive_absolute(GameData.store.directory)
	var path := GameData.store.directory.path_join(Store.PROGRESS)
	var level := GameData.get_level(51)
	var old := {"format": 3, "progression_version": 2, "level": 26, "started": true,
		"record": {"26": true, "49": true, "2": true}, "bests": {"26": 17, "49": 52},
		"best_stars": {"26": 1, "49": 1, "2": 3}, "legacy_bests": {"2": 0},
		"retired": {"41": {"cleared": true, "best": 10, "stars": 3}},
		"session": {"level": 26, "layout": Store.signature(level), "moves": "URQ"},
		"achievements": {"FIRST_CLEAR": true, "ALL_STARS": true, "SHADOW": true}}
	old = JSON.parse_string(JSON.stringify(old))
	old.checksum = JSON.stringify(old).sha256_text()
	_write(path, JSON.stringify(old))
	for attempt in 2:
		GameData.load_save()
		var raw := GameData.store.read(Store.PROGRESS)
		_check(not GameData.save_failed and raw.get("format") == Store.VERSION, "upgrade profile %d" % attempt)
		_check(GameData.cleared_count() == 3 and GameData.is_cleared(51) and GameData.is_cleared(99) and GameData.is_cleared(2), "lost a win")
		_check(raw.get("retired") == {"41": true}, "retired record misassigned")
		_check(raw.get("achievements", {}).has("SHADOW") and not raw.get("achievements", {}).has("ALL_STARS"), "awards migration")
		_check(not raw.has("best_stars") and not raw.has("bests") and not raw.has("legacy_bests"), "score persisted")
		var restored := GameData.restore_session(51)
		_check(restored.get("state") == PuzzleEngine.replay(level, "URQ").state and restored.history.size() == 3, "migration lost live echo")
	var once := GameData.record_win(51, 10000)
	var after := GameData.store.read(Store.PROGRESS)
	var again := GameData.record_win(51, 2)
	_check(once == {"steps": 10000, "homecoming": false} and again.steps == 2, "run counter escaped into rating")
	_check(GameData.store.read(Store.PROGRESS) == after and GameData.cleared_count() == 3, "replay changed completion total")


func _check_chart_upgrade() -> void:
	# A real 0.7.2 household: two different live games and a brand-new third.
	GameData.store.select_account(1006)
	DirAccess.make_dir_recursive_absolute(GameData.store.directory)
	var path := GameData.store.directory.path_join(Store.PROGRESS)
	var old := {"format": 5, "progression_version": 3, "level": 49, "started": true,
		"active_slot": 1, "record": {}, "retired": {}, "achievements": {"SHADOW": true},
		"session": {"level": 49, "layout": Store.signature(GameData.get_level(99)), "moves": "Q"},
		"other_slots": {
			"0": {"progression_version": 3, "level": 16, "started": true, "record": {"5": true, "10": true, "2": true, "4": true},
				"session": {"level": 16, "layout": Store.signature(GameData.get_level(31)), "moves": "DL"}, "retired": {}},
			"2": {"progression_version": 3, "level": 0, "started": true, "record": {}, "session": {"arrival": true}, "retired": {}}}}
	for i in 38:
		old.record[str(i)] = true
	old.record["45"] = true
	old.record["47"] = true
	old = JSON.parse_string(JSON.stringify(old))
	old.checksum = JSON.stringify(old).sha256_text()
	_write(path, JSON.stringify(old))
	for attempt in 2:
		GameData.load_save()
		_check(GameData.cleared_count() == 40 and GameData.resume_level() == 99, "lost unlocked finale")
		_check(GameData.restore_session(99).get("turn") == -1 and GameData.is_cleared(97), "lost existing final voyage")
		_check(GameData.switch_slot(0, false) and GameData.resume_level() == 31, "inactive slot was renumbered twice")
		_check(GameData.restore_session(31).get("history", []).size() == 2 and GameData.is_cleared(10)
				and GameData.is_cleared(20) and not GameData.is_cleared(5), "wrong inactive puzzle or awards")
		_check(GameData.switch_slot(2, false) and GameData.is_new_journey() and not GameData.is_island_unlocked(2), "fresh slot inherited access")
		_check(GameData.switch_slot(1, false), "cannot resume upgraded slot")


func _check_routes() -> void:
	GameData.store.select_account(1003)
	GameData.load_save()
	var coverage: Dictionary = {}
	for i: int in GameData.levels.size():
		var level: Dictionary = GameData.get_level(i)
		var state: Dictionary = PuzzleEngine.initial(level)
		var history: Array[Dictionary] = []
		var turn: int = 0
		for key: String in String(level["solution"]):
			var op: Dictionary = PuzzleEngine.command_for(state, key)
			_check(not op.has("error"), "route %d" % i)
			if op.has("error"):
				break
			var before: Dictionary = state.duplicate()
			before["_command"] = key
			history.append(before)
			GameData.observe_action(op)
			turn += int(op.get("spin", 0))
			state = op["state"]
			var session: Dictionary = Store.checkpoint(i, level, history)
			var result: Dictionary = Store.restore(i, level, JSON.parse_string(JSON.stringify(session)))
			if PuzzleEngine.remaining(state) == 0:
				_check(result.is_empty(), "replaying a completed board")
				var victory := GameData.record_win(i, int(state["steps"]))
				_check(victory.homecoming == ((i + 1) % GameData.PER_ISLAND == 0), "Island completion timing %d" % i)
				if victory.homecoming:
					_check(not GameData.record_win(i, int(state["steps"])).homecoming, "Repeated homecoming %d" % i)
				continue
			_check(result.get("state") == state and result.get("history") == history and result.get("turn") == turn,
					"replay and full undo stack %d / %d" % [i, history.size()])
			coverage[op["type"]] = true
			checkpoints += 1
	GameData.load_save()
	for id: String in GameData.Awards.BOOK:
		_check(GameData.prefs["achievements"].has(id), "unreachable award " + id)
	_check(GameData.cleared_count() == GameData.levels.size() and GameData.prefs.session == {"pending_ending": true},
			"completion should keep only the unplayed ending")
	var level: Dictionary = GameData.get_level(0)
	_check(Store.restore(0, level, {"level": 0, "layout": Store.signature(level), "moves": "X"}).is_empty(), "invalid key")
	_check(Store.restore(0, level, {"level": 0, "layout": "obsolete", "moves": "R"}).is_empty(), "stale board")
	print("Restored ", checkpoints, " in-progress boards including ", coverage.keys(),
			", achievements ", GameData.prefs["achievements"].size(), "/", GameData.Awards.BOOK.size())


func _pad(index: JoyButton) -> void:
	for down: bool in [true, false]:
		var event: InputEventJoypadButton = InputEventJoypadButton.new()
		event.button_index = index
		event.pressed = down
		get_viewport().push_input(event, true)
		pad_events += 1


func _finish(game: Node) -> void:
	for i: int in 150:
		if not game._busy:
			return
		game._process(0.1)
	_check(false, "movement timeout")


func _check_scene_restore(game: Node) -> void:
	for i in GameData.LANTERNS.back():
		GameData.prefs.record[str(i)] = true
	var found: Dictionary = {}
	for i: int in range(15, GameData.levels.size()):
		var level: Dictionary = GameData.get_level(i)
		var state: Dictionary = PuzzleEngine.initial(level)
		var history: Array[Dictionary] = []
		for key: String in String(level["solution"]):
			var op: Dictionary = PuzzleEngine.command_for(state, key)
			var prev: Dictionary = state
			var old: Dictionary = prev.duplicate()
			old["_command"] = key
			history.append(old)
			state = op["state"]
			if PuzzleEngine.remaining(state) == 0:
				break
			var kind: String = op["type"]
			if kind not in ["enter", "blast"] or found.has(kind):
				continue
			if kind == "blast" and op["blast"]["lowered"].is_empty():
				continue
			GameData.save_session(i, history)
			GameData.load_save()
			game.start_level(i, true)
			_check(game.state == state and game.history == history, "scene restore " + kind)
			_check(game.board_inner.visible == (kind == "enter") and game.hud.pip_frame.visible == (kind == "enter"), "wrong layer")
			game.undo_move()
			_finish(game)
			_check(game.state == prev, "scene undo " + kind)
			if kind == "blast":
				for tile: int in op["blast"]["lowered"]:
					var td: Dictionary = game.board_outer._tile_nodes[tile]
					var height := int(prev.worlds[0].z[tile])
					_check(is_equal_approx(td.platform.position.y, height), "wrong ledge height on undo")
					for tier in height:
						var unit: MeshInstance3D = td.blocks[tier]
						_check(unit.visible and unit.scale == Vector3.ONE
								and is_equal_approx(unit.position.y, tier + 0.5), "missing wall unit on undo")
				_check(game.board_outer._burst != null, "blast effects lost on undo")
			found[kind] = true
		if found.size() == 2:
			break
	_check(found.size() == 2, "missing cold resume samples")


func _check_pad() -> void:
	GameData.store.select_account(1004)
	GameData.load_save()
	GameData.prefs["reduced"] = true
	var scene: PackedScene = load("res://scenes/main.tscn")
	var game: Node = scene.instantiate()
	add_child(game)
	game.set_process(false)
	await get_tree().process_frame
	_pad(JOY_BUTTON_A)
	_check(game.story.visible and game.story.page == 0, "first controller press should begin the story")
	_pad(JOY_BUTTON_B)
	_check(game.picker.visible and game.picker.is_zoomed() and game.picker.island_id == 0 and game.picker.selected_level == 0,
			"first controller press should focus the first island at 01")
	_check(game.state.is_empty() and not game.transition.visible and not GameData.prefs.started,
			"opening the chart started the puzzle")
	_pad(JOY_BUTTON_B)
	_check(game.picker.visible and not game.picker.is_zoomed(), "pad B skipped the overview")
	_pad(JOY_BUTTON_B)
	_check(game.title_screen.active and not game.picker.visible and not GameData.prefs.started,
			"returning from the initial chart created a save")
	_pad(JOY_BUTTON_A)
	_pad(JOY_BUTTON_A)
	_check(game.transition.visible and game.transition.index == 0, "initial title card")
	_pad(JOY_BUTTON_A)
	for tick in 40:
		game._process(1.0 / 30.0)
	_check(not game._at_title and game.level_idx == 0, "title confirm")
	_pad(JOY_BUTTON_DPAD_RIGHT)
	_finish(game)
	var snapshot: Dictionary = game.state.duplicate(true)
	_pad(JOY_BUTTON_START)
	_pad(JOY_BUTTON_DPAD_DOWN)
	_check(game.modals._focused_name() == "reset", "single press advanced multiple rows")
	_pad(JOY_BUTTON_DPAD_DOWN)
	_pad(JOY_BUTTON_DPAD_DOWN)
	_pad(JOY_BUTTON_A)
	_pad(JOY_BUTTON_RIGHT_SHOULDER)
	_check(game.modals.current_modal == "achievements" and game.modals._help_page == 1, "achievement pages")
	_pad(JOY_BUTTON_B)
	_check(game.modals._focused_name() == "achievements", "parent focus")
	_pad(JOY_BUTTON_DPAD_DOWN)
	_pad(JOY_BUTTON_DPAD_DOWN)
	_pad(JOY_BUTTON_A)
	_pad(JOY_BUTTON_DPAD_LEFT)
	_check(game.modals.current_modal == "settings" and GameData.prefs["master_vol"] < 0.9, "slider")
	_pad(JOY_BUTTON_B)
	_pad(JOY_BUTTON_B)
	game._process(0.55)
	_check(game.state == snapshot and not game._undo_holding, "back fell through to undo")
	GameData.developer_mode = true
	_pad(JOY_BUTTON_Y)
	_pad(JOY_BUTTON_DPAD_DOWN)
	_pad(JOY_BUTTON_DPAD_DOWN)
	_pad(JOY_BUTTON_A)
	_check(game._demo_active, "start demo")
	for frame: int in 120:
		game._process(0.1)
		if not game._demo_active:
			break
	GameData.load_save()
	_check(not game._demo_active and game.state == snapshot and GameData.prefs["record"].is_empty(), "demo wrote record")
	_check(GameData.prefs["achievements"].is_empty() and GameData.restore_session(0).get("state") == snapshot, "demo awarded or saved")
	_pad(JOY_BUTTON_DPAD_RIGHT)
	_finish(game)
	_check(game.is_win and GameData.prefs["session"].is_empty(), "victory")
	_pad(JOY_BUTTON_B)
	_finish(game)
	GameData.load_save()
	_check(game.state == snapshot and GameData.restore_session(0).get("state") == snapshot and GameData.is_cleared(0), "undo after victory")
	_pad(JOY_BUTTON_BACK)
	_check(game.picker.visible and game.picker.is_zoomed() and game.picker.selected_level == 0, "controller shortcut missed current island")
	_pad(JOY_BUTTON_B)
	_check(game.picker.visible and not game.picker.is_zoomed(), "controller back skipped overview")
	_pad(JOY_BUTTON_Y)
	_check(game.title_screen.active and not game.picker.visible and game.state == snapshot, "pad Y should return home from overview")
	_pad(JOY_BUTTON_A)
	_check(game.hud.visible and not game._at_title and game.state == snapshot, "pad Continue lost current board")
	_pad(JOY_BUTTON_BACK)
	_check(game.picker.visible and game.picker.is_zoomed() and not game.transition.visible,
			"controller shortcut should focus the current island without starting a puzzle")
	_pad(JOY_BUTTON_DPAD_RIGHT)
	_pad(JOY_BUTTON_A)
	_check(game.transition.visible and game.transition.index == 1, "gamepad level title")
	for tick in 40:
		game._process(1.0 / 30.0)
	_check(game.level_idx == 1 and game.history.is_empty(), "level picker")
	_pad(JOY_BUTTON_LEFT_SHOULDER)
	_finish(game)
	_check(game.state["steps"] == 1 and game.history.size() == 1, "turn cost")
	_pad(JOY_BUTTON_X)
	_check(game.history.is_empty() and GameData.prefs["session"].is_empty(), "restart")
	InputGlyphs.active_pad_lost.emit()
	_check(game.modals.current_modal == "pause", "unplug pause")
	_pad(JOY_BUTTON_A)
	game.start_level(0)
	game._stick_move(Vector2(0.2, 0.1), 0.01)
	_check(game.history.is_empty(), "stick drift")
	game._stick_move(Vector2.RIGHT, 0.01)
	game._save_before_quit()
	GameData.load_save()
	_check(GameData.restore_session(0).get("state") == snapshot, "quit during animation")
	game.queue_free()
	await get_tree().process_frame
	game = scene.instantiate()
	add_child(game)
	await get_tree().process_frame
	_pad(JOY_BUTTON_A)
	_check(game.state == snapshot and game.history.size() == 1, "cold resume")
	_pad(JOY_BUTTON_B)
	_finish(game)
	_check(game.state == PuzzleEngine.initial(GameData.get_level(0)), "cold undo")
	_check_scene_restore(game)
	game.queue_free()
	await get_tree().process_frame
	print("Controller events: ", pad_events)


func verify() -> int:
	if DisplayServer.get_name() != "headless" or not OS.get_user_data_dir().get_file().begins_with("qa-"):
		return 1
	var previous: Dictionary = GameData.prefs
	var old_store: Store = GameData.store
	GameData.store = Store.new()
	_check_bridge()
	_check_storage()
	_check_completion_upgrade()
	_check_chart_upgrade()
	_check_routes()
	await _check_pad()
	GameData.store = old_store
	GameData._last_settings.clear()
	GameData.prefs = previous
	print("PROFILE CHECK PASSED" if failures == 0 else "PROFILE FAILURES %d" % failures)
	return failures
