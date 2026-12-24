class_name RelicGem
extends Area3D

const MODEL_PATH := "res://assets/models/relic_ember.glb"

var _seal_ring: MeshInstance3D
var time_locked: bool = false
var imprinted: bool = false
var relic_id: int = 0
var _collected: bool = false
var _spin_phase: float = 0.0
var _visual_root: Node3D
var _light: OmniLight3D


func _ready() -> void:
	collision_layer = 8
	collision_mask = 2
	monitoring = true
	monitorable = false
	add_to_group("relics")
	_spin_phase = float(relic_id) * 1.1

	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.92
	col.shape = shape
	add_child(col)

	_build_visuals()
	if time_locked:
		var tint: Color = TimeArt.TEAL if GameState.current_floor == 1 else TimeArt.IRIS
		var crystal := StandardMaterial3D.new()
		crystal.albedo_color = Color("#167ac4" if GameState.current_floor == 1 else "#7134ad")
		crystal.emission_enabled = true
		crystal.emission = tint
		crystal.emission_energy_multiplier = 0.3
		crystal.metallic = 0.23
		crystal.roughness = 0.26
		for child: Node in _visual_root.get_children():
			if not child is MeshInstance3D:
				TimeArt.color_mesh(child, crystal)
		_seal_ring = TimeArt.ring(self, 2.7, tint, false)
		_seal_ring.position.y -= 0.85
		set_marked(false)
	body_entered.connect(_on_body_entered)


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	CourtArt.aura(_visual_root, Vector3(0, 0.12, 0.06), Vector2(2.35, 2.35), Color(1.0, 0.63, 0.17, 0.39) if not time_locked else Color(0.5, 0.42, 1.0, 0.22))
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.72, 0.22)
	_light.light_energy = 1.6
	_light.omni_range = 4.2
	_light.position = Vector3(0.0, 0.15, 0.0)
	add_child(_light)

	if ResourceLoader.exists(MODEL_PATH):
		var scene_res: Resource = load(MODEL_PATH)
		if scene_res is PackedScene:
			var inst: Node = (scene_res as PackedScene).instantiate()
			_visual_root.add_child(inst)
			return

	# Phase 1 Greybox Ember Relic (stepped glowing crystal diamond)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.80, 0.24)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.56, 0.12)
	mat.emission_energy_multiplier = 2.2
	mat.roughness = 0.3

	var core := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.48, 0.48, 0.48)
	core.mesh = bm
	core.material_override = mat
	core.rotation_degrees = Vector3(45.0, 0.0, 45.0)
	_visual_root.add_child(core)

	var ring := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(0.68, 0.12, 0.68)
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(1.0, 0.95, 0.65)
	rmat.emission_enabled = true
	rmat.emission = Color(1.0, 0.85, 0.35)
	rmat.emission_energy_multiplier = 1.5
	ring.mesh = rm
	ring.material_override = rmat
	_visual_root.add_child(ring)


func _process(delta: float) -> void:
	if _collected:
		return
	_spin_phase += delta * 2.4
	_visual_root.rotation.y = _spin_phase
	_visual_root.position.y = sin(_spin_phase * 1.4) * 0.16


func _on_body_entered(body: Node3D) -> void:
	if time_locked or not body is PlayerController or (body as PlayerController).rewinding:
		return
	# An overlap from the last movement tick may arrive just after pause.
	if GameState.phase == GameState.Phase.PAUSED:
		if not GameState.phase_changed.is_connected(_after_pause):
			GameState.phase_changed.connect(_after_pause, CONNECT_ONE_SHOT)
		return
	collect()


func _after_pause(phase: int) -> void:
	if phase == GameState.Phase.PLAYING:
		# A restart also enters PLAYING, then retires the old arena in the same frame.
		_retry_pickup.call_deferred()


func _retry_pickup() -> void:
	if not is_inside_tree() or is_queued_for_deletion() or get_parent().is_queued_for_deletion():
		return
	for body: Node3D in get_overlapping_bodies():
		_on_body_entered(body)


func set_marked(value: bool) -> void:
	imprinted = value
	_visual_root.scale = Vector3.ONE * (1.25 if value else 1.0)
	_seal_ring.scale = Vector3.ONE * (0.66 if value else 1.0)
	_light.light_color = Color.CYAN if GameState.current_floor == 1 else Color.VIOLET


func collect() -> void:
	if _collected or GameState.phase != GameState.Phase.PLAYING:
		return
	_collected = true
	AudioBank.play_sfx("sfx_relic_pickup", 0.04)
	_spawn_collect_burst()
	GameState.collect_relic(global_position)
	queue_free()


func _spawn_collect_burst() -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 16
	p.lifetime = 0.50
	p.explosiveness = 1.0
	p.direction = Vector3(0.0, 1.0, 0.0)
	p.spread = 85.0
	p.initial_velocity_min = 2.8
	p.initial_velocity_max = 5.6
	p.gravity = Vector3(0.0, -7.0, 0.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.16, 0.16, 0.16)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.92, 0.38)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.72, 0.2)
	mat.emission_energy_multiplier = 2.8
	bm.material = mat
	p.mesh = bm
	var burst_pos: Vector3 = global_position
	get_parent().add_child(p)
	p.global_position = burst_pos
	p.emitting = true
	var timer: SceneTreeTimer = get_tree().create_timer(0.65)
	timer.timeout.connect(p.queue_free)
