extends RefCounted

## A course is drawn in local coordinates along one wall. The same indexed
## surface includes the masonry, plants and colored glass on all four sides.
const STONE := preload("res://shaders/harbor_stone.gdshader")
const HAZE := preload("res://shaders/quay_glow.gdshader")

var origin := Vector3.ZERO
var axes := Basis.IDENTITY
static var _unit := BoxMesh.new().get_mesh_arrays()
static var _upright := _open_base(_unit)
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()
static var _templates: Dictionary = {}
var _bronze_points := PackedVector3Array()
var _bronze_normals := PackedVector3Array()
var _bronze_colors := PackedColorArray()
var _bronze_indices := PackedInt32Array()
var _glows := SurfaceTool.new()
var _lit := false
# One array of warm window positions for both ashlar and bronze. Only the
# vertices of the quay see these lights, keeping fire and water unambiguous.
const MAX_LAMPS := 24
var _lamps := PackedVector4Array()


# The underfaces of upright blocks cannot be seen in the camera's pitch
# range. Keep them only on inclined sculptures. This also keeps the
# largest room below the 16-bit index limit.
static func _open_base(unit: Array) -> Array:
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var indices := PackedInt32Array()
	var remap := PackedInt32Array()
	for i in unit[Mesh.ARRAY_VERTEX].size():
		if unit[Mesh.ARRAY_NORMAL][i].y < -0.99:
			remap.append(-1)
		else:
			remap.append(p.size())
			p.append(unit[Mesh.ARRAY_VERTEX][i])
			n.append(unit[Mesh.ARRAY_NORMAL][i])
	for i: int in unit[Mesh.ARRAY_INDEX]:
		if remap[i] >= 0:
			indices.append(remap[i])
	var result := []
	result.resize(Mesh.ARRAY_MAX)
	result[Mesh.ARRAY_VERTEX] = p
	result[Mesh.ARRAY_NORMAL] = n
	result[Mesh.ARRAY_INDEX] = indices
	return result


# The Blender pieces have a single hard-edged, vertex-painted surface.
# Convert their linear glTF palette once, with the brightest red codes
# reserved for the amber panes. Each instance joins the same draw batch.
static func _carving(model: PackedScene) -> Array:
	if _templates.has(model):
		return _templates[model]
	var root := model.instantiate() as Node3D
	var part: Node3D = root if root is MeshInstance3D else root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var mesh := (part as MeshInstance3D).mesh
	var data := mesh.surface_get_arrays(0)
	var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
	for i in colors.size():
		var pigment := colors[i]
		colors[i] = Color(pigment.linear_to_srgb(), 0.89 if pigment.r >= 0.90 else 0.0)
	data[Mesh.ARRAY_COLOR] = colors
	var pose := part.transform
	while part != root:
		part = part.get_parent() as Node3D
		pose = part.transform * pose
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	data[Mesh.ARRAY_VERTEX] = pose * vertices
	data[Mesh.ARRAY_NORMAL] = Transform3D(pose.basis.orthonormalized(), Vector3.ZERO) * normals
	root.free()
	_templates[model] = data
	return data


func carving(model: PackedScene, at: Vector3, yaw: float, size: float) -> void:
	var data := _carving(model)
	var basis := axes * Basis(Vector3.UP, yaw)
	var pose := Transform3D(basis.scaled(Vector3.ONE * size), origin + axes * at)
	var base := _bronze_points.size()
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	_bronze_points.append_array(pose * vertices)
	_bronze_normals.append_array(Transform3D(basis, Vector3.ZERO) * normals)
	_bronze_colors.append_array(data[Mesh.ARRAY_COLOR])
	for i: int in data[Mesh.ARRAY_INDEX]:
		_bronze_indices.append(base + i)


func glow(x: float, out: float, y: float, size: float, color: Color) -> void:
	if not _lit:
		_glows.begin(Mesh.PRIMITIVE_TRIANGLES)
		_lit = true
	var pos := origin + axes * Vector3(x, y, out)
	if _lamps.size() < MAX_LAMPS:
		_lamps.append(Vector4(pos.x, pos.y, pos.z, 1.0 / pow(1.05 + 1.28 * size, 2.0)))
	_glows.set_color(Color(color, size * 0.5))
	for uv: Vector2 in [Vector2(-1,-1), Vector2(-1,1), Vector2(1,1), Vector2(1,1), Vector2(1,-1), Vector2(-1,-1)]:
		_glows.set_uv(uv)
		_glows.add_vertex(pos)


func block(x: float, out: float, bottom: float, width: float, depth: float, height: float, paint: Color, lamp: float = 0.0) -> void:
	var unit := _upright if axes.y.y > 0.99 else _unit
	var p: PackedVector3Array = unit[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = unit[Mesh.ARRAY_NORMAL]
	var size := Vector3(width, height, depth)
	var position := origin + axes * Vector3(x, bottom + height * 0.5, out)
	var base := _points.size()
	var color := Color(paint, lamp)
	for i in p.size():
		_points.append(position + axes * (size * p[i]))
		_normals.append(axes * n[i])
		_colors.append(color)
	for i: int in unit[Mesh.ARRAY_INDEX]:
		_indices.append(base + i)


func finish(area: Vector2) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := ShaderMaterial.new()
	material.shader = STONE
	material.set_shader_parameter("edge", area)
	material.set_shader_parameter("lamp_count", _lamps.size())
	_lamps.resize(MAX_LAMPS)
	material.set_shader_parameter("lanterns", _lamps)
	mesh.surface_set_material(0, material)
	if not _bronze_points.is_empty():
		arrays[Mesh.ARRAY_VERTEX] = _bronze_points
		arrays[Mesh.ARRAY_NORMAL] = _bronze_normals
		arrays[Mesh.ARRAY_COLOR] = _bronze_colors
		arrays[Mesh.ARRAY_INDEX] = _bronze_indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(1, material)
	if _lit:
		var haze := ShaderMaterial.new()
		haze.shader = HAZE
		haze.render_priority = -50
		_glows.set_material(haze)
		_glows.commit(mesh)
	return mesh
