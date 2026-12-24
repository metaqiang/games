class_name BossWarden
extends CharacterBody3D

const MODEL_PATH := "res://assets/models/boss_warden.glb"
const GRAVITY: float = 24.0

var _ward: MeshInstance3D
var shielded: bool = true
var max_hp: int = 18
var hp: int = 18
var move_speed: float = 2.75
var slam_interval: float = 3.6
var slam_telegraph: float = 0.78
var slam_radius: float = 6.6
var slam_damage: int = 2
var volley_count: int = 3
var fireball_speed: float = 8.8

var _action_timer: float = 2.0
var _use_slam_next: bool = true
var _slam_windup: float = 0.0
var _shockwave_timer: float = 0.0
var _shockwave_radius_cur: float = 0.0
var _shockwave_hit_done: bool = false
var _flash_timer: float = 0.0
var _knockback_vel: Vector3 = Vector3.ZERO
var _is_dead: bool = false
var _hop_phase: float = 0.0

var _visual_root: Node3D
var _body_meshes: Array[MeshInstance3D] = []
var _orig_mats: Array[Material] = []
var _flash_mat: StandardMaterial3D
var _telegraph_ring: MeshInstance3D
var _shockwave_ring: MeshInstance3D


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1
	add_to_group("enemies")
	add_to_group("boss")
	var bcfg: Dictionary = BalanceDB.get_boss_cfg()
	max_hp = int(bcfg.get("hp", 18))
	hp = max_hp
	move_speed = float(bcfg.get("move_speed", 2.75))
	slam_interval = float(bcfg.get("slam_interval", 3.6))
	slam_telegraph = float(bcfg.get("slam_telegraph", 0.78))
	slam_radius = float(bcfg.get("slam_radius", 6.6))
	slam_damage = int(bcfg.get("slam_damage", 2))
	volley_count = int(bcfg.get("volley_count", 3))
	fireball_speed = float(bcfg.get("fireball_speed", 8.8))

	_build_collision()
	_build_visuals()
	_build_shockwave_rings()
	_ward = TimeArt.ring(self, 4.1, TimeArt.IRIS, false)
	_ward.position.y = 0.57
	GameState.register_boss_spawn(max_hp)


func _build_collision() -> void:
	var shape := CylinderShape3D.new()
	shape.radius = 0.92
	shape.height = 1.95
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0.0, 0.98, 0.0)
	add_child(col)


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_flash_mat = StandardMaterial3D.new()
	_flash_mat.albedo_color = Color(1.0, 0.95, 0.85)
	_flash_mat.emission_enabled = true
	_flash_mat.emission = Color(1.0, 0.75, 0.45)
	_flash_mat.emission_energy_multiplier = 2.2

	if ResourceLoader.exists(MODEL_PATH):
		var res: Resource = load(MODEL_PATH)
		if res is PackedScene:
			var inst: Node = (res as PackedScene).instantiate()
			_visual_root.add_child(inst)
			_collect_meshes(inst)
			return

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.22, 0.14, 0.24)
	mat.emission_enabled = true
	mat.emission = Color(0.95, 0.28, 0.12)
	mat.emission_energy_multiplier = 0.6
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.7, 1.9, 1.7)
	mi.mesh = bm
	mi.material_override = mat
	mi.position = Vector3(0.0, 0.95, 0.0)
	_visual_root.add_child(mi)
	_collect_meshes(_visual_root)


func _build_shockwave_rings() -> void:
	# Warning ring before jumpable shockwave slam
	var tm := TorusMesh.new()
	tm.inner_radius = 0.82
	tm.outer_radius = 1.0
	tm.rings = 18
	tm.ring_segments = 8
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color(1.0, 0.62, 0.12, 0.78)
	tmat.emission_enabled = true
	tmat.emission = Color(1.0, 0.45, 0.08)
	tmat.emission_energy_multiplier = 2.6
	tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_telegraph_ring = MeshInstance3D.new()
	_telegraph_ring.mesh = tm
	_telegraph_ring.material_override = tmat
	_telegraph_ring.position = Vector3(0.0, 0.10, 0.0)
	_telegraph_ring.visible = false
	add_child(_telegraph_ring)

	# Expanding jumpable shockwave ring
	var sm := TorusMesh.new()
	sm.inner_radius = 0.84
	sm.outer_radius = 1.04
	sm.rings = 20
	sm.ring_segments = 8
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(1.0, 0.26, 0.14, 0.92)
	smat.emission_enabled = true
	smat.emission = Color(1.0, 0.35, 0.10)
	smat.emission_energy_multiplier = 3.8
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shockwave_ring = MeshInstance3D.new()
	_shockwave_ring.mesh = sm
	_shockwave_ring.material_override = smat
	_shockwave_ring.position = Vector3(0.0, 0.22, 0.0)
	_shockwave_ring.visible = false
	add_child(_shockwave_ring)


func _collect_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		_body_meshes.append(mi)
		_orig_mats.append(mi.material_override)
	for child in node.get_children():
		_collect_meshes(child)


func _physics_process(delta: float) -> void:
	if _is_dead or GameState.hitstop_timer > 0.0 or GameState.phase != GameState.Phase.PLAYING:
		return

	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		if _flash_timer <= 0.0:
			_restore_materials()

	var player: Node3D = _find_player()
	var move_dir := Vector3.ZERO
	if player != null:
		var to_p: Vector3 = player.global_position - global_position
		var horiz := Vector3(to_p.x, 0.0, to_p.z)
		var dist: float = horiz.length()
		if dist < 1.32 and absf(to_p.y) < 1.6:
			if player.has_method("take_damage"):
				player.call("take_damage", 1, horiz.normalized())
		if dist > 0.1:
			var yaw: float = atan2(-horiz.x, -horiz.z)
			_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, yaw, clampf(6.0 * delta, 0.0, 1.0))

		if _slam_windup > 0.0:
			_slam_windup -= delta
			var prog: float = 1.0 - clampf(_slam_windup / slam_telegraph, 0.0, 1.0)
			_telegraph_ring.visible = true
			var r_scale: float = lerpf(1.2, slam_radius, prog)
			_telegraph_ring.scale = Vector3(r_scale, 0.4, r_scale)
			_visual_root.scale = Vector3(1.0 + prog * 0.22, 1.0 - prog * 0.25, 1.0 + prog * 0.22)
			if _slam_windup <= 0.0:
				_telegraph_ring.visible = false
				_visual_root.scale = Vector3.ONE
				_trigger_shockwave()
		else:
			if dist > 2.4:
				move_dir = horiz.normalized() * move_speed
			_action_timer -= delta
			if _action_timer <= 0.0:
				if _use_slam_next:
					_slam_windup = slam_telegraph
					_action_timer = slam_interval
				else:
					_fire_triple_volley(horiz.normalized() if dist > 0.1 else Vector3.BACK)
					_action_timer = slam_interval * 0.92
				_use_slam_next = not _use_slam_next

	# Expanding Jumpable Shockwave Wavefront!
	if _shockwave_timer > 0.0:
		_shockwave_timer -= delta
		var p_wave: float = 1.0 - (_shockwave_timer / 0.65)
		_shockwave_radius_cur = lerpf(1.2, slam_radius, p_wave)
		_shockwave_ring.visible = true
		_shockwave_ring.scale = Vector3(_shockwave_radius_cur, 0.55, _shockwave_radius_cur)
		if player != null and not _shockwave_hit_done:
			var pdiff: Vector3 = player.global_position - global_position
			var pdist: float = Vector2(pdiff.x, pdiff.z).length()
			# Jumpable! If player jumped above Y=0.58m they sail right over the wave!
			if absf(pdist - _shockwave_radius_cur) < 0.72 and pdiff.y < 0.58:
				_shockwave_hit_done = true
				if player.has_method("take_damage"):
					player.call("take_damage", slam_damage, Vector3(pdiff.x, 0.0, pdiff.z).normalized())
		if _shockwave_timer <= 0.0:
			_shockwave_ring.visible = false

	velocity.x = move_dir.x + _knockback_vel.x
	velocity.z = move_dir.z + _knockback_vel.z
	_knockback_vel = _knockback_vel.move_toward(Vector3.ZERO, 24.0 * delta)
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0
	move_and_slide()

	if _slam_windup <= 0.0:
		_hop_phase += delta * 4.4
		_visual_root.position.y = absf(sin(_hop_phase)) * 0.16


func _trigger_shockwave() -> void:
	_shockwave_timer = 0.65
	_shockwave_radius_cur = 1.2
	_shockwave_hit_done = false
	AudioBank.play_sfx("sfx_boss_slam", 0.04, 2.0)
	GameState.screen_shake_requested.emit(0.50)
	GameState.rumble(0.55, 0.85, 0.24)


func _fire_triple_volley(dir: Vector3) -> void:
	if get_parent() == null:
		return
	var base_ang: float = atan2(dir.x, dir.z)
	var spreads: Array[float] = [-0.34, 0.0, 0.34]
	for ang_off in spreads:
		var a: float = base_ang + ang_off
		var fdir := Vector3(sin(a), 0.0, cos(a))
		var fb := FireballProjectile.new()
		fb.setup(global_position + Vector3(0.0, 0.95, 0.0) + fdir * 1.1, fdir, fireball_speed, 1, self)
		get_parent().add_child(fb)


func break_seal() -> void:
	if not shielded:
		return
	shielded = false
	_ward.hide()
	GameState.screen_shake_requested.emit(0.57)
	GameState.banner_message.emit("shattered", [], Color.CYAN)
	AudioBank.play_sfx("sfx_shrine_unlock", 0.0)


func take_hit(damage: int, hit_dir: Vector3, is_crit: bool = false, is_spin: bool = false) -> void:
	if _is_dead or shielded:
		return
	hp = maxi(0, hp - damage)
	GameState.update_boss_hp(hp)
	_flash_timer = 0.10
	for mi in _body_meshes:
		mi.material_override = _flash_mat
	_knockback_vel = Vector3(hit_dir.x, 0.0, hit_dir.z).normalized() * 3.5

	var dmg_txt: String = Loc.t("fx_spin", [damage]) if is_spin else (Loc.t("fx_crit", [damage]) if is_crit else "-%d" % damage)
	var dmg_col: Color = Color(1.0, 0.90, 0.28) if (is_crit or is_spin) else Color(1.0, 0.96, 0.92)
	GameState.floating_text_requested.emit(global_position + Vector3(0.0, 2.15, 0.0), dmg_txt, dmg_col, true)

	if hp <= 0:
		_is_dead = true
		AudioBank.play_sfx("sfx_boss_slam", 0.0, 2.5)
		AudioBank.play_sfx("sfx_enemy_defeat", 0.0, 1.5)
		_spawn_boss_death_explosion()
		GameState.heal_player(1, global_position, true)
		GameState.register_boss_defeated(global_position)
		queue_free()
	else:
		AudioBank.play_sfx("sfx_hit_enemy", 0.06)


func _restore_materials() -> void:
	for i in range(_body_meshes.size()):
		if is_instance_valid(_body_meshes[i]):
			_body_meshes[i].material_override = _orig_mats[i]


func _spawn_boss_death_explosion() -> void:
	if get_parent() == null:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 32
	p.lifetime = 0.75
	p.explosiveness = 1.0
	p.direction = Vector3(0.0, 1.0, 0.0)
	p.spread = 90.0
	p.initial_velocity_min = 4.5
	p.initial_velocity_max = 9.5
	p.gravity = Vector3(0.0, -11.0, 0.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.28, 0.28, 0.28)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.56, 0.16)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.42, 0.12)
	mat.emission_energy_multiplier = 3.2
	bm.material = mat
	p.mesh = bm
	var pos: Vector3 = global_position + Vector3(0.0, 1.0, 0.0)
	get_parent().add_child(p)
	p.global_position = pos
	p.emitting = true
	var t: SceneTreeTimer = get_tree().create_timer(0.9)
	t.timeout.connect(p.queue_free)


func _find_player() -> Node3D:
	var players: Array[Node] = get_tree().get_nodes_in_group("player")
	if players.is_empty():
		return null
	return players[0] as Node3D
