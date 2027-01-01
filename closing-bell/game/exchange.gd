extends RefCounted
## The chart uses unsigned-by-position market data. Choosing short reverses
## the stop and the payout, never the shape of the candles.
const Pix = preload("res://pixel_ui.gd")
const LEFT := 116.5
const WIDTH := 815.0
const TOP := 121.0
const BOTTOM := 344.0
const INK := Color("061617")
const TICK := Color("aec3dc")
const BRASS := Color("edc581")
const STOP := Color("ff6872")
const PALE := Color("fff4da")
var chime_at := -20.0
var last_day := 0
var last_clock := -20.0
var smooth_y := PackedFloat32Array()

static func _boundary(i: int, count: int) -> float:
	# Share rounded edges between the ruling and hit zones, even for thirds.
	return LEFT + roundf(WIDTH * i / count)

static func lane(i: int, count := 5) -> Rect2:
	var x := _boundary(i, count)
	return Rect2(x, 106, _boundary(i + 1, count) - x, 289)

static func _scale(values: Array[int], stop: int, show_stop: bool, teaching := false) -> Dictionary:
	var prices: Array[int] = [0]
	for n in values:
		prices.append(prices[-1] + n)
	var high := maxi(maxi(prices.max(), stop if show_stop else 0), 2)
	var low := mini(mini(prices.min(), stop if show_stop else 0), -2)
	var top := TOP + (36.0 if teaching else 0.0)
	var unit := (BOTTOM - top - 20) / (high - low)
	var origin := top + 10 + high * unit
	var ys := PackedFloat32Array()
	for price in prices:
		ys.append(origin - price * unit)
	return {"ys": ys, "zero": origin, "step": unit, "top": top, "high": high, "low": low, "last": prices[-1]}

func _grid(d: Node2D, scale: Dictionary, stop: int, danger: bool) -> void:
	var step: float = scale.step
	var risk: float = scale.zero - stop * step
	var stride := 1 if step >= 31 else (2 if step >= 15.5 else (5 if step >= 6.2 else 10))
	# Crisp pixel-aligned ruling printed behind the wicks and labels.
	for i in range(scale.low, scale.high + 1):
		var y: float = scale.zero - i * step
		if danger and absf(risk - y) < 19:
			continue
		var major := i % stride == 0
		if major:
			d._line(119, y, 934, y, Color("ffcf7060") if i == 0 else Color("b9d3f233"), 1.75 if i == 0 else 1.0)
			d._right(d._pm(i), 106, y + 6, 46, 15, PALE if i == 0 else TICK, d.mono)
		if major or step >= 8:
			d._line(111 if major else 115, y, 121, y, Color(TICK, 0.72 if major else 0.36), 2.0)
	var count: int = scale.ys.size() - 1
	for i in count + 1:
		var x := _boundary(i, count)
		d.draw_dashed_line(Vector2(x, scale.top - 5), Vector2(x, BOTTOM + 6), Color("aacdee23"), 1.0, 6.0)
	if danger:
		Pix.hdash(d, 114, 936, risk - 1.5, Color(STOP, 0.88), 9.0, 6.0, 3.0)
		d._right(d._pm(stop), 106, risk + 6, 44, 16, STOP, d.mono)
		d._mid("停", 936, risk + 6, 36, 17, STOP, d.bold)

func _candle(d: Node2D, i: int, q: Dictionary, proposed: int) -> void:
	var values: Array[int] = d.game.deltas
	var r := lane(i, values.size())
	var x := r.get_center().x
	var id := "bar%d" % i
	var armed: bool = d.selected >= 0
	if armed or d.game.used.size() < d.game.play_limit():
		d.zones[id] = r
	var focus: bool = (armed and d.aim == i) or d.cue_target == id
	var now: bool = d.reel >= 0 and d.tick == i
	var faded: bool = i > q.exit or (d.reel >= 0 and d.tick < i)
	var edited := proposed != values[i]
	var tone: Color = d._amount_color(values[i])
	var base := tone.lerp(Color("122444"), 0.70) if faded else tone

	# Crisp stepped pixel corner brackets mark the aimed/active lane without shifting geometry.
	if focus or now or (d.hover == id and d.zones.has(id)):
		var inset := 38 if d.coaching() else 4
		var active := Pix.snap_rect(Rect2(r.position + Vector2(6, inset), r.size - Vector2(12, inset + 3)))
		var tint := BRASS if focus or now else Color(BRASS, 0.55)
		for sx in [-1, 1]:
			for sy in [-1, 1]:
				var px := active.position.x if sx < 0 else active.end.x
				var py := active.position.y if sy < 0 else active.end.y
				d.draw_rect(Rect2(px - (0.0 if sx < 0 else 15.0), py - (0.0 if sy < 0 else 3.0), 15.0, 3.0), tint)
				d.draw_rect(Rect2(px - (0.0 if sx < 0 else 3.0), py - (0.0 if sy < 0 else 15.0), 3.0, 15.0), tint)

	var a := smooth_y[i]
	var b := smooth_y[i + 1]
	var kick := 0.0
	if not d.calm and d.reel < 0 and d.previous.size() == values.size() and d.previous[i] != values[i]:
		kick = sin(PI * clampf((d.clock - d.played_at) / 0.2, 0, 1))
	elif now and not d.calm:
		kick = sin(PI * clampf((d.reel - d.STRIKE - i * d.BEAT) / d.BEAT, 0, 1))
	base = base.lerp(PALE, kick * 0.34)
	var rise: float = d._step(i * 0.048, 0.27)
	b = lerpf(a, b, rise)
	var size_factor := clampf(r.size.x / (WIDTH / 5.0), 0.78, 1.35)
	var width := ((56.0 if now else 50.0) + kick * 12.0) * size_factor
	var half := width * 0.5
	var body := Rect2(x - half, minf(a, b), width, maxf(absf(b - a), 3.0))

	# Pixel open-to-close connector dash to next lane
	if i + 1 < values.size():
		var next_x := lane(i + 1, values.size()).get_center().x
		Pix.hdash(d, x + half + 4.0, next_x - 32.0 * size_factor, b - 1.5, Color(base, 0.78 * rise), 6.0, 6.0, 3.0)

	# Keep exact _line calls for wicks and negative hatches (preserving test_chart.gd marks!)
	var wick := minf(16.0, 9.0 + body.size.y * 0.09) * rise
	d._line(x, body.position.y - wick, x, body.end.y + wick, base, 3.0)

	# A fine lit edge keeps the open and close legible against the cloth.
	if focus or now:
		d.draw_rect(body.grow(6), Color(base, 0.085))
	Pix.candle(d, body, base, values[i] < 0, faded)
	if now or edited:
		d.draw_rect(body.grow(3), BRASS if edited else PALE, false, 2, true)

	# Crisp pixel stop-out target diamond!
	if q.liquidated and q.exit == i:
		Pix.diamond(d, x, b, 9.0, INK)
		Pix.diamond(d, x, b, 6.0, STOP)
		Pix.diamond(d, x, b, 3.0, PALE)

	var label: String = d._pm(values[i])
	if edited:
		label += " → " + d._pm(proposed)
	var ink := PALE if edited or now else (Color("849d98") if faded else tone)
	var label_width := minf(r.size.x - 8, 148)
	d._mid(label, x - label_width * 0.5, 383, label_width, 20 if edited else 24, ink, d.mono)

func present(d: Node2D, projected: Array[int], q: Dictionary, ghost: bool) -> void:
	# Aiming annotates the committed tape. Only a play or undo changes its geometry.
	var values: Array[int] = d.game.deltas
	var stop: int = -q.stop * d.side
	var danger: bool = not d._simple_ticket() or q.liquidated
	var guide := _scale(values, stop, danger, d.coaching())
	var dt: float = d.clock - last_clock
	var fresh: bool = d.game.day != last_day or d.calm or dt < 0 or dt > 0.35 or d.elapsed < dt + 0.001
	last_day = d.game.day
	last_clock = d.clock
	if fresh or smooth_y.size() != guide.ys.size():
		smooth_y = guide.ys
	else:
		for i in smooth_y.size():
			smooth_y[i] = lerpf(smooth_y[i], guide.ys[i], 1.0 - exp(-dt * 22.0))
	_grid(d, guide, stop, danger)
	for i in values.size():
		_candle(d, i, q, projected[i] if ghost else values[i])
	if q.bell_goal > 0 and d.reel < 0:
		d._bell_meter(q, guide.last)
