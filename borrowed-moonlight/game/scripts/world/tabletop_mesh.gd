class_name TabletopMesh
extends RefCounted

## Shared indexed solids. Each row describes a horizontal section in cell units:
## height, half width, corner radius and surface finish on the incoming strip.
## The real chamfers cast shadows even at the edge of a stack.
# The outer extent and the inset, flat receiver heights match ShadowFlow.
# The small copper lip belongs to the firebox, beneath its ceramic shoulder.
const PORCELAIN := [
	[0.006, 0.397, 0.073, 0], [0.037, 0.450, 0.091, 1],
	[0.087, 0.466, 0.105, 1], [0.114, 0.465, 0.105, 2],
	[0.143, 0.479, 0.111, 3], [0.198, 0.484, 0.116, 3],
	[0.754, 0.484, 0.116, 3], [0.778, 0.474, 0.104, 3],
	[0.806, 0.474, 0.104, 2], [0.837, 0.484, 0.111, 4],
	[0.880, 0.479, 0.104, 4], [0.930, 0.451, 0.086, 4],
	[0.956, 0.416, 0.069, 5], [0.964, 0.399, 0.060, 5],
	[0.964, 0.378, 0.056, 6], [0.958, 0.364, 0.053, 7]
]
const CRYSTAL := [
	[0.007, 0.364, 0.140, 0], [0.047, 0.425, 0.145, 1],
	[0.079, 0.445, 0.151, 2], [0.123, 0.466, 0.165, 4],
	[0.185, 0.482, 0.170, 4], [0.729, 0.482, 0.121, 3],
	[0.819, 0.473, 0.151, 4], [0.916, 0.427, 0.161, 5],
	[0.965, 0.385, 0.124, 5], [0.965, 0.361, 0.115, 6],
	[0.954, 0.351, 0.112, 7]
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
	return _mesh_for("crystal", CRYSTAL, 1) if water else _mesh_for("porcelain", PORCELAIN, 3)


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


static func _emit(st: SurfaceTool, point: Vector3, normal: Vector3, band: int, plane: float = 0.0) -> void:
	st.set_normal(normal)
	st.set_uv(Vector2(point.x, point.z) + Vector2(0.5, 0.5))
	st.set_uv2(Vector2(float(band), plane))
	st.add_vertex(point)


# Four polished triangular faces cut inward on each side. Outer edges
# remain watertight and the top stays flat for the receiving light.
static func _facet(st: SurfaceTool, a: Vector3, b: Vector3, tip: Vector3, value: float) -> void:
	var normal: Vector3 = (tip - a).cross(b - a).normalized()
	_emit(st, a, normal, 3, value)
	_emit(st, b, normal, 3, value)
	_emit(st, tip, normal, 3, value)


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
			if key == "crystal" and band == 3:
				var broad: bool = i % 2 == 1
				var depth: float = 0.031 if broad else 0.013
				var tip: Vector3 = a.lerp(b, 0.43).lerp(d.lerp(c, 0.43), 0.58) - normal * depth
				_facet(st, a, b, tip, 0.26)
				_facet(st, b, c, tip, 0.80)
				_facet(st, c, d, tip, 0.54)
				_facet(st, d, a, tip, 0.13)
				continue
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
