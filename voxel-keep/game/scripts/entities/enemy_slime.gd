class_name EnemySlime
extends CharacterBody3D

const MODEL_PATH := "res://assets/models/enemy_slime.glb"

const GRAVITY: float = 24.0
const PATROL_SPEED: float = 2.0
const AGGRO_RADIUS: float = 6.5
const CONTACT_RADIUS: float = 0.96

var max_hp: int = 2
var hp: int = 2
var chase_speed: float = 3.5
var home_pos: Vector3 = Vector3.ZERO
var patrol_offset: Vector3 = Vector3(2.8, 0.0, 0.0)
var patrol_dir: float = 1.0
var hop_phase: float = 0.0
var flash_timer: float = 0.0
var lunge_telegraph_timer: float = 0.0
var lunge_cooldown: float = 1.5
var lunge_vel: Vector3 = Vector3.ZERO
var knockback_vel: Vector3 = Vector3.ZERO
var is_dead: bool = false

var _visual_root: Node3D
var _body_meshes: Array[MeshInstance3D] = []
var _flash_mat: StandardMaterial3D
var _telegraph_mat: StandardMaterial3D
var _orig_mats: Array[Material] = []
var _shadow_disc: MeshInstance3D
var _hp_bar_root: Node3D
var _hp_fill_mesh: MeshInstance3D


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1
	add_to_group("enemies")
	var fcfg: Dictionary = BalanceDB.get_floor_cfg(GameState.current_floor)
	max_hp = int(fcfg.get("slime_hp", 2))
	hp = max_hp
	chase_speed = float(fcfg.get("slime_speed", 3.5))
	home_pos = global_position
	hop_phase = GameState.combat_rng.randf_range(0.0, TAU)
	_build_collision()
	_build_visuals()
	_build_shadow_and_hp_bar()


func _build_collision() -> void:
	var shape := SphereShape3D.new()
	shape.radius = 0.44
	var col := CollisionShape3D.new()
	col.name = "SlimeCollider"
	col.shape = shape
	col.position = Vector3(0.0, 0.44, 0.0)
	add_child(col)


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_flash_mat = StandardMaterial3D.new()
	_flash_mat.albedo_color = Color(1.0, 0.96, 0.92)
	_flash_mat.emission_enabled = true
	_flash_mat.emission = Color(1.0, 0.85, 0.72)
	_flash_mat.emission_energy_multiplier = 2.0

	_telegraph_mat = StandardMaterial3D.new()
	_telegraph_mat.albedo_color = Color(1.0, 0.52, 0.16)
	_telegraph_mat.emission_enabled = true
	_telegraph_mat.emission = Color(1.0, 0.36, 0.10)
	_telegraph_mat.emission_energy_multiplier = 1.6

	if ResourceLoader.exists(MODEL_PATH):
		var scene_res: Resource = load(MODEL_PATH)
		if scene_res is PackedScene:
			var inst: Node = (scene_res as PackedScene).instantiate()
			_visual_root.add_child(inst)
			_collect_meshes(inst)
			return

	var mat_outer := StandardMaterial3D.new()
	mat_outer.albedo_color = Color(0.88, 0.22, 0.45)
	mat_outer.roughness = 0.72
	_add_box(_visual_root, Vector3(0.84, 0.64, 0.84), Vector3(0.0, 0.32, 0.0), mat_outer)
	_collect_meshes(_visual_root)


func _build_shadow_and_hp_bar() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = 0.46
	disc.bottom_radius = 0.46
	disc.height = 0.02
	disc.radial_segments = 10
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.08, 0.04, 0.12, 0.52)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_disc = MeshInstance3D.new()
	_shadow_disc.mesh = disc
	_shadow_disc.material_override = smat
	_shadow_disc.position = Vector3(0.0, 0.02, 0.0)
	_shadow_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow_disc)

	# Crisp floating 3D pixel HP bar (visible once damaged)
	_hp_bar_root = Node3D.new()
	_hp_bar_root.position = Vector3(0.0, 1.18, 0.0)
	_hp_bar_root.visible = false
	add_child(_hp_bar_root)

	var bg := MeshInstance3D.new()
	var bgm := BoxMesh.new()
	bgm.size = Vector3(0.88, 0.11, 0.06)
	var bg_mat := StandardMaterial3D.new()
	bg_mat.albedo_color = Color(0.06, 0.07, 0.12)
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg.mesh = bgm
	bg.material_override = bg_mat
	_hp_bar_root.add_child(bg)

	_hp_fill_mesh = MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(0.80, 0.07, 0.08)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(1.0, 0.28, 0.38)
	fmat.emission_enabled = true
	fmat.emission = Color(1.0, 0.22, 0.34)
	fmat.emission_energy_multiplier = 1.4
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hp_fill_mesh.mesh = fm
	_hp_fill_mesh.material_override = fmat
	_hp_bar_root.add_child(_hp_fill_mesh)


func _collect_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		_body_meshes.append(mi)
		_orig_mats.append(mi.material_override)
	for child in node.get_children():
		_collect_meshes(child)


func _physics_process(delta: float) -> void:
	if is_dead or GameState.hitstop_timer > 0.0 or GameState.phase != GameState.Phase.PLAYING:
		return

	if flash_timer > 0.0:
		flash_timer = maxf(0.0, flash_timer - delta)
		if flash_timer <= 0.0:
			_restore_materials()

	lunge_cooldown = maxf(0.0, lunge_cooldown - delta)
	var player: Node3D = _find_player()
	var move_dir := Vector3.ZERO
	var speed: float = PATROL_SPEED

	if player != null:
		var to_player: Vector3 = player.global_position - global_position
		var horiz := Vector3(to_player.x, 0.0, to_player.z)
		var dist: float = horiz.length()
		if dist < CONTACT_RADIUS and absf(to_player.y) < 1.1:
			if player.has_method("take_damage"):
				player.call("take_damage", 1, horiz.normalized())

		if lunge_telegraph_timer > 0.0:
			lunge_telegraph_timer -= delta
			move_dir = Vector3.ZERO
			_visual_root.scale = Vector3(1.25, 0.68, 1.25)
			if lunge_telegraph_timer <= 0.0:
				_restore_materials()
				var pdir: Vector3 = horiz.normalized() if dist > 0.01 else Vector3.FORWARD
				lunge_vel = pdir * (chase_speed * 2.4)
				velocity.y = 4.0
				lunge_cooldown = 2.6
		elif dist < 3.6 and dist > 1.2 and absf(to_player.y) < 1.5 and lunge_cooldown <= 0.0 and is_on_floor():
			# Fair 0.35s lunge telegraph!
			lunge_telegraph_timer = 0.35
			if flash_timer <= 0.0:
				for mi in _body_meshes:
					mi.material_override = _telegraph_mat
		elif dist < AGGRO_RADIUS and absf(to_player.y) < 2.2:
			move_dir = horiz.normalized()
			speed = chase_speed
		else:
			move_dir = _patrol_direction()
	else:
		move_dir = _patrol_direction()

	velocity.x = move_dir.x * speed + lunge_vel.x + knockback_vel.x
	velocity.z = move_dir.z * speed + lunge_vel.z + knockback_vel.z
	lunge_vel = lunge_vel.move_toward(Vector3.ZERO, 16.0 * delta)
	knockback_vel = knockback_vel.move_toward(Vector3.ZERO, 20.0 * delta)

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	move_and_slide()

	if lunge_telegraph_timer <= 0.0:
		hop_phase += delta * (7.5 if speed > PATROL_SPEED else 5.2)
		var bounce: float = absf(sin(hop_phase))
		_visual_root.position.y = bounce * 0.22
		var squash: float = lerpf(1.10, 0.90, bounce)
		var stretch: float = lerpf(0.88, 1.12, bounce)
		_visual_root.scale = Vector3(squash, stretch, squash)
	if move_dir.length_squared() > 0.01:
		var yaw: float = atan2(-move_dir.x, -move_dir.z)
		_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, yaw, clampf(10.0 * delta, 0.0, 1.0))


func _patrol_direction() -> Vector3:
	var target: Vector3 = home_pos + patrol_offset * patrol_dir
	var to_target := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	if to_target.length() < 0.45:
		patrol_dir = -patrol_dir
		target = home_pos + patrol_offset * patrol_dir
		to_target = Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	return to_target.normalized() if to_target.length_squared() > 0.001 else Vector3.ZERO


func take_hit(damage: int, hit_dir: Vector3, is_crit: bool = false, is_spin: bool = false) -> void:
	if is_dead:
		return
	hp -= damage
	lunge_telegraph_timer = 0.0
	flash_timer = 0.11
	for mi in _body_meshes:
		mi.material_override = _flash_mat
	knockback_vel = Vector3(hit_dir.x, 0.0, hit_dir.z).normalized() * (13.5 if is_spin else 10.0)
	velocity.y = 4.6

	var dmg_txt: String = Loc.t("fx_spin", [damage]) if is_spin else (Loc.t("fx_crit", [damage]) if is_crit else "-%d" % damage)
	var dmg_col: Color = Color(1.0, 0.88, 0.25) if (is_crit or is_spin) else Color(1.0, 0.96, 0.92)
	GameState.floating_text_requested.emit(global_position + Vector3(0.0, 1.05, 0.0), dmg_txt, dmg_col, is_crit or is_spin)

	_update_hp_bar()
	if hp <= 0:
		is_dead = true
		AudioBank.play_sfx("sfx_enemy_defeat", 0.08)
		GameState.register_enemy_defeat(false, global_position)
		_spawn_death_burst()
		queue_free()
	else:
		AudioBank.play_sfx("sfx_hit_enemy", 0.08)


func _update_hp_bar() -> void:
	if hp < max_hp and hp > 0:
		_hp_bar_root.visible = true
		var ratio: float = clampf(float(hp) / float(maxi(1, max_hp)), 0.0, 1.0)
		_hp_fill_mesh.scale.x = ratio
		_hp_fill_mesh.position.x = -0.40 * (1.0 - ratio)


func _restore_materials() -> void:
	for i in range(_body_meshes.size()):
		if is_instance_valid(_body_meshes[i]):
			_body_meshes[i].material_override = _orig_mats[i]


func _spawn_death_burst() -> void:
	if get_parent() == null:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 14
	p.lifetime = 0.45
	p.explosiveness = 1.0
	p.direction = Vector3(0.0, 1.0, 0.0)
	p.spread = 80.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 6.2
	p.gravity = Vector3(0.0, -12.0, 0.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.18, 0.18, 0.18)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.35, 0.58)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.35, 0.58)
	mat.emission_energy_multiplier = 2.0
	bm.material = mat
	p.mesh = bm
	var burst_pos: Vector3 = global_position + Vector3(0.0, 0.45, 0.0)
	get_parent().add_child(p)
	p.global_position = burst_pos
	p.emitting = true
	var timer: SceneTreeTimer = get_tree().create_timer(0.6)
	timer.timeout.connect(p.queue_free)


func _find_player() -> Node3D:
	var players: Array[Node] = get_tree().get_nodes_in_group("player")
	if players.is_empty():
		return null
	return players[0] as Node3D


func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
