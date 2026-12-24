class_name CameraPixelRig
extends Node3D

const BASE_RES: Vector2i = Vector2i(480, 270)
const BASE_FOV: float = 29.0
const CAM_OFFSET := Vector3(0.0, 14.4, 14.2)
const LOOK_OFFSET := Vector3(0.0, 0.55, -1.18)
const FOLLOW_SPEED: float = 8.5

var _view_age: float = 0.0
var _distance: float = 0.0
var _route_time: float = 0.0
var _route_center: Vector3
var _route_range: float = 1.0
var target: Node3D
var camera: Camera3D
var _trauma: float = 0.0
var _focus_pos: Vector3 = Vector3(0.0, 0.0, 6.0)


func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "PixelCamera3D"
	camera.near = 0.2
	camera.far = 120.0
	camera.current = true
	add_child(camera)
	get_viewport().size_changed.connect(_fit_lens)
	_fit_lens()
	GameState.screen_shake_requested.connect(_on_shake_requested)
	snap_to_target()


func _fit_lens() -> void:
	# Keep the same focal length in world pixels when taller windows reveal more sky and ground.
	var height_ratio: float = get_viewport().get_visible_rect().size.y / BASE_RES.y
	camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(BASE_FOV * 0.5)) * height_ratio))


func snap_to_target() -> void:
	if is_instance_valid(target):
		_focus_pos = _focus()
	if _view_age == 0.0 and GameState.tutorial:
		_distance = 1.18
	elif _view_age == 0.0:
		_distance = 2.25
		_focus_pos = Vector3(0, 0.33, 0.5)
	elif _route_time > 0:
		_focus_pos = _route_center.lerp(_focus_pos, 0.2)
	var cam_pos: Vector3 = _focus_pos + CAM_OFFSET * _distance
	camera.position = cam_pos
	camera.look_at(_focus_pos + LOOK_OFFSET, Vector3.UP)


# Jump arcs move the horizon only slightly, so the landing and hazards stay visible.
func _focus() -> Vector3:
	var p: Vector3 = target.global_position
	p.y = minf(p.y, 1.5) * 0.5 + maxf(p.y - 1.5, 0.0) * 0.14
	return p


# The short, high view reveals the garden and both endpoints of a long route.
func frame_route(path: PackedVector3Array, seconds: float) -> void:
	var bounds := AABB(path[0], Vector3.ZERO)
	for point: Vector3 in path:
		bounds = bounds.expand(point)
	_route_center = bounds.get_center()
	_route_center.y *= 0.5
	_route_range = clampf(maxf((bounds.size.x + 6.5) / 16.0, (bounds.size.z + 6.0) / 10.5), 1.2, 2.25)
	_route_time = seconds


func _process(delta: float) -> void:
	if GameState.phase == GameState.Phase.TITLE or GameState.phase == GameState.Phase.PAUSED:
		return
	if is_instance_valid(target):
		_view_age += delta
		_route_time = maxf(0, _route_time - delta)
		var reveal: float = 0.0 if GameState.tutorial else 1.0 - smoothstep(0.26, 1.32, _view_age)
		var framed: float = smoothstep(0, 0.38, _route_time)
		var aim: Vector3 = _focus()
		var goal: Vector3 = aim.lerp(Vector3(0, 0.33, 0.5), reveal)
		goal = goal.lerp(_route_center.lerp(aim, 0.20), framed)
		var zoom: float = lerpf(lerpf(1.075, 2.25, reveal), _route_range, framed)
		_distance = lerpf(_distance, zoom, 1.0 - exp(-6.0 * delta))
		_focus_pos = _focus_pos.lerp(goal, 1.0 - exp(-FOLLOW_SPEED * delta))
		var env: Environment = get_world_3d().environment
		if env:
			env.fog_depth_begin = 22.0 + (_distance - 1.0) * 19.0
			env.fog_depth_end = env.fog_depth_begin + 25.0

	var shake_offset := Vector3.ZERO
	if _trauma > 0.001:
		_trauma = maxf(0.0, _trauma - delta * 2.4)
		var mag: float = _trauma * _trauma * 0.45
		shake_offset = Vector3(
			randf_range(-mag, mag),
			randf_range(-mag, mag),
			randf_range(-mag * 0.5, mag * 0.5)
		)

	camera.position = _focus_pos + CAM_OFFSET * _distance + shake_offset
	camera.look_at(_focus_pos + LOOK_OFFSET, Vector3.UP)


func _on_shake_requested(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)
