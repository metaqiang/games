class_name CourtyardFrame
extends RefCounted

## Same cutaway, including the bottom of the case, at both scales. Draw
## the fixed brass and jade together in a single indexed surface.
const DEPTH := 0.84
const HALF_GAP := 0.57
const WALL := 0.34
const SILL := 0.72
const BRONZE := Color("#9a4c28")
const HONEY := Color("#e79738")
const SUN := Color("#ffd074")
const INK := Color("#17394a")
const JADE := Color("#198789")
const FOAM := Color("#b2fff0")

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
	_piece(d, center, side + 0.024, 0.417, length - 0.028, 0.072, 0.014, Color("#fff2bc"))
	_piece(d, center, side + WALL * 0.5, -0.39, length, 0.025, 0.085, BRONZE)


func _door(d: int, edge: float) -> void:
	# The walkway continues beyond the footprint, a conspicuous break
	# in both the rim and the vertical face. Two stepped ivory jambs
	# flank a pixel arrow inlaid flush with the sea-green threshold.
	_piece(d, 0, edge + SILL * 0.5, -0.124, 1.13, SILL, 0.226, INK)
	_piece(d, 0, edge + SILL * 0.5, 0.002, 1.04, SILL - 0.015, 0.036, JADE)
	for sign_x: float in [-1.0, 1.0]:
		var x := sign_x * (HALF_GAP + 0.10)
		_piece(d, x, edge + 0.17, 0.194, 0.21, 0.43, 0.49, BRONZE)
		_piece(d, x, edge + 0.17, 0.456, 0.22, 0.44, 0.075, SUN)
		_piece(d, x, edge + 0.17, 0.512, 0.15, 0.28, 0.043, Color("#fff5c8"))
		_piece(d, sign_x * 0.51, edge + 0.52, 0.017, 0.09, 0.32, 0.085, FOAM)
	for i in range(-2, 3):
		_piece(d, 0.117 * i, edge + 0.15 + absf(i) * 0.116, 0.034, 0.126, 0.168, 0.027, Color.WHITE)


# The end of the tread is one continuous inlay. Give it its own material so
# it can pick up the colour across the threshold without hiding the chevron.
static func sill_edge(d: int, edge: float) -> MeshInstance3D:
	var lip := MeshInstance3D.new()
	lip.name = "SillEdge_%d" % d
	var shape := BoxMesh.new()
	shape.size = Vector3(1.11, 0.08, 0.106) if d % 2 == 0 else Vector3(0.106, 0.08, 1.11)
	lip.mesh = shape
	var normal := Vector3(PuzzleEngine.DX[d], 0, PuzzleEngine.DY[d])
	lip.position = normal * (edge + SILL - 0.037) + Vector3.UP * 0.026
	lip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var finish := StandardMaterial3D.new()
	finish.albedo_color = FOAM
	finish.roughness = 0.48
	lip.material_override = finish
	return lip


func build(room: Dictionary, gates: Dictionary) -> MeshInstance3D:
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
