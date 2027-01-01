class_name BiomeEnvironment
extends Node3D

## The cavern is a separate pixel canvas. The transparent 3D pass lights only
## puzzle pieces, so fog and tonemapping cannot wash out the reference palette.
# Slow drift over the puzzle itself, independent of the distant scenery.
const Grid := preload("res://scripts/world/district_lights.gd")
const HIGH_BUDGET: int = 160
const DUST := ["#ffdaa1", "#ffbf65", "#c9f4ff", "#beb7ff", "#beffed", "#ffaab1", "#8bffd1", "#ff9248", "#d3f8ff"]
var _motes := MultiMeshInstance3D.new()
var _dust := ShaderMaterial.new()
# Compatibility has a different directional shadow filter and no SSAO.
# Match the contact and sky fill without changing the player's preference.
var _compatibility := RenderingServer.get_current_rendering_method() == "gl_compatibility"
var env_res: Environment
var moon_light: DirectionalLight3D
var rim_light: DirectionalLight3D
var moon_ray := Vector2.DOWN
var moon_time := 0.0
var _animate := false
var _court_extent := Vector2(4, 4)
var _arrival := 1.0
const CROSS_TIME := 0.92


# Intel exposes both "HD Graphics 530" and "HD 530" through different
# drivers. Match a whole model number, including ANGLE device strings.
static func is_hd530(adapter: String) -> bool:
	var name_lower := adapter.to_lower().replace("(r)", "").replace("(tm)", "")
	var fields := name_lower.replace(",", " ").replace(")", " ").split(" ", false)
	return name_lower.contains("intel") and "hd" in fields and "530" in fields


static func limited_gpu() -> bool:
	return OS.get_name() == "Windows" and is_hd530(RenderingServer.get_video_adapter_name())


func _ready() -> void:
	var scene := WorldEnvironment.new()
	env_res = Environment.new()
	env_res.background_mode = Environment.BG_COLOR
	env_res.background_color = Color.TRANSPARENT
	env_res.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env_res.ambient_light_color = Color("#b8ced1")
	env_res.ambient_light_energy = 0.56 if _compatibility else 0.46
	env_res.ssao_radius = 0.32
	env_res.ssao_intensity = 0.72
	env_res.ssao_power = 1.1
	env_res.ssao_detail = 0.23
	# An untinted ambient reflection over every face was lifting unlit
	# masonry to grey. Reflections now come from the moon and the vessels.
	env_res.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env_res.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env_res.adjustment_enabled = not _compatibility
	env_res.adjustment_contrast = 1.061
	env_res.adjustment_saturation = 1.047
	env_res.glow_hdr_threshold = 1.16
	env_res.glow_hdr_scale = 1.23
	env_res.glow_intensity = 0.49
	env_res.glow_strength = 0.63
	env_res.glow_bloom = 0.0
	scene.environment = env_res
	add_child(scene)

	moon_light = DirectionalLight3D.new()
	moon_light.name = "Moon"
	moon_light.light_energy = _moon_energy()
	moon_light.light_specular = 0.38
	moon_light.light_angular_distance = 0.55
	moon_light.shadow_enabled = true
	moon_light.shadow_opacity = 0.56 if _compatibility else 0.82
	moon_light.shadow_bias = 0.17 if _compatibility else 0.035
	moon_light.shadow_normal_bias = 1.35 if _compatibility else 0.30
	moon_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	moon_light.directional_shadow_max_distance = 43.0
	add_child(moon_light)
	rim_light = DirectionalLight3D.new()
	rim_light.light_energy = 0.21
	rim_light.light_specular = 0.38
	add_child(rim_light)
	RenderingServer.global_shader_parameter_set("wsf_moon_time", moon_time)
	update_moon_direction(0.0)
	_dust.shader = preload("res://shaders/moon_dust.gdshader")
	_motes.name = "MoonDust"
	_motes.material_override = _dust
	_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_motes.extra_cull_margin = 4.0
	add_child(_motes)
	GameData.settings_changed.connect(_sync_quality)
	_sync_quality()


func _sync_quality() -> void:
	_animate = GameData.prefs.ambient and not GameData.prefs.reduced
	_motes.visible = _animate
	_dust_budget()
	env_res.ssao_enabled = not _compatibility and not limited_gpu() and bool(GameData.prefs["graphics_high"])
	env_res.glow_enabled = env_res.ssao_enabled
	moon_light.shadow_blur = 1.28 if GameData.prefs["graphics_high"] and not _compatibility else 1.0
	if not _animate:
		_arrival = 1.0
	_publish_field()


func _publish_field() -> void:
	var field := Vector4(_court_extent.x, _court_extent.y, _arrival, float(_animate))
	RenderingServer.global_shader_parameter_set("wsf_moon_field", field)


func _dust_budget() -> void:
	if _motes.multimesh != null:
		_motes.multimesh.visible_instance_count = HIGH_BUDGET if GameData.prefs.graphics_high else 68


func set_inside(inside: bool) -> void:
	_dust.set_shader_parameter("room_scale", 0.52 if inside else 1.0)


func set_court(room: Dictionary) -> void:
	_court_extent = Vector2.ONE * IslandLagoon.COURT.sweep_radius(room)
	set_inside(false)
	var points := MultiMesh.new()
	var grain := QuadMesh.new()
	grain.size = Vector2(0.19, 0.19)
	points.transform_format = MultiMesh.TRANSFORM_3D
	points.use_custom_data = true
	points.mesh = grain
	points.instance_count = HIGH_BUDGET
	# A local sequence keeps the field stable on restart and off the
	# random stream used by gameplay. Most sparks skim the waterline.
	var rng := RandomNumberGenerator.new()
	rng.seed = 3571 * int(room.w) + 293 * int(room.h) + int(room.p)
	for i in points.instance_count:
		var angle := 2.399963 * i
		var rain: bool = i % 5 != 0
		var dist: float = rng.randf_range(0.25, 1.05) * _court_extent.x
		if rain:
			dist = rng.randf_range(0.84, 1.81) * _court_extent.x
		var place := Vector3(cos(angle) * dist, rng.randf_range(0.42, 2.27), sin(angle) * dist)
		points.set_instance_transform(i, Transform3D(Basis.IDENTITY, place))
		points.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), 1.0 if rain else rng.randf() * 0.97))
	_motes.multimesh = points
	_dust_budget()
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
	moon_light.light_energy = _moon_energy()


func _moon_energy() -> float:
	var energy := 1.20 + 0.036 * sin(moon_time * 0.72) + 0.014 * sin(moon_time * 0.39)
	return energy * 0.72 if _compatibility else energy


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
	var district: int = int(GameData.get_island(island_idx).previous_id)
	_dust.set_shader_parameter("storm", 0.12 if Grid.upper(district) else 0.52)
	_dust.set_shader_parameter("rain_color", Grid.BUS[district].lerp(Color("#b4c5c6"), 0.54))
	_dust.set_shader_parameter("dust_color", Grid.RELAY[district].lerp(Color(DUST[island_idx]), 0.12))
	_dust.set_shader_parameter("fall", -1.0 if island_idx in [2, 5, 8] else 1.0)
	# Keep the key nearly white for puzzle colours. Reflected skylight
	# and the grazing rim carry the local hue across both scales.
	env_res.ambient_light_color = Color("#c4d7ff").lerp(Grid.STONE[district], 0.29)
	moon_light.light_color = Color("#f3f6ff").lerp(Grid.BUS[district], 0.072)
	rim_light.light_color = Grid.RELAY[district].lerp(Color("#b8dcff"), 0.31)
