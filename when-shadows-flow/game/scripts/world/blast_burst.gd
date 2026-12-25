class_name BlastBurst
extends Node3D

## One local, reversible burst. The board owns position, clock and visibility.
## All colours are bounded LDR. Only the smoke and low-motion markers blend.
const CREAM := Color("#fff5c6")
const GOLD := Color("#ffca52")
const AMBER := Color("#ff8b2b")
const CORAL := Color("#e54f2c")
const ASH := Color("#716985")
const STONE := Color("#525976")
# In Basis(Vector3.UP, i * PI / 4) order.
const RAYS := [
	Vector2i.RIGHT, Vector2i(1, -1), Vector2i.UP, Vector2i(-1, -1),
	Vector2i.LEFT, Vector2i(-1, 1), Vector2i.DOWN, Vector2i(1, 1)
]
const SECTORS := 8
const SPARKS := 16

var _hard: MultiMesh
var _mist: MultiMesh
var _solid_count := 0
var _soft_count := 0
var _active := 0
var _rubble := 0


func _init() -> void:
	# The same tiny mesh carries stepped shading, independent of scene lighting.
	var box := BoxMesh.new()
	var data := box.get_mesh_arrays()
	var tones := PackedColorArray()
	for normal: Vector3 in data[Mesh.ARRAY_NORMAL]:
		var value := 1.0 if normal.y > 0.5 else (0.76 if normal.z > 0.5 else 0.53)
		tones.append(Color(value, value, value))
	data[Mesh.ARRAY_COLOR] = tones
	var block := ArrayMesh.new()
	block.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	_hard = _pool(block, "Embers", 64, false)
	_mist = _pool(block, "Ash", 16, true)


func _pool(block: Mesh, label: String, count: int, blend: bool) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = block
	batch.instance_count = count
	batch.visible_instance_count = 0
	batch.custom_aabb = AABB(Vector3(-1.5, -0.2, -1.5), Vector3(3.0, 1.9, 3.0))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	if blend:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var draw := MultiMeshInstance3D.new()
	draw.name = label
	draw.multimesh = batch
	draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	draw.material_override = mat
	add_child(draw)
	return batch


func _pixel(at: Vector3, size: Vector3, color: Color, axes := Basis.IDENTITY) -> void:
	var transform_local := Transform3D(axes.scaled_local(size), at)
	if color.a < 1.0:
		_mist.set_instance_transform(_soft_count, transform_local)
		_mist.set_instance_color(_soft_count, color.srgb_to_linear())
		_soft_count += 1
	else:
		_hard.set_instance_transform(_solid_count, transform_local)
		_hard.set_instance_color(_solid_count, color.srgb_to_linear())
		_solid_count += 1


func sample(progress: float, reduced: bool, blast: Dictionary, width: int) -> void:
	_solid_count = 0
	_soft_count = 0
	if progress > 0.0 and progress < 1.0:
		# Never send a wave across a void or into the floor below the fuse.
		_active = 0
		_rubble = 0
		for i in SECTORS:
			var ray: Vector2i = RAYS[i]
			var cell := int(blast.target) + ray.x + ray.y * width
			var x := int(blast.target) % width + ray.x
			if x < 0 or x >= width or not blast.area.has(cell):
				continue
			_active |= 1 << i
			if blast.lowered.has(cell):
				_rubble |= 1 << i
		if reduced:
			_quiet_mark(progress)
		else:
			_core(progress)
			_front(progress)
			_scatter(progress)
			_smoke(progress)
	_hard.visible_instance_count = _solid_count
	_mist.visible_instance_count = _soft_count


func _quiet_mark(t: float) -> void:
	# A single soft mark with no translation, spinning debris or white flash.
	var opacity := 0.66 * smoothstep(0.0, 0.37, t) * (1.0 - smoothstep(0.37, 1.0, t))
	_pixel(Vector3.UP * 0.09, Vector3(0.32, 0.09, 0.32), Color(AMBER, opacity))
	for i in SECTORS:
		if not (_active & (1 << i)):
			continue
		var axis := Basis(Vector3.UP, i * PI / 4.0)
		var at := axis.x * (1.12 if i % 2 else 0.9) + Vector3.UP * 0.035
		_pixel(at, Vector3(0.18, 0.05, 0.12), Color(GOLD, opacity), axis)


func _core(t: float) -> void:
	if t >= 0.49:
		return
	# Layer a stepped warm core inside a coral cross. No fullscreen light.
	var size := smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.16, 0.49, t))
	var pos := Vector3.UP * (0.17 + 0.4 * t)
	var cool := smoothstep(0.10, 0.46, t)
	var rim := AMBER.lerp(CORAL, cool)
	_pixel(pos, Vector3(0.83, 0.24, 0.83) * size, rim)
	_pixel(pos, Vector3(1.16, 0.20, 0.38) * size, rim)
	_pixel(pos, Vector3(0.38, 0.20, 1.16) * size, rim)
	_pixel(pos + Vector3.UP * 0.13 * size, Vector3(0.61, 0.31, 0.61) * size, GOLD.lerp(AMBER, cool))
	_pixel(pos + Vector3.UP * 0.28 * size, Vector3(0.39, 0.20, 0.39) * size, CREAM.lerp(GOLD, cool))


func _front(t: float) -> void:
	if t <= 0.05 or t >= 0.64:
		return
	var u := (t - 0.05) / 0.59
	var swell := smoothstep(0.0, 0.14, u) * (1.0 - smoothstep(0.44, 1.0, u))
	var travel := 1.0 - (1.0 - u) * (1.0 - u)
	for i in SECTORS:
		if not (_active & (1 << i)):
			continue
		# Corner paths run farther so all eight neighbours register the hit.
		var axes := Basis(Vector3.UP, i * PI / 4.0)
		var r := lerpf(0.25, 1.51 if i % 2 else 1.24, travel)
		var point := axes.x * r + Vector3.UP * (0.04 + 0.11 * swell)
		_pixel(point, Vector3(0.134, 0.084, 0.17) * swell, GOLD.lerp(AMBER, u), axes)
		for side in [-1.0, 1.0]:
			var wing := point + (axes.z * float(side) - axes.x) * (0.12 * swell)
			_pixel(wing, Vector3(0.12, 0.064, 0.14) * swell, AMBER.lerp(CORAL, u), axes)
		var trail := point - axes.x * (0.31 * swell) + Vector3.UP * 0.034
		_pixel(trail, Vector3(0.25, 0.054, 0.066) * swell, CORAL, axes)


func _scatter(t: float) -> void:
	# Stagger the launches analytically. The last eight are chunks of basalt.
	for i in SPARKS + SECTORS:
		var chip := i >= SPARKS
		var sector := i % SECTORS
		if not ((_rubble if chip else _active) & (1 << sector)):
			continue
		var start := (0.07 if chip else 0.02) + 0.022 * ((i * 5) % 7)
		var span := (0.57 if chip else 0.40) + 0.041 * ((i * 7) % 6)
		var u := (t - start) / span
		if u <= 0.0 or u >= 1.0:
			continue
		var angle := -sector * PI / 4.0 + (0.12 if i < SECTORS else -0.14)
		var ray := Vector3(cos(angle), 0, sin(angle))
		var radius := 0.86 + 0.10 * ((i * 3) % 5)
		var apex := (0.28 if chip else 0.36) + 0.053 * ((i * 3) % 7)
		var height := 0.19 * (1.0 - u) + 4.0 * apex * u * (1.0 - u)
		var at := ray * lerpf(0.12, radius, u) + Vector3.UP * height
		var scale_t := smoothstep(0.0, 0.11, u) * (1.0 - smoothstep(0.68, 1.0, u))
		var width := ((0.117 if chip else 0.051) + 0.012 * (i % 4)) * scale_t
		var spin := Basis((ray + Vector3.UP).normalized(), angle + (3.3 + i % 3) * u)
		if chip:
			_pixel(at, Vector3(1.14, 0.78, 1.0) * width, AMBER.lerp(STONE, smoothstep(0.0, 0.39, u)), spin)
		else:
			_pixel(at, Vector3.ONE * width, CREAM.lerp(AMBER, u), spin)


func _smoke(t: float) -> void:
	for i in SECTORS:
		var u := (t - 0.19 - 0.031 * ((i * 3) % 5)) / 0.68
		if u <= 0.0 or u >= 1.0:
			continue
		var ray := Basis(Vector3.UP, i * PI / 4.0 + 0.21).x
		var at := ray * (0.24 + 0.48 * u) + Vector3.UP * (0.19 + u * (0.45 + 0.11 * (i % 3)))
		var swell := smoothstep(0.0, 0.25, u) * (1.0 - smoothstep(0.38, 1.0, u))
		var tone := Color(Color("#ed956d").lerp(ASH, smoothstep(0.0, 0.43, u)), 0.57 * swell)
		var size := (0.17 + 0.035 * (i % 3)) * swell
		_pixel(at, Vector3.ONE * size, tone)
		_pixel(at + (ray + Vector3.UP) * size * 0.55, Vector3.ONE * size * 0.55, tone)
