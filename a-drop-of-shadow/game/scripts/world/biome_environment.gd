class_name BiomeEnvironment
extends Node3D

## The cavern is a separate pixel canvas. The transparent 3D pass lights only
## puzzle pieces, so fog and tonemapping cannot wash out the reference palette.
var env_res: Environment
var moon_light: DirectionalLight3D
var rim_light: DirectionalLight3D
var moon_ray := Vector2.DOWN
var moon_time := 0.0
var _animate := false
var _court_extent := Vector2(4, 4)
var _arrival := 1.0
const CROSS_TIME := 0.92


func _ready() -> void:
	var scene := WorldEnvironment.new()
	env_res = Environment.new()
	env_res.background_mode = Environment.BG_COLOR
	env_res.background_color = Color.TRANSPARENT
	env_res.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env_res.ambient_light_color = Color("#c1cef7")
	env_res.ambient_light_energy = 0.41
	env_res.ssao_radius = 0.32
	env_res.ssao_intensity = 0.72
	env_res.ssao_power = 1.1
	env_res.ssao_detail = 0.23
	env_res.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	scene.environment = env_res
	add_child(scene)

	moon_light = DirectionalLight3D.new()
	moon_light.name = "Moon"
	moon_light.light_energy = 1.09
	moon_light.light_specular = 0.38
	moon_light.light_angular_distance = 0.55
	moon_light.shadow_enabled = true
	moon_light.shadow_opacity = 0.68
	moon_light.shadow_bias = 0.035
	moon_light.shadow_normal_bias = 0.42
	moon_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	moon_light.directional_shadow_max_distance = 52.0
	add_child(moon_light)
	rim_light = DirectionalLight3D.new()
	rim_light.light_energy = 0.16
	rim_light.light_specular = 0.38
	add_child(rim_light)
	RenderingServer.global_shader_parameter_set("wsf_moon_time", moon_time)
	update_moon_direction(0.0)
	GameData.settings_changed.connect(_sync_quality)
	_sync_quality()


func _sync_quality() -> void:
	_animate = GameData.prefs.ambient and not GameData.prefs.reduced
	env_res.ssao_enabled = bool(GameData.prefs["graphics_high"])
	moon_light.shadow_blur = 1.6 if GameData.prefs["graphics_high"] else 1.0
	if not _animate:
		_arrival = 1.0
	_publish_field()


func _publish_field() -> void:
	var field := Vector4(_court_extent.x, _court_extent.y, _arrival, float(_animate))
	RenderingServer.global_shader_parameter_set("wsf_moon_field", field)


func set_court(room: Dictionary) -> void:
	_court_extent = Vector2.ONE * IslandLagoon.COURT.sweep_radius(room)
	_arrival = 1.0
	_publish_field()


func turn_light() -> void:
	if _animate:
		# Let the new bearing settle before the front reaches the board.
		_arrival = 0.0
		_publish_field()


# All surfaces share one clock. Hold the phase when motion is disabled so
# entering the menu, toggling the option or undoing never flashes the room.
func _process(delta: float) -> void:
	if not _animate:
		return
	if _arrival < 1.0:
		_arrival = minf(1.0, _arrival + delta / CROSS_TIME)
		_publish_field()
	moon_time += minf(delta, 0.1)
	RenderingServer.global_shader_parameter_set("wsf_moon_time", moon_time)
	moon_light.light_energy = 1.09 + 0.036 * sin(moon_time * 0.72) + 0.014 * sin(moon_time * 0.39)


func update_moon_direction(turn_steps: float) -> void:
	# 45 degrees: each additional layer casts one cell further in the
	# puzzle's direction. Free look never changes the logical shadow.
	var angle := -turn_steps * PI * 0.5
	var along := Vector3(sin(angle), 0.0, cos(angle))
	moon_ray = Vector2(along.x, along.z)
	RenderingServer.global_shader_parameter_set("wsf_moon_ray", moon_ray)
	moon_light.basis = Basis.looking_at(along + Vector3.DOWN, Vector3.UP)
	# Keep the skylight on the masonry still while the puzzle light moves.
	var rim := Vector3.LEFT
	rim_light.basis = Basis.looking_at(rim + Vector3.DOWN * 0.35, Vector3.UP)


func apply_island(island_idx: int) -> void:
	var palette: Array = GameData.get_island(island_idx)["grotto"]
	moon_light.light_color = Color("#dfeaff").lerp(Color(palette[3]), 0.075)
	rim_light.light_color = Color(palette[2]).lerp(Color("#aec7ff"), 0.48)
