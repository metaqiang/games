class_name TimeArt
extends RefCounted

const TEAL := Color("#51eee8")
const IRIS := Color("#d696ff")
const RING: Shader = preload("res://shaders/time_ring.gdshader")


static func ring(parent: Node3D, width: float, tint: Color, filled: bool = true) -> MeshInstance3D:
	var disk := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(width, width)
	disk.mesh = plane
	var mat := ShaderMaterial.new()
	mat.shader = RING
	mat.set_shader_parameter("glow", tint)
	mat.set_shader_parameter("sense", -1.0 if tint == IRIS else 1.0)
	mat.set_shader_parameter("body", 1.0 if filled else 0.0)
	disk.material_override = mat
	disk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(disk)
	disk.position.y = 0.085
	return disk


static func glow(tint: Color, alpha: float = 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(tint, alpha)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = tint
	mat.emission_energy_multiplier = 0.88
	if alpha < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat


static func gate(parent: Node3D, tint: Color) -> Node3D:
	var anchor := Node3D.new()
	parent.add_child(anchor)
	ring(anchor, 3.0, tint)
	CourtArt.aura(anchor, Vector3.UP * 0.38, Vector2(3.4, 2.3), Color(tint, 0.37))
	var sparks := CPUParticles3D.new()
	sparks.amount = 32
	sparks.lifetime = 1.0
	sparks.preprocess = 1.0
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	sparks.emission_ring_axis = Vector3.UP
	sparks.emission_ring_radius = 1.17
	sparks.emission_ring_inner_radius = 1.06
	sparks.direction = Vector3.UP
	sparks.gravity = Vector3.ZERO
	sparks.spread = 6.0
	sparks.initial_velocity_min = 0.46
	sparks.initial_velocity_max = 1.76
	var bit := BoxMesh.new()
	bit.size = Vector3(0.07, 0.18, 0.07)
	bit.material = glow(tint)
	sparks.mesh = bit
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	anchor.add_child(sparks)
	anchor.hide()
	return anchor


static func ghost(parent: Node3D) -> Node3D:
	var phantom := Node3D.new()
	parent.add_child(phantom)
	var scene: PackedScene = preload("res://assets/models/hero_knight.glb")
	var knight: Node = scene.instantiate()
	phantom.add_child(knight)
	color_mesh(knight, glow(Color("#45e5ff"), 0.68))
	CourtArt.aura(phantom, Vector3.UP * 0.86, Vector2(2.8, 3.1), Color(TEAL, 0.36))
	ring(phantom, 2.35, TEAL, false)
	phantom.hide()
	return phantom


static func color_mesh(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		var mesh := node as MeshInstance3D
		mesh.material_override = mat
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child: Node in node.get_children():
		color_mesh(child, mat)


static func footprints(parent: Node3D, tint: Color) -> MultiMeshInstance3D:
	var batch := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = 160
	mm.visible_instance_count = 0
	var cube := BoxMesh.new()
	cube.size = Vector3(0.115, 0.075, 0.115)
	cube.material = glow(tint, 0.7)
	mm.mesh = cube
	batch.multimesh = mm
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(batch)
	return batch


static func crumbs(batch: MultiMeshInstance3D, points: PackedVector3Array, end: int) -> void:
	var n: int = 0
	var prev := Vector3.INF
	for i in range(mini(end, points.size()) - 1, -1, -1):
		if prev.distance_squared_to(points[i]) < 0.21:
			continue
		prev = points[i]
		var t := Transform3D(Basis(Vector3.UP, PI * 0.25), prev + Vector3.UP * 0.12)
		batch.multimesh.set_instance_transform(n, t)
		n += 1
		if n >= batch.multimesh.instance_count:
			break
	batch.multimesh.visible_instance_count = n
