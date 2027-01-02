extends RefCounted

## One cloud transaction per completed input. Device preferences and the previous
## known-good file stay on this computer. Never deserialize objects from disk.
# Save format v12 / progression_version 9 intentionally breaks compatibility
# with pre-1.7.0 progress saves so players start a fresh journey.
const VERSION: int = 12
const MIN_PROGRESS_FORMAT: int = VERSION
const SETTINGS_FORMAT := 4
const MIN_SETTINGS_FORMAT := 2
const SLOT_COUNT: int = 3
const MAX_MOVES := 16384
const SLOT_KEYS: Array[String] = ["level", "record", "retired", "session", "started", "progression_version", "passage", "seen", "reopen"]
const LANGUAGE_NAMES := {
	"zh": "简体中文", "zh_TW": "繁體中文", "en": "English",
	"ja": "日本語", "ko": "한국어", "fr": "Français",
	"de": "Deutsch", "es": "Español", "it": "Italiano",
	"pt_BR": "Português (Brasil)", "pl": "Polski", "ru": "Русский"
}
const PROGRESSION_VERSION := 9
const PROGRESSION_BY_FORMAT := {VERSION: PROGRESSION_VERSION}
const ISLAND_AND_FINALE_MASK := (1 << 10) - 1
const LANDFALL_SHIFT := 10
const STORY_MASK := (1 << (LANDFALL_SHIFT + 9)) - 1
const PROGRESS: String = "shadow_flows_save.json"
const SETTINGS: String = "settings.json"
const LOCAL_KEYS: Array[String] = [
	"lang", "master_vol", "bgm_vol", "sfx_vol", "bgm_enabled", "sfx_enabled",
	"ambient", "reduced", "anim_speed", "graphics_high"
]
var directory: String = "user://"
var recovered: bool = false
var blocked: Dictionary = {}
var active_slot: int = 0
var _other_slots: Dictionary = {}
# A stale window must not roll back all three slots when it next autosaves or quits.
var _observed: Dictionary = {}


func select_account(account: int) -> void:
	directory = "user://profiles/%d" % account if account > 0 else "user://"
	active_slot = 0
	_other_slots = {}
	_observed.clear()
	blocked.clear()
	recovered = false


func demo_directory(account: int) -> String:
	# The old demo used a sibling of the retail user directory. Match
	# the selected profile exactly. Never search another SteamID or use the
	# shared offline save as a fallback for an authenticated account.
	var relative := "profiles/%d" % account if account > 0 else ""
	if account < 0 or directory != "user://" + relative:
		return ""
	var base := OS.get_user_data_dir().trim_suffix("/") + " Demo"
	return base.path_join(relative) if account > 0 else base


func has_progress_file() -> bool:
	var path := directory.path_join(PROGRESS)
	for suffix: String in ["", ".bak", ".tmp", ".old"]:
		if FileAccess.file_exists(path + suffix):
			return true
	return false


func seed_demo_progress(data: Dictionary) -> bool:
	# Keep the original demo read-only. Publish all three slots together,
	# and only if retail has no save or recovery candidate of its own.
	if blocked.has(PROGRESS) or has_progress_file() or not _commit(PROGRESS, data):
		return false
	active_slot = int(data.active_slot)
	_other_slots = data.other_slots.duplicate(true)
	return true


func _number(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= minimum \
			and value <= maximum and value == floorf(value)


func _valid_flags(entries: Variant) -> bool:
	if not entries is Dictionary:
		return false
	for index: String in entries:
		if not index.is_valid_int() or not entries[index] is bool:
			return false
	return true


func _valid_slot(data: Dictionary, revision: int, save_format: int) -> bool:
	return data.size() == SLOT_KEYS.size() and data.has_all(SLOT_KEYS) \
			and data["started"] is bool and data["started"] \
			and _number(data["progression_version"], revision, revision) \
			and _valid_campaign_flags(data, revision, save_format) \
			and _number(data["level"], 0, 100000) and data["session"] is Dictionary \
			and _valid_flags(data["record"]) and _valid_flags(data["retired"])


func _valid_campaign_flags(data: Dictionary, revision: int, save_format: int = VERSION) -> bool:
	return save_format == VERSION and revision == PROGRESSION_VERSION \
			and _number(data.get("passage"), 0, ISLAND_AND_FINALE_MASK) \
			and _number(data.get("seen"), 0, STORY_MASK) \
			and _valid_flags(data.get("reopen"))


func _valid_slots(data: Dictionary) -> bool:
	if not _number(data.get("active_slot"), 0, SLOT_COUNT - 1) or not data.get("other_slots") is Dictionary:
		return false
	var others: Dictionary = data["other_slots"]
	if others.size() >= SLOT_COUNT:
		return false
	for key: String in others:
		if not key.is_valid_int() or key != str(int(key)) or int(key) < 0 or int(key) >= SLOT_COUNT \
				or int(key) == int(data["active_slot"]) or not others[key] is Dictionary \
				or not _valid_slot(others[key], int(data.progression_version), int(data.format)):
			return false
	return true


func _valid_progress(data: Dictionary) -> bool:
	if not _number(data.get("format"), MIN_PROGRESS_FORMAT, VERSION):
		return false
	if not _number(data.get("progression_version"), PROGRESSION_VERSION, PROGRESSION_VERSION):
		return false
	if not _number(data.get("level"), 0, 100000) or not _valid_flags(data.get("record")) \
			or not _valid_flags(data.get("retired")):
		return false
	if not data.get("started") is bool:
		return false
	if not _valid_campaign_flags(data, int(data["progression_version"]), int(data["format"])):
		return false
	if not _valid_slots(data):
		return false
	if not data.get("achievements") is Dictionary or not data.get("session") is Dictionary:
		return false
	for key: String in data["achievements"]:
		if not data["achievements"][key] is bool or not data["achievements"][key]:
			return false
	return true


func _valid_settings(data: Dictionary) -> bool:
	for key: String in LOCAL_KEYS:
		if not data.has(key):
			continue
		var value: Variant = data[key]
		if key == "lang":
			if value not in LANGUAGE_NAMES:
				return false
		elif key == "anim_speed" or key.ends_with("_vol"):
			if not (value is float or value is int) or not is_finite(value):
				return false
			if key == "anim_speed":
				if value < 0.1 or value > 4.0:
					return false
			elif value < 0.0 or value > 1.0:
				return false
		elif not value is bool:
			return false
	return true


func _min_version(name: String) -> int:
	return MIN_SETTINGS_FORMAT if name == SETTINGS else MIN_PROGRESS_FORMAT


func _file_version(name: String) -> int:
	return SETTINGS_FORMAT if name == SETTINGS else VERSION


func _is_obsolete_progress(raw: String) -> bool:
	var json: JSON = JSON.new()
	if json.parse(raw) != OK or not json.data is Dictionary:
		return false
	var data: Dictionary = json.data
	if data.has("format"):
		return _number(data["format"], 0, MIN_PROGRESS_FORMAT - 1)
	return data.has("bests") or data.has("record")


func _contents(path: String) -> Dictionary:
	# Keep a missing file distinct from a zero-byte file and a read error.
	if not FileAccess.file_exists(path):
		return {"missing": true}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 2097152:
		return {}
	var raw: String = file.get_as_text()
	file.close()
	return {"text": raw}


func _read(path: String, name: String) -> Dictionary:
	return _decode(_contents(path).get("text", ""), name)


func _decode(raw: String, name: String, protect_version: bool = false) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(raw) != OK or not json.data is Dictionary:
		return {}
	var data: Dictionary = json.data
	if not data.has("format"):
		return {}
	var version: Variant = data["format"]
	if not _number(version, _min_version(name), _file_version(name)):
		if protect_version and not (name == PROGRESS and _number(version, 0, MIN_PROGRESS_FORMAT - 1)):
			blocked[name] = true
		return {}
	var digest: Variant = data.get("checksum")
	data.erase("checksum")
	if not digest is String or digest != JSON.stringify(data).sha256_text():
		return {}
	if name == SETTINGS:
		# Discard retired options only after verifying the original checksum.
		data.erase("orbit_camera")
		data.erase("vibration")
		return data if data.has_all(LOCAL_KEYS) and _valid_settings(data) else {}
	return data if _valid_progress(data) and _valid_settings(data) else {}


func read(name: String) -> Dictionary:
	var data: Dictionary = _read_with_backup(name)
	if name == PROGRESS:
		if not data.is_empty():
			active_slot = int(data["active_slot"])
			_other_slots = data["other_slots"].duplicate(true)
		else:
			active_slot = 0
			_other_slots = {}
	return data


func _read_with_backup(name: String) -> Dictionary:
	var path: String = directory.path_join(name)
	blocked.erase(name)
	var unrecognized := false
	for suffix: String in ["", ".tmp", ".bak"]:
		var source := _contents(path + suffix)
		if source.is_empty():
			blocked[name] = true
			return {}
		if suffix.is_empty():
			_observed[path] = source
		if source.has("missing"):
			continue
		# An interrupted upgrade may have left a newer format in .tmp.
		# Do not replace it with a readable but older backup.
		var data := _decode(source.text, name, true)
		if blocked.has(name):
			return {}
		if not data.is_empty():
			if not suffix.is_empty() and name == PROGRESS:
				recovered = true
			return data
		if name != PROGRESS or not _is_obsolete_progress(source.text):
			unrecognized = true
	if name == PROGRESS:
		var old_copy := _contents(path + ".old")
		if old_copy.is_empty():
			blocked[name] = true
			return {}
		if not old_copy.has("missing") and not _is_obsolete_progress(old_copy.text):
			unrecognized = true
	if unrecognized:
		blocked[name] = true
	return {}


func _snapshot(current: Dictionary) -> Dictionary:
	var snapshot: Dictionary = {}
	for key: String in SLOT_KEYS:
		snapshot[key] = current[key]
	return snapshot.duplicate(true)


func slot_data(index: int, current: Dictionary) -> Dictionary:
	if index < 0 or index >= SLOT_COUNT:
		return {}
	if index != active_slot:
		return _other_slots.get(str(index), {}).duplicate(true)
	if not current.has_all(SLOT_KEYS):
		return {}
	if not current["started"] and current["seen"] == 0 and current["level"] == 0 and current["record"].is_empty() \
			and current["session"].is_empty() and current["retired"].is_empty():
		return {}
	var snapshot: Dictionary = _snapshot(current)
	if not current["started"] and current["seen"] != 0:
		# The opening may be dismissed before the player chooses a puzzle.
		snapshot["session"] = {"arrival": true}
	snapshot["started"] = true
	return snapshot


func switch_slot(index: int, current: Dictionary, fresh: bool = false) -> Dictionary:
	if index < 0 or index >= SLOT_COUNT or not current.has_all(SLOT_KEYS) or not current.has("achievements"):
		return {}
	var target: Dictionary = slot_data(index, current)
	if fresh:
		# Claim the slot atomically, but keep it on the chart until the
		# player actually enters a puzzle. The first checkpoint replaces this.
		target = {"level": 0, "started": true, "record": {}, "retired": {},
			"session": {"arrival": true}, "progression_version": PROGRESSION_VERSION, "passage": 0, "seen": 0, "reopen": {}}
	if target.is_empty():
		return {}
	# A single cloud transaction covers both the outgoing checkpoint and
	# the incoming selection. Never publish an in-memory change before commit.
	var others: Dictionary = _other_slots.duplicate()
	others.erase(str(index))
	if index != active_slot:
		var outgoing: Dictionary = slot_data(active_slot, current)
		if not outgoing.is_empty():
			others[str(active_slot)] = outgoing
	var data: Dictionary = target.duplicate()
	data["achievements"] = current["achievements"]
	data["active_slot"] = index
	data["other_slots"] = others
	if not _commit(PROGRESS, data):
		return {}
	active_slot = index
	_other_slots = others
	return target


func write(name: String, fields: Dictionary) -> bool:
	if name == PROGRESS:
		if not fields.has_all(SLOT_KEYS) or not fields.has("achievements"):
			return false
		var data: Dictionary = _snapshot(fields)
		data["achievements"] = fields["achievements"]
		data["active_slot"] = active_slot
		data["other_slots"] = _other_slots
		return _commit(name, data)
	return _commit(name, fields.duplicate())


func _backup(source: String, path: String) -> bool:
	return DirAccess.copy_absolute(source, path + ".old") == OK \
			and DirAccess.rename_absolute(path + ".old", path + ".bak") == OK


func _commit(name: String, data: Dictionary) -> bool:
	if blocked.has(name):
		return false
	var path: String = directory.path_join(name)
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		return false
	data["format"] = _file_version(name)
	if name == PROGRESS and not _valid_progress(data):
		return false
	# Godot reads JSON integers as floats. Keep serialized bytes stable across reloads.
	var normalized: Dictionary = JSON.parse_string(JSON.stringify(data))
	normalized["checksum"] = JSON.stringify(normalized).sha256_text()
	var raw: String = JSON.stringify(normalized)
	var primary := _contents(path)
	if primary.get("text") == raw:
		_observed[path] = primary
		return true
	if primary.is_empty():
		return false
	# Compare before touching either recovery file, including the case where
	# both windows launched before the player had a profile.
	if primary != _observed.get(path, {"missing": true}):
		blocked[name] = true
		return false
	var temp: String = path + ".tmp"
	var has_primary := not primary.has("missing") and not _decode(primary.text, name).is_empty()
	# An interrupted launch can leave the only valid campaign in .tmp.
	# Protect every slot before opening that same path for writing.
	if not has_primary and not _read(temp, name).is_empty() and not _backup(temp, path):
		return false
	var file: FileAccess = FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(raw)
	file.flush()
	var status: Error = file.get_error()
	file.close()
	var ready: bool = status == OK and not _decode(raw, name).is_empty()
	var has_valid_backup: bool = not _read(path + ".bak", name).is_empty()
	var first_save: bool = not has_primary and not has_valid_backup
	if ready and (has_primary or first_save):
		ready = _backup(path if has_primary else temp, path)
	# A different writer may have published a save or taken over the staging
	# file while we flushed and copied the backup. Only clean up our own data.
	if status == OK and _contents(temp).get("text") != raw:
		return false
	if ready and _contents(path) != primary:
		blocked[name] = true
	elif ready and DirAccess.rename_absolute(temp, path) == OK:
		_observed[path] = {"text": raw}
		return true
	# A rejected switch must not be picked up as a recovery candidate.
	DirAccess.remove_absolute(temp)
	if first_save and ready and _contents(path + ".bak").get("text") == raw:
		DirAccess.remove_absolute(path + ".bak")
	return false


static func signature(level: Dictionary) -> String:
	var layout: Array = []
	for key: String in ["map", "rings", "inside", "door", "drive", "relief", "ice"]:
		layout.append(level.get(key))
	if level.has("light"):
		layout.append(level.light)
	if level.has("moon"):
		layout.append(level.moon)
	return JSON.stringify(layout).sha256_text()


static func checkpoint(index: int, level: Dictionary, history: Array[Dictionary]) -> Dictionary:
	# An empty move log is an occupied board, distinct from a solved level.
	var keys: PackedStringArray = []
	for prior: Dictionary in history:
		keys.append(prior["_command"])
	var session := {"level": index, "layout": signature(level), "moves": "".join(keys)}
	if level.get("light") == "memory":
		session["single_landing"] = true
	if level.has("inside"):
		session["overflight"] = true
	return session


static func restore(index: int, level: Dictionary, session: Dictionary) -> Dictionary:
	# Rebuild the exact typed state and undo stack with the production rules.
	# No animation, record updates or achievements run during replay.
	if typeof(session.get("level")) not in [TYPE_INT, TYPE_FLOAT] or session.level != index \
			or not session.get("layout") is String:
		return {}
	if session.layout != signature(level):
		return {}
	var sequence: Variant = session.get("moves")
	if not sequence is String or sequence.length() > MAX_MOVES:
		return {}
	for key: String in sequence:
		if key not in PuzzleEngine.GAME_KEYS:
			return {}
	var state: Dictionary = PuzzleEngine.initial(level)
	var history: Array[Dictionary] = []
	var turn: int = 0
	for key: String in sequence:
		var op: Dictionary = PuzzleEngine.command_for(state, key)
		if op.has("error") or PuzzleEngine.remaining(op["state"]) == 0:
			return {}
		var before: Dictionary = state.duplicate()
		before["_command"] = key
		history.append(before)
		turn += int(op.get("spin", 0))
		state = op["state"]
	return {"state": state, "history": history, "turn": turn}
