extends Node

## Single-Source-of-Truth Numerical Balance Loader
## Reads res://data/balance_config.json (shared identically with tools/balance/simulate_balance.py)

const CONFIG_PATH := "res://data/balance_config.json"

var data: Dictionary = {}
var _blessing_map: Dictionary = {}


func _ready() -> void:
	load_config()


func load_config() -> void:
	if not FileAccess.file_exists(CONFIG_PATH):
		push_error("BalanceDB: Missing %s" % CONFIG_PATH)
		return
	var f: FileAccess = FileAccess.open(CONFIG_PATH, FileAccess.READ)
	var txt: String = f.get_as_text()
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Dictionary:
		data = parsed as Dictionary
		_blessing_map.clear()
		var list: Array = data.get("blessings", []) as Array
		for item in list:
			if item is Dictionary:
				var d := item as Dictionary
				_blessing_map[str(d.get("id", ""))] = d
	else:
		push_error("BalanceDB: Failed to parse JSON from %s" % CONFIG_PATH)


func _ensure_loaded() -> void:
	if data.is_empty():
		load_config()


func get_total_floors() -> int:
	_ensure_loaded()
	var meta: Dictionary = data.get("meta", {}) as Dictionary
	return int(meta.get("total_floors", 3))


func get_relics_per_floor() -> int:
	_ensure_loaded()
	var meta: Dictionary = data.get("meta", {}) as Dictionary
	return int(meta.get("relics_per_floor", 3))


func get_floor_cfg(floor_num: int) -> Dictionary:
	_ensure_loaded()
	var floors: Array = data.get("floors", []) as Array
	for item in floors:
		if item is Dictionary and int((item as Dictionary).get("floor", 0)) == floor_num:
			return item as Dictionary
	if not floors.is_empty():
		return floors[clampi(floor_num - 1, 0, floors.size() - 1)] as Dictionary
	return {}


func get_player_base() -> Dictionary:
	return data.get("player", {}) as Dictionary


func get_combat_cfg() -> Dictionary:
	return data.get("combat_and_scoring", {}) as Dictionary


func get_boss_cfg() -> Dictionary:
	return data.get("boss_warden", {}) as Dictionary


func get_crate_cfg() -> Dictionary:
	return data.get("crates", {}) as Dictionary


func get_all_blessing_ids() -> Array[String]:
	_ensure_loaded()
	var out: Array[String] = []
	var list: Array = data.get("blessings", []) as Array
	for item in list:
		if item is Dictionary:
			out.append(str((item as Dictionary).get("id", "")))
	return out


func get_blessing(bid: String) -> Dictionary:
	return _blessing_map.get(bid, {}) as Dictionary


func compute_player_stats(active_blessings: Array[String]) -> Dictionary:
	var p: Dictionary = get_player_base()
	var c: Dictionary = get_combat_cfg()
	var st: Dictionary = {
		"max_hp": int(p.get("base_max_hp", 5)),
		"move_speed": float(p.get("base_move_speed", 7.1)),
		"jump_velocity": float(p.get("jump_velocity", 10.7)),
		"max_jumps": int(p.get("base_max_jumps", 1)),
		"sword_damage": int(p.get("base_sword_damage", 1)),
		"attack_cooldown": float(p.get("base_attack_cooldown", 0.28)),
		"attack_range": float(p.get("base_attack_range", 2.35)),
		"spin_range": float(p.get("spin_attack_range", 2.95)),
		"spin_bonus_dmg": 0,
		"dash_speed": float(p.get("dash_speed", 17.5)),
		"dash_duration": float(p.get("dash_duration", 0.16)),
		"dash_cooldown": float(p.get("base_dash_cooldown", 0.72)),
		"dash_shock_radius": 0.0,
		"dash_shock_dmg": 0,
		"parry_damage": int(c.get("parry_base_damage", 3)),
		"parry_heal_hp": 0,
		"parry_heal_icd": 3.0,
		"vamp_every_kills": 0,
		"crit_chance": float(p.get("base_crit_chance", 0.08)),
		"crit_multiplier": float(p.get("crit_multiplier", 2.0)),
		"hurt_invuln": float(p.get("base_hurt_invuln", 1.0)),
		"combo_decay": float(c.get("combo_decay_seconds", 4.8)),
	}
	for bid in active_blessings:
		var b: Dictionary = get_blessing(bid)
		if b.is_empty():
			continue
		st["sword_damage"] = int(st["sword_damage"]) + int(b.get("sword_damage_add", 0))
		st["attack_range"] = float(st["attack_range"]) * float(b.get("attack_range_mult", 1.0))
		st["attack_cooldown"] = float(st["attack_cooldown"]) * float(b.get("attack_cooldown_mult", 1.0))
		st["spin_range"] = float(st["spin_range"]) * float(b.get("spin_range_mult", 1.0))
		st["spin_bonus_dmg"] = int(st["spin_bonus_dmg"]) + int(b.get("spin_bonus_dmg", 0))
		st["dash_cooldown"] = float(st["dash_cooldown"]) * float(b.get("dash_cooldown_mult", 1.0))
		st["dash_shock_radius"] = maxf(float(st["dash_shock_radius"]), float(b.get("dash_shockwave_radius", 0.0)))
		st["dash_shock_dmg"] = int(st["dash_shock_dmg"]) + int(b.get("dash_shockwave_dmg", 0))
		st["parry_damage"] = int(round(float(st["parry_damage"]) * float(b.get("parry_dmg_mult", 1.0))))
		st["parry_heal_hp"] = int(st["parry_heal_hp"]) + int(b.get("parry_heal_hp", 0))
		if b.has("parry_heal_icd"):
			st["parry_heal_icd"] = float(b.get("parry_heal_icd", 3.0))
		st["max_hp"] = int(st["max_hp"]) + int(b.get("max_hp_add", 0))
		if int(b.get("heal_every_kills", 0)) > 0:
			st["vamp_every_kills"] = int(b.get("heal_every_kills", 4))
		st["move_speed"] = float(st["move_speed"]) * float(b.get("move_speed_mult", 1.0))
		st["max_jumps"] = int(st["max_jumps"]) + int(b.get("extra_jumps", 0))
		st["dash_speed"] = float(st["dash_speed"]) * float(b.get("dash_speed_mult", 1.0))
		st["crit_chance"] = minf(0.85, float(st["crit_chance"]) + float(b.get("crit_chance_add", 0.0)))
		st["combo_decay"] = float(st["combo_decay"]) * float(b.get("combo_decay_mult", 1.0))
		st["hurt_invuln"] = float(st["hurt_invuln"]) * float(b.get("hurt_invuln_mult", 1.0))
	return st


func compute_rank(final_score: int) -> String:
	var ranks: Dictionary = data.get("ranks", {}) as Dictionary
	if final_score >= int(ranks.get("S_min_score", 13500)):
		return "S"
	if final_score >= int(ranks.get("A_min_score", 9800)):
		return "A"
	if final_score >= int(ranks.get("B_min_score", 6800)):
		return "B"
	return "C"


static func hash_seed_string(seed_text: String) -> int:
	# Deterministic cross-platform FNV-1a 32-bit hash wrapped into positive 63-bit integer
	var clean: String = seed_text.strip_edges().to_upper()
	if clean.is_empty():
		clean = "KEEP-2026"
	var h: int = 2166136261
	var bytes: PackedByteArray = clean.to_utf8_buffer()
	for b in bytes:
		h = (h ^ int(b)) * 16777619
		h = h & 0x7FFFFFFF
	return h if h > 0 else 20261224
