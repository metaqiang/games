extends Node

## Autoload: GameData
## Manages the campaign, 10 island themes, optimal route lookup tables, bilingual localization (ZH/EN),
## and versioned completion records with local device preferences.

signal language_changed(lang: String)
signal settings_changed()

const PER_ISLAND := 5
# Shared thresholds open separate shores together. Any nine of the first
# 45 puzzles can be skipped on the way to the last island.
const LANTERNS := [0, 0, 4, 4, 12, 12, 21, 21, 29, 36]
const FINALE_LANTERNS := 40
const FINALE_TRIALS := 2
const PREVIOUS_PER_ISLAND := 8
var _normal_profile: Dictionary = {}
var developer_mode: bool:
	get:
		return not _normal_profile.is_empty() and developer_available()
	set(enabled):
		if enabled and _normal_profile.is_empty() and developer_available():
			_normal_profile = prefs
			prefs = prefs.duplicate(true)
		elif not enabled and not _normal_profile.is_empty():
			var local := _settings()
			prefs = _normal_profile
			_normal_profile = {}
			prefs.merge(local, true)

# These original mirror puzzles were replaced by unrelated echo puzzles.
const REPLACED_LEGACY_IDS := [42, 44, 46, 48]
const LEVELS_PATH: String = "res://data/levels.json"
const ROUTES_PATH: String = "res://data/routes.json"
const SAVE_PATH: String = "user://shadow_flows_save.json"

const Store = preload("res://scripts/core/save_store.gd")
const Awards = preload("res://scripts/core/achievements.gd")
const SteamBridge = preload("res://scripts/core/steam_bridge.gd")
var store: Store = Store.new()
var steam: SteamBridge = SteamBridge.new()
var save_failed: bool = false
var _defaults: Dictionary
var _last_settings: Dictionary = {}

var islands: Array[Dictionary] = []
var levels: Array[Dictionary] = []
var routes_raw: Array = []
var _route_caches: Array[Dictionary] = []

var prefs: Dictionary = {
	"lang": "zh",
	"level": 0,
	"record": {},
	"progression_version": Store.PROGRESSION_VERSION,
	"retired": {},
	"started": false,
	"achievements": {},
	"session": {},
	"master_vol": 0.9,
	"bgm_vol": 0.72,
	"sfx_vol": 0.85,
	"bgm_enabled": true,
	"sfx_enabled": true,
	"ambient": true,
	"reduced": false,
	"anim_speed": 1.0,
	"graphics_high": true,
	"vibration": true
}

const MESSAGES_EN: Dictionary = {
	"还没有可以撤销的操作": "Nothing to undo yet",
	"已回到你的进度": "Returned to your puzzle",
	"转动视角，院门也会跟着小岛转": "Turn the island to rotate the courtyard gates",
	"先清出一条通往金门的路": "Clear a path to the golden gate",
	"先到小院的开口旁": "Stand beside the courtyard opening",
	"先走到方块旁边再推": "Stand beside a block to push it",
	"暂时走不到这里": "No reachable path to that tile",
	"墙外没有落脚点": "No ground outside that wall",
	"有方块挡住了小院": "A block is blocking the courtyard",
	"小院无法爬上高台": "The courtyard cannot climb a ledge",
	"落脚点被方块占住了": "A block occupies that tile",
	"先进入小院，再推墙": "Enter the courtyard to drive the wall",
	"贴着实墙向外推": "Stand beside a solid wall and push outward",
	"请换个方向": "Try another direction",
	"把方块对准青色踏板": "Line up the block with the teal step",
	"前方没有空格，换个方向": "No open space ahead",
	"和门槛同高才能进出": "The ground must be level with the gate",
	"门外没有空格": "The tile outside the gate is blocked",
	"从青色踏板走出去": "Exit across a teal step",
	"到边缘了，换个方向": "Edge of the island",
	"前面有墙，换个方向推": "A wall is in the way",
	"前面没有路": "No path ahead",
	"前后的方块不在同一高度": "Blocks at different heights cannot push each other",
	"站到和方块一样高的地方再推": "Stand level with the block to push",
	"每次只能跨一层台阶": "Climb or descend one step at a time",
	"方块只能顺着台阶往下推": "Blocks can only be pushed level or downhill"
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_defaults = prefs.duplicate(true)
	_load_game_data()
	steam.initialize()
	store.select_account(steam.account_id)
	load_save()
	set_process(steam.account_id != 0)


func _process(delta: float) -> void:
	steam.pump(delta)


func _load_game_data() -> void:
	if FileAccess.file_exists(LEVELS_PATH):
		var txt: String = FileAccess.get_file_as_string(LEVELS_PATH)
		var parsed: Variant = JSON.parse_string(txt)
		if parsed is Dictionary:
			islands.clear()
			for isl in (parsed["islands"] as Array):
				islands.append(isl as Dictionary)
			levels.clear()
			for lv in (parsed["levels"] as Array):
				levels.append(lv as Dictionary)
	if FileAccess.file_exists(ROUTES_PATH):
		var rtxt: String = FileAccess.get_file_as_string(ROUTES_PATH)
		var rparsed: Variant = JSON.parse_string(rtxt)
		if rparsed is Array:
			routes_raw = rparsed
	_route_caches.clear()
	for _i in range(levels.size()):
		_route_caches.append({})


func island_for(idx: int) -> int:
	return int(get_level(idx).get("island", 0))


# Steam staging always excludes the developer switch, including offline launches.
func developer_available() -> bool:
	return int(ProjectSettings.get_setting("wsf/steam/app_id", 0)) == 0 and not OS.has_feature("retail")


func lights_required(island_id: int) -> int:
	return LANTERNS[island_id] if island_id >= 0 and island_id < LANTERNS.size() else -1


func is_island_unlocked(island_id: int) -> bool:
	var lamps := lights_required(island_id)
	return island_id < islands.size() and lamps >= 0 and (developer_mode or lamps == 0 or cleared_count() >= lamps)


func is_level_unlocked(idx: int) -> bool:
	if idx < 0 or idx >= levels.size() or not is_island_unlocked(island_for(idx)):
		return false
	return developer_mode or idx != levels.size() - 1 or (
			cleared_count() >= FINALE_LANTERNS and finale_trials() >= FINALE_TRIALS)


func finale_trials() -> int:
	var count := 0
	for idx in range(levels.size() - PER_ISLAND, levels.size() - 1):
		if is_cleared(idx):
			count += 1
	return count


func finale_reason() -> String:
	var start := levels.size() - PER_ISLAND + 1
	var lamps := loc("海灯 %d/%d", "Lanterns %d/%d") % [mini(cleared_count(), FINALE_LANTERNS), FINALE_LANTERNS]
	var local := loc("第 %d–%d 关", "Levels %d–%d") % [start, levels.size() - 1]
	return lamps + "   ·   " + local + loc(" 任解 %d 关（%d/%d）", "   Solve any %d (%d/%d)") % [
			FINALE_TRIALS, mini(finale_trials(), FINALE_TRIALS), FINALE_TRIALS]


# Called only for a first clear, after its light has been recorded.
func just_opened_finale(idx: int) -> bool:
	if not is_level_unlocked(levels.size() - 1) or developer_mode:
		return false
	return cleared_count() == FINALE_LANTERNS or (idx >= levels.size() - PER_ISLAND
			and idx < levels.size() - 1 and finale_trials() == FINALE_TRIALS)


func is_new_journey() -> bool:
	# An empty undo stack alone also occurs on a real board after a restart.
	return not prefs.started or prefs.session.get("arrival", false) == true


func resume_level() -> int:
	var target := _saved_level()
	if is_level_unlocked(target):
		return target
	# A legacy save can point into a locked island. Do not delete its checkpoint
	# or credit unplayed levels just because the old build allowed free travel.
	for i in levels.size():
		if not is_cleared(i) and is_level_unlocked(i):
			return i
	return 0


func _saved_level() -> int:
	var idx := int(prefs.get("level", 0))
	if idx >= 0 and idx < levels.size():
		return idx
	for i in levels.size():
		if not is_cleared(i):
			return i
	return 0


# Earlier releases used either eight or five levels per island. Preserve
# completed puzzles by identity, never move a clear onto a replacement.
func _migrate_progress(saved: Dictionary) -> void:
	var original_order := int(saved.get("progression_version", 0)) < 2
	var lookup := {}
	for i in levels.size():
		if original_order:
			var legacy := int(levels[i]["legacy_id"])
			if legacy not in REPLACED_LEGACY_IDS:
				lookup[legacy - 1] = i
		else:
			lookup[i] = i
	var retired := {}
	for key: String in saved.get("retired", {}):
		var entry: Variant = saved.retired[key]
		if key.is_valid_int() and ((entry is bool and entry) or (entry is Dictionary and entry.get("cleared", false))):
			retired[key] = true
	var completed := {}
	var old_size := islands.size() * PREVIOUS_PER_ISLAND if original_order else levels.size()
	for old in old_size:
		var key := str(old)
		# Some prototype saves have sparse flags. A positive finish result
		# also establishes a win, while zero alone was a placeholder.
		var solved: bool = saved.record.get(key, false) or int(saved.get("bests", {}).get(key, 0)) > 0 \
				or int(saved.get("best_stars", {}).get(key, 0)) > 0
		if not solved:
			continue
		if lookup.has(old):
			completed[str(lookup[old])] = true
		else:
			retired[key] = true
	prefs["record"] = completed
	prefs["retired"] = retired
	if not completed.is_empty() or not retired.is_empty():
		prefs["started"] = true
	prefs["achievements"].erase("ALL_STARS")
	var previous := int(saved["level"])
	if lookup.has(previous):
		prefs["level"] = lookup[previous]
		var session: Dictionary = prefs["session"]
		if session.get("level") == previous:
			session["level"] = prefs["level"]
		else:
			prefs["session"] = {}
	else:
		prefs["session"] = {}
		if original_order and previous < old_size:
			var start := int(previous / PREVIOUS_PER_ISLAND) * PER_ISLAND
			prefs["level"] = start
			for i in range(start, start + PER_ISLAND):
				if not is_cleared(i):
					prefs["level"] = i
					break
	prefs["progression_version"] = Store.PROGRESSION_VERSION


func load_save() -> void:
	developer_mode = false
	store.blocked.clear()
	store.recovered = false
	prefs = _defaults.duplicate(true)
	var saved: Dictionary = store.read(Store.PROGRESS)
	var settings: Dictionary = store.read(Store.SETTINGS)
	_last_settings.clear()
	var imported: bool = not saved.is_empty() and not saved.has("format")
	for key: String in prefs:
		if key in Store.LOCAL_KEYS:
			if imported and saved.has(key):
				prefs[key] = saved[key]
			elif settings.has(key):
				prefs[key] = settings[key]
		elif saved.has(key) and (not imported or key not in ["session", "achievements"]):
			prefs[key] = saved[key]
	save_failed = not store.blocked.is_empty()
	if saved.is_empty():
		return
	prefs["started"] = bool(saved.get("started", not prefs["record"].is_empty() or int(prefs["level"]) > 0))
	var migrated := int(saved.get("progression_version", 0)) < Store.PROGRESSION_VERSION
	if migrated:
		_migrate_progress(saved)
	prefs["level"] = _saved_level()
	var count: int = prefs["achievements"].size()
	_check_milestones()
	for id: String in prefs["achievements"]:
		if Awards.BOOK.has(id):
			steam.enqueue(id)
	if migrated or imported or int(saved.get("format", 0)) < Store.VERSION or store.recovered or count != prefs["achievements"].size():
		save_progress()


func slot_summaries() -> Array[Dictionary]:
	var summaries: Array[Dictionary] = []
	var profile := _normal_profile if developer_mode else prefs
	for idx in Store.SLOT_COUNT:
		var slot := store.slot_data(idx, profile)
		var record: Dictionary = slot.get("record", {})
		var lights := 0
		for i in levels.size():
			if record.get(str(i), false):
				lights += 1
		summaries.append({"used": not slot.is_empty(), "level": clampi(int(slot.get("level", 0)), 0, levels.size() - 1),
				"lanterns": lights, "active": idx == store.active_slot})
	return summaries


func switch_slot(idx: int, fresh: bool) -> bool:
	if developer_mode or idx < 0 or idx >= Store.SLOT_COUNT:
		return false
	# Commit the new selection before changing the live board or undo history.
	var selected := store.switch_slot(idx, prefs, fresh)
	if selected.is_empty():
		save_failed = true
		return false
	prefs.merge(selected, true)
	save_failed = not store.blocked.is_empty()
	return true


func _settings() -> Dictionary:
	var values: Dictionary = {}
	for key: String in Store.LOCAL_KEYS:
		values[key] = prefs[key]
	return values


func save_progress() -> void:
	# Migrate device preferences before replacing a legacy mixed file.
	var settings: Dictionary = _settings()
	if settings != _last_settings:
		if store.write(Store.SETTINGS, settings):
			_last_settings = settings
		else:
			if not save_failed:
				push_warning("Cannot save local settings.")
			save_failed = true
	# Test sessions can update local preferences, never cloud progress.
	if developer_mode:
		return
	var progress := {}
	for key: String in _defaults:
		if key not in Store.LOCAL_KEYS:
			progress[key] = prefs[key]
	if not store.write(Store.PROGRESS, progress):
		if not save_failed:
			push_warning("Cannot save progress. Existing data was preserved.")
		save_failed = true


func _unlock(id: String) -> void:
	if developer_mode:
		return
	if not prefs["achievements"].has(id):
		prefs["achievements"][id] = true
		steam.enqueue(id)


func _check_milestones() -> void:
	var cleared: int = 0
	for island: int in islands.size():
		var count: int = island_cleared_count(island)
		if count == PER_ISLAND:
			_unlock("ISLAND")
		cleared += count
	if cleared > 0:
		_unlock("FIRST_CLEAR")
	if cleared == levels.size() and cleared > 0:
		_unlock("ALL_CLEAR")


func observe_action(op: Dictionary) -> void:
	for id: String in Awards.from_action(op):
		_unlock(id)


func save_session(idx: int, history: Array[Dictionary]) -> void:
	prefs["started"] = true
	prefs["level"] = idx
	prefs["session"] = Store.checkpoint(idx, get_level(idx), history)
	save_progress()


func restore_session(idx: int) -> Dictionary:
	if not prefs["started"] or idx < 0 or idx >= levels.size() or idx != int(prefs["level"]):
		return {}
	return Store.restore(idx, get_level(idx), prefs["session"])


func is_en() -> bool:
	return String(prefs["lang"]) == "en"


func loc(zh: String, en: String) -> String:
	return en if is_en() else zh


func translate_msg(zh_msg: String) -> String:
	if is_en() and MESSAGES_EN.has(zh_msg):
		return String(MESSAGES_EN[zh_msg])
	return zh_msg


func set_language(lang: String) -> void:
	var target: String = "en" if lang == "en" else "zh"
	if String(prefs["lang"]) == target:
		return
	prefs["lang"] = target
	save_progress()
	language_changed.emit(target)


func toggle_language() -> void:
	set_language("zh" if is_en() else "en")


func get_level(idx: int) -> Dictionary:
	if levels.is_empty():
		return {}
	return levels[clampi(idx, 0, levels.size() - 1)]


func get_island(island_idx: int) -> Dictionary:
	if islands.is_empty():
		return {}
	return islands[clampi(island_idx, 0, islands.size() - 1)]


func level_name(idx: int) -> String:
	var lv: Dictionary = get_level(idx)
	return String(lv.get("name_en", "")) if is_en() else String(lv.get("name_zh", ""))


func level_cue(idx: int) -> String:
	var lv: Dictionary = get_level(idx)
	return String(lv.get("cue_en", "")) if is_en() else String(lv.get("cue_zh", ""))


func level_nudge(idx: int) -> String:
	var lv: Dictionary = get_level(idx)
	return String(lv.get("nudge_en", "")) if is_en() else String(lv.get("nudge_zh", ""))


func level_hint(idx: int) -> String:
	var lv: Dictionary = get_level(idx)
	return String(lv.get("hint_en", "")) if is_en() else String(lv.get("hint_zh", ""))


func island_name(island_idx: int) -> String:
	var isl: Dictionary = get_island(island_idx)
	return String(isl.get("name_en", "")) if is_en() else String(isl.get("name_zh", ""))


func island_motif(island_idx: int) -> String:
	var isl: Dictionary = get_island(island_idx)
	return String(isl.get("motif_en", "")) if is_en() else String(isl.get("motif_zh", ""))


func island_resident(island_idx: int) -> String:
	var isl: Dictionary = get_island(island_idx)
	return String(isl.get("resident_en", "")) if is_en() else String(isl.get("resident_zh", ""))


func is_cleared(idx: int) -> bool:
	var rec: Dictionary = prefs["record"]
	return bool(rec.get(str(idx), false))


func cleared_count() -> int:
	var count := 0
	for idx in levels.size():
		if is_cleared(idx):
			count += 1
	return count


func island_cleared_count(island_idx: int) -> int:
	var count: int = 0
	var start_idx: int = island_idx * PER_ISLAND
	var end_idx: int = mini(levels.size(), start_idx + PER_ISLAND)
	for i in range(start_idx, end_idx):
		if is_cleared(i):
			count += 1
	return count


func record_win(idx: int, steps: int) -> Dictionary:
	if not is_level_unlocked(idx):
		return {"steps": steps, "homecoming": false}
	var homecoming := not is_cleared(idx) and island_cleared_count(island_for(idx)) == PER_ISLAND - 1
	prefs["record"][str(idx)] = true
	prefs["started"] = true
	var next := mini(idx + 1, levels.size() - 1)
	if not is_level_unlocked(next):
		# A player may jump straight to the fifth stop on an island.
		# Prefer the closest unfinished puzzle on that shore.
		next = idx
		for i in range(idx - 1, -1, -1):
			if not is_cleared(i) and is_level_unlocked(i):
				next = i
				break
	prefs["level"] = next
	prefs["session"] = {}
	_check_milestones()
	save_progress()
	# The step counter is local to this run. Completion is the only record.
	return {"steps": steps, "homecoming": homecoming}


func get_optimal_hint(g: Dictionary, idx: int) -> String:
	if idx < 0 or idx >= routes_raw.size():
		return ""
	return PuzzleEngine.advice_from_routes(g, routes_raw[idx], _route_caches[idx])


func notify_settings_changed() -> void:
	save_progress()
	settings_changed.emit()
