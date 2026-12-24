extends Node

## Automated Roguelike Playtest Bot for Godot 4.8 --write-movie visual & gameplay verification.
## Showcases & verifies:
## 1. Pixel Title Screen in Default Chinese + Seed Input (`KEEP-2026`)
## 2. Floor 1 Real Combat (3-hit combo, spin finisher, crate smash, fireball parry/dodge, relic collection)
## 3. Between-Floor 3-Pick-1 Roguelike Blessing Draft Pixel Cards!
## 4. Floor 2 Moss Ruins (switches briefly to English + Gamepad HUD mode to verify both!)
## 5. Floor 3 Ember Citadel + Boss Warden (Pixel Boss HP Bar + shockwave + combat!)
## 6. Victory Rank Screen in Default Chinese with glowing Shrine Portal!

var _main: MainGame
var _tick: int = 0
var _jump_cd: int = 0
var _atk_cd: int = 0
var _dash_cd: int = 0
var _draft_wait_ticks: int = 0
var _used: int = 0
var _reported: bool = false


func _ready() -> void:
	GameState.auto_test_mode = true
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var pos: int = args.find("--test-seed")
	GameState.set_run_seed(args[pos + 1] if pos >= 0 and pos + 1 < args.size() else "KEEP-2026")
	seed(GameState.run_seed_int)
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	_main = main_scene.instantiate() as MainGame
	add_child(_main)
	print("[AUTO_PLAYTEST] Initialized Roguelike Showcase Seed=%s Lang=%s" % [GameState.run_seed_text, Loc.current_lang])


func _physics_process(_delta: float) -> void:
	_tick += 1
	if _main == null or not is_instance_valid(_main.arena) or not is_instance_valid(_main.arena.player):
		return

	var player: PlayerController = _main.arena.player
	player.external_input_enabled = true

	if _tick % 150 == 0 and GameState.phase == GameState.Phase.PLAYING:
		print("[TRACE] tick ",_tick," floor ",GameState.current_floor, " pos ", player.position, " aim ", _pick_goal(player.position), " got ", GameState.relics_collected, " boss ", GameState.boss_hp)
	# Hold Title Screen in Default Chinese for 26 ticks (~0.43s)
	if _tick == 26:
		var start := _main.hud.menus.find_child("BtnStart", true, false) as Button
		start.pressed.emit()
		print("[AUTO_PLAYTEST] Tick %d: Started Floor 1!" % _tick)
		return

	# Handle Blessing Draft Overlay (hold for 36 ticks so movie captures crisp 3-pick-1 pixel cards!)
	if GameState.phase == GameState.Phase.BLESSING_DRAFT:
		player.external_move = Vector2.ZERO
		_draft_wait_ticks += 1
		if _draft_wait_ticks == 14:
			_main.hud.move_draft_cursor(1) # Test gamepad/keyboard cursor highlight on card #2!
		elif _draft_wait_ticks >= 36:
			_draft_wait_ticks = 0
			_main.hud.confirm_draft_cursor()
			print("[AUTO_PLAYTEST] Tick %d: Picked Blessing -> Entering Floor %d" % [_tick, GameState.current_floor])
		return

	if GameState.phase == GameState.Phase.VICTORY:
		player.external_move = Vector2.ZERO
		if not _reported:
			_reported = true
			print("[TRACE] rewinds=", GameState.rewinds, " crossings=", GameState.crossings, " garden=", GameState.garden_count, " hits=", GameState.hits_taken)
			print("[AUTO_PLAYTEST] VICTORY STATE VERIFIED | Seed=%s Floor=%d/%d Score=%d Rank=%s Blessings=%s" % [
				GameState.run_seed_text, GameState.current_floor, GameState.total_floors,
				GameState.score, BalanceDB.compute_rank(GameState.score), str(GameState.active_blessings)
			])
		return

	if GameState.phase != GameState.Phase.PLAYING:
		player.external_move = Vector2.ZERO
		return

	# Switch briefly to English + Gamepad HUD indicator on Floor 2 so we visually verify BOTH!
	if GameState.current_floor == 2 and Loc.current_lang == "zh":
		Loc.set_language("en")
		GameState.set_using_gamepad(true)
		print("[AUTO_PLAYTEST] Tick %d: Floor 2 switched to EN + Gamepad HUD verification" % _tick)
	elif GameState.current_floor == 3 and Loc.current_lang == "en":
		Loc.set_language("zh")
		GameState.set_using_gamepad(false)
		print("[AUTO_PLAYTEST] Tick %d: Floor 3 restored to ZH default" % _tick)

	_jump_cd = maxi(0, _jump_cd - 1)
	_atk_cd = maxi(0, _atk_cd - 1)
	_dash_cd = maxi(0, _dash_cd - 1)

	var weave: TimeWeave = _main.arena.weave
	if weave.rewinding:
		player.external_move = Vector2.ZERO
		return
	if not weave.echoing:
		var guarded: bool = is_instance_valid(weave.guard) and weave.guard.shielded
		if not weave.marked.is_empty() and weave.marked.size() == weave.locks.size() and not weave.sealed:
			if not guarded or player.global_position.distance_to(weave.guard.global_position) < 2.65:
				player.external_move = Vector2.ZERO
				weave.request_rewind()
				if player.is_on_floor():
					print("[TRACE] Rewinding floor ", GameState.current_floor, " seals ", weave.marked.size())
				return
		if weave.near_end() != 0 and (weave.passes == 0 or guarded or weave.sealed):
			player.external_move = Vector2.ZERO
			_used += 1
			if _used > 6:
				weave.request_cross()
				_used = 0
				print("[TRACE] Crossed floor ", GameState.current_floor)
			return

	# 1. Auto-attack enemies, incoming fireballs (PARRY!), or adjacent crates
	var should_slash: bool = false
	for proj in get_tree().get_nodes_in_group("projectiles"):
		if is_instance_valid(proj) and proj is FireballProjectile and not (proj as FireballProjectile).is_deflected:
			var d_fb: Vector3 = (proj as Node3D).global_position - player.global_position
			if Vector2(d_fb.x, d_fb.z).length() < 2.6:
				player.facing_dir = Vector3(d_fb.x, 0.0, d_fb.z).normalized()
				should_slash = true
				break

	if not should_slash:
		for en in get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(en) and en is Node3D:
				var d_en: Vector3 = (en as Node3D).global_position - player.global_position
				var rng_chk: float = 3.1 if en.is_in_group("boss") else 2.5
				if Vector2(d_en.x, d_en.z).length() < rng_chk and absf(d_en.y) < 1.8:
					player.facing_dir = Vector3(d_en.x, 0.0, d_en.z).normalized()
					should_slash = true
					break

	if not should_slash:
		for cr in get_tree().get_nodes_in_group("breakables"):
			if is_instance_valid(cr) and cr is Node3D:
				var d_cr: Vector3 = (cr as Node3D).global_position - player.global_position
				if Vector2(d_cr.x, d_cr.z).length() < 2.2:
					player.facing_dir = Vector3(d_cr.x, 0.0, d_cr.z).normalized()
					should_slash = true
					break

	if should_slash and _atk_cd == 0:
		player.external_attack_pressed = true
		_atk_cd = 14

	# 2. Dynamic Goal Steering: Nearest Relic -> Floor 3 Boss -> Unlocked North Shrine!
	var goal_pos: Vector3 = _pick_goal(player.global_position)
	var diff: Vector3 = goal_pos - player.global_position
	var horiz := Vector2(diff.x, diff.z)

	if horiz.length() > 0.35:
		player.external_move = horiz.normalized()
		if diff.y > 0.25 and (not is_equal_approx(goal_pos.y, 0.85) or horiz.length() > 5.0) and player.is_on_floor() and _jump_cd == 0:
			player.external_jump_pressed = true
			_jump_cd = 18
		if horiz.length() > 3.6 and _dash_cd == 0:
			player.external_dash_pressed = true
			_dash_cd = 52
	else:
		player.external_move = Vector2.ZERO


func _pick_goal(p_pos: Vector3) -> Vector3:
	if GameState.current_floor == 3 and is_instance_valid(_main.arena.boss) and _main.arena.boss.shielded and not _main.arena.weave.marked.is_empty():
		return _main.arena.boss.global_position
	# Priority 1: Nearest uncollected Relic (routing via stepping stone if elevated!)
	var best_r: Node3D = null
	var best_d: float = 999.0
	for r in get_tree().get_nodes_in_group("relics"):
		if is_instance_valid(r) and r is RelicGem and not (r as RelicGem).imprinted:
			var rn := r as Node3D
			var d: float = Vector2(rn.global_position.x - p_pos.x, rn.global_position.z - p_pos.z).length()
			if (r as RelicGem).time_locked:
				d -= 100.0
			if d < best_d:
				best_d = d
				best_r = rn
	if best_r != null:
		var rp: Vector3 = best_r.global_position
		# Pass outside a pillar when approaching a back corner from the plaza.
		if rp.z < -6.0 and p_pos.z > -4.95 and p_pos.z < -3.85 and absf(p_pos.x - signf(rp.x) * 5.8) < 0.9:
			return Vector3(7.35 * signf(rp.x), 1.2 if GameState.route_id == "bridge" else 0.0, -3.96)
		# If relic is on elevated West/East platform and player is still on ground, steer via stepping stone!
		if rp.y > 1.3 and p_pos.y < 0.45:
			var step_x: float = -4.4 if rp.x < 0.0 else 4.4
			if absf(p_pos.x - step_x) > 1.2 or absf(p_pos.z - rp.z) > 1.5:
				return Vector3(step_x, 0.6, rp.z)
		return rp

	# Priority 2: Floor 3 Boss Warden
	if GameState.boss_active and is_instance_valid(_main.arena.boss):
		return _main.arena.boss.global_position

	# Priority 3: Unlocked North Shrine Portal (steer via stairs if on ground!)
	if p_pos.y < 0.8 and p_pos.z > -4.8:
		return Vector3(0.0, 0.7, -4.4)
	# Approach between the braziers instead of steering straight through a torch
	# when a knockback leaves the knight on a corner of the upper terrace.
	if absf(p_pos.x) > 2.45 and p_pos.z > -7.1:
		return Vector3(0.0, 1.5, -5.6)
	return Vector3(0.0, 1.5, -9.4)
