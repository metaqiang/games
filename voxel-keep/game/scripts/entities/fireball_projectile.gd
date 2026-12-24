class_name FireballProjectile
extends Node3D

var velocity: Vector3 = Vector3.ZERO
var damage: int = 1
var is_deflected: bool = false
var lifetime: float = 4.2
var source_enemy: Node3D

var _core_mesh: MeshInstance3D
var _outer_mesh: MeshInstance3D
var _light: OmniLight3D
var _spin: float = 0.0


func _ready() -> void:
	add_to_group("projectiles")
	_build_visuals()


func setup(start_pos: Vector3, dir: Vector3, speed: float, dmg: int, shooter: Node3D = null) -> void:
	position = start_pos
	var d := Vector3(dir.x, 0.0, dir.z)
	velocity = (d.normalized() if d.length_squared() > 0.001 else Vector3.FORWARD) * speed
	damage = dmg
	source_enemy = shooter


func _build_visuals() -> void:
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color(1.0, 0.92, 0.45)
	core_mat.emission_enabled = true
	core_mat.emission = Color(1.0, 0.65, 0.15)
	core_mat.emission_energy_multiplier = 3.2
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var outer_mat := StandardMaterial3D.new()
	outer_mat.albedo_color = Color(0.95, 0.22, 0.55, 0.85)
	outer_mat.emission_enabled = true
	outer_mat.emission = Color(0.90, 0.15, 0.48)
	outer_mat.emission_energy_multiplier = 2.4
	outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_core_mesh = MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.28, 0.28, 0.28)
	_core_mesh.mesh = cm
	_core_mesh.material_override = core_mat
	add_child(_core_mesh)

	_outer_mesh = MeshInstance3D.new()
	var om := BoxMesh.new()
	om.size = Vector3(0.46, 0.46, 0.46)
	_outer_mesh.mesh = om
	_outer_mesh.material_override = outer_mat
	add_child(_outer_mesh)

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.35, 0.55)
	_light.light_energy = 1.8
	_light.omni_range = 4.5
	add_child(_light)


func deflect(fallback_dir: Vector3, parry_dmg: int) -> void:
	if is_deflected:
		return
	is_deflected = true
	damage = parry_dmg
	lifetime = 3.2

	var target_dir: Vector3 = fallback_dir
	if is_instance_valid(source_enemy):
		var to_src: Vector3 = source_enemy.global_position - global_position
		var h := Vector3(to_src.x, 0.0, to_src.z)
		if h.length_squared() > 0.01:
			target_dir = h.normalized()
	else:
		# Aim toward nearest live enemy
		var best_dist: float = 999.0
		for n in get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(n) and n is Node3D:
				var diff: Vector3 = (n as Node3D).global_position - global_position
				var h2 := Vector3(diff.x, 0.0, diff.z)
				if h2.length() < best_dist:
					best_dist = h2.length()
					target_dir = h2.normalized()

	var speed_mult: float = float(BalanceDB.get_combat_cfg().get("parry_speed_mult", 2.1))
	velocity = target_dir * maxf(14.5, velocity.length() * speed_mult)

	# Switch orb color to blazing cyan-gold parried energy!
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.45, 1.0, 0.96, 0.92)
	pmat.emission_enabled = true
	pmat.emission = Color(0.32, 0.95, 1.0)
	pmat.emission_energy_multiplier = 3.8
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_outer_mesh.material_override = pmat
	_light.light_color = Color(0.35, 1.0, 0.95)
	_light.light_energy = 3.0


func _physics_process(delta: float) -> void:
	if GameState.hitstop_timer > 0.0 or GameState.phase != GameState.Phase.PLAYING:
		return
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()
		return

	global_position += velocity * delta
	_spin += delta * 9.5
	_core_mesh.rotation = Vector3(_spin, _spin * 1.3, 0.0)
	_outer_mesh.rotation = Vector3(-_spin * 0.7, _spin, _spin * 0.4)

	# Out of arena bounds check
	if absf(global_position.x) > 12.1 or absf(global_position.z) > 12.1:
		_spawn_impact_sparks(Color(0.35, 1.0, 0.95) if is_deflected else Color(1.0, 0.4, 0.3))
		queue_free()
		return

	if not is_deflected:
		# Check collision with Player
		var players: Array[Node] = get_tree().get_nodes_in_group("player")
		if not players.is_empty() and is_instance_valid(players[0]):
			var p := players[0] as Node3D
			var diff: Vector3 = p.global_position + Vector3(0.0, 0.65, 0.0) - global_position
			if Vector2(diff.x, diff.z).length() < 0.72 and absf(diff.y) < 0.95:
				if p.has_method("take_damage"):
					p.call("take_damage", damage, Vector3(velocity.x, 0.0, velocity.z).normalized())
				_spawn_impact_sparks(Color(1.0, 0.35, 0.45))
				queue_free()
				return
	else:
		# Deflected fireball slams enemies & Boss!
		for n in get_tree().get_nodes_in_group("enemies"):
			if not is_instance_valid(n) or not (n is Node3D):
				continue
			var e := n as Node3D
			var hit_r: float = 1.45 if e.is_in_group("boss") else 0.95
			var diff: Vector3 = e.global_position + Vector3(0.0, 0.6, 0.0) - global_position
			if Vector2(diff.x, diff.z).length() < hit_r and absf(diff.y) < 1.8:
				if e.has_method("take_hit"):
					e.call("take_hit", damage, Vector3(velocity.x, 0.0, velocity.z).normalized(), true, false)
				_spawn_impact_sparks(Color(0.35, 1.0, 0.95))
				GameState.screen_shake_requested.emit(0.32)
				queue_free()
				return


func _spawn_impact_sparks(col: Color) -> void:
	if get_parent() == null:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 10
	p.lifetime = 0.32
	p.explosiveness = 1.0
	p.direction = Vector3(0.0, 1.0, 0.0)
	p.spread = 85.0
	p.initial_velocity_min = 2.4
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0.0, -9.0, 0.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.14, 0.14, 0.14)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.4
	bm.material = mat
	p.mesh = bm
	var pos: Vector3 = global_position
	get_parent().add_child(p)
	p.global_position = pos
	p.emitting = true
	var t: SceneTreeTimer = get_tree().create_timer(0.45)
	t.timeout.connect(p.queue_free)
