class_name CameraPixelRig
extends Node3D

const CAM_OFFSET := Vector3(0.0, 14.5, 13.8)
const LOOK_OFFSET := Vector3(0.0, 0.7, -0.4)
const FOLLOW_SPEED: float = 8.5

var target: Node3D
var camera: Camera3D
var _trauma: float = 0.0
var _focus_pos: Vector3 = Vector3(0.0, 0.0, 6.0)


func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "PixelCamera3D"
	camera.fov = 29.0
	camera.near = 0.2
	camera.far = 120.0
	camera.current = true
	add_child(camera)
	GameState.screen_shake_requested.connect(_on_shake_requested)
	snap_to_target()


func snap_to_target() -> void:
	if is_instance_valid(target):
		_focus_pos = target.global_position
	var cam_pos: Vector3 = _focus_pos + CAM_OFFSET
	camera.position = cam_pos
	camera.look_at(_focus_pos + LOOK_OFFSET, Vector3.UP)


func _process(delta: float) -> void:
	if is_instance_valid(target):
		var t: float = 1.0 - exp(-FOLLOW_SPEED * delta)
		_focus_pos = _focus_pos.lerp(target.global_position, t)

	var shake_offset := Vector3.ZERO
	if _trauma > 0.001:
		_trauma = maxf(0.0, _trauma - delta * 2.4)
		var mag: float = _trauma * _trauma * 0.45
		shake_offset = Vector3(
			randf_range(-mag, mag),
			randf_range(-mag, mag),
			randf_range(-mag * 0.5, mag * 0.5)
		)

	camera.position = _focus_pos + CAM_OFFSET + shake_offset
	camera.look_at(_focus_pos + LOOK_OFFSET, Vector3.UP)


func _on_shake_requested(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)
