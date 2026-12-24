class_name ShrineGoal
extends Area3D

const MODEL_PATH := "res://assets/models/shrine_portal.glb"

var _portal_beam: MeshInstance3D
var _portal_light: OmniLight3D
var _beam_mat: ShaderMaterial
var _glow: MeshInstance3D
var _pulse_time: float = 0.0
var _unlocked: bool = false


func _ready() -> void:
	collision_layer = 8
	collision_mask = 2
	monitoring = true
	monitorable = false
	add_to_group("shrine")

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.2, 2.6, 1.6)
	col.shape = shape
	col.position = Vector3(0.0, 1.3, 0.0)
	add_child(col)

	_build_visuals()
	body_entered.connect(_on_body_entered)
	GameState.shrine_unlocked.connect(_on_shrine_unlocked)


func _build_visuals() -> void:
	if ResourceLoader.exists(MODEL_PATH):
		var scene_res: Resource = load(MODEL_PATH)
		if scene_res is PackedScene:
			var inst: Node = (scene_res as PackedScene).instantiate()
			add_child(inst)
	else:
		# Phase 1 Greybox Shrine Archway
		var stone_mat := StandardMaterial3D.new()
		stone_mat.albedo_color = Color(0.32, 0.36, 0.48)
		stone_mat.roughness = 0.9
		_add_box(Vector3(0.6, 2.8, 0.6), Vector3(-1.1, 1.4, 0.0), stone_mat)
		_add_box(Vector3(0.6, 2.8, 0.6), Vector3(1.1, 1.4, 0.0), stone_mat)
		_add_box(Vector3(3.0, 0.6, 0.8), Vector3(0.0, 3.0, 0.0), stone_mat)
		_add_box(Vector3(3.2, 0.3, 1.4), Vector3(0.0, 0.15, 0.0), stone_mat)

	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = preload("res://shaders/gate_veil.gdshader")
	var bm := QuadMesh.new()
	bm.size = Vector2(1.6, 2.5)
	_glow = CourtArt.aura(self, Vector3(0, 1.55, 0.18), Vector2(5.2, 5.0), Color(0.13, 0.92, 0.77, 0.48))
	_glow.visible = false
	_portal_beam = MeshInstance3D.new()
	_portal_beam.name = "PortalField"
	_portal_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_portal_beam.mesh = bm
	_portal_beam.material_override = _beam_mat
	_portal_beam.position = Vector3(0.0, 1.45, 0.0)
	add_child(_portal_beam)

	_portal_light = OmniLight3D.new()
	_portal_light.light_color = Color(0.42, 0.32, 0.85)
	_portal_light.light_energy = 1.2
	_portal_light.omni_range = 6.5
	_portal_light.position = Vector3(0.0, 1.8, 0.5)
	add_child(_portal_light)


func _on_shrine_unlocked() -> void:
	_unlocked = true
	AudioBank.play_sfx("sfx_shrine_unlock", 0.02, 1.5)
	_beam_mat.set_shader_parameter("opened", true)
	_glow.visible = true
	_portal_light.light_color = Color(0.4, 1.0, 0.86)
	_portal_light.light_energy = 4.2
	_portal_light.omni_range = 11.0


func _physics_process(_delta: float) -> void:
	# The echo can open the shrine after the knight has stepped inside it.
	if _unlocked and GameState.phase == GameState.Phase.PLAYING:
		for body: Node3D in get_overlapping_bodies():
			if body is PlayerController and not (body as PlayerController).rewinding:
				GameState.enter_unlocked_shrine()
				return


func _process(delta: float) -> void:
	_pulse_time += delta * (4.2 if _unlocked else 1.6)
	if _unlocked:
		_portal_beam.scale = Vector3(1.0 + sin(_pulse_time) * 0.05, 1.0, 1.0)
		_portal_light.light_energy = 3.8 + sin(_pulse_time) * 0.9
	else:
		_portal_light.light_energy = 1.0 + sin(_pulse_time) * 0.25


func _on_body_entered(body: Node3D) -> void:
	if body is PlayerController and not (body as PlayerController).rewinding:
		if _unlocked:
			GameState.enter_unlocked_shrine()
		else:
			var remain: int = GameState.relics_required - GameState.relics_collected
			if remain <= 0 and GameState.tutorial and not GameState.lesson_ready:
				GameState.banner_message.emit("lesson_lock", [], TimeArt.TEAL)
			elif remain <= 0 and GameState.boss_active:
				GameState.banner_message.emit("banner_shrine_need_boss", [], Color(1.0, 0.52, 0.38))
			else:
				GameState.banner_message.emit("banner_shrine_sealed", [remain], Color(0.75, 0.65, 1.0))


func _add_box(sz: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
