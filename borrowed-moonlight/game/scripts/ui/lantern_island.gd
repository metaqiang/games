extends "res://scripts/ui/harbour_model.gd"

## The map is a miniature coast. Geometry, illumination and paths are baked
## together once per island. Only the keeper and lamps move on the chart.
const Trail := preload("res://scripts/ui/lantern_trail.gd")
const Grid := preload("res://scripts/world/district_lights.gd")
const SUMMIT := Vector3(0, 5, -18)
const STEP := 2.0
const SEA := -7.0
const DEEP := Color("#0b1934")
const BANK := Color("#386d87")
const COPPER := Color("#be7b45")
const DUSK := Color("#433041")
var _id: int
var _road: Trail
var _land: Dictionary[Vector2i, float] = {}
var _track: Dictionary[Vector2i, Vector2] = {}
var _has_river := false
var _water: Color
var _foam: Color


func landscape(id: int, info: Dictionary, road: Trail) -> ArrayMesh:
	_id = id
	_road = road
	moonlit = true
	# The same moonlit stone and water as the puzzle seen from further away.
	# The tree canopy retains the island's vegetation colour. The cliff keeps
	# a darker value beside the walking route so small lamps stay legible.
	_turf = Grid.SHALLOWS[id].lerp(Color(info.turf), 0.19)
	_leaf = Color(info.foliage).lerp(Grid.DEEP[id], 0.19)
	_cliff = Grid.DEEP[id].lerp(Color(info.cliff), 0.44)
	_bright = Grid.BUS[id].lerp(Color(info.highlight), 0.36)
	_shade = Grid.SHALLOWS[id].lerp(Color(info.shade), 0.36)
	if id == 6:
		# Aurora's mint canopy catches the high lights. A violet rim low on
		# the rock keeps its silhouette distinct from Tideport's blue piers.
		_turf = Grid.SHALLOWS[id].lerp(Grid.BUS[id], 0.28)
		_leaf = Grid.SHALLOWS[id].lerp(Grid.BUS[id], 0.19)
		_shade = Grid.SHALLOWS[id].lerp(Grid.DEEP[id], 0.12)
		_cliff = Grid.DEEP[id].lerp(Grid.RELAY[id], 0.17)
	_has_river = id in STREAMS
	_water = Color("#ea6338") if id == 8 else Grid.SHALLOWS[id].lerp(Grid.BUS[id], 0.24)
	_foam = Color("#ffc752") if id == 8 else Grid.BUS[id].lightened(0.38)
	_grade()
	_bluffs()
	if _has_river:
		_cascade()
	_village()
	_pave()
	return _finish()


# Cut a bed for the slate before growing the shoreline and its trees.
func _stamp(point: Vector3, reserve: float) -> void:
	var p := Vector2(point.x, point.z)
	var center := Vector2i((p / STEP).round())
	var span := ceili((reserve + 4.0) / STEP)
	for x in range(center.x - span, center.x + span + 1):
		for z in range(center.y - span, center.y + span + 1):
			var key := Vector2i(x, z)
			var gap := (Vector2(key) * STEP).distance_to(p) - reserve
			if not _track.has(key) or _track[key].x > gap:
				_track[key] = Vector2(gap, point.y)


func _river_x(z: float) -> float:
	return 7.9 + 1.75 * sin((z - 34.0) * 0.16)


func _grade() -> void:
	for p: Vector3 in _road.cells.values():
		_stamp(p, 4.40)
	# Let the sea into each harbour, even on the high back coast.
	var inlets: Array[Vector2] = []
	for target: int in _road.wharves:
		if _road.outward(target).y < 0:
			var tip := _road.cells[_road.wharves[target]]
			inlets.append(Vector2(tip.x, tip.z))
	for x in range(-25, 26):
		for z in range(-16, 17):
			var key := Vector2i(x, z)
			var p := Vector2(key) * STEP
			var in_bay := false
			for inlet in inlets:
				var depth := inlet.y - p.y
				if depth > -3.5 and absf(p.x - inlet.x) < 4.8 + depth * 0.34:
					in_bay = true
					break
			if in_bay:
				continue
			var route := _track.get(key, Vector2(99, 0)) as Vector2
			var u := p / Vector2(49.5, 32)
			var d := pow(absf(u.x), 3.2) + pow(absf(u.y), 3.2)
			var waves := sin(0.17 * p.x + _id) + cos(0.18 * p.y - _id) + 0.55 * sin(0.18 * p.y + 0.21 * p.x)
			# Cut coves around the rock rather than scaling the whole island.
			var a := u.angle()
			var bays := 0.14 * cos(a * (4 + _id % 4) + _id) + 0.10 * sin(9 * a - _id)
			if d > 0.89 + bays + 0.15 * waves and route.x > 1.4 and absf(p.x - 8.0) > 5.6:
				continue
			var back := smoothstep(5.0, 18.0, -p.y)
			var h := 1.2 + waves * 1.05 + 0.92 * cos(_id + p.x * 0.13)
			h += back * (6.0 + sin(_id * 1.6 + 0.23 * p.x) * 3.2)
			h -= smoothstep(0.53, 1.12, d) * 3.3
			h = snappedf(h, 2.4)
			if route.x < 5.0:
				h = lerpf(route.y - 3.16, h, smoothstep(0.5, 5.0, route.x))
			if absf(p.x) < 9 and p.y < -10:
				h = SUMMIT.y - 0.55
			if _has_river and absf(p.x - _river_x(p.y)) < 3.25 and p.y >= -15:
				continue
			_land[key] = maxf(h, -3.7)


func _bluffs() -> void:
	for key: Vector2i in _land:
		var p := Vector3(key.x * STEP, _land[key], key.y * STEP)
		var jitter := sin(key.x * 13.43 + key.y * 83.21 + _id)
		var c := _moon_patch(p, absf(p.x) / 52.0, _id)
		var exposure := 0.5 + 0.5 * cos(p.x * 0.17 - p.z * 0.11 + _id)
		c = c.lerp(DEEP, 0.12 + 0.28 * exposure + smoothstep(20.0, 34.0, p.z) * 0.22)
		c = c.lerp(_bright, clampf(0.032 + 0.004 * p.y + 0.024 * jitter, 0, 0.25))
		var near := _track.get(key, Vector2(99, 0)) as Vector2
		c = c.lerp(_cliff, 0.54 * (1.0 - smoothstep(-0.3, 1.9, near.x)))
		# Keep one flat cap per cell. Only exposed sides need geometry.
		_quad(p + Vector3(-1, 0, -1), p + Vector3(1, 0, -1), p + Vector3(1, 0, 1), p + Vector3(-1, 0, 1), c)
		for side: Vector2i in [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP]:
			var neighbour := key + side
			var bottom := float(_land.get(neighbour, SEA))
			if bottom >= p.y - 0.001:
				continue
			var mid := p + Vector3(side.x, 0, side.y)
			var dx := Vector3(side.y, 0, -side.x)
			var a := mid - dx
			var b := mid + dx
			var drop := Vector3.DOWN * (p.y - bottom)
			var wall := _cliff.lerp(_shade, clampf(0.38 + jitter * 0.17 - side.x * 0.23, 0.0, 0.8))
			if drop.y > -1.35:
				_quad(a, b, b+drop, a+drop, c.lerp(wall, 0.36))
				continue
			var lip := Vector3.DOWN * minf(0.54, drop.length() * 0.33)
			_quad(a, b, b+lip, a+lip, c.lerp(wall, 0.52))
			_quad(a+lip, b+lip, b+drop, a+drop, wall)
			_paint[-1] = wall.lerp(DEEP, 0.64)
			_paint[-2] = _paint[-1]
			if bottom == SEA:
				var out := Vector3(side.x, 0, side.y)
				_quad(a+drop, b+drop, b+drop+out, a+drop+out, _bright.lerp(BANK, 0.47+jitter*0.15))
				if jitter > 0.35:
					_box(mid + out * 0.2 - Vector3.UP * 2.5, 0.7, 0.65, 2.7, _leaf)
				if jitter < -0.35:
					_course(mid + drop + out * 1.4, 1.6, 1.65, 2.1 - jitter * 2.0, _cliff, 0.76, 6, _shade)
				# Recessed maintenance windows above the highest tide mark.
				if side.y > 0 and drop.y < -3.2 and jitter > -0.8:
					var lit: Color = Grid.BUS[_id] if jitter > 0.0 else Grid.RELAY[_id]
					var start: Vector3 = mid + Vector3(-0.68, -1.48, 0.04)
					var pane: Vector3 = Vector3.RIGHT * (0.51 if jitter > 0.23 else 1.31)
					_quad(start, start + pane, start + pane + Vector3.DOWN * 0.38, start + Vector3.DOWN * 0.38, lit.darkened(0.25))
		if near.x < 0.8 or absf(p.x) < 10 and p.z < -10:
			continue
		if jitter > 0.983:
			_box(p, 0.36, 0.5, 0.76, _leaf)
			_box(p + Vector3(0.5, 0, 0.3), 0.5, 0.5, 0.76, _shade)
			_box(p + Vector3.UP * 0.76, 0.46, 0.43, 0.4, IVORY if key.x % 3 else SUN)
		elif jitter < -0.96:
			_box(p + Vector3(0.2, 0, 0.3), 1.62, 0.56, 0.28, _shade.lerp(_bright, 0.34))


func _cascade() -> void:
	# An inset river and a tall stepped fall from the high spring.
	for z in range(-15, 34):
		var a := Vector3(_river_x(z), -1.2, z)
		var b := Vector3(_river_x(z+1), -1.2, z+1)
		var bank := Vector3.RIGHT * 3.8
		_quad(a-bank, a+bank, b+bank, b-bank, _water.lerp(_foam, 0.12 + 0.075 * sin(z)))
		var streak := Vector3(1.35 * sin(5.7*z), 0.1, 0)
		_box(a + streak, 0.48, 1.68, 0.06, _foam.lerp(_water, 0.42))
	for fall: Vector3 in [Vector3(_river_x(-15), 4.6, -14.9), Vector3(8, -1.2, 33.9)]:
		var length := 5.88 if fall.z < 0 else 5.85
		for i in range(-3, 4):
			var lip := fall + Vector3(i * 0.61, 0.0, 0.26 * cos(i))
			_box(lip - Vector3.UP * length, 0.63, 0.5, length, _foam if i in [-3, -1, 2] else _water)
		_course(fall - Vector3.UP * length, 3.7, 2.1, 0.28, _foam)


# Keep the story's distant landmarks intact. On the trail, give them
# terraces, steps and small pools of lamplight at the scale of the keeper.
func _high_place() -> void:
	var p := SUMMIT
	# The three outer ports share earlier districts' lighting, but their
	# silhouettes belong to the trail. Keep the north jetties clear.
	var outer := _road.first in [81, 90, 99]
	if outer:
		_shade_at(p, 7.7)
		_course(p, 7.8, 6.8, 1.4, _cliff, 0.89, 8, PILLAR)
	else:
		_monument(_id, p)
		if _id in [0, 8]:
			return
	var stone := _cliff.lerp(_bright, 0.28)
	var trim := _bright.lerp(IVORY, 0.30)
	_course(p + Vector3.UP * 1.39, 7.22, 6.34, 0.22, stone, 0.98, 8, stone)
	_course(p + Vector3.UP * 1.62, 5.89, 5.32, 0.08, DEEP, 1.0, 8, _shade.lerp(DEEP, 0.38))
	for i in 6:
		var front := p + Vector3(0, 0.91 - i * 0.35, 4.7 + i * 0.75)
		_box(front, 4.0, 0.82, 0.83, stone.lerp(trim, 0.32 if i % 2 else 0.18))
	for side: int in [-1, 1]:
		var foot := p + Vector3(3.3 * side, 1.55, 4.68)
		_box(foot, 1.15, 1.1, 1.6, _cliff)
		_box(foot + Vector3.UP * 1.6, 0.74, 0.74, 0.92, BLOOM)
		_box(foot + Vector3.UP * 2.52, 1.25, 1.1, 0.36, COPPER)
	if outer:
		match _road.first:
			81: _tide_ship(p)
			90: _tolling_bell(p)
			99: _morning_star(p)
		return
	match _id:
		1:
			for i in 3:
				var base := p + Vector3(i * 4.2 - 4.2, 1.68, 1.9 - i * 1.9)
				var h := 2.92 + i * 3.3
				_box(base, 3.85, 3.85, 0.67, stone)
				_box(base + Vector3.UP * (h - 0.44), 3.86, 3.86, 0.44, BLUE)
				_box(base + Vector3.UP * (h + 0.86), 3.42, 3.42, 0.45, trim)
				for j in i:
					_box(base + Vector3(0, 0.9 + j * 2.5, 1.72), 1.12, 0.35, 1.1, BLUE)
					_box(base + Vector3(0, 1.14 + j * 2.5, 1.94), 0.42, 0.12, 0.62, BLOOM)
		2:
			var heart := p + Vector3(0, 8.3, 0.12)
			for i in 32:
				var angle := i * TAU / 32
				var v := Vector3(cos(angle), sin(angle), 0)
				var w := Vector3(-v.y, v.x, 0)
				var length := 1.38 if i % 4 == 0 else 0.74
				var tip := v * 6.8 + heart
				_quad(tip - w * 0.18, tip + w * 0.18, tip + w * 0.18 - v * length,
						tip - w * 0.18 - v * length, IVORY if i % 4 == 0 else BLUE)
		3:
			for j in 2:
				var floor_pos := p + Vector3.UP * (1.4 + 6.3 * j)
				var width := 18.0 - 4.0 * j
				_box(floor_pos + Vector3.UP * 3.52, width - 0.3, 11.8, 0.33, DUSK)
				for k in range(-2, 3):
					_box(floor_pos + Vector3(k * 1.91, 0.45, 3.85), 0.32, 0.35, 2.76, DUSK)
				for side: int in [-1, 1]:
					var eave := floor_pos + Vector3(side * (width * 0.5 - 0.51), 4.48, 0)
					_box(eave, 0.96, 12.0, 0.45, COPPER)
					_box(eave + Vector3(0, 0.3, 5.4), 0.96, 1.2, 0.81, SUN)
		4:
			_course(p + Vector3.UP * 10.2, 4.7, 4.7, 0.46, COPPER, 1, 8, SUN)
			for side: int in [-1, 1]:
				var pane := p + Vector3(2.35 * side, 5.12, 3.26)
				_box(pane, 1.0, 0.45, 1.86, INK)
				_box(pane + Vector3(0, 0.25, 0.28), 0.58, 0.12, 1.16, BLOOM)
		5:
			_course(p + Vector3.UP * 1.8, 4.85, 4.85, 0.55, BLUE, 0.8, 8, Color("#dd90e5"))
			for i in 6:
				var a := i * PI / 3
				_jewel(p + Vector3(cos(a) * 4.8, 3.32, sin(a) * 3.48), 1.18, Color("#ffb4c9"))
		6:
			for i in 5:
				_course(p + Vector3(-6 + 3 * i, 1.6, 2.7 + i % 2), 1.32, 1.12,
						3 + i % 3, Color("#6eabbf"), 0.26, 5, IVORY)
		9:
			for side: int in [-1, 1]:
				var base := p + Vector3(5.5 * side, 1.46, 0)
				_box(base, 3.65, 4.8, 1.29, BLUE)
				_box(base + Vector3.UP * 8.94, 5.55, 6.0, 0.49, BLUE)
				_box(base + Vector3.UP * 9.43, 5.24, 5.76, 0.24, SUN)
				for j in 2:
					var slit := base + Vector3(0, 2.16 + 3.22 * j, 2.16)
					_box(slit, 1.28, 0.3, 2.26, BLUE)
					_box(slit + Vector3(0, 0.4, 0.22), 0.59, 0.1, 1.32, BLOOM)


# A two-sail tide ship in dry dock. The cloth bows out from the mast,
# with a dark seam under each batten and a coral pennant at the masthead.
func _tide_ship(p: Vector3) -> void:
	var keel := p + Vector3.UP * 1.7
	_course(keel, 5.4, 1.92, 0.84, BLUE, 1.18)
	_course(keel + Vector3.UP * 0.84, 6.37, 2.27, 1.50, Color("#a5463d"), 1.29)
	_course(keel + Vector3.UP * 2.34, 8.26, 2.96, 0.48, SUN, 1.0, 8, DUSK)
	for x in range(-4, 5, 2):
		_box(p + Vector3(x, 3.23, 2.51), 0.86, 0.27, 0.57, BLOOM)
	_box(p + Vector3(0.76, 4.48, 0), 0.66, 0.78, 13.4, COPPER)
	_box(p + Vector3(0.76, 17.73, 0), 0.92, 1.0, 0.57, SUN)
	_quad(p + Vector3(1, 17.64, 0), p + Vector3(6, 17.96, 0),
			p + Vector3(4.5, 16.51, 0), p + Vector3(1, 16.05, 0), ROSE)
	for side: int in [-1, 1]:
		var canvas := IVORY if side < 0 else Color("#82e6f2")
		var mast := p + Vector3(0.76 + side * 0.48, 5.24, 0.0)
		var beam := 7.1 if side < 0 else 5.2
		var tip := mast + Vector3(side * beam, 0.64, 0.38)
		var rise := 10.59 if side < 0 else 8.33
		for i in 5:
			var t := (i + 1) / 5.0
			var root := mast + Vector3.UP * (rise / 5.0)
			var spread := beam * (1.0 - 0.85 * t) + 0.61 * sin(t * PI)
			var end := root + Vector3(side * spread, 0.64, 0.38 + sin(t * PI) * 1.48)
			_quad(mast, tip, end, root, canvas.lerp(_bright, 0.33 * (1.0 - t)))
			var seam := Vector3(0, 0.19, 0.06)
			_quad(mast + Vector3.BACK * 0.06, tip + Vector3.BACK * 0.06,
					tip + seam, mast + seam, COPPER if side < 0 else BLUE)
			mast = root
			tip = end
	_box(p + Vector3(7.23, 4.49, 0.51), 0.33, 0.35, 1.15, COPPER)
	_jewel(p + Vector3(7.23, 6.20, 0.51), 0.66, BLOOM)


# A flared bronze tide bell. Pull the clapper towards the quay so it
# remains visible under the lip at both chart camera angles.
func _tolling_bell(p: Vector3) -> void:
	var patina := Color("#42b7a8")
	var bronze := Color("#e69048")
	for side: int in [-1, 1]:
		var post := p + Vector3(side * 6.37, 1.7, 0)
		_box(post, 2.34, 3.19, 1.25, BLUE)
		_box(post + Vector3.UP * 1.25, 1.43, 1.52, 10.98, DUSK)
		_box(post + Vector3(-0.37, 1.25, 0.79), 0.26, 0.08, 10.98, COPPER)
		for y: float in [1.25, 10.96]:
			_box(post + Vector3.UP * y, 1.88, 2.02, 0.61, patina)
		_box(post + Vector3.UP * 13.45, 1.25, 1.44, 0.74, SUN)
	_box(p + Vector3.UP * 13.64, 16.45, 2.48, 1.55, DUSK)
	_box(p + Vector3.UP * 15.19, 16.82, 2.72, 0.34, patina)
	_course(p + Vector3.UP * 12.20, 1.07, 1.02, 1.46, COPPER)
	_course(p + Vector3.UP * 5.62, 5.21, 2.96, 0.64, SUN, 1.0, 12)
	_course(p + Vector3.UP * 6.26, 5.21, 2.96, 1.56, bronze, 0.71, 12)
	_course(p + Vector3.UP * 7.82, 3.70, 2.10, 3.60, bronze, 0.86, 12)
	_course(p + Vector3.UP * 11.42, 3.18, 1.81, 1.05, SUN, 0.44, 12)
	_course(p + Vector3.UP * 7.87, 3.86, 2.22, 0.53, patina, 1.0, 12)
	_box(p + Vector3(0, 3.61, 1.47), 0.57, 0.57, 2.05, COPPER)
	_jewel(p + Vector3(0, 3.56, 1.47), 1.12, BLOOM)
	_jewel(p + Vector3(0, 9.76, 2.02), 0.82, IVORY)


# A brass armillary with crossed meridians. Tilt the eight-point compass
# towards the lens to keep the long rays distinct on the overview.
func _morning_star(p: Vector3) -> void:
	_course(p + Vector3.UP * 1.7, 5.55, 4.42, 0.67, COPPER, 0.83, 8, SUN)
	_course(p + Vector3.UP * 2.37, 3.38, 2.62, 3.30, BLUE, 0.57)
	_course(p + Vector3.UP * 5.67, 0.94, 0.94, 4.55, COPPER, 0.72)
	var hub := p + Vector3.UP * 10.22
	var north := Vector3(0, 0.81, -0.59)
	var face := Vector3(0, 0.59, 0.81)
	for side: int in [-1, 1]:
		var axis := (Vector3.RIGHT + north * (0.57 * side)).normalized()
		var minor := (north - Vector3.RIGHT * (0.57 * side)).normalized()
		var span := minor * 4.42 + face * (2.32 * side)
		var prev := hub + axis * 8.42
		for i in range(1, 33):
			var angle := i * TAU / 32.0
			var next := hub + axis * (8.42 * cos(angle)) + span * sin(angle)
			_quad(prev, next, next.lerp(hub, 0.105), prev.lerp(hub, 0.105),
					SUN if side == 1 else _bright)
			if i % 8 == 0:
				_jewel(next, 0.59, IVORY)
			prev = next
	var peak := hub + face * 1.91
	for i in 8:
		var a := TAU * i / 8.0
		var ray := Vector3.RIGHT * cos(a) + north * sin(a)
		var edge := north * cos(a) - Vector3.RIGHT * sin(a)
		var tip := hub + ray * (7.0 if i % 2 == 0 else 3.89)
		var root := hub + ray * 1.97
		_quad(peak, root - edge * 0.82, tip, peak, SUN)
		_quad(peak, tip, root + edge * 0.82, peak, IVORY)
	_jewel(peak, 1.31, Color("#76fff1"))


# A compact silhouette for the coast. Emit just the lit front panes
# as quads on the map's unlit mesh, without a node for each apartment.
func _city_block(foot: Vector3, s: float, seed: int) -> void:
	var upper: bool = Grid.upper(_id)
	var h: float = minf(33.0 + foot.z - foot.y, s * (12.0 if upper else 9.2))
	if h < 1.68:
		return
	var w: float = 4.7 + 0.45 * (seed % 3)
	var strip: Color = Grid.RELAY[_id] if seed % 3 == 1 else Grid.BUS[_id]
	var stone: Color = _cliff.lerp(_bright, 0.37 if upper else 0.18)
	var ledge: Vector3 = foot + Vector3.UP * h
	_box(foot - Vector3.UP * 3.1, w, 4.22, h + 3.1, DEEP)
	_box(ledge, w + 0.46, 4.65, 0.43, stone)
	_box(ledge + Vector3.UP * 0.43, w - 0.31, 4.06, 0.17, _cliff)
	_box(ledge + Vector3(0.0, 0.60, 1.72), w - 0.82, 0.33, 0.12, strip)
	_box(ledge + Vector3(-0.84, 0.60, -0.37), 2.14, 2.16, 0.86, stone)
	for j: int in 3:
		_box(ledge + Vector3(-0.84, 1.46, -0.94 + 0.53 * j), 1.42, 0.28, 0.14, _cliff)
	if seed % 2 == 0:
		var antenna: Vector3 = ledge + Vector3(1.27, 0.60, -0.87)
		_box(antenna, 0.28, 0.33, 2.24, stone)
		_box(antenna + Vector3.UP * 2.24, 0.37, 0.38, 0.34, strip)
	var front: Vector3 = foot + Vector3(0.0, 0.0, 2.18)
	_box(front + Vector3.RIGHT * (w * 0.45), 0.34, 0.36, h, stone)
	var start: Vector3 = front + Vector3(0.38 - 0.5 * w, 0.43, 0.0)
	for j: int in floori(h / 1.28):
		var row: Vector3 = start + Vector3.UP * (1.28 * j)
		for i: int in (1 if upper else 4):
			var index: int = (seed * 11 + j * 5 + i * 3) % 13
			if not upper and index < 4:
				continue
			var tint: Color = strip if upper or index > 6 else SUN
			var tone: Color = tint.lerp(stone, 0.56 if index % 3 == 0 else 0.15)
			var corner: Vector3 = row + Vector3.RIGHT * (i * (w - 0.86) * 0.25)
			var length: Vector3 = Vector3.RIGHT * (w - 1.22 if upper else 0.62)
			var down: Vector3 = Vector3.DOWN * (0.30 if upper else 0.51)
			_quad(corner, corner + length, corner + length + down, corner + down, tone)


func _village() -> void:
	_course(SUMMIT - Vector3.UP * 6, 9.2, 8.0, 6.0, _cliff, 0.93, 8, _shade)
	_high_place()
	# Break up the silhouette with a ridge of tall trees and a low foreground
	# thicket. Furniture and planting stay away from the clear walking lane.
	for side: int in [-1, 1]:
		for n in 19:
			var x := side * (6 + (n * 7 + _id) % 17)
			var z := -6 - ((n * 3 + _id) % 8) if n < 13 else 10 + ((n + _id) % 6)
			var key := Vector2i(x, z)
			if not _land.has(key) or _track.has(key) and _track[key].x < 2.3:
				continue
			var foot := Vector3(x * STEP, _land[key], z * STEP)
			var scale := 0.78 + fposmod(n * 1.61 + _id * 0.45, 0.72)
			if z < -9:
				scale *= 0.83
			if _obscures_stop(foot, scale):
				continue
			if z > 0:
				scale *= 0.62
			if z < 0 and n % 5 != 4:
				_city_block(foot, scale, n + _id * 3 + side + 1)
			elif n == 0 or (n == 5 and _id in [0, 4]):
				_course(foot - Vector3.UP * 4.8, 4.7, 4.1, 5, _cliff, 0.84, 6, _shade)
				if _id in [0, 3, 4, 9]:
					_house(foot + Vector3.UP * 0.2, ROSE if _id in [0, 3] else BLUE)
				else:
					_jewel(foot + Vector3.UP * 3.3, 2.2, _bright)
			elif _id in [6, 9] and n % 3 == 0:
				_course(foot, 4.0, 3.2, 8.2 * scale, _bright, 0.1, 6)
			else:
				_grove(foot, scale, n)
		for j in 4:
			var rock := Vector3(side * (51 + (j * 7 + _id) % 6), SEA, -18 + (j * 11 + _id * 5) % 46)
			_course(rock, 2.1, 2.5, 3.5 + j, _cliff, 0.56, 6, _shade)
			_course(rock + Vector3(2.5, 0, 2.5), 1.4, 1.2, 2, _cliff, 0.45, 6, _turf)


func _pave() -> void:
	# The dark footing of each slab is also visible from the sea.
	var glint := _bright.lerp(Color("#abc9d1"), 0.52)
	for at: Vector2i in _road.cells:
		var p := _road.cells[at]
		var target := _road.destination(at)
		if target >= 0:
			_jetty(p, target, _road.is_tip(at))
			continue
		var pier := not _road.cells.has(at + Vector2i.DOWN)
		var lamp := _road.station(at) >= 0
		_box(p + Vector3.DOWN * 3.35, Trail.TILE - 0.14, Trail.TILE - 0.14, 1.76, _cliff)
		# The moon catches the upper bevel. A short strip of brass folds
		# over the edge below a lamp and weathered slate shows between.
		if pier:
			_box(p + Vector3(0, -1.21, 3.14), 5.65, 0.18, 0.22, glint.lerp(DEEP, 0.42))
		if not _road.cells.has(at + Vector2i.UP):
			_box(p + Vector3(-0.64, -0.02, -2.96), 3.89, 0.17, 0.066, glint)
		if lamp:
			var socket := p + Vector3(Trail.LENS.x, 0.02, Trail.LENS.z)
			_course(socket, 1.51, 1.55, 0.17, DEEP)
			_course(socket + Vector3.UP * 0.17, 1.30, 1.31, 0.17, COPPER, 1.0, 8, DUSK)
			for side: int in [-1, 1]:
				var corner := p + Vector3(2.43 * side, 0.01, 2.49)
				_box(corner, 0.68, 0.27, 0.08, SUN)
				_box(corner + Vector3(0.20 * side, 0, -0.38), 0.27, 0.51, 0.08, COPPER)
			if pier:
				_box(p + Vector3(0, -1.47, 3.16), 0.60, 0.28, 0.77, COPPER)
				_box(p + Vector3(0, -0.86, 3.18), 0.60, 0.27, 0.23, SUN)
		elif posmod(at.x * 5 + at.y + _id, 3) == 0:
			var moss := p + Vector3(-2.43, 0.02, 2.32 if pier else -2.16)
			_box(moss, 1.16, 0.86, 0.11, _leaf.lerp(DEEP, 0.46))
			for n in 3:
				_box(moss + Vector3(-0.46 + 0.47 * n, 0, 0.47 * cos(n * 2.41)), 0.48, 0.46, 0.34 + 0.20 * n, _leaf.lerp(glint, n * 0.20))
			if pier:
				_box(moss + Vector3(0.43, 0.74, 0), 0.58, 0.58, 0.46, IVORY)
		if _has_river and absf(p.x - _river_x(p.z)) < 4.6:
			for side: int in [-1, 1]:
				_box(Vector3(p.x + side * 2.2, SEA, p.z), 0.97, 0.97, p.y - SEA - 2.8, DUSK)


func _timber(at: Vector3, vertical: bool, length: float, width: float, h: float, colour: Color) -> void:
	if vertical:
		_box(at, width, length, h, colour)
	else:
		_box(at, length, width, h, colour)


func _jetty(p: Vector3, target: int, end: bool) -> void:
	var dir := _road.outward(target)
	var forward := Vector3(dir.x, 0, dir.y)
	var across := Vector3(-dir.y, 0, dir.x)
	var vertical := dir.y != 0
	var grain: Color = Color("#364366").lerp(_bright, 0.22)
	_timber(p + Vector3.DOWN * 1.05, vertical, Trail.TILE, 5.82, 0.76, DUSK)
	for i in 5:
		var board := p + forward * ((i - 2) * Trail.TILE / 5.0) + Vector3.DOWN * 0.36
		_timber(board, vertical, Trail.TILE / 5.0 - 0.08, 5.84, 0.36, grain.darkened(0.13 * (i % 2)))
		if i == 1 or i == 3:
			for edge: int in [-1, 1]:
				_box(board + across * 2.30 * edge + Vector3.UP * 0.36, 0.24, 0.24, 0.07, DUSK)
	for edge: int in [-1, 1]:
		_timber(p + across * (2.86 * edge) + Vector3.DOWN * 0.61, vertical, Trail.TILE, 0.26, 0.72, Grid.BUS[_id])
		var post := p + forward * 2.69 + across * (edge * 2.77)
		_box(Vector3(post.x, SEA, post.z), 0.82, 0.82, post.y - SEA + 0.77, DUSK)
		_box(post + Vector3.UP * 0.65, 1.04, 1.04, 0.28, COPPER)
		if end:
			_box(post + Vector3.UP * 0.93, 0.86, 0.86, 1.18, IVORY)
			_box(post + Vector3.UP * 2.11, 1.09, 1.09, 0.30, DUSK)
			_box(post + Vector3.UP * 2.41, 0.77, 0.77, 0.24, COPPER)


# Thin painted glass, fixed to the lantern. Using the same depth buffer as
# the kitten keeps the flame behind its ears when it crosses the lamp.
func finial(rows: Array, palette: Array) -> ArrayMesh:
	var unit := 0.24
	var width := String(rows.front()).length()
	for y in rows.size():
		var row: String = rows[y]
		var x := 0
		while x < width:
			var start := x
			var tone := row[x]
			x += 1
			while x < width and row[x] == tone:
				x += 1
			if tone == ".":
				continue
			var top := Vector3(start - 0.5 * width, 0.5 * rows.size() - y, 0) * unit
			var across := Vector3.RIGHT * (x - start) * unit
			var down := Vector3.DOWN * unit
			_quad(top, top + across, top + across + down, top + down, Color(palette[int(tone)]))
	return _finish()


func paw_shadow() -> ArrayMesh:
	_course(Vector3.ZERO, 1.78, 1.04, 0.03, DEEP)
	return _finish()


func _obscures_stop(p: Vector3, scale: float) -> bool:
	for lamp: Vector3 in _road.cells.values():
		if p.z < lamp.z - 4.5:
			continue
		var gap := p - lamp
		var relative := gap.z * 0.60 - gap.y * 0.80
		if absf(gap.x) < 5.6 + scale * 2.8 and relative < scale * 8.0 + 3.2:
			return true
	return false


func _grove(foot: Vector3, s: float, seed: int) -> void:
	if _id == 8:
		_tree(foot, s, _id)
		return
	var maple := _id in [1, 3, 5]
	var glacial := _id in [6, 9]
	var sun := Color("#fea956") if _id != 5 else Color("#ef99b8")
	var bark := Color("#3f2830") if maple else _cliff
	_box(foot, 0.92*s, 1.14*s, 5.9*s, bark)
	# Staggered, broken crowns catch the moonlight on the left. Keep the
	# trees at the south edge lower than the nearest lantern's glass.
	var height := 3.8 if maple else 5.0
	var canopy := _leaf.lerp(_bright, 0.18) if not maple else sun.lerp(bark, 0.38)
	if glacial:
		canopy = _leaf.lerp(_bright, 0.47)
	var top := canopy.lerp(_bright, 0.43 if not maple else 0.19)
	for k in 8:
		var layer := k / 3.0
		var radius := 2.32 - layer * (0.35 if maple else 0.64)
		var turn := k * 2.64 + seed
		var width := 1.8 + (1.0 if maple else 0.36) - layer * 0.39
		var at := foot + Vector3(sin(turn)*radius, height - 1.8 + layer * (1.5 if maple else 1.9), cos(turn) * radius) * s
		var tone := canopy.lerp(bark, 0.16 + 0.13 * sin(k + seed))
		var tip := top.lerp(IVORY, 0.36) if glacial else top
		var tint := tone.lerp(tip, clampf(0.22 + 0.21 * layer - 0.22 * sin(turn), 0.0, 1.0))
		_course(at, width*s, width*0.86*s, (1.86 if maple else 2.18) * s, tone, 0.78 if maple else 0.24, 5, tint)
		if k % 2 == 0:
			_box(at + Vector3(-0.46, 1.52, 0.28) * s, 1.09*s, 1.08*s, 0.58*s, tint.lerp(IVORY, 0.10))
	var crown := foot + Vector3.UP * (height + 2.0) * s
	_course(crown, 1.85*s, 1.89*s, (1.9 if maple else 3.0)*s, canopy, 0.76 if maple else 0.1, 6, top)
