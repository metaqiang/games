extends Node

## Autoload: GameData
## Manages the campaign, 10 island themes, optimal route lookup tables, offline localization,
## and versioned completion records with local device preferences.

signal language_changed(lang: String)
signal settings_changed()

const PER_ISLAND := 10
# Parallel routes through the archipelago. Each clear lights one beacon.
const LANTERNS := [0, 0, 6, 6, 16, 16, 30, 30, 46, 59]
const FINALE_LANTERNS := 72
const FINALE_TRIALS := 4
# Stable puzzle identities, in the order used by the 50-level release.
const FIFTY_ORDER := [
	1, 4, 3, 5, 6, 2, 7, 11, 12, 14, 15, 18, 20, 22, 24,
	25, 26, 28, 31, 32, 33, 34, 37, 38, 40, 41, 42, 44, 46, 48,
	49, 50, 53, 55, 56, 57, 59, 60, 62, 64, 65, 67, 69, 70, 72, 73, 74, 77, 79, 80
]
const OLD_GATES := [0, 0, 4, 4, 12, 12, 21, 21, 29, 36]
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
# Ordered labels for gesture-only prompts, shared by the lesson and Controls.
const TOUCH_LABELS := {
	"zh": ["滑动", "点按或单指滑动", "双指拖动", "双指横拖后松开", "双指轻点", "双指捏合或张开"],
	"zh_TW": ["滑動", "點按或單指滑動", "雙指拖曳", "雙指橫向拖曳後鬆開", "雙指輕點", "雙指捏合或張開"],
	"en": ["Swipe", "Tap or swipe", "Drag with two fingers", "Swipe sideways with two fingers", "Tap with two fingers", "Pinch or spread"],
	"ja": ["スワイプ", "タップかスワイプ", "2本指でドラッグ", "2本指で横にスワイプ", "2本指でタップ", "ピンチイン・アウト"],
	"ko": ["밀기", "탭 또는 한 손가락으로 밀기", "두 손가락으로 드래그", "두 손가락으로 옆으로 밀기", "두 손가락으로 탭", "두 손가락으로 오므리거나 벌리기"],
	"fr": ["Balayer", "Toucher ou balayer", "Glisser à deux doigts", "Balayer de côté à deux doigts", "Toucher à deux doigts", "Pincer ou écarter"],
	"de": ["Wischen", "Tippen oder wischen", "Mit zwei Fingern ziehen", "Mit zwei Fingern seitlich wischen", "Mit zwei Fingern tippen", "Finger spreizen oder zusammenziehen"],
	"es": ["Desliza", "Toca o desliza", "Arrastra con dos dedos", "Desliza dos dedos hacia un lado", "Toca con dos dedos", "Junta o separa dos dedos"],
	"it": ["Scorri", "Tocca o scorri", "Trascina con due dita", "Scorri di lato con due dita", "Tocca con due dita", "Avvicina o allontana due dita"],
	"pt_BR": ["Deslize", "Toque ou deslize", "Arraste com dois dedos", "Deslize dois dedos para o lado", "Toque com dois dedos", "Junte ou afaste dois dedos"],
	"pl": ["Przesuń", "Dotknij lub przesuń palcem", "Przeciągnij dwoma palcami", "Przesuń dwa palce w bok", "Dotknij dwoma palcami", "Zsuń lub rozsuń palce"],
	"ru": ["Смахни", "Коснись или смахни", "Потяни двумя пальцами", "Смахни двумя пальцами вбок", "Коснись двумя пальцами", "Сведи или разведи пальцы"]
}
var _catalogues: Dictionary = {}
var _route_caches: Array[Dictionary] = []

var prefs: Dictionary = {
	"lang": "zh",
	"level": 0,
	"record": {},
	"progression_version": Store.PROGRESSION_VERSION,
	"retired": {},
	"passage": 0,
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
	"先清出通往缺口的路": "Clear a path to the opening first",
	"先走到金墙的缺口旁": "Stand by the gap in the gold wall",
	"先走到方块旁边再推": "Stand beside a block to push it",
	"暂时走不到这里": "No reachable path to that tile",
	"墙外没有落脚点": "No ground outside that wall",
	"有方块挡住了小院": "A block is blocking the courtyard",
	"小院无法爬上高台": "The courtyard cannot climb a ledge",
	"落脚点被方块占住了": "A block occupies that tile",
	"先进入小院，再推墙": "Enter the courtyard to drive the wall",
	"贴着实墙向外推": "Stand beside a solid wall and push outward",
	"请换个方向": "Try another direction",
	"把方块对准金墙的缺口": "Line up the block with the gap in the wall",
	"前方没有空格，换个方向": "No open space ahead",
	"院内外同高，白猫才能进出": "The cat can only cross on level ground",
	"缺口外没有落脚点": "There's no foothold beyond the opening",
	"从金墙的缺口走出去": "Leave through the gap in the gold wall",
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
	return island_id < islands.size() and lamps >= 0 and (developer_mode or island_id < int(prefs.passage) or lamps == 0 or cleared_count() >= lamps)


# Offsets within each ten-stop island. Either incoming trail opens a join.
# The first five lessons stay in order, introducing reach before overlap.
const TRAILS := [[], [0], [0], [1, 2], [3], [4], [5], [5], [6, 7], [8]]
const TRAIL_TEXT := {
	"zh": ["先解开第 %s 关", " 或 "], "zh_TW": ["先解開第 %s 關", " 或 "],
	"en": ["Solve %s first", " or "], "ja": ["先に %s をクリア", " か "],
	"ko": ["%s번을 먼저 클리어하세요", "번 또는 "], "fr": ["Terminez d’abord le niveau %s", " ou "],
	"de": ["Löse zuerst %s", " oder "], "es": ["Resuelve primero el nivel %s", " o "],
	"it": ["Completa prima il livello %s", " o "], "pt_BR": ["Resolva primeiro a fase %s", " ou "],
	"pl": ["Najpierw ukończ poziom %s", " lub "], "ru": ["Сначала пройди уровень %s", " или "]
}


func route_parents(idx: int) -> Array[int]:
	var parents: Array[int] = []
	if idx < 0 or idx >= levels.size():
		return parents
	if idx in [2, 3]:
		parents.append(idx - 1)
	else:
		var stop := idx % PER_ISLAND
		for from: int in TRAILS[stop]:
			parents.append(idx - stop + from)
	return parents


func is_level_unlocked(idx: int) -> bool:
	if idx < 0 or idx >= levels.size() or not is_island_unlocked(island_for(idx)):
		return false
	if developer_mode or is_cleared(idx):
		return true
	if idx == levels.size() - 1:
		# A special last voyage. Four trials in any combination still count.
		return int(prefs.passage) == 11 or (cleared_count() >= FINALE_LANTERNS and finale_trials() >= FINALE_TRIALS)
	# Earlier saves could stop at any puzzle on an open island. Honour that
	# destination without granting extra lights or opening its successors.
	if prefs.started and idx == int(prefs.level):
		return true
	if idx % PER_ISLAND == 0:
		return true
	for from: int in route_parents(idx):
		if is_cleared(from):
			return true
	return false


func level_lock_reason(idx: int) -> String:
	if idx < 0 or idx >= levels.size() or is_level_unlocked(idx):
		return ""
	if not is_island_unlocked(island_for(idx)):
		var need := lights_required(island_for(idx))
		return loc("点亮 %d 盏海灯解锁  ·  还差 %d 盏", "Light %d lanterns to unlock  ·  %d more") % [need, need - cleared_count()]
	if idx == levels.size() - 1:
		return finale_reason()
	var names := PackedStringArray()
	for from: int in route_parents(idx):
		names.append("%02d" % (from + 1))
	var copy: Array = TRAIL_TEXT[prefs.lang]
	return copy[0] % String(copy[1]).join(names)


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
	if not is_level_unlocked(levels.size() - 1) or developer_mode or prefs.passage == 11:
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
func _migrate_slot(slot: Dictionary) -> void:
	var saved := slot.duplicate(true)
	var original_order := int(saved.get("progression_version", 0)) < 2
	var lookup := {}
	for i in levels.size():
		if original_order:
			var legacy := int(levels[i]["legacy_id"])
			if legacy not in REPLACED_LEGACY_IDS:
				lookup[legacy - 1] = i
		else:
			var old := FIFTY_ORDER.find(int(levels[i].legacy_id))
			if old >= 0:
				lookup[old] = i
	var retired := {}
	for key: String in saved.get("retired", {}):
		var entry: Variant = saved.retired[key]
		if key.is_valid_int() and ((entry is bool and entry) or (entry is Dictionary and entry.get("cleared", false))):
			retired[key] = true
	var completed := {}
	var old_size := islands.size() * PREVIOUS_PER_ISLAND if original_order else FIFTY_ORDER.size()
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
	slot["record"] = completed
	slot["retired"] = retired
	if not completed.is_empty() or not retired.is_empty():
		slot["started"] = true
	# Preserve earned access, without crediting any of the new stages.
	slot["passage"] = 0
	if not original_order:
		for k in OLD_GATES.size():
			if completed.size() >= OLD_GATES[k]:
				slot.passage = k + 1
		var trials := 0
		for k in range(45, 49):
			if completed.get(str(lookup[k]), false):
				trials += 1
		if completed.size() >= 40 and trials >= 2:
			slot.passage = 11
	var previous := int(saved["level"])
	if lookup.has(previous):
		slot["level"] = lookup[previous]
		var session: Dictionary = slot.get("session", {})
		if session.get("arrival", false) and previous == 0:
			slot["session"] = {"arrival": true}
		elif session.get("level") == previous:
			session["level"] = slot["level"]
		else:
			slot["session"] = {}
	else:
		slot["session"] = {}
		if original_order and previous < old_size:
			var start := int(previous / PREVIOUS_PER_ISLAND) * PER_ISLAND
			slot["level"] = start
			for i in range(start, start + PER_ISLAND):
				if not completed.get(str(i), false):
					slot["level"] = i
					break
	slot["progression_version"] = Store.PROGRESSION_VERSION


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
		# Carry the old score fields only as migration input. Old unversioned
		# files do not contain a trustworthy checkpoint or achievement list.
		var slot := saved.duplicate(true)
		slot["session"] = prefs.session
		slot["started"] = prefs.started
		_migrate_slot(slot)
		for key: String in Store.SLOT_KEYS:
			prefs[key] = slot[key]
		prefs.achievements.erase("ALL_STARS")
		store.migrate_slots(_migrate_slot)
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


func ending_pending() -> bool:
	return not developer_mode and prefs.session.get("pending_ending", false) == true


# The last move, undo and retry can all save before the film finishes.
# Keep the flag in this slot, independent of any playable checkpoint.
func _set_session(checkpoint: Dictionary, first_finale: bool = false) -> void:
	if first_finale or ending_pending():
		checkpoint["pending_ending"] = true
	prefs.session = checkpoint


func save_session(idx: int, history: Array[Dictionary]) -> void:
	prefs["started"] = true
	prefs["level"] = idx
	_set_session(Store.checkpoint(idx, get_level(idx), history))
	save_progress()


func restore_session(idx: int) -> Dictionary:
	if not prefs["started"] or idx < 0 or idx >= levels.size() or idx != int(prefs["level"]):
		return {}
	return Store.restore(idx, get_level(idx), prefs["session"])


func is_en() -> bool:
	return String(prefs["lang"]) == "en"





func touch_label(action: String) -> String:
	var column := ["swipe", "move", "peek", "view_turn", "view_reset", "zoom"].find(action)
	return TOUCH_LABELS[prefs.lang][column] if column >= 0 else ""


func language_name() -> String:
	return Store.LANGUAGE_NAMES.get(prefs.lang, "English")


func wide_glyphs() -> bool:
	return prefs.lang in ["zh", "zh_TW", "ja", "ko"]


func _catalogue(code: String) -> Dictionary:
	if _catalogues.has(code):
		return _catalogues[code]
	var path := "res://data/lang_%s.json" % code
	if code in Store.LANGUAGE_NAMES and FileAccess.file_exists(path):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Dictionary and data.get("ui") is Dictionary and data.get("levels") is Array and data.get("islands") is Array:
			if data.levels.size() == levels.size() and data.islands.size() == islands.size():
				_catalogues[code] = data
				return data
	_catalogues[code] = {}
	return {}


func loc(zh: String, en: String) -> String:
	match prefs.lang:
		"zh": return zh
		"en": return en
	return _catalogue(prefs.lang).get("ui", {}).get(zh, en)


func translate_msg(zh_msg: String) -> String:
	return loc(zh_msg, MESSAGES_EN.get(zh_msg, zh_msg))


func set_language(lang: String) -> void:
	if lang not in Store.LANGUAGE_NAMES or prefs.lang == lang:
		return
	prefs.lang = lang
	save_progress()
	language_changed.emit(lang)


# Only the narrative is translated. Neither mechanics nor replays depend on
# the active language. Keep the original bilingual text as a safe fallback.
func _text(section: String, index: int, field: String, column: int) -> String:
	var source := get_level(index) if section == "levels" else get_island(index)
	if prefs.lang == "zh":
		return source.get(field + "_zh", "")
	if not is_en():
		var rows: Array = _catalogue(prefs.lang).get(section, [])
		if index >= 0 and index < rows.size() and rows[index] is Array and rows[index].size() > column:
			return rows[index][column]
	return source.get(field + "_en", "")


func get_level(idx: int) -> Dictionary:
	if levels.is_empty():
		return {}
	return levels[clampi(idx, 0, levels.size() - 1)]


func get_island(island_idx: int) -> Dictionary:
	if islands.is_empty():
		return {}
	return islands[clampi(island_idx, 0, islands.size() - 1)]


func level_name(idx: int) -> String:
	return _text("levels", idx, "name", 0)


func level_cue(idx: int) -> String:
	return _text("levels", idx, "cue", 1)


func level_nudge(idx: int) -> String:
	return _text("levels", idx, "nudge", 2)


func level_hint(idx: int) -> String:
	return _text("levels", idx, "hint", 3)


func island_name(idx: int) -> String:
	return _text("islands", idx, "name", 0)


func island_motif(idx: int) -> String:
	return _text("islands", idx, "motif", 1)


func island_resident(idx: int) -> String:
	return _text("islands", idx, "resident", 2)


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


func _landing_after_clear(idx: int) -> int:
	# The suggested stop follows the numbers, including a sibling at a fork
	# and a previously solved stop on a replay. Manual navigation still follows
	# the trails, so a player can choose the open junction instead.
	if idx == levels.size() - 1:
		return idx
	if is_level_unlocked(idx + 1):
		return idx + 1
	# A migrated save can enter one arm without unlocking the other.
	var shore := mini((island_for(idx) + 1) * PER_ISLAND, levels.size())
	for i in range(idx + 2, shore):
		if idx in route_parents(i) and is_level_unlocked(i):
			return i
	# A locked island or finale needs more lights. Offer a nearby open puzzle
	# and never record a locked stop as the player's saved destination.
	for i in range(idx - 1, -1, -1):
		if not is_cleared(i) and is_level_unlocked(i):
			return i
	return idx


func record_win(idx: int, steps: int) -> Dictionary:
	if not is_level_unlocked(idx):
		return {"steps": steps, "homecoming": false}
	var first := not is_cleared(idx)
	var homecoming := first and island_cleared_count(island_for(idx)) == PER_ISLAND - 1
	prefs["record"][str(idx)] = true
	prefs["started"] = true
	prefs["level"] = _landing_after_clear(idx)
	_set_session({}, first and idx == levels.size() - 1 and not developer_mode)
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
