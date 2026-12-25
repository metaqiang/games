extends RefCounted

## One cloud transaction per completed input. Device preferences and the previous
## known-good file stay on this computer. Never deserialize objects from disk.
const VERSION: int = 6
const SLOT_COUNT: int = 3
const SLOT_KEYS: Array[String] = ["level", "record", "retired", "session", "started", "progression_version", "passage"]
const SINGLE_CAMPAIGN_FORMAT := 4
const MULTI_CAMPAIGN_FORMAT := 5
# Pairs of previous and current geometry signatures, keyed by the saved
# zero-based level index. No other layout may opt into partial replay.
const CHECKPOINT_UPGRADES := {
	4: { # Shadows Meet · western step removed
		"old": "fe0525c7472e49c121a98385593bfd2332015835cdc195fe2f1332a15c522755",
		"current": "45af06e6d012dd65249eb9cf22cfb837a8c448041ea5c860ab732f01ac97725e"
	},
	10: { # Hillside Rain · cell 20 raised
		"old": "117ab6a2bef5ce84a4748b848c2840af0a54235f50c3955f4e2e58c0d2069bd7",
		"current": "373d58b244e71a22c275fa82edfffb22fa0c652f57421712f0f273187962014d"
	},
	11: { # Cell 17 removed
		"old": "1e3828200acbba9375c9a42d63331a587a3172dcd762e1acebb34833f5f4bbde",
		"current": "f9bc2e5e844c47eeae57bbf00136b7e54e0bf7505c5894a6df238dfe11cce4ff"
	},
	81: { # A Crack of Light · upper flame and three-storey perch
		"old": "65067e9875bb75a7d14897196b3f25c1782437753c6eefdc973db142f7a4f644",
		"current": "04b821def9165ad6e1f80d621fd278ce3958ae015e803eee0456ddeae044f4f0"
	}
}
const SETTINGS_FORMAT := 4
const LANGUAGE_NAMES := {
	"zh": "简体中文", "zh_TW": "繁體中文", "en": "English",
	"ja": "日本語", "ko": "한국어", "fr": "Français",
	"de": "Deutsch", "es": "Español", "it": "Italiano",
	"pt_BR": "Português (Brasil)", "pl": "Polski", "ru": "Русский"
}
const PROGRESSION_VERSION := 4
const OLDEST_FORMAT := 2
const PROGRESS: String = "shadow_flows_save.json"
const SETTINGS: String = "settings.json"
const LOCAL_KEYS: Array[String] = [
	"lang", "master_vol", "bgm_vol", "sfx_vol", "bgm_enabled", "sfx_enabled",
	"ambient", "reduced", "anim_speed", "graphics_high", "vibration"
]
var directory: String = "user://"
var recovered: bool = false
var blocked: Dictionary = {}
var active_slot: int = 0
var _other_slots: Dictionary = {}


func select_account(account: int) -> void:
	directory = "user://profiles/%d" % account if account > 0 else "user://"
	active_slot = 0
	_other_slots = {}
	blocked.clear()
	recovered = false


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


func _valid_slot(data: Dictionary, revision: int) -> bool:
	var keys := SLOT_KEYS.slice(0, -1) if revision == 3 else SLOT_KEYS
	return data.size() == keys.size() and data.has_all(keys) \
			and data["started"] == true and data["progression_version"] == revision \
			and _number(data.get("passage", 0), 0, 11) \
			and _number(data["level"], 0, 100000) and data["session"] is Dictionary \
			and _valid_flags(data["record"]) and _valid_flags(data["retired"])


func _valid_slots(data: Dictionary) -> bool:
	if not _number(data.get("active_slot"), 0, SLOT_COUNT - 1) or not data.get("other_slots") is Dictionary:
		return false
	var others: Dictionary = data["other_slots"]
	if others.size() >= SLOT_COUNT:
		return false
	for key: String in others:
		if not key.is_valid_int() or key != str(int(key)) or int(key) < 0 or int(key) >= SLOT_COUNT \
				or int(key) == int(data["active_slot"]) or not others[key] is Dictionary or not _valid_slot(others[key], int(data.progression_version)):
			return false
	return true


func _valid_progress(data: Dictionary) -> bool:
	if not _number(data.get("level"), 0, 100000) or not _valid_flags(data.get("record")):
		return false
	if not _number(data.get("progression_version", 0), 0, PROGRESSION_VERSION):
		return false
	if not data.get("started", false) is bool:
		return false
	if int(data.get("format", 0)) < SINGLE_CAMPAIGN_FORMAT:
		# The old formats stored scores. Validate them before importing only
		# completion and resuming the exact move history.
		if not data.get("retired", {}) is Dictionary:
			return false
		for key: String in ["bests", "best_stars", "legacy_bests"]:
			var entries: Variant = data.get(key, {})
			if not entries is Dictionary:
				return false
			for index: String in entries:
				if not index.is_valid_int() or not _number(entries[index], -1, 3 if key == "best_stars" else 2147483647):
					return false
		if not data.has("format"):
			return data.has("bests")
		if not data.has_all(["bests", "best_stars"]) or int(data.get("progression_version", 0)) >= 3:
			return false
	elif data.get("progression_version") != (3 if int(data.format) < 6 else PROGRESSION_VERSION) or not _valid_flags(data.get("retired")):
		return false
	if int(data.get("format", 0)) >= 6 and not _number(data.get("passage"), 0, 11):
		return false
	if int(data.get("format", 0)) >= MULTI_CAMPAIGN_FORMAT and not _valid_slots(data):
		return false
	if not data.has_all(["started", "progression_version"]):
		return false
	if not data.get("achievements") is Dictionary or not data.get("session") is Dictionary:
		return false
	for key: String in data["achievements"]:
		if data["achievements"][key] != true:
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


func _file_version(name: String) -> int:
	return SETTINGS_FORMAT if name == SETTINGS else VERSION


func _read(path: String, name: String) -> Dictionary:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 2097152:
		return {}
	var raw: String = file.get_as_text()
	file.close()
	var json: JSON = JSON.new()
	if json.parse(raw) != OK or not json.data is Dictionary:
		return {}
	var data: Dictionary = json.data
	if data.has("format"):
		if not _number(data["format"], OLDEST_FORMAT, _file_version(name)):
			return {}
		var digest: Variant = data.get("checksum")
		data.erase("checksum")
		if digest != JSON.stringify(data).sha256_text():
			return {}
	elif name != PROGRESS:
		return {}
	if name == SETTINGS:
		# Discard retired options only after verifying the original checksum.
		data.erase("orbit_camera")
		return data if data.has_all(LOCAL_KEYS) and _valid_settings(data) else {}
	return data if _valid_progress(data) and _valid_settings(data) else {}


func read(name: String) -> Dictionary:
	var data: Dictionary = _read_with_backup(name)
	if name == PROGRESS:
		# Legacy saves stay in slot 1. Only a validated multi-slot file may
		# select another slot, including when the primary was damaged.
		if int(data.get("format", 0)) >= MULTI_CAMPAIGN_FORMAT:
			active_slot = int(data["active_slot"])
			_other_slots = data["other_slots"].duplicate(true)
		else:
			active_slot = 0
			_other_slots = {}
	return data


# Upgrade all dormant profiles before writing the first post-upgrade save.
func migrate_slots(upgrade: Callable) -> void:
	for slot: String in _other_slots:
		upgrade.call(_other_slots[slot])


func _read_with_backup(name: String) -> Dictionary:
	var path: String = directory.path_join(name)
	var primary: Dictionary = _read(path, name)
	if not primary.is_empty():
		return primary
	if FileAccess.file_exists(path):
		# An older executable must never downgrade a newer save.
		var json: JSON = JSON.new()
		var file: FileAccess = FileAccess.open(path, FileAccess.READ)
		if file == null or file.get_length() > 2097152 or (
				json.parse(file.get_as_text()) == OK and json.data is Dictionary
				and json.data.has("format") and not _number(json.data["format"], OLDEST_FORMAT, _file_version(name))):
			blocked[name] = true
			return {}
	for suffix: String in [".tmp", ".bak"]:
		var previous: Dictionary = _read(path + suffix, name)
		if not previous.is_empty():
			recovered = true
			return previous
	if FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak"):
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
	if not current["started"] and current["level"] == 0 and current["record"].is_empty() \
			and current["session"].is_empty() and current["retired"].is_empty():
		return {}
	var snapshot: Dictionary = _snapshot(current)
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
			"session": {"arrival": true}, "progression_version": PROGRESSION_VERSION, "passage": 0}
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
	if FileAccess.file_exists(path) and FileAccess.get_file_as_string(path) == raw:
		return true
	var temp: String = path + ".tmp"
	var has_primary: bool = not _read(path, name).is_empty()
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
	var ready: bool = status == OK and not _read(temp, name).is_empty()
	var first_save: bool = not has_primary and not FileAccess.file_exists(path + ".bak")
	if ready and (has_primary or first_save):
		ready = _backup(path if has_primary else temp, path)
	if ready and DirAccess.rename_absolute(temp, path) == OK:
		return true
	# A rejected switch must not be picked up as a recovery candidate.
	DirAccess.remove_absolute(temp)
	if first_save and ready:
		DirAccess.remove_absolute(path + ".bak")
	return false


static func signature(level: Dictionary) -> String:
	var layout: Array = []
	for key: String in ["map", "rings", "inside", "door", "drive", "relief", "ice"]:
		layout.append(level.get(key))
	if level.has("moon"):
		layout.append(level.moon)
	return JSON.stringify(layout).sha256_text()


static func checkpoint(index: int, level: Dictionary, history: Array[Dictionary]) -> Dictionary:
	if history.is_empty():
		return {}
	var keys: PackedStringArray = []
	for prior: Dictionary in history:
		keys.append(prior["_command"])
	return {"level": index, "layout": signature(level), "moves": "".join(keys)}


static func restore(index: int, level: Dictionary, session: Dictionary) -> Dictionary:
	# Rebuild the exact typed state and undo stack with the production rules.
	# No animation, record updates or achievements run during replay.
	if session.get("level") != index:
		return {}
	var layout := signature(level)
	var pair: Dictionary = CHECKPOINT_UPGRADES.get(index, {})
	var migrating: bool = pair.get("current") == layout and pair.get("old") == session.get("layout")
	if session.get("layout") != layout and not migrating:
		return {}
	var sequence: Variant = session.get("moves")
	if not sequence is String or sequence.is_empty() or sequence.length() > 16384:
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
			# Never jump past an invalid move or award a win during migration.
			if migrating and not history.is_empty():
				return {"state": state, "history": history, "turn": turn, "truncated": true}
			return {}
		var before: Dictionary = state.duplicate()
		before["_command"] = key
		history.append(before)
		turn += int(op.get("spin", 0))
		state = op["state"]
	return {"state": state, "history": history, "turn": turn}
