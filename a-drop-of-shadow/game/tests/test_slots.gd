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


func _fixture(data: Dictionary) -> void:
	var fields: Dictionary = JSON.parse_string(JSON.stringify(data))
	fields["checksum"] = JSON.stringify(fields).sha256_text()
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(fields))
	file.close()


func _blank() -> Dictionary:
	return {"started": false, "level": 0, "record": {}, "retired": {}, "session": {},
			"progression_version": Store.PROGRESSION_VERSION, "passage": 0, "achievements": {}}


func _init() -> void:
	if DisplayServer.get_name() != "headless" or not OS.get_user_data_dir().get_file().begins_with("qa-"):
		printerr("Use the isolated native check runner.")
		quit(1)
		return
	store.directory = "user://profiles/slots-%d/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(store.directory)
	path = store.directory.path_join(Store.PROGRESS)
	_test_empty()
	_test_migration()
	_test_level_upgrades()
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


func _test_migration() -> void:
	var old: Dictionary = _blank()
	old.erase("passage")
	old.progression_version = 3
	old.merge({"format": 4, "started": true, "level": 12, "record": {"2": true, "9": true},
		"retired": {"58": true}, "session": {"level": 12, "moves": "RQ", "layout": "legacy"},
		"achievements": {"FIRST_CLEAR": true}}, true)
	old = JSON.parse_string(JSON.stringify(old))
	_fixture(old)
	var current: Dictionary = store.read(Store.PROGRESS)
	check(current == old and store.active_slot == 0, "single-slot upgrade")
	check(store.slot_data(2, current).is_empty(), "old account inherited dormant slots")
	current["passage"] = 0
	current.progression_version = Store.PROGRESSION_VERSION
	current["lang"] = "en"
	var fresh: Dictionary = store.switch_slot(1, current, true)
	check(fresh.get("level") == 0 and fresh["record"].is_empty() and fresh["session"] == {"arrival": true}, "inherited checkpoint")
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
	check(snapshot["retired"] == old["retired"] and snapshot["session"] == old["session"], "lost old checkpoint")
	snapshot["record"].clear()
	raw["other_slots"]["0"]["session"].clear()
	snapshot = store.slot_data(0, current)
	check(snapshot["record"] == old["record"] and snapshot["session"] == old["session"], "leaked snapshot reference")


func _test_level_upgrades() -> void:
	var levels: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json")).levels
	# Replay real checkpoints from the previous four layouts, including the
	# detonation in level 82. Re-saving must replace only the layout signature.
	var previous := {
		4: ["#.1.1..", "0112100", "LUQQR"],
		10: ["#111111.#", "011122220", "RURUL"],
		11: ["..B..1..", "01122222", "UULDRDLL"],
		81: ["##...1B#", "00011120", "ULLLDRRDRUUU"]
	}
	for index: int in previous:
		var current: Dictionary = levels[index]
		var former := current.duplicate(true)
		former.map[2] = previous[index][0]
		former.relief[2] = previous[index][1]
		var session := {"level": index, "layout": Store.signature(former), "moves": previous[index][2]}
		var pair: Dictionary = Store.CHECKPOINT_UPGRADES[index]
		check(session.layout == pair.old and Store.signature(current) == pair.current, "unexpected layouts L%d" % (index + 1))
		var restored := Store.restore(index, current, session)
		check(restored.get("state") == PuzzleEngine.replay(current, session.moves).state and not restored.has("truncated"),
				"compatible replay discarded L%d" % (index + 1))
		if not restored.is_empty():
			var updated := Store.checkpoint(index, current, restored.history)
			check(updated.layout == pair.current and updated.moves == session.moves
					and Store.restore(index, current, updated) == restored, "migration round trip L%d" % (index + 1))
	var level: Dictionary = levels[4]
	var old := level.duplicate(true)
	old.map[2] = previous[4][0]
	old.relief[2] = previous[4][1]
	var legacy := {"level": 4, "layout": Store.signature(old), "moves": "LUUQ"}
	# The third step used to land on the removed tile. Preserve LU and its undo.
	check(PuzzleEngine.replay(old, legacy.moves).state.worlds[0].p == 15, "old save never reached removed step")
	var partial := Store.restore(4, level, legacy)
	check(partial.get("truncated", false) and partial.state == PuzzleEngine.replay(level, "LU").state
			and partial.history.size() == 2 and partial.turn == 0 and legacy.moves == "LUUQ", "lost valid prefix")
	check(Store.restore(4, level, {"level": 4, "layout": Store.signature(level), "moves": "LUUQ"}).is_empty(),
			"invalid current save restored as a legacy checkpoint")
	legacy.moves += "X"
	check(Store.restore(4, level, legacy).is_empty(), "invalid command in truncated suffix")
	legacy.moves = "LU"
	legacy.level = 3
	check(Store.restore(3, levels[3], legacy).is_empty(), "step migration leaked into another level")
	var crossing := Store.restore(11, levels[11],
			{"level": 11, "layout": Store.CHECKPOINT_UPGRADES[11].old, "moves": "DLLLLULU"})
	check(crossing.get("truncated", false) and crossing.history.size() == 7
			and crossing.state.worlds[0].p == 25, "returned a player on the missing tile in L12")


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
	check(current["session"]["moves"] == "RQ" and current["level"] == 12, "lost legacy checkpoint")
	check(store.slot_data(1, current)["session"]["moves"] == "EQ", "outgoing session not saved")
	current.merge(store.switch_slot(0, current, true), true)
	check(current["record"].is_empty() and current["session"] == {"arrival": true} and current["retired"].is_empty(), "reset current slot")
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
