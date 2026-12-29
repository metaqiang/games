class_name CameraRig
extends Node3D

## Smooth 3D orbital camera rig for Borrowed Moonlight PC Edition:
## - The turntable moves independently of the moon, camera and harbour.
## - Supports zero-cost PC Free Look via mouse drag or Gamepad Right Stick.
## - Smooth zoom (Mouse Wheel / LT/RT) + auto-framing to board dimensions.
## - Cinematic zoom-dive when entering/leaving the Golden Courtyard.
## - Trauma-based subtle hit-shake on water combos & bomb blasts.

const BASE_AZIMUTH_OFFSET: float = 0.305
const BASE_PITCH_DEG: float = 58.9
const CLEAR_RISE_DEG := 3.5
const CLEAR_RISE_SECONDS := 0.95
const DRAG_TURN_PX := 140.0

var camera: Camera3D
var pivot: Node3D

signal heading_changed(offset: int)
signal view_changed(logical_turn: float, visual_turn: float)
const ROTATE_SECONDS := 0.32
var current_turn: float = 0.0
# A latched inspection heading is visual only. Keep it out of the puzzle
# state, history, level solutions and replay. Positive angles follow Q.
var camera_offset := 0
var _stick_turn := 0
var _stick_blocked := false
var peek_yaw: float = 0.0
var peek_pitch: float = 0.0
var _peek_target_yaw: float = 0.0
var _peek_target_pitch: float = 0.0
var _peek_distance := Vector2.ZERO
var _is_peeking_mouse: bool = false

var _room := PackedVector3Array()
var _inner: bool = false
var _lesson := false
var _frame_centre := 0.47
var _frame_height := 0.767
var _courtyard_room := PackedVector3Array()
var courtyard_origin := Vector3.ZERO
var courtyard_scale := 1.0
var approach_start := Vector3.ZERO
var approach_end := Vector3.ZERO
var approach_foot := Vector3.ZERO
var zoom_factor: float = 1.0
var target_zoom: float = 1.0

var dive_amount: float = 0.0
var menu_open := false
var celebrating := false
var _clear_lift := 0.0
var _recede := 0.0
var _shake_trauma: float = 0.0
var _shake_clock: float = 0.0


func _ready() -> void:
	pivot = Node3D.new()
	pivot.name = "CameraPivot"
	add_child(pivot)

	camera = Camera3D.new()
	camera.name = "MainCamera"
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.near = 0.2
	camera.far = 64.0
	camera.current = true
	pivot.add_child(camera)
	GameData.settings_changed.connect(_apply_transform)
	_apply_transform()


# A rectangular map may contain unused rows, or a single outlying tile.
# The rectangle of occupied centres in camera space is symmetric through
# all four quarter turns. Its centre is the shaft of the turntable.
static func deck_center(room: Dictionary) -> Vector3:
	var w := int(room.w)
	var middle := (Vector2(w, room.h) - Vector2.ONE) * 0.5
	var lo := Vector2(INF, INF)
	var hi := -lo
	for i in room.c.size():
		if room.c[i] == -2:
			continue
		var p := (Vector2(i % w, floorf(float(i) / w)) - middle).rotated(BASE_AZIMUTH_OFFSET)
		lo = lo.min(p)
		hi = hi.max(p)
	if not lo.is_finite():
		return Vector3.ZERO
	var axis := ((lo + hi) * 0.5).rotated(-BASE_AZIMUTH_OFFSET)
	return Vector3(axis.x, 0.0, axis.y)


func _points(m: Dictionary, inner: bool) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var axis := Vector3.ZERO if inner else deck_center(m)
	var w := int(m["w"])
	var h := int(m["h"])
	for i in range(w * h):
		if not inner and m["c"][i] == -2:
			continue
		pts.append(Vector3(i % w - (w - 1) * 0.5, m["z"][i] * BoardRenderer3D.ELEV_STEP,
			floorf(float(i) / w) - (h - 1) * 0.5) - axis)
	if inner:
		# Include the four thresholds and the corners of the brass frame.
		for x in [-1, 1]:
			for z in [-1, 1]:
				pts.append(Vector3(x * (w * 0.5 - 0.22), 0.0, z * (h * 0.5 - 0.22)))
			pts.append(Vector3(x * (w * 0.5 + 0.52), 0.0, 0.0))
			pts.append(Vector3(0.0, 0.0, x * (h * 0.5 + 0.52)))
	return pts


func set_room(m: Dictionary, inner: bool) -> void:
	_inner = inner
	_room = _points(m, inner)


func set_courtyard(m: Dictionary) -> void:
	_courtyard_room = _points(m, true)


func set_lesson_height(fraction: float) -> void:
	# A lesson can be one or two lines plus first-level controls. Use the
	# same safe area outside and inside the court, even during the dive.
	var upper: float = 0.08
	var lower: float = clampf(1.0 - fraction - 0.014, 0.52, 0.925)
	_lesson = fraction > 0.0
	_frame_centre = (upper + lower) * 0.5 if _lesson else 0.47
	_frame_height = minf(0.767, lower - upper)
	_apply_transform()


func snap_to_board(turn_steps: float) -> void:
	celebrating = false
	_clear_lift = 0.0
	_shake_trauma = 0.0
	camera_offset = 0
	current_turn = turn_steps
	target_zoom = 1.0
	zoom_factor = 1.0
	dive_amount = 0.0
	reset_peek()
	_apply_transform()


# Use the swept silhouette. A single orthographic frame covers all four
# headings and every angle in between, including asymmetric or tall rooms.
# Rotating no longer re-centres or zooms the harbour beneath the board.
func _frame(points: PackedVector3Array, inner: bool, pitch: float, aspect: float) -> Vector3:
	if points.is_empty():
		return Vector3(0, 0, 9)
	var rise := sin(pitch)
	var up := cos(pitch)
	var radius := 0.0
	var top := INF
	var bottom := -INF
	for v in points:
		var edge := Vector2(absf(v.x) + 0.5, absf(v.z) + 0.5).length()
		radius = maxf(radius, edge)
		top = minf(top, -edge * rise - (v.y + 1.0) * up)
		bottom = maxf(bottom, edge * rise + 0.54 * up)
	var height := maxf((radius * 2.0 + 0.28) / (aspect * 0.96), (bottom - top + 0.24) / _frame_height)
	if not inner:
		# A small deck still needs room for the two side piers. On narrower
		# screens keep the puzzle large and allow scenery to crop instead.
		height = maxf(height, 2.0 * (radius + 4.28) / (maxf(aspect, 1.55) * 0.96))
	# A tall tower near one edge must not pull the entire floor below centre.
	# With the lower strip in use, allow one tier of recentering to
	# keep tall rooms legible without unnecessarily shrinking the board.
	var mid := maxf(-up if _lesson else -0.35 * up, (top + bottom) * 0.5)
	# Reserve the upper HUD even as the tallest corner passes behind it.
	var clearance := _frame_height * 0.5 if _lesson else 0.389
	height = maxf(height, (mid - top) / clearance)
	return Vector3(0.0, mid, maxf(height, 720.0 / (183.0 if inner else 168.0)))


func set_logical_turn(turn_steps: float) -> void:
	current_turn = turn_steps
	_apply_transform()


func inspect(step: int) -> void:
	# Compensate the new base angle with the current preview. A drag thus
	# continues from the point of release and never replays its first half.
	var residue := peek_yaw + step * PI * 0.5
	camera_offset = posmod(camera_offset + step, 4)
	_stick_turn = 0
	_is_peeking_mouse = false
	set_mouse_peek(Vector2.ZERO)
	peek_yaw = 0.0 if GameData.prefs.reduced else wrapf(residue, -PI, PI)
	_apply_transform()
	heading_changed.emit(camera_offset)


func recenter() -> void:
	reset_peek()
	camera_offset = 0
	target_zoom = 1.0
	# A return from the reverse side must never sweep a half circle.
	_apply_transform()
	heading_changed.emit(camera_offset)


func set_mouse_peek_active(active: bool) -> void:
	if active:
		_stick_turn = 0
	elif _is_peeking_mouse and absf(_peek_distance.x) >= DRAG_TURN_PX:
		inspect(1 if _peek_distance.x > 0 else -1)
		return
	set_mouse_peek(Vector2.ZERO)
	_is_peeking_mouse = active


func add_mouse_peek(delta_px: Vector2) -> void:
	set_mouse_peek(_peek_distance + delta_px)


# Clamp only the preview. Returning to the press point after a long drag
# must restore the original heading, even when the preview hit its limit.
func set_mouse_peek(distance_px: Vector2) -> void:
	_peek_distance = distance_px
	_peek_target_yaw = clampf(-distance_px.x * 0.0055, -0.78, 0.78)
	_peek_target_pitch = clampf(distance_px.y * 0.0042, -0.28, 0.28)


func set_stick_peek(stick: Vector2) -> void:
	if _is_peeking_mouse:
		return
	if stick.length() <= 0.18:
		_stick_blocked = false
		if _stick_turn != 0:
			inspect(_stick_turn)
		_peek_target_yaw = 0.0
		_peek_target_pitch = 0.0
	elif not _stick_blocked:
		# One deliberate flick per return to centre, regardless of frame rate.
		if absf(stick.x) >= 0.88:
			_stick_turn = 1 if stick.x > 0 else -1
		_peek_target_yaw = -stick.x * 0.74
		_peek_target_pitch = stick.y * 0.26


func reset_peek() -> void:
	_is_peeking_mouse = false
	_stick_turn = 0
	_stick_blocked = true
	set_mouse_peek(Vector2.ZERO)
	peek_yaw = 0.0
	peek_pitch = 0.0


func adjust_zoom(delta: float) -> void:
	target_zoom = clampf(target_zoom + delta, 0.70, 1.48)


func add_shake(amount: float) -> void:
	if bool(GameData.prefs["reduced"]):
		return
	_shake_trauma = clampf(_shake_trauma + amount, 0.0, 1.0)


func get_visual_yaw() -> float:
	return get_logical_yaw() + peek_yaw


func get_logical_yaw() -> float:
	return -camera_offset * PI * 0.5 + BASE_AZIMUTH_OFFSET


func _process(delta: float) -> void:
	var reduced: bool = bool(GameData.prefs["reduced"])
	# Advance in real time so skipping the transition cannot fling the camera.
	# On Z, ease back within the reverse step, without resetting inspection.
	var lift_time := CLEAR_RISE_SECONDS if celebrating else 0.13
	_clear_lift = 0.0 if reduced else move_toward(_clear_lift, 1.0 if celebrating else 0.0, delta / lift_time)
	_recede = move_toward(_recede, 1.0 if menu_open and not reduced else 0.0, 1.0 if reduced else delta * 5.0)
	zoom_factor = lerpf(zoom_factor, target_zoom, clampf(delta * 10.0, 0.0, 1.0))

	var peek_speed := 12.0 if _is_peeking_mouse else 15.0
	peek_yaw = lerpf(peek_yaw, _peek_target_yaw, clampf(delta * peek_speed, 0.0, 1.0))
	peek_pitch = lerpf(peek_pitch, _peek_target_pitch, clampf(delta * peek_speed, 0.0, 1.0))

	if reduced:
		_shake_trauma = 0.0
		peek_yaw = 0.0
		peek_pitch = 0.0
	if absf(peek_yaw) < 0.0002:
		peek_yaw = 0.0
	if absf(peek_pitch) < 0.0002:
		peek_pitch = 0.0
	if _shake_trauma > 0.0:
		_shake_clock += delta * 42.0
		_shake_trauma = maxf(0.0, _shake_trauma - delta * 2.4)

	_apply_transform()


func _apply_transform() -> void:
	if camera == null or pivot == null:
		return
	var yaw: float = get_visual_yaw()
	var lift := 0.0 if GameData.prefs.reduced else smoothstep(0.0, 1.0, _clear_lift)
	var pitch_rad := clampf(deg_to_rad(BASE_PITCH_DEG + CLEAR_RISE_DEG * lift) + peek_pitch, 0.48, 1.34)
	var vp := get_viewport().get_visible_rect().size
	var aspect := vp.x / maxf(vp.y, 1.0)
	var frame := _frame(_room, _inner, pitch_rad, aspect)
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var down := Vector3(sin(yaw) * sin(pitch_rad), -cos(pitch_rad), cos(yaw) * sin(pitch_rad))
	var centre := right * frame.x + down * frame.y
	if dive_amount > 0.0 and not _inner:
		# Work in world units all the way to the actual nested board. Its
		# projection at the hand-off is identical at either coordinate scale.
		var dest := _frame(_courtyard_room, true, pitch_rad, aspect)
		var endpoint := courtyard_origin + (right * dest.x + down * dest.y) * courtyard_scale
		var final_size := dest.z * courtyard_scale
		var span := exp(lerpf(log(frame.z), log(final_size), dive_amount))
		# Interpolate the cat's place on the screen, not two world-space
		# camera positions. Even a door near a corner stays on screen.
		var on_shore := (approach_start - centre) / frame.z
		var inside := (approach_end - endpoint) / final_size
		centre = approach_foot - on_shore.lerp(inside, dive_amount) * span
		frame.z = span
	var pullback := maxf(0.045 * lift, 0.105 * smoothstep(0.0, 1.0, _recede))
	camera.size = frame.z * zoom_factor * (1.0 + pullback)
	var dist := 26.0

	var shake_off: Vector3 = Vector3.ZERO
	if _shake_trauma > 0.001:
		var p: float = _shake_trauma * _shake_trauma * 0.24
		shake_off = Vector3(sin(_shake_clock * 1.1) * p, cos(_shake_clock * 1.45) * p * 0.7, sin(_shake_clock * 0.87) * p)

	pivot.position = centre + down * (camera.size * (0.5 - _frame_centre)) + shake_off
	var horiz: float = cos(pitch_rad) * dist
	var vert: float = sin(pitch_rad) * dist
	var cam_local: Vector3 = Vector3(sin(yaw) * horiz, vert, cos(yaw) * horiz)
	camera.position = cam_local
	camera.look_at(pivot.position, Vector3.UP)
	view_changed.emit(current_turn, camera_offset - peek_yaw * 2.0 / PI)
