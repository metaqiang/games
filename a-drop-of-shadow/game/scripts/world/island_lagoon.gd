class_name IslandLagoon
extends MeshInstance3D

## The orthographic playfield sits on basalt piles in a shallow pool. One
## continuous distance field avoids seams between adjacent submerged stones.
const WATERLINE := -0.39
const DENSITY := 20
const BORDER := 2
const SURFACE := preload("res://shaders/lagoon.gdshader")
const COURT := preload("res://scripts/world/beacon_court.gd")
var _quay := MeshInstance3D.new()
var _edging := MeshInstance3D.new()
var _axis := Vector3.ZERO
var _seabed := MeshInstance3D.new()
var _bed_material := StandardMaterial3D.new()
var _rays := MeshInstance3D.new()
var _shrine := MeshInstance3D.new()
var _water := ShaderMaterial.new()
var _time := 0.0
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
	_bed_material.albedo_color = Color("#061026")
	_seabed.material_override = _bed_material
	_seabed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_seabed)
	_rays.name = "MoonWindow"
	_rays.mesh = QuadMesh.new()
	_rays.custom_aabb = AABB(Vector3(-24, 0, -24), Vector3(48, 5, 48))
	_rays.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var haze := ShaderMaterial.new()
	haze.shader = preload("res://shaders/moon_rays.gdshader")
	haze.render_priority = -55
	_rays.material_override = haze
	add_child(_rays)
	_quay.name = "BeaconCourt"
	_quay.position.y = -WATERLINE
	add_child(_quay)
	_edging.name = "TurntableRim"
	_edging.position.y = -WATERLINE
	add_child(_edging)
	_shrine.name = "InnerShrine"
	_shrine.visible = false
	add_sibling(_shrine)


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


func set_inner_room(inside: bool) -> void:
	_shrine.visible = inside and _shrine.mesh != null
	if inside:
		_shrine.transform = Transform3D.IDENTITY


func configure(room: Dictionary, island: int, level: int = 0, inner: Dictionary = {}) -> void:
	var theme := GameData.get_island(island)
	var stop := posmod(level, GameData.PER_ISLAND)
	_quay.mesh = COURT.new().build(room, theme, stop)
	_edging.mesh = COURT.new().build(room, theme, stop, false, true)
	_axis = CameraRig.deck_center(room)
	_place_edging()
	_shrine.mesh = COURT.new().build(inner, theme, stop, true) if not inner.is_empty() else null
	set_inner_room(false)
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
	_field = Image.create_from_data(size_px.x, size_px.y, false, Image.FORMAT_R8, pixels)
	_span = Vector2(size_px) / DENSITY
	_water.set_shader_parameter("shore", ImageTexture.create_from_image(_field))
	_water.set_shader_parameter("span", _span)
	var pal: Array = theme["grotto"]
	_bed_material.albedo_color = Color("#07142b").lerp(Color(pal[0]), 0.36)
	_water.set_shader_parameter("deep", Color("#061126").lerp(Color(pal[0]), 0.24))
	_water.set_shader_parameter("shallows", Color("#174565").lerp(Color(pal[2]), 0.13))
	_water.set_shader_parameter("crest", Color("#96cff6").lerp(Color(pal[3]), 0.19))
	visible = true


# The outer quay travels with the shoreline. Once the opening clears the
# case, its stone surround rises from underneath. At the hand-off the
# miniature and full-size geometry have identical screen coordinates.
func set_aperture(anchor: Vector3, extent: float, nested: Transform3D = Transform3D.IDENTITY) -> void:
	if extent == scale.x and is_equal_approx(extent, 1.0):
		return
	_rays.visible = extent <= 1.02
	scale = Vector3(extent, 1.0, extent)
	position = Vector3(anchor.x * (1.0 - extent), WATERLINE, anchor.z * (1.0 - extent))
	_water.set_shader_parameter("opening", Vector3(anchor.x, anchor.z, (extent - 1.0) / extent))
	if _shrine.mesh != null and extent > 1.0 and nested != Transform3D.IDENTITY:
		var reveal := smoothstep(1.0, 4.0, extent)
		var depth := 4.35 * (1.0 - smoothstep(3.85, 6.4, extent))
		_shrine.visible = reveal > 0.002
		if _shrine.visible:
			# The gallery stays north-facing as the miniature expands.
			var factor := nested.basis.x.length()
			_shrine.transform = Transform3D(Basis.from_scale(Vector3.ONE * (factor * reveal)),
					nested.origin + Vector3.DOWN * depth * factor)


# Share the clear banner's clock. A reset or undo also restores the old
# light in the same frame, even when the camera was inside a courtyard.
func light_beacons(amount: float) -> void:
	for wall: MeshInstance3D in [_quay, _shrine]:
		if wall.mesh == null:
			continue
		var stone := wall.get_active_material(0) as ShaderMaterial
		stone.set_shader_parameter("relit", amount)
		var last := wall.get_active_material(wall.mesh.get_surface_count() - 1) as ShaderMaterial
		if last != stone:
			last.set_shader_parameter("relit", amount)


func _process(delta: float) -> void:
	if (visible or _shrine.visible) and GameData.prefs["ambient"] and not GameData.prefs["reduced"]:
		_time += delta
		_water.set_shader_parameter("phase", _time)
		var wall := _quay if visible else _shrine
		if wall.mesh != null:
			var stone := wall.get_active_material(0) as ShaderMaterial
			stone.set_shader_parameter("phase", _time)
