class_name EnemyMage
extends CharacterBody3D

const MODEL_PATH := "res://assets/models/enemy_mage.glb"

const GRAVITY: float = 24.0
const AGGRO_RANGE: float = 11.5
const PREFERRED_DIST: float = 6.2

var max_hp: int = 2
var hp: int = 2
var fire_interval: float = 2.4
var fireball_speed: float = 8.0
var fire_timer: float = 1.4
var charge_timer: float = 0.0
var flash_timer: float = 0.0
var knockback_vel: Vector3 = Vector3.ZERO
var is_dead: bool = false
var bob_phase: float = 0.0

var _visual_root: Node3D
var _body_meshes: Array[MeshInstance3D] = []
var _orig_mats: Array[Material] = []
var _flash_mat: StandardMaterial3D
var _charge_orb: MeshInstance3D
var _hp_bar_root: Node3D
var _hp_fill_mesh: MeshInstance3D


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1
	add_to_group("enemies")
	var fcfg: Dictionary = BalanceDB.get_floor_cfg(GameState.current_floor)
	max_hp = int(fcfg.get("mage_hp", 2))
	hp = max_hp
	fire_interval = float(fcfg.get("mage_fire_interval", 2.4))
	fireball_speed = float(fcfg.get("fireball_speed", 8.0))
	fire_timer = GameState.combat_rng.randf_range(0.9, fire_interval)
	bob_phase = GameState.combat_rng.randf_range(0.0, TAU)
	_build_collision()
	_build_visuals()
	_build_hp_bar()


func _build_collision() -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.44
	shape.height = 1.15
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0.0, 0.58, 0.0)
	add_child(col)


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_flash_mat = StandardMaterial3D.new()
	_flash_mat.albedo_color = Color(1.0, 0.96, 0.95)
	_flash_mat.emission_enabled = true
	_flash_mat.emission = Color(1.0, 0.85, 0.9)
	_flash_mat.emission_energy_multiplier = 2.0

	if ResourceLoader.exists(MODEL_PATH):
		var res: Resource = load(MODEL_PATH)
		if res is PackedScene:
			var inst: Node = (res as PackedScene).instantiate()
			_visual_root.add_child(inst)
			_collect_meshes(inst)
	else:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.45, 0.22, 0.78)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.8, 1.0, 0.8)
		mi.mesh = bm
		mi.material_override = mat
		mi.position = Vector3(0.0, 0.5, 0.0)
		_visual_root.add_child(mi)
		_collect_meshes(_visual_root)

	# Glowing cast telegraph orb
	_charge_orb = MeshInstance3D.new()
	var om := BoxMesh.new()
	om.size = Vector3(0.32, 0.32, 0.32)
	var omat := StandardMaterial3D.new()
	omat.albedo_color = Color(1.0, 0.85, 0.25)
	omat.emission_enabled = true
	omat.emission = Color(1.0, 0.35, 0.65)
	omat.emission_energy_multiplier = 3.5
	omat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_charge_orb.mesh = om
	_charge_orb.material_override = omat
	_charge_orb.position = Vector3(0.0, 1.25, -0.45)
	_charge_orb.visible = false
	_visual_root.add_child(_charge_orb)


func _build_hp_bar() -> void:
	_hp_bar_root = Node3D.new()
	_hp_bar_root.position = Vector3(0.0, 1.55, 0.0)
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
	fmat.albedo_color = Color(0.82, 0.38, 1.0)
	fmat.emission_enabled = true
	fmat.emission = Color(0.75, 0.25, 1.0)
	fmat.emission_energy_multiplier = 1.5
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

	bob_phase += delta * 4.5
	_visual_root.position.y = 0.06 + sin(bob_phase) * 0.08

	var player: Node3D = _find_player()
	var move_dir := Vector3.ZERO
	if player != null:
		var to_p: Vector3 = player.global_position - global_position
		var horiz := Vector3(to_p.x, 0.0, to_p.z)
		var dist: float = horiz.length()
		if dist > 0.05:
			var yaw: float = atan2(-horiz.x, -horiz.z)
			_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, yaw, clampf(10.0 * delta, 0.0, 1.0))

		if dist < 3.4:
			move_dir = -horiz.normalized() * 2.1
		elif dist > PREFERRED_DIST and dist < AGGRO_RANGE:
			move_dir = horiz.normalized() * 1.9

		if dist < AGGRO_RANGE:
			if charge_timer > 0.0:
				charge_timer -= delta
				_charge_orb.visible = true
				var s: float = 0.6 + (1.0 - charge_timer / 0.55) * 0.9
				_charge_orb.scale = Vector3(s, s, s)
				_charge_orb.rotation.y += delta * 12.0
				if charge_timer <= 0.0:
					_charge_orb.visible = false
					_fire_orb(horiz.normalized())
					fire_timer = fire_interval
			else:
				fire_timer -= delta
				if fire_timer <= 0.0:
					charge_timer = 0.55

	velocity.x = move_dir.x + knockback_vel.x
	velocity.z = move_dir.z + knockback_vel.z
	knockback_vel = knockback_vel.move_toward(Vector3.ZERO, 20.0 * delta)
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0
	move_and_slide()


func _fire_orb(dir: Vector3) -> void:
	if get_parent() == null:
		return
	var fb := FireballProjectile.new()
	fb.setup(global_position + Vector3(0.0, 0.78, 0.0) + dir * 0.65, dir, fireball_speed, 1, self)
	get_parent().add_child(fb)


func take_hit(damage: int, hit_dir: Vector3, is_crit: bool = false, is_spin: bool = false) -> void:
	if is_dead:
		return
	hp -= damage
	charge_timer = 0.0
	_charge_orb.visible = false
	flash_timer = 0.11
	for mi in _body_meshes:
		mi.material_override = _flash_mat
	knockback_vel = Vector3(hit_dir.x, 0.0, hit_dir.z).normalized() * 10.5
	velocity.y = 4.2

	var dmg_txt: String = Loc.t("fx_spin", [damage]) if is_spin else (Loc.t("fx_crit", [damage]) if is_crit else "-%d" % damage)
	var dmg_col: Color = Color(0.45, 1.0, 0.95) if is_crit else Color(1.0, 0.92, 0.96)
	GameState.floating_text_requested.emit(global_position + Vector3(0.0, 1.35, 0.0), dmg_txt, dmg_col, is_crit or is_spin)

	if hp < max_hp and hp > 0:
		_hp_bar_root.visible = true
		var ratio: float = clampf(float(hp) / float(maxi(1, max_hp)), 0.0, 1.0)
		_hp_fill_mesh.scale.x = ratio
		_hp_fill_mesh.position.x = -0.40 * (1.0 - ratio)

	if hp <= 0:
		is_dead = true
		AudioBank.play_sfx("sfx_enemy_defeat", 0.08)
		GameState.register_enemy_defeat(true, global_position)
		_spawn_death_burst()
		queue_free()
	else:
		AudioBank.play_sfx("sfx_hit_enemy", 0.08)


func _restore_materials() -> void:
	for i in range(_body_meshes.size()):
		if is_instance_valid(_body_meshes[i]):
			_body_meshes[i].material_override = _orig_mats[i]


func _spawn_death_burst() -> void:
	if get_parent() == null:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 16
	p.lifetime = 0.45
	p.explosiveness = 1.0
	p.direction = Vector3(0.0, 1.0, 0.0)
	p.spread = 80.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 6.2
	p.gravity = Vector3(0.0, -11.0, 0.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.18, 0.18, 0.18)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.76, 0.35, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.72, 0.25, 1.0)
	mat.emission_energy_multiplier = 2.4
	bm.material = mat
	p.mesh = bm
	var pos: Vector3 = global_position + Vector3(0.0, 0.6, 0.0)
	get_parent().add_child(p)
	p.global_position = pos
	p.emitting = true
	var t: SceneTreeTimer = get_tree().create_timer(0.6)
	t.timeout.connect(p.queue_free)


func _find_player() -> Node3D:
	var players: Array[Node] = get_tree().get_nodes_in_group("player")
	if players.is_empty():
		return null
	return players[0] as Node3D
