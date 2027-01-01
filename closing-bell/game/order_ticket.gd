extends RefCounted
## Keep cash and the next audit in view, including during the count.
const Pix = preload("res://pixel_ui.gd")
const KEYS := ["long", "short", "one", "two", "four"]
const LABELS := ["押涨", "押跌", "×1", "×2", "×4"]
const INK := Pix.INK
const PEARL := Pix.PEARL
const SOFT := Pix.SOFT
const HOLLOW := Pix.HOLLOW
const CAP := Pix.CAP
const BRASS := Pix.BRASS
const X := 1039.0
const W := 333.0
const STRIKE_KEY := Rect2(X, 661, W, 87)

static func _funds(d: Node2D) -> void:
	var g = d.game
	var cash: int = g.capital if d.reel < 0 else g.capital - g.last.pnl + d.tally_amount()
	var ratio := clampf(float(cash) / g.target, 0, 1)
	var well := Rect2(X, 55, W, 182)
	Pix.rounded(d, well, HOLLOW, 13, Color("506784"))
	Pix.rounded(d, well.grow(-1), HOLLOW, 12, Color("091329"), 2)
	d._text("资金", X+21, 121, 21, SOFT, d.bold, 91)
	d._right("$%d" % cash, X+W-20, 131, 200, 57, BRASS, d.mono)
	Pix.rounded(d, Rect2(X+22, 157, W-44, 8), Color("344d66"), 4)
	if ratio > 0:
		Pix.rounded(d, Rect2(X+22, 157, maxf(8, (W-44)*ratio), 8), BRASS if ratio < 1 else d.COOL, 4)
	d._text("第 %d 夜目标" % (g.act * 4), X+21, 207, 19, SOFT, d.bold, 173)
	d._right("$%d" % g.target, X+W-20, 209, 109, 28, PEARL, d.mono)

static func choice(d: Node2D, i: int, active: bool, y := 269.0) -> void:
	var columns := 3 if i>=2 and d.game.has_piles() else 2
	var width := (W+13)/columns
	var r := Rect2(X + (i if i<2 else i-2)*width, y+(114 if i>=2 else 0),width-13,96 if i<2 else 72)
	var id: String = KEYS[i]
	d.zones[id] = r
	var tone: Color = [d.up_color, d.down_color, PEARL, PEARL, BRASS][i]
	var ink := INK if active else (tone if i < 2 else SOFT)
	var offset := Pix.key(d, id, r, tone if active else CAP, 12)
	r.position.y += offset
	if i < 2:
		var s := 1.0 if i == 0 else -1.0
		var p := r.get_center() - Vector2(22, 18)
		var b := p + Vector2(44, -11 * s)
		d.draw_polyline(PackedVector2Array([p + Vector2(0, 11 * s), p + Vector2(15, -4 * s),
				p + Vector2(26, 4 * s), b]), ink, 4, true)
		d.draw_polyline(PackedVector2Array([b - Vector2(14, 0), b, b + Vector2(0, 14 * s)]), ink, 4, true)
		d._mid(LABELS[i], r.position.x + 8, r.end.y - 16, 144, 25, ink, d.face)
	else:
		d._mid(LABELS[i], r.position.x, r.position.y + 48, r.size.x, 35, ink, d.mono)

static func _terms(d: Node2D, q: Dictionary) -> void:
	if d._simple_ticket():
		var r := Rect2(X, 269, W, 186)
		var key := Rect2(X+17, 383, W-34, 52)
		d.zones["choices"] = key
		Pix.rounded(d, r, HOLLOW, 12, Color("536e8f"))
		d._mid("押涨   ×1", X+9, 348, W-18, 43, d.up_color, d.face)
		var offset := Pix.key(d, "choices", key, CAP, 9)
		d._mid("更改押法", X+19, 416+offset, W-38, 19, PEARL, d.bold)
	else:
		var active := [d.side == 1, d.side == -1, d.stake == 1, d.stake == 2, d.stake == 4]
		for i in 2+d.game.stakes().size(): choice(d, i, active[i])
	var warning := "第 %d 根停手" % (q.exit + 1) if q.liquidated else "亏 %d 点停手" % q.stop
	var surcharge: bool = d.game.day % 4 != 0 and d.stake > 1
	var y := 530 if surcharge else 548
	d._mid(warning, X, y, W, 24, d.HOT if q.liquidated else PEARL, d.bold)
	d._mid("手续费 $%d" % q.fee, X, y+42, W, 20, SOFT, d.ui)
	if surcharge:
		var label := "下夜四倍手续费 $%d" if d.stake == 4 else "下夜双倍手续费 $%d"
		d._mid(label % d.game.margin_fee(d.game.streak + 1, d.stake), X, y+80, W, 17, BRASS, d.bold)

static func _tally(d: Node2D, q: Dictionary) -> void:
	var amount: int = d.tally_amount()
	var beat: float = d.reel - d.STRIKE - (d.tick if d.counting() else q.exit + 1) * d.BEAT
	var pop := 0.0 if d.calm else sin(clampf(beat / 0.115, 0, 1) * PI)
	d._mid("行情" if d.counting() else "净收益", X, 360, W, 26, PEARL, d.face)
	d._mid(d._money(amount), X, 468, W, 75 + roundi(pop * 8), d._amount_color(amount), d.mono)
	var step: float = (W-18) / d.game.candles
	for i in d.game.candles:
		Pix.rounded(d, Rect2(X+12 + i*step, 544, step-6, 8), BRASS if i <= d.tick else CAP, 4)

# The cloche is part of the strike key, with a short mechanical travel on hit.
static func _cloche(d: Node2D, at: Vector2, ink: Color, travel: float) -> void:
	var c := at + Vector2(0, 5)
	d.draw_line(c + Vector2(0, -14), c + Vector2(0, -21+travel), ink, 3, true)
	d.draw_line(c + Vector2(-5, -21+travel), c + Vector2(5, -21+travel), ink, 3.5, true)
	d.draw_arc(c, 15.0, -PI, 0, 24, ink, 3.5, true)
	d.draw_arc(c, 9.5, -2.9, -1.9, 10, ink, 2.2, true)
	d.draw_line(c - Vector2(18, 0), c + Vector2(18, 0), ink, 3, true)
	d.draw_line(c + Vector2(-21, 6), c + Vector2(21, 6), ink, 4, true)

static func paint(d: Node2D, q: Dictionary) -> void:
	_funds(d)
	if d.reel < 0: _terms(d, q)
	else: _tally(d, q)
	var cancel: bool = d.selected >= 0
	var label := ("点击跳过" if d.reel >= 0.2 else "收盘中") if d.reel >= 0 else ("取消选牌" if cancel else "敲钟收盘")
	strike(d, "settle", label, cancel or d.reel >= 0)


static func strike(d: Node2D, id: String, label: String, dark := false) -> void:
	if d.reel < 0: d.zones[id] = STRIKE_KEY
	var offset := Pix.key(d, id, STRIKE_KEY, CAP if dark else BRASS, 14)
	var left := X + 10
	var span := W - 20
	if not dark:
		var size: float = d.face.get_string_size(d.tr_text(label), HORIZONTAL_ALIGNMENT_LEFT, -1, 31).x
		var start := X + (W - minf(size, W-80) - 58)*0.5
		_cloche(d, Vector2(start + 21, 707 + offset), INK, maxf(0, offset))
		left = start + 58
		span = minf(size+2, W-78)
	d._mid(label, left, 715 + offset, span, 31, PEARL if dark else INK, d.face)
