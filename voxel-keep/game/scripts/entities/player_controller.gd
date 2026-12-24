class_name PlayerController
extends CharacterBody3D

const MODEL_PATH := "res://assets/models/hero_knight.glb"

const GROUND_ACCEL: float = 48.0
const GROUND_DECEL: float = 40.0
const AIR_ACCEL: float = 24.0
const GRAVITY: float = 26.0
const FALL_GRAVITY_MULT: float = 1.38
const COYOTE_TIME: float = 0.13
const JUMP_BUFFER_TIME: float = 0.13
const ATTACK_ARC_DURATION: float = 0.15

var gate_target: Vector3 = Vector3.ZERO
var rewinding: bool = false
var facing_dir: Vector3 = Vector3(0.0, 0.0, -1.0)
var coyote_timer: float = 0.0
var jump_buffer_timer: float = 0.0
var jumps_used: int = 0

var dash_timer: float = 0.0
var dash_cooldown_timer: float = 0.0
var dash_crit_timer: float = 0.0
var dash_dir: Vector3 = Vector3(0.0, 0.0, -1.0)

var attack_cooldown_timer: float = 0.0
var attack_visual_timer: float = 0.0
var combo_step: int = 0
var combo_reset_timer: float = 0.0
var _active_slash_is_spin: bool = false
var _active_slash_reverse: bool = false

var invuln_timer: float = 0.0
var hurt_flash_timer: float = 0.0
var knockback_vel: Vector3 = Vector3.ZERO
var safe_spawn_pos: Vector3 = Vector3(0.0, 0.15, 8.2)
var walk_bob_phase: float = 0.0

# Optional AI/test overrides for automated playtesting
var external_input_enabled: bool = false
var external_move: Vector2 = Vector2.ZERO
var external_jump_pressed: bool = false
var external_dash_pressed: bool = false
var external_attack_pressed: bool = false

var _visual_root: Node3D
var _model_holder: Node3D
var _body_meshes: Array[MeshInstance3D] = []
var _orig_mats: Array[Material] = []
var _hurt_flash_mat: StandardMaterial3D
var _slash_pivot: Node3D
var _spin_ring: MeshInstance3D
var _shadow_disc: MeshInstance3D
var _shadow_ray: RayCast3D
var _compass_pivot: Node3D
var _compass_arrow: MeshInstance3D
var _compass_mat: StandardMaterial3D
var _dust_particles: CPUParticles3D


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	add_to_group("player")
	_build_collision()
	_build_visuals()
	_build_slash_visuals()
	_build_shadow_compass_and_fx()


func _build_collision() -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.36
	shape.height = 1.35
	var col := CollisionShape3D.new()
	col.name = "BodyCollider"
	col.shape = shape
	col.position = Vector3(0.0, 0.675, 0.0)
	add_child(col)


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_model_holder = Node3D.new()
	_model_holder.name = "ModelHolder"
	_visual_root.add_child(_model_holder)

	_hurt_flash_mat = StandardMaterial3D.new()
	_hurt_flash_mat.albedo_color = Color(1.0, 0.42, 0.42)
	_hurt_flash_mat.emission_enabled = true
	_hurt_flash_mat.emission = Color(1.0, 0.25, 0.28)
	_hurt_flash_mat.emission_energy_multiplier = 2.0

	if ResourceLoader.exists(MODEL_PATH):
		var scene_res: Resource = load(MODEL_PATH)
		if scene_res is PackedScene:
			var inst: Node = (scene_res as PackedScene).instantiate()
			_model_holder.add_child(inst)
			_collect_meshes(inst)
			return

	var mat_body := StandardMaterial3D.new()
	mat_body.albedo_color = Color(0.24, 0.56, 0.85)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.6, 1.4, 0.5)
	mi.mesh = bm
	mi.material_override = mat_body
	mi.position = Vector3(0.0, 0.7, 0.0)
	_model_holder.add_child(mi)
	_collect_meshes(_model_holder)


func _collect_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		_body_meshes.append(mi)
		_orig_mats.append(mi.material_override)
	for child in node.get_children():
		_collect_meshes(child)


func _build_slash_visuals() -> void:
	# Multi-segment curved 3D pixel crescent blade arc!
	_slash_pivot = Node3D.new()
	_slash_pivot.name = "SlashPivot"
	_slash_pivot.position = Vector3(0.0, 0.82, 0.0)
	_slash_pivot.visible = false
	_visual_root.add_child(_slash_pivot)

	var mat_gold := StandardMaterial3D.new()
	mat_gold.albedo_color = Color(1.0, 0.92, 0.45, 0.92)
	mat_gold.emission_enabled = true
	mat_gold.emission = Color(1.0, 0.72, 0.18)
	mat_gold.emission_energy_multiplier = 2.8
	mat_gold.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var mat_core := StandardMaterial3D.new()
	mat_core.albedo_color = Color(1.0, 1.0, 0.94, 0.95)
	mat_core.emission_enabled = true
	mat_core.emission = Color(0.85, 0.98, 1.0)
	mat_core.emission_energy_multiplier = 3.4
	mat_core.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# 7 stepped voxel arc segments forming a crisp curved crescent
	var angles: Array[float] = [-0.85, -0.58, -0.30, 0.0, 0.30, 0.58, 0.85]
	var widths: Array[float] = [0.22, 0.32, 0.42, 0.48, 0.42, 0.32, 0.22]
	var rad: float = 1.48
	for i in range(angles.size()):
		var a: float = angles[i]
		var seg := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.36, 0.09, widths[i])
		seg.mesh = bm
		seg.material_override = mat_core if (i >= 2 and i <= 4) else mat_gold
		seg.position = Vector3(sin(a) * rad, 0.0, -cos(a) * rad)
		seg.rotation.y = -a
		_slash_pivot.add_child(seg)

	# 3rd-hit 360-degree Ember Spin Finisher Vortex Ring!
	_spin_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 2.03
	tm.outer_radius = 2.42
	tm.rings = 18
	tm.ring_segments = 6
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(1.0, 0.78, 0.22, 0.72)
	smat.emission_enabled = true
	smat.emission = Color(1.0, 0.58, 0.14)
	smat.emission_energy_multiplier = 2.0
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spin_ring.mesh = tm
	_spin_ring.material_override = smat
	_spin_ring.position = Vector3(0.0, 0.78, 0.0)
	_spin_ring.scale = Vector3(1.0, 0.28, 1.0)
	_spin_ring.visible = false
	_visual_root.add_child(_spin_ring)


func _build_shadow_compass_and_fx() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = 0.42
	disc.bottom_radius = 0.42
	disc.height = 0.02
	disc.radial_segments = 10
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.05, 0.06, 0.12, 0.55)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_disc = MeshInstance3D.new()
	_shadow_disc.mesh = disc
	_shadow_disc.material_override = smat
	_shadow_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow_disc)

	_shadow_ray = RayCast3D.new()
	_shadow_ray.position = Vector3(0.0, 0.35, 0.0)
	_shadow_ray.target_position = Vector3(0.0, -10.0, 0.0)
	_shadow_ray.collision_mask = 1
	add_child(_shadow_ray)

	# Diegetic Ember Compass Chevron pointing to nearest Relic / Boss / Unlocked Shrine!
	_compass_pivot = Node3D.new()
	_compass_pivot.position = Vector3(0.0, 0.16, 0.0)
	add_child(_compass_pivot)

	_compass_mat = StandardMaterial3D.new()
	_compass_mat.albedo_color = Color(1.0, 0.84, 0.28)
	_compass_mat.emission_enabled = true
	_compass_mat.emission = Color(1.0, 0.72, 0.18)
	_compass_mat.emission_energy_multiplier = 2.4
	_compass_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_compass_arrow = MeshInstance3D.new()
	var am := PrismMesh.new()
	am.size = Vector3(0.28, 0.32, 0.08)
	_compass_arrow.mesh = am
	_compass_arrow.material_override = _compass_mat
	_compass_arrow.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_compass_arrow.position = Vector3(0.0, 0.0, -1.05)
	_compass_pivot.add_child(_compass_arrow)

	_dust_particles = CPUParticles3D.new()
	_dust_particles.emitting = false
	_dust_particles.one_shot = true
	_dust_particles.amount = 10
	_dust_particles.lifetime = 0.28
	_dust_particles.explosiveness = 0.9
	_dust_particles.direction = Vector3(0.0, 1.0, 0.0)
	_dust_particles.spread = 70.0
	_dust_particles.initial_velocity_min = 1.8
	_dust_particles.initial_velocity_max = 3.8
	_dust_particles.gravity = Vector3(0.0, -6.0, 0.0)
	var pmesh := BoxMesh.new()
	pmesh.size = Vector3(0.14, 0.14, 0.14)
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.92, 0.96, 1.0)
	pmat.emission_enabled = true
	pmat.emission = Color(0.55, 0.88, 1.0)
	pmat.emission_energy_multiplier = 1.4
	pmesh.material = pmat
	_dust_particles.mesh = pmesh
	_dust_particles.position = Vector3(0.0, 0.25, 0.0)
	add_child(_dust_particles)


func stop_motion() -> void:
	velocity = Vector3.ZERO
	knockback_vel = Vector3.ZERO
	dash_timer = 0.0
	dash_crit_timer = 0.0
	jump_buffer_timer = 0.0
	attack_visual_timer = 0.0
	_spin_ring.hide()
	_slash_pivot.hide()
	_compass_pivot.hide()
	_shadow_disc.hide()
	_model_holder.scale = Vector3.ONE
	_restore_materials()


func finish_warp(destination: Vector3, grace: float) -> void:
	stop_motion()
	global_position = destination
	reset_physics_interpolation()
	invuln_timer = maxf(invuln_timer, grace)
	_dust_particles.restart()
	_dust_particles.emitting = true


func _physics_process(delta: float) -> void:
	if rewinding or GameState.phase == GameState.Phase.PAUSED or GameState.hitstop_timer > 0.0:
		return
	if GameState.phase != GameState.Phase.PLAYING:
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
			move_and_slide()
		_update_shadow()
		_compass_pivot.visible = false
		return

	var st: Dictionary = GameState.player_stats
	var move_speed: float = float(st.get("move_speed", 7.1))
	var jump_vel: float = float(st.get("jump_velocity", 10.7))
	var max_jumps: int = int(st.get("max_jumps", 1))
	var dash_spd: float = float(st.get("dash_speed", 17.5))
	var dash_dur: float = float(st.get("dash_duration", 0.16))
	var dash_cd: float = float(st.get("dash_cooldown", 0.72))

	_tick_timers(delta, dash_cd)

	var move_vec: Vector2 = _read_move_input()
	var want_jump: bool = _read_jump_pressed()
	var want_dash: bool = _read_dash_pressed()
	var want_attack: bool = _read_attack_pressed()

	if want_jump:
		jump_buffer_timer = JUMP_BUFFER_TIME

	if is_on_floor():
		coyote_timer = COYOTE_TIME
		jumps_used = 0
		if global_position.y >= -0.2:
			safe_spawn_pos = global_position + Vector3(0.0, 0.2, 0.0)
	else:
		coyote_timer = maxf(0.0, coyote_timer - delta)

	var input_dir := Vector3(move_vec.x, 0.0, move_vec.y)
	if input_dir.length_squared() > 0.01:
		input_dir = input_dir.normalized()
		facing_dir = input_dir

	# Dash initiation (+ Volt Dash shockwave on finish!)
	if want_dash and dash_cooldown_timer <= 0.0 and dash_timer <= 0.0:
		dash_dir = input_dir if input_dir.length_squared() > 0.01 else facing_dir
		dash_timer = dash_dur
		dash_cooldown_timer = dash_cd
		dash_crit_timer = dash_dur + float(BalanceDB.get_player_base().get("dash_crit_window", 0.24))
		velocity.y = maxf(velocity.y, 0.0)
		_dust_particles.restart()
		_dust_particles.emitting = true
		AudioBank.play_sfx("sfx_dash", 0.08)

	# 3-Hit Sword Combo + Fireball Parry!
	if want_attack and attack_cooldown_timer <= 0.0:
		_perform_attack()

	# Horizontal movement
	if dash_timer > 0.0:
		velocity.x = dash_dir.x * dash_spd
		velocity.z = dash_dir.z * dash_spd
	else:
		var target_vx: float = input_dir.x * move_speed + knockback_vel.x
		var target_vz: float = input_dir.z * move_speed + knockback_vel.z
		var accel: float = GROUND_ACCEL if is_on_floor() else AIR_ACCEL
		if input_dir.length_squared() < 0.01 and is_on_floor():
			accel = GROUND_DECEL
		velocity.x = move_toward(velocity.x, target_vx, accel * delta)
		velocity.z = move_toward(velocity.z, target_vz, accel * delta)

	knockback_vel = knockback_vel.move_toward(Vector3.ZERO, 24.0 * delta)

	# Jump (with Coyote Time, Jump Buffer, and Double Jump from Skybound Boots!)
	if jump_buffer_timer > 0.0:
		if coyote_timer > 0.0:
			velocity.y = jump_vel
			coyote_timer = 0.0
			jump_buffer_timer = 0.0
			jumps_used = 1
			_dust_particles.restart()
			_dust_particles.emitting = true
			AudioBank.play_sfx("sfx_jump", 0.06)
		elif jumps_used < max_jumps:
			velocity.y = jump_vel * 0.94
			jump_buffer_timer = 0.0
			jumps_used += 1
			_dust_particles.restart()
			_dust_particles.emitting = true
			AudioBank.play_sfx("sfx_jump", 0.14)

	# Gravity
	if not is_on_floor():
		var g: float = GRAVITY * (FALL_GRAVITY_MULT if velocity.y < 0.0 else 1.0)
		velocity.y -= g * delta

	move_and_slide()

	if global_position.y < -5.0:
		global_position = safe_spawn_pos
		velocity = Vector3.ZERO
		take_damage(1, Vector3.ZERO)

	_update_visual_animation(delta)
	_update_shadow()
	_update_compass()


func _tick_timers(delta: float, dash_cd: float) -> void:
	jump_buffer_timer = maxf(0.0, jump_buffer_timer - delta)
	dash_crit_timer = maxf(0.0, dash_crit_timer - delta)

	if dash_timer > 0.0:
		dash_timer = maxf(0.0, dash_timer - delta)
		if dash_timer <= 0.0:
			_trigger_volt_dash_if_equipped()

	if dash_cooldown_timer > 0.0:
		dash_cooldown_timer = maxf(0.0, dash_cooldown_timer - delta)
		GameState.dash_cooldown_changed.emit(clampf(1.0 - (dash_cooldown_timer / maxf(0.1, dash_cd)), 0.0, 1.0))
	else:
		GameState.dash_cooldown_changed.emit(1.0)

	attack_cooldown_timer = maxf(0.0, attack_cooldown_timer - delta)
	if combo_reset_timer > 0.0:
		combo_reset_timer = maxf(0.0, combo_reset_timer - delta)
		if combo_reset_timer <= 0.0:
			combo_step = 0

	if attack_visual_timer > 0.0:
		attack_visual_timer = maxf(0.0, attack_visual_timer - delta)
		var t: float = 1.0 - (attack_visual_timer / ATTACK_ARC_DURATION)
		if _active_slash_is_spin:
			_slash_pivot.visible = false
			_spin_ring.visible = true
			var sr: float = lerpf(0.75, 1.18, t)
			_spin_ring.scale = Vector3(sr, 0.28, sr)
			_spin_ring.rotation.y = t * TAU
		else:
			_spin_ring.visible = false
			_slash_pivot.visible = true
			_slash_pivot.rotation.y = lerpf(-0.95, 0.95, t) if _active_slash_reverse else lerpf(0.95, -0.95, t)
	else:
		_slash_pivot.visible = false
		_spin_ring.visible = false

	# Reviewer Fix: NEVER hide hero mesh on hurt invuln! Use crisp red/white material flash instead!
	if invuln_timer > 0.0:
		invuln_timer = maxf(0.0, invuln_timer - delta)
	if hurt_flash_timer > 0.0:
		hurt_flash_timer = maxf(0.0, hurt_flash_timer - delta)
		if hurt_flash_timer <= 0.0:
			_restore_materials()
	_visual_root.visible = true


func _trigger_volt_dash_if_equipped() -> void:
	var st: Dictionary = GameState.player_stats
	var shock_dmg: int = int(st.get("dash_shock_dmg", 0))
	var shock_rad: float = float(st.get("dash_shock_radius", 0.0))
	if shock_dmg <= 0 or shock_rad <= 0.1:
		return
	var hit_any: bool = false
	for node in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(node) and node is Node3D:
			var en := node as Node3D
			var diff: Vector3 = en.global_position - global_position
			var h := Vector3(diff.x, 0.0, diff.z)
			if h.length() <= shock_rad and absf(diff.y) <= 1.8:
				if en.has_method("take_hit"):
					en.call("take_hit", shock_dmg, h.normalized() if h.length() > 0.01 else facing_dir, true, false)
					hit_any = true
	if hit_any:
		GameState.floating_text_requested.emit(global_position + Vector3(0.0, 1.2, 0.0), Loc.t("fx_volt"), Color(0.42, 0.94, 1.0), false)
		GameState.screen_shake_requested.emit(0.22)


func _perform_attack() -> void:
	var st: Dictionary = GameState.player_stats
	var pbase: Dictionary = BalanceDB.get_player_base()
	var base_dmg: int = int(st.get("sword_damage", 1))
	var is_spin: bool = (combo_step == 2)
	_active_slash_is_spin = is_spin
	_active_slash_reverse = (combo_step == 1)

	var atk_cd: float = float(st.get("attack_cooldown", 0.28))
	attack_cooldown_timer = atk_cd * (1.28 if is_spin else 1.0)
	attack_visual_timer = ATTACK_ARC_DURATION * (1.35 if is_spin else 1.0)
	combo_reset_timer = float(pbase.get("combo_window", 0.65))
	combo_step = (combo_step + 1) % 3

	var reach: float = float(st.get("spin_range", 2.95)) if is_spin else float(st.get("attack_range", 2.35))
	var mults: Array = pbase.get("combo_multipliers", [1.0, 1.0, 1.85]) as Array
	var m_val: float = float(mults[2] if is_spin else mults[0])
	var dmg: int = int(ceil(float(base_dmg) * m_val)) + (int(st.get("spin_bonus_dmg", 0)) if is_spin else 0)

	var is_crit: bool = false
	if dash_crit_timer > 0.0:
		dmg += int(pbase.get("dash_crit_bonus_dmg", 1))
		dash_crit_timer = 0.0
		is_crit = true
	elif GameState.combat_rng.randf() < float(st.get("crit_chance", 0.08)):
		dmg = int(round(float(dmg) * float(st.get("crit_multiplier", 2.0))))
		is_crit = true

	if is_spin:
		AudioBank.play_sfx("sfx_spin_slash", 0.05, 1.0)
	else:
		AudioBank.play_sfx("sfx_slash", 0.08)

	# 1. Fireball Sword-Deflect Parry check!
	var parried_any: bool = false
	var parry_dmg: int = int(st.get("parry_damage", 3))
	for proj in get_tree().get_nodes_in_group("projectiles"):
		if is_instance_valid(proj) and proj is FireballProjectile:
			var fb := proj as FireballProjectile
			if fb.is_deflected:
				continue
			var to_fb: Vector3 = fb.global_position - global_position
			var dist_fb: float = Vector2(to_fb.x, to_fb.z).length()
			if dist_fb <= reach + 0.55 and absf(to_fb.y) <= 1.8:
				fb.deflect(facing_dir, parry_dmg)
				parried_any = true
				GameState.register_parry(fb.global_position)
	if parried_any:
		AudioBank.play_sfx("sfx_parry", 0.03, 1.5)
		GameState.trigger_hitstop(0.065)
		GameState.screen_shake_requested.emit(0.32)

	# 2. Breakable Voxel Crates smash check!
	for cr in get_tree().get_nodes_in_group("breakables"):
		if is_instance_valid(cr) and cr is BreakableCrate:
			var crate := cr as BreakableCrate
			var to_c: Vector3 = crate.global_position - global_position
			var h_c := Vector3(to_c.x, 0.0, to_c.z)
			if h_c.length() <= reach + 0.2 and absf(to_c.y) <= 1.5:
				if is_spin or h_c.normalized().dot(facing_dir) >= -0.35 or h_c.length() <= 1.2:
					crate.smash()

	# 3. Enemies & Boss melee hit check!
	var hit_any: bool = false
	for node in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(node) or not (node is Node3D):
			continue
		var enemy_node := node as Node3D
		var to_enemy: Vector3 = enemy_node.global_position - global_position
		var horiz := Vector3(to_enemy.x, 0.0, to_enemy.z)
		var dist: float = horiz.length()
		var extra_r: float = 0.65 if enemy_node.is_in_group("boss") else 0.0
		if dist <= reach + extra_r and absf(to_enemy.y) <= 1.9:
			var dir_norm: Vector3 = horiz.normalized() if dist > 0.01 else facing_dir
			if is_spin or dir_norm.dot(facing_dir) >= -0.35 or dist <= 1.25:
				if enemy_node.has_method("take_hit"):
					enemy_node.call("take_hit", dmg, dir_norm, is_crit, is_spin)
					hit_any = true

	if hit_any:
		GameState.trigger_hitstop(0.065 if (is_spin or is_crit) else 0.038)
		GameState.screen_shake_requested.emit(0.34 if is_spin else 0.22)
		GameState.rumble(0.55 if is_spin else 0.28, 0.45 if is_spin else 0.14, 0.13 if is_spin else 0.08)


func take_damage(amount: int, from_dir: Vector3) -> void:
	if rewinding or invuln_timer > 0.0 or dash_timer > 0.0 or GameState.phase != GameState.Phase.PLAYING:
		return
	invuln_timer = float(GameState.player_stats.get("hurt_invuln", 1.0))
	hurt_flash_timer = 0.22
	for mi in _body_meshes:
		mi.material_override = _hurt_flash_mat
	if from_dir.length_squared() > 0.01:
		knockback_vel = Vector3(from_dir.x, 0.0, from_dir.z).normalized() * 8.5
		velocity.y = 4.2
	AudioBank.play_sfx("sfx_player_hurt", 0.05)
	GameState.damage_player(amount)


func _restore_materials() -> void:
	for i in range(_body_meshes.size()):
		if is_instance_valid(_body_meshes[i]):
			_body_meshes[i].material_override = _orig_mats[i]


func _update_visual_animation(delta: float) -> void:
	var target_yaw: float = atan2(-facing_dir.x, -facing_dir.z)
	_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, target_yaw, clampf(16.0 * delta, 0.0, 1.0))

	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and horiz_speed > 0.4:
		walk_bob_phase += delta * 14.0
		_model_holder.position.y = absf(sin(walk_bob_phase)) * 0.10
		_model_holder.rotation.z = sin(walk_bob_phase) * 0.07
	else:
		_model_holder.position.y = lerpf(_model_holder.position.y, 0.0, clampf(12.0 * delta, 0.0, 1.0))
		_model_holder.rotation.z = lerpf(_model_holder.rotation.z, 0.0, clampf(12.0 * delta, 0.0, 1.0))

	if dash_timer > 0.0:
		_model_holder.scale = Vector3(0.84, 0.88, 1.24)
	elif not is_on_floor():
		_model_holder.scale = Vector3(0.92, 1.12, 0.92)
	else:
		_model_holder.scale = _model_holder.scale.lerp(Vector3.ONE, clampf(14.0 * delta, 0.0, 1.0))


func _update_shadow() -> void:
	if _shadow_ray.is_colliding():
		var hit_y: float = _shadow_ray.get_collision_point().y
		var height_above: float = maxf(0.0, global_position.y - hit_y)
		_shadow_disc.visible = true
		_shadow_disc.global_position = Vector3(global_position.x, hit_y + 0.03, global_position.z)
		var s: float = clampf(1.0 - height_above * 0.14, 0.35, 1.0)
		_shadow_disc.scale = Vector3(s, 1.0, s)
	else:
		_shadow_disc.visible = false


func _update_compass() -> void:
	var target_pos := Vector3.ZERO
	var found: bool = false
	var target_col := Color(1.0, 0.82, 0.26)

	# 1. Point to nearest uncollected Relic
	var best_d: float = 999.0
	for r in get_tree().get_nodes_in_group("relics"):
		if is_instance_valid(r) and r is RelicGem and not (r as RelicGem).imprinted:
			if (r as RelicGem).time_locked:
				target_col = Color.CYAN if GameState.current_floor == 1 else Color.PLUM
				target_pos = (r as Node3D).global_position
				found = true
				break
			var pos: Vector3 = (r as Node3D).global_position
			var d: float = Vector2(pos.x - global_position.x, pos.z - global_position.z).length()
			if d < best_d:
				best_d = d
				target_pos = pos
				found = true

	# 2. If all relics collected but Boss alive, point crimson arrow to Boss!
	if not found and GameState.boss_active:
		var bosses: Array[Node] = get_tree().get_nodes_in_group("boss")
		if not bosses.is_empty() and is_instance_valid(bosses[0]):
			target_pos = (bosses[0] as Node3D).global_position
			target_col = Color(1.0, 0.32, 0.25)
			found = true

	# 3. If shrine unlocked, point bright teal arrow to Shrine Portal!
	if not found and GameState.is_shrine_open:
		var shrines: Array[Node] = get_tree().get_nodes_in_group("shrine")
		if not shrines.is_empty() and is_instance_valid(shrines[0]):
			target_pos = (shrines[0] as Node3D).global_position
			target_col = Color(0.32, 1.0, 0.88)
			found = true

	if gate_target != Vector3.ZERO:
		found = true
		target_pos = gate_target
		target_col = TimeArt.IRIS
	if found:
		var h := Vector3(target_pos.x - global_position.x, 0.0, target_pos.z - global_position.z)
		if h.length() > 1.5:
			_compass_pivot.visible = true
			_compass_pivot.rotation.y = atan2(-h.x, -h.z)
			_compass_mat.albedo_color = target_col
			_compass_mat.emission = target_col
			return
	_compass_pivot.visible = false


func _read_move_input() -> Vector2:
	if external_input_enabled:
		return external_move
	return Input.get_vector("move_left", "move_right", "move_up", "move_down")


func _read_jump_pressed() -> bool:
	if external_input_enabled:
		var v: bool = external_jump_pressed
		external_jump_pressed = false
		return v
	return Input.is_action_just_pressed("jump")


func _read_dash_pressed() -> bool:
	if external_input_enabled:
		var v: bool = external_dash_pressed
		external_dash_pressed = false
		return v
	return Input.is_action_just_pressed("dash")


func _read_attack_pressed() -> bool:
	if external_input_enabled:
		var v: bool = external_attack_pressed
		external_attack_pressed = false
		return v
	return Input.is_action_just_pressed("attack")
