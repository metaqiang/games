extends RefCounted

## A pair of plates for each harbour. All positions are in the same pixel grid
## as the prologue. Story progress is reversible; only weather follows the clock.
static func paint(story: Control, id: int, progress: float, width: int, t: float) -> void:
	var plate := Plate.new()
	plate.s = story
	plate.p = clampf(progress, 0.0, 1.0)
	plate.w = width
	plate.t = t
	plate.draw_island(id)


class Plate:
	const INK := Color("#091532")
	const NAVY := Color("#10264c")
	const WOOD := Color("#243960")
	const STEEL := Color("#537dac")
	const ICE := Color("#a5e8ff")
	const TEAL := Color("#52f2db")
	const MILK := Color("#fff9e5")
	const GOLD := Color("#ffbf74")
	const ROSE := Color("#ff8880")
	const BRASS := Color("#c6754c")
	const PLUM := Color("#6e4052")
	var s: Variant
	var p: float
	var w: int
	var t: float

	func draw_island(id: int) -> void:
		match id:
			0: tideport()
			1: brass_court()
			2: duskbridge()
			3: eddy_bay()
			4: north_yard()
			5: echo_isle()
			6: aurora_reef()
			7: furnace()
			8: frostglass()
		for j in 20:
			b(-w, 42 + 3 * j, 2 * w, 3, Color(INK, 0.68 * smoothstep(0, 14, j)))

	func b(x: float, y: float, a: float, h: float, c: Color) -> void:
		s._bar(x, y, a, h, c)

	func halo(x: float, y: float, radius: int, c: Color) -> void:
		if c.a > 0.01:
			s._halo(x, y, radius, c)

	func line(x: float, y: float, u: float, v: float, c: Color, weight: int = 1) -> void:
		var n := maxi(1, ceili(maxf(absf(x - u), absf(y - v))))
		for i in n + 1:
			var q := float(i) / n
			b(lerpf(x, u, q), lerpf(y, v, q), weight, weight, c)

	func oval(x: float, y: float, a: float, h: int, c: Color) -> void:
		for i in range(-h, h + 1):
			var r := roundi(a * sqrt(1.0 - pow(i / (h + 0.3), 2)))
			b(x - r, y + i, r * 2 + 1, 1, c)

	# A broken reflection, pinned to the actual position of each lamp or wake.
	func gleam(x: float, y: float, length: int, c: Color, span: float = 1.0) -> void:
		for i in length:
			var ripple := sin(i * 2.3 + t * 1.7 + x) + 0.6 * cos(i * 0.72 - t)
			var a := (2 + (7 * i) % 9) * span
			b(x + ripple * (1.2 + 0.12 * i) - a, y + i * 2, 2 * a, 1,
				Color(c, c.a * (0.32 + 0.15 * ripple) * (1.0 - float(i) / length)))

	func beam(x: float, y: int, u: float, v: int, r: int, c: Color) -> void:
		if c.a < 0.01:
			return
		for i in range(y, v + 1):
			var q := float(i - y) / (v - y)
			var mid := lerpf(x, u, q)
			for layer in 3:
				var a := (1 + q * r) * (0.45 + 0.43 * layer)
				b(mid - a, i, a * 2, 1, Color(c, c.a * (0.23 - 0.062 * layer) * (1.0 - q * 0.63)))
		for i in 23:
			var q := fposmod(i * 0.83 - t * 0.073, 1.0)
			b(lerpf(x, u, q) + sin(i * 23 + t) * (r * q), lerpf(y, v, q), 1, 1, Color(MILK, c.a * 0.78))

	func sky(h: int, coast: Color, moon_x: int, size: int, frozen := false) -> void:
		var zenith := Color("#080f2e").lerp(coast, 0.07)
		b(-w, -340, 2 * w, 342 + h, zenith)
		for i in range(-137, 0, 2):
			b(-w, h + i, 2 * w, 2, zenith.lerp(coast, pow(1.0 + i / 137.0, 1.68)))
		for i in 140:
			var x := posmod(i * 173, 2 * w) - w
			var y := h - 21 - posmod(37 * i + i * i * 13, 116)
			var light := Color(MILK, 0.48 + 0.22 * sin(t * 1.1 + i))
			if i % 19 == 1:
				s._star(x, y, 1, light)
			else:
				b(x, y, 1, 1, light)
		if size > 0:
			if not frozen:
				s._clouds(moon_x, h - 49, size, t, coast)
			s._moon(moon_x, h - 49, size, t, 0.97)
		for i in 21:
			var x := fposmod(i * 137 + t * (0.56 + 0.29 * (i % 4)), w * 2 + 124) - w - 124
			var y := h - 17 - posmod(i * 43, 74)
			var a := 20 + posmod(i * 59, 78)
			b(x, y, a, 2, Color(ICE, 0.083))
			b(x + 9, y - 2, a * 0.58, 2, Color(ICE, 0.071))
			b(x - 14, y + 4, a * 0.75, 1, Color(ICE, 0.13))
		# Lay down the water first so windows can paint their own reflections.
		for i in range(0, 196, 3):
			b(-w, h + i, w * 2, 3, NAVY.lerp(coast, 0.53).lerp(INK, smoothstep(-15, 108, i)))
		for i in range(-ceili(w / 14.0) - 1, ceili(w / 14.0) + 1):
			var k := posmod(i * i * 31 + i * 47 + 11, 53)
			var x := i * 14
			var top := h - 4 - k % 19 - roundi(17 * smoothstep(96, 184, absf(x)))
			var face := NAVY.lerp(coast, 0.29 + k * 0.003)
			if frozen:
				for j in range(top, h):
					var r := (j - top) * 0.87
					b(x - r, j, 2 * r + 1, 1, face)
					var lit := x - r if moon_x < x else x + 0.22 * r
					b(lit, j, 1 + 0.78 * r, 1, face.lerp(ICE, 0.17))
					if j < top + 4:
						b(x - r, j, r + 1, 1, Color(ICE, 0.57))
				gleam(x, h, 12, Color(INK, 0.53), 1.4)
			else:
				b(x, top, 15, h - top, face)
				b(x + 3, top - 3, 8, 3, face)
				b(x if x > moon_x else x + 13, top, 2, h - top, Color(ICE, 0.18))
				b(x + 3, top - 3, 8, 1, Color(ICE, 0.25))
				b(x, h, 14, (h - top) * 0.64, Color(INK, 0.23))
				if k % 3 == 0:
					b(x + 7, top - 12, 1, 10, face)
					b(x + 7, top - 12, 1, 1, ROSE)
				var glow := GOLD if k % 2 else ICE
				for j in range(top + 3, h, 5):
					for col in 3:
						if posmod(13 * j + k + col * 6, 7) < 4:
							var u := x + 2 + 4 * col
							b(u, j, 2, 2, Color(glow, 0.52))
							b(u + 2 * sin(t + j), h + (h - j) * 0.57, 4, 1, Color(glow, 0.33))
				if h - top > 11:
					gleam(x + 7, h, 8 + (h - top) / 2, Color(glow, 0.52), 0.73)
		for i in 5:
			b(-w, h - 10 + i * 2, 2 * w, 2, Color(coast, 0.04 + i * 0.053))
		for i in 280:
			var x := posmod(139 * i, 2 * w) - w
			var j := posmod(i * 47, 126)
			b(x + 3 * sin(t * 1.1 + i), h + j, 3 + posmod(i * 37, 21), 1,
				Color(INK if i % 2 else ICE, (0.13 + 0.07 * sin(t + i)) * (1 - j / 126.0)))
		if size > 0:
			gleam(moon_x, h, 42, ICE, size * 0.093)

	func pier(x: int, y: int, length: int, shade := WOOD) -> void:
		for i in range(x + 8, x + length, 25):
			b(i, y, 6, 26, INK)
			b(i + 1, y + 9, 1, 16, STEEL)
			gleam(i, y + 26, 9, Color(INK, 0.74))
		b(x, y, length, 11, INK)
		b(x, y + 1, length, 6, shade)
		b(x, y, length, 1, ICE)
		for i in range(x + 2, x + length - 8, 10):
			b(i, y, 1, 5, NAVY)
			b(i + 2, y + 2, 1, 1, GOLD)
			b(i + 3, y + 5, 6, 1, Color(STEEL, 0.5))

	func cable(x: int, y: int, dx: int, droop: int, c: Color) -> void:
		for i in dx:
			var q := float(i) / dx
			var v := y + 4 * droop * q * (1 - q)
			b(x + i, v, 1, 1, INK)
			if i % 16 == 8:
				b(x + i, v + 1, 1, 3, INK)
				b(x + i - 1, v + 4, 3, 3, c)
				b(x + i, v + 4, 1, 2, MILK)

	func quartz(x: int, y: int, r: int) -> void:
		halo(x, y, 3 * r, TEAL)
		for i in range(-r, r + 1):
			var a := roundi((r - absi(i)) * 0.75)
			b(x - a - 1, y + i, 2 * a + 3, 1, Color("#1c769c"))
			b(x - a, y + i, 2 * a + 1, 1, TEAL if i >= 0 else ICE)
			b(x - a, y + i, a + 1, 1, Color("#62bbda") if i > 0 else MILK)
		s._star(x + 1, y - 2, 2, MILK)

	# Keep the same hood opening and ear seams in the cabin close-up and all
	# nine shores. The cabin looks left at the crystal, the traveller looks right.
	static func hood(story: Control, x: int, y: int, close_up: bool, blink: bool) -> void:
		var r := 15 if close_up else 10
		var dir := -1 if close_up else 1
		var rim := Color("#fff7dd")
		var linen := Color("#dce9e6")
		var sail := Color("#a2c4d4")
		var seam := Color("#617f9d")
		var mask := Color("#0c1425")
		# Small pleats at the ears, edged in moonlight.
		for side: int in [-1, 1]:
			for j in range(r - 1):
				var u := x + (r - 1) * side - (j + 1 if side > 0 else 0)
				story._bar(u, y - r + j, j + 2, 1, rim)
				if j > 1:
					story._bar(u + 1, y - r + j, j, 1, sail if j < 4 else seam)
		# Sweep the front edge to a peak just above the gaze.
		for j in range(-r + 1, roundi(0.72 * r)):
			var span := mini(r, mini(3 + floori((j + r - 1) * 1.65), r + 3 - j))
			var edge := x + 2 * dir
			var cut := mini(r - 3, mini(floori((j + r * 0.67) * 1.65), r + 1 - j))
			story._bar(x - span, y + j, span * 2 + 1, 1, seam if j > 1 else sail)
			story._bar(x - span + (3 if dir > 0 else 0), y + j, span * 2 - 2, 1, linen)
			if cut < 0:
				continue
			story._bar(edge - cut - 2, y + j, cut * 2 + 5, 1, rim if j < 2 else sail)
			story._bar(edge - cut, y + j, cut * 2 + 1, 1, mask)
		var width := 5 if close_up else 3
		for side: int in [-1, 1]:
			var eye := x + 2 * dir + side * roundi(r * 0.36) - floori(width * 0.5)
			story._bar(eye, y + (1 if blink else 0), width, 1 if blink else 2, Color("#ffbd58"))
			if not blink:
				story._bar(eye + 1, y, width - 2, 2, Color("#fff0a6"))


	# Both paws and the lit cuff meet the crystal at its pickup position.
	func cat(x: int, y: int, carry: bool, clearance: int = 0) -> void:
		var sail := Color("#b8cdd2")
		var wax := Color("#1c495d")
		var sea := Color("#397584")
		var red := Color("#dc5e36")
		var wine := Color("#8a3430")
		oval(x - 4, y + clearance, 21 - clearance, 3, Color(INK, 0.54 - clearance * 0.03))
		# A white tail curls out from under the hem.
		for j in 10:
			var u := x - 17 + 0.5 * j - 3.5 * sin(j * 0.45) + 1.2 * sin(t * 1.6 + j * 0.22)
			b(u - 1, y - 12 + j, 4, 2, STEEL)
			b(u, y - 12 + j, 3, 2, MILK if j < 4 else sail)
		for u: int in [x - 6, x + 3]:
			b(u, y - 8, 5, 8, INK)
			b(u, y - 4, 4, 2, wax)
			b(u + 1, y - 2, 5, 1, STEEL)
		# Rain cape, split hem and a double layer over the shoulders.
		for j in range(-11, 10):
			var top := y - 18 + floori(absf(j) * 0.45)
			var hem := y - 3 - posmod(j + 1, 3)
			b(x + j, top, 1, hem - top, INK)
			b(x + j, top, 1, hem - top - 1, NAVY if j % 4 == 0 else wax)
			b(x + j, hem - 2, 1, 1, sea)
			b(x + j, top, 1, 5, INK)
			b(x + j, top, 1, 4, sea)
			b(x + j, top, 1, 2, wax)
		b(x - 7, y - 11, 4, 5, NAVY)
		b(x - 7, y - 9, 4, 1, BRASS)
		b(x - 6, y - 8, 3, 2, sail)
		# Draw the loose end over the shoulder but behind the knot.
		for j in 22:
			var k := roundi(0.13 * j + 1.3 * sin(t * 1.9 + j * 0.31))
			b(x - j, y - 18 + k, 1, mini(4, 22 - j), wine)
			b(x - j, y - 18 + k, 1, 1 if j > 19 else 2, BRASS if j == 17 else red)
		var blink := fposmod(t, 4.9) < 0.13
		hood(s, x + 2, y - 23, false, blink)
		b(x - 7, y - 17, 17, 4, wine)
		b(x - 7, y - 17, 11, 2, red)
		b(x - 3, y - 15, 11, 1, red)
		b(x - 1, y - 14, 2, 3, GOLD)
		b(x, y - 15, 2, 1, MILK)
		b(x, y - 11, 3, 1, BRASS)
		b(x + 2, y - 12, 1, 1, GOLD)
		b(x + 5, y - 10, 4, 3, BRASS)
		b(x + 6, y - 8, 4, 2, sail)
		if carry:
			b(x + 7, y - 12, 8, 1, TEAL)
			b(x + 6, y - 8, 3, 2, ICE)
			oval(x + 13, y + clearance, 12, 1, Color(TEAL, 0.43 - clearance * 0.03))
			quartz(x + 15, y - 10, 6)

	func skipper(x: int, y: int) -> void:
		b(x - 10, y - 35, 22, 35, INK)
		b(x - 9, y - 36, 18, 26, WOOD)
		b(x + 6, y - 33, 5, 23, STEEL)
		b(x - 8, y - 25, 2, 21, PLUM)
		b(x + 3, y - 25, 2, 23, NAVY)
		for i in 3:
			b(x, y - 22 + i * 6, 1, 2, GOLD)
		b(x - 9, y - 47, 17, 14, INK)
		b(x + 1, y - 44, 10, 12, BRASS)
		b(x + 6, y - 45, 6, 9, GOLD)
		b(x + 9, y - 42, 2, 2, INK)
		b(x + 1, y - 35, 12, 3, ICE)
		b(x + 5, y - 32, 5, 2, STEEL)
		b(x - 4, y - 41, 4, 5, PLUM)
		b(x - 8, y - 31, 21, 4, ROSE)
		b(x - 16, y - 48, 33, 3, BRASS)
		b(x - 10, y - 54, 19, 7, BRASS)
		b(x - 8, y - 55, 16, 2, GOLD)
		b(x - 10, y - 51, 19, 3, PLUM)
		b(x - 9, y - 51, 15, 1, ROSE)
		b(x - 15, y - 48, 32, 1, GOLD)
		line(x + 8, y - 25, x + 17, y - 17, STEEL, 5)
		b(x + 18, y - 18, 5, 5, GOLD)
		b(x - 4, y - 11, 4, 11, WOOD)
		b(x + 6, y - 3, 9, 3, INK)
		b(x - 8, y - 3, 8, 3, INK)

	func tideport() -> void:
		sky(-17, Color("#4fafd0"), -53, 19)
		for side: int in [-1, 1]:
			for i in 4:
				s._tower(side * (143 + 35 * i), -12, 39 + (19 * i) % 43, 30, i, t)
		cable(90, -80, 133, 17, GOLD)
		# The little ferry has pulled alongside. Two wet prints end at the bow.
		var lift := roundi(sin(t * 1.32))
		var deck := 24 + lift
		var leap := smoothstep(0.24, 1.0, p)
		var cx := roundi(lerpf(-20, 46, leap))
		# Leave the moving deck and plant the paws on the stationary pier.
		var ground := roundi(lerpf(deck - 7, 23, smoothstep(0.38, 0.62, leap)))
		var cy := roundi(lerpf(deck - 7, 23, leap) - 10 * sin(PI * leap))
		var shine := smoothstep(0.18, 0.94, leap)
		b(-w, deck - 55, w - 115, 56, NAVY)
		b(-w, deck - 56, w - 108, 4, STEEL)
		b(-w, deck - 56, w - 108, 1, ICE)
		b(-121, deck - 52, 5, 44, WOOD)
		b(-118, deck - 52, 1, 44, STEEL)
		b(-w, deck - 19, w - 116, 2, STEEL)
		for i in range(-w, -130, 24):
			b(i, deck - 48, 18, 22, INK)
			b(i + 2, deck - 46, 14, 17, GOLD)
			b(i + 2, deck - 45, 14, 8, MILK)
			b(i + 7, deck - 46, 2, 19, BRASS)
			b(i + 2, deck - 38, 14, 1, BRASS)
			b(i, deck - 26, 18, 1, BRASS)
			gleam(i + 8, deck + 18, 14, GOLD, 0.91)
		halo(-146, deck - 36, 43, GOLD)
		skipper(-92, deck - 6)
		for i in 18:
			var tip := 17 - i
			b(-w, deck + i, w + tip, 1, INK)
			b(-w, deck + i, w + tip - 3, 1, WOOD if i < 12 else NAVY)
		b(-w, deck - 8, w + 17, 9, Color("#39668a"))
		for i in range(-w, -130, 24):
			for j in 8:
				b(i + 2 + j * 0.45, deck - 8 + j, 14 + j * 0.42, 1, Color(GOLD, 0.41 - 0.04 * j))
		for i in range(-w, -12, 20):
			b(i, deck + 4, 2, 2, NAVY)
			b(i, deck + 4, 2, 1, STEEL)
		for i in range(-w + 7, 0, 24):
			b(i + sin(t * 1.7 + i) * 3, deck + 19, 14, 1, Color(TEAL, 0.26))
		oval(-91, deck - 6, 18, 2, Color(INK, 0.61))
		b(-w, deck - 8, w + 17, 1, Color(ICE, 0.31))
		b(-w, deck, w + 17, 2, GOLD)
		b(-w, deck + 9, w + 7, 2, TEAL)
		for i in 2:
			var x := -65 + i * 14
			var y := deck - 3 - 2 * i
			oval(x, y, 3, 2, TEAL)
			for j in 3:
				b(x + 2 + j % 2, y - 2 + j * 2, 2, 1, MILK)
			halo(x, y, 9, TEAL)
		pier(12, 23, w - 12)
		if shine > 0:
			# The approaching crystal glides across the wet edge of the pier.
			b(cx + 1, 23, 30, 1, Color(MILK, shine))
			b(cx + 6, 24, 19, 2, Color(TEAL, shine * 0.42))
			b(cx + 11, 26, 7, 2, Color(TEAL, shine * 0.25))
		# A tide salamander watches the dark lamp from the gap between
		# the piles. The same mint-coloured resident returns at nine lights.
		var head := 82 - roundi(4 * p)
		var surface := 42 + roundi(sin(t * 2.2))
		var mint := Color("#74f4cb")
		for j in 10:
			b(head + 6 + j, surface - 1 + sin(j * 0.54 + t * 2), 2, 2, Color("#39bba7"))
		oval(head, surface - 2, 6, 3, mint)
		for eye: int in [head - 5, head + 1]:
			b(eye, surface - 6, 3, 3, mint)
			b(eye, surface - 5, 2, 2, INK)
		b(head - 4, surface - 2, 2, 1, ROSE)
		b(head - 8, surface, 17, 1, ICE)
		b(head - 5, surface + 2, 10, 1, Color(mint, 0.43))
		for i in range(127, w, 33):
			b(i, -7, 5, 31, INK)
			b(i, -7, 5, 2, ICE)
			cable(i + 2, -3, 33, 6, STEEL)
		# The first sea lantern has no flame. Its glass picks up the approaching shard.
		b(87, -38, 9, 61, INK)
		b(89, -38, 2, 60, STEEL)
		for j in 3:
			b(82 - 2 * j, 11 + 4 * j, 19 + 4 * j, 4, NAVY)
			b(82 - 2 * j, 11 + 4 * j, 19 + 4 * j, 1, BRASS)
		b(76, -64, 30, 32, INK)
		b(79, -59, 24, 22, NAVY.lerp(Color("#276779"), shine))
		b(79, -59, 3, 22, STEEL.lerp(TEAL, shine))
		for j in 14:
			var u := 94 - j * 0.66
			b(u, -59 + j, 4, 1, Color(ICE, 0.22))
			b(u + 6, -59 + j, 1, 1, Color(ICE, 0.32))
		if shine > 0:
			var reflection := roundi(80 + leap * 6)
			halo(reflection, -43, 13, Color(TEAL, shine * 0.86))
			s._star(reflection, -43, 2, Color(TEAL, shine))
		b(89, -59, 3, 22, INK)
		b(84, -42, 14, 4, INK)
		for i in 10:
			b(87 - i * 1.6, -72 + i, 9 + i * 3.2, 1, BRASS if i < 4 else NAVY)
		b(89, -81, 5, 11, INK)
		b(89, -81, 5, 2, GOLD)
		b(73, -63, 36, 2, GOLD)
		b(73, -35, 36, 2, BRASS)
		cat(cx, cy, p > 0.19, ground - cy)
		if p <= 0.19:
			quartz(cx + 15, cy - 4 - roundi(6 * p / 0.19), 6)
		gleam(cx + 15, 38, 11, TEAL)
		for j in 66:
			var y := fposmod(j * 41 + t * (17 + j % 19), 142) - 112
			var x := posmod(113 * j, 2 * w) - w
			if x > -108 or y < deck - 57:
				b(x, y, 1, 3, Color(ICE, 0.26))

	func brass_court() -> void:
		sky(-6, Color("#c88371"), 106, 21)
		# Hinged doors, burnished knuckles, rings and hammered corner plates.
		var gap := 1 + roundi(p * 6)
		for side: int in [-1, 1]:
			var edge := 107 + side * gap
			var x0 := -w if side < 0 else edge
			var x1 := edge if side < 0 else w
			b(x0, -240, x1 - x0, 278, Color("#321e39"))
			for i in range(4, x1 - x0, 26):
				var x := edge + side * i
				b(x if side > 0 else x - 24, -160, 24, 190, Color("#63384a"))
				b(x, -153, 2, 182, Color("#884053"))
			for j in 3:
				var y := -102 + 51 * j
				b(x0, y, x1 - x0, 10, Color("#381e36"))
				b(x0, y + 1, x1 - x0, 2, BRASS)
				for x in range(x0 + 4, x1 - 3, 21):
					oval(x, y + 5, 2, 2, BRASS)
					b(x, y + 4, 1, 1, GOLD)
			b(edge - 3, -150, 5, 172, BRASS)
			b(edge + side * 2, -150, 1, 172, GOLD.lerp(ICE, p))
			var u := edge + side * 23
			oval(u, -53, 10, 10, PLUM)
			oval(u, -53, 8, 8, BRASS)
			oval(u, -53, 4, 4, GOLD)
			for j in 60:
				var a := j * TAU / 60
				b(u + cos(a) * 8, -43 + sin(a) * 11, 2, 2, GOLD if j < 13 else BRASS)
		for x: int in [-147, -26]:
			b(x, -220, 2, 154, INK)
			oval(x, -62, 12, 16, Color("#cf4847"))
			oval(x, -62, 8, 15, Color("#ff9558"))
			b(x - 3, -74, 6, 24, GOLD)
			for j in 2:
				b(x - 7, -78 + 30 * j, 15, 4, PLUM)
			b(x - 1, -44, 3, 11, BRASS)
			halo(x, -62, 43, GOLD)
		# The old tortoise leans in above the table.
		var jade := Color("#559f91")
		oval(-96, 9, 42, 35, Color("#64344a"))
		oval(-96, 9, 41, 33, GOLD)
		oval(-96, 9, 38, 30, BRASS)
		for j in 3:
			oval(-119 + 23 * j, -1 - (j % 2) * 6, 11, 11, PLUM)
			oval(-119 + 23 * j, -2 - (j % 2) * 6, 9, 9, BRASS)
		oval(-60, -1, 12, 20, jade)
		oval(-55, -18, 22, 15, jade)
		oval(-49, -12, 18, 8, Color("#b3ce95"))
		b(-54, -13, 17, 1, WOOD)
		b(-55, -14, 2, 1, WOOD)
		oval(-58, -21, 4, 5, INK)
		b(-58, -24, 2, 2, MILK)
		b(-64, -28, 10, 2, MILK)
		for i in 3:
			b(-70 + i * 4, -16 + i % 2 * 3, 2, 2, Color("#8cd0a4"))
		b(-w, 6, 2 * w, 140, INK)
		for j in 6:
			b(-w, 7 + j * 8, 2 * w, 7, PLUM.lerp(NAVY, j * 0.16))
		beam(107, -62, 47, 32, 22, Color(ICE, p * 0.85))
		oval(47, 21, 50, 13, Color(ICE, 0.21 * p))
		for j in 2:
			var x := -43 if j == 0 else 44
			var light := 1.0 if j == 0 else 0.12 + 0.88 * p
			var tint := GOLD if j == 0 else ICE
			var porcelain := WOOD.lerp(MILK, light)
			oval(x, 29, 24, 4, Color(INK, 0.6))
			b(x - 7, 24, 14, 5, porcelain)
			oval(x, 15, 18, 11, WOOD.lerp(tint, 0.73 * light))
			b(x - 18, 11, 36, 6, porcelain)
			oval(x, 11, 18, 4, porcelain)
			oval(x, 11, 16, 3, PLUM.lerp(BRASS, 0.7 * light))
			b(x - 15, 19, 30, 2, STEEL)
			for k in 2:
				line(x + 13 + k * 5, 28, x + 38 + k * 5, 14, PLUM.lerp(tint, light), 2)
			halo(x, 13, 30, Color(tint, light * 0.63))
			for k in 17:
				var q := fposmod(k * 0.13 + t * 0.38, 1.0)
				b(x + sin(5 * q + k) * 7, 8 - 20 * q, 2, 2, Color(MILK, (1 - q) * 0.54 * light))

	func duskbridge() -> void:
		sky(-5, Color("#ec8e95"), -15, 25)
		# Broken spans, suspension cables and bent rebar at their tips.
		for side: int in [-1, 1]:
			var edge := -w if side < 0 else 55
			pier(edge, 19, w - 55, Color("#754867"))
			b(side * 132 - 5, -83, 11, 104, INK)
			b(side * 132 - 3, -83, 3, 99, PLUM)
			b(side * 132 - 7, -83, 15, 3, GOLD)
			b(side * 132 - 1, -94, 2, 11, INK)
			s._star(side * 132, -94, 2, ROSE)
			for i in 86:
				var x := side * (132 - i)
				var y := -79 + 91 * pow(i / 85.0, 0.62)
				b(x, y, 2, 2, INK)
				if i % 11 == 0:
					b(x, y + 2, 1, 17 - y, Color(INK, 0.72))
			line(side * 132, -78, side * 223, -13, INK, 2)
			for j in 4:
				line(57 * side, 20 + j * 3, (43 - j % 2 * 5) * side, 23 + j * 5, INK, 2)
			gleam(side * 60, 26, 15, Color(ROSE, 0.67))
		beam(-70, 8, -24, 34, 8, Color(TEAL, p))
		gleam(-21, 34, 12, Color(TEAL, p), 1.8)
		# A span of moonlight takes shape one slab at a time.
		for i in 12:
			var glow := smoothstep(i * 0.058, 0.22 + i * 0.058, p)
			var x := -55 + i * 9
			var y := 19 + roundi(2 * sin(PI * i / 11.0))
			b(x, y, 9, 5, Color(TEAL, 0.65 * glow))
			b(x, y, 8, 1, Color(MILK, glow))
			gleam(x, y + 7, 9, Color(TEAL, glow), 0.65)
		cat(-85, 19, true)
		var fx := 82 - roundi(p * 13)
		var fur := Color("#f3783e")
		var cream := Color("#ffe6be")
		for j in 27:
			var u := fx + 9 + j
			var v := 9 - j * 0.59 + 3 * sin(j * 0.2 + t)
			oval(u, v, 2, 2 + roundi(6 * sin(j * PI / 27)), cream if j > 19 else fur)
		oval(fx + 6, 7, 13, 10, BRASS)
		oval(fx, 3, 10, 13, fur)
		oval(fx - 5, 5, 5, 8, cream)
		for x: int in [fx - 13, fx + 3]:
			for j in 12:
				b(x - j * 0.24, j - 24, 1 + j * 0.87, 1, fur)
				if j > 3:
					b(x + 1, j - 24, j * 0.42, 1, PLUM)
			b(x, -24, 2, 3, INK)
		oval(fx - 3, -9, 13, 9, fur)
		oval(fx - 8, -5, 11, 4, cream)
		b(fx - 20, -8, 4, 3, INK)
		b(fx - 9, -12, 4, 5, INK)
		b(fx - 9, -12, 2, 2, MILK)
		b(fx - 3, -8, 4, 1, ROSE)
		b(fx - 9, 0, 17, 3, Color("#7d3750"))
		b(fx + 3, 12, 7, 7, PLUM)
		var paw := roundi(17 * smoothstep(0.55, 1.0, p))
		line(fx - 6, 10, fx - 8 - paw, 15, fur, 4)
		b(fx - 11 - paw, 16, 6, 3, cream)
		halo(fx - 10 - paw, 17, 13, Color(TEAL, p * 0.73))

	func eddy_bay() -> void:
		sky(-17, Color("#7777dd"), 93, 17)
		for side: int in [-1, 1]:
			for j in 3:
				var x := side * (149 + j * 28)
				var base := -8 + 9 * j
				for i in 37:
					var a := roundi(5 + 0.63 * i)
					b(x - a, base - 36 + i, 2 * a, 1, NAVY)
					b(x - a, base - 36 + i, 4, 1, STEEL)
				b(x - 6, base - 44, 12, 9, INK)
				b(x - 5, base - 42, 10, 4, GOLD)
				gleam(x, base, 15, GOLD)
		var violet := Color("#bd74ff")
		for j in 2:
			var x := -72 if j == 0 else 61
			var power := 1 - 0.57 * p if j == 0 else 0.32 + 0.68 * p
			oval(x, 19, 52, 14, NAVY)
			halo(x, 19, 51, Color(violet, power))
			for i in 310:
				var q := i / 309.0
				var a := q * TAU * 3.3 - t * 0.72 + j * PI
				var u := x + q * 56 * cos(a)
				var y := 19 + q * 15 * sin(a)
				b(u, y, 3, 2, Color(violet.lerp(ICE, q), power * 0.86))
				if i % 34 == 0:
					s._star(u, y, 1, Color(MILK, power))
			gleam(x, 34, 18, Color(violet, power), 2)
		var rise := smoothstep(0.41, 1, p)
		var ry := roundi(18 - 33 * rise + 2 * sin(t * 1.8) * rise)
		if rise > 0:
			# Crescent fins sweep up out of the tide; the tail is last to clear it.
			for i in 47:
				var a := i / 46.0
				b(62 + i * rise, ry + i * 0.54 * rise + 4 * sin(t + a * 5), 2, 2, STEEL)
			for i in range(-50, 51):
				var q := absf(i) / 51
				var y := ry - rise * (8 + 12 * pow(q, 4) + sin(t * 1.47) * q * 5)
				var h := rise * (19 * (1 - q) + 3)
				b(60 + i * rise, y + 2, 2, h + 2, ICE)
				b(60 + i * rise, y, 2, h, Color("#413b87").lerp(violet, q))
				if i % 6 == 0:
					b(60 + i * rise, y + 3, 2, 1, ICE)
			for side: int in [-1, 1]:
				oval(60 + side * 10 * rise, ry + 1, 3 * rise, 3, INK)
				b(60 + side * 10 * rise, ry, 1, 1, MILK)
			for i in 29:
				var q := fposmod(t * 0.59 + i * 0.671, 1.0)
				b(60 + (i * 31 % 79 - 39) * rise, lerpf(ry + 10, 20, q * q), 1, 3, Color(ICE, rise * (1 - q)))
		var fall := smoothstep(0, 0.39, p)
		var mx := -72 if p < 0.4 else 60
		var my := roundi(lerpf(-43, 19, fall) if p < 0.4 else ry - 15 * rise)
		var scale := 1 - fall if p < 0.4 else rise
		if scale > 0.05:
			halo(mx, my, 24, Color(GOLD, scale))
			b(mx - 14 * scale, my - 8 * scale, 28 * scale, 17 * scale, GOLD)
			b(mx - 13 * scale, my - 7 * scale, 26 * scale, 14 * scale, MILK)
			for side: int in [-1, 1]:
				line(mx, my + 2 * scale, mx + side * 13 * scale, my - 7 * scale, BRASS)
			b(mx - 2, my, 4, 4, ROSE)

	func north_yard() -> void:
		sky(-9, Color("#4d96be"), -24, 16)
		# Two cantilever cranes, the nearer hoist carries the great swivel mirror.
		for i in 2:
			var x := -116 if i == 0 else 137
			var y := -72 - 11 * i
			var overhang := 1 if i == 0 else -1
			for u in [x - 8, x + 8]:
				b(u, y - 6, 4, 88, NAVY)
				b(u, y - 6, 1, 88, STEEL)
			for j in 5:
				line(x - 6, y + 16 * j, x + 8, y + 16 * j + 16, NAVY, 2)
				line(x + 8, y + 16 * j, x - 6, y + 16 * j + 16, NAVY, 2)
			var edge := x - 32 if i == 0 else x - 104
			b(edge, y, 136, 10, INK)
			b(edge, y, 136, 1, GOLD)
			for j in 12:
				line(edge + 11 * j, y + 8, edge + 11 * j + 10, y + 1, STEEL, 2)
			line(x, y - 22, x + overhang * 84, y, NAVY, 2)
			b(x, y - 23, 3, 24, NAVY)
			s._star(x, y - 23, 2, ROSE)
			b(x - 11, y + 8, 25, 17, INK)
			b(x - 9, y + 12, 19, 6, GOLD)
			b(x + 1, y + 12, 2, 6, PLUM)
		for j in 2:
			b(-50 + j * 12, -62, 1, 45, NAVY)
			b(27 + j * 66, -75, 2, 30, NAVY)
		b(-68, -27, 48, 17, PLUM)
		b(-68, -27, 48, 2, ROSE)
		for i in 10:
			b(-66 + 4 * i, -24, 2, 13, BRASS)
		pier(-w, 36, w + 12)
		skipper(-79, 34)
		b(-92, -14, 26, 4, GOLD)
		b(-91, -21, 20, 8, GOLD)
		b(-87, -23, 13, 2, MILK)
		b(-83, -21, 4, 7, BRASS)
		for j in 2:
			b(-86 + 10 * j, 6, 3, 13, GOLD)
		var a := roundi(44 * absf(cos(p * PI))) + 1
		oval(60, -10, a + 3, 46, INK)
		oval(60, -10, a + 1, 45, GOLD)
		oval(60, -10, a - 1, 43, BRASS if p < 0.5 else ICE)
		oval(60, -10, a * 0.9, 40, PLUM if p < 0.5 else NAVY)
		for j in 16:
			var theta := j * TAU / 16
			b(59 + a * 0.95 * cos(theta), -11 + 42 * sin(theta), 2, 2, MILK)
		if p < 0.5:
			for j in range(-3, 4):
				var h := 37 - j * j * 2
				b(60 + j * 0.22 * a, -10 - h, 2, h * 2, Color(BRASS, 0.55))
			oval(60, -10, 11 * a / 45.0, 11, BRASS)
			oval(60, -10, 6 * a / 45.0, 6, PLUM)
		else:
			var f := a / 45.0
			for row in range(-2, 3):
				for col in range(-2, 3):
					if row * row + col * col > 6:
						continue
					var x := 60 + col * f * 14
					var y := -10 + row * 14
					b(x - 6 * f, y - 6, 12 * f, 12, WOOD)
					b(x - 4 * f, y - 4, 9 * f, 8, GOLD if col != row else ROSE)
					b(x - 4 * f, y - 4, 9 * f, 4, MILK)
					b(x, y - 4, f, 9, PLUM)
					b(x - 5 * f, y + 4, 11 * f, 1, STEEL)
			halo(60, -10, 55, Color(GOLD, f))
			gleam(60, 36, 16, Color(GOLD, f), 2)
		# A bluebird pivots on the top pin.
		line(52, -60, 41, -66, STEEL, 4)
		oval(58, -61, 9, 6, ICE)
		oval(64, -67, 6, 5, Color("#3ba9ea"))
		oval(55, -63, 6, 4, Color("#3776ba"))
		b(65, -69, 2, 2, INK)
		b(69, -67, 5, 2, GOLD)
		b(60, -56, 2, 2, BRASS)

	func echo_isle() -> void:
		sky(-17, Color("#bc75af"), 80, 20)
		var azalea := Color("#ffadd7")
		# An empty platform with a single bench and a hanging roundel.
		b(-w, -91, w + 23, 11, INK)
		b(-w, -90, w + 23, 2, azalea)
		for x in range(-19, -w, -88):
			b(x, -81, 9, 94, NAVY)
			b(x, -81, 2, 94, STEEL)
			for side: int in [-1, 1]:
				line(x + 3, -56, x + 26 * side, -80, NAVY, 3)
			b(x - 49, -80, 22, 3, GOLD)
			halo(x - 38, -77, 24, GOLD)
		b(-68, -81, 2, 20, INK)
		oval(-67, -54, 12, 12, INK)
		oval(-67, -54, 10, 10, GOLD)
		oval(-67, -54, 8, 8, NAVY)
		line(-67, -54, -67, -61, MILK)
		line(-67, -54, -61, -52, MILK)
		for j in 2:
			b(-147 + 43 * j, -11, 4, 23, INK)
			b(-151, -6 + 7 * j, 56, 5, PLUM)
			b(-151, -6 + 7 * j, 56, 1, BRASS)
		pier(-w, 12, 2 * w, Color("#634979"))
		for i in range(-w, w, 17):
			line(i, 21, i - 15, 45, NAVY, 6)
		for y in [26, 40]:
			b(-w, y, w * 2, 5, INK)
			b(-w, y, w * 2, 1, azalea)
			b(-w, y + 1, w * 2, 1, STEEL)
		# The first footfall and its answer are connected by a travelling rail glint.
		var x := roundi(-58 + p * 159)
		b(x - 24, 25, 49, 2, MILK)
		halo(x, 26, 25, azalea)
		for j in 3:
			for side: int in [-1, 1]:
				var radius := 6 + j * 6 + 2 * sin(t * 2)
				for i in range(-10, 11):
					var a := i * 0.09
					b(x + side * cos(a) * radius, 9 + sin(a) * radius, 2, 1, Color(MILK, 0.86 - 0.18 * j))
		gleam(x, 28, 12, azalea, 1.75)
		var jump := roundi(6 * (1 - p))
		oval(-77, -1, 7, 7, MILK)
		oval(-64, -4, 13, 14, azalea)
		oval(-60, -2, 9, 12, MILK)
		for u: int in [-69, -57]:
			oval(u, -30, 4, 14, MILK)
			oval(u, -30, 2, 11, ROSE)
		oval(-61, -17, 13, 10, MILK)
		b(-56, -20, 3, 4, INK)
		b(-55, -20, 1, 1, MILK)
		b(-49, -15, 3, 2, PLUM)
		b(-62, -15, 4, 2, ROSE)
		b(-70, -9, 15, 3, Color("#b33961"))
		oval(-68, 9, 6, 2, MILK)
		oval(-52, 9 - jump, 6, 2, MILK)
		for j in 66:
			var u := posmod(j * 59, 2 * w) - w + sin(j + t) * 6
			var v := fposmod(j * 31 + t * (6 + j % 4), 134) - 108
			b(u, v, 2 + j % 2, 1, Color(azalea, 0.75))
			b(u + 1, v + 1, 2, 1, Color(MILK, 0.42))

	func aurora_reef() -> void:
		sky(-22, Color("#31a6b4"), 72, 13, true)
		# Curtains of polar light. Keep an opening around the clockwork moon.
		for x in range(-w, w, 3):
			var y := -77 + 18 * sin(x * 0.026 + t * 0.23) + 6 * sin(x * 0.073 + t * 0.38)
			var a := (0.54 + 0.31 * sin(x * 0.423 + t * 0.37)) * smoothstep(8, 48, absf(x - 72))
			for j in 7:
				var c := TEAL.lerp(Color("#a391ff"), j / 7.0)
				b(x, y - j * 6, 3, 6, Color(c, (0.48 - j * 0.068) * a))
			b(x, y + 6, 3, 1, Color(TEAL, a))
		var base := 18 + roundi(sin(t * 1.5))
		# A bench, now occupied. The ferryman stands behind the stern rail.
		var sx := -83 - roundi(34 * p)
		skipper(sx, base)
		b(-88, base - 7, 48, 5, BRASS)
		b(-88, base - 7, 48, 1, GOLD)
		for j in 2:
			b(-83 + 32 * j, base - 2, 4, 5, INK)
		var hop := roundi(sin(PI * p) * 8)
		cat(-36 - roundi(24 * p), base - roundi(7 * p) - hop, false, hop)
		for i in 14:
			b(-159 + i, base + i, 150 - 2 * i, 1, INK)
			b(-153 + i, base + i, 138 - 2 * i, 1, WOOD if i < 8 else NAVY)
		b(-159, base, 150, 2, GOLD)
		b(-149, base + 9, 131, 2, TEAL)
		b(-153, base - 26, 3, 26, NAVY)
		b(-157, base - 29, 11, 10, BRASS)
		b(-155, base - 28, 7, 8, MILK)
		halo(-152, base - 24, 23, GOLD)
		gleam(-149, base + 11, 16, GOLD)
		gleam(-43, base + 13, 15, TEAL)
		for j in 8:
			var x: int = [19, 118, -42, 158, 53, 94, -14, 34][j]
			var r: int = [9, 13, 6, 7, 8, 23, 12, 16][j]
			var y: int = [-7, -14, -20, 7, -19, 14, 37, 24][j]
			var power := smoothstep(j * 0.062, 0.44 + j * 0.062, p)
			y += roundi((1 - power) * r * 0.63 + sin(t * 1.6 + j) * 2)
			var light := TEAL if j % 3 == 1 else Color("#a8b3ff")
			var bell := Color("#365e82").lerp(light, power)
			halo(x, y, r * 2, Color(light, power))
			for col in range(-2, 3):
				for k in r:
					var u := x + col * r * 0.32 + sin(k * 0.5 + t * 2 + col) * 2
					b(u, y + k, 1, 1, Color(bell, 0.91 - 0.7 * k / r))
			for k in r:
				var a := roundi(sqrt(maxf(0, r * r - k * k)))
				b(x - a, y - k, 2 * a, 1, bell.lerp(NAVY, k / float(r) * 0.46))
				b(x - a, y - k, 2, 1, bell.lerp(MILK, power * 0.65))
			b(x - r, y - 1, 2 * r, 2, bell.lerp(MILK, power))
			b(x - r * 0.48, y - r * 0.58, 3, 2, bell.lerp(MILK, power))
			gleam(x, y + r * 0.48, 12, Color(light, power * 0.85))

	func furnace() -> void:
		# Refractory brickwork runs all the way to the edge of the image.
		b(-w, -290, w * 2, 550, INK)
		for j in 22:
			var y := -151 + j * 9
			for i in range(-ceili(w / 23.0) - 1, ceili(w / 23.0) + 1):
				var x := i * 23 + (j % 2) * 11
				var tone := posmod(19 * j + i * 17 + i * i, 29) / 78.0
				var brick := Color("#74394a").lerp(NAVY, tone + 0.42 * smoothstep(-40, 103, x))
				b(x, y, 22, 8, brick)
				b(x + 1, y, 19, 1, Color(ROSE, tone))
				b(x + 3, y + 4, 7, 1, Color(INK, 0.16))
		oval(-86, -18, 54, 54, INK)
		b(-140, -18, 109, 47, INK)
		for j in 21:
			var a := PI * j / 20
			var x := -86 + 55 * cos(a)
			var y := -18 - 55 * sin(a)
			b(x - 5, y - 4, 11, 10, PLUM)
			b(x - 4, y - 4, 9, 2, BRASS)
		for j in 7:
			b(-124 + 12 * j, -42, 3, 59, Color("#351f34"))
		b(-132, -31, 92, 5, Color("#351f34"))
		halo(-87, 8, 52, Color("#f03423"))
		for i in 50:
			var u := -129 + (i * 19) % 87
			b(u, 12 - i % 8, 4, 2, Color(ROSE, 0.54 + 0.23 * sin(t + i)))
		b(-w, 13, 2 * w, 56, NAVY)
		b(-w, 13, 2 * w, 2, PLUM)
		for j in 5:
			b(-w, 16 + j * 8, 2 * w, 1, Color(STEEL, 0.26))
		gleam(-90, 14, 15, Color(ROSE, 0.6), 2)
		# A cool shaft reveals the lines on the open book.
		oval(108, -61, 11 * p, 6, INK)
		oval(108, -61, 8 * p, 4, Color(ICE, p))
		halo(108, -61, 22, Color(ICE, p))
		beam(108, -61, 64, 34, 34, Color(ICE, p))
		oval(64, 33, 52, 7, Color(ICE, 0.21 * p))
		for side: int in [-1, 1]:
			for j in 31:
				var y := 13 - roundi(6 * sin(j * 0.08))
				b(63 + j * side, y, 2, 21, BRASS)
				b(63 + j * side, y - 2, 2, 19, STEEL.lerp(MILK, p))
				if j > 5 and j < 27:
					for row in 4:
						if (j + row * 3) % 7:
							b(63 + j * side, y + 2 + row * 3, 2, 1, WOOD.lerp(PLUM, p))
		b(63, 12, 2, 21, BRASS)
		b(71, 26, 4, 10, ROSE)
		var x := -58 + roundi(44 * p)
		for side: int in [-1, 1]:
			for j in 3:
				var u := x + side * (13 + j * 4)
				line(x + side * 8, 19, u, 15 + j * 3, BRASS, 3)
				line(u, 15 + j * 3, u + side * 3, 29 + j % 2 * 2, ROSE, 2)
			b(x + side * 7 - 2, 1, 5, 16, BRASS)
			oval(x + side * 7, 4, 4, 5, MILK)
			b(x + side * 7 + 1, 2, 3, 4, INK)
			line(x + side * 12, 18, x + side * 21, 0, BRASS, 3)
			oval(x + side * 20, 0, 6, 7, ROSE)
			b(x + side * 20, -6, 1, 6, PLUM)
		oval(x, 17, 15, 9, Color("#da4b35"))
		oval(x, 15, 14, 6, Color("#ff8850"))
		b(x - 2, 17, 6, 1, PLUM)
		b(x - 19, -14, 39, 12, Color("#b44338"))
		b(x - 19, -14, 39, 3, GOLD)
		b(x - 6, -9, 9, 2, BRASS)

	func frostglass() -> void:
		sky(-20, Color("#689ddf"), -89, 24, true)
		# A second moon gradually resolves in the horizontal seams of the ice.
		for j in 33:
			var y := -15 + 2 * j
			b(-w, y, 2 * w, 1, Color(ICE, 0.08 + j % 5 * 0.012))
		halo(-89, 14, 42, Color(ICE, p))
		for j in range(-20, 21):
			var wave := sin(j * 0.79 + t * 0.6)
			var r := roundi(sqrt(401 - j * j) * 1.22)
			b(-89 - r + wave, 14 + j, 2 * r, 1, Color(ICE.lerp(MILK, (j + 21) / 44.0), p * (0.9 if j % 6 else 0.4)))
		# A tall, single-handed clock cast in the same brass as Moonport's meter.
		b(-13, -34, 39, 60, INK)
		b(-10, -34, 33, 59, WOOD)
		for x in [-10, 21]:
			b(x, -36, 3, 60, BRASS)
			b(x, -36, 1, 59, GOLD)
		for j in 3:
			b(-20 - j * 4, 18 + j * 5, 54 + j * 8, 6, INK)
			b(-20 - j * 4, 18 + j * 5, 54 + j * 8, 1, STEEL)
		for j in 5:
			var r := 37 - j * 2
			var tone: Color = [INK, BRASS, GOLD, PLUM, NAVY][j]
			oval(6, -46, r, r, tone)
		for j in 60:
			var a := TAU * j / 60
			var hot := j % 5 == 0
			b(6 + 26 * sin(a), -46 - 26 * cos(a), 2 if hot else 1, 2 if hot else 1, GOLD if hot else STEEL)
		line(6, -46, 16, -66, GOLD, 2)
		oval(6, -46, 3, 3, MILK)
		var cx := -53 + roundi(33 * p)
		cat(cx, 28, false)
		quartz(cx + 17, 18 + roundi(4 * p), 7)
		gleam(cx + 15, 30, 12, TEAL)
		var x := 69
		oval(x, 31, 21, 3, Color(INK, 0.54))
		for side: int in [-1, 1]:
			oval(x + side * 9, 28, 7, 3, GOLD)
			line(x + side * 11, 0, x + side * 18, 11, NAVY, 6)
		oval(x, 4, 16, 23, INK)
		oval(x - 3, 8, 12, 17, MILK)
		oval(x - 2, -9, 14, 13, INK)
		oval(x - 6, -8, 10, 8, MILK)
		b(x - 11, -12, 3, 4, INK)
		b(x - 11, -12, 1, 1, ICE)
		b(x - 20, -7, 9, 3, GOLD)
		b(x - 4, -5, 4, 1, ROSE)
		b(x - 17, -20, 29, 4, ICE)
		oval(x - 1, -21, 12, 7, STEEL)
		oval(x + 3, -29, 4, 4, MILK)
		b(x - 16, -1, 29, 4, Color("#b43855"))
		b(x + 8, 2, 4, 12, ROSE)
		for i in 85:
			var u := posmod(i * 127, 2 * w) - w + sin(t + i) * 3
			var y := fposmod(i * 97 + t * (4 + i % 7), 160) - 118
			b(u, y, 1 + i % 2, 1, Color(MILK, 0.58))
