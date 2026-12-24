class_name BreakableCrate
extends StaticBody3D

const MODEL_PATH := "res://assets/models/crate_voxel.glb"

var drop_heart_roll: float = 0.5
var _broken: bool = false


func _ready() -> void:
	collision_layer = 1
	add_to_group("breakables")

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.0, 1.0, 1.0)
	col.shape = shape
	col.position = Vector3(0.0, 0.5, 0.0)
	add_child(col)

	if ResourceLoader.exists(MODEL_PATH):
		var res: Resource = load(MODEL_PATH)
		if res is PackedScene:
			add_child((res as PackedScene).instantiate())
			return

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.54, 0.36, 0.21)
	mat.roughness = 0.9
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.96, 0.96, 0.96)
	mi.mesh = bm
	mi.material_override = mat
	mi.position = Vector3(0.0, 0.48, 0.0)
	add_child(mi)


func smash() -> void:
	if _broken:
		return
	_broken = true
	AudioBank.play_sfx("sfx_crate_smash", 0.07)
	var pos: Vector3 = global_position
	_spawn_wood_splinters(pos)

	var ccfg: Dictionary = BalanceDB.get_crate_cfg()
	var chance: float = float(ccfg.get("heart_drop_chance", 0.24))
	if GameState.hp <= int(ccfg.get("low_hp_threshold", 2)):
		chance += float(ccfg.get("heart_drop_low_hp_bonus", 0.16))
	var drops_heart: bool = drop_heart_roll < chance and GameState.hp < GameState.max_hp
	if drops_heart:
		GameState.heal_player(1, pos, true)
	GameState.register_crate_smashed(pos, drops_heart)
	queue_free()


func _spawn_wood_splinters(pos: Vector3) -> void:
	if get_parent() == null:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 14
	p.lifetime = 0.48
	p.explosiveness = 1.0
	p.direction = Vector3(0.0, 1.0, 0.0)
	p.spread = 80.0
	p.initial_velocity_min = 2.6
	p.initial_velocity_max = 5.8
	p.gravity = Vector3(0.0, -13.0, 0.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.18, 0.14, 0.18)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.40, 0.20)
	mat.roughness = 0.9
	bm.material = mat
	p.mesh = bm
	get_parent().add_child(p)
	p.global_position = pos + Vector3(0.0, 0.5, 0.0)
	p.emitting = true
	var t: SceneTreeTimer = get_tree().create_timer(0.62)
	t.timeout.connect(p.queue_free)
