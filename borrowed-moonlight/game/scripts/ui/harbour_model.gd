extends RefCounted

## One flat-shaded mesh per island. All dimensions are in the same local space
## as the trail markers. Colour is baked per face for the small pixel viewport.
const INK := Color("#192743")
const IVORY := Color("#fff2ce")
const SUN := Color("#ffc55c")
const BLOOM := Color("#fff9a4")
const PILLAR := Color("#e6e4d9")
const ROSE := Color("#ec6754")
const BLUE := Color("#315184")
const BEACON_BASE := Vector3(0, 0, -22)
const LAMP := BEACON_BASE + Vector3(0, 12.9, 3.1)
const HUB := Vector3(0, 10.0, -17.5)
const FALL := Vector3(8, 0, 34)
const STREAMS := [0, 1, 4, 8]
const MAST_LAMP := Vector3(7.1, 5.4, 0.4)
const SHORES := [
	Vector2(-51,-3), Vector2(-46,-14), Vector2(-34,-17), Vector2(-29,-24),
	Vector2(-19,-29), Vector2(-11,-28), Vector2(-6,-33), Vector2(9,-33),
	Vector2(21,-29), Vector2(24,-25), Vector2(36,-24), Vector2(39,-17),
	Vector2(47,-12), Vector2(50,-4), Vector2(48,9), Vector2(51,15),
	Vector2(46,24), Vector2(40,29), Vector2(32,30), Vector2(25,34),
	Vector2(16,32), Vector2(11,34), Vector2(5,34), Vector2(-2,36),
	Vector2(-14,33), Vector2(-22,35), Vector2(-31,30), Vector2(-39,29),
	Vector2(-46,23), Vector2(-48,14), Vector2(-46,9), Vector2(-51,4)
]
var _vertices := PackedVector3Array()
var _paint := PackedColorArray()
var _indices := PackedInt32Array()
var _turf: Color
var _leaf: Color
var _cliff: Color
var _bright: Color
var _shade: Color
# The distant islands in the story scene keep their own palette.
var moonlit := false


func _finish() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_COLOR] = _paint
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, colour: Color) -> void:
	# Caps and points use only the first triangle.
	var start := _vertices.size()
	for point: Vector3 in [a, b, c]:
		_vertices.append(point)
		_paint.append(colour)
	_indices.append(start)
	_indices.append(start + 1)
	_indices.append(start + 2)
	if d != a and d != c:
		_vertices.append(d)
		_paint.append(colour)
		_indices.append(start)
		_indices.append(start + 2)
		_indices.append(start + 3)


# Low-poly tapered courses. A negative height is useful for the bottom half
# of a jewel. Normals have no impact on these unlit, double-sided faces.
func _course(base: Vector3, width: float, depth: float, height: float, colour: Color,
		taper: float = 1.0, sides: int = 8, lid: Color = Color.TRANSPARENT) -> void:
	var top := base + Vector3.UP * height
	var prev := Vector3.ZERO
	for i in range(sides + 1):
		var theta := (i - 0.5) * TAU / sides
		var p := Vector3(width * cos(theta), 0, depth * sin(theta))
		if sides == 4:
			p *= sqrt(2.0)
		if i > 0:
			var angle := (i - 1.0) * TAU / sides
			var shade := 0.32 + 0.26 * cos(angle + 0.6)
			var wall := colour.lerp(INK, shade)
			if moonlit:
				# A cool grazing light on the left, dark eaves on the right.
				wall = colour.lerp(INK, 0.13 + 0.82 * shade)
				if colour == BLOOM:
					wall = Color("#ffb353").lerp(BLOOM, 1.0 - shade)
			var first := _vertices.size()
			_quad(base + prev, base + p, top + p * taper, top + prev * taper, wall)
			if moonlit and height >= 2.0 and colour != BLOOM:
				# Light the crown but keep the roots in shade.
				_paint[first] = wall.lerp(INK, 0.24)
				_paint[first + 1] = _paint[first]
				var crown := wall.lerp(Color("#b2e2ff"), 0.26 - 0.37 * shade)
				_paint[first + 2] = crown
				_paint[-1] = crown
			if taper > 0:
				_quad(top, top + prev * taper, top + p * taper, top,
						colour if lid == Color.TRANSPARENT else lid)
		prev = p


func _box(base: Vector3, width: float, depth: float, h: float, colour: Color) -> void:
	_course(base, width * 0.5, depth * 0.5, h, colour, 1.0, 4)


func _shade_at(p: Vector3, radius: float) -> void:
	var shadow := _turf.lerp(_cliff, 0.38)
	if moonlit:
		shadow = _turf.lerp(INK, 0.56)
	_course(p + Vector3(radius * 0.25, 0.03, 0.35), radius, radius * 0.7, 0.04, shadow)


func island(id: int, info: Dictionary) -> ArrayMesh:
	_turf = Color(info.turf)
	_leaf = Color(info.foliage)
	_cliff = Color(info.cliff)
	_bright = Color(info.highlight)
	_shade = Color(info.shade)
	if moonlit:
		# Keep amber and blossom fields warm under the blue skylight.
		_turf *= Color("#a088b8") if id in [3, 5, 8] else Color("#869bbc")
		_cliff = _cliff.lerp(Color("#122044"), 0.38)
		_shade = _shade.lerp(Color("#21345f"), 0.32)
		_leaf = _leaf.lerp(Color("#1c3159"), 0.24)
		_bright = _bright.lerp(Color("#c1eaff"), 0.20)
	_coast(id)
	if id in STREAMS:
		_stream(id)
	_scenery(id)
	# Clumps of trees framing the landmark and the two open paths.
	for spot: Vector3 in [Vector3(-41,-9,1.2), Vector3(-31,-16,0.84), Vector3(-23,-16,1.6),
			Vector3(-13,-23,1.0), Vector3(15,-21,1.15), Vector3(24,-16,0.8),
			Vector3(31,-16,1.45), Vector3(43,-8,0.96), Vector3(44,12,1.15),
			Vector3(-44,10,0.88), Vector3(-25,13,0.58), Vector3(25,12,0.68)]:
		if id == 6 or (id in [2, 7] and spot.z < 1.0 and spot.y < 0.0):
			continue
		if id in [1, 4, 9] and absf(spot.x) < 32 and spot.y < 0:
			continue
		_tree(Vector3(spot.x, 0, spot.y), spot.z, id)
	# Outlying skerries, tufts and small angular formations on the tidal shelf.
	for side: int in [-1, 1]:
		for idx in 4:
			var p := Vector3(side * (51 + (idx * 7 + id) % 5), -7.0, -18 + (idx * 11 + id * 5) % 46)
			var radius := 1.4 + (idx + id) % 3
			_course(p, radius, radius * 0.9, radius * 1.45, _cliff, 0.54, 6, _shade)
			_course(p + Vector3(3,-0.1,4), 1.4, 1.3, 2.0, _cliff, 0.54, 6, _turf)
		for idx in 26:
			var x := 4.0 + (idx * 13 + id * 7) % 37
			var z := -13.0 + (idx * 19 + id * 3) % 40
			if side > 0 and x < 11.5:
				continue
			var p := Vector3(side * x, 0.08, z)
			_box(p, 1.45, 0.8, 0.09, _shade.lerp(_turf, 0.44))
			if idx % 3 == 0:
				_box(p + Vector3(0.5, 0.1, 0.0), 0.45, 0.45, 0.86, _leaf)
				_box(p + Vector3(0.5, 1.0, 0.0), 0.85, 0.7, 0.54, IVORY if idx % 2 else SUN)
	_monument(id, BEACON_BASE)
	# Grass catches the late light on the lip of each bank.
	for n in 19:
		var p := Vector3(-35.0 + n * 3.86, 0.1, 28.4 + 0.4 * sin(id + n))
		if absf(p.x - 8.0) < 3.0 or absf(p.x) > 30.0:
			continue
		_box(p, 1.8, 0.65, 0.3, _shade)
		_box(p + Vector3(0.6,0.2,0.1), 0.6, 0.6, 0.64 + (n % 3) * 0.4, _leaf)
		_box(p + Vector3(-0.3,0.25,0.1), 0.5, 0.6, 0.6, _bright)
	return _finish()


# Follow the existing fan of shoreline triangles. Each ring adds only 32
# vertices, with one shared light sample at each seam and no per-frame work.
func _moon_field(shelf: PackedVector3Array, id: int) -> void:
	var start := _vertices.size()
	_vertices.append(Vector3.ZERO)
	_paint.append(_moon_patch(Vector3.ZERO, 0.0, id))
	var count := shelf.size()
	for r: float in [0.19, 0.35, 0.51, 0.64, 0.78, 0.87, 0.93]:
		var ring := _vertices.size()
		for i in count:
			var p := shelf[i] * r
			_vertices.append(p)
			_paint.append(_moon_patch(p, r, id))
			var a := ring + (i + count - 1) % count
			var b := ring + i
			if ring == start + 1:
				_indices.append_array(PackedInt32Array([start, a, b]))
			else:
				_indices.append_array(PackedInt32Array([a - count, a, b, b, b - count, a - count]))


func _moon_patch(p: Vector3, r: float, id: int) -> Color:
	# Broken bands of moonlight through the cloud cover. The centre stays
	# quiet, with the strongest contrast at the foot of the trees and bank.
	var ray := p.x - p.z * 0.66 + 2.6 * sin(p.z * 0.18 + id)
	var light := 0.9 * (1.0 - smoothstep(1.0, 17.0, absf(ray + 8.0)))
	light += 0.50 * (1.0 - smoothstep(0.0, 11.0, absf(ray - 18.0)))
	var c := _turf.lerp(INK, 0.07 + 0.24 * smoothstep(0.61, 0.88, r))
	c = c.lerp(_bright, 0.30 * light + 0.13 * smoothstep(0.87, 0.93, r))
	if id in [0, 3, 4]:
		# Lanterns in the two cottages, or under the temple eaves.
		var door := Vector2(0.0, -17.0) if id == 3 else Vector2(14.0, -10.0)
		if id == 4:
			door = Vector2(19.0, -11.0)
		var distance := Vector2(absf(p.x), p.z).distance_to(door)
		c = c.lerp(SUN, 0.52 * (1.0 - smoothstep(0.0, 9.5, distance)))
	return c


func _coast(id: int) -> void:
	var shelf := PackedVector3Array()
	for i in SHORES.size():
		var p: Vector2 = SHORES[i]
		if i not in [21, 22]:
			var bend := 1.0 + sin(id * 5.0 + i * 2.7) * 0.05
			p *= bend
			match id:
				1, 3:
					# Square-cut ledges along the eastern and western banks.
					if absf(p.x) > 36:
						p.x = signf(p.x) * maxf(absf(p.x), 44.0)
					if p.y > 27:
						p.y = 32 + 3 * floorf(sin(p.x * 0.17))
				2:
					# Two horns sweep around the tidal inlet.
					if p.y < -14.0:
						p.y += 7 * cos(p.x * 0.14)
				4:
					if p.y < -16.0:
						p.y -= 4.5 * sin(p.x * 0.21)
				5, 7:
					var lobes := 4.0 * cos(7 * p.angle()) if id == 5 else 5.0 * sin(5 * p.angle())
					p += p.normalized() * lobes
				9:
					if p.y < -18:
						p.y = -26.0 + floorf(p.y / 14.0) * 2
			if id in [1, 3, 8]:
				p = p.snapped(Vector2(3, 3))
			elif id in [2, 6, 9] and i % 3 == 1:
				p += p.normalized() * (3.0 if id != 6 else 5.0)
		if i in [17, 18, 19, 24, 25, 26, 27]:
			p.y = maxf(p.y, 30.0)
		shelf.append(Vector3(p.x, 0, p.y))
	if moonlit:
		_moon_field(shelf, id)
	for i in shelf.size():
		var a := shelf[i - 1]
		var b := shelf[i]
		var seabed := Vector3.DOWN * 7.0
		var bright := _bright.lerp(_turf, 0.53 + sin(i * 7.4) * 0.15)
		var stone := _cliff.lerp(INK, 0.32 + 0.24 * sin(i * 1.42))
		if moonlit:
			var gleam := clampf(0.42 - (a.x + a.z) * 0.007 + sin(i * 7.4) * 0.11, 0.08, 0.91)
			bright = _turf.lerp(_bright, gleam)
		else:
			_quad(Vector3.ZERO, a * 0.93, b * 0.93, Vector3.ZERO, _turf)
		_quad(a * 0.93, b * 0.93, b, a, bright)
		_quad(a, b, b + Vector3.DOWN * 1.3, a + Vector3.DOWN * 1.3, _shade)
		_quad(a + Vector3.DOWN * 1.3, b + Vector3.DOWN * 1.3, b * 0.94 + seabed, a * 0.94 + seabed, stone)
		if moonlit:
			# Only the submerged edge catches the turquoise light of the tide.
			var bounce := stone.lerp(Color("#3d9cac"), 0.29 + 0.11 * sin(i * 1.42))
			_paint[-1] = bounce
			_paint[-2] = bounce
		_quad(a * 0.94 + seabed, b * 0.94 + seabed, b * 1.035 + seabed, a * 1.035 + seabed, _cliff.lerp(_bright, 0.42))
		_quad(a * 1.035 + seabed, b * 1.035 + seabed, b * 1.048 + seabed, a * 1.048 + seabed, _bright)
		if a.z > 0 and i not in [22, 23]:
			if id in [6, 9]:
				for j in 3:
					var icicle := a.lerp(b, 0.17 + j * 0.25) + Vector3(0,-0.18,0.35)
					_course(icicle, 0.64, 0.72, -2.0 - (i + j) % 4, _bright, 0.04, 4)
			_course(a * 0.99 + seabed, 2.15, 1.8, 3.0 + (i * 3) % 4, _cliff, 0.74, 6, _shade)
			var grass := a.lerp(b, 0.54)
			_box(grass + Vector3.DOWN * 2.7, 0.6, 0.8, 2.9, _leaf)
			_box(grass + Vector3(0.7,-1.6,0), 0.8, 0.9, 1.8, _shade)


func _stream(id: int) -> void:
	var water := Color("#fc7844") if id == 8 else Color("#45bace").lerp(_cliff, 0.28)
	var glow := Color("#ffd745") if id == 8 else _bright.lerp(Color("#91f4fb"), 0.68)
	var previous := Vector3(6, 0.12, -21)
	for j in range(1, 12):
		var next := Vector3(8.0 + sin(j * TAU / 11.0), 0.12, -21 + j * 5)
		var bank := Vector3.RIGHT * 1.75
		_quad(previous - bank * 0.5, previous + bank, next + bank, next - bank * 0.5, water)
		_quad(previous - bank, previous - bank * 0.5, next - bank * 0.5, next - bank, glow)
		previous = next
	_box(FALL + Vector3.DOWN * 6.8, 3.5, 0.8, 7.0, glow)
	_box(FALL + Vector3(0.65,-6.9,0.56), 1.34, 0.3, 7.0, water)
	_course(FALL + Vector3(0.0,-6.8,0.7), 4.25, 2, 0.14, glow)
	for z: float in [-3.0, 23.0]:
		for j in 5:
			_box(Vector3(5 + j * 1.45, 0.22, z), 1.35, 3.0, 0.54, Color("#d79359"))


func _scenery(id: int) -> void:
	# Each island has a different use for its quiet strip of land above the paths.
	match id:
		0, 4:
			for side: int in [-1, 1]:
				var p := Vector3(side * 19.0, 0, -14)
				if id == 0:
					p = Vector3(side * 14.0, 0, -13.0)
				_house(p, ROSE if id == 0 else BLUE)
			if id == 4:
				for x: float in [-31.0, 31.0]:
					var jetty := Vector3(x, 0.08, -22.0)
					for i in 7:
						_box(jetty + Vector3(0,0,-1.54 * i), 5.0, 1.42, 0.38, Color("#c38968"))
					for i: float in [-2.0, 2.0]:
						_box(jetty + Vector3(i,-7,-8.6), 0.7, 0.8, 9.0, _cliff)
		1:
			for n in 6:
				var x := (-1 if n < 3 else 1) * (16 + 7 * (n % 3))
				var p := Vector3(x, 0, -15 - (n * 3) % 4)
				var h := float(1 + (n * 5) % 3)
				for i in 3:
					_course(p + Vector3.UP * (i * h), 6.3 - i, 5.1 - i, h, _shade, 0.91, 6, _turf)
				_course(p + Vector3.UP * (3 * h), 4.1, 3, 0.6, SUN, 1.0, 6, _bright)
		2, 5, 7:
			for side: int in [-1, 1]:
				var p := Vector3(side * 15, 0.18, -10)
				_course(p, 6.7, 3.76, 0.11, _shade)
				_course(p + Vector3.UP * 0.10, 5.8, 3.16, 0.17, Color("#5574a1") if id != 7 else _cliff)
				for n in 5:
					var spot := p + Vector3((n * 7) % 9 - 4, 0.38, (n * 9) % 5 - 2)
					if id == 5:
						_course(spot, 1.52, 0.89, 0.2, Color("#64a69a"))
						_course(spot + Vector3.UP * 0.18, 0.72, 0.58, 0.52, IVORY)
					else:
						_box(spot, 0.87 + sin(n), 0.46, 0.1, _bright)
		3:
			for side: int in [-1, 1]:
				var p := Vector3(side * 14,0,-12)
				_box(p, 7.4, 1.6, 0.46, _shade)
				for x: float in [-2.0, 2.0]:
					_box(p + Vector3.RIGHT * x, 0.62, 0.7, 5.3, ROSE)
				_box(p + Vector3.UP * 3.6, 6.4, 0.7, 0.5, ROSE)
				_box(p + Vector3.UP * 5.2, 7.1, 1.4, 0.65, _cliff)
		6:
			for side: int in [-1, 1]:
				for n in 8:
					var p := Vector3(side * (13 + n * 4.5), 0, -17.5 + n * 0.96 + sin(n * 3.4) * 3.2)
					_shade_at(p, 3.8)
					_course(p, 3.7, 3.7, 3.5 + n % 3, _shade, 0.8, 6, _bright)
					_course(p + Vector3.UP * 3.0, 2.82, 2.2, 4.6 + (n * 7) % 6, _bright, 0.0, 6)
		8:
			for side: int in [-1, 1]:
				var p := Vector3(side * 18,0.17,-9)
				_course(p, 5.3, 3.5, 0.22, _cliff)
				_course(p + Vector3.UP * 0.2, 4.2, 2.8, 0.32, ROSE)
				_course(p + Vector3.UP * 0.5, 3.1, 1.6, 0.26, SUN)
		9:
			for side: int in [-1, 1]:
				for j in 6:
					var p := Vector3(side * (10.0 + j * 3.24), 0, -20 + 0.6 * j)
					_box(p, 3.0, 3.0, 4 + (j % 3) * 0.7, Color("#8dbce6"))
					_box(p + Vector3.UP * (4 + (j % 3) * 0.7), 3.2, 3.2, 0.8, IVORY)
				_tree(Vector3(side * 18.0, 0, -12), 1.18, id)


func _house(p: Vector3, roof: Color) -> void:
	_shade_at(p, 4.2)
	_box(p, 5.4, 4.0, 3.0, IVORY)
	_course(p + Vector3.UP * 3.0, 3.7, 2.74, 2.0, roof, 0.3, 4)
	_box(p + Vector3(1.52,3.1,-0.6), 0.76, 0.86, 2.8, _cliff)
	_box(p + Vector3(-0.9,0.0,2.06), 1, 0.48, 2.03, _cliff)
	_box(p + Vector3(1.12,1.1,2.06), 1.3, 0.48, 1.2, BLOOM if moonlit else SUN)


func _tree(pos: Vector3, s: float, id: int) -> void:
	_shade_at(pos, 3.35 * s)
	if id == 8:
		for j in 3:
			_course(pos + Vector3(j * 1.6 - 1.6, 0, j % 2), s * 1.4, s * 1.3,
					(2 + (j * 3) % 4) * s, _cliff, 1, 6, _shade if j else SUN)
		return
	_box(pos, s, s, 4.0 * s, Color("#884664"))
	if id in [1, 3, 5]:
		var blossom := Color("#ffaf55") if id != 5 else Color("#ff9ec6")
		for j in 3:
			var base := pos + Vector3(-1.45 + j * 1.45, 2.0 + (j % 2) * 2.0, j % 2) * s
			_course(base, 2.6 * s, 2.4 * s, 2.6 * s, blossom, 0.85, 6, blossom.lerp(IVORY, 0.36))
	else:
		for j in 3:
			var colour := _leaf.lerp(_turf, 0.22 * j)
			if id in [4, 6, 9] and j == 2:
				colour = IVORY.lerp(_bright, 0.6)
			_course(pos + Vector3.UP * (1.8 + 1.65 * j) * s, (3.0 - j * 0.5) * s,
					(2.8 - j * 0.5) * s, 3.7 * s, colour, 0.12, 6)


func _monument(id: int, p: Vector3) -> void:
	_shade_at(p, 9.6)
	if id == 0:
		# The keeper’s beacon includes its own stepped landing in the GLB.
		return
	_course(p, 7.8, 6.8, 1.4, _cliff, 0.89, 8, PILLAR)
	match id:
		1: # Three ascending ruins at Duskfell.
			for i in 3:
				var foot := p + Vector3(i * 4.2 - 4.2, 1.4, 1.9 - i * 1.9)
				var h := 3.2 + 3.3 * i
				_box(foot, 3.4, 3.4, h, IVORY)
				_box(foot + Vector3.UP * h, 4.0, 4.0, 0.86, SUN)
				_box(foot + Vector3(0,h - 2.1,1.72), 0.92, 0.35, 1.8, BLUE)
			_jewel(p + Vector3(4.2, 14.7, -2.0), 1.9, Color("#7bffde"))
		2, 7:
			var ring := p + Vector3.UP * 8.3
			for i in 24:
				var a := Vector3(cos(i * TAU / 24), sin(i * TAU / 24), 0)
				var b := Vector3(cos((i + 1) * TAU / 24), sin((i + 1) * TAU / 24), 0)
				_quad(ring + a * 5.0, ring + b * 5.0, ring + b * 7.0, ring + a * 7.0,
						SUN if id == 7 else _bright)
				_quad(ring + a * 7.0, ring + b * 7.0, ring + b * 7.0 + Vector3.FORWARD * 1.7,
						ring + a * 7.0 + Vector3.FORWARD * 1.7, BLUE)
				if id == 2:
					_quad(ring, ring + a * 5.0, ring + b * 5.0, ring, Color("#6339b7"))
			_jewel(ring, 2.4, Color("#78fefd") if id == 7 else IVORY)
		3:
			for j in 2:
				var floor_pos := p + Vector3.UP * (1.4 + 6.3 * j)
				_box(floor_pos, 9.4 - 2 * j, 7.0, 3.85, ROSE)
				for k: float in [-2.4, 0.0, 2.4]:
					_box(floor_pos + Vector3(k,0,3.5), 1.48, 0.5, 3.0, BLOOM)
				_box(floor_pos + Vector3.UP * 3.85, 18 - 4 * j, 12, 0.68, SUN)
				_course(floor_pos + Vector3.UP * 4.5, 8.5 - 2 * j, 5.5, 3.0, Color("#26766c"), 0.24, 4)
			_box(p + Vector3.UP * 15, 0.68, 0.68, 2.0, SUN)
		4:
			_course(p + Vector3.UP * 1.4, 4.8, 4.8, 9, IVORY, 0.65)
			_course(p + Vector3.UP * 10.4, 4.4, 4.4, 5, BLUE, 0.03)
			_box(p + Vector3(0,1.4,4.15), 2.2, 0.6, 3.3, BLUE)
		5:
			_jewel(p + Vector3.UP * 8.24, 5.0, Color("#ffd0fc"))
			for i: float in [-1.0, 1.0]:
				_jewel(p + Vector3(i * 6.4,6.0,0), 1.5, Color("#8cffe8"))
		6:
			for i in 5:
				var foot := p + Vector3(-6 + i * 3, 1, i % 2)
				_course(foot, 3.0, 2.7, 14 - absf(i - 2) * 3.4, _bright if i % 2 == 0 else Color("#97c1ff"), 0.15, 6)
		8:
			_course(p, 11, 10.2, 12, _cliff, 0.43, 10, ROSE)
			_course(p + Vector3.UP * 12, 3.45, 3.45, 0.4, SUN)
			_quad(p + Vector3(-2,12.45,3.6),p + Vector3(0,12.45,4.6),
					p + Vector3(3,0.4,10.3), p + Vector3(1,0.4,10.3), ROSE)
		9:
			for x: float in [-5.5, 5.5]:
				_box(p + Vector3(x,1,0), 3.0, 4.2, 9.8, _bright)
				_course(p + Vector3(x,10.8,0), 2.7, 3.1, 5.6, IVORY, 0.04, 4)
			_box(p + Vector3.UP * 10.3, 11.2, 3, 1.7, Color("#88b4ed"))
			_jewel(p + Vector3.UP * 6.0, 2.6, IVORY)


func _jewel(p: Vector3, r: float, colour: Color) -> void:
	_course(p, r, r, 1.34 * r, colour, 0.0, 6)
	_course(p, r, r, -1.22 * r, colour.lerp(BLUE, 0.33), 0.0, 6)


func windmill() -> ArrayMesh:
	for i in 4:
		var arm := Vector3(cos(i * PI / 2.0), sin(i * PI / 2.0), 0)
		var edge := Vector3(-arm.y, arm.x, 0)
		_quad(Vector3.ZERO, arm * 8.4, arm * 8.4 + edge * 0.5, edge * 0.5, BLUE)
		_quad(arm * 2.9, arm * 8.4, arm * 8.4 - edge * 2.2, arm * 2.9 - edge * 1.3, IVORY)
	_box(Vector3(0,-0.65,0.5), 1.48, 0.9, 1.48, SUN)
	return _finish()


func boat() -> ArrayMesh:
	_course(Vector3.ZERO, 7.5, 3.1, 2.4, Color("#723f42"), 1.22, 8, Color("#f6a764"))
	_course(Vector3.UP * 2.4, 9.2, 3.9, 0.65, IVORY, 1, 8, Color("#864053"))
	_box(Vector3.UP * 3.05, 0.61, 0.61, 14.0, Color("#d39570"))
	_quad(Vector3(0.3,5,0), Vector3(7.4,5,0), Vector3(0.3,15,0), Vector3(0.3,5,0), IVORY)
	_quad(Vector3(-0.3,5,0), Vector3(-6.3,5,0), Vector3(-0.3,12,0), Vector3(-0.3,5,0), Color("#84d1ef"))
	_quad(Vector3(0,14.8,0), Vector3(0,17,0), Vector3(5.8,17,0), Vector3(4.4,14.8,0), ROSE)
	_box(MAST_LAMP + Vector3.DOWN * 2.54, 0.55, 0.5, 2.54, INK)
	_box(MAST_LAMP + Vector3.DOWN * 0.61, 0.84, 0.86, 1.3, BLOOM)
	return _finish()
