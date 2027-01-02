extends RefCounted

## Smoothly fit the Y-axis envelope to the live cumulative tape so candles
## stay lush and readable, animating both bars and scale on plays and undos.
const DURATION := .34
const MIN_SPAN := 8
var high := 4
var low := -4
var view_high := 4.0
var view_low := -4.0
var opening: Array[int] = []
var _night := ""
var _from := PackedFloat32Array()
var _to: Array[int] = []
var _from_high := 4.0
var _from_low := -4.0
var _start := -1.
var prices := PackedFloat32Array()
var revision := 0
var moving := false

static func bounds_for(values: Array[int]) -> Vector2i:
	var lo := 0
	var hi := 0
	var y := 0
	for v in values:
		y += v
		hi = maxi(hi, y)
		lo = mini(lo, y)
	var raw_span := maxi(hi - lo, 1)
	var pad := maxi(1, roundi(raw_span * 0.08))
	hi += pad
	lo -= pad
	if hi - lo < MIN_SPAN:
		var need := MIN_SPAN - (hi - lo)
		var up := ceili(need * 0.5)
		hi += up
		lo -= need - up
	return Vector2i(lo, hi)

func reset() -> void:
	_night = ""
	moving = false

func _sample(t: float) -> PackedFloat32Array:
	var path := PackedFloat32Array([0.])
	var y := 0.
	for i in _to.size():
		y += _to[i]
		path.append(lerpf(_from[i+1],y,t) if t < 1. else y)
	return path

func sync(g: RefCounted, now: float, snap: bool) -> void:
	if g.deltas.is_empty():
		reset()
		return
	var identity := str(g.run_seed, g.day, g.original)
	if _night != identity:
		_night = identity
		opening = g.original.duplicate() if g.original.size()==g.deltas.size() else g.deltas.duplicate()
		_to = g.deltas.duplicate()
		var b := bounds_for(_to)
		low = b.x
		high = b.y
		view_low = float(low)
		view_high = float(high)
		_from_low = view_low
		_from_high = view_high
		prices = _sample(1.)
		moving = false
		revision += 1
		return
	if _to != g.deltas:
		# Retarget from the frame that was actually on glass, including
		# rapid undo / replay during an unfinished transition.
		_start = now
		_from = prices
		_from_low = view_low
		_from_high = view_high
		_to = g.deltas.duplicate()
		var b := bounds_for(_to)
		low = b.x
		high = b.y
		moving = true
	if not moving: return
	var t := 1. if snap else smoothstep(0.,DURATION,now-_start)
	prices = _sample(t)
	view_low = lerpf(_from_low, float(low), t)
	view_high = lerpf(_from_high, float(high), t)
	moving = t < 1.
	revision += 1
