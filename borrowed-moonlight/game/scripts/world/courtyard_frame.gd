class_name CourtyardFrame
extends RefCounted

## Same cutaway, including the bottom of the case, at both scales. Draw
## the fixed brass and stone together in a single indexed surface.
const DEPTH := 0.84
const HALF_GAP := 0.57
const WALL := 0.34
const BRONZE := Color("#9a4c28")
const HONEY := Color("#e79738")
const SUN := Color("#efb659")
const STONE := Color("#eed3a0")

var _channel: Color
var _pilot: Color
var _batch := SurfaceTool.new()
var _unit := BoxMesh.new().get_mesh_arrays()


func _block(at: Vector3, size: Vector3, color: Color) -> void:
	var p: PackedVector3Array = _unit[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = _unit[Mesh.ARRAY_NORMAL]
	var ink := color.srgb_to_linear()
	for i: int in _unit[Mesh.ARRAY_INDEX]:
		_batch.set_color(ink)
		_batch.set_normal(n[i])
		_batch.add_vertex(at + p[i] * size)


# Distances use one frame of reference on all four sides. Outward is the
# normal of the door, along is the tangent to its lintel.
func _piece(d: int, along: float, outward: float, y: float, width: float, length: float, height: float, color: Color) -> void:
	var normal := Vector3(PuzzleEngine.DX[d], 0, PuzzleEngine.DY[d])
	var right := Vector3(normal.z, 0, -normal.x)
	var size := Vector3(width, height, length) if d % 2 == 0 else Vector3(length, height, width)
	_block(normal * outward + right * along + Vector3.UP * y, size, color)


func _rail(d: int, center: float, side: float, length: float) -> void:
	_piece(d, center, side, -0.155, length, WALL, 1.01, HONEY)
	_piece(d, center, side, 0.380, length, WALL, 0.060, SUN)
	# Preserve an uninterrupted brass silhouette at the small scale.
	# The recessed power rail becomes legible on the way into the case.
	_piece(d, center, side + 0.024, 0.417, length - 0.028, 0.114, 0.014, _channel)
	if length > 0.48:
		_piece(d, center, side + 0.024, 0.425, length - 0.22, 0.048, 0.006, _pilot)
	if length > 1.7:
		for sign_x: float in [-1.0, 1.0]:
			var x := center + sign_x * (length * 0.5 - 0.23)
			_piece(d, x, side, 0.433, 0.074, WALL, 0.022, HONEY)
			_piece(d, x, side - 0.108, 0.447, 0.047, 0.046, 0.007, BRONZE)
	_piece(d, center, side + WALL * 0.5, -0.39, length, 0.025, 0.085, BRONZE)


func _door(d: int, edge: float) -> void:
	# Continue the floor through the opening. Nothing projects past the
	# brass wall or rises above the walkway, even in the small outer view.
	_piece(d, 0, edge + WALL * 0.5, -0.31, HALF_GAP * 2.0, WALL, 0.48, BRONZE)
	_piece(d, 0, edge + (WALL - 0.10) * 0.5, -0.035, HALF_GAP * 2.0, WALL - 0.10, 0.07, STONE)


# Only the outermost strip of stone changes colour when zooming inside.
static func sill_edge(d: int, edge: float) -> MeshInstance3D:
	var lip := MeshInstance3D.new()
	lip.name = "SillEdge_%d" % d
	var shape := BoxMesh.new()
	shape.size = Vector3(HALF_GAP * 2.0, 0.07, 0.10) if d % 2 == 0 else Vector3(0.10, 0.07, HALF_GAP * 2.0)
	lip.mesh = shape
	var normal := Vector3(PuzzleEngine.DX[d], 0, PuzzleEngine.DY[d])
	lip.position = normal * (edge + WALL - 0.05) - Vector3.UP * 0.035
	lip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var finish := StandardMaterial3D.new()
	finish.albedo_color = STONE
	finish.roughness = 0.48
	lip.material_override = finish
	return lip


func build(room: Dictionary, gates: Dictionary, district: int) -> MeshInstance3D:
	const Inks := preload("res://scripts/world/district_lights.gd")
	_channel = Inks.DEEP[district]
	_pilot = Inks.RELAY[district].lerp(Color.WHITE, 0.18)
	var w := float(room.w)
	var h := float(room.h)
	_batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	_block(Vector3(0, -0.59, 0), Vector3(w + 0.52, 0.48, h + 0.52), BRONZE)
	_block(Vector3(0, -0.695, 0), Vector3(w + 0.57, 0.076, h + 0.57), HONEY)
	for d in 4:
		var half := (w if d % 2 == 0 else h) * 0.5
		var edge := (h if d % 2 == 0 else w) * 0.5
		var side := edge + WALL * 0.5
		# Butt joints avoid coplanar edges where two sides meet.
		if d % 2 == 0:
			half += WALL
		if gates.has(d):
			for sign_x: float in [-1.0, 1.0]:
				_rail(d, sign_x * (half + HALF_GAP) * 0.5, side, half - HALF_GAP)
			_door(d, edge)
		else:
			_rail(d, 0, side, half * 2.0)
	_batch.index()
	var piece := MeshInstance3D.new()
	piece.name = "GatedBrassFrame"
	piece.mesh = _batch.commit()
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.roughness = 0.44
	finish.metallic = 0.10
	piece.material_override = finish
	return piece
