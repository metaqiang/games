extends RefCounted

## Touch coordinates are in the same 1280x720 logical canvas as mouse picking.
## This adapter never touches puzzle state. One finger can tap OR step, two
## fingers can inspect OR zoom. Adding a finger permanently cancels the tap.
signal tap(position: Vector2)
signal step(action: String)
signal zoom(amount: float)
signal look(delta: Vector2)
signal release_view()
signal recenter()

const SWIPE := 42.0
const TAP_SLOP := 16.0
const PINCH := 24.0
enum Mode { SINGLE, PAIR, PAN, PINCHING, FINISHED }
var _mode := Mode.SINGLE
var _touches := {}
var _start := Vector2.ZERO
var _distance := 0.0
var _centre := Vector2.ZERO
var _peak := 0.0


func cancel() -> void:
	_touches.clear()
	_mode = Mode.SINGLE


func _midpoint() -> Vector2:
	var points := _touches.values()
	return (points[0] + points[1]) * 0.5


func _span() -> float:
	var points := _touches.values()
	return maxf(1, points[0].distance_to(points[1]))


func _drag_pair() -> void:
	var centre := _midpoint()
	var span := _span()
	if _mode == Mode.PAIR:
		# The OS delivers the two positions separately. Prefer translation
		# when the centroid moves further than the finger separation.
		var pan := centre.distance_to(_centre)
		var separation := absf(span - _distance)
		if separation > PINCH and separation > pan * 1.6:
			_mode = Mode.PINCHING
		elif pan > TAP_SLOP:
			_mode = Mode.PAN
		else:
			return
	if _mode == Mode.PINCHING:
		zoom.emit(log(_distance / span))
	elif _mode == Mode.PAN:
		look.emit(centre - _centre)
	_distance = span
	_centre = centre


# UI-owned presses stay with Godot's touch-to-mouse emulation through release.
func feed(event: InputEvent, over_ui: bool = false) -> bool:
	if event is InputEventScreenTouch:
		if event.pressed:
			if over_ui and _touches.is_empty():
				return false
			_touches[event.index] = event.position
			if _touches.size() == 1:
				_mode = Mode.SINGLE
				_start = event.position
				_peak = 0
			elif _touches.size() == 2 and _mode == Mode.SINGLE:
				_mode = Mode.PAIR
				_centre = _midpoint()
				_distance = _span()
			else:
				if _mode == Mode.PAN:
					release_view.emit()
				_mode = Mode.FINISHED
			return true
		if not _touches.has(event.index):
			return false
		_touches.erase(event.index)
		var last_mode := _mode
		_mode = Mode.FINISHED
		if event.canceled:
			return true
		if last_mode == Mode.SINGLE:
			var delta: Vector2 = event.position - _start
			if delta.length() >= SWIPE:
				if absf(delta.x) > absf(delta.y):
					step.emit("R" if delta.x > 0 else "L")
				else:
					step.emit("D" if delta.y > 0 else "U")
			elif maxf(delta.length(), _peak) <= TAP_SLOP:
				tap.emit(event.position)
		elif last_mode == Mode.PAN:
			release_view.emit()
		elif last_mode == Mode.PAIR:
			recenter.emit()
		return true
	if event is InputEventScreenDrag and _touches.has(event.index):
		_touches[event.index] = event.position
		if _mode == Mode.SINGLE:
			_peak = maxf(_peak, event.position.distance_to(_start))
		elif _touches.size() == 2 and _mode != Mode.FINISHED:
			_drag_pair()
		return true
	return false
