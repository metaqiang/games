extends SubViewport

## A transparent, isolated orthographic scene sandwiched between the currents
## and the names. The same projection is used for controller and pointer input.
const Grid := preload("res://scripts/world/district_lights.gd")
const Model := preload("res://scripts/ui/lantern_island.gd")
const Trail := preload("res://scripts/ui/lantern_trail.gd")
const LANTERN := preload("res://assets/models/quay_lantern.glb")
const LENS := Model.SUMMIT + Vector3(0, 12.9, 3.1)
const BEACON := preload("res://assets/models/sunwake_beacon.glb")
const SLATE := preload("res://shaders/moon_slate.gdshader")
const OVERVIEW := 0.92
const CLOSE := 4.82

var eye := Camera3D.new()
var shores: Array[MeshInstance3D] = []
var _mill_port := -1
var _mill: MeshInstance3D
var _boat: MeshInstance3D
var _moon := StandardMaterial3D.new()
var _focus: Array[float] = []
var _last_clock := -1.0
var _fade_step := 1.0


enum Lamp { SHUT, OPEN, LIT }
var lamps: Array[MeshInstance3D] = []
var _variants: Array[ArrayMesh] = []
var _crowns: Array[MeshInstance3D] = []
var _marks: Array[ArrayMesh] = []
var _landings: Array[ShaderMaterial] = []
# Lock, open prism and lit lantern have the same meaning on every coast.
const PAVING := [Color("#435779"), Color("#74d4e9"), Color("#f0b565")]
var keeper := SproutActor.new()
var _tiles := Node3D.new()
var _tile_island := -1
var _shadow: MeshInstance3D


func build(islands: Array[Dictionary], charts: Array[Trail]) -> void:
	name = "Archipelago"
	own_world_3d = true
	transparent_bg = true
	render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	gui_disable_input = true
	eye.name = "ChartCamera"
	eye.projection = Camera3D.PROJECTION_ORTHOGONAL
	eye.far = 3200.0
	add_child(eye)
	eye.current = true
	_moon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_moon.vertex_color_use_as_albedo = true
	_moon.vertex_color_is_srgb = true
	_moon.cull_mode = BaseMaterial3D.CULL_DISABLED
	for id in islands.size():
		# The coast, landmark and wildlife follow the island when it moves.
		var model_id := int(islands[id].previous_id)
		var model := Model.new()
		var port := _piece(model.landscape(model_id, islands[id], charts[id]), "Harbour%d" % (id + 1))
		var paint := _moon.duplicate() as StandardMaterial3D
		paint.emission = Grid.DEEP[model_id].lerp(Grid.SHALLOWS[model_id], 0.12)
		port.material_override = paint
		shores.append(port)
		_focus.append(0.0)
		if model_id == 4:
			_mill_port = id
	# glTF stores linear vertex colours. The other islands use sRGB palette values.
	var beacon := BEACON.instantiate() as Node3D
	beacon.name = "Beacon"
	shores[0].add_child(beacon)
	beacon.position = Model.SUMMIT
	var lens := beacon.get_node("SunwakeBeacon") as MeshInstance3D
	var enamel := _moon.duplicate() as StandardMaterial3D
	enamel.vertex_color_is_srgb = false
	lens.material_override = enamel
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mill = _piece(Model.new().windmill(), "Sails")
	_boat = _piece(Model.new().boat(), "Homeward")
	_tiles.name = "Walkway"
	add_child(_tiles)
	_build_lamps()
	_shadow = _piece(Model.new().paw_shadow(), "CatShadow")
	_shadow.visible = false
	var shade := _moon.duplicate() as StandardMaterial3D
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.albedo_color = Color(1.0, 1.0, 1.0, 0.52)
	_shadow.material_override = shade
	keeper.name = "Keeper"
	keeper.visible = false
	add_child(keeper)
	# The map's light is baked into the terrain. Apply soft moonlight to
	# the same articulated cat as the puzzles, in its own isolated world.
	eye.environment = Environment.new()
	eye.environment.background_mode = Environment.BG_COLOR
	eye.environment.background_color = Color.TRANSPARENT
	eye.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	eye.environment.ambient_light_color = Color("#c0d6ff")
	eye.environment.ambient_light_energy = 0.45
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-52, -28, 0)
	fill.light_color = Color("#edf4ff")
	fill.light_energy = 1.09
	fill.light_specular = 0.38
	add_child(fill)


func _build_lamps() -> void:
	var source := LANTERN.instantiate() as Node3D
	var lens := source.find_child("QuayLantern", true, false) as MeshInstance3D
	# Match the reserved pane colours of the Blender quay lantern. Only
	# cleared stops have a burning wick. Open stops show clear blue glass.
	for state: int in [Lamp.SHUT, Lamp.OPEN, Lamp.LIT]:
		var data := lens.mesh.surface_get_arrays(0)
		var colours: PackedColorArray = data[Mesh.ARRAY_COLOR]
		for j in colours.size():
			var paint := colours[j]
			if paint.r >= 0.9:
				if state == Lamp.SHUT:
					paint = Color("#223555").lerp(Color("#466187"), paint.g).srgb_to_linear()
				elif state == Lamp.OPEN:
					paint = Color("#398ba6").lerp(Color("#adfff3"), paint.g).srgb_to_linear()
			elif state != Lamp.LIT:
				paint = paint.lerp(Color("#162747").srgb_to_linear(), 0.69 if state == Lamp.SHUT else 0.18)
			colours[j] = paint.linear_to_srgb()
		data[Mesh.ARRAY_COLOR] = colours
		var variant := ArrayMesh.new()
		variant.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		_variants.append(variant)
	source.free()
	# Shutter, unlit prism, burning beacon. The shapes must still read in
	# greyscale, without relying on the warm / cool paving or animation.
	_marks.resize(3)
	_marks[Lamp.SHUT] = Model.new().finial([
		"..00000..", ".0211120.", ".0100010.", ".0100010.", "011111110",
		"012222210", "012202210", "012202210", "022222220", ".0000000."
	], ["#101f37", "#b5c4d4", "#8494ab"])
	_marks[Lamp.OPEN] = Model.new().finial([
		"....0....", "...010...", "..01210..", ".012.210.", "012...210",
		".012.210.", "..01210..", "...010...", "....0...."
	], ["#1ba1b4", "#b0ffff", "#70e7eb"])
	_marks[Lamp.LIT] = Model.new().finial([
		"....0....", "...01....", "...011...", ".0.0110..", ".1012100.",
		"011121010", "011222110", "011232110", ".1223221.", "..12221..", "...111..."
	], ["#ff913d", "#ffcc56", "#fff0a1", "#ffffff"])
	for i in GameData.PER_ISLAND:
		var lamp := _piece(_variants[Lamp.SHUT], "SeaLantern%d" % (i + 1))
		lamp.scale = Vector3(2.84, 3.70, 2.84)
		lamp.rotation.y = -0.18
		lamp.visible = false
		lamps.append(lamp)
		var crown := _piece(_marks[Lamp.SHUT], "LanternGlass%d" % (i + 1))
		crown.visible = false
		_crowns.append(crown)


# Reuse the model, surface textures and strata from the puzzle boards.
# Only the island under the close camera needs a full set of tiles.
func _lay_tiles(id: int, trail: Trail) -> void:
	for child in _tiles.get_children():
		child.hide()
		child.queue_free()
	_tile_island = id
	_landings.resize(GameData.PER_ISLAND)
	var district := int(GameData.get_island(id).previous_id)
	var rock := Grid.STONE[district].lerp(Grid.BUS[district], 0.10).lightened(0.12)
	var base := StandardMaterial3D.new()
	base.albedo_color = Grid.DEEP[district].lerp(rock, 0.23)
	var trim := StandardMaterial3D.new()
	trim.albedo_color = Grid.DEEP[district].lerp(rock, 0.45)
	var slab := TabletopMesh.slate()
	for cell: Vector2i in trail.cells:
		if trail.destination(cell) >= 0:
			continue # The timber deck belongs to the harbour mesh.
		var at := trail.cells[cell]
		var top := ShaderMaterial.new()
		top.shader = SLATE
		top.set_shader_parameter("slate", BoardRenderer3D._slate_texture(posmod(cell.x * 3 + cell.y + id, 8), false))
		var level := trail.station(cell)
		if level >= 0:
			_landings[level - trail.first] = top
		else:
			var shade := 0.055 * (1.0 + sin(at.x * 0.15 + at.z * 0.28))
			top.set_shader_parameter("rock", rock.darkened(shade))
		top.set_shader_parameter("miniature", true)
		_stone(at, TabletopMesh.plinth(0.57), base)
		_stone(at + Vector3.DOWN * (0.132 * Trail.TILE), slab, trim, Vector3(1.002, 0.295, 1.002))
		_stone(at, slab, top)


func _stone(at: Vector3, shape: ArrayMesh, surface: Material, factor: Vector3 = Vector3.ONE) -> void:
	var stone := MeshInstance3D.new()
	stone.mesh = shape
	stone.material_override = surface
	stone.position = at
	stone.scale = factor * Trail.TILE
	stone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tiles.add_child(stone)


func light_trail(id: int, trail: Trail, stages: PackedInt32Array, local: bool,
		occupied: int, locked_pulse: float) -> void:
	_tiles.visible = local
	_shadow.visible = local
	var new_tiles := id != _tile_island
	if local:
		if new_tiles:
			_lay_tiles(id, trail)
		_tiles.position = shores[id].position
	for j in lamps.size():
		var lamp := lamps[j]
		var crown := _crowns[j]
		lamp.visible = local
		crown.visible = local
		if not local:
			continue
		var state := stages[j]
		if new_tiles or lamp.mesh != _variants[state]:
			_landings[j].set_shader_parameter("rock", PAVING[state])
			lamp.mesh = _variants[state]
			crown.mesh = _marks[state]
		lamp.position = shores[id].position + trail.stops[j] + Vector3(Trail.LENS.x, 0.36, Trail.LENS.z)
		crown.basis = eye.basis
		match state:
			Lamp.SHUT:
				crown.position = lamp.position + Vector3(0, 3.10, 1.48)
				if occupied == trail.first + j:
					crown.position.x += 0.32 * sin(locked_pulse * TAU * 2.0) * locked_pulse
			Lamp.OPEN:
				crown.position = lamp.position + Vector3.UP * (5.87 + 0.19 * sin(_last_clock * 2.38 + j))
			Lamp.LIT:
				var flicker := 0.078 * sin(_last_clock * 5.2 + j) + 0.043 * sin(_last_clock * 9.2 + j)
				crown.position = lamp.position + Vector3(0.084 * sin(_last_clock * 3.3 + j), 5.48 + flicker, 0)
				crown.scale.y = 1.0 + flicker


static func hop(stride: float) -> float:
	return absf(sin(stride * PI)) * Trail.TILE * 0.19


func walk(id: int, feet: Vector3, stride: float, velocity: Vector3) -> void:
	keeper.visible = true
	keeper.scale = Vector3.ONE * 5.18
	keeper.position = shores[id].position + feet
	keeper.follow_trail(velocity, stride)
	var rise := hop(stride)
	_shadow.position = keeper.position + Vector3(0.16, 0.12 - rise, 0.31)
	_shadow.scale = Vector3.ONE * (1.0 - 0.17 * rise)


func _piece(shape: ArrayMesh, title: String) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	obj.name = title
	obj.mesh = shape
	obj.material_override = _moon
	obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(obj)
	return obj


static func pitch(zoom: float) -> float:
	return deg_to_rad(lerpf(31.0, 44.0, zoom))


static func offset(p: Vector3, unit: float, zoom: float) -> Vector2:
	return Vector2(p.x, p.z * sin(pitch(zoom)) - p.y * cos(pitch(zoom))) * unit


func frame(dim: Vector2i, unit: float, zoom: float, target: Vector2, boat: Vector2, clock: float) -> void:
	# The chart stops its clock for reduced motion. Apply focus immediately then.
	_fade_step = minf((clock - _last_clock) * 6.0, 1.0) if clock > _last_clock else 1.0
	_last_clock = clock
	if size != dim:
		size = dim
	eye.size = float(dim.y) / unit
	eye.rotation.x = -pitch(zoom)
	eye.position = eye.basis.z * 1500.0 + _on_deck(target, unit, zoom)
	_boat.position = _on_deck(boat + target - Vector2(dim) * 0.5, unit, zoom)
	_boat.rotation = Vector3(0.0, 0.32, sin(clock * 1.5) * 0.042)
	_boat.scale = Vector3.ONE * lerpf(1.35, 0.52, zoom)
	_mill.rotation.z = 0.5 + clock * 0.43


func bow() -> Vector2:
	return eye.unproject_position(_boat.to_global(Model.MAST_LAMP))


func _on_deck(p: Vector2, unit: float, zoom: float) -> Vector3:
	return Vector3(p.x, 0.0, p.y / sin(pitch(zoom))) / unit


func place(id: int, pos: Vector2, unit: float, zoom: float, visible_port: bool, unlocked: bool, selected: bool) -> void:
	var obj := shores[id]
	obj.visible = visible_port
	obj.position = _on_deck(pos, unit, zoom)
	_focus[id] = move_toward(_focus[id], float(selected), _fade_step)
	var paint := obj.material_override as StandardMaterial3D
	var tint := Color("#e1eafa").lerp(Color.WHITE, _focus[id])
	if not unlocked:
		tint = Color("#98abc9").lerp(Color("#c6d3e9"), _focus[id])
	if paint.albedo_color != tint:
		paint.albedo_color = tint
	if paint.emission_enabled == unlocked:
		paint.emission_enabled = not unlocked
	if id == _mill_port:
		_mill.visible = visible_port
		_mill.position = obj.position + Model.HUB + Model.SUMMIT - Model.BEACON_BASE
		_mill.material_override = obj.material_override
