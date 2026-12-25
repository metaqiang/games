class_name TabletopMesh
extends RefCounted

## Shared indexed solids. Each row describes a horizontal section in cell units:
## height, half width, corner radius and surface finish on the incoming strip.
## The real chamfers cast shadows even at the edge of a stack.
const PORCELAIN := [
	[0.006, 0.397, 0.073, 0], [0.032, 0.439, 0.088, 1],
	[0.067, 0.457, 0.086, 1], [0.090, 0.456, 0.085, 2],
	[0.113, 0.473, 0.095, 3], [0.163, 0.484, 0.102, 3],
	[0.834, 0.484, 0.102, 3], [0.889, 0.477, 0.094, 4],
	[0.932, 0.454, 0.083, 4], [0.956, 0.421, 0.069, 4],
	[0.964, 0.397, 0.060, 5], [0.964, 0.378, 0.056, 6],
	[0.958, 0.364, 0.053, 7]
]
const CRYSTAL := [
	[0.007, 0.364, 0.140, 0], [0.046, 0.425, 0.143, 1],
	[0.106, 0.469, 0.152, 2], [0.170, 0.482, 0.144, 4],
	[0.741, 0.482, 0.116, 3], [0.842, 0.474, 0.139, 4],
	[0.926, 0.427, 0.148, 5], [0.965, 0.385, 0.124, 5],
	[0.965, 0.361, 0.115, 6], [0.954, 0.351, 0.112, 7]
]
const SLATE := [
	[-0.134, 0.457, 0.046, 0], [-0.112, 0.480, 0.054, 0],
	[-0.040, 0.480, 0.054, 0], [-0.012, 0.464, 0.044, 0],
	[0.0, 0.441, 0.034, 0]
]
# A two-centimetre recess per face leaves a narrow shadow between courses.
# The inset crown fits under the movable walking surface on the top course.
const BASALT := [
	[-0.480, 0.424, 0.042, 0], [-0.462, 0.455, 0.054, 1],
	[-0.423, 0.480, 0.065, 1], [-0.398, 0.480, 0.065, 2],
	[0.309, 0.480, 0.065, 3], [0.330, 0.474, 0.062, 4],
	[0.343, 0.469, 0.057, 2], [0.394, 0.469, 0.057, 5],
	[0.442, 0.458, 0.051, 5], [0.480, 0.419, 0.037, 6]
]
const BASALT_TONES := [0.50, 0.52, 0.65, 0.84, 0.94, 1.0, 1.0]
static var _cache := {}


static func piece(water: bool) -> ArrayMesh:
	return _mesh_for("crystal", CRYSTAL, 1) if water else _mesh_for("porcelain", PORCELAIN, 4)


static func slate() -> ArrayMesh:
	return _mesh_for("slate", SLATE, 2)


static func basalt() -> ArrayMesh:
	return _mesh_for("basalt", BASALT, 3, BASALT_TONES)


# The blast preview wraps the course that will break, below any cargo.
static func fuse_band() -> ArrayMesh:
	return _mesh_for("fuse_band", [
		[0.684, 0.478, 0.064, 0], [0.700, 0.489, 0.067, 0],
		[0.758, 0.489, 0.067, 0], [0.774, 0.478, 0.064, 0]], 3)


static func plinth(height: float) -> ArrayMesh:
	return _mesh_for("stone_%s" % height, [
		[-height, 0.413, 0.084, 0], [0.070 - height, 0.465, 0.074, 0],
		[0.114 - height, 0.474, 0.065, 0], [-0.122, 0.474, 0.065, 0],
		[-0.090, 0.457, 0.062, 0], [-0.018, 0.414, 0.040, 0]], 2)


static func _loop(row: Array, cuts: int) -> PackedVector3Array:
	var ring := PackedVector3Array()
	var radius := float(row[2])
	var offset := float(row[1]) - radius
	for corner in range(4):
		var origin := Vector3(offset if corner in [0, 3] else -offset,
				float(row[0]), offset if corner < 2 else -offset)
		for i in range(cuts + 1):
			var angle := (float(corner) + float(i) / cuts) * PI * 0.5
			ring.append(origin + Vector3(cos(angle), 0.0, sin(angle)) * radius)
	return ring


static func _emit(st: SurfaceTool, point: Vector3, normal: Vector3, band: int) -> void:
	st.set_normal(normal)
	st.set_uv(Vector2(point.x, point.z) + Vector2(0.5, 0.5))
	st.set_uv2(Vector2(float(band), 0.0))
	st.add_vertex(point)


static func _mesh_for(key: String, profile: Array, cuts: int, tones: Array = []) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var previous := _loop(profile.front(), cuts)
	var count := previous.size()
	for j in range(1, profile.size()):
		var ring := _loop(profile[j], cuts)
		var band := int(profile[j][3])
		if not tones.is_empty():
			var tone := float(tones[band])
			st.set_color(Color(tone, tone, tone))
		for i in range(count):
			var k := (i + 1) % count
			var a := previous[i]
			var b := previous[k]
			var c := ring[k]
			var d := ring[i]
			var normal := ((c - a).cross(b - a) + (d - a).cross(c - a)).normalized()
			for point: Vector3 in [a, b, c, a, c, d]:
				_emit(st, point, normal, band)
		previous = ring
	for top in [false, true]:
		var row: Array = profile.back() if top else profile.front()
		var ring := _loop(row, cuts)
		var normal := Vector3.UP if top else Vector3.DOWN
		for i in range(count):
			var k := (i + 1) % count
			_emit(st, Vector3(0, row[0], 0), normal, 8)
			_emit(st, ring[i if top else k], normal, 8)
			_emit(st, ring[k if top else i], normal, 8)
	st.index()
	var result := st.commit()
	result.resource_name = key
	_cache[key] = result
	return result
