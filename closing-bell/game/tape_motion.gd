extends RefCounted

## The printed graduations stay put for the whole night. Compute the exact
## envelope of both plays once, including the order in which they can be used.
const DURATION := .34
var high := 1
var low := -1
var opening: Array[int] = []
var _night := ""
var _from := PackedFloat32Array()
var _to: Array[int] = []
var _start := -1.
var prices := PackedFloat32Array()
var revision := 0
var moving := false

func _include(values: Array[int]) -> void:
	var y := 0
	for v in values:
		y += v
		high = maxi(high,y)
		low = mini(low,y)

func _range(g: RefCounted) -> void:
	high = 4
	low = -4
	_include(opening)
	for first in g.hand.size():
		for slot in opening.size():
			var a: Array[int] = g.effect_on(opening,first,slot)
			if a.is_empty(): continue
			_include(a)
			if g.MAX_PLAYS < 2: continue
			for second in g.hand.size():
				if first == second: continue
				for other in opening.size():
					_include(g.effect_on(a,second,other))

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
	var ids: Array[String] = []
	for item in g.hand: ids.append(item.id)
	var identity := str(g.day,ids,g.original)
	if _night != identity:
		_night = identity
		opening = g.original.duplicate() if g.original.size()==g.deltas.size() else g.deltas.duplicate()
		_range(g)
		_to = g.deltas.duplicate()
		prices = _sample(1.)
		moving = false
		revision += 1
		return
	if _to != g.deltas:
		# Retarget from the frame that was actually on glass, including
		# rapid undo / replay during an unfinished transition.
		_start = now
		_from = prices
		_to = g.deltas.duplicate()
		moving = true
	if not moving: return
	var t := 1. if snap else smoothstep(0.,DURATION,now-_start)
	prices = _sample(t)
	moving = t < 1.
	revision += 1
