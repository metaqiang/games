class_name SkyKeep
extends Node3D

## A miniature, non-playable keep. The wings use the first room's real layout roll.
## A different RNG drives the silhouettes without consuming any gameplay rolls.
const ROCK := ["#20203d", "#353355", "#464065", "#302d51"]
const STONE := ["#727895", "#85839c", "#676d91", "#797b94"]
const LEAF := ["#258780", "#509b65", "#bc6346", "#9a4767"]
const TRIM := "#eab259"
const NIGHT := "#242443"
const FIRE := "#ffae43"
const BLUE := "#36eddf"
var _rng := RandomNumberGenerator.new()
var _boxes: Array[Transform3D] = []
var _colors: Array[Color] = []
var _pivot: Node3D
var _gate: OmniLight3D
var _stone: Node3D
var _flags: Array[Node3D] = []
var _foam: Array[Node3D] = []
var _roof: String
var _banner: String
var _leaves: String
var _time: float = 0
var _drop: float = 0
var _selection: int = 0
var _facing: float = 0
var _seed: int = -1


func _ready() -> void:
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 18.5
	camera.position = Vector3(12, 14.5, 23.5)
	add_child(camera)
	camera.look_at(Vector3(0, 2.25, 0))
	camera.current = true
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.TRANSPARENT
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#b2b6ff")
	env.ambient_light_energy = 0.74
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.64
	sun.light_color = Color("#ffcd8e")
	sun.rotation_degrees = Vector3(-32, -43, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 55
	sun.shadow_normal_bias = 0.8
	add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color("#ff9355")
	rim.light_energy = 2.45
	rim.rotation_degrees = Vector3(-18, 134, 0)
	add_child(rim)
	_stone = Node3D.new()
	add_child(_stone)
	generate()


func _c(x: float, y: float, z: float, w: float, h: float, d: float, hex: String) -> void:
	_boxes.append(Transform3D(Basis.from_scale(Vector3(w, h, d)), Vector3(x, y, z)))
	_colors.append(Color(hex).srgb_to_linear())


func _emit(root: Node3D, lit: bool = false) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = BoxMesh.new()
	batch.instance_count = _boxes.size()
	for i in range(_boxes.size()):
		batch.set_instance_transform(i, _boxes[i])
		batch.set_instance_color(i, _colors[i])
	var scene := MultiMeshInstance3D.new()
	scene.multimesh = batch
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.roughness = 0.84
	if lit:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		scene.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene.material_override = mat
	root.add_child(scene)
	_boxes.clear()
	_colors.clear()


func _new_part(pos: Vector3) -> Node3D:
	var part := Node3D.new()
	part.position = pos
	_stone.add_child(part)
	return part


func _point(pos: Vector3, color: Color, strength: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.light_color = color
	lamp.light_energy = strength
	lamp.omni_range = 3.5
	lamp.position = pos
	_stone.add_child(lamp)
	return lamp


func generate() -> void:
	if _seed == GameState.run_seed_int:
		return
	_seed = GameState.run_seed_int
	_rng.seed = _seed
	_drop = 1.0
	for child in _stone.get_children():
		_stone.remove_child(child)
		child.queue_free()
	_flags.clear()
	_foam.clear()
	_roof = ["#214076", "#155665", "#753458", "#343474"][_rng.randi_range(0, 3)]
	_banner = ["#ed4643", "#d33956", "#ef7825"][_rng.randi_range(0, 2)]
	_leaves = LEAF[_rng.randi_range(0, 3)]
	var layout: int = GameState.layout_for(1)
	_island()
	# Stagger the wings in the same direction as the two jump platforms.
	var left: float = [0.0, 1.2, -0.9][layout]
	var right: float = [0.0, -1.0, 0.85][layout]
	_tower(-3.72, left, 3.85 + _rng.randf_range(0.0, 1.4), 2.05, true)
	_tower(3.72, right, 3.85 + _rng.randf_range(0.0, 1.2), 2.05, true)
	_tower(-1.94, -2.3, 5.45 + _rng.randf_range(0.0, 1.0), 1.7, true)
	_tower(2.08, -2.4, 5.2 + _rng.randf_range(0.0, 1.0), 1.7, true)
	_tower(0.0, -1.28, 6.55, 2.7, true)
	_tower(2.98, 2.73, 2.46, 1.52, false)
	_tower(-2.98, 2.73, 2.46, 1.52, false)
	_gatehouse()
	_water()
	_bridge()
	var knight := (preload("res://assets/models/hero_knight.glb") as PackedScene).instantiate() as Node3D
	knight.position = Vector3(0.16, 0.06, 6.68)
	knight.rotation.y = PI + 0.28
	knight.scale = Vector3.ONE * 1.18
	_stone.add_child(knight)
	for side: int in [-1, 1]:
		var torch := (preload("res://assets/models/torch_brazier.glb") as PackedScene).instantiate() as Node3D
		torch.position = Vector3(1.52 * side, 0.0, 4.05)
		_stone.add_child(torch)
		_c(1.52*side, 1.46, 4.05, 0.31, 0.4, 0.31, FIRE)
		_c(1.52*side, 1.74, 4.05, 0.14, 0.24, 0.14, "#fff2a5")
		_point(Vector3(1.52*side, 1.62, 4.2), Color(FIRE), 4.0)
		CourtArt.aura(_stone, Vector3(1.52*side,1.6,4.23), Vector2(2,2), Color(1,0.43,0.1,0.5))
	_emit(_stone, true)


func _island() -> void:
	for x in range(-6, 7):
		for z in range(-4, 5):
			var radius: float = Vector2(x / 6.3, z / 4.6).length()
			if radius > 1.01:
				continue
			var h: float = maxf(0.64, (1.18 - radius) * 4.26 + _rng.randf_range(-0.32, 0.9))
			_c(x, -h * 0.5 - 0.1, z, 1, h, 1, ROCK[_rng.randi_range(0, 3)])
			if radius > 0.72:
				_c(x, -0.33, z, 1.02, 0.30, 1.02, "#555378")
				if _rng.randf() > 0.52:
					_c(x, -h - 0.21, z, 0.6, 0.8, 0.62, "#282440")
			var moss: String = "#297164" if _rng.randf() > 0.5 else "#338472"
			_c(x, -0.10, z, 1, 0.20, 1, moss if radius > 0.71 else STONE[_rng.randi_range(0, 3)])
	for i in range(23):
		var p := Vector3(_rng.randf_range(-6.9,6.9), _rng.randf_range(-4.4,-1.5), _rng.randf_range(-2.0,4.0))
		var r: float = _rng.randf_range(0.12, 0.43)
		_c(p.x, p.y, p.z, r, r*1.35, r, ROCK[i % 4])
	for s: int in [-1, 1]:
		for i in range(3):
			var x: float = [5.6, 4.3, 4.4][i] * float(s)
			var z: float = [0, -2.2, 2.16][i]
			var h: float = _rng.randf_range(1.4, 2.7)
			_c(x,h/3,z,0.22,h*0.65,0.22,"#74393a")
			for j in range(4):
				var d: float = (1.25 - j*0.28) * h / 2.2
				_c(x, h * (0.42 + j*0.18), z, d, h*0.22, d, _leaves if j < 3 else "#e0ac50")
		for i in range(11):
			var x: float = s * _rng.randf_range(2.25,4.0)
			_c(x,0.09,3.9 - (absf(x)-2.4)*0.45,0.24,_rng.randf_range(0.2,0.6),0.28,_leaves)
	_c(0, -0.30, 6.95, 3, 0.54, 1.96, "#535375")
	_c(0, -0.065, 6.95, 3.13, 0.25, 2.12, "#9193a3")
	_c(0, -0.82, 6.95, 2.23, 0.7, 1.35, "#282844")
	_c(0, -1.26, 6.95, 1.36, 0.56, 0.99, NIGHT)
	_emit(_stone)


func _tower(x: float, z: float, h: float, w: float, roof: bool) -> void:
	var edge: float = w * 0.5
	_c(x, h/2, z, w, h, w, STONE[_rng.randi_range(0, 3)])
	for band in [0.22, h-0.57, h-0.16]:
		_c(x, band, z, w+0.19, 0.18, w+0.19, "#464561")
	_c(x,h-0.33,z,w+0.12,0.09,w+0.12,TRIM)
	for i in range(14):
		var q: float = _rng.randf_range(0.45,h-0.68)
		var offset: float = _rng.randf_range(-edge+0.21,edge-0.21)
		_c(x+offset,q,z+edge,0.38,0.135,0.044,STONE[_rng.randi_range(0, 3)])
		_c(x+edge,q,z+offset,0.044,0.13,0.38,STONE[_rng.randi_range(0, 3)])
	for j in range(2 if h > 4 else 1):
		var y: float = h - 1.13 - j * 1.54
		_c(x,y,z+edge,0.46,0.90,0.10,NIGHT)
		_c(x+edge,y,z,0.10,0.90,0.46,NIGHT)
		_c(x,y-0.42,z+edge,0.68,0.14,0.28,"#a29b9d")
	if roof:
		for k in range(11):
			var radius: float = (w + 0.6) * pow(1.0-k/11.0,1.35)
			var tint: Color = Color(_roof).lightened(0.12 if k % 4 == 0 else 0.0)
			_c(x,h+0.12+k*w*0.108,z,radius,0.12+w*0.109,radius,tint.to_html(false))
		var top: float = h + w*1.16
		_c(x,top+0.31,z,0.09,0.99,0.09,TRIM)
		_c(x,top+0.81,z,0.18,0.18,0.18,"#ffdb75")
		_emit(_stone)
		var flag := _new_part(Vector3(x, top+0.49, z))
		for i in range(6):
			_c(0.11+i*0.2,sin(i*1.1)*0.065,0,0.20,0.46-i*0.061,0.07,_banner)
		_emit(flag)
		_flags.append(flag)
	else:
		for a in range(-1,2):
			for b in range(-1,2):
				if absi(a) + absi(b) == 2:
					_c(x+a*0.59,h+0.17,z+b*0.59,0.41,0.48,0.41,"#aaa5a5")
		_emit(_stone)
	for j in range(2 if h > 4 else 1):
		var y: float = h - 1.13 - j*1.54
		_c(x,y,z+edge+0.06,0.225,0.59,0.06,"#ffe28c")
		_c(x+edge+0.06,y,z,0.06,0.60,0.225,FIRE)
	_emit(_stone,true)


func _gatehouse() -> void:
	_c(0,1.93,-0.6,6.3,3.85,3.7,"#555374")
	for side: int in [-1,1]:
		_c(4.03*side,1.06,0.49,0.79,2.12,5.4,"#5b5d7c")
		_c(3.42*side,1.03,2.7,1.6,2.06,0.85,"#555978")
		_c(1.71*side,1.51,2.49,1.31,3.02,1.55,"#767694")
		_c(1.7*side,1.85,3.31,0.73,1.69,0.12,_banner)
		_c(1.7*side,0.99,3.32,0.53,0.27,0.14,_banner)
		_c(1.7*side,1.81,3.395,0.36,0.11,0.08,TRIM)
		_c(1.7*side,1.82,3.396,0.11,0.58,0.08,TRIM)
		_c(1.05*side,1,3.2,0.27,2.0,0.4,NIGHT)
		_c(0.9*side,2.15,3.2,0.32,0.46,0.4,NIGHT)
		_c(0.66*side,2.37,3.2,0.46,0.31,0.4,NIGHT)
	_c(0,2.93,2.58,4.85,0.73,1.62,"#86859c")
	_c(0,2.53,3.13,1.19,0.27,0.56,NIGHT)
	_c(0,3.17,2.58,5.01,0.14,1.76,TRIM)
	_c(0,2.89,3.49,0.72,0.67,0.19,"#353150")
	for x in range(-3,4):
		_c(x*0.72,3.47,3.03,0.48,0.51,0.48,"#9e9ba5")
	_emit(_stone)
	_c(0,1.05,2.88,2.16,2.1,0.12,"#169baf")
	_c(0,1.14,2.97,1.66,2.3,0.12,BLUE)
	_c(0,1.21,3.04,0.97,2.42,0.12,"#c1ffdc")
	_c(0,2.9,3.62,0.38,0.37,0.11,"#ffdb6e")
	_emit(_stone,true)
	_gate = _point(Vector3(0,1.40,3.88),Color(BLUE),4.0)
	CourtArt.aura(_stone, Vector3(0,1.4,3.3), Vector2(4,4), Color(0.09,0.96,0.83,0.43))


func _water() -> void:
	for s: int in [-1,1]:
		var x: float = 2.12*s
		_c(x,-1.54,4.48,0.79,3.18,0.18,"#1688a0")
		_c(x,0.02,4.09,0.79,0.12,0.77,"#27b2b5")
		_c(x-0.2,-1.76,4.52,0.17,3.54,0.16,"#32b9be")
		_c(x+0.1,-1.83,4.52,0.12,3.73,0.16,"#278bad")
		_emit(_stone,true)
		for j in range(4):
			var segment := _new_part(Vector3(x+_rng.randf_range(-0.34,0.34),0,4.62))
			_c(0,0,0,0.083,0.43,0.08,"#92efdb")
			_emit(segment, true)
			_foam.append(segment)


func _bridge() -> void:
	_pivot = _new_part(Vector3(0,0.08,3.44))
	_pivot.rotation.x = -1.38
	for i in range(9):
		_c(0,0,0.15+0.286*i,1.78,0.16,0.27,"#b06a41" if i%2==0 else "#91482f")
	for side: int in [-1,1]:
		_c(0.85*side,0.08,1.3,0.12,0.22,2.62,TRIM)
	_emit(_pivot)


func focus_option(index: int) -> void:
	_selection = index


func _process(delta: float) -> void:
	if not is_inside_tree() or _pivot == null:
		return
	_time += delta
	_drop = maxf(0.0, _drop - 2.8*delta)
	_stone.position.y = sin(_time * 1.15)*0.10 + _drop*_drop*0.90
	var aim: float = [0.0, 0.52, -0.34, -0.09][_selection]
	_facing = lerp_angle(_facing, aim, 1.0 - exp(-5.6*delta))
	_stone.rotation.y = _facing + sin(_time*0.52) * 0.055
	_pivot.rotation.x = move_toward(_pivot.rotation.x, 0.0 if _selection == 0 else -1.42, 2.6*delta)
	_gate.light_energy = lerpf(_gate.light_energy, (4.3 if _selection == 0 else 0.35), 1.0-exp(-6.2*delta))
	for i in range(_flags.size()):
		_flags[i].rotation.y = 0.21*sin(_time*4.0+i) - 0.27
	for i in range(_foam.size()):
		_foam[i].position.y = -fposmod(_time*3.6+i*0.83,3.63)
