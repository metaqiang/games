extends SceneTree

## Synthetic accounts in the studio runner's temporary HOME only.
## Verifies retired demo saves (pre-v12 or any demo directory) are never imported.
const Store := preload("res://scripts/core/save_store.gd")
var game: Node
var checks := 0
var failures := 0
var account := 0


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


func _reject_demo_saves() -> void:
	# Format 10 and 11 demo saves must not be imported into v12 retail.
	for fmt: int in [10, 11]:
		var demo := _pair()
		var legacy := {"format": fmt, "progression_version": 8, "started": true, "level": 5,
				"active_slot": 0, "other_slots": {}, "record": {"0": true, "1": true, "2": true},
				"retired": {}, "reopen": {}, "passage": 0, "seen": 1, "session": {},
				"achievements": {"FIRST_CLEAR": true}}
		legacy = JSON.parse_string(JSON.stringify(legacy))
		legacy["checksum"] = JSON.stringify(legacy).sha256_text()
		var raw := JSON.stringify(legacy)
		var path := demo.directory.path_join(Store.PROGRESS)
		_write(path, raw)
		game.load_save()
		_check(not game.demo_imported and not game.save_failed and game.cleared_count() == 0
				and not game.store.has_progress_file(), "imported legacy format %d demo" % fmt)
		_check(FileAccess.get_file_as_string(path) == raw, "modified demo file")

	# Even a current-format demo directory stays ignored since demo import is retired.
	var demo := _pair()
	_check(demo.write(Store.PROGRESS, _slot()), "seed demo")
	var settings: Dictionary = game._settings()
	settings.lang = "pl"
	_check(demo.write(Store.SETTINGS, settings), "seed demo settings")
	var path := demo.directory.path_join(Store.PROGRESS)
	var before := FileAccess.get_file_as_string(path)
	game.load_save()
	_check(not game.demo_imported and not game.save_failed and game.cleared_count() == 0
			and not game.store.has_progress_file(), "retired demo import unexpectedly ran")
	_check(FileAccess.get_file_as_string(path) == before, "demo source changed")

	# Damaged retail files remain blocked rather than overwritten.
	for suffix: String in ["", ".tmp", ".bak", ".old"]:
		demo = _pair()
		demo.write(Store.PROGRESS, _slot())
		var retail_path: String = game.store.directory.path_join(Store.PROGRESS)
		_write(retail_path + suffix, "{damaged")
		game.load_save()
		game.save_progress()
		_check(not game.demo_imported and game.save_failed
				and FileAccess.get_file_as_string(retail_path + suffix) == "{damaged"
				and (suffix == "" or not FileAccess.file_exists(retail_path)),
				"overwrote damaged retail file " + suffix)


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
	_reject_demo_saves()
	print("Demo import checks %d, failures %d" % [checks, failures])
	if failures == 0:
		print("DEMO IMPORT CHECK PASSED")
	quit(1 if failures else 0)
