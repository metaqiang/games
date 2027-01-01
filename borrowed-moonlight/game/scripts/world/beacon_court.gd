extends "res://scripts/world/harbor_masonry.gd"

## A flooded light station around the puzzle. Only the decorated coping
## follows the exact shoreline. The high stonework sits on successive
## setbacks to keep every playable cell clear even at the lowest free look.
const Grid := preload("res://scripts/world/district_lights.gd")
const LIMESTONE := Color("#b6b7ad")
const CONCRETE := Color("#889494")
const SLATE := Color("#516369")
const BASALT := Color("#27393e")
const VOID := Color("#102026")
var _lamp_tint: Color
const MOSS := Color("#52665d")
const SIDES := [-1.0, 1.0]

var keeper_pose := Transform3D.IDENTITY
var tide_lamps := PackedVector3Array()
var _area: Vector2
var _island: int
var _stop: int
var _random := RandomNumberGenerator.new()


func build(room: Dictionary, theme: Dictionary, stop: int, edging: bool = false) -> ArrayMesh:
	_island = int(theme.previous_id)
	_stop = stop
	_lamp_tint = Grid.RELAY[_island].lerp(Color("#fff1d4"), 0.25)
	_random.seed = 151 + _island * 370 + stop * 37
	_area = Vector2(room.w, room.h) * 0.5
	if edging:
		_coping(room)
		return _finish_district()
	# The moving platform needs clearance even at the 45-degree midpoint.
	# Keep the harbour independent from the thin edging attached to tiles.
	_area = Vector2.ONE * sweep_radius(room)
	for d in 4:
		axes = Basis(Vector3.UP, d * PI * 0.5).orthonormalized()
		origin = axes.z * _area[1 - d % 2]
		_wall(_area[d % 2], d)
	return _finish_district()


func _finish_district() -> ArrayMesh:
	var result := finish(_area)
	var face := result.surface_get_material(0) as ShaderMaterial
	face.set_shader_parameter("concrete", Grid.STONE[_island])
	face.set_shader_parameter("conduit", Grid.BUS[_island])
	face.set_shader_parameter("window", Grid.RELAY[_island])
	return result


static func sweep_radius(room: Dictionary) -> float:
	var half := Vector2(room.w, room.h) * 0.5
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
			block(0, 0.064, -0.60, 1.0, 0.29, 0.34, BASALT)
			block(0, 0.068, -0.28, 0.982, 0.255, 0.092, _tone(SLATE))
			block(0, 0.13, -0.187, 0.94, 0.035, 0.013, CONCRETE)
			if (i * 7 + d + _stop) % 3 == 0 and not room.gaps.has(i):
				# A small brass repair strap lies below the tread. The upper
				# surface stays unmarked even when this edge faces the moon.
				block(0.29, 0.092, -0.289, 0.076, 0.136, 0.129, Color("#c68958"), 0.23)
				block(0.29, 0.11, -0.16, 0.043, 0.056, 0.018, _lamp_tint, 0.46)


# Viewed clockwise from the low quay. Each letter is a structural bay.
# A is an arched spillway, W an open waterway, B a raised footbridge,
# C a collapsed landing. Rotate their arrangement between the islands.
const BAYS := ["AABA", "WBAA", "BAWC", "ACAB", "BWWA", "WABC", "CAAW", "AWBB", "CBAW", "BACA"]
const OFFSETS := [-0.84, 0.65, 0.0, 1.15, -1.18, 0.26, -0.44, 0.86, -1.06, 0.0]


# World directions +Z, +X, -Z, -X, shared with the lagoon. Outlets are
# never attached to the turning puzzle, including during a quarter turn.
static func bay_at(stop: int, island: int, d: int) -> String:
	return BAYS[stop][(d + island) % 4]


func _wall(half: float, d: int) -> void:
	var bay := bay_at(_stop, _island, d)
	var offset := (_island + _stop + d) % 4
	# Four asymmetric arms, each extending past only its clockwise corner.
	# No wall crosses the platform's circular sweep, even on small levels.
	for side: float in SIDES:
		var reach := half - 1.14
		var x := side * (1.12 + reach * 0.5)
		_bank(x, reach, side, (offset + int(side > 0.0) * 2) % 4)
	_corner(half, offset)
	# The north bay leaves the frame in widescreen. Put the watch on a
	# side pier, visible at both desktop aspect ratios without zooming out.
	var cat_side := d == (1 if (_stop & 1) else 3)
	match bay:
		"A":
			_spillway(offset, cat_side)
		"B":
			_viaduct(offset)
		"C":
			_steps(0.0, 0.20, 1.64, 9, true)
		"W":
			# Looking through a pair of fins, down to the water.
			for side: float in SIDES:
				block(side * 0.94, 2.12, -1.2, 0.17, 2.47, 1.89, SLATE)
	var shift: float = OFFSETS[_stop] * (1.0 if d < 2 else -1.0)
	if cat_side:
		_keeper(clampf(shift, -0.21, 0.21), d)
	else:
		_arch(shift, half, offset)
	# A tiny navigation light is the only signal at the waterline.
	var hook := (1.56 + 0.22 * offset) * (1.0 if offset in [0, 1] else -1.0)
	block(hook, 0.39, -0.80, 0.39, 0.39, 0.79, BASALT)
	carving(RELAY_MODEL, Vector3(hook, -0.01, 0.39), 0.0, 0.47, _lamp_tint, Grid.BUS[_island])
	glow(hook, 0.39, 0.26, 0.45, _lamp_tint)
	tide_lamps.append(origin + axes * Vector3(hook, 0.26, 0.39))


# The large casts are staggered in plan as well as height. Where a wall
# would run uninterrupted, cut a service well between the two pours.
func _bank(x: float, span: float, side: float, kind: int) -> void:
	var inward := x - side * span * 0.5
	var top := 1.18 + 0.14 * kind
	var length := span - 0.028
	if kind == 1:
		_steps(inward + side * span * 0.36, 0.26, span * 0.69, 8, false)
		block(x + side * span * 0.36, 1.56, -1.04, span * 0.265, 1.62, 1.56, SLATE)
	else:
		var lip := 0.77 if kind != 3 else 1.09
		block(x, lip + 0.51, -1.04, length, 1.04, 1.08, BASALT)
		block(x, lip + 0.49, 0.04, length, 1.06, 0.32, _tone(CONCRETE))
		block(x, lip + 0.74, 0.36, length, 0.61, 0.12, SLATE)
		# Rain fence and a recessed slot, kept behind the face of the stone.
		if kind == 2:
			block(x, 1.61, 0.48, length, 0.29, 0.37, SLATE)
			block(x, 1.437, 0.51, length * 0.67, 0.052, 0.07, Grid.BUS[_island], 0.71)
		if length >= 1.55:
			var jetty := x + side * length * (0.15 if kind == 3 else -0.16)
			if kind != 2:
				_pilot_light(jetty, lip + 0.21, side)
			_tide_garden(x + side * length * (-0.19 if kind == 3 else 0.20), lip - 0.045, side, kind)
	# Coffer: two uprights and a wide overhanging cap. The central slot
	# remains open from above so the buried conduit has a real shadow.
	var joint := span * (0.27 if kind < 2 else 0.58)
	var gap := minf(span * 0.21, 0.81)
	var foot := 1.99 if kind == 1 else 1.74
	block(x, 2.72, -1.10, length, 1.35, 1.15, VOID)
	var service := inward + side * (joint + gap * 0.5)
	for i in 2:
		var start := 0.0 if i == 0 else joint + gap
		var width := joint if i == 0 else span - start
		var h := top * (0.64 if i == 1 and kind in [0, 2] else 1.0)
		var u := inward + side * (start + 0.5 * width)
		block(u, foot + 0.85, -0.85, width - 0.024, 1.66, h + 0.79, _tone(CONCRETE, 0.09))
		block(u, foot + 0.81, h - 0.062, width - 0.016, 1.75, 0.093, _tone(LIMESTONE, 0.13))
		if i == 0 and kind in [0, 2] and width > 0.62:
			# Survey marks on the inner lip repeat the optical code of the district.
			# The conductor pulses in the masonry shader, with no added point lights.
			var line := u - side * width * 0.32
			var signal_color := Grid.BUS[_island]
			block(line, foot + 0.67, h + 0.032, 0.13, 1.34, 0.012, BASALT)
			block(line, foot + 0.55, h + 0.045, 0.033, 1.00, 0.013, signal_color, 0.71)
			for pin in 2 + _island % 3:
				block(line + side * 0.041, foot + 1.11 + 0.053 * pin, h + 0.045, 0.06, 0.028, 0.014, signal_color, 0.71)
		# A few roof vents catch oblique shadows. Leave the planting beds
		# and inspection slots bare so the skyline keeps its large shapes.
		if i == 1 and width > 1.03 and kind in [0, 1, 3]:
			_exchanger(u, foot + 0.77, h + 0.031, minf(width - 0.24, 1.64))
		if i == 0 and kind == 3:
			_moss(u, foot - 0.071, h + 0.035, width * 0.56)
	for i in 2:
		var cable := service + (i - 0.5) * gap * 0.42
		block(cable, foot + 0.82, 0.22 + i * 0.15, gap * 0.26, 1.73, 0.17, SLATE)
		block(cable, foot - 0.024, -0.54, gap * 0.26, 0.18, 0.85 + i * 0.15, BASALT)
	if kind in [0, 3]:
		block(service, foot + 0.62, top - 0.48, gap + 0.12, 0.31, 0.27, _tone(SLATE))
		block(service, foot + 0.451, top - 0.41, gap * 0.8, 0.04, 0.041, _lamp_tint, 0.86)
	if kind == 3 and _island in [0, 1, 5, 8] and span > 1.6:
		var place := inward + side * joint * 0.52
		carving(BLOSSOM, Vector3(place, top + 0.027, foot + 0.80), 2.98 + side * 0.37, 0.78)
	# Far wall, seen beyond the cut. Shift the roofline from bank to bank.
	var high := 1.91 + 0.53 * float(kind % 3)
	block(x + side * 0.38, 4.63, -1.45, length - 0.72, 2.35, high + 1.45, _tone(SLATE))
	block(x + side * 0.38, 4.51, high, length - 0.73, 2.59, 0.27, _tone(CONCRETE))
	if kind == 1:
		# The landward end of the steps stops below a shadowed inspection slit.
		var lintel := inward + side * span * 0.72
		block(lintel, foot + 0.39, top + 0.032, span * 0.38, 0.143, 0.024, BASALT)
		block(lintel, foot + 0.39, top + 0.056, span * 0.34, 0.048, 0.018, _lamp_tint, 0.69)
		for k in 2:
			block(lintel + (0.12 + 0.045 * k) * span * side, foot + 0.69,
				top + 0.039, 0.045, 0.27, 0.027, SLATE)
	if kind == 0:
		for k in 3:
			block(x + side * 0.30, 3.452, 1.11 + 0.26 * k, length - 0.79, 0.31, 0.16, BASALT)


# The small harbour lights hang over the wet step. The mast, cap and
# panes share the existing masonry batch and the same lantern response.
func _pilot_light(u: float, v: float, side: float) -> void:
	var brass := Color("#c88a5d")
	var glass := Grid.RELAY[_island].lerp(Color("#ffdc96"), 0.48)
	var tall := _island in [3, 4, 8]
	var cap := 1.56 if tall else 1.32
	var lens := u + side * 0.36
	block(u, v, 0.36, 0.31, 0.32, 0.095, BASALT)
	block(u, v, 0.454, 0.18, 0.18, 0.075, brass, 0.19)
	block(u, v, 0.52, 0.109, 0.114, cap - 0.41, SLATE)
	block(u + side * 0.16, v, cap, 0.74, 0.11, 0.09, BASALT)
	block(u, v, cap + 0.11, 0.16, 0.16, 0.05, brass, 0.24)
	block(lens, v, cap - 0.137, 0.05, 0.06, 0.16, BASALT)
	block(lens, v, cap - 0.16, 0.27, 0.26, 0.061, brass, 0.31)
	var base := cap - (0.59 if tall else 0.46)
	block(lens, v, base, 0.208, 0.204, cap - base - 0.16, glass, 0.89)
	block(lens, v, base - 0.048, 0.25, 0.24, 0.048, BASALT)
	if tall:
		block(lens, v, base + 0.20, 0.224, 0.22, 0.04, SLATE)
	glow(lens, v - 0.02, base + 0.15, 0.83, glass)


# Irregular silhouettes on the outer parapet. Lower islands have trailing
# leaves, the upper stations grow pale branching frost, the kiln has coals.
func _tide_garden(u: float, v: float, side: float, kind: int) -> void:
	var frost := Grid.upper(_island)
	var leaf := Color("#3e9f92").lerp(Grid.BUS[_island], 0.26)
	if frost:
		leaf = Grid.BUS[_island].lerp(Color("#a6d6ff"), 0.52)
	elif _island == 8:
		leaf = Color("#cb603f")
	elif _island in [1, 5]:
		leaf = Color("#c970a6")
	for j in 5:
		var seed := posmod(j * 13 + kind * 7 + _stop + _island, 9)
		var x := u + side * (j - 2) * 0.154
		var z := v + float(seed % 3) * 0.08
		var rise := 0.10 + 0.034 * seed
		var root := Vector3(x, 0.348, maxf(z, v + 0.031))
		var lean := side * (0.062 * (j - 2) + 0.023 * (seed % 3 - 1))
		var width := 0.043 if frost else 0.073
		var tint := leaf.lerp(Color("#637888"), 0.32)
		var shoot := Vector3(lean, 0.148 + rise, -0.085 - 0.038 * (seed % 3))
		reed(root, shoot, width, tint.darkened(0.053 * (seed % 5)))
		reed(root, Vector3(lean - 0.135 * side, rise * 0.66 + 0.084, -0.206), width * 0.86, tint.darkened(0.26))
		if seed % 3 == 0:
			if not frost:
				reed(root, Vector3(lean, -0.19 - rise, -0.183), width * 0.77, tint.darkened(0.40))
			reed(root + shoot * 0.88, Vector3(0.013 * side, 0.112, -0.027), 0.044, _lamp_tint, true)


func _exchanger(u: float, v: float, y: float, span: float) -> void:
	block(u, v, y, span, 0.87, 0.076, SLATE)
	block(u, v - 0.025, y + 0.076, span - 0.14, 0.64, 0.015, VOID)
	var count := maxi(3, floori((span - 0.19) / 0.17))
	var pitch := (span - 0.19) / float(count)
	for i in count:
		var x := u + (float(i) - 0.5 * float(count - 1)) * pitch
		# A row of slits under the louvres fills with light as fires go out.
		# Encode the centre of each pane in the unused 0.38–0.54 band.
		var rank := (i + 0.5) / float(count)
		block(x - pitch * 0.47, v - 0.025, y + 0.092, pitch * 0.39, 0.51, 0.012, _lamp_tint, 0.38 + 0.16 * rank)
		block(x, v - 0.025, y + 0.091, pitch * 0.51, 0.62, 0.077, BASALT)
	block(u - span * 0.21, v - 0.439, y + 0.021, span * 0.34, 0.018, 0.033, Grid.BUS[_island], 0.71)


func _corner(half: float, kind: int) -> void:
	# An asymmetric return leaves a pool of quiet dark water under each pier.
	var height := 1.11 + 0.27 * kind
	block(half + 1.73, 2.51, -1.2, 3.39, 1.78, 1.20 + height, _tone(CONCRETE))
	block(half + 2.44, 0.76, -1.2, 1.86, 1.48, 1.19 + height, _tone(CONCRETE))
	block(half + 0.88, 1.21, -0.74, 1.78, 0.67, 1.26, SLATE)
	block(half + 2.91, 3.46, -0.89, 5.72, 0.078, 0.94 + height, BASALT)
	block(half + 4.65, 4.63, -1.42, 2.32, 2.37, height + 2.74, _tone(SLATE))
	# An L-shaped splice seen from above, with three small brass clamps.
	# Keep the chase on the bank, outside the turntable's swept volume.
	var bus := Grid.BUS[_island]
	block(half + 2.51, 0.91, height - 0.009, 0.20, 1.08, 0.018, BASALT)
	block(half + 2.51, 0.91, height + 0.009, 0.060, 1.025, 0.012, bus, 0.71)
	block(half + 2.51, 2.23, height + 0.001, 0.20, 1.19, 0.018, BASALT)
	block(half + 2.51, 2.21, height + 0.019, 0.060, 1.15, 0.012, bus, 0.71)
	block(half + 2.15, 2.80, height + 0.001, 0.52, 0.20, 0.018, BASALT)
	block(half + 2.18, 2.80, height + 0.019, 0.58, 0.060, 0.012, bus, 0.71)
	for k in 3:
		block(half + 2.51, 2.16 + k * 0.13, height + 0.031, 0.25, 0.045, 0.02, _lamp_tint, 0.23)
	if kind == 2:
		block(half + 1.32, 2.58, height, 1.47, 1.34, 0.47, CONCRETE)


func _steps(x: float, start: float, width: float, count: int, broken: bool) -> void:
	for i in count:
		if broken and i in [2, 6]:
			continue
		var y := i * 0.159 - 0.36
		var v := start + i * 0.244
		block(x, v, y, width, 0.23, 0.137, _tone(LIMESTONE, 0.22))
		if i % 3 == 0 and not broken:
			block(x, v, -0.97, width * 0.67, 0.19, y + 0.96, BASALT)


func _spillway(kind: int, low: bool) -> void:
	# A single slit in the monolith feeds a stepped weir. The cascade and
	# water shader use the exact same centreline on every bearing.
	var top := 1.02 if low else 1.31 + kind * 0.17
	block(0, 2.69, -1.18, 2.21, 0.42, top + 1.18, VOID)
	block(0, 2.435, 0.84, 1.32, 0.09, 0.081, _lamp_tint, 0.86)
	for side: float in SIDES:
		block(0.925 * side, 2.145, -1.04, 0.351, 1.26, 1.04 + top, _tone(CONCRETE))
	if not low:
		block(0, 2.43, top - 0.21, 2.23, 0.83, 0.36, _tone(LIMESTONE))
		# A reveal between the two castings catches backlight on the sill.
		block(0, 2.072, top + 0.15, 1.12, 0.043, 0.018, BASALT)
		block(-0.32, 2.072, top + 0.168, 0.36, 0.021, 0.011, _lamp_tint, 0.77)
	glow(0, 2.29, 0.91, 0.69, _lamp_tint)
	for i in 3:
		var lip := 1.15 - 0.47 * i
		var y := 0.55 - i * 0.29
		var length := 1.36 if i == 0 else 0.47
		var drop := 0.47 if i == 2 else 0.29
		block(0, lip + length * 0.5, -0.84, 1.39, length, y + 0.83, BASALT)
		block(0, lip + length * 0.5, y, 1.4, length, 0.038, SLATE, 0.063)
		block(0, lip, y - drop, 1.4, 0.041, drop + 0.036, SLATE, 0.063)


func _viaduct(kind: int) -> void:
	# Two cantilevered spans across a deliberately empty shaft.
	for side: float in SIDES:
		var y := 0.39 + 0.19 * kind if side < 0 else 0.24
		var z := 1.37 if side > 0 else 2.56
		block(side * 0.14, z, y, 2.54, 0.46, 0.18, _tone(LIMESTONE))
		block(side * 0.86, z, -0.83, 0.18, 0.38, y + 0.82, SLATE)


func _arch(x: float, half: float, kind: int) -> void:
	var h := 2.68 + 0.31 * kind
	block(x, 4.02, -1.42, 3.15, 1.29, 1.55, VOID)
	for side: float in SIDES:
		block(x + side * 1.31, 4.27, -1.42, 0.54, 1.8, h + 1.42, _tone(SLATE))
	block(x, 4.224, h - 0.57, 2.07, 1.74, 0.57, _tone(SLATE))
	block(x, 4.16, h, 3.281, 1.93, 0.38, CONCRETE)
	block(x, 4.898, 0.0, 2.14, 0.27, h, VOID)
	block(x + 0.82, 4.722, 0.23, 0.053, 0.082, h - 0.90, _lamp_tint, 0.76)
	block(x, 6.02, -1.45, half * 1.6, 0.81, h + 3.61, SLATE)


func _keeper(x: float, d: int) -> void:
	var z := 3.84
	block(x, z, -1.37, 2.41, 1.79, 1.956, SLATE)
	block(x, z, 0.586, 2.43, 1.87, 0.16, LIMESTONE)
	# A projecting service ledge carries the keeper clear of the spillway.
	block(x, 2.91, 0.586, 2.12, 0.79, 0.16, SLATE)
	block(x, 2.51, 0.64, 1.46, 0.039, 0.041, Grid.BUS[_island], 0.71)
	z = 3.19
	var yaw := PI + (1.20 if d < 2 else -1.20)
	keeper_pose = Transform3D(axes * Basis(Vector3.UP, yaw), origin + axes * Vector3(x, 0.746, z))
	glow(x + sin(yaw) * 0.68, z + cos(yaw) * 0.68, 1.24, 0.57, _lamp_tint)


func _moss(x: float, r: float, y: float, span: float) -> void:
	for j in 6:
		var u := x + (j / 5.0 - 0.5) * span * 0.48
		var size := 0.062 + _random.randf() * 0.086
		block(u, r + 0.087, y, size, size * 1.4, 0.032, _tone(MOSS))
		block(u, r, y - size, size * 0.71, 0.04, size + 0.023, _tone(MOSS))
