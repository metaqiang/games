extends RefCounted
## 100% crisp 32x32 Pixel-Art Skill Icons for all 17 Closing Bell cards.
## Drawn strictly on an integer 32x32 texel grid (exact 4x4 screen pixels per
## texel at 128px card art size, zero anti-aliasing).

const INK := Color("0d0818")
const BG_DARK := Color("0a2022")
const BG_MID := Color("143330")
const BRONZE := Color("81532d")
const GOLD := Color("edc581")
const IVORY := Color("fff4da")
const ETCH := Color("edc58178")
const NEUTRAL_HI := Color("7f9693")
const NEUTRAL_LO := Color("364d4b")


class Plate:
	var page: Node2D
	var bitmap: Image
	var origin: Vector2
	var step: float
	var ink: Color

	func _init(d: Node2D, area: Rect2, tint: Color) -> void:
		page = d
		var side := minf(area.size.x, area.size.y)
		step = side / 32.0
		origin = area.get_center() - Vector2(16.0, 16.0) * step
		ink = tint

	func px(x: int, y: int, c: Color) -> void:
		if x < 0 or x >= 32 or y < 0 or y >= 32:
			return
		if bitmap != null:
			var color := c * ink
			bitmap.set_pixel(x, y, bitmap.get_pixel(x, y).blend(color) if color.a < 1.0 else color)
			return
		page.draw_rect(Rect2(origin + Vector2(x, y) * step, Vector2(step + 0.15, step + 0.15)), c * ink)

	func box(x: int, y: int, w: int, h: int, c: Color) -> void:
		if w <= 0 or h <= 0:
			return
		if bitmap != null:
			for row in range(y, y + h):
				for col in range(x, x + w):
					px(col, row, c)
			return
		page.draw_rect(Rect2(origin + Vector2(x, y) * step, Vector2(w * step + 0.15, h * step + 0.15)), c * ink)

	func hline(x0: int, x1: int, y: int, c: Color) -> void:
		var a := mini(x0, x1)
		var b := maxi(x0, x1)
		box(a, y, b - a + 1, 1, c)

	func vline(x: int, y0: int, y1: int, c: Color) -> void:
		var a := mini(y0, y1)
		var b := maxi(y0, y1)
		box(x, a, 1, b - a + 1, c)

	func line(x0: int, y0: int, x1: int, y1: int, c: Color) -> void:
		var dx := absi(x1 - x0)
		var dy := absi(y1 - y0)
		var steps := maxi(1, maxi(dx, dy))
		for i in steps + 1:
			var t := float(i) / float(steps)
			px(roundi(lerpf(x0, x1, t)), roundi(lerpf(y0, y1, t)), c)

	func star(cx: int, cy: int, r := 2, c := IVORY) -> void:
		px(cx, cy, c)
		for i in range(1, r + 1):
			var col := GOLD if i == r else c
			px(cx - i, cy, col)
			px(cx + i, cy, col)
			px(cx, cy - i, col)
			px(cx, cy + i, col)

	func ground() -> void:
		box(0, 0, 32, 32, BG_DARK)
		# Crisp Bayer-dithered radial spotlight glow behind card mechanics
		for y in range(3, 29):
			for x in range(3, 29):
				var dx := float(x) - 15.5
				var dy := float(y) - 15.5
				var d2 := dx * dx + dy * dy
				if d2 < 96.0 and ((x + y) & 1) == 0:
					px(x, y, BG_MID)
		# Crisp Art-Deco stepped brass pixel frame corners
		for sx in [1, 30]:
			for sy in [1, 30]:
				var dx := 1 if sx == 1 else -1
				var dy := 1 if sy == 1 else -1
				for i in 5:
					px(sx + dx * i, sy, GOLD)
					px(sx, sy + dy * i, GOLD)
				px(sx + dx, sy + dy, BRONZE)
				px(sx + dx * 2, sy + dy, ETCH)
				px(sx + dx, sy + dy * 2, ETCH)

	# Pixel-crisp arrow along a quadratic curve with obsidian outline and gilded head.
	func arrow(x0: int, y0: int, cx: int, cy: int, tx: int, ty: int) -> void:
		var a := Vector2(x0, y0)
		var c := Vector2(cx, cy)
		var tip := Vector2(tx, ty)
		var pts: Array[Vector2i] = []
		for i in 22:
			var t := float(i) / 21.0
			var p := a.lerp(c, t).lerp(c.lerp(tip, t), t)
			var gp := Vector2i(roundi(p.x), roundi(p.y))
			if pts.is_empty() or pts[-1] != gp:
				pts.append(gp)
		# Dark ink halo
		for gp in pts:
			for ox in [-1, 0, 1]:
				for oy in [-1, 0, 1]:
					px(gp.x + ox, gp.y + oy, INK)
		# Gold body + bright ivory core
		for i in pts.size():
			var gp := pts[i]
			px(gp.x, gp.y, IVORY if i % 3 == 0 else GOLD)
			if i > 0 and i < pts.size() - 1:
				px(gp.x, gp.y + 1, BRONZE)
		# Crisp pixel arrowhead pointing along final tangent
		var dir := (tip - c).normalized()
		if dir.length_squared() < 0.01:
			dir = (tip - a).normalized()
		var perp := Vector2(-dir.y, dir.x)
		var b1 := tip - dir * 2.5 + perp * 2.2
		var b2 := tip - dir * 2.5 - perp * 2.2
		line(tx, ty, roundi(b1.x), roundi(b1.y), IVORY)
		line(tx, ty, roundi(b2.x), roundi(b2.y), GOLD)
		px(tx, ty, IVORY)

	# 3x5 / 4x5 hand-coded pixel glyphs so digits & symbols stay 100% razor-sharp!
	func glyph(ch: String, x: int, y: int, col := IVORY) -> void:
		var map := {
			"1": ["010", "110", "010", "010", "111"],
			"2": ["111", "001", "111", "100", "111"],
			"3": ["111", "001", "011", "001", "111"],
			"4": ["101", "101", "111", "001", "001"],
			"6": ["111", "100", "111", "101", "111"],
			"9": ["111", "101", "111", "001", "111"],
			"+": ["000", "010", "111", "010", "000"],
			"×": ["000", "101", "010", "101", "000"],
		}
		if not map.has(ch):
			return
		var rows: Array = map[ch]
		# Obsidian 1px shadow outline first
		for ry in rows.size():
			var row: String = rows[ry]
			for rx in row.length():
				if row[rx] == "1":
					for ox in [-1, 0, 1]:
						for oy in [-1, 0, 1]:
							px(x + rx + ox, y + ry + oy, INK)
		for ry in rows.size():
			var row: String = rows[ry]
			for rx in row.length():
				if row[rx] == "1":
					px(x + rx, y + ry, col)

	func text_mini(s: String, cx: int, cy: int, col := IVORY) -> void:
		var total_w := s.length() * 4 - 1
		var start_x := cx - total_w / 2
		var start_y := cy - 2
		for i in s.length():
			glyph(s[i], start_x + i * 4, start_y, col)

	# Chunky 3D-beveled pixel candlestick with wick, specular highlight, negative hatch & chevron!
	func candle(cx: int, top: int, bot: int, w: int, direction: int, tag := "") -> void:
		var x0 := cx - w / 2
		var h := maxi(2, bot - top + 1)
		var wick := clampi(w / 2, 2, 3)
		if direction == 0:
			vline(cx, top - wick, bot + wick, ETCH)
			box(x0 - 1, top - 1, w + 2, h + 2, INK)
			box(x0, top, w, h, NEUTRAL_LO)
			hline(x0, x0 + w - 1, top, NEUTRAL_HI)
			vline(x0, top, bot, NEUTRAL_HI)
			return
		var color: Color = page.up_color if direction > 0 else page.down_color
		var hi := color.lerp(IVORY, 0.58)
		var lo := color.darkened(0.34)
		# Wick with obsidian outline
		box(cx - 1, top - wick, 3, h + wick * 2, INK)
		vline(cx, top - wick, bot + wick, hi)
		# Obsidian frame + beveled pixel body
		box(x0 - 1, top - 1, w + 2, h + 2, INK)
		box(x0, top, w, h, color)
		hline(x0, x0 + w - 1, top, hi)
		vline(x0, top, bot, hi)
		hline(x0, x0 + w - 1, bot, lo)
		vline(x0 + w - 1, top, bot, lo)
		# Negative horizontal pixel stripes
		if direction < 0 and tag == "":
			for y in range(top + 2, bot, 2):
				hline(x0 + 1, x0 + w - 2, y, Color(INK, 0.35))
		var mid := (top + bot) / 2
		if tag != "":
			glyph(tag, cx - 1, mid - 2, IVORY)
		elif w >= 5 and h >= 7:
			# Crisp pixel direction chevron inside body
			var dy := -1 if direction > 0 else 1
			px(cx, mid + dy, INK)
			px(cx - 1, mid, INK)
			px(cx + 1, mid, INK)

	func flip() -> void:
		candle(10, 11, 21, 6, -1)
		candle(22, 11, 21, 6, 1)
		arrow(7, 8, 16, 2, 24, 8)
		arrow(25, 24, 16, 30, 8, 24)

	func double_up() -> void:
		candle(8, 18, 25, 5, 1)
		candle(23, 10, 25, 6, 1)
		arrow(6, 13, 12, 4, 22, 7)
		text_mini("×2", 14, 14, IVORY)
		star(15, 23, 2)

	func copy(reverse: bool) -> void:
		var direction := -1 if reverse else 1
		candle(8, 11, 22, 6, direction)
		candle(24, 11, 22, 6, direction)
		arrow(12, 16, 16, 16, 20, 16)
		if reverse:
			arrow(5, 8, 11, 2, 15, 9)
			arrow(15, 24, 10, 29, 5, 24)
		else:
			hline(13, 19, 10, GOLD)
			hline(13, 19, 22, GOLD)
			star(24, 6, 2)
			star(8, 26, 1)

	func follow() -> void:
		candle(7, 16, 23, 5, 1)
		candle(16, 9, 23, 6, 1)
		candle(25, 13, 23, 5, 1)
		arrow(14, 6, 8, 5, 7, 12)
		arrow(18, 6, 24, 5, 25, 10)
		hline(6, 26, 26, GOLD)
		star(16, 26, 2)

	func pivot() -> void:
		candle(5, 12, 20, 4, 0)
		vline(9, 6, 26, GOLD)
		star(9, 5, 1)
		star(9, 26, 1)
		candle(14, 11, 18, 4, -1)
		candle(20, 14, 22, 4, 1)
		candle(26, 11, 18, 4, -1)
		arrow(13, 7, 20, 3, 27, 8)
		arrow(27, 24, 20, 29, 13, 24)

	func mirror() -> void:
		candle(16, 7, 25, 6, 1)
		candle(7, 13, 20, 4, -1)
		candle(25, 12, 19, 4, 1)
		arrow(12, 9, 5, 6, 6, 11)
		arrow(6, 22, 7, 27, 12, 24)
		arrow(20, 9, 27, 6, 26, 10)
		arrow(26, 21, 25, 27, 20, 24)

	func limit() -> void:
		candle(10, 9, 25, 8, 1, "9")
		hline(5, 15, 5, GOLD)
		hline(6, 14, 4, IVORY)
		candle(23, 13, 20, 5, -1)
		arrow(18, 10, 23, 4, 27, 10)
		arrow(27, 22, 23, 28, 18, 22)

	func rally() -> void:
		candle(7, 17, 25, 5, 1)
		candle(16, 19, 24, 4, 0)
		candle(24, 11, 25, 5, 1)
		arrow(5, 12, 16, 16, 26, 5)
		text_mini("+2", 12, 8, IVORY)
		star(20, 17, 1)

	func absorb() -> void:
		candle(9, 8, 25, 8, 1, "+")
		candle(24, 19, 25, 6, -1, "1")
		arrow(25, 15, 23, 4, 14, 10)
		star(17, 21, 2)

	func front() -> void:
		candle(8, 10, 25, 6, 1)
		for cx in [16, 21, 26]:
			candle(cx, 18, 25, 3, 0)
		arrow(26, 13, 22, 3, 8, 7)
		text_mini("+4", 19, 12, IVORY)

	func spread() -> void:
		for cx in [6, 16, 26]:
			candle(cx, 11, 21, 5, -1)
		arrow(13, 16, 11, 16, 9, 16)
		arrow(19, 16, 21, 16, 23, 16)
		star(16, 7, 2)
		star(16, 25, 2)

	func pair() -> void:
		candle(11, 7, 17, 6, 1)
		candle(21, 10, 17, 6, -1)
		arrow(5, 20, 5, 14, 5, 9)
		arrow(27, 8, 27, 14, 27, 19)
		text_mini("×2", 16, 24, IVORY)

	func damp() -> void:
		candle(16, 9, 25, 6, 1)
		for cx in [7, 25]:
			candle(cx, 19, 25, 6, -1, "1")
			arrow(cx, 9, cx, 12, cx, 16)
		line(5, 8, 16, 4, GOLD)
		line(16, 4, 27, 8, GOLD)

	func ends() -> void:
		for cx in [11, 21]:
			candle(cx, 15, 21, 3, 0)
		for cx in [6, 16, 26]:
			candle(cx, 12, 24, 4, 1)
		arrow(15, 9, 10, 3, 6, 9)
		arrow(17, 9, 22, 3, 26, 9)
		hline(4, 8, 27, GOLD)
		hline(24, 28, 27, GOLD)

	func twins() -> void:
		candle(7, 11, 21, 5, 1)
		candle(25, 11, 21, 5, -1)
		arrow(6, 8, 16, 2, 26, 8)
		arrow(26, 24, 16, 30, 6, 24)
		text_mini("+3", 16, 16, IVORY)

	func fix() -> void:
		for cx in [9, 23]:
			candle(cx, 10, 22, 7, 1, "6")
		hline(14, 18, 14, IVORY)
		hline(14, 18, 17, IVORY)
		hline(6, 26, 6, GOLD)
		hline(6, 26, 26, GOLD)
		star(16, 6, 2)
		star(16, 26, 2)


static func paint(d: Node2D, id: String, rect: Rect2, tint: Color = Color.WHITE, bitmap: Image = null) -> void:
	var p := Plate.new(d, rect, tint)
	p.bitmap = bitmap
	p.ground()
	match id:
		"flip": p.flip()
		"double": p.double_up()
		"echo": p.copy(false)
		"follow": p.follow()
		"pivot": p.pivot()
		"mirror": p.mirror()
		"limit": p.limit()
		"rally": p.rally()
		"absorb": p.absorb()
		"invert": p.copy(true)
		"front": p.front()
		"spread": p.spread()
		"pair": p.pair()
		"damp": p.damp()
		"ends": p.ends()
		"twins": p.twins()
		"fix": p.fix()
