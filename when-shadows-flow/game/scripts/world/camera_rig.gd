class_name CameraRig
extends Node3D

## Smooth 3D orbital camera rig for Shadow Flows PC Edition:
## - Tracks logical puzzle view (Q/E / LB/RB) smoothly along 90-degree increments.
## - Supports zero-cost PC Free Look via Right-Mouse Drag or Gamepad Right Stick.
## - Smooth zoom (Mouse Wheel / LT/RT) + auto-framing to board dimensions.
## - Cinematic zoom-dive when entering/leaving the Golden Courtyard.
## - Trauma-based subtle hit-shake on water combos & bomb blasts.

const BASE_AZIMUTH_OFFSET: float = 0.305
const BASE_PITCH_DEG: float = 58.9

var camera: Camera3D
var pivot: Node3D

signal view_changed(logical_turn: float, visual_turn: float)
const ROTATE_SECONDS := 0.32
var _spin_from := 0.0
var _spin_t := 1.0
var target_turn: float = 0.0
var current_turn: float = 0.0
var peek_yaw: float = 0.0
var peek_pitch: float = 0.0
var _peek_target_yaw: float = 0.0
var _peek_target_pitch: float = 0.0
var _is_peeking_mouse: bool = false

var _room := PackedVector3Array()
var _inner: bool = false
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
	camera.far = 160.0
	camera.current = true
	pivot.add_child(camera)
	_apply_transform()


func _points(m: Dictionary, inner: bool) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var w := int(m["w"])
	var h := int(m["h"])
	for i in range(w * h):
		if not inner and m["c"][i] == -2:
			continue
		pts.append(Vector3(i % w - (w - 1) * 0.5, m["z"][i] * BoardRenderer3D.ELEV_STEP,
			floorf(float(i) / w) - (h - 1) * 0.5))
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


func snap_to_board(turn_steps: float) -> void:
	target_turn = turn_steps
	_spin_t = 1.0
	current_turn = turn_steps
	target_zoom = 1.0
	zoom_factor = 1.0
	dive_amount = 0.0
	reset_peek()
	_apply_transform()


# Project occupied cell corners including
# their heights. Vector3 stores the two centre coordinates and vertical span.
func _frame(points: PackedVector3Array, inner: bool, yaw: float, pitch: float, aspect: float) -> Vector3:
	if points.is_empty():
		return Vector3(0, 0, 9)
	var c := cos(yaw)
	var s := sin(yaw)
	var rise := sin(pitch)
	var up := cos(pitch)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for v in points:
		var x := c * v.x - s * v.z
		var depth := (c * v.z + s * v.x) * rise
		lo = lo.min(Vector2(x, depth - (v.y + 1.0) * up))
		hi = hi.max(Vector2(x, depth + 0.53 * up))
	var extent := (absf(c) + absf(s)) * Vector2(1.0, rise)
	var bounds := hi - lo + extent + Vector2(0.53, 0.61)
	var usable_height := 0.753 * (708.0 / 720.0)
	var usable_width := minf(aspect * 0.975, usable_height * 1.35)
	var size_y := maxf(bounds.x / usable_width, bounds.y / usable_height)
	size_y = maxf(size_y, 720.0 / (183.0 if inner else 168.0))
	var mid := (lo + hi) * 0.5
	return Vector3(mid.x, mid.y, size_y)


func set_logical_turn(turn_steps: float, instant: bool = false) -> void:
	_spin_from = current_turn
	_spin_t = 0.0
	target_turn = turn_steps
	if instant or bool(GameData.prefs["reduced"]):
		_spin_t = 1.0
		current_turn = turn_steps
		_apply_transform()


func set_mouse_peek_active(active: bool) -> void:
	_is_peeking_mouse = active
	if not active:
		_peek_target_yaw = 0.0
		_peek_target_pitch = 0.0


func add_mouse_peek(delta_px: Vector2) -> void:
	_peek_target_yaw = clampf(_peek_target_yaw - delta_px.x * 0.0055, -0.78, 0.78)
	_peek_target_pitch = clampf(_peek_target_pitch + delta_px.y * 0.0042, -0.28, 0.28)


func set_stick_peek(stick: Vector2) -> void:
	if stick.length() > 0.14:
		_peek_target_yaw = clampf(-stick.x * 0.65, -0.72, 0.72)
		_peek_target_pitch = clampf(stick.y * 0.26, -0.26, 0.26)
	elif not _is_peeking_mouse:
		_peek_target_yaw = 0.0
		_peek_target_pitch = 0.0


func reset_peek() -> void:
	_is_peeking_mouse = false
	_peek_target_yaw = 0.0
	_peek_target_pitch = 0.0
	peek_yaw = 0.0
	peek_pitch = 0.0


func adjust_zoom(delta: float) -> void:
	target_zoom = clampf(target_zoom + delta, 0.70, 1.48)


func add_shake(amount: float) -> void:
	if bool(GameData.prefs["reduced"]):
		return
	_shake_trauma = clampf(_shake_trauma + amount, 0.0, 1.0)


func get_visual_yaw() -> float:
	return -current_turn * PI * 0.5 + BASE_AZIMUTH_OFFSET + peek_yaw


func get_logical_yaw() -> float:
	return -current_turn * PI * 0.5 + BASE_AZIMUTH_OFFSET


func _process(delta: float) -> void:
	var reduced: bool = bool(GameData.prefs["reduced"])
	_recede = move_toward(_recede, 1.0 if menu_open and not reduced else 0.0, 1.0 if reduced else delta * 5.0)
	if _spin_t < 1.0:
		_spin_t = 1.0 if reduced else minf(1.0, _spin_t + delta * float(GameData.prefs["anim_speed"]) / ROTATE_SECONDS)
		current_turn = lerpf(_spin_from, target_turn, smoothstep(0.0, 1.0, _spin_t))
	zoom_factor = lerpf(zoom_factor, target_zoom, clampf(delta * 10.0, 0.0, 1.0))

	var peek_speed: float = 11.0 if _is_peeking_mouse else 6.5
	peek_yaw = lerpf(peek_yaw, _peek_target_yaw, clampf(delta * peek_speed, 0.0, 1.0))
	peek_pitch = lerpf(peek_pitch, _peek_target_pitch, clampf(delta * peek_speed, 0.0, 1.0))

	if _shake_trauma > 0.0:
		_shake_clock += delta * 42.0
		_shake_trauma = maxf(0.0, _shake_trauma - delta * 2.4)

	_apply_transform()


func _apply_transform() -> void:
	if camera == null or pivot == null:
		return
	var yaw: float = get_visual_yaw()
	var pitch_rad := clampf(deg_to_rad(BASE_PITCH_DEG) + peek_pitch, 0.48, 1.34)
	var vp := get_viewport().get_visible_rect().size
	var aspect := vp.x / maxf(vp.y, 1.0)
	var frame := _frame(_room, _inner, yaw, pitch_rad, aspect)
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var down := Vector3(sin(yaw) * sin(pitch_rad), -cos(pitch_rad), cos(yaw) * sin(pitch_rad))
	var centre := right * frame.x + down * frame.y
	if dive_amount > 0.0 and not _inner:
		# Work in world units all the way to the actual nested board. Its
		# projection at the hand-off is identical at either coordinate scale.
		var dest := _frame(_courtyard_room, true, yaw, pitch_rad, aspect)
		var endpoint := courtyard_origin + (right * dest.x + down * dest.y) * courtyard_scale
		var final_size := dest.z * courtyard_scale
		var span := exp(lerpf(log(frame.z), log(final_size), dive_amount))
		# Interpolate the cat's place on the screen, not two world-space
		# camera positions. Even a door near a corner stays on screen.
		var on_shore := (approach_start - centre) / frame.z
		var inside := (approach_end - endpoint) / final_size
		centre = approach_foot - on_shore.lerp(inside, dive_amount) * span
		frame.z = span
	camera.size = frame.z * zoom_factor * (1.0 + 0.105 * smoothstep(0.0, 1.0, _recede))
	var dist := 26.0

	var shake_off: Vector3 = Vector3.ZERO
	if _shake_trauma > 0.001:
		var p: float = _shake_trauma * _shake_trauma * 0.24
		shake_off = Vector3(sin(_shake_clock * 1.1) * p, cos(_shake_clock * 1.45) * p * 0.7, sin(_shake_clock * 0.87) * p)

	pivot.position = centre + down * (camera.size * 0.030) + shake_off
	var horiz: float = cos(pitch_rad) * dist
	var vert: float = sin(pitch_rad) * dist
	var cam_local: Vector3 = Vector3(sin(yaw) * horiz, vert, cos(yaw) * horiz)
	camera.position = cam_local
	camera.look_at(pivot.position, Vector3.UP)
	view_changed.emit(current_turn, current_turn - peek_yaw * 2.0 / PI)
