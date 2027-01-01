class_name IslandLagoon
extends MeshInstance3D

## The orthographic playfield sits on basalt piles in a shallow pool. One
## continuous distance field avoids seams between adjacent submerged stones.
const WATERLINE := -0.39
const DENSITY := 20
const BORDER := 2
const SURFACE := preload("res://shaders/lagoon.gdshader")
const COURT := preload("res://scripts/world/beacon_court.gd")
const CASKET := preload("res://scripts/world/moon_casket.gd")
var _watch := preload("res://scripts/world/harbour_watch.gd").new()
var _quay := MeshInstance3D.new()
var _edging := MeshInstance3D.new()
var _axis := Vector3.ZERO
var _seabed := MeshInstance3D.new()
var _bed_material := StandardMaterial3D.new()
var _rays := MeshInstance3D.new()
var _haze := ShaderMaterial.new()
var _inner_rays := MeshInstance3D.new()
var _inner_haze := ShaderMaterial.new()
var _afterglow: float = 0.0
var _afterglow_target: float = 0.0
var _shrine := MeshInstance3D.new()
var _water := ShaderMaterial.new()
var _time := 0.0
var _initial_fires := 0
var _fires := -1
var _districts: Dictionary[int, Dictionary] = {}
var _field: Image
var _span := Vector2.ZERO
static var _stamp := PackedByteArray()


func _ready() -> void:
	var pool := PlaneMesh.new()
	pool.size = Vector2(64, 64)
	mesh = pool
	position.y = WATERLINE
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_water.shader = SURFACE
	_water.render_priority = -100
	material_override = _water
	# A physical floor sits below even the recessed shrine. Tide variation
	# can expose the shoals, never the transparent viewport clear colour.
	_seabed.name = "DeepWater"
	_seabed.mesh = pool
	_seabed.position.y = -5.65
	_bed_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bed_material.albedo_color = Color("#132025")
	_seabed.material_override = _bed_material
	_seabed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_seabed)
	_init_window(_rays, _haze)
	add_child(_rays)
	_init_window(_inner_rays, _inner_haze)
	_shrine.add_child(_inner_rays)
	_quay.name = "BeaconCourt"
	_quay.position.y = -WATERLINE
	add_child(_quay)
	_quay.add_child(_watch)
	_edging.name = "TurntableRim"
	_edging.position.y = -WATERLINE
	add_child(_edging)
	_shrine.name = "InnerShrine"
	_shrine.visible = false
	add_sibling(_shrine)


# A real volume aligned with the 45-degree key. The case's smaller
# aperture belongs to the lifting case so its silhouette scales with it.
func _init_window(window: MeshInstance3D, mist: ShaderMaterial) -> void:
	window.name = "MoonWindow"
	window.mesh = BoxMesh.new()
	window.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mist.shader = preload("res://shaders/moon_rays.gdshader")
	mist.render_priority = -55
	window.material_override = mist
	window.rotation.x = -PI * 0.25


func _place_window(window: MeshInstance3D, radius: float, size_factor: float) -> void:
	window.scale = Vector3(5.15, 6.58, 1.20) * size_factor
	window.position = Vector3(0.0, 2.555 * size_factor, -radius - 0.455 * size_factor)


# Bake the rounded footprint once. Stamp it into a small R8 mask at level
# load instead of searching all the cells for every fragment every frame.
static func _make_stamp() -> void:
	var side := DENSITY * (2 * BORDER + 1)
	_stamp.resize(side * side)
	for y in side:
		for x in side:
			var q := ((Vector2(x, y) + Vector2(0.5, 0.5)) / DENSITY - Vector2.ONE * 2.5).abs()
			var d := (q - Vector2.ONE * 0.39).max(Vector2.ZERO).length() - 0.085
			_stamp[y * side + x] = clampi(roundi(255.0 * (d + 0.08) / 1.70), 0, 255)


func set_board_bearing(angle: float) -> void:
	if is_equal_approx(_edging.rotation.y, wrapf(angle, -PI, PI)):
		return
	_edging.rotation.y = angle
	_place_edging()


func _place_edging() -> void:
	_edging.position = Vector3.DOWN * WATERLINE - _edging.basis * _axis
	var right := _edging.basis.x
	_water.set_shader_parameter("deck_axis", Vector2(right.x, -right.z))
	_water.set_shader_parameter("deck_center", Vector2(_axis.x, _axis.z))
	if _shrine.mesh != null:
		var metal := _shrine.get_active_material(0) as ShaderMaterial
		metal.set_shader_parameter("winding", _edging.rotation.y * 0.25)


func set_inner_room(inside: bool) -> void:
	_shrine.visible = inside and _shrine.mesh != null
	if inside:
		_inner_haze.set_shader_parameter("visibility", 0.69)
		_shrine.transform = Transform3D.IDENTITY


# One copy per playable layout. The mesh resources, lamp positions and
# distance field survive retries. Movable pieces and board state never do.
func bake_district(room: Dictionary, island: int, level: int, inner: Dictionary) -> void:
	var theme := GameData.get_island(island)
	var stop := posmod(level, GameData.PER_ISLAND)
	var court := COURT.new()
	var quay := court.build(room, theme, stop)
	var masonry := quay.surface_get_material(0) as ShaderMaterial
	masonry.set_shader_parameter("outer_quay", true)
	var halo := quay.surface_get_material(quay.get_surface_count() - 1) as ShaderMaterial
	if halo != masonry:
		halo.set_shader_parameter("outer_quay", true)
	if _stamp.is_empty():
		_make_stamp()
	var w := int(room["w"])
	var h := int(room["h"])
	var size_px := Vector2i(w + 2 * BORDER, h + 2 * BORDER) * DENSITY
	var pixels := PackedByteArray()
	pixels.resize(size_px.x * size_px.y)
	pixels.fill(255)
	var side := DENSITY * (2 * BORDER + 1)
	for i in range(w * h):
		if room["c"][i] == -2:
			continue
		var offset := (floori(float(i) / w) * size_px.x + i % w) * DENSITY
		for y in side:
			var row := offset + y * size_px.x
			var src := y * side
			for x in side:
				if pixels[row + x] > _stamp[src + x]:
					pixels[row + x] = _stamp[src + x]
	var field := Image.create_from_data(size_px.x, size_px.y, false, Image.FORMAT_R8, pixels)
	_districts[level] = {
		"quay": quay, "keeper": court.keeper_pose, "lamps": court.tide_lamps,
		"edging": COURT.new().build(room, theme, stop, true),
		"shrine": CASKET.new().build(inner, theme, stop) if not inner.is_empty() else null,
		"field": field, "shore": ImageTexture.create_from_image(field),
	}


func configure(room: Dictionary, island: int, level: int = 0, inner: Dictionary = {}) -> void:
	_initial_fires = 0
	_fires = -1
	for layer: Dictionary in [room, inner]:
		for value: int in layer.get("c", []):
			if value > 0:
				_initial_fires += 1
	_afterglow_target = 1.0 if not room.get("trace", []).is_empty() else 0.0
	_set_afterglow(_afterglow_target)
	var theme := GameData.get_island(island)
	var stop := posmod(level, GameData.PER_ISLAND)
	if not _districts.has(level):
		bake_district(room, island, level, inner)
	var district_data := _districts[level]
	_quay.mesh = district_data.quay
	_watch.transform = district_data.keeper
	_water.set_shader_parameter("tide_lamps", district_data.lamps)
	_edging.mesh = district_data.edging
	_axis = CameraRig.deck_center(room)
	_shrine.mesh = district_data.shrine
	_place_edging()
	set_inner_room(false)
	light_beacons(0.0)
	_field = district_data.field
	_span = Vector2(_field.get_size()) / DENSITY
	_water.set_shader_parameter("shore", district_data.shore)
	_water.set_shader_parameter("span", _span)
	# Spindrift only where a real gate discharges into the lagoon.
	var mouths := Vector4.ZERO
	for wall_id in 4:
		if COURT.bay_at(stop, int(theme.previous_id), wall_id) == "A":
			mouths[wall_id] = 1.0
	_water.set_shader_parameter("gates", mouths)
	var radius := COURT.sweep_radius(room)
	_water.set_shader_parameter("quay_radius", radius)
	_place_window(_rays, radius, 1.0)
	if not inner.is_empty():
		_place_window(_inner_rays, 0.5 * float(inner.h) + 0.92, 0.78)
	_water.set_shader_parameter("homecoming", 0.0)
	var district := int(theme.previous_id)
	var signal_ink: Color = COURT.Grid.BUS[district]
	_bed_material.albedo_color = COURT.Grid.DEEP[district]
	_water.set_shader_parameter("deep", COURT.Grid.DEEP[district])
	_water.set_shader_parameter("bus", signal_ink)
	_water.set_shader_parameter("relay", COURT.Grid.RELAY[district])
	_water.set_shader_parameter("shallows", COURT.Grid.SHALLOWS[district])
	_water.set_shader_parameter("crest", Color("#cce7ff").lerp(signal_ink, 0.24))
	for light: ShaderMaterial in [_haze, _inner_haze]:
		light.set_shader_parameter("moon_color", Color("#c8e2ff").lerp(signal_ink, 0.25))
		light.set_shader_parameter("memory_window", room.get("trait", "") == "memory")
	visible = true


# The outer quay travels with the shoreline. Once the opening clears the
# case, its wooden case rises from underneath. At the hand-off the
# miniature and full-size geometry have identical screen coordinates.
func set_aperture(anchor: Vector3, extent: float, nested: Transform3D = Transform3D.IDENTITY) -> void:
	if extent == scale.x and is_equal_approx(extent, 1.0):
		return
	_rays.visible = extent < 1.51
	_haze.set_shader_parameter("visibility", 1.0 - smoothstep(1.0, 1.50, extent))
	_inner_haze.set_shader_parameter("visibility", 0.69 * smoothstep(3.8, 6.3, extent))
	scale = Vector3(extent, 1.0, extent)
	position = Vector3(anchor.x * (1.0 - extent), WATERLINE, anchor.z * (1.0 - extent))
	_water.set_shader_parameter("opening", Vector3(anchor.x, anchor.z, (extent - 1.0) / extent))
	if _shrine.mesh != null and extent > 1.0 and nested != Transform3D.IDENTITY:
		var reveal := smoothstep(1.0, 4.0, extent)
		var depth := 4.35 * (1.0 - smoothstep(3.85, 6.4, extent))
		_shrine.visible = reveal > 0.002
		if _shrine.visible:
			# The case stays north-facing as the miniature expands.
			var factor := nested.basis.x.length()
			_shrine.transform = Transform3D(Basis.from_scale(Vector3.ONE * (factor * reveal)),
					nested.origin + Vector3.DOWN * depth * factor)


# Share the clear banner's clock. A reset or undo also restores the old
# light in the same frame, even when the camera was inside a courtyard.
func light_beacons(amount: float) -> void:
	_watch.light_beacons(amount)
	_water.set_shader_parameter("homecoming", amount)
	for wall: MeshInstance3D in [_quay, _shrine]:
		if wall.mesh == null:
			continue
		var stone := wall.get_active_material(0) as ShaderMaterial
		stone.set_shader_parameter("relit", amount)
		var last := wall.get_active_material(wall.mesh.get_surface_count() - 1) as ShaderMaterial
		if last != stone:
			last.set_shader_parameter("relit", amount)


func show_fires(remaining: int) -> void:
	if _fires == remaining or _initial_fires == 0:
		return
	_fires = remaining
	var stone := _quay.get_active_material(0) as ShaderMaterial
	stone.set_shader_parameter("quenched", 1.0 - float(remaining) / _initial_fires)


func show_imprint(held: bool) -> void:
	_afterglow_target = 1.0 if held else 0.0
	if _afterglow != _afterglow_target and (GameData.prefs.reduced or not GameData.prefs.ambient):
		_set_afterglow(_afterglow_target)


func _set_afterglow(value: float) -> void:
	_afterglow = value
	_haze.set_shader_parameter("imprint", value)
	_inner_haze.set_shader_parameter("imprint", value)


func _process(delta: float) -> void:
	if _afterglow != _afterglow_target:
		var duration: float = 0.28 if _afterglow_target > _afterglow else 0.62
		var step: float = delta / duration if GameData.prefs.ambient and not GameData.prefs.reduced else 1.0
		_set_afterglow(move_toward(_afterglow, _afterglow_target, step))
	if (visible or _shrine.visible) and GameData.prefs["ambient"] and not GameData.prefs["reduced"]:
		_time += delta
		_water.set_shader_parameter("phase", _time)
		# Both finishes share this tick while the lid is opening.
		for wall: MeshInstance3D in [_quay, _shrine]:
			if wall.is_visible_in_tree() and wall.mesh != null:
				var finish := wall.get_active_material(0) as ShaderMaterial
				finish.set_shader_parameter("phase", _time)
	if _quay.is_visible_in_tree():
		_watch.tick(_time, GameData.prefs.ambient and not GameData.prefs.reduced)
