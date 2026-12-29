extends RefCounted

## The moon, viaduct and lights share the 640-cell shoreline of moonrise.png.
## Cache the static glass and masonry once. The moving parts are painted in
## TitleScreen, in this same coordinate system.
const Grid := preload("res://scripts/world/district_lights.gd")
const WIDTH: int = 640
const HEIGHT: int = 360
const INK: Color = Color("#091533")
const ICE: Color = Grid.BUS[0]
const GLASS: Color = Color("#83dfff")
const AMBER: Color = Grid.RELAY[0]
const PEARL: Color = Color("#fff7df")
const SIGNAL: Color = Color("#ff916d")
const DUSK: Color = Color("#638cc6")
const SKYLIGHT: Color = Grid.STONE[0]
const MOON: Vector2 = Vector2(460.0, 82.0)
const LEVEL: int = 208
const TRACK: int = 180
var _ink: Image
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func _rect(x: int, y: int, width: int, height: int, c: Color) -> void:
	_ink.fill_rect(Rect2i(x, y, width, height), c)


func _office(x: int, y: int, w: int, far: bool, colour: Color) -> void:
	var side: int = -1 if x < MOON.x else 1
	var shaft: int = x + w / 2
	var h: int = LEVEL - y
	var facade: Color = Color("#315a87") if far else Grid.DEEP[0]
	var rim: Color = facade.lerp(colour, 0.27 if not far else 0.12)
	var glass: Color = facade.lerp(SKYLIGHT, 0.23 if far else 0.13)
	var tone: Color = colour.lerp(SKYLIGHT, 0.77 if far else 0.22)
	var face_x: int = x if side == 1 else x + w - 2
	_rect(x + 2, y - 4, w - 4, 5, facade)
	_rect(shaft, y - 9, 1, 7, rim)
	_rect(x, y, w, h, facade)
	_rect(x + 2, y + 2, w - 4, h - 2, glass)
	_rect(face_x, y, 2, h, rim)
	_rect(x + 1, y, w - 2, 1, tone)
	var spacing: int = 3 if far else 4
	for row: int in range(y + 4, LEVEL - 1, spacing):
		var blank: bool = _random.randf() < 0.26
		_rect(x + 1, row - 1, w - 2, 2, facade)
		if blank:
			continue
		for col: int in range(x + 2, x + w - 3, 4):
			if _random.randf() < 0.43:
				continue
			var lamp: Color = AMBER if _random.randf() < 0.14 and not far else tone
			_rect(col, row, 2, 1, facade.lerp(lamp, _random.randf_range(0.25, 0.79)))
	if not far and h > 48:
		_rect(shaft - 4, y - 8, 9, 4, INK)
		_rect(shaft - 2, y - 12, 4, 4, facade)
		_rect(shaft, y - 23, 1, 13, rim)
		_rect(shaft, y - 23, 1, 1, SIGNAL)
		_rect(face_x, y + 6, 1, h / 2, tone)
		_rect(x - 1, y + h / 3, w + 2, 3, INK)
		_rect(x + 1, y + h / 3, w - 2, 1, rim)


func _mast(x: int, y: int, w: int, colour: Color) -> void:
	# The company towers are lit by a single continuous radiator.
	_office(x, y, w, false, colour)
	var inside: int = x + w - 6 if x < MOON.x else x + 4
	var cold: Color = INK.lerp(colour, 0.48)
	_rect(inside - 2, y + 5, 5, LEVEL - y - 7, INK)
	_rect(inside - 1, y + 6, 3, 52, cold)
	_rect(inside, y + 6, 1, 52, colour)
	for j: int in 6:
		_rect(inside - 1, y + 60 + j * 3, 3, 1, colour)
	var p: int = x + w / 2
	_rect(p - 5, y - 19, 10, 17, Color("#183661"))
	_rect(p + 3, y - 18, 2, 16, cold)
	_rect(p - 2, y - 34, 4, 16, INK)
	_rect(p, y - 51, 1, 26, cold)
	_rect(p, y - 52, 1, 2, SIGNAL)
	for j: int in 3:
		_rect(p - 7, y - 16 + j * 5, 14, 2, colour if j == 0 else cold)


func _canopy(x: int, y: int, w: int, colour: Color) -> void:
	var h: int = LEVEL - y + 6
	_rect(x, y, w, h, INK)
	_rect(x + 4, y - 3, 8, 3, INK)
	_rect(x + w - 7, y - 8, 3, 8, INK)
	_rect(x - 2, y, w + 4, 3, Color("#27395e"))
	_rect(x - 1, y + 2, w + 2, 1, colour)
	for row: int in range(y + 6, LEVEL + 1, 5):
		_rect(x, row - 2, w, 1, Color("#0f2542"))
		for col: int in range(x + 2, x + w - 3, 5):
			if _random.randf() > 0.50:
				_rect(col, row, 3, 2, colour.lerp(AMBER, _random.randf() * 0.6).darkened(_random.randf() * 0.6))


func _suspension(a: Vector2, b: Vector2, sag: float) -> void:
	var steps: int = ceili(a.distance_to(b) * 1.8)
	for i: int in steps:
		var t: float = float(i) / steps
		var p: Vector2 = a.lerp(b, t) + Vector2.DOWN * sag * t * (1.0 - t) * 4.0
		_rect(roundi(p.x), roundi(p.y), 1, 1, INK)


func _lease() -> void:
	# A shrouded neon crescent. The three bars beneath it recur on the
	# service cabinets which feed the city from the cooling basins.
	_rect(554, 86, 25, 53, INK)
	_rect(556, 88, 21, 49, Color("#507bab"))
	_rect(557, 89, 19, 47, Grid.DEEP[0])
	for j: int in 19:
		var v: float = j - 9.0
		var span: int = roundi(sqrt(81.0 - v * v))
		var left: int = 566 - span
		var cut: float = 84.0 - (v + 3.0) * (v + 3.0)
		var right: int = 566 + span if cut < 0.0 else mini(566 + span, 571 - roundi(sqrt(cut)))
		if right > left:
			_rect(left, 94 + j, right - left, 1, PEARL)
	_rect(570, 100, 5, 1, AMBER)
	_rect(572, 98, 1, 5, AMBER)
	for i: int in 3:
		_rect(561 + i * 4, 124 - 3 * i, 2, 6 + 3 * i, ICE)
	_rect(559, 141, 15, 1, ICE)


func _aperture() -> void:
	# The upper city's artificial moon. A little of the underlying cloud
	# texture shows through the glass, strongest along the lower rim.
	const RADIUS: int = 62
	for row: int in range(-RADIUS, RADIUS + 1):
		var half: int = roundi(sqrt(RADIUS * RADIUS - row * row))
		var depth: float = 0.5 + 0.5 * row / RADIUS
		var pearl: Color = Color("#f7feff").lerp(Color("#90daff"), depth * depth)
		if row > 0 and row % 8 == 0:
			pearl = pearl.lerp(INK, 0.076)
		_rect(int(MOON.x) - half, int(MOON.y) + row, 2 * half + 1, 1, Color(pearl, 0.86 - depth * 0.13))
	for j: int in 640:
		var a: float = TAU * j / 640.0
		if j % 80 >= 7:
			var p: Vector2 = MOON + Vector2.from_angle(a) * 68.0
			_rect(roundi(p.x), roundi(p.y), 1, 1, Color(GLASS, 0.58))
	for i: int in 12:
		var tick := MOON + Vector2.from_angle(TAU * i / 12.0) * 74.0
		_rect(roundi(tick.x) - 1, roundi(tick.y) - 1, 2, 2, Color(GLASS, 0.72))


func _channel() -> void:
	# The last train's haze catches the light above the waterline. Leave
	# clear water under the bow, ready for the skiff and its reflection.
	for y: int in range(178, 253):
		for x: int in range(268, 547):
			var rise: float = smoothstep(178.0, 217.0, y)
			var light: float = 1.0 - smoothstep(10.0, 110.0, absf(x - 445.0))
			var mist := Color("#29558a").lerp(Color("#69c6f0"), rise * (0.5 + 0.5 * light))
			var flood: float = smoothstep(256.0, 342.0, x) * (1.0 - smoothstep(456.0, 547.0, x))
			var shore: float = rise * (1.0 - smoothstep(220.0, 252.0, y))
			var dock: float = 1.0 - smoothstep(16.0, 55.0, absf(x - 360.0))
			if y >= 220:
				mist = Color("#235f9b").lerp(INK, (y - 220.0) * 0.008)
				var glint: float = sin(floorf(x / 8.0 + 4.3 * y) * 45.7 + y * 14.1)
				mist = mist.lerp(GLASS, 0.07 * (1.0 + glint))
			var alpha: float = maxf(0.55 * shore * flood, dock * smoothstep(188.0, 203.0, y) * (1.0 - smoothstep(232.0, 251.0, y)))
			var c: Color = _ink.get_pixel(x, y)
			_ink.set_pixel(x, y, Color(mist, alpha).blend(c))


func _shoreline() -> void:
	# Stagger foundations against the water. The centre recedes into mist
	# behind the little skiff, leaving its mast and lamp unobstructed.
	for side: int in [-1, 1]:
		for j: int in 13:
			var x: int = 264 + j * 7 if side == -1 else 517 + j * 10
			var y: int = 210 + _random.randi_range(-1, 2)
			var h: int = _random.randi_range(3, 8)
			var w: int = 8 if side == -1 else 11
			_rect(x, y, w + 2, h, INK)
			_rect(x, y + h, w, 1, Color("#2c507a"))
			_rect(x + 1, y + h + 1, 2, 4, Color("#142644"))
			if j % 3 != 1:
				_rect(x + 2, y + 1, w - 5, 1, DUSK if j % 4 == 1 else SKYLIGHT)
	for x: int in range(263, WIDTH):
		var shift: float = smoothstep(299.0, 425.0, x) * (1.0 - smoothstep(460.0, 565.0, x))
		var depth: float = 225.0 - shift * 26.0 + 1.8 * sin(0.49 * x)
		for y: int in range(168, 226):
			var c: Color = _ink.get_pixel(x, y)
			if c.a < 0.01:
				continue
			var fog: float = smoothstep(172.0, depth, y)
			c = c.lerp(Color("#4484a8"), (0.25 + 0.28 * shift) * fog)
			c.a = 1.0 - smoothstep(depth - 16.0 - 5.0 * shift, depth, y)
			_ink.set_pixel(x, y, c)


func skyline() -> Image:
	_ink = Image.create_empty(WIDTH, HEIGHT, false, Image.FORMAT_RGBA8)
	_random.seed = 43801
	_aperture()
	for j: int in 28:
		var x: int = 286 + 11 * j
		var y: int = roundi(171 - absf(x - 452.0) * 0.23) + _random.randi_range(-14, 11)
		_office(x, y, _random.randi_range(10, 17), true, ICE)
	for x: int in [280, 301, 343, 356, 375, 394, 490, 508, 530, 556, 579, 605]:
		var roof: int = roundi(187 - absf(x - 452.0) * 0.43) + _random.randi_range(-6, 9)
		_office(x, roof, _random.randi_range(15, 23), false, ICE if x % 3 == 0 else DUSK)
	_mast(313, 80, 26, GLASS)
	_mast(540, 61, 22, ICE)
	_mast(592, 82, 36, GLASS)
	_office(578, 116, 24, false, DUSK)
	_office(290, 116, 22, false, DUSK)
	_lease()
	for edge: int in [271, 342, 408, 495, 581]:
		_rect(edge, TRACK + 3, 4, LEVEL - TRACK - 3, Color("#172843"))
		_rect(edge - 2, TRACK + 3, 8, 5, Color("#162443"))
	_rect(262, TRACK, 378, 4, Color("#122240"))
	_rect(262, TRACK, 378, 1, Color("#548fbe"))
	_rect(288, TRACK + 2, 297, 1, Color("#40799a"))
	for i: int in 6:
		_canopy(264 + 18 * i, 161 + i * 7, 24, DUSK if i % 3 == 1 else GLASS)
		_canopy(495 + 22 * i, 198 - i * 9, 36, DUSK if i % 3 != 0 else GLASS)
	_suspension(Vector2(229, 104), Vector2(292, 142), 14.0)
	_suspension(Vector2(238, 105), Vector2(292, 137), 9.0)
	_suspension(Vector2(542, 128), Vector2(626, 89), 12.0)
	_suspension(Vector2(542, 131), Vector2(626, 87), 16.0)
	_shoreline()
	_channel()
	return _ink
