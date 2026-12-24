extends Node

enum Phase {
	TITLE,
	PLAYING,
	BLESSING_DRAFT,
	PAUSED,
	VICTORY,
	GAME_OVER,
}

signal trace_changed(key: String)
signal lesson_changed(step: String)
signal phase_changed(new_phase: int)
signal score_changed(score: int)
signal relics_changed(collected: int, total: int)
signal hp_changed(hp: int, max_hp: int)
signal dash_cooldown_changed(ratio: float)
signal combo_changed(mult: int, timer_ratio: float)
signal floor_changed(floor_num: int, total_floors: int)
signal seed_changed(seed_text: String)
signal blessings_changed(active_list: Array[String])
signal draft_opened(choices: Array[String])
signal boss_hp_changed(active: bool, hp: int, max_hp: int)
signal shrine_unlocked()
signal banner_message(key: String, args: Array, color: Color)
signal floating_text_requested(world_pos: Vector3, text: String, color: Color, big: bool)
signal screen_shake_requested(amount: float)
signal input_device_changed(using_gamepad: bool)
signal restart_requested(new_random_seed: bool)
signal next_floor_requested()

var phase: int = Phase.TITLE
var run_seed_text: String = "KEEP-2026"
var run_seed_int: int = 20261224
var current_floor: int = 1
var total_floors: int = 3
var relics_required: int = 3

var score: int = 0
var best_score: int = 0
var relics_collected: int = 0
var slimes_defeated: int = 0
var parries_landed: int = 0
var crates_smashed: int = 0
var garden_count: int = 0
var rewinds: int = 0
var crossings: int = 0
var hits_taken: int = 0
var hp: int = 5
var max_hp: int = 5
var elapsed_time: float = 0.0
var is_shrine_open: bool = false
var boss_active: bool = false
var boss_defeated_on_floor: bool = false
var boss_hp: int = 0
var boss_max_hp: int = 18

var combo_mult: int = 1
var combo_timer: float = 0.0
var max_combo_reached: int = 1
var hitstop_timer: float = 0.0
var parry_heal_cd: float = 0.0

var offered_routes: Array[String] = []
var route_id: String = ""
var combat_rng := RandomNumberGenerator.new()
var active_blessings: Array[String] = []
var offered_blessings: Array[String] = []
var player_stats: Dictionary = {}

var using_gamepad: bool = false
var auto_test_mode: bool = false
var tutorial: bool = false
var demonstrating: bool = false
var lesson_ready: bool = false
var _demo_ending: bool = false


func _ready() -> void:
	total_floors = BalanceDB.get_total_floors()
	relics_required = BalanceDB.get_relics_per_floor()
	set_run_seed("KEEP-2026")
	player_stats = BalanceDB.compute_player_stats(active_blessings)


func set_run_seed(seed_str: String) -> void:
	var clean: String = seed_str.strip_edges().to_upper()
	if clean.is_empty():
		clean = "KEEP-2026"
	run_seed_text = clean
	run_seed_int = BalanceDB.hash_seed_string(clean)
	seed_changed.emit(run_seed_text)


func roll_random_seed() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var code: int = rng.randi_range(1000, 9999)
	var new_seed: String = "KEEP-%04d" % code
	set_run_seed(new_seed)
	return new_seed


func make_floor_rng(floor_num: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = (run_seed_int * 31337 + floor_num * 7919) & 0x7FFFFFFF
	return rng


func route_config() -> Dictionary:
	return (BalanceDB.data["routes"] as Dictionary).get(route_id, {}) as Dictionary


func layout_for(level: int) -> int:
	# Visit every layout once. Neither the menu nor combat consumes this stream.
	var rng: RandomNumberGenerator = make_floor_rng(1)
	var start: int = rng.randi() % 3
	var step: int = 1 + rng.randi() % 2
	return (start + step * (level - 1)) % 3


func make_draft_rng(floor_num: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = (run_seed_int * 65537 + floor_num * 104729) & 0x7FFFFFFF
	return rng


func set_using_gamepad(flag: bool) -> void:
	if using_gamepad != flag:
		using_gamepad = flag
		input_device_changed.emit(using_gamepad)


func rumble(weak: float, strong: float, duration: float) -> void:
	if auto_test_mode:
		return
	var pads: Array[int] = Input.get_connected_joypads()
	for device_id in pads:
		Input.start_joy_vibration(device_id, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), duration)


func reset_run(start_immediately: bool = false) -> void:
	# A lesson retry keeps the cards picked in earlier courtyards. No practice
	# stats, gear or random draws may leak into the next scored run.
	var retry_lesson: bool = tutorial and phase in [Phase.PLAYING, Phase.PAUSED]
	lesson_ready = false
	_demo_ending = false
	total_floors = BalanceDB.get_total_floors()
	relics_required = BalanceDB.get_relics_per_floor()
	if not retry_lesson:
		current_floor = 1
		route_id = ""
		active_blessings.clear()
	offered_routes.clear()
	combat_rng.seed = run_seed_int ^ 943627
	offered_blessings.clear()
	player_stats = BalanceDB.compute_player_stats(active_blessings)

	score = 0
	relics_collected = 0
	slimes_defeated = 0
	parries_landed = 0
	crates_smashed = 0
	garden_count = 0
	rewinds = 0
	crossings = 0
	hits_taken = 0
	max_hp = int(player_stats.get("max_hp", 5))
	hp = max_hp
	elapsed_time = 0.0
	is_shrine_open = false
	boss_active = false
	boss_defeated_on_floor = false
	boss_hp = 0
	combo_mult = 1
	combo_timer = 0.0
	max_combo_reached = 1
	hitstop_timer = 0.0
	parry_heal_cd = 0.0

	_emit_all_hud_signals()
	set_phase(Phase.PLAYING if start_immediately else Phase.TITLE)
	if start_immediately:
		_emit_floor_start_banner()


func prepare_next_floor() -> void:
	lesson_ready = false
	current_floor = mini(current_floor + 1, total_floors)
	relics_collected = 0
	is_shrine_open = false
	boss_active = false
	boss_defeated_on_floor = false
	boss_hp = 0
	var heal_amt: int = int(BalanceDB.get_player_base().get("floor_clear_heal", 1))
	heal_player(heal_amt, Vector3.ZERO, false)
	_emit_all_hud_signals()
	set_phase(Phase.PLAYING)
	_emit_floor_start_banner()


func _emit_all_hud_signals() -> void:
	score_changed.emit(score)
	relics_changed.emit(relics_collected, relics_required)
	hp_changed.emit(hp, max_hp)
	dash_cooldown_changed.emit(1.0)
	combo_changed.emit(combo_mult, 0.0)
	floor_changed.emit(current_floor, total_floors)
	seed_changed.emit(run_seed_text)
	blessings_changed.emit(active_blessings)
	boss_hp_changed.emit(boss_active, boss_hp, boss_max_hp)


func _emit_floor_start_banner() -> void:
	var fkey: String = "floor_%d_name" % clampi(current_floor, 1, 3)
	var fname: String = Loc.t(fkey)
	var fcfg: Dictionary = BalanceDB.get_floor_cfg(current_floor)
	if bool(fcfg.get("has_boss", false)):
		banner_message.emit("banner_boss_floor", [fname], Color(1.0, 0.55, 0.42))
	else:
		banner_message.emit("banner_floor_start", [fname, relics_required], Color(1.0, 0.85, 0.4))


func set_phase(new_phase: int) -> void:
	if new_phase == Phase.TITLE:
		tutorial = false
		demonstrating = false
	phase = new_phase
	phase_changed.emit(phase)


func start_game() -> void:
	if phase == Phase.TITLE:
		set_phase(Phase.PLAYING)
		_emit_floor_start_banner()


func toggle_pause() -> void:
	if phase == Phase.PLAYING:
		set_phase(Phase.PAUSED)
	elif phase == Phase.PAUSED:
		set_phase(Phase.PLAYING)


func add_score(base_points: int, apply_combo: bool = true, floor_reward: bool = true) -> int:
	var mult: int = combo_mult if apply_combo else 1
	var factor: float = float(route_config().get("score_mult", 1.0)) if floor_reward else 1.0
	var gained: int = roundi(base_points * mult * factor)
	score += gained
	if not tutorial and score > best_score:
		best_score = score
	score_changed.emit(score)
	return gained


func bump_combo() -> void:
	var max_c: int = int(BalanceDB.get_combat_cfg().get("combo_max_mult", 5))
	combo_mult = mini(combo_mult + 1, max_c)
	max_combo_reached = maxi(max_combo_reached, combo_mult)
	combo_timer = float(player_stats.get("combo_decay", 4.8))
	combo_changed.emit(combo_mult, 1.0)


func collect_relic(world_pos: Vector3 = Vector3.ZERO) -> void:
	if phase != Phase.PLAYING:
		return
	relics_collected = mini(relics_collected + 1, relics_required)
	bump_combo()
	var pts: int = add_score(int(BalanceDB.get_combat_cfg().get("score_relic", 250)), true)
	relics_changed.emit(relics_collected, relics_required)
	screen_shake_requested.emit(0.18)
	rumble(0.25, 0.1, 0.08)
	if world_pos != Vector3.ZERO:
		floating_text_requested.emit(world_pos + Vector3(0.0, 0.9, 0.0), Loc.t("fx_relic", [pts]), Color(1.0, 0.86, 0.30), true)
	_check_shrine_unlock()


func register_boss_spawn(max_boss_hp: int) -> void:
	boss_active = true
	boss_defeated_on_floor = false
	boss_max_hp = max_boss_hp
	boss_hp = max_boss_hp
	boss_hp_changed.emit(true, boss_hp, boss_max_hp)


func update_boss_hp(new_hp: int) -> void:
	boss_hp = maxi(0, new_hp)
	boss_hp_changed.emit(boss_active, boss_hp, boss_max_hp)


func register_boss_defeated(world_pos: Vector3) -> void:
	boss_active = false
	boss_defeated_on_floor = true
	boss_hp = 0
	boss_hp_changed.emit(false, 0, boss_max_hp)
	slimes_defeated += 1
	bump_combo()
	var reward: int = add_score(int(BalanceDB.get_combat_cfg().get("score_boss", 900)), true)
	screen_shake_requested.emit(0.65)
	rumble(0.8, 0.9, 0.32)
	banner_message.emit("banner_boss_defeated", [], Color(0.42, 1.0, 0.85))
	floating_text_requested.emit(world_pos + Vector3(0.0, 1.6, 0.0), "+%d BOSS!" % reward, Color(1.0, 0.90, 0.35), true)
	_check_shrine_unlock()


func _check_shrine_unlock() -> void:
	if is_shrine_open:
		return
	if tutorial and not lesson_ready:
		return
	var fcfg: Dictionary = BalanceDB.get_floor_cfg(current_floor)
	var needs_boss: bool = bool(fcfg.get("has_boss", false))
	if relics_collected >= relics_required:
		if needs_boss and not boss_defeated_on_floor:
			banner_message.emit("banner_shrine_need_boss", [], Color(1.0, 0.52, 0.38))
			return
		is_shrine_open = true
		shrine_unlocked.emit()
		banner_message.emit("banner_shrine_unlocked", [], Color(0.42, 1.0, 0.85))
	else:
		banner_message.emit("banner_relic_found", [relics_collected, relics_required], Color(1.0, 0.84, 0.34))


func register_enemy_defeat(is_mage: bool = false, world_pos: Vector3 = Vector3.ZERO) -> void:
	slimes_defeated += 1
	bump_combo()
	var base_pts: int = int(BalanceDB.get_combat_cfg().get("score_mage" if is_mage else "score_slime", 120))
	add_score(base_pts, true)
	var vamp_every: int = int(player_stats.get("vamp_every_kills", 0))
	if vamp_every > 0 and slimes_defeated % vamp_every == 0:
		heal_player(1, world_pos, true)


func register_parry(world_pos: Vector3) -> void:
	parries_landed += 1
	bump_combo()
	add_score(int(BalanceDB.get_combat_cfg().get("parry_score_bonus", 220)), true)
	floating_text_requested.emit(world_pos + Vector3(0.0, 1.1, 0.0), Loc.t("fx_parry"), Color(0.40, 0.98, 1.0), true)
	rumble(0.65, 0.55, 0.14)
	var p_heal: int = int(player_stats.get("parry_heal_hp", 0))
	if p_heal > 0 and parry_heal_cd <= 0.0:
		parry_heal_cd = float(player_stats.get("parry_heal_icd", 3.0))
		heal_player(p_heal, world_pos, true)


func register_crate_smashed(world_pos: Vector3, dropped_heart: bool) -> void:
	crates_smashed += 1
	bump_combo()
	if not dropped_heart:
		var pts: int = add_score(int(BalanceDB.get_combat_cfg().get("score_crate_coin", 150)), true)
		floating_text_requested.emit(world_pos + Vector3(0.0, 0.9, 0.0), Loc.t("fx_coin", [pts]), Color(1.0, 0.88, 0.32), false)


func heal_player(amount: int, world_pos: Vector3 = Vector3.ZERO, play_fx: bool = true) -> void:
	if amount <= 0:
		return
	var before: int = hp
	hp = mini(hp + amount, max_hp)
	hp_changed.emit(hp, max_hp)
	if hp > before and play_fx:
		AudioBank.play_sfx("sfx_heal", 0.03)
		if world_pos != Vector3.ZERO:
			floating_text_requested.emit(world_pos + Vector3(0.0, 1.2, 0.0), Loc.t("fx_heal", [hp - before]), Color(0.45, 1.0, 0.55), true)


func damage_player(amount: int) -> void:
	if phase != Phase.PLAYING:
		return
	hits_taken += 1
	hp = maxi(hp - amount, 1 if tutorial else 0)
	combo_mult = 1
	combo_timer = 0.0
	combo_changed.emit(combo_mult, 0.0)
	hp_changed.emit(hp, max_hp)
	screen_shake_requested.emit(0.46)
	rumble(0.7, 0.8, 0.20)
	if hp <= 0:
		set_phase(Phase.GAME_OVER)
		banner_message.emit("banner_gameover", [], Color(1.0, 0.42, 0.42))


func enter_unlocked_shrine() -> void:
	if phase != Phase.PLAYING or not is_shrine_open:
		return
	if demonstrating:
		end_demo()
		return
	add_score(int(BalanceDB.get_combat_cfg().get("score_floor_clear", 350)), false)
	if current_floor < total_floors:
		_open_blessing_draft()
	else:
		trigger_victory()


func roll_choices() -> void:
	var rng: RandomNumberGenerator = make_draft_rng(current_floor)
	offered_blessings.clear()
	offered_routes.clear()
	var remaining: Array = (BalanceDB.data["routes"] as Dictionary).keys()
	for group: Array in BalanceDB.data["draft_pools"] as Array:
		var options: Array = group.duplicate()
		for previous: String in active_blessings:
			options.erase(previous)
		offered_blessings.append(str(options[rng.randi_range(0, options.size() - 1)]))
		offered_routes.append(str(remaining.pop_at(rng.randi_range(0, remaining.size() - 1))))


func _open_blessing_draft() -> void:
	roll_choices()
	set_phase(Phase.BLESSING_DRAFT)
	draft_opened.emit(offered_blessings)


func choose_blessing(index: int) -> void:
	if phase != Phase.BLESSING_DRAFT:
		return
	if index < 0 or index >= offered_blessings.size():
		return
	route_id = offered_routes[index]
	var bid: String = offered_blessings[index]
	active_blessings.append(bid)
	player_stats = BalanceDB.compute_player_stats(active_blessings)
	var bcfg: Dictionary = BalanceDB.get_blessing(bid)
	max_hp = int(player_stats.get("max_hp", max_hp))
	var inst_heal: int = int(bcfg.get("instant_heal", 0))
	if inst_heal > 0:
		hp = mini(hp + inst_heal, max_hp)
	hp_changed.emit(hp, max_hp)
	blessings_changed.emit(active_blessings)
	AudioBank.play_sfx("sfx_card_pick", 0.02, 1.0)
	rumble(0.35, 0.35, 0.14)
	banner_message.emit("banner_blessing_picked", [Loc.t("bls_%s_name" % bid)], Color(1.0, 0.88, 0.35))
	next_floor_requested.emit()


func trigger_victory() -> void:
	if phase != Phase.PLAYING or not is_shrine_open:
		return
	var c: Dictionary = BalanceDB.get_combat_cfg()
	var par_s: float = float(c.get("score_time_par_seconds", 180.0))
	var per_s: float = float(c.get("score_time_bonus_per_sec", 8.0))
	var bonus: int = int(c.get("score_victory_base", 600)) + maxi(0, int((par_s - elapsed_time) * per_s))
	add_score(bonus, false, false)
	AudioBank.play_sfx("sfx_victory", 0.0, 1.0)
	set_phase(Phase.VICTORY)
	banner_message.emit("banner_victory", [bonus], Color(0.45, 1.0, 0.65))


func trigger_hitstop(duration: float) -> void:
	hitstop_timer = maxf(hitstop_timer, duration)


func begin_run(practice: bool) -> void:
	tutorial = practice
	request_restart()


func finish_lesson() -> void:
	if tutorial and not lesson_ready:
		lesson_ready = true
		_check_shrine_unlock()


func toggle_demo() -> void:
	if tutorial and phase == Phase.PLAYING:
		demonstrating = not demonstrating
		restart_requested.emit(false)


func end_demo(completed: bool = true) -> void:
	# The shrine may trigger during a physics query and report the same
	# overlap more than once. Rebuild only after the query has finished.
	if demonstrating and not _demo_ending:
		_demo_ending = true
		_return_to_practice.call_deferred(completed)


func _return_to_practice(completed: bool) -> void:
	if _demo_ending and demonstrating and phase == Phase.PLAYING:
		request_restart()
		banner_message.emit("your_turn" if completed else "retry_lesson", [], Color.CYAN)
	_demo_ending = false


func request_restart(with_new_seed: bool = false) -> void:
	demonstrating = false
	restart_requested.emit(with_new_seed)


func _process(delta: float) -> void:
	if parry_heal_cd > 0.0:
		parry_heal_cd = maxf(0.0, parry_heal_cd - delta)
	if hitstop_timer > 0.0:
		hitstop_timer = maxf(0.0, hitstop_timer - delta)
		return
	if phase == Phase.PLAYING:
		elapsed_time += delta
		if combo_timer > 0.0:
			combo_timer = maxf(0.0, combo_timer - delta)
			var decay: float = maxf(0.5, float(player_stats.get("combo_decay", 4.8)))
			combo_changed.emit(combo_mult, combo_timer / decay)
			if combo_timer <= 0.0 and combo_mult > 1:
				combo_mult = 1
				combo_changed.emit(1, 0.0)
