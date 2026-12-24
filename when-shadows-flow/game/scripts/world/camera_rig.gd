class_name CameraRig
extends Node3D

## Smooth 3D orbital camera rig for Shadow Flows PC Edition:
## - Tracks logical puzzle view (Q/E / LB/RB) smoothly along 90-degree increments.
## - Supports zero-cost PC Free Look via Right-Mouse Drag or Gamepad Right Stick.
## - Smooth zoom (Mouse Wheel / LT/RT) + auto-framing to board dimensions.
## - Cinematic zoom-dive when entering/leaving the Golden Courtyard.
## - Trauma-based subtle hit-shake on water combos & bomb blasts.

const BASE_AZIMUTH_OFFSET: float = 0.29
const BASE_PITCH_DEG: float = 47.0

var camera: Camera3D
var pivot: Node3D

var target_turn: float = 0.0
var current_turn: float = 0.0
var peek_yaw: float = 0.0
var peek_pitch: float = 0.0
var _peek_target_yaw: float = 0.0
var _peek_target_pitch: float = 0.0
var _is_peeking_mouse: bool = false

var base_distance: float = 13.5
var zoom_factor: float = 1.0
var target_zoom: float = 1.0
var focus_offset: Vector3 = Vector3.ZERO
var target_focus: Vector3 = Vector3.ZERO

var dive_amount: float = 0.0
var _shake_trauma: float = 0.0
var _shake_clock: float = 0.0


func _ready() -> void:
	pivot = Node3D.new()
	pivot.name = "CameraPivot"
	add_child(pivot)

	camera = Camera3D.new()
	camera.name = "MainCamera"
	camera.fov = 33.0
	camera.near = 0.2
	camera.far = 160.0
	camera.current = true
	pivot.add_child(camera)
	_apply_transform()


func snap_to_board(w: int, h: int, max_z: int, turn_steps: float) -> void:
	var span: float = maxf(float(w), float(h) * 1.08) + float(max_z) * 0.45
	base_distance = clampf(span * 1.92 + 3.4, 8.8, 22.5)
	target_turn = turn_steps
	current_turn = turn_steps
	target_zoom = 1.0
	zoom_factor = 1.0
	target_focus = Vector3(0.0, float(max_z) * 0.26, 0.0)
	focus_offset = target_focus
	reset_peek()
	_apply_transform()


func frame_board_smooth(w: int, h: int, max_z: int) -> void:
	var span: float = maxf(float(w), float(h) * 1.08) + float(max_z) * 0.45
	base_distance = clampf(span * 1.92 + 3.4, 8.8, 22.5)
	target_focus = Vector3(0.0, float(max_z) * 0.26, 0.0)


func set_logical_turn(turn_steps: float, instant: bool = false) -> void:
	target_turn = turn_steps
	if instant or bool(GameData.prefs["reduced"]):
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
	var turn_rate: float = 14.0 if not reduced else 40.0
	current_turn = lerpf(current_turn, target_turn, clampf(delta * turn_rate, 0.0, 1.0))
	zoom_factor = lerpf(zoom_factor, target_zoom, clampf(delta * 10.0, 0.0, 1.0))
	focus_offset = focus_offset.lerp(target_focus, clampf(delta * 8.5, 0.0, 1.0))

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
	var pitch_rad: float = deg_to_rad(BASE_PITCH_DEG) + peek_pitch - dive_amount * 0.30
	pitch_rad = clampf(pitch_rad, deg_to_rad(24.0), deg_to_rad(68.0))
	var dist: float = base_distance * zoom_factor * (1.0 - dive_amount * 0.42)

	var shake_off: Vector3 = Vector3.ZERO
	if _shake_trauma > 0.001:
		var p: float = _shake_trauma * _shake_trauma * 0.24
		shake_off = Vector3(sin(_shake_clock * 1.1) * p, cos(_shake_clock * 1.45) * p * 0.7, sin(_shake_clock * 0.87) * p)

	pivot.position = focus_offset + shake_off
	var horiz: float = cos(pitch_rad) * dist
	var vert: float = sin(pitch_rad) * dist
	var cam_local: Vector3 = Vector3(sin(yaw) * horiz, vert, cos(yaw) * horiz)
	camera.position = cam_local
	camera.look_at(pivot.position, Vector3.UP)
