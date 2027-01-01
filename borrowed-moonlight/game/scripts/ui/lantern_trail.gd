extends RefCounted

# North and south routes fan out from Sunwake and rejoin at Frostglass.
const HARBOURS: Array[Vector2] = [
	Vector2(64, 180), Vector2(135, 88), Vector2(189, 180), Vector2(135, 271),
	Vector2(265, 68), Vector2(265, 286), Vector2(398, 79), Vector2(396, 267),
	Vector2(440, 180), Vector2(530, 78), Vector2(576, 179), Vector2(530, 275)
]
const CHANNELS: Array[Vector2i] = [
	Vector2i(0,1), Vector2i(0,2), Vector2i(0,3), Vector2i(1,2), Vector2i(2,3),
	Vector2i(2,4), Vector2i(2,5), Vector2i(1,4), Vector2i(3,5), Vector2i(4,5),
	Vector2i(4,6), Vector2i(5,7), Vector2i(6,7), Vector2i(6,8), Vector2i(7,8),
	Vector2i(8,9), Vector2i(9,10), Vector2i(10,11)
]

## Both the walkable squares and the bedrock below them use this grid.
## A lamp marks a puzzle. The plain tiles in between carry no puzzle.
const TILE := 6.65
const LENS := Vector3(1.86, 2.20, -1.44)
const PAWS := Vector3(-1.10, 0.0, 0.77)
var path: Array[Vector2i] = []
var stops := PackedVector3Array()
var cells: Dictionary[Vector2i, Vector3] = {}
var old_piers: Dictionary[Vector2i, Vector2i] = {}
# The same channel has two landing sites, each keyed by the opposite island.
var wharves: Dictionary[int, Vector2i] = {}
var _bearings: Dictionary[int, Vector2i] = {}
var _planks: Dictionary[Vector2i, int] = {}
var first: int


func _init(id: int) -> void:
	first = id * GameData.PER_ISLAND
	for tile: Vector2i in GameData.trail_cells[id]:
		_add_cell(tile, id)
	for j in GameData.PER_ISLAND:
		var at := GameData.trail_stops[first + j]
		path.append(at)
		stops.append(cells[at])
	for target in neighbours(id):
		_lay_jetty(id, target)


static func neighbours(id: int) -> Array[int]:
	var result: Array[int] = []
	for edge in CHANNELS:
		if edge.x == id:
			result.append(edge.y)
		elif edge.y == id:
			result.append(edge.x)
	return result


func _lay_jetty(id: int, target: int) -> void:
	var delta := HARBOURS[target] - HARBOURS[id]
	var direction := Vector2i(signi(roundi(delta.x)), 0)
	var start := path[0] if delta.x < 0 else path[-1]
	if absf(delta.y) > 0.35 * absf(delta.x):
		direction = Vector2i(0, signi(roundi(delta.y)))
		# Diagonal currents leave from the outer corners. On the two
		# north/south straits keep the centre clear for the falls and summit.
		var column := 4 * signi(roundi(delta.x))
		if absf(delta.x) < 0.25 * absf(delta.y):
			column = 2 if id in [4, 5] else -2
		start = Vector2i(column, 0 if direction.y < 0 else 4)
		# Keep the three relocated jetties and migrate earlier chart positions.
		# Old charts stored the first plank, never the departure trigger.
		if station(start) in [28, 65, 74]:
			var corner := Vector2i(-6, start.y)
			old_piers[start + direction] = corner + direction
			start = corner
	assert(cells.has(start), "Landing must be connected to the island trail")
	_bearings[target] = direction
	wharves[target] = start + direction * 2
	for n: int in [1, 2]:
		var plank := start + direction * n
		assert(not cells.has(plank), "Overlapping landing sites")
		cells[plank] = cells[start] + Vector3(direction.x * TILE, -0.52, direction.y * TILE) * n
		_planks[plank] = target


func outward(target: int) -> Vector2i:
	return _bearings[target]


func shore(target: int) -> Vector2i:
	return wharves[target] - outward(target) * 2


func destination(at: Vector2i) -> int:
	return _planks.get(at, -1)


func is_tip(at: Vector2i) -> bool:
	var target := destination(at)
	return target >= 0 and wharves[target] == at


func safe_cell(at: Vector2i) -> Vector2i:
	return at - outward(destination(at)) if is_tip(at) else at


func mooring(target: int, edge: int) -> Vector3:
	var dir := outward(target)
	var forward := Vector3(dir.x, 0, dir.y)
	return cells[wharves[target]] + forward * 2.69 + Vector3(-dir.y, 0, dir.x) * (edge * 2.77)


func _add_cell(at: Vector2i, id: int) -> void:
	var ridge := 4.0 + 1.25 * sin(float(id) + at.x * 0.67) + (2 - at.y) * 0.68
	cells[at] = Vector3(at.x * TILE, ridge, (at.y - 2) * TILE + 8.0)


func station(at: Vector2i) -> int:
	var stop := path.find(at)
	return first + stop if stop >= 0 else -1


func connected(a: Vector2i, b: Vector2i) -> bool:
	return (a - b).length_squared() == 1 and cells.has(a) and cells.has(b)
