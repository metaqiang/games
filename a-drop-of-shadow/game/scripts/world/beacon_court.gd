extends "res://scripts/world/harbor_masonry.gd"

## A flooded light station around the puzzle. Only the decorated coping
## follows the exact shoreline. The high stonework sits on successive
## setbacks to keep every playable cell clear even at the lowest free look.
const LANTERN := preload("res://assets/models/quay_lantern.glb")
const KEEPER := preload("res://assets/models/keeper_statue.glb")
const REEFS := [
	preload("res://assets/models/shoals/shore_00.glb"),
	preload("res://assets/models/shoals/shore_01.glb"),
	preload("res://assets/models/shoals/shore_02.glb"),
	preload("res://assets/models/shoals/shore_03.glb"),
	preload("res://assets/models/shoals/shore_04.glb"),
	preload("res://assets/models/shoals/shore_05.glb"),
	preload("res://assets/models/shoals/shore_06.glb"),
	preload("res://assets/models/shoals/shore_07.glb"),
	preload("res://assets/models/shoals/shore_08.glb"),
	preload("res://assets/models/shoals/shore_09.glb")
]
const INK := Color("#10192e")
const BRASS := Color("#a77642")
const GOLD := Color("#ecbd71")
const GLASS := Color("#ffe690")
const MORTAR := Color("#192539")
const SIDES := [-1.0, 1.0]

var _area: Vector2
var _island: int
var _stop: int
var _shrine: bool
var _stone: Color
var _cap: Color
var _shadow: Color
var _moss: Color
var _leaf: Color
var _enamel: Color
var _lamp: Color
var _random := RandomNumberGenerator.new()


func build(room: Dictionary, theme: Dictionary, stop: int, shrine: bool = false, edging: bool = false) -> ArrayMesh:
	_island = int(theme.id)
	_stop = stop
	_shrine = shrine
	_random.seed = 151 + _island * 370 + stop * 37
	var palette: Array = theme.grotto
	_shadow = MORTAR.lerp(Color(palette[1]), 0.55)
	_stone = Color("#485674").lerp(Color(theme.cliff), 0.56)
	_cap = Color("#677996").lerp(Color(theme.shade), 0.51)
	_moss = Color(theme.foliage).lerp(_shadow, 0.28)
	_leaf = Color(theme.turf).lerp(Color(theme.foliage), 0.52)
	_enamel = Color(palette[2]).lerp(_stone, 0.48)
	_lamp = GLASS.lerp(Color(palette[4]), 0.42)
	_area = Vector2(room.w, room.h) * 0.5
	if edging:
		_coping(room)
		return finish(_area)
	# The moving platform needs clearance even at the 45-degree midpoint.
	# Keep the harbour independent from the thin edging attached to tiles.
	_area = Vector2.ONE * sweep_radius(room, shrine)
	if _shrine:
		_stone = _stone.lerp(Color("#9c664b"), 0.38)
		_cap = _cap.lerp(Color("#d89c63"), 0.4)
		block(0, 0, -1.0, 64, 64, 0.37, _shadow.darkened(0.40))
		# The brass case is sunk into a stone socket. Leave room for
		# the openings on all four sides.
		block(0, 0, -0.67, _area.x * 2, _area.y * 2, 0.24, _stone)
		block(0, 0, -0.48, _area.x * 2 - 0.08, _area.y * 2 - 0.08, 0.09, _shadow)
	else:
		_far_reefs()
	for d in 4:
		axes = Basis(Vector3.UP, d * PI * 0.5).orthonormalized()
		origin = axes.z * _area[1 - d % 2]
		_wall(_area[d % 2], d)
	return finish(_area)


static func sweep_radius(room: Dictionary, shrine := false) -> float:
	var half := Vector2(room.w, room.h) * 0.5
	if shrine:
		return maxf((half + Vector2.ONE * 0.21).length(), maxf(half.x, half.y) + 0.91) + 0.14
	var radius := 0.0
	var center := CameraRig.deck_center(room)
	half += Vector2(center.x, center.z)
	var w := int(room.w)
	for i in room.c.size():
		if room.c[i] != -2:
			var tile := Vector2(i % w + 0.5, floorf(float(i) / w) + 0.5) - half
			radius = maxf(radius, (tile.abs() + Vector2.ONE * 0.5).length())
	return radius + 0.23


func _tone(c: Color, amount: float = 0.16) -> Color:
	return c.darkened(_random.randf() * amount)


func _coping(room: Dictionary) -> void:
	var w := int(room.w)
	var h := int(room.h)
	for i in w * h:
		if room.c[i] == -2:
			continue
		var tile := Vector3(i % w + 0.5 - _area.x, 0, floorf(float(i) / w) + 0.5 - _area.y)
		for d in 4:
			var next := PuzzleEngine.neighbor(room, i, d)
			if next >= 0 and room.c[next] != -2:
				continue
			var outward := Vector3(PuzzleEngine.DX[d], 0, PuzzleEngine.DY[d])
			origin = tile + outward * 0.5 + Vector3.UP * (d % 2) * 0.003
			axes = Basis(outward.cross(Vector3.DOWN), Vector3.UP, outward)
			block(0, 0.064, -0.60, 1.0, 0.29, 0.34, _shadow)
			block(0, 0.068, -0.28, 0.982, 0.255, 0.092, _tone(_stone))
			block(0, 0.13, -0.187, 0.94, 0.035, 0.013, _enamel)
			if _random.randf() < 0.34:
				block(0, 0.085, -0.184, 0.09, 0.125, 0.019, BRASS)
	# Reserve calm negative space around the path. The tide pools only
	# occupy non-playable water. Their highest point stays below a tile.
	axes = Basis.IDENTITY
	origin = Vector3.ZERO
	var sites: Array[Vector3] = []
	var start := (_island * 37 + _stop * 17) % (w * h)
	for offset in (w * h):
		var i := (start + offset) % (w * h)
		if room.c[i] != -2:
			continue
		for d in [1, 2]:
			var j := PuzzleEngine.neighbor(room, i, d)
			if j < 0 or room.c[j] != -2:
				continue
			var at := Vector3(i % w + 0.5 - _area.x, -0.53, floorf(float(i) / w) + 0.5 - _area.y)
			at += Vector3.RIGHT * 0.5 if d == 1 else Vector3.BACK * 0.5
			var open_water := true
			for other in sites:
				if other.distance_squared_to(at) < 13.0:
					open_water = false
			if not open_water:
				continue
			var yaw := 0.0 if d == 1 else PI * 0.5
			var scale_factor := 0.83 if sites.is_empty() else 0.72
			carving(REEFS[_island], at, yaw, scale_factor)
			sites.append(at)
			break
		if sites.size() == 2:
			break


func _far_reefs() -> void:
	# Beyond the stone embankments, clusters emerge again at the edge of
	# the frame. Solid rooms without an interior pool still get a coastline.
	for side: float in SIDES:
		var deep := Vector3((_area.x + 3.0) * side, -0.57, (_area.y + 0.65) * side)
		carving(REEFS[_island], deep, side * 0.38 + 0.08 * _stop, 0.97)


# Viewed clockwise from the low quay. Each letter is a structural bay.
# A is an arched spillway, W an open waterway, B a raised footbridge,
# C a collapsed landing. Rotate their arrangement between the islands.
const BAYS := ["AABA", "WBAA", "BAWC", "ACAB", "BWWA", "WABC", "CAAW", "AWBB", "CBAW", "BACA"]
const OFFSETS := [-0.84, 0.65, 0.0, 1.15, -1.18, 0.26, -0.44, 0.86, -1.06, 0.0]


func _wall(half: float, d: int) -> void:
	var bay: String = BAYS[_stop][(d + _island) % 4] if not _shrine else "A"
	# The arch and bridge need different foundations. Leave water and
	# broken steps beneath the damaged sections of the quay.
	for i in 3:
		var edge := 0.26 + 0.47 * i
		var limit := half + edge + (0.47 if d % 2 == 0 else 0.0)
		var opening := 0.71 if bay == "A" else 1.04
		if bay == "C":
			opening += 0.18 * i
		_course(-limit, -opening, edge, i)
		_course(opening, limit, edge, i)
	for sign_x: float in SIDES:
		var span := half + 0.17
		var center := sign_x * (1.43 + 0.5 * span)
		if bay == "C" and sign_x < 0:
			_parapet(center - span * 0.19, span * 0.62)
		else:
			_parapet(center, span)
		if bay == "C":
			_reef(1.52 * sign_x, 2.28, 0.82 if sign_x > 0 else 0.45)
		else:
			_post(1.38 * sign_x, 2.454, (d + _stop) % 3 != 1)
	match bay:
		"A":
			_gate()
		"B":
			_bridge()
		"W":
			_tide_pool(0, 1.31)
		"C":
			for i in 6:
				_pebble(0.55 * sin(i * 2.43), 0.74 + 0.32 * i, -0.353, 0.58)
	var corner := half + 2.31
	_pier(corner, 2.33, 1.53, 1.41)
	if (d + _stop) % 2 == 0:
		_lantern(corner, 2.33, 1.41, 0.88)
	else:
		_garden(corner, 2.33, 1.41, 0.79)
	if _shrine:
		_gallery(half, d)
		return
	# Each pair of opposing walls has a tower on one side and a guardian
	# looking out from the other. The bridges land squarely on their piers.
	var shift: float = OFFSETS[_stop] * (1.0 if d < 2 else -1.0)
	if bay == "B":
		shift = 0
	if (d + (_stop & 1)) % 4 < 2:
		_lighthouse(shift, 4.41)
	else:
		_guardian(shift, 4.07, d)
	for side: float in SIDES:
		var u := shift + 2.18 * side
		var tall := (d + _stop + int(side)) % 3 == 0
		var height := 1.69 if tall else 1.01
		_reef(u, 4.36, height)
		_garden(u, 4.36, height, 1.16)
		if (_stop + d) % 3 != 0:
			_tide_pool(side * (half + 0.59), 3.56)
		for j in 4:
			var r := 6.01 + j * 0.94
			var x := side * (_random.randf_range(1.0, 2.15) + half * 0.61)
			_reef(x, r, _random.randf_range(1.6, 4.5))


# The inner case has its own bronze gallery. Its inlaid beams become
# visible at the sides of the frame during the descent into the case.
func _gallery(half: float, side: int) -> void:
	var width := 2.0 * (half + 3.16)
	for i in 3:
		var r := 3.45 + 0.74 * i
		var length := width + 1.48 * i + (1.48 if side % 2 else 0.0)
		var wood := _stone.darkened(0.39 + i * 0.084)
		block(0, r, -0.71, length, 0.718, 0.86 + i * 0.14, wood)
		block(0, r + 0.24, 0.149 + i * 0.14, length - 0.054, 0.054, 0.021, BRASS.darkened(0.44))
	for sign_x: float in SIDES:
		var u := (half + 0.73) * sign_x
		_pier(u, 4.13, 1.18, 0.81)
		_bush(u, 4.13, 0.81, 0.92)


func _course(left: float, right: float, edge: float, tier: int) -> void:
	var base := -0.12 + tier * 0.29
	var center := edge + 0.24
	var width := right - left
	block((left + right) * 0.5, center, -0.78, width, 0.45, base + 0.78, _shadow)
	var n := ceili(width / (1.29 - 0.11 * tier))
	var length := width / n
	for j in n:
		var u := left + (j + 0.5) * length
		block(u, center, base - 0.015, length - 0.019, 0.462, 0.14, _tone(_stone, 0.31))
		block(u, center - 0.195, base + 0.124, length - 0.044, 0.049, 0.012, _tone(_cap, 0.22))
		if tier == 2 and absf(u) > 1.7 and _random.randf() < 0.63:
			_ivy(u, edge + 0.16, base + 0.13, 3)


func _bridge() -> void:
	var wood := Color("#845949").lerp(_cap, 0.36)
	for sign_x: float in SIDES:
		block(sign_x * 0.52, 1.84, -0.35, 0.16, 3.01, 0.29, _shadow)
		for i in 3:
			var r := 0.84 + i * 1.0
			block(sign_x * 0.67, r, -0.71, 0.203, 0.204, 1.08, _shadow)
			block(sign_x * 0.67, r, 0.319, 0.226, 0.228, 0.066, BRASS)
		block(sign_x * 0.67, 1.85, 0.18, 0.09, 2.10, 0.11, wood)
	for j in 11:
		var r := 0.44 + 0.261 * j
		block(_random.randf_range(-0.068, 0.068), r, -0.06, 1.36, 0.242, 0.13, _tone(wood, 0.36))
		for side: float in SIDES:
			block(0.484 * side, r, 0.069, 0.079, 0.078, 0.029, _shadow)


func _pebble(x: float, r: float, y: float, s: float) -> void:
	var h := s * _random.randf_range(0.21, 0.64)
	block(x, r, -0.75, s, s * 0.8, y + 0.75 + h, _tone(_stone, 0.22))
	block(x, r, y + h, s * 0.65, s * 0.56, s * 0.22, _tone(_moss))


func _tide_pool(x: float, r: float) -> void:
	for j in 6:
		var u := x + 0.62 * sin(j * 3.74)
		var v := r + 0.57 * cos(j * 3.74)
		if j % 3 == 0:
			_pebble(u, v, -0.405, 0.46)
		else:
			var size := _random.randf_range(0.154, 0.362)
			block(u, v, -0.404, size, 0.65 * size, 0.037, _leaf.darkened(0.33))
			block(u, v, -0.386, size * 0.69, size, 0.024, _leaf.darkened(0.27))
			if j == 1:
				block(u, v, -0.362, 0.096, 0.104, 0.065, _lamp, 0.44)


func _garden(x: float, r: float, y: float, s: float) -> void:
	match _island:
		1, 3, 5:
			# Copper cliff pines, tiered ginkgo crowns or pink cherry boughs.
			var bark := _shadow.lerp(BRASS, 0.25)
			block(x, r, y, s * 0.226, s * 0.238, s * 0.89, bark)
			for j in 3:
				var side := 1.0 if j % 2 == 0 else -1.0
				var u := x + side * s * (0.48 - 0.21 * j)
				var h := y + s * (0.36 + 0.25 * j)
				block((u + x) * 0.5, r, h, s * (0.56 - 0.16 * j), s * 0.161, 0.116, bark)
				if _island == 5:
					_bush(u, r, h + 0.043, 0.81 * s)
				else:
					var width := (1.04 if _island == 1 else 0.85) * s - j * 0.107
					block(u, r, h + 0.08, width, width * 0.88, 0.184, _moss)
					block(u, r, h + 0.25, width * 0.72, width * 0.61, 0.136, _tone(_leaf))
		2, 6, 9:
			# Violet minerals, narrow aurora spires and snowbound reef.
			var tint := _leaf.lerp(_cap, 0.26)
			for j in 5:
				var u := x + sin(j * 2.4) * s * 0.34
				var v := r + cos(j * 2.4) * s * 0.32
				var height := s * (0.96 - 0.17 * j)
				var width := (0.25 if _island == 6 else 0.40) * s
				block(u, v, y, width, width, height, _tone(_enamel))
				block(u, v, y + height, width * 0.73, width * 0.73, 0.115, _tone(tint))
				if _island != 9:
					block(u, v, y + height + 0.11, width * 0.39, width * 0.39, 0.11, tint, 0.2)
		4:
			# A striped, furled sail hoisted over a mooring cleat.
			block(x, r, y, 0.113, 0.118, 1.37 * s, BRASS)
			for j in 4:
				var width := s * (0.83 - 0.17 * j)
				block(x + 0.5 * width, r, y + s * (0.42 + 0.21 * j), width, 0.099, 0.21 * s,
						_cap if j == 1 else _leaf)
			block(x, r, y + 1.32 * s, 0.162, 0.157, 0.118, GOLD)
		7:
			# Stacked brass star dial with an inset light.
			for i in 4:
				var width := s * (0.88 - i * 0.15)
				block(x, r, y + i * 0.19, width, width, 0.19, _enamel if i % 2 else BRASS)
			block(x, r, y + 0.76, s * 0.23, s * 0.23, 0.21, GLASS, 0.79)
		8:
			for j in 5:
				var u := x + sin(j * 2.4) * s * 0.34
				var v := r + cos(j * 2.4) * s * 0.32
				var height := s * (0.58 + 0.24 * cos(j * 1.29))
				block(u, v, y, s * 0.39, s * 0.39, height, _shadow)
				block(u, v, y + height, s * 0.38, s * 0.38, 0.072, _leaf, 0.36)
				block(u, v, y + height + 0.07, s * 0.36, s * 0.36, 0.09, _tone(_stone))
		_:
			_bush(x, r, y, s)


func _parapet(x: float, span: float) -> void:
	block(x, 2.12, -0.76, span, 0.78, 1.78, _shadow)
	for tier in 3:
		var count := maxi(1, roundi(span / (1.12 if tier % 2 == 0 else 0.83)))
		var length := span / count
		for i in count:
			var u := x - span * 0.5 + length * (i + 0.5)
			block(u, 2.072, 0.38 + tier * 0.26, length - 0.021, 0.78, 0.249, _tone(_stone, 0.28))
	block(x, 2.07, 1.156, span, 0.80, 0.056, _shadow)
	block(x, 1.684, 1.15, span, 0.043, 0.035, BRASS)
	var n := ceili(span / 1.19)
	var size := span / n
	for j in n:
		var u := x - 0.5 * span + (j + 0.5) * size
		block(u, 2.065, 1.205, size - 0.023, 0.913, 0.137, _tone(_cap, 0.24))
		if _random.randf() < 0.42:
			_ivy(u, 1.83, 1.346, 5)
		elif j == n >> 1:
			_seal(u, 2.08, 1.343)
		elif _island in [1, 3, 7]:
			block(u, 2.212, 1.342, size * 0.692, 0.46, 0.154, _tone(_stone))
			block(u, 2.212, 1.496, size * 0.743, 0.48, 0.075, _cap)
		elif _island in [6, 9]:
			block(u, 2.23, 1.342, size * 0.922, 0.49, 0.087, _tone(_leaf))
			block(u + 0.136, 2.034, 1.342, size * 0.419, 0.32, 0.092, _leaf)
		elif _island == 8:
			block(u, 2.03, 1.342, size * 0.71, 0.109, 0.021, _shadow)
			block(u, 2.03, 1.361, size * 0.55, 0.046, 0.011, _enamel, 0.43)


func _seal(x: float, r: float, y: float) -> void:
	# Inset compass rose. The same metal inlay runs along the coping.
	block(x, r, y, 0.42, 0.42, 0.029, _stone)
	block(x, r, y + 0.029, 0.278, 0.278, 0.032, _shadow)
	for side: float in SIDES:
		block(x + 0.136 * side, r, y + 0.056, 0.16, 0.068, 0.011, BRASS)
		block(x, r + 0.136 * side, y + 0.056, 0.068, 0.16, 0.011, BRASS)
	block(x, r, y + 0.061, 0.131, 0.131, 0.032, _enamel)



func _post(x: float, r: float, lit: bool) -> void:
	block(x, r, -0.55, 0.68, 0.71, 1.37, _shadow)
	block(x, r, 0.80, 0.77, 0.81, 0.13, _stone)
	block(x, r, 0.93, 0.61, 0.66, 0.33, _cap)
	block(x, r, 1.26, 0.66, 0.72, 0.075, _shadow)
	block(x, r, 1.33, 0.79, 0.77, 0.093, _stone)
	if lit:
		_lantern(x, r, 1.42, 0.62)
	else:
		_bush(x, r, 1.42, 0.48)


func _pier(x: float, r: float, width: float, height: float) -> void:
	block(x, r, -0.84, width * 0.949, width * 0.949, height + 0.6, _shadow)
	block(x, r, height - 0.4, width, width, 0.22, _tone(_stone))
	block(x, r, height - 0.18, width * 0.97, width * 0.97, 0.09, _shadow)
	block(x, r, height - 0.09, width * 1.031, width * 1.031, 0.09, _tone(_cap))


func _gate() -> void:
	# Inset spillway. The stepped arch is open, with a brass grille and a
	# second row of glowing glass set well behind the shadow of its lintel.
	block(0, 2.18, -0.73, 2.65, 1.25, 1.32, _shadow)
	for i in 3:
		block(0, 1.37 - 0.47 * i, -0.54, 1.39, 0.48, 1.135 - 0.29 * i, _shadow)
	block(0, 2.08, 0.59, 2.02, 1.19, 0.048, _stone)
	block(0, 2.81, 0.55, 2.0, 0.24, 1.172, INK)
	block(0, 2.661, 0.61, 1.28, 0.041, 1.08, _lamp, 0.62)
	for j in range(-3, 4):
		block(j * 0.192, 2.59, 0.56, 0.061, 0.13, 1.26, _shadow)
	var water := Color("#397394").lerp(_enamel, 0.48)
	var crest := _cap.lerp(Color("#9fe7d6"), 0.45)
	for i in 3:
		var lip := 1.15 - i * 0.47
		var y := 0.623 - i * 0.29
		var length := 1.52 if i == 0 else 0.47
		var drop := 0.467 if i == 2 else 0.29
		block(0, lip + length * 0.5, y, 1.417, length, 0.042, water, 0.063)
		block(0, lip, y - drop, 1.416, 0.049, drop + 0.036, water.darkened(0.25), 0.063)
		for j in 5:
			var length_px := _random.randf_range(0.082, 0.212)
			block(-0.56 + j * 0.267, lip + 0.033, y + 0.041, length_px, 0.081, 0.015, _tone(crest, 0.28))
		for j in 2:
			var x := 0.719 if j else -0.719
			block(x, lip + length * 0.5, y - 0.05, 0.156, length - 0.011, 0.16, _tone(_cap))
	glow(0, 2.41, 1.34, 1.16, _lamp)
	for side: float in SIDES:
		var x := side * 0.93
		block(x, 2.36, 0.57, 0.38, 0.87, 1.18, _stone)
		block(x, 2.34, 0.64, 0.50, 0.95, 0.15, _cap)
		block(x, 2.4, 1.343, 0.5, 0.97, 0.18, _cap)
		for j in 3:
			var k := side * (0.83 - 0.26 * j)
			block(k, 2.67 + 0.074 * j, 1.523 + j * 0.153, 0.277, 0.87, 0.435 - j * 0.081, _tone(_cap))
	block(0, 2.91, 1.799, 0.346, 1.0, 0.37, BRASS)
	block(0, 2.404, 1.894, 0.162, 0.091, 0.175, GOLD)


func _ivy(x: float, r: float, y: float, count: int) -> void:
	block(x, r, y, 0.43, 0.43, 0.06, _tone(_moss))
	for side: float in SIDES:
		block(x + side * 0.138, r + 0.066 * side, y + 0.055, 0.237, 0.192, 0.063, _tone(_leaf, 0.34))
		block(x + side * 0.263, r + 0.158, y + 0.021, 0.192, 0.119, 0.054, _tone(_moss))
	for j in count:
		var u := x + 0.109 * (j - count * 0.5)
		var length := _random.randi_range(1, 6)
		for i in length:
			var leaf := _tone(_leaf, 0.33) if i == 0 or i == length - 1 else _tone(_moss)
			var reach := 0.077 * maxf(0.0, i - 2.0)
			block(u + 0.048 * (i % 2), r - 0.223 - j * 0.009 - reach, y - 0.109 - 0.113 * i, 0.114, 0.112, 0.136, leaf)


func _bush(x: float, r: float, y: float, size: float) -> void:
	var start := _random.randf_range(0, TAU)
	for i in 7:
		var a := start + i * 2.39996
		var u := x + size * 0.283 * sin(a)
		var v := r + size * 0.286 * cos(a)
		var height := size * _random.randf_range(0.16, 0.55)
		block(u, v, y, size * 0.473, size * 0.418, height, _tone(_moss, 0.31))
		var bud := _leaf if _island not in [6, 9] else Color("#aad3ed")
		block(u + size * 0.079, v, y + height, size * 0.284, size * 0.328, size * 0.131, _tone(bud, 0.34))
		if i % 3 == 1:
			block(u, v, y + height + 0.126 * size, size * 0.092, size * 0.135, size * 0.14, _lamp, 0.22)


func _reef(x: float, r: float, height: float) -> void:
	for j in 4:
		var h := height * (1.0 - j * 0.165)
		var u := x + 0.33 * (j % 2) * (-1.0 if j == 3 else 1.0)
		var v := r + (0.34 if j > 1 else -0.41) * minf(j, 1)
		block(u, v, -0.96, 1.31, 1.36, h + 0.87, _tone(_shadow, 0.45))
		block(u, v, h - 0.13, 1.36, 1.41, 0.13, _tone(_stone, 0.4))


func _lantern(x: float, r: float, y: float, s: float) -> void:
	carving(LANTERN, Vector3(x, y, r), 0.0, s)
	glow(x, r, y + 0.556 * s, 1.21 * s, GLASS)


func _lighthouse(x: float, r: float) -> void:
	_pier(x, r, 2.32, 0.65)
	glow(x, r, 2.72, 1.92, _lamp)
	var shell := _cap.lerp(Color("#e6e4d9"), 0.40)
	for tier in 4:
		var y := 0.65 + tier * 0.329
		var width := 1.63 - tier * 0.155
		var wall := Color("#ad6056").lerp(_enamel, 0.37) if tier == 1 else shell
		# Three interlocking spans make the octagonal tower and walkway.
		block(x, r, y, width, width * 0.60, 0.327, wall)
		block(x, r, y, width * 0.60, width, 0.328, wall)
		block(x, r, y, width * 0.84, width * 0.84, 0.330, wall)
		if tier in [0, 2]:
			for sign_x: float in SIDES:
				block(x, r + sign_x * width * 0.50, y + 0.061, 0.167, 0.049, 0.238, _shadow)
				block(x + sign_x * width * 0.50, r, y + 0.061, 0.049, 0.167, 0.238, _shadow)
	block(x, r, 1.964, 1.586, 1.586, 0.12, _shadow)
	block(x, r, 2.077, 1.66, 1.66, 0.06, BRASS)
	for a: float in SIDES:
		block(x + a * 0.767, r, 2.361, 0.048, 1.546, 0.059, BRASS)
		block(x, r + a * 0.767, 2.361, 1.509, 0.048, 0.059, BRASS)
		for b: float in SIDES:
			block(x + a * 0.767, r + b * 0.767, 2.135, 0.072, 0.072, 0.313, _shadow)
	block(x, r, 2.133, 1.04, 1.04, 0.91, _lamp, 0.84)
	block(x, r, 2.49, 1.09, 1.09, 0.058, BRASS)
	for a: float in SIDES:
		for b: float in SIDES:
			block(x + a * 0.51, r + b * 0.51, 2.132, 0.136, 0.136, 0.925, _shadow)
	block(x, r, 3.029, 1.38, 1.38, 0.091, _shadow)
	for j in 3:
		var size := 1.19 - 0.292 * j
		var color := _enamel.darkened(0.33 - 0.077 * j)
		if _island in [2, 6, 7, 9]:
			if _island == 9:
				color = _leaf.lerp(Color("#becfe3"), 0.54)
			block(x, r, 3.117 + j * 0.117, size, size * 0.61, 0.116, color)
			block(x, r, 3.117 + j * 0.117, size * 0.61, size, 0.119, color)
		else:
			block(x, r, 3.117 + j * 0.117, size, size, 0.118, color)
	if _island in [1, 3, 5]:
		for u: float in SIDES:
			for v: float in SIDES:
				block(x + 0.653 * u, r + 0.653 * v, 3.093, 0.219, 0.217, 0.097, _stone)
				block(x + 0.727 * u, r + 0.727 * v, 3.182, 0.111, 0.111, 0.116, BRASS)
	elif _island in [0, 4]:
		# The weather vane's point and split tail give an orientation cue.
		block(x, r, 3.567, 0.94, 0.066, 0.055, BRASS)
		block(x - 0.381, r, 3.54, 0.161, 0.204, 0.107, BRASS)
		block(x + 0.331, r, 3.587, 0.128, 0.163, 0.093, GOLD)
	block(x, r, 3.461, 0.24, 0.24, 0.261, BRASS)
	block(x, r, 3.71, 0.168, 0.168, 0.127, GOLD)


func _guardian(x: float, r: float, side: int) -> void:
	var featured := _stop not in [3, 5, 8]
	if (side % 2 == 1) == featured:
		_pier(x, r, 2.44, 0.602)
		block(x, r, 0.602, 2.134, 2.051, 0.133, _shadow)
		block(x, r, 0.729, 2.022, 1.906, 0.068, BRASS)
		var yaw := PI + (1.20 if side < 2 else -1.20)
		carving(KEEPER, Vector3(x, 0.796, r), yaw, 1.0)
		glow(x + sin(yaw) * 0.68, r + cos(yaw) * 0.68, 1.33, 0.74, GLASS)
		return
	_pier(x, r, 2.54, 1.04)
	block(x, r, 1.039, 1.984, 1.893, 0.071, _shadow)
	block(x, r, 1.109, 1.817, 1.731, 0.1, BRASS)
	block(x, r, 1.205, 1.723, 1.652, 0.079, _stone)
	block(x, r, 1.28, 1.459, 1.378, 0.475, _shadow)
	var base := origin
	var upright := axes
	origin += axes * Vector3(x, 2.017, r)
	axes = axes.rotated(Vector3.UP, 1.07 if side < 2 else -1.07)
	for sign_x: float in SIDES:
		var u := sign_x * 0.581
		block(u, -0.764, -0.828, 0.393, 0.374, 0.286, _stone)
		block(u, -0.731, -0.547, 0.326, 0.282, 0.156, _cap)
		for i in 3:
			block(u + 0.107 * (i - 1), -0.927, -0.665, 0.088, 0.176, 0.122, _tone(_cap))
	axes = axes.rotated(axes.x, 0.92)
	var relief: Array = KEEPERS[_island]
	var size := 0.156
	for row in relief.size():
		var line: String = relief[row]
		for col in line.length():
			var glyph := line[col]
			if glyph == ".":
				continue
			var paint := _cap
			var thickness := 0.60
			match glyph:
				"s":
					thickness = 0.46
					paint = _stone
				"b":
					paint = _enamel
					thickness = 0.682
				"x":
					paint = INK
					thickness = 0.732
				"e":
					paint = _lamp
					thickness = 0.743
				"g":
					paint = BRASS
					thickness = 0.70
				"n":
					paint = _cap.lerp(Color("#e0dfbf"), 0.26)
					thickness = 0.815
			for sign_x: float in SIDES:
				if col == 0 and sign_x < 0:
					continue
				block(sign_x * col * size, 0.267 - thickness * 0.5, (4 - row) * size,
						size, thickness, size, _tone(paint, 0.075), 0.83 if glyph == "e" else 0.0)
	origin = base
	axes = upright


# Central ridge to outer contour of each resident's stone relief. The
# sculpted snouts, gilding, eyes and fins have different carving depths.
const KEEPERS := [
	["..g..g.", "..b..b.", "sssssbb", "aaaaas.", "aaxxxbb", "aaxes..", "nnnasbb", "xnnas..", "aaaas..", "bggb...", ".gs...."],
	["....g..", "...sa..", "..sba..", "ssaba..", "aaaass.", "annxxs.", "aaxess.", "nnnns..", "xnaas..", "nabs...", "bbb...."],
	["b......", "ab....g", "aab..bb", "aaabbba", "aaaaaas", "nxxxxs.", "nnexs..", "naas...", "abs....", "gs.....", "b......"],
	["a.g....", "sbaa...", "sabba..", "aaaass.", "aaaxxs.", "nnexng.", "nnnnas.", "xnnaas.", "saaass.", "bggb...", ".bs...."],
	["g......", "ab.....", "aab..ss", "aaassaa", "axxbaa.", "nexbas.", "nnaaass", "ggaass.", "gaabs..", "nabs...", "s......"],
	["..as...", "..nba..", "..nba..", "..nas..", "ssaas..", "aaaas..", "aaxxs..", "aaexas.", "xnnnas.", "nnnas..", "gbbs..."],
	["g......", "bss....", "asbs...", "aasbs..", "aaasbs.", "aaaxxas", "nnneaas", "annas..", "s.s.bs.", "b.b.b..", "e...e.."],
	["....as.", ".g.aaa.", ".bbaaas", "abnaabs", "bgaabs.", "bxexs..", "bgaabs.", "abnaabs", ".bbaaas", ".g.aaa.", "....as."],
	[".....b.", "...g.b.", "..gsaba", "..ssaa.", "aaxxbbs", "aaeass.", "nnnnsas", "aaaasa.", "baabsas", "sbbs.a.", "....s.."],
	["b......", "ass....", "aaas...", "aaaas..", "annnas.", "anxxas.", "anexas.", "gnnnas.", "ggnas..", "nnnbs..", "babs..."]
]
