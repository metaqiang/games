class_name CourtArt
extends Node3D

## A single stone course shares its collision plane with the original room.
## Small decorative blocks are instanced, with no bodies and a separate art RNG.
const STONE := ["#374f70", "#356263", "#423249"]
const ROAD := ["#216078", "#275854", "#803d52"]
const PLINTH := ["#456d81", "#42816b", "#80556a"]
const INLAY := ["#81d9ce", "#c6e192", "#ffc889"]
const LEAF := ["#43a6a3", "#75bc72", "#c56751"]
const PETAL := ["#f7eeff", "#e8f98c", "#ffab58"]
const BANNER := ["#236b83", "#2b785f", "#9a3743"]
const WALL := ["#1c2e4b", "#183943", "#332442"]
const HALO: Texture2D = preload("res://assets/ui/halo.png")

var _layer: int
var _rng := RandomNumberGenerator.new()
var _tiles: Array[Transform3D] = []
var _tints: Array[Color] = []
var _blocks: Array[Transform3D] = []
var _colors: Array[Color] = []
var _lights: Array[Transform3D] = []
var _glows: Array[Color] = []
var _river := ShaderMaterial.new()
var _shade: StandardMaterial3D


func setup(floor_num: int) -> void:
	_layer = floor_num - 1
	_rng.seed = GameState.run_seed_int ^ (8914 + floor_num)
	_river.shader = preload("res://shaders/canal.gdshader")
	_river.set_shader_parameter("magma", _layer == 2)
	_river.set_shader_parameter("dark", Color(["#0a3158", "#123d45", "#7c1916"][_layer]))
	_river.set_shader_parameter("light", Color(["#47cbed", "#62efae", "#ff8127"][_layer]))
	_shade = _soft_material(false)


static func _soft_material(additive: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = HALO
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	else:
		mat.albedo_color = Color(0.015, 0.03, 0.09, 0.84)
	return mat


static func aura(parent: Node3D, at: Vector3, extent: Vector2, tint: Color) -> MeshInstance3D:
	var sprite := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = extent
	var mat := _soft_material(true)
	mat.albedo_color = tint
	sprite.mesh = quad
	sprite.material_override = mat
	sprite.position = at
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(sprite)
	return sprite


func contact(x: float, z: float, width: float, depth: float, y: float = 0.0) -> void:
	var shade := MeshInstance3D.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2(width, depth)
	shade.mesh = quad
	shade.material_override = _shade
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shade.position = Vector3(x, y + 0.014, z)
	add_child(shade)


func _cube(pos: Vector3, size: Vector3, color: Color, lit: bool = false) -> void:
	var t := Transform3D(Basis.from_scale(size), pos)
	if lit:
		_lights.append(t)
		_glows.append(color)
	else:
		_blocks.append(t)
		_colors.append(color)


func _tile(pos: Vector3, width: float, depth: float, tint: Color) -> void:
	_tiles.append(Transform3D(Basis.from_scale(Vector3(width - 0.026, 1.0, depth - 0.026)), pos))
	_tints.append(tint.darkened(_rng.randf_range(0, 0.083)))


func surface(label: String, pos: Vector3, size: Vector3) -> void:
	var top: float = pos.y + size.y * 0.5
	if label == "MainFloor":
		_plaza()
		return
	var wall: bool = label.begins_with("Wall")
	var step: bool = label.contains("Step")
	var north: bool = label.begins_with("North")
	var nx: int = maxi(1, roundi(size.x / 1.5))
	var nz: int = maxi(1, roundi(size.z / 1.5))
	var w: float = size.x / nx
	var d: float = size.z / nz
	var stone := Color(STONE[_layer]) if wall else Color(PLINTH[_layer])
	if north:
		stone = stone.lerp(Color(STONE[_layer]), 0.46)
	contact(pos.x, pos.z, size.x + 2, size.z + 2)
	for i in range(nx):
		for j in range(nz):
			var p := Vector3(pos.x - size.x * 0.5 + (i + 0.5) * w, top, pos.z - size.z * 0.5 + (j + 0.5) * d)
			_tile(p, w, d, stone)
	if wall:
		return
	# Tiered edge, recessed brass strip and four corner keystones.
	_cube(Vector3(pos.x, top - 0.23, pos.z), Vector3(size.x + 0.06, 0.10, size.z + 0.06), stone.darkened(0.26))
	_cube(Vector3(pos.x, top - 0.32, pos.z), Vector3(size.x + 0.02, 0.055, size.z + 0.02), Color("#a88358"))
	var accent := Color(INLAY[_layer])
	for dx in [-1.0, 1.0]:
		var x: float = pos.x + float(dx) * (size.x / 2 - 0.2)
		_cube(Vector3(x, top + 0.004, pos.z), Vector3(0.0625, 0.008, size.z - 0.45), accent.darkened(0.20))
		for dz in [-1.0, 1.0]:
			var z: float = pos.z + float(dz) * (size.z / 2 - 0.2)
			_cube(Vector3(x, top + 0.007, z), Vector3(0.18, 0.014, 0.18), accent)
			if not step:
				_cube(Vector3(x, top * 0.40, z), Vector3(0.44, top * 0.8, 0.44), stone.darkened(0.2))
				if not north:
					_sprig(Vector3(x - float(dx) * 0.22, top, z - float(dz) * 0.13), 0.55)
	if step:
		_cube(Vector3(pos.x, top - 0.12, pos.z + size.z * 0.5), Vector3(0.52, 0.085, 0.045), accent, true)


func _plaza() -> void:
	var trim := Color(INLAY[_layer])
	for i in range(16):
		for j in range(16):
			var x: float = -11.25 + i * 1.5
			var z: float = -11.25 + j * 1.5
			var color := Color(STONE[_layer])
			if absf(x) < 1.5:
				color = Color(ROAD[_layer])
			if i == 0 or j == 0 or i == 15 or j == 15:
				color = color.darkened(0.22)
			_tile(Vector3(x, 0, z), 1.5, 1.5, color)
			if absf(x) < 1.5:
				var bx: float = signf(x) * 1.28
				_cube(Vector3(bx, 0.004, z), Vector3(0.075, 0.008, 1.4), trim.darkened(0.2))
				_cube(Vector3(bx - signf(x) * 0.13, 0.004, z), Vector3(0.05, 0.008, 1.29), trim.darkened(0.54))
			elif _rng.randf() < 0.17:
				for n in range(3):
					_cube(Vector3(x + _rng.randf_range(-0.43, 0.43), 0.003, z + _rng.randf_range(-0.43, 0.43)), Vector3(0.19, 0.006, 0.075), color.darkened(0.14))
	for j in range(-1, 4):
		for side in [-1, 1]:
			var x: float = float(side) * 1.28
			var z: float = j * 3.0
			for k in range(-2, 3):
				_cube(Vector3(x, 0.011, z + k * 0.08), Vector3(0.08 * (5 - 2 * absi(k)), 0.012, 0.08), trim)
	# The entrance bears the same diamond as the knight's shield.
	for row in range(-7, 8):
		for col in range(-7, 8):
			var manhattan: int = absi(row) + absi(col)
			if manhattan == 7 or manhattan <= 2 or ((row == 0 or col == 0) and manhattan == 4):
				_cube(Vector3(col * 0.124, 0.006, 8.35 + row * 0.124), Vector3(0.125, 0.012, 0.125), trim.darkened(0.19))


func _sprig(pos: Vector3, factor: float) -> void:
	for n in range(6):
		var h: float = _rng.randf_range(0.13, 0.50) * factor
		var p := pos + Vector3(_rng.randf_range(-0.30, 0.30) * factor, 0, _rng.randf_range(-0.22, 0.22) * factor)
		_cube(p + Vector3.UP * (h * 0.5), Vector3(0.11, h, 0.1), Color(LEAF[_layer]).darkened(_rng.randf_range(0.08, 0.6)))
		if n < 2:
			_cube(p + Vector3.UP * h, Vector3(0.125, 0.1, 0.125), Color(PETAL[_layer]), true)


func bridge(p: Vector3, length: float) -> void:
	var count: int = ceili(length / 0.38)
	for i in range(count):
		var z: float = p.z - length * 0.5 + (i + 0.5) * length / count
		_cube(Vector3(p.x, 1.21, z), Vector3(1.76, 0.04, length / count - 0.026), Color("#905434") if i % 2 else Color("#bb8052"))
		for s: float in [-1.0, 1.0]:
			_cube(Vector3(p.x + s * 0.81, 1.245, z), Vector3(0.063, 0.045, length / count), Color("#f9d28b"))


func column(p: Vector3) -> void:
	contact(p.x, p.z, 2.85, 2.7)
	_sprig(p + Vector3(0.26, 0, 0.6), 0.85)
	_sprig(p + Vector3(-0.55, 0, 0.18), 0.66)
	# Short pennants on the front face keep the central silhouette unobstructed.
	var col := Color(BANNER[_layer])
	_cube(p + Vector3(0, 2.46, 0.47), Vector3(0.89, 0.09, 0.10), Color("#dfa361"))
	for j in range(5):
		_cube(p + Vector3(0, 2.32 - j * 0.14, 0.455), Vector3(0.625 if j < 3 else (5 - j) * 0.20, 0.14, 0.0625), col)
	for j in range(-1, 2):
		_cube(p + Vector3(0, 2.16 + j * 0.09, 0.5), Vector3(0.09 if j else 0.24, 0.09, 0.04), Color(INLAY[_layer]), true)


func finish() -> void:
	for j in range(24):
		var edge: float = j - 11.5
		for side in [-1, 1]:
			if _rng.randf() < 0.68:
				_sprig(Vector3(11.73 * float(side), 0, edge), _rng.randf_range(0.6, 1.6))
		if j % 2 == 0:
			_sprig(Vector3(edge, 0, 11.6), 1.05)
	for j in range(-5, 6):
		var p := Vector3(j * 2.2, 3.035, -12.6)
		_cube(p, Vector3(1.26, 0.12, 1.36), Color(STONE[_layer]))
		if j % 2 != 0:
			_sprig(p + Vector3.UP * 0.06, 1.25)
	for side in [-1, 1]:
		for j in range(-4, 5):
			var p := Vector3(12.6 * float(side), 2.85, j * 2.4)
			_cube(p, Vector3(1.36, 0.12, 1.25), Color(STONE[_layer]))
			if j % 2 == 0:
				_sprig(p + Vector3.UP * 0.06, 1.1)
		for j in range(7):
			var p := Vector3((15.5 + _rng.randf() * 2.8) * float(side), -0.36, 5.0 * j - 16.0)
			_lantern(p)
		for j in range(3):
			_lantern(Vector3((3.9 + j * 4.1) * float(side), -0.36, -16.0 - j % 2 * 2.6))
	_terrace_garden()
	_moat()
	_batch("Flagstones", _slab_mesh(), _tiles, _tints, false)
	_batch("InlaysAndGardens", BoxMesh.new(), _blocks, _colors, false)
	_batch("GlowBlooms", BoxMesh.new(), _lights, _glows, true)
	_tiles.clear()
	_tints.clear()
	_blocks.clear()
	_colors.clear()
	_lights.clear()
	_glows.clear()


# Border gardens are outside the jump lanes. Use the same world-space scale
# as the knight. The branches cast shadows on the playable courtyard.
func _grove(base: Vector3, size: float) -> void:
	var bark := Color(["#43374c", "#423639", "#322232"][_layer])
	var crown := Color(["#8466a6", "#458867", "#aa3a33"][_layer])
	var tip := Color(["#e5b9dc", "#cae883", "#ffa939"][_layer])
	var axis: float = signf(base.x)
	var stem := base
	for i in range(6):
		_cube(stem + Vector3.UP * 0.25 * size, Vector3(0.63 - i * 0.05, 0.55, 0.58 - i * 0.05) * size, bark.lightened(i * 0.014))
		stem += Vector3(axis * (0.125 if i % 2 else 0.0), 0.5, 0.0) * size
	for i in range(7):
		var a: float = i * 2.40
		var p := stem + Vector3(cos(a) * 1.46, -0.9 + i * 0.22, sin(a) * 1.53) * size
		if i == 6:
			p = stem + Vector3.UP * size
		for j in range(4):
			var t: float = j * 0.25
			_cube((stem - Vector3.UP * size * 1.37).lerp(p, t), Vector3(0.54, 0.63, 0.49) * size, bark)
		for j in range(13):
			var offset := Vector3(_rng.randf_range(-0.88, 0.88), _rng.randf_range(-0.2, 0.75), _rng.randf_range(-0.8, 0.8))
			var width: float = _rng.randf_range(0.63, 1.26)
			var color: Color = crown.lerp(tip, clampf(offset.y * 0.87 + i * 0.033, 0, 1))
			var patch: Vector3 = p + offset * size
			_cube(patch, Vector3(width, _rng.randf_range(0.36, 0.75), width * 0.86) * size, color.darkened(_rng.randf_range(0.03, 0.28)))
			if j % 2 == 0:
				_cube(patch + Vector3.UP * 0.395 * size, Vector3(0.28, 0.15, 0.31) * size, tip)
			if _layer == 1 and j % 4 == 0:
				_vine(patch + Vector3.FORWARD * 0.25, _rng.randi_range(5, 13))
	contact(base.x, base.z, 4.0 * size, 3.3 * size, base.y)


func _vine(top: Vector3, count: int) -> void:
	for n in range(count):
		var p: Vector3 = top + Vector3(0.07 * sin(n * 1.1), -0.19 * n, 0.08)
		_cube(p, Vector3(0.14, 0.24, 0.12), Color("#2e704b"))
		_cube(p + Vector3.RIGHT * (0.12 if n % 2 else -0.12), Vector3(0.19, 0.13, 0.19), Color("#86b849") if n % 3 else Color("#53a86a"))


func _terrace_garden() -> void:
	var leaf := Color(LEAF[_layer])
	var trim := Color(INLAY[_layer])
	for side: float in [-1.0, 1.0]:
		for z: float in [-11.0, -2.0, 6.8, 11.7]:
			_grove(Vector3(side * 13.36, 0, z), _rng.randf_range(0.92, 1.36))
		_grove(Vector3(side * 5.0, 1.0, -12.95), 1.22)
		# These outcrops flank the entrance. Nothing overhead in the centre.
		_grove(Vector3(side * 8.35, 0, 14.1), 1.0)
		for spot: Vector3 in [Vector3(4.8,0,5.4), Vector3(5.8,0,-5.2), Vector3(3.65,0,9.2),Vector3(6.4,0,4.4)]:
			var p := Vector3(spot.x * side, 0, spot.z)
			for j in range(26):
				var a: float = _rng.randf_range(0.0, TAU)
				var q := p + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(0.44, 1.51)
				var w: float = _rng.randf_range(0.2, 0.58)
				_cube(q + Vector3.UP * 0.012, Vector3(w, 0.021, w * 0.76), leaf.darkened(_rng.randf_range(0.32, 0.67)))
				if j % 2 == 0:
					_sprig(q, _rng.randf_range(0.42, 1.14))
				if j % 3 == 0:
					_cube(q + Vector3.UP * 0.055, Vector3(w * 0.6, 0.11, w * 0.5), Color(STONE[_layer]).lightened(0.1))
		for j in range(55):
			var p := Vector3(side * _rng.randf_range(1.55, 10.6), 0.014, _rng.randf_range(-10.5, 10.5))
			_cube(p, Vector3(0.115, 0.021, 0.08), Color(["#dbc2f0", "#96bd53", "#f98c44"][_layer]))
		for j in range(4):
			var p := Vector3(2.8 * side, 0.023, 7.5 + j * 1.09)
			_channel(p, Vector2(0.72, 1.09))
		for j in range(6):
			_channel(Vector3(10.95 * side, 0.023, -7.9 + j * 2.96), Vector2(0.95, 2.96))
		for j in range(6):
			_sprig(Vector3((1.98 + j * 0.4) * side, 1.5, -10.33 + sin(j)), 1.25)
		# Lamps and flowering vines drape from the pillars, away from the path.
		for z: float in [-5.2,5.4]:
			var x: float = (5.8 if z < 0 else 4.8) * side
			var top := Vector3(x, 2.97, z)
			if _layer == 1:
				for i in range(5):
					_vine(top + Vector3(side * 0.49, 0.0, i * 0.2 - 0.34), _rng.randi_range(4, 11))
			elif _layer == 0:
				for i in range(4):
					_sprig(top + Vector3(side * 0.17, -0.11, i * 0.17 - 0.3), 0.85)
			else:
				for i in range(3):
					_cube(top - Vector3.UP * (0.13 * i), Vector3(1.1 - 0.125 * i, 0.08, 1.1 - i * 0.125), trim.darkened(0.22))
	# A stepped eclipse behind the north gate. Green leaves or gilded rays
	# frame it according to the destination.
	var center := Vector3(0, 3.03, -11.65)
	for i in range(80):
		var a: float = TAU * i / 80
		var v := Vector3(cos(a), sin(a), 0.0)
		if v.y < -0.51:
			continue
		_cube(center + v * 2.73, Vector3(0.32, 0.32, 0.25), Color(WALL[_layer]))
		_cube(center + v * 2.74 + Vector3.BACK * 0.15, Vector3(0.23, 0.23, 0.08), trim, true)
		if i % 4 == 0:
			for n in range(4 if _layer == 2 else 2):
				_cube(center + v * (3.05 + n * 0.16), Vector3(0.19, 0.19, 0.16), trim)
			if _layer == 1:
				_vine(center + v * 2.77, 4)
	aura(self, center + Vector3.UP * 1.55, Vector2(9, 8), Color(trim, 0.24))
	# Inlaid, stepped compass around the first time crystal.
	for row in range(-15, 16):
		for col in range(-15, 16):
			var radius: float = Vector2(row, col).length()
			if absf(radius - 12.0) < 0.5 or (absf(radius - 10.0) < 0.45 and (absi(row) < 5 or absi(col) < 5)):
				_cube(Vector3(col * 0.125, 0.026, 3.6 + row * 0.125), Vector3(0.126, 0.012, 0.126), trim.darkened(0.36))
	_drift()


func _channel(pos: Vector3, width: Vector2) -> void:
	var stream := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = width
	stream.mesh = mesh
	stream.material_override = _river
	stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stream.position = pos
	add_child(stream)
	for sign_x: float in [-1.0,1.0]:
		_cube(pos + Vector3.RIGHT * width.x * sign_x * 0.5, Vector3(0.104, 0.075, width.y), Color(WALL[_layer]))
	if _layer == 1:
		_cube(pos + Vector3.UP * 0.04, Vector3(0.47, 0.055, 0.48), Color("#609646"))
		_sprig(pos + Vector3.UP * 0.065, 0.65)
	elif _layer == 2:
		for i in range(3):
			_cube(pos + Vector3.FORWARD * (i - 1) * width.y * 0.31, Vector3(width.x, 0.099, 0.084), Color("#36273b"))


func _drift() -> void:
	var dust := CPUParticles3D.new()
	dust.name = "PetalFall"
	dust.amount = 92
	dust.lifetime = 6.5
	dust.preprocess = 5.5
	dust.position = Vector3(-2, 6, -2)
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(14, 0.8, 14)
	dust.direction = Vector3(0.7, -0.96, 0.34)
	dust.spread = 18
	dust.initial_velocity_min = 0.61
	dust.initial_velocity_max = 1.05
	dust.angular_velocity_max = 175.0
	dust.angular_velocity_min = -160.0
	dust.gravity = Vector3(0.09,-0.19,0.0)
	var petal := BoxMesh.new()
	petal.size = Vector3(0.106, 0.04, 0.077)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(["#ffd5f1", "#d1f27c", "#ff9043"][_layer])
	petal.material = mat
	dust.mesh = petal
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dust)


func _lantern(p: Vector3) -> void:
	var h: float = _rng.randf_range(0.9, 2.8)
	_cube(p + Vector3.UP * h * 0.5, Vector3(1.3, h, 1.3), Color(WALL[_layer]))
	_cube(p + Vector3.UP * h, Vector3(1.6, 0.24, 1.6), Color(STONE[_layer]))
	_cube(p + Vector3.UP * (h + 0.54), Vector3(0.57, 0.84, 0.57), Color(PETAL[_layer]), true)
	_cube(p + Vector3.UP * (h + 1.0), Vector3(0.96, 0.17, 0.96), Color(WALL[_layer]))
	_cube(p + Vector3.UP * (h + 1.2), Vector3(0.55, 0.24, 0.55), Color(STONE[_layer]))
	aura(self, p + Vector3.UP * (h + 0.55) + Vector3(0, 0.25, 0.38), Vector2(2.9, 2.9), Color(Color(PETAL[_layer]), 0.22))


func _moat() -> void:
	var lake := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(90, 90)
	lake.mesh = mesh
	var water := ShaderMaterial.new()
	water.shader = preload("res://shaders/moat.gdshader")
	water.set_shader_parameter("depth_color", Color(WALL[_layer]).darkened(0.3))
	water.set_shader_parameter("foam_color", Color(PETAL[_layer]))
	lake.material_override = water
	lake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lake.position.y = -0.36
	add_child(lake)


func _batch(label: String, mesh: Mesh, transforms: Array[Transform3D], colors: Array[Color], luminous: bool) -> void:
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_colors = true
	instances.mesh = mesh
	instances.instance_count = transforms.size()
	for i in range(transforms.size()):
		instances.set_instance_transform(i, transforms[i])
		instances.set_instance_color(i, colors[i].srgb_to_linear() if not luminous else colors[i])
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = instances
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = false
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.roughness = 0.74
	if luminous:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.material_override = mat
	add_child(node)


# Shallow chamfer catches light at the step edge, without raising the playable surface.
func _slab_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[PackedVector3Array] = []
	for band in range(3):
		var r: float = 0.466 if band == 0 else 0.5
		var y: float = [0.0, -0.055, -0.19][band]
		var m: float = r - 0.043
		rings.append(PackedVector3Array([Vector3(-m,y,-r),Vector3(m,y,-r),Vector3(r,y,-m),Vector3(r,y,m),
			Vector3(m,y,r),Vector3(-m,y,r),Vector3(-r,y,m),Vector3(-r,y,-m)]))
	for i in range(8):
		var j: int = (i + 1) % 8
		_face(surface, Vector3.ZERO, rings[0][i], rings[0][j])
		for band in range(2):
			var a: PackedVector3Array = rings[band]
			var b: PackedVector3Array = rings[band + 1]
			_face(surface, a[i], b[i], b[j])
			_face(surface, a[i], b[j], a[j])
	surface.index()
	return surface.commit()


func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.set_normal((c - a).cross(b - a).normalized())
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
