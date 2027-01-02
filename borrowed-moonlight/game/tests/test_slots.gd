extends SceneTree

## Cloud slot transactions. Test only with the disposable studio user directory.
const Store := preload("res://scripts/core/save_store.gd")
var checks: int = 0
var failures: int = 0
var store: Store = Store.new()
var path: String


class BackupDouble:
	extends Store
	var writable: bool = true

	func _backup(source: String, destination: String) -> bool:
		return writable and super._backup(source, destination)


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("Slot failure: ", message)


func _fixture(data: Dictionary, dest: String = "") -> void:
	var fields: Dictionary = JSON.parse_string(JSON.stringify(data))
	fields["checksum"] = JSON.stringify(fields).sha256_text()
	var file: FileAccess = FileAccess.open(path if dest.is_empty() else dest, FileAccess.WRITE)
	file.store_string(JSON.stringify(fields))
	file.close()


func _blank() -> Dictionary:
	return {"started": false, "level": 0, "record": {}, "retired": {}, "session": {},
			"progression_version": Store.PROGRESSION_VERSION, "passage": 0, "seen": 0, "reopen": {}, "achievements": {}}


func _init() -> void:
	if DisplayServer.get_name() != "headless" or not OS.get_user_data_dir().get_file().begins_with("qa-"):
		printerr("Use the isolated native check runner.")
		quit(1)
		return
	store.directory = "user://profiles/slots-%d/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(store.directory)
	path = store.directory.path_join(Store.PROGRESS)
	_test_empty()
	_test_version_gate()
	_test_multi_slot_roundtrip()
	_test_checkpoints()
	_test_transactions()
	_test_interrupted()
	_test_damage()
	print("Slot checks %d, failures %d" % [checks, failures])
	if failures == 0:
		print("SLOT CHECK PASSED")
	quit(1 if failures else 0)


func _test_empty() -> void:
	var current: Dictionary = _blank()
	check(store.read(Store.PROGRESS).is_empty(), "unexpected profile")
	for i: int in Store.SLOT_COUNT:
		check(store.slot_data(i, current).is_empty(), "blank slot shown as occupied")
		check(store.switch_slot(i, current).is_empty(), "empty slot loaded as a save")
	check(not FileAccess.file_exists(path), "inspection created a save")
	var fresh: Dictionary = store.switch_slot(2, current, true)
	check(fresh.get("started", false) and store.active_slot == 2, "start in third slot")
	current.merge(fresh, true)
	check(store.slot_data(0, current).is_empty(), "settings-only slot counts as started")
	check(store.slot_data(2, current).get("level") == 0, "new game not at first stage")


func _test_version_gate() -> void:
	var profile := _blank()
	profile.merge({"format": Store.VERSION, "progression_version": Store.PROGRESSION_VERSION,
			"level": 12, "started": true, "passage": Store.ISLAND_AND_FINALE_MASK,
			"seen": Store.STORY_MASK, "reopen": {"48": true}, "active_slot": 2, "other_slots": {}}, true)
	var dormant := store._snapshot(profile)
	profile.other_slots["0"] = dormant
	check(store._valid_progress(profile), "valid v12 multi-slot rejected")
	dormant["reopen"] = {"48": 1}
	check(not store._valid_progress(profile), "malformed dormant trail access accepted")
	dormant["reopen"] = {"48": true}
	dormant.seen = Store.STORY_MASK + 1
	check(not store._valid_progress(profile), "unknown story flags accepted")
	dormant.seen = Store.STORY_MASK
	profile.passage = Store.ISLAND_AND_FINALE_MASK + 1
	check(not store._valid_progress(profile), "unknown passage flags accepted")
	profile.passage = Store.ISLAND_AND_FINALE_MASK
	profile.progression_version = Store.PROGRESSION_VERSION - 1
	check(not store._valid_progress(profile), "previous progression version accepted")
	profile.progression_version = Store.PROGRESSION_VERSION
	profile.format = Store.VERSION - 1
	check(not store._valid_progress(profile), "previous format accepted")

	# Every older save format (v2..v11 and unversioned v0/v1) must be ignored
	# silently without blocking fresh v12 writes.
	for old_fmt: int in [2, 4, 6, 8, 10, 11]:
		var folder := store.directory + "legacy-%d/" % old_fmt
		DirAccess.make_dir_recursive_absolute(folder)
		var s := Store.new()
		s.directory = folder
		var old_data := _blank()
		old_data.merge({"format": old_fmt, "progression_version": 8, "started": true,
				"level": 25, "record": {"0": true, "1": true}, "active_slot": 0, "other_slots": {}}, true)
		var dest := folder.path_join(Store.PROGRESS)
		_fixture(old_data, dest)
		_fixture(old_data, dest + ".bak")
		check(s.read(Store.PROGRESS).is_empty() and not s.blocked.has(Store.PROGRESS),
				"old format %d was loaded or blocked writes" % old_fmt)
		var fresh := _blank()
		fresh.started = true
		check(s.write(Store.PROGRESS, fresh), "could not replace obsolete format %d" % old_fmt)
		var reloaded := s.read(Store.PROGRESS)
		check(reloaded.get("format") == Store.VERSION and reloaded.get("progression_version") == Store.PROGRESSION_VERSION
				and reloaded.get("record") == {}, "v12 replacement failed for format %d" % old_fmt)
		check(s._read(dest + ".bak", Store.PROGRESS).get("format") == Store.VERSION,
				"obsolete backup was not refreshed for format %d" % old_fmt)

	var unversioned_dir := store.directory + "legacy-unversioned/"
	DirAccess.make_dir_recursive_absolute(unversioned_dir)
	var u := Store.new()
	u.directory = unversioned_dir
	var f := FileAccess.open(unversioned_dir.path_join(Store.PROGRESS), FileAccess.WRITE)
	f.store_string(JSON.stringify({"level": 10, "record": {"0": true}, "bests": {"0": 2}}))
	f.close()
	check(u.read(Store.PROGRESS).is_empty() and not u.blocked.has(Store.PROGRESS),
			"unversioned legacy save was loaded or blocked writes")
	var start := _blank()
	start.started = true
	check(u.write(Store.PROGRESS, start), "could not replace unversioned legacy save")


func _test_multi_slot_roundtrip() -> void:
	var initial := _blank()
	initial.merge({"format": Store.VERSION, "started": true, "level": 12, "record": {"2": true, "9": true},
		"retired": {"58": true}, "reopen": {"48": true}, "passage": 0, "seen": 1,
		"session": {"level": 12, "moves": "RQ", "layout": "slot0"},
		"achievements": {"FIRST_CLEAR": true}, "active_slot": 0, "other_slots": {}}, true)
	initial = JSON.parse_string(JSON.stringify(initial))
	_fixture(initial)
	var current: Dictionary = store.read(Store.PROGRESS)
	check(current == initial and store.active_slot == 0, "v12 single-slot load")
	check(store.slot_data(2, current).is_empty(), "empty slot shown occupied")
	current["lang"] = "en"
	var fresh: Dictionary = store.switch_slot(1, current, true)
	check(fresh.get("level") == 0 and fresh["record"].is_empty() and fresh["session"] == {"arrival": true} and fresh["seen"] == 0, "inherited checkpoint or story")
	check(fresh.get("reopen") == {}, "new game inherited a trail")
	check(not fresh.has("achievements") and not fresh.has("lang"), "account data in slot")
	current.merge(fresh, true)
	current["achievements"]["SHADOW"] = true
	current["level"] = 3
	current["record"]["1"] = true
	current["session"] = {"level": 3, "moves": "E", "layout": "slot2"}
	check(store.write(Store.PROGRESS, current), "failed to update second slot")
	var raw: Dictionary = store.read(Store.PROGRESS)
	check(raw["format"] == Store.VERSION and not raw.has("lang"), "format or preferences")
	check(raw["achievements"] == {"FIRST_CLEAR": true, "SHADOW": true}, "lost achievements")
	var snapshot: Dictionary = store.slot_data(0, raw)
	check(snapshot["seen"] == 1 and snapshot["reopen"] == {"48": true} and snapshot["retired"] == initial["retired"] and snapshot["session"] == initial["session"], "lost slot 0 checkpoint")
	snapshot["record"].clear()
	raw["other_slots"]["0"]["session"].clear()
	snapshot = store.slot_data(0, current)
	check(snapshot["record"] == initial["record"] and snapshot["session"] == initial["session"], "leaked snapshot reference")


func _test_checkpoints() -> void:
	var main_levels: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json")).levels
	var outer_levels: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/moonrise.json"))
	var all_boards: Array = main_levels + outer_levels.values()
	for board: Dictionary in all_boards:
		var idx := int(board.id)
		var route := String(board.solution).left(-1)
		var session := {"level": idx, "layout": Store.signature(board), "moves": route}
		var restored := Store.restore(idx, board, session)
		check(restored.get("state") == PuzzleEngine.replay(board, route).state and restored.get("history", []).size() == route.length(),
				"checkpoint restore failed L%d" % (idx + 1))
		var saved := Store.checkpoint(idx, board, restored.history)
		check(saved.layout == Store.signature(board) and saved.moves == route and Store.restore(idx, board, saved) == restored,
				"checkpoint roundtrip failed L%d" % (idx + 1))
		session.layout = "stale".sha256_text()
		check(Store.restore(idx, board, session).is_empty(), "stale layout accepted L%d" % (idx + 1))
		session.layout = Store.signature(board)
		session.moves = String(board.solution)
		check(Store.restore(idx, board, session).is_empty(), "completed session accepted L%d" % (idx + 1))


func _test_transactions() -> void:
	# Simulate a clean machine with only the cloud JSON.
	var folder: String = store.directory + "cloud/"
	DirAccess.make_dir_recursive_absolute(folder)
	var source: String = path
	path = folder.path_join(Store.PROGRESS)
	DirAccess.copy_absolute(source, path)
	store = Store.new()
	store.directory = folder
	var current: Dictionary = store.read(Store.PROGRESS)
	check(store.active_slot == 1 and current["level"] == 3, "cold resume")
	for index: int in [-1, Store.SLOT_COUNT]:
		check(store.switch_slot(index, current, true).is_empty(), "invalid selection")
	var before: String = FileAccess.get_file_as_string(path)
	store.blocked[Store.PROGRESS] = true
	check(store.switch_slot(0, current, true).is_empty(), "write error applied overwrite")
	check(store.active_slot == 1 and FileAccess.get_file_as_string(path) == before, "failed switch changed disk or active slot")
	store.blocked.clear()
	current["session"]["moves"] = "EQ"
	current.merge(store.switch_slot(2, current, true), true)
	check(store.read(Store.PROGRESS)["other_slots"].size() == 2, "could not fill all slots")
	current.merge(store.switch_slot(0, current), true)
	check(current["session"]["moves"] == "RQ" and current["level"] == 12, "lost slot 0 checkpoint")
	check(store.slot_data(1, current)["session"]["moves"] == "EQ", "outgoing session not saved")
	current.merge(store.switch_slot(0, current, true), true)
	check(current["record"].is_empty() and current["session"] == {"arrival": true} and current["retired"].is_empty() and current["seen"] == 0, "reset current slot")
	check(store.slot_data(1, current)["level"] == 3, "reset affected other slot")
	current.merge(store.switch_slot(1, current, true), true)
	check(store.active_slot == 1 and current["record"].is_empty() and current["session"] == {"arrival": true}, "overwrite different slot")
	check(store.read(Store.PROGRESS)["achievements"].size() == 2, "reset revoked awards")


func _test_damage() -> void:
	var valid: Dictionary = store.read(Store.PROGRESS)
	var fallback: Dictionary = store._read(path + ".bak", Store.PROGRESS)
	var malformed: Dictionary = valid.duplicate(true)
	malformed["other_slots"]["0"]["achievements"] = {"FIRST_CLEAR": true}
	_fixture(malformed)
	check(store.read(Store.PROGRESS) == fallback and store.recovered and store.active_slot == 0, "invalid dormant slot ignored")
	malformed = valid.duplicate(true)
	malformed["active_slot"] = 0
	_fixture(malformed)
	check(store.read(Store.PROGRESS) == fallback, "duplicate active slot")
	malformed["active_slot"] = -1
	_fixture(malformed)
	check(store.read(Store.PROGRESS) == fallback, "invalid active slot")
	malformed["format"] = Store.VERSION + 1
	_fixture(malformed)
	var future: String = FileAccess.get_file_as_string(path)
	check(store.read(Store.PROGRESS).is_empty() and store.blocked.has(Store.PROGRESS), "future save downgraded")
	check(store.switch_slot(0, valid, true).is_empty() and FileAccess.get_file_as_string(path) == future, "future file overwritten")
	store.select_account(2001)
	check(store.active_slot == 0 and store.slot_data(1, _blank()).is_empty(), "slots leaked across accounts")


func _test_interrupted() -> void:
	var recovery: BackupDouble = BackupDouble.new()
	recovery.directory = store.directory + "interrupted/"
	DirAccess.make_dir_recursive_absolute(recovery.directory)
	var broken: String = recovery.directory.path_join(Store.PROGRESS)
	DirAccess.copy_absolute(path + ".bak", broken + ".tmp")
	var before: Dictionary = recovery.read(Store.PROGRESS)
	check(recovery.recovered and before["other_slots"].size() == 2, "could not recover interrupted transaction")
	check(not recovery.switch_slot(1, before, true).is_empty(), "recovered switch failed")
	check(recovery._read(broken + ".bak", Store.PROGRESS) == before, "lost only good save while recovering")
	var cloud: String = FileAccess.get_file_as_string(broken)
	var active: Dictionary = recovery.read(Store.PROGRESS)
	# A read-only destination must not change the in-memory selection or leak
	# an uncommitted replacement to the next launch.
	recovery.writable = false
	check(recovery.switch_slot(0, active, true).is_empty(), "switch committed without a backup")
	check(recovery.active_slot == 1 and FileAccess.get_file_as_string(broken) == cloud, "uncommitted selection")
	check(not FileAccess.file_exists(broken + ".tmp"), "rejected switch left recoverable data")
