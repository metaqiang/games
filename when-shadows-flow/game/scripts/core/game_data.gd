extends Node

## Autoload: GameData
## Manages all 80 levels, 10 island themes, optimal route lookup tables, bilingual localization (ZH/EN),
## 3-star par rating, and persistent user://save.json settings & records.

signal language_changed(lang: String)
signal settings_changed()

const LEVELS_PATH: String = "res://data/levels.json"
const ROUTES_PATH: String = "res://data/routes.json"
const SAVE_PATH: String = "user://shadow_flows_save.json"

const STAR_MINIMUM: int = 2
const STAR_FRACTION: float = 1.0 / 3.0
const STAR_SECOND: int = 2

var islands: Array[Dictionary] = []
var levels: Array[Dictionary] = []
var routes_raw: Array = []
var _route_caches: Array[Dictionary] = []

var prefs: Dictionary = {
	"lang": "zh",
	"level": 0,
	"record": {},
	"bests": {},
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
	"裂岩需要炸弹才能炸开": "Push a bomb into the cracked rock",
	"还没有可以撤销的操作": "Nothing to undo yet",
	"已回到你的进度": "Returned to your puzzle",
	"转动视角，院门也会跟着小岛转": "Turn the island to rotate the courtyard gates",
	"先站到实墙中间的箭头上": "Stand on the brass arrow by the solid wall",
	"先清出一条通往金门的路": "Clear a path to the golden gate",
	"先到小院的开口旁": "Stand beside the courtyard opening",
	"先走到方块旁边再推": "Stand beside a block to push it",
	"暂时走不到这里": "No reachable path to that tile",
	"请从实墙中间向外推": "Push out from the middle of a solid wall",
	"墙外没有落脚点": "No ground outside that wall",
	"有方块挡住了小院": "A block is blocking the courtyard",
	"小院无法爬上高台": "The courtyard cannot climb a ledge",
	"这座小院不能从内部推动": "Push this courtyard from outside",
	"先进入小院，再推墙": "Enter the courtyard to drive the wall",
	"站在实墙中间，向外推": "Stand in the middle of a solid wall and push out",
	"先清空传送门出口": "Clear the portal exit first",
	"请换个方向": "Try another direction",
	"把方块对准金门": "Line up the block with the golden gate",
	"前方没有空格，换个方向": "No open space ahead",
	"门外没有空格": "The tile outside the gate is blocked",
	"从金色开口离开": "Exit through a golden opening",
	"到边缘了，换个方向": "Edge of the island",
	"前面有墙，换个方向推": "A wall is in the way",
	"前面没有路": "No path ahead",
	"站到和方块一样高的地方再推": "Stand level with the block to push",
	"每次只能跨一层台阶": "Climb or descend one step at a time",
	"方块只能顺着台阶往下推": "Blocks can only be pushed level or downhill"
}


func _ready() -> void:
	_load_game_data()
	load_save()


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


func load_save() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var txt: String = FileAccess.get_file_as_string(SAVE_PATH)
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Dictionary:
		for k in prefs.keys():
			if (parsed as Dictionary).has(k):
				prefs[k] = (parsed as Dictionary)[k]
		prefs["level"] = clampi(int(prefs["level"]), 0, maxi(0, levels.size() - 1))


func save_progress() -> void:
	var f: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(prefs, "  "))
		f.close()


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


func optimal_steps(idx: int) -> int:
	var lv: Dictionary = get_level(idx)
	return String(lv.get("solution", "")).length()


func par_thresholds(idx: int) -> Vector2i:
	var opt: int = optimal_steps(idx)
	var margin: int = maxi(STAR_MINIMUM, int(round(float(opt) * STAR_FRACTION)))
	return Vector2i(opt + margin, opt + STAR_SECOND * margin)


func rate_run(steps: int, idx: int) -> int:
	var th: Vector2i = par_thresholds(idx)
	if steps <= th.x:
		return 3
	if steps <= th.y:
		return 2
	return 1


func is_cleared(idx: int) -> bool:
	var rec: Dictionary = prefs["record"]
	return bool(rec.get(str(idx), false))


func best_steps(idx: int) -> int:
	var bests: Dictionary = prefs["bests"]
	return int(bests.get(str(idx), 0))


func stars_at(idx: int) -> int:
	var best: int = best_steps(idx)
	if best <= 0:
		return 0
	return rate_run(best, idx)


func total_stars() -> int:
	var s: int = 0
	for i in range(levels.size()):
		s += stars_at(i)
	return s


func island_cleared_count(island_idx: int) -> int:
	var count: int = 0
	var start_idx: int = island_idx * 8
	var end_idx: int = mini(levels.size(), start_idx + 8)
	for i in range(start_idx, end_idx):
		if is_cleared(i):
			count += 1
	return count


func island_stars(island_idx: int) -> int:
	var count: int = 0
	var start_idx: int = island_idx * 8
	var end_idx: int = mini(levels.size(), start_idx + 8)
	for i in range(start_idx, end_idx):
		count += stars_at(i)
	return count


func record_win(idx: int, steps: int) -> Dictionary:
	var key: String = str(idx)
	var rec: Dictionary = prefs["record"]
	var bests: Dictionary = prefs["bests"]
	var prev_cleared: bool = bool(rec.get(key, false))
	var prev_best: int = int(bests.get(key, 0))
	var island_idx: int = int(idx / 8)
	var homecoming: bool = (not prev_cleared) and (island_cleared_count(island_idx) == 7)
	rec[key] = true
	var improved: bool = prev_best > 0 and steps < prev_best
	if prev_best <= 0 or steps < prev_best:
		bests[key] = steps
	prefs["level"] = mini(idx + 1, levels.size() - 1)
	save_progress()
	return {
		"stars": rate_run(steps, idx),
		"best": int(bests[key]),
		"improved": improved,
		"homecoming": homecoming
	}


func get_optimal_hint(g: Dictionary, idx: int) -> String:
	if idx < 0 or idx >= routes_raw.size():
		return ""
	return PuzzleEngine.advice_from_routes(g, routes_raw[idx], _route_caches[idx])


func notify_settings_changed() -> void:
	save_progress()
	settings_changed.emit()
