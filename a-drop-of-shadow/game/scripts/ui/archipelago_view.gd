extends SubViewport

## A transparent, isolated orthographic scene sandwiched between the currents
## and the names. The same projection is used for controller and pointer input.
const Model := preload("res://scripts/ui/harbour_model.gd")
const BEACON := preload("res://assets/models/sunwake_beacon.glb")
const OVERVIEW := 1.10
const CLOSE := 4.82

var eye := Camera3D.new()
var shores: Array[MeshInstance3D] = []
var _mill: MeshInstance3D
var _boat: MeshInstance3D
var _sunny := StandardMaterial3D.new()
var _mist: StandardMaterial3D
var _selected: StandardMaterial3D


func build(islands: Array[Dictionary]) -> void:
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
	_sunny.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sunny.vertex_color_use_as_albedo = true
	_sunny.vertex_color_is_srgb = true
	_sunny.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mist = _sunny.duplicate() as StandardMaterial3D
	_mist.albedo_color = Color("#879bb4")
	_selected = _sunny.duplicate() as StandardMaterial3D
	_selected.albedo_color = Color("#b9c9dd")
	for id in islands.size():
		shores.append(_piece(Model.new().island(id, islands[id]), "Harbour%d" % (id + 1)))
	# glTF stores linear vertex colours. The other islands use sRGB palette values.
	var beacon := BEACON.instantiate() as Node3D
	beacon.name = "Beacon"
	shores[0].add_child(beacon)
	beacon.position = Model.BEACON_BASE
	var lens := beacon.get_node("SunwakeBeacon") as MeshInstance3D
	var enamel := _sunny.duplicate() as StandardMaterial3D
	enamel.vertex_color_is_srgb = false
	lens.material_override = enamel
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mill = _piece(Model.new().windmill(), "Sails")
	_boat = _piece(Model.new().boat(), "Homeward")


func _piece(shape: ArrayMesh, title: String) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	obj.name = title
	obj.mesh = shape
	obj.material_override = _sunny
	obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(obj)
	return obj


static func pitch(zoom: float) -> float:
	return deg_to_rad(lerpf(28.0, 38.0, zoom))


static func offset(p: Vector3, unit: float, zoom: float) -> Vector2:
	return Vector2(p.x, p.z * sin(pitch(zoom)) - p.y * cos(pitch(zoom))) * unit


func frame(dim: Vector2i, unit: float, zoom: float, target: Vector2, boat: Vector2, clock: float) -> void:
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
	obj.material_override = _sunny if unlocked else (_selected if selected else _mist)
	if id == 4:
		_mill.visible = visible_port
		_mill.position = obj.position + Model.HUB
		_mill.material_override = obj.material_override
