extends SubViewport

## Prologue and finale share the same harbour. Island introductions retain
## their illustrated hints, staged as a paper theatre over the moving sea.
const Model := preload("res://scripts/ui/harbour_model.gd")
const Tide := preload("res://shaders/keeper_tide.gdshader")
const BEACON := preload("res://assets/models/sunwake_beacon.glb")
const KITTEN := preload("res://assets/models/sprout_toy.glb")
const GOLD := Color("#ffb862")
const ICE := Color("#75faff")
const DECK := 0.85
const NIGHT := Color("#122343")
const JADE := Color("#32808d")
const BRASS := Color("#d97945")
const RIM := Color("#deb587")

var eye := Camera3D.new()
var cat: Node3D
var mum: Node3D
var boat: Node3D
var bow: Node3D
var lantern: Node3D
var glass: Node3D
var blaze: Node3D
var water_shadow: Node3D
var star: Node3D
var _sky := ShaderMaterial.new()
var _sea := ShaderMaterial.new()
var _haze := StandardMaterial3D.new()
var _lamps: Array[Node3D] = []
var _embers: Array[Node3D] = []
var _cube := BoxMesh.new()
var _paints := {}
var _quay := Node3D.new()
var _home := Node3D.new()


func _ready() -> void:
	own_world_3d = true
	gui_disable_input = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	name = "KeeperHarbour"
	add_child(eye)
	eye.current = true
	eye.fov = 38.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = NIGHT
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#91b9dc")
	env.ambient_light_energy = 0.55
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 0.92
	env.glow_intensity = 0.68
	eye.environment = env
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-40, -146, 0)
	moon.light_energy = 1.6
	moon.light_color = Color("#adf4ff")
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 23
	add_child(moon)
	_sky.shader = Tide
	_sea.shader = Tide
	_sea.set_shader_parameter("water", true)
	var horizon := QuadMesh.new()
	horizon.size = Vector2(600, 120)
	_mesh(self, horizon, _sky, Vector3(0, 0, -70)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ocean := PlaneMesh.new()
	ocean.size = Vector2(600, 80)
	_mesh(self, ocean, _sea, Vector3(0, 0, -30)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_seaway()
	add_child(_home)
	_home.add_child(_quay)
	_quay.position.y = DECK
	_build_quay()
	_cast()


func _mesh(parent: Node, model: Mesh, paint: Material, p: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = model
	node.material_override = paint
	parent.add_child(node)
	node.position = p
	return node


func _box(parent: Node, pos: Vector3, dims: Vector3, tint: Color, lit := false) -> MeshInstance3D:
	var key := tint.to_html() + str(lit)
	if not _paints.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint
		mat.roughness = 0.46
		if lit:
			mat.emission_enabled = true
			mat.emission = tint
			mat.emission_energy_multiplier = 1.82
		_paints[key] = mat
	var node := _mesh(parent, _cube, _paints[key], pos)
	node.scale = dims
	return node


func _light(parent: Node, p: Vector3, tint: Color, energy: float, radius: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = tint
	light.light_energy = energy
	light.omni_range = radius
	parent.add_child(light)
	light.position = p


func _seaway() -> void:
	_haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_haze.vertex_color_use_as_albedo = true
	_haze.vertex_color_is_srgb = true
	_haze.cull_mode = BaseMaterial3D.CULL_DISABLED
	_haze.albedo_color = Color("#6790b4")
	for i in GameData.islands.size():
		var info := GameData.get_island(i)
		var model := Model.new().island(int(info.previous_id), info)
		var p := Vector3((i - 4) * 6.45, 0.41, -19.0 + cos(i * 3.7) * 5.0)
		var island := _mesh(self, model, _haze, p)
		island.scale = Vector3(0.061, 0.10, 0.06)
		island.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if i == 0:
			var lighthouse := BEACON.instantiate() as Node3D
			island.add_child(lighthouse)
			lighthouse.position = Model.BEACON_BASE
		var point := p + Model.LAMP * island.scale + Vector3(0, 0.35, 0.28)
		_lamps.append(_box(self, point, Vector3(0.28, 0.34, 0.4), GOLD, true))
		_embers.append(_box(self, point, Vector3(0.27, 0.5, 0.27), Color("#ff4826"), true))
	var sail := _haze.duplicate() as StandardMaterial3D
	sail.albedo_color = Color("#abc3db")
	boat = _mesh(self, Model.new().boat(), sail, Vector3.ZERO)
	boat.scale = Vector3.ONE * 0.16
	bow = _box(boat, Model.MAST_LAMP, Vector3.ONE * 1.41, GOLD, true)


func _build_quay() -> void:
	for i in range(-4, 14):
		var x := (i + 0.5) * 0.68
		var paint := Color("#56647b").lerp(Color("#313655"), fposmod(i * 0.382, 1.0))
		_box(_quay, Vector3(x, -0.088, 0), Vector3(0.665, 0.176, 2.32), paint)
		_box(_quay, Vector3(x, -0.048, 1.165), Vector3(0.65, 0.04, 0.02), RIM)
		if i % 2 == 0:
			_box(_quay, Vector3(x, -0.66, 0.89), Vector3(0.27, 1.12, 0.26), NIGHT)
			_box(_quay, Vector3(x, -0.34, 0.89), Vector3(0.3, 0.08, 0.31), BRASS)
	_box(_quay, Vector3(3.4, -0.24, 0.98), Vector3(12.24, 0.14, 0.28), NIGHT)
	# Pagoda housing, inlaid lintel and overhanging eaves.
	var tower := Node3D.new()
	_quay.add_child(tower)
	tower.position = Vector3(4.45, 0, -0.85)
	tower.rotation.y = -0.33
	_box(tower, Vector3(0, 1, 0), Vector3(1.1, 2, 1.1), NIGHT)
	for i in 5:
		_box(tower, Vector3(0, 0.16 + i * 0.46, 0), Vector3(1.18, 0.07, 1.18), JADE)
	for x: int in [-1, 1]:
		for z: int in [-1, 1]:
			_box(tower, Vector3(0.56 * x, 2.47, 0.56 * z), Vector3(0.1, 1.06, 0.1), BRASS)
	lantern = _box(tower, Vector3(0, 2.46, 0), Vector3(0.73, 0.81, 0.73), GOLD, true)
	_light(lantern, Vector3(-0.66, 0, 0.84), GOLD, 2.1, 5.0)
	for i in 6:
		var w := 1.98 - 0.27 * i
		_box(tower, Vector3(0, 3.04 + 0.15 * i, 0), Vector3(w, 0.15, w), RIM if i == 0 else JADE.darkened(i * 0.08))
	_box(tower, Vector3(0, 4.03, 0), Vector3(0.17, 0.43, 0.17), GOLD)
	_light(_home, Vector3(2.3, 2.9, 2.2), Color("#ffd4b4"), 0.6, 5.1)


func _kitten(name_tag: String, size_factor: float) -> Node3D:
	var toy := KITTEN.instantiate() as Node3D
	_home.add_child(toy)
	toy.name = name_tag
	toy.scale = Vector3.ONE * size_factor
	# The gameplay rig looks up at a steep board camera. Rotate the upper
	# body around its collar for an eye-level lens, leaving feet on the planks.
	var pivot := Vector3.UP * 0.725
	var adjust := Basis(Vector3.RIGHT, deg_to_rad(42.0))
	for part: Node3D in toy.get_children():
		if not part.name.begins_with("Foot"):
			part.position = pivot + adjust * (part.position - pivot)
			part.basis = adjust * part.basis
		else:
			part.position.z = 0.048
	var coat := ShaderMaterial.new()
	coat.shader = preload("res://shaders/kitten.gdshader")
	for piece: MeshInstance3D in toy.find_children("*","MeshInstance3D", true, false):
		piece.material_override = coat
	return toy


func _cast() -> void:
	cat = _kitten("Moonkeeper", 1.47)
	mum = _kitten("Homecoming", 1.72)
	_box(mum, Vector3(0, 0.385, 0.069), Vector3(0.52, 0.091, 0.42), Color("#e84343"))
	_box(mum, Vector3(-0.21, 0.27, 0.17), Vector3(0.105, 0.26, 0.08), Color("#ff8054"))
	star = _box(_home, Vector3.ZERO, Vector3.ONE * 0.36, Color("#fff3bc"), true)
	glass = Node3D.new()
	_home.add_child(glass)
	glass.position = Vector3(-1.90, DECK, 0)
	var body := ShaderMaterial.new()
	body.shader = preload("res://shaders/enamel.gdshader")
	body.set_shader_parameter("water", true)
	var rows := BoardRenderer3D.WATER_RUNE
	var mark := Image.create(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] != ".":
				mark.set_pixel(x, y, Color.WHITE if rows[y][x] == "1" else JADE)
	body.set_shader_parameter("sigil", ImageTexture.create_from_image(mark))
	_mesh(glass, TabletopMesh.piece(true), body, Vector3.ZERO).scale = Vector3.ONE * 1.12
	_light(glass, Vector3(0.5, 0.85, 0.69), ICE, 1.36, 3.8)
	blaze = Node3D.new()
	_home.add_child(blaze)
	blaze.position = Vector3(0.60, DECK, 0)
	for i in range(-3, 4):
		var h := 0.99 - 0.18 * absf(i) + 0.19 * (i % 2)
		_box(blaze, Vector3(i * 0.132, h * 0.5, 0), Vector3(0.139, h, 0.41), Color("#ff4822"), true)
		_box(blaze, Vector3(i * 0.132, h * 0.22, 0.22), Vector3(0.139, h * 0.44, 0.1), GOLD, true)
	_light(blaze, Vector3(0.1, 0.7, 0.45), Color("#ff7334"), 1.3, 3.3)
	water_shadow = _box(_home, Vector3(0, DECK + 0.025, 0.08), Vector3.ONE, ICE, true)


func _dance(actor: Node3D, x: float, beat: float, t: float) -> void:
	actor.position = Vector3(x + 0.08 * beat, DECK + 0.095 * absf(beat), 0.01)
	actor.rotation = Vector3(0, -0.24 if actor == cat else 0.24, -0.075 * beat)
	var head := actor.get_node("Head") as Node3D
	head.rotation.z = -0.09 * beat + 0.046 * sin(2.1 * t)
	var eyes := actor.get_node("Head/Eyes") as Node3D
	eyes.scale.y = 0.075 + 0.925 * smoothstep(0.01, 0.11, absf(fposmod(t, 4.3) - 2.2))
	var tail := actor.get_node("Tail") as Node3D
	tail.rotation.z = sin(t * 2.8) * 0.23
	for side in ["L","R"]:
		var hand := actor.get_node("Hand" + side) as Node3D
		var foot := actor.get_node("Foot" + side) as Node3D
		var lift := maxf(0, beat if side == "L" else -beat)
		hand.position.y = 0.485 + 0.27 * lift
		hand.rotation.z = lift * (-0.8 if side == "L" else 0.8)
		foot.position.y = 0.076 + 0.055 * lift


func _lighting(t: float, page: int, island: int, lit: Array[bool]) -> void:
	var dusk := 0.0
	if page == 1:
		dusk = smoothstep(0.72, 1.28, t)
	elif page == 2:
		dusk = 1.0
	elif page == 3:
		dusk = 1.0 - 0.58 * smoothstep(0.6, 1.6, t)
	var tint := Color("#407f9b").lerp(Color("#b46870"), dusk)
	if island >= 0:
		tint = Color(GameData.get_island(island).mist)
	elif page == 5:
		tint = Color("#db967f")
	for mat: ShaderMaterial in [_sky, _sea]:
		mat.set_shader_parameter("mist", tint)
		mat.set_shader_parameter("seconds", t if GameData.prefs.ambient else 0.0)
		mat.set_shader_parameter("frost", island == 8)
	_sky.set_shader_parameter("aurora", 1.0 if island == 6 else 0.0)
	_sky.set_shader_parameter("phase", 0.12 if page in [1, 2] else (1.0 if page != 3 else smoothstep(0.1, 1.2, t)))
	for i in _lamps.size():
		var on := dusk < 0.33
		if island >= 0:
			on = lit[i] or (i == island and page == 1)
		_lamps[i].visible = on
		_embers[i].visible = not on and island < 0
		_embers[i].scale.y = 0.54 + 0.25 * sin(t * 7.8 + i)
	lantern.visible = dusk < 0.45 or (page == 3 and t > 0.86)


func frame(t: float, page: int, island: int, lit: Array[bool], still: bool) -> void:
	_home.visible = island < 0
	var close_up := island < 0 and page in [2, 3]
	var drift := smoothstep(0.0, 3.0, t) if GameData.prefs.ambient else 0.5
	eye.environment.glow_enabled = bool(GameData.prefs.ambient)
	var z := 10.65 if not close_up else 9.44
	# Protect the tower and boat on 4:3 screens.
	eye.fov = lerpf(46.0, 38.0, smoothstep(1.33, 1.72, float(size.x) / size.y))
	# Snug crop on the crystal while the white cat learns how the light works.
	eye.position = Vector3(0.3 - 0.50 * drift, 3.82 + 0.07 * drift, z - 0.23 * drift)
	eye.look_at(Vector3(0, 1.82, 0))
	_lighting(t, page, island, lit)
	var arrived := 1.0 if page == 5 else (smoothstep(0.25, 2.4, t) if page == 4 else 0.0)
	boat.position = Vector3(lerpf(-6.55, -3.11, arrived), 0.055 + 0.048 * sin(t * 1.94), lerpf(-5.9, -2.65, arrived))
	boat.rotation = Vector3(0, 0.31, 0.046 * sin(t * 1.82))
	var blink := page == 4 and ((t > 0.34 and t < 0.63) or t > 1.06)
	bow.visible = island >= 0 or page in [0, 5] or (page == 3 and t > 0.86) or blink
	var point := eye.unproject_position(bow.global_position)
	_sea.set_shader_parameter("lamp", Vector2(point.x - 0.5 * size.x, point.y + size.y * 0.068) / size.y)
	_sea.set_shader_parameter("glow", 1.0 if bow.visible else 0.0)
	if island < 0:
		var fall := smoothstep(0.0, 1.08, t)
		star.visible = page == 1 and fall < 0.99
		star.position = Vector3(-5, 10, -16).lerp(Vector3(5.6, 1.75, -16.0), fall)
		mum.visible = page == 5
		var beat := sin(t * 5.0) if page in [0, 3, 5] and not still else 0.0
		_dance(cat, 2.30, beat, t)
		_dance(mum, 0.45, -beat, t)
		glass.visible = close_up
		glass.rotation.y = 0.31 + 0.075 * sin(t * 2.3)
		var f := 0.0 if page == 2 else smoothstep(0.0, 0.81, t)
		water_shadow.visible = close_up
		var reach := 1.08 + 1.42 * f
		water_shadow.scale = Vector3(0.87, 0.032, 0.72)
		water_shadow.position.x = glass.position.x + reach
		blaze.visible = close_up and f < 0.98
		blaze.scale.y = (1.0 - smoothstep(0.75, 1.0, f)) * (1.0 + 0.12 * sin(9.0 * t)) + 0.002
	render_target_update_mode = SubViewport.UPDATE_ONCE
