class_name SpikeTrap
extends Node3D

const MODEL_PATH := "res://assets/models/spike_trap.glb"

const IDLE_DUR: float = 2.1
const WARN_DUR: float = 0.78
const ACTIVE_DUR: float = 1.15
const HIT_HALF_SIZE: float = 0.72

var phase_offset: float = 0.0
var _timer: float = 0.0
var _spikes_root: Node3D
var _warn_plate: MeshInstance3D
var _warn_mat: StandardMaterial3D


func _ready() -> void:
	_timer = phase_offset
	_build_visuals()


func _build_visuals() -> void:
	# Base frame + glowing warning plate
	_warn_mat = StandardMaterial3D.new()
	_warn_mat.albedo_color = Color(0.18, 0.21, 0.28)
	_warn_mat.roughness = 0.85

	var base := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.42, 0.03, 1.42)
	base.mesh = bm
	base.material_override = _warn_mat
	base.position = Vector3(0.0, 0.024, 0.0)
	add_child(base)
	_warn_plate = base

	_spikes_root = Node3D.new()
	_spikes_root.name = "SpikesMover"
	add_child(_spikes_root)

	if ResourceLoader.exists(MODEL_PATH):
		var res: Resource = load(MODEL_PATH)
		if res is PackedScene:
			var inst: Node = (res as PackedScene).instantiate()
			add_child(inst)
			var spikes_node: Node = inst.find_child("SM_SpikeTrapSpikes", true, false)
			if spikes_node is Node3D:
				_spikes_root = spikes_node as Node3D
				_spikes_root.position.y = -0.58
			else:
				_spikes_root.position.y = -0.52
			return

	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.75, 0.80, 0.88)
	iron.metallic = 0.6
	iron.roughness = 0.45
	for gx in [-0.45, 0.0, 0.45]:
		for gz in [-0.45, 0.0, 0.45]:
			var sp := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(0.16, 0.56, 0.16)
			sp.mesh = sm
			sp.material_override = iron
			sp.position = Vector3(gx, 0.28, gz)
			_spikes_root.add_child(sp)
	_spikes_root.position.y = -0.52


func _physics_process(delta: float) -> void:
	if GameState.phase != GameState.Phase.PLAYING:
		return
	var cycle: float = IDLE_DUR + WARN_DUR + ACTIVE_DUR
	_timer = fmod(_timer + delta, cycle)

	if _timer < IDLE_DUR:
		_spikes_root.position.y = lerpf(_spikes_root.position.y, -0.52, clampf(16.0 * delta, 0.0, 1.0))
		_warn_mat.albedo_color = Color(0.18, 0.21, 0.28)
		_warn_mat.emission_enabled = false
	elif _timer < IDLE_DUR + WARN_DUR:
		_spikes_root.position.y = lerpf(_spikes_root.position.y, -0.34, clampf(14.0 * delta, 0.0, 1.0))
		var pulse: float = 0.5 + 0.5 * sin(_timer * 24.0)
		_warn_mat.albedo_color = Color(0.95, 0.58, 0.15)
		_warn_mat.emission_enabled = true
		_warn_mat.emission = Color(1.0, 0.45, 0.10)
		_warn_mat.emission_energy_multiplier = 1.0 + pulse * 1.4
	else:
		_spikes_root.position.y = lerpf(_spikes_root.position.y, 0.02, clampf(28.0 * delta, 0.0, 1.0))
		_warn_mat.albedo_color = Color(0.85, 0.18, 0.22)
		_warn_mat.emission_enabled = true
		_warn_mat.emission = Color(0.95, 0.15, 0.18)
		_warn_mat.emission_energy_multiplier = 1.6
		_check_player_spike_hit()


func _check_player_spike_hit() -> void:
	var players: Array[Node] = get_tree().get_nodes_in_group("player")
	if players.is_empty() or not is_instance_valid(players[0]):
		return
	var p := players[0] as Node3D
	var diff: Vector3 = p.global_position - global_position
	if absf(diff.x) < HIT_HALF_SIZE and absf(diff.z) < HIT_HALF_SIZE and diff.y >= -0.2 and diff.y < 0.48:
		if p.has_method("take_damage"):
			var push := Vector3(diff.x, 0.0, diff.z)
			p.call("take_damage", 1, push.normalized() if push.length_squared() > 0.01 else Vector3.BACK)
