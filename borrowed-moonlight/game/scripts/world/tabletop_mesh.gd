class_name TabletopMesh
extends RefCounted

## Shared indexed solids. Each row describes a horizontal section in cell units:
## height, half width, corner radius and surface finish on the incoming strip.
## The real chamfers cast shadows even at the edge of a stack.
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
	var key := "prism" if water else "brazier"
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# One indexed draw per piece, including foot, ribs and fire. The small
	# recess around the foot leaves room for marks on the receiving slate.
	if water:
		_turn(st, 8, [
			[0.007, 0.0, 0], [0.007, 0.31, 0], [0.045, 0.37, 0],
			[0.077, 0.37, 1], [0.107, 0.32, 2], [0.131, 0.32, 0],
			[0.179, 0.35, 1], [0.179, 0.307, 2], [0.126, 0.235, 0], [0.126, 0.0, 3]])
		_turn(st, 6, [
			[0.138, 0.0, 4], [0.404, 0.321, 4], [0.681, 0.296, 5, -0.019, 0.0, 0.26],
			[0.995, 0.0, 6, 0.027, -0.015]])
	else:
		_turn(st, 12, [
			[0.007, 0.0, 0], [0.007, 0.285, 0], [0.05, 0.333, 1],
			[0.084, 0.333, 0], [0.103, 0.298, 2], [0.124, 0.219, 0],
			[0.163, 0.219, 1], [0.176, 0.295, 2], [0.285, 0.389, 0],
			[0.302, 0.391, 2], [0.326, 0.388, 0], [0.352, 0.407, 1],
			[0.37, 0.407, 2], [0.37, 0.336, 2], [0.30, 0.282, 1], [0.31, 0.0, 3]])
		# Three separate tongues curl across one another from every view.
		_turn(st, 12, [
			[0.301, 0.0, 4], [0.355, 0.25, 4], [0.493, 0.217, 4, 0.015, 0.0, 0.28],
			[0.663, 0.123, 5, -0.052, 0.013], [0.817, 0.064, 5, 0.012, -0.005],
			[0.908, 0.035, 6, -0.031, -0.014],
			[0.996, 0.0, 6, -0.065, -0.045]])
		for side in [-1.0, 1.0]:
			_turn(st, 5, [[0.317, 0.0, 4, 0.169 * side, 0.0],
				[0.449, 0.139, 4, 0.176 * side, 0.061 * side],
				[0.567, 0.076, 5, 0.208 * side, 0.048 * side],
				[0.668, 0.039, 5, 0.245 * side, -0.002],
				[0.793 + 0.046 * side, 0.0, 6, 0.286 * side, -0.025]])
		# Each spark has one phase across all its vertices.
		for spark in 2:
			var band := 7 + spark
			_turn(st, 4, [[-0.033, 0.0, band], [0.0, 0.016, band], [0.034, 0.0, band]])
	for i in range(4):
		var pin := Vector2.from_angle(PI * (0.25 + 0.5 * i))
		var foot := pin * (0.288 if water else 0.252)
		var tip := pin * (0.321 if water else 0.383)
		var h := 0.19 if water else 0.359
		_turn(st, 4, [[0.082, 0.0, 0, foot.x, foot.y],
			[h, 0.062, 1, tip.x, tip.y], [h + 0.123, 0.0, 2, tip.x, tip.y]])
	st.index()
	_cache[key] = st.commit()
	_cache[key].resource_name = key.capitalize()
	return _cache[key]


# Row = elevation, radius, incoming material, optional x/z offset and twist.
# The normal belongs to a single facet, including the triangles at each pole.
static func _turn(st: SurfaceTool, sides: int, rows: Array) -> void:
	var previous := PackedVector3Array()
	for row: Array in rows:
		var ring := PackedVector3Array()
		var center := Vector3(0.0, row[0], 0.0)
		if row.size() >= 5:
			center += Vector3(row[3], 0.0, row[4])
		var twist := float(row[5]) if row.size() > 5 else 0.0
		for i in range(sides):
			var v := Vector2.from_angle((i + 0.5) * TAU / sides + twist) * float(row[1])
			ring.append(center + Vector3(v.x, 0.0, v.y))
		if not previous.is_empty():
			for i in range(sides):
				var k := (i + 1) % sides
				var glint := fmod(i * 0.618034, 1.0)
				_facet(st, previous[i], previous[k], ring[k], row[2], glint)
				_facet(st, previous[i], ring[k], ring[i], row[2], 1.0 - glint)
		previous = ring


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


static func _facet(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, band: int, value: float) -> void:
	var normal := (c - a).cross(b - a)
	if normal.length_squared() < 1.0e-14:
		return
	normal = normal.normalized()
	for point: Vector3 in [a, b, c]:
		_emit(st, point, normal, band, value)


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
