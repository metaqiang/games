extends SceneTree

## Separate instances may share the same local profile.
## Only run under the studio runner, never against the player's data.
const Store := preload("res://scripts/core/save_store.gd")
var failures := 0
var checks := 0
var warnings := 0


class SyncDuringBackup:
	extends Store
	var incoming := ""

	func _backup(source: String, path: String) -> bool:
		if not super._backup(source, path):
			return false
		if not incoming.is_empty():
			var replacement := FileAccess.open(path, FileAccess.WRITE)
			replacement.store_string(incoming)
			replacement.close()
		return true


func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("Save recovery: ", reason)


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _new_store() -> Store:
	var store := Store.new()
	store.directory = "user://profiles/recovery-%d/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(store.directory)
	return store


func _start() -> Dictionary:
	return {"started": true, "level": 0, "record": {}, "retired": {}, "session": {"arrival": true},
			"progression_version": Store.PROGRESSION_VERSION, "passage": 0, "seen": 1, "reopen": {}, "achievements": {}}


func _test_stale_writer() -> void:
	var a := _new_store()
	var b := Store.new()
	b.directory = a.directory
	var path := a.directory.path_join(Store.PROGRESS)
	var current := _start()
	_check(a.read(Store.PROGRESS).is_empty() and b.read(Store.PROGRESS).is_empty(), "new profiles")
	_check(a.write(Store.PROGRESS, current), "initial save")
	current.record["0"] = true
	current.achievements["FIRST_CLEAR"] = true
	_check(a.write(Store.PROGRESS, current), "first clear")
	var won := FileAccess.get_file_as_string(path)
	_check(not b.write(Store.PROGRESS, _start()) and FileAccess.get_file_as_string(path) == won,
			"a second window at the title erased a first clear")
	var stale := b.read(Store.PROGRESS)
	_check(stale.get("record") == current.record, "reload did not pick up the first clear")
	_check(not a.switch_slot(2, current, true).is_empty(), "claim third slot")
	var switched := FileAccess.get_file_as_string(path)
	var backup := FileAccess.get_file_as_string(path + ".bak")
	_check(b.switch_slot(1, stale, true).is_empty() and b.active_slot == 0,
			"stale overwrite switched the active slot")
	_check(FileAccess.get_file_as_string(path) == switched and FileAccess.get_file_as_string(path + ".bak") == backup,
			"rejected overwrite changed primary or backup")
	var latest := b.read(Store.PROGRESS)
	_check(b.active_slot == 2 and b.slot_data(0, latest).get("record") == current.record,
			"reload lost the other window's slot")
	_check(not b.switch_slot(0, latest).is_empty(), "reloading did not allow saving again")


func _test_sync_during_commit() -> void:
	var store := SyncDuringBackup.new()
	store.directory = _new_store().directory
	var path := store.directory.path_join(Store.PROGRESS)
	var current := _start()
	_check(store.write(Store.PROGRESS, current), "seed race")
	store.incoming = JSON.stringify({"format": Store.VERSION + 1})
	current.record["0"] = true
	_check(not store.write(Store.PROGRESS, current) and FileAccess.get_file_as_string(path) == store.incoming,
			"the final rename destroyed a profile synced during backup")
	_check(not FileAccess.file_exists(path + ".tmp"), "rejected save left stale staging data")


func _test_future() -> void:
	var store := _new_store()
	var path := store.directory.path_join(Store.PROGRESS)
	var future := JSON.stringify({"format": Store.VERSION + 1})
	_check(store.write(Store.PROGRESS, _start()), "seed current version")
	store.read(Store.PROGRESS)
	_write(path, future)
	_check(not store.write(Store.PROGRESS, _start()) and FileAccess.get_file_as_string(path) == future,
			"future version synced during play was downgraded on exit")
	DirAccess.remove_absolute(path)
	_write(path + ".tmp", future)
	_check(store.read(Store.PROGRESS).is_empty() and store.blocked.has(Store.PROGRESS),
			"interrupted upgrade silently fell back to an obsolete backup")
	_check(not store.write(Store.PROGRESS, _start()) and FileAccess.get_file_as_string(path + ".tmp") == future,
			"interrupted upgrade was overwritten")


func _test_backups() -> void:
	var store := _new_store()
	var path := store.directory.path_join(Store.PROGRESS)
	var current := _start()
	_check(store.write(Store.PROGRESS, current), "seed backup")
	var original := FileAccess.get_file_as_string(path)
	_write(path, "")
	_write(path + ".tmp", "{")
	var recovered := store.read(Store.PROGRESS)
	_check(store.recovered and recovered.get("seen") == 1, "partial files masked a valid backup")
	_check(store.write(Store.PROGRESS, recovered) and FileAccess.get_file_as_string(path) == original,
			"restoring a zero-byte primary was blocked")
	_write(path, "{")
	_write(path + ".bak", "{")
	_check(store.read(Store.PROGRESS).is_empty() and store.blocked.has(Store.PROGRESS)
			and not store.write(Store.PROGRESS, current), "no good copy but autosave was allowed")
	_write(path + ".bak", original)
	_check(not store.read(Store.PROGRESS).is_empty() and store.write(Store.PROGRESS, current),
			"restoring a good backup did not release the write block")


func _test_warning_state() -> void:
	var game := root.get_node("GameData")
	var store := _new_store()
	game.store = store
	var path := store.directory.path_join(Store.SETTINGS)
	_write(path, "{")
	game.load_save()
	game.progress_write_failed.connect(func() -> void: warnings += 1)
	var first_move: Array[Dictionary] = [{"_command": "R"}]
	game.save_session(0, first_move)
	_check(game.settings_save_failed and not game.save_failed and warnings == 0,
			"damaged settings reported a lost checkpoint")
	game.load_save()
	_check(game.restore_session(0).get("history", []).size() == 1 and FileAccess.get_file_as_string(path) == "{",
			"settings corruption affected progress or was silently overwritten")
	store.blocked[Store.PROGRESS] = true
	game.save_progress()
	game.save_progress()
	_check(game.save_failed and warnings == 1, "failed autosave not reported exactly once")
	store.blocked.erase(Store.PROGRESS)
	game.save_progress()
	_check(not game.save_failed and game.settings_save_failed, "an autosave retry did not clear the progress warning")
	store.blocked[Store.PROGRESS] = true
	_check(not game.switch_slot(1, true) and game.save_failed and warnings == 2,
			"a failed slot switch did not signal a new save failure")
	game.save_progress()
	_check(not game.switch_slot(1, true) and warnings == 2, "repeated write failures duplicated the warning")
	store.blocked.erase(Store.PROGRESS)
	_check(game.switch_slot(1, true) and not game.save_failed, "successful slot retry did not clear the warning")


func _test_slot_summary() -> void:
	var game := root.get_node("GameData")
	game.store = _new_store()
	game.load_save()
	var first_move: Array[Dictionary] = [{"_command": "R"}]
	game.save_session(0, first_move)
	game.prefs.session["chart"] = {"level": 18, "home": 0, "zoom": false, "x": -6, "y": 0}
	_check(game.slot_summaries()[0].level == 0 and game.prefs.session.chart.level == 18,
			"previewing locked Duskbridge hid the Tideport checkpoint")
	_check(game.switch_slot(1, true), "could not archive the suspended puzzle")
	game.load_save()
	_check(game.slot_summaries()[0].level == 0, "inactive slot listed the inspected island after reload")
	_check(game.switch_slot(0, false) and game.prefs.session.chart.level == 18 and game.prefs.session.moves == "R",
			"summary changed the saved chart or move log")


func _test_obsolete_replacement() -> void:
	var store := _new_store()
	var path := store.directory.path_join(Store.PROGRESS)
	var old_v11 := JSON.stringify({"format": Store.VERSION - 1, "progression_version": Store.PROGRESSION_VERSION - 1,
			"started": true, "level": 9, "record": {"0": true}})
	var old_v10 := JSON.stringify({"format": Store.VERSION - 2, "progression_version": Store.PROGRESSION_VERSION - 1,
			"started": true, "level": 4, "record": {"0": true}})
	_write(path, old_v11)
	_write(path + ".bak", old_v10)
	_check(store.read(Store.PROGRESS).is_empty() and not store.blocked.has(Store.PROGRESS),
			"obsolete v11 save was loaded or blocked new writes")
	var current := _start()
	_check(store.write(Store.PROGRESS, current), "failed to write fresh v12 over obsolete v11")
	_check(store.read(Store.PROGRESS).get("format") == Store.VERSION
			and store._read(path + ".bak", Store.PROGRESS).get("format") == Store.VERSION,
			"fresh v12 save or backup missing after obsolete reset")
	# Corrupt primary alongside an obsolete backup must still block overwrites.
	var broken := _new_store()
	var broken_path := broken.directory.path_join(Store.PROGRESS)
	_write(broken_path, "{corrupt")
	_write(broken_path + ".bak", old_v11)
	_check(broken.read(Store.PROGRESS).is_empty() and broken.blocked.has(Store.PROGRESS),
			"corrupt primary with obsolete backup was not protected")
	# Obsolete primary alongside a future .tmp must still protect the future save.
	var upgrade := _new_store()
	var upgrade_path := upgrade.directory.path_join(Store.PROGRESS)
	var future := JSON.stringify({"format": Store.VERSION + 1})
	_write(upgrade_path, old_v11)
	_write(upgrade_path + ".tmp", future)
	_check(upgrade.read(Store.PROGRESS).is_empty() and upgrade.blocked.has(Store.PROGRESS),
			"future staging save next to obsolete primary was not protected")
	# Stale board layout signatures are always rejected without replaying.
	var level: Dictionary = root.get_node("GameData").get_level(0)
	var stale := {"level": 0, "layout": "stale".sha256_text(), "moves": "RR"}
	_check(Store.restore(0, level, stale).is_empty(), "stale board layout was replayed")


func _init() -> void:
	if DisplayServer.get_name() != "headless" or not OS.get_user_data_dir().get_file().begins_with("qa-"):
		printerr("Use the isolated studio runner.")
		quit(1)
		return
	_run.call_deferred()


func _run() -> void:
	_test_stale_writer()
	_test_sync_during_commit()
	_test_future()
	_test_backups()
	_test_obsolete_replacement()
	_test_slot_summary()
	_test_warning_state()
	print("Save recovery checks %d, failures %d" % [checks, failures])
	if failures == 0:
		print("SAVE RECOVERY CHECK PASSED")
	quit(1 if failures else 0)
