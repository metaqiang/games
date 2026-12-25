class_name BiomeEnvironment
extends Node3D

## The cavern is a separate pixel canvas. The transparent 3D pass lights only
## puzzle pieces, so fog and tonemapping cannot wash out the reference palette.
var env_res: Environment
var moon_light: DirectionalLight3D
var rim_light: DirectionalLight3D


func _ready() -> void:
	var scene := WorldEnvironment.new()
	env_res = Environment.new()
	env_res.background_mode = Environment.BG_COLOR
	env_res.background_color = Color.TRANSPARENT
	env_res.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env_res.ambient_light_color = Color("#eff3ff")
	env_res.ambient_light_energy = 0.60
	env_res.ssao_radius = 0.32
	env_res.ssao_intensity = 1.12
	env_res.ssao_power = 1.1
	env_res.ssao_detail = 0.54
	env_res.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	scene.environment = env_res
	add_child(scene)

	moon_light = DirectionalLight3D.new()
	moon_light.name = "Moon"
	moon_light.light_energy = 1.02
	moon_light.light_specular = 0.26
	moon_light.light_angular_distance = 0.55
	moon_light.shadow_enabled = true
	moon_light.shadow_opacity = 0.56
	moon_light.shadow_bias = 0.035
	moon_light.shadow_normal_bias = 0.62
	moon_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	moon_light.directional_shadow_max_distance = 52.0
	add_child(moon_light)
	rim_light = DirectionalLight3D.new()
	rim_light.light_energy = 0.28
	rim_light.light_specular = 0.38
	add_child(rim_light)
	update_moon_direction(0.0)
	GameData.settings_changed.connect(_sync_quality)
	_sync_quality()


func _sync_quality() -> void:
	env_res.ssao_enabled = bool(GameData.prefs["graphics_high"])
	moon_light.shadow_blur = 1.3 if GameData.prefs["graphics_high"] else 0.65


func update_moon_direction(turn_steps: float) -> void:
	# 45 degrees: each additional layer casts one cell further in the
	# puzzle's direction. Free look never changes the logical shadow.
	var angle := -turn_steps * PI * 0.5
	var along := Vector3(sin(angle), 0.0, cos(angle))
	moon_light.basis = Basis.looking_at(along + Vector3.DOWN, Vector3.UP)
	rim_light.basis = Basis.looking_at(along.cross(Vector3.UP) + Vector3.DOWN * 0.35, Vector3.UP)


func apply_island(island_idx: int) -> void:
	var palette: Array = GameData.get_island(island_idx)["grotto"]
	moon_light.light_color = Color.WHITE.lerp(Color(palette[3]), 0.12)
	rim_light.light_color = Color(palette[2]).lerp(Color.WHITE, 0.2)
