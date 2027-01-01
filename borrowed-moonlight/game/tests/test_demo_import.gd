extends SceneTree

## Synthetic accounts in the studio runner's temporary HOME only.
const Store := preload("res://scripts/core/save_store.gd")
var game: Node
var checks := 0
var failures := 0
var account := 0


class NoWrite:
	extends Store

	func _backup(_from: String, _to: String) -> bool:
		return false


func _check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("Demo import: ", why)


func _write(path: String, raw: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(raw)
	file.close()


func _pair() -> Store:
	account += 1
	game.steam.account_id = account
	game.store = Store.new()
	game.store.select_account(account)
	var demo := Store.new()
	demo.directory = (OS.get_user_data_dir() + " Demo").path_join("profiles/%d" % account)
	return demo


func _slot() -> Dictionary:
	return {"started": true, "level": 0, "record": {"0": true}, "retired": {}, "session": {},
			"progression_version": Store.PROGRESSION_VERSION, "passage": 0, "seen": 1, "reopen": {},
			"achievements": {"FIRST_CLEAR": true}}


func _three_slots() -> void:
	var demo := _pair()
	var current := _slot()
	current.session = {"level": 0, "moves": "RRRR", "bonus_mask": 7,
			"layout": Store.CHECKPOINT_UPGRADES[0].old[0]}
	_check(demo.write(Store.PROGRESS, current), "first slot")
	current.merge(demo.switch_slot(1, current, true), true)
	current.level = 7
	current.session = {"level": 7, "layout": "unknown", "moves": "Q", "bonus_mask": 3}
	current.record = {"0": true, "1": true, "2": true}
	current.merge(demo.switch_slot(2, current, true), true)
	var board: Dictionary = game.get_level(26)
	var moves := String(board.solution).left(2)
	current.level = 26
	current.session = {"level": 26, "layout": Store.signature(board), "moves": moves,
			"pending_ending": true, "bonus_mask": 7,
			"chart": {"level": 9, "home": 26, "zoom": false, "x": 6, "y": 2}}
	for i in 81:
		current.record[str(i)] = true
	current.passage = 1023
	current.seen = 1023
	current.retired = {"80": true}
	current.reopen = {"8": true, "80": true}
	current.achievements = {"FIRST_CLEAR": true, "ISLAND": true, "SHADOW": true,
			"MEETING": true, "GLIDE": true, "ALL_CLEAR": true, "INVALID": true}
	_check(demo.write(Store.PROGRESS, current), "third slot")
	var settings: Dictionary = game._settings()
	settings.lang = "pl"
	_check(demo.write(Store.SETTINGS, settings), "demo language")
	var path := demo.directory.path_join(Store.PROGRESS)
	var before := FileAccess.get_file_as_string(path)
	var backup := FileAccess.get_file_as_string(path + ".bak")
	var settings_path := demo.directory.path_join(Store.SETTINGS)
	var before_settings := FileAccess.get_file_as_string(settings_path)
	game.load_save()
	_check(game.demo_imported and not game.save_failed and game.store.active_slot == 2, "first launch")
	_check(game.prefs.lang == "pl" and game.prefs.seen == 1 and not game.ending_pending(), "language or story")
	_check(game.cleared_count() == 18 and game.is_cleared(26) and not game.is_cleared(9), "campaign bounds")
	_check(game.is_level_unlocked(9) and game.achievement_ids() == game.Awards.BOOK.keys(),
			"import did not open the next island and the full achievement list")
	_check(game.prefs.passage == 5 and game.prefs.reopen == {"8": true} and game.prefs.retired.is_empty(),
			"granted full campaign passage")
	_check(game.prefs.achievements.size() == 5 and game.prefs.achievements.has("MEETING")
			and not game.prefs.achievements.has("ALL_CLEAR"), "demo awards")
	_check(game.prefs.session.get("chart", {}).get("level") == 26 and not game.prefs.session.has("bonus_mask"),
			"locked chart preview or bonus data leaked")
	_check(game.restore_session(26).get("state") == PuzzleEngine.replay(board, moves).state, "active checkpoint")
	var empty_history: Array[Dictionary] = []
	game.save_session(81, empty_history)
	_check(not game.is_valid_level(81) and game.restore_session(26).get("state") == PuzzleEngine.replay(board, moves).state,
			"obsolete challenge ID replaced the campaign checkpoint")
	_check(game.switch_slot(0, false) and game.prefs.session.get("moves") == "RR"
			and not game.prefs.session.has("bonus_mask"), "opening layout migration or dormant bonus leak")
	_check(game.switch_slot(1, false) and game.cleared_count() == 3 and game.prefs.session.is_empty(),
			"unknown checkpoint erased valid lights or retained bonus data")
	game.load_save()
	_check(not game.demo_imported and game.store.active_slot == 1 and game.prefs.lang == "pl", "repeated import")
	_check(FileAccess.get_file_as_string(settings_path) == before_settings and FileAccess.get_file_as_string(path) == before
			and FileAccess.get_file_as_string(path + ".bak") == backup,
			"demo source was changed")


func _retail_priority() -> void:
	var demo := _pair()
	demo.write(Store.PROGRESS, _slot())
	var existing := _slot()
	existing.level = 9
	existing.record = {"9": true}
	existing.session = {"bonus_mask": 7}
	game.store.write(Store.PROGRESS, existing)
	var path: String = game.store.directory.path_join(Store.PROGRESS)
	var before := FileAccess.get_file_as_string(path)
	game.load_save()
	_check(not game.demo_imported and game.is_cleared(9) and not game.prefs.session.has("bonus_mask")
			and FileAccess.get_file_as_string(path) == before,
			"replaced an existing retail profile")
	_write(path, "{broken")
	game.load_save()
	_check(not game.demo_imported and game.store.recovered and game.is_cleared(9), "ignored retail backup")
	for suffix: String in ["", ".tmp", ".bak", ".old"]:
		demo = _pair()
		demo.write(Store.PROGRESS, _slot())
		path = game.store.directory.path_join(Store.PROGRESS)
		_write(path + suffix, "{damaged")
		game.load_save()
		game.save_progress()
		_check(not game.demo_imported and game.save_failed and FileAccess.get_file_as_string(path + suffix) == "{damaged"
				and (suffix == "" or not FileAccess.file_exists(path)), "overwrote damaged retail file " + suffix)


func _source_and_accounts() -> void:
	var demo := _pair()
	demo.write(Store.PROGRESS, _slot())
	game.steam.account_id += 1
	game.load_save()
	_check(not game.demo_imported and not game.store.has_progress_file(), "mismatched active account")
	game.store.select_account(game.steam.account_id)
	game.load_save()
	_check(not game.demo_imported and game.cleared_count() == 0, "used a different account's progress")
	game.steam.account_id = account
	game.store.select_account(account)
	game.steam.offline_notice = true
	game.load_save()
	_check(not game.demo_imported and not game.store.has_progress_file(), "unverified Steam session claimed progress")
	game.steam.offline_notice = false
	var path := demo.directory.path_join(Store.PROGRESS)
	_write(path, '{"format":999}')
	game.load_save()
	_check(not game.demo_imported and not game.store.has_progress_file(), "fell back past a newer schema")
	_write(path, "{bad")
	var settings: Dictionary = game._settings()
	settings.lang = "fr"
	game.store.write(Store.SETTINGS, settings)
	game.load_save()
	_check(game.demo_imported and game.cleared_count() == 1 and game.prefs.lang == "fr"
			and FileAccess.get_file_as_string(path) == "{bad", "demo backup recovery or retail language priority")
	demo = _pair()
	path = demo.directory.path_join(Store.PROGRESS)
	_write(path, "{bad")
	game.load_save()
	_check(not game.demo_imported and not game.store.has_progress_file(), "imported a damaged demo")
	demo = _pair()
	var malformed := _slot()
	malformed.session = {"level": [], "layout": {}, "arrival": "bad", "moves": 7, "bonus_mask": 7}
	demo.write(Store.PROGRESS, malformed)
	game.load_save()
	_check(game.demo_imported and game.cleared_count() == 1 and game.prefs.session.is_empty(),
			"a malformed move log affected valid progress")
	demo = _pair()
	demo.write(Store.PROGRESS, _slot())
	game.store = NoWrite.new()
	game.store.select_account(account)
	game.load_save()
	_check(not game.demo_imported and game.save_failed and not game.store.has_progress_file(),
			"claimed success on a failed import")
	game.store = Store.new()
	game.store.select_account(account)
	game.load_save()
	_check(game.demo_imported and game.cleared_count() == 1, "failed import prevented retry")


func _init() -> void:
	if DisplayServer.get_name() != "headless" or not OS.get_user_data_dir().get_file().begins_with("qa-"):
		printerr("Use the isolated studio runner.")
		quit(1)
		return
	_run.call_deferred()


func _run() -> void:
	game = root.get_node_or_null("GameData")
	if not is_instance_valid(game):
		quit(1)
		return
	account = Time.get_ticks_usec() + 100000
	_check(Store.new().demo_directory(0) == OS.get_user_data_dir() + " Demo", "standalone demo directory")
	var previous_language: String = game.prefs.lang
	for language: String in Store.LANGUAGE_NAMES:
		game.prefs.lang = language
		_check(not game.demo_import_notice().is_empty(), "missing legacy notice for " + language)
	game.prefs.lang = previous_language
	_three_slots()
	_retail_priority()
	_source_and_accounts()
	print("Demo import checks %d, failures %d" % [checks, failures])
	if failures == 0:
		print("DEMO IMPORT CHECK PASSED")
	quit(1 if failures else 0)
