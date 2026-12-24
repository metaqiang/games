class_name KeepArena
extends Node3D

const PILLAR_MODEL := "res://assets/models/pillar_ruin.glb"
const TORCH_MODEL := "res://assets/models/torch_brazier.glb"

const TEX_STONE := "res://assets/textures/tex_stone_tile.png"
const TEX_MOSS := "res://assets/textures/tex_moss_tile.png"
const TEX_WALL := "res://assets/textures/tex_wall_brick.png"
const TEX_TERRACE := "res://assets/textures/tex_terrace_tile.png"

var player: PlayerController
var shrine: ShrineGoal
var camera_rig: CameraPixelRig
var boss: BossWarden
var layout_archetype: int = 0

var _torch_lights: Array[OmniLight3D] = []
var _torch_flames: Array[Node3D] = []
var _flicker_time: float = 0.0
var _rng: RandomNumberGenerator


func _ready() -> void:
	_rng = GameState.make_floor_rng(GameState.current_floor)
	layout_archetype = (_rng.randi() + GameState.current_floor - 1) % 3
	_build_environment_and_sun()
	_build_courtyard_geometry()
	_build_props_torches_and_traps()
	_spawn_shrine()
	_spawn_relics()
	_spawn_enemies_and_boss()
	_spawn_player_and_camera()


func _build_environment_and_sun() -> void:
	var floor_idx: int = GameState.current_floor
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.fog_enabled = true
	env.fog_density = 0.0085
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC

	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.rotation_degrees = Vector3(-52.0, 28.0, 0.0)

	if floor_idx == 1:
		# Floor 1: Twilight Slate Keep
		env.background_color = Color(0.08, 0.10, 0.18)
		env.ambient_light_color = Color(0.38, 0.46, 0.65)
		env.ambient_light_energy = 0.98
		env.fog_light_color = Color(0.11, 0.14, 0.24)
		sun.light_color = Color(0.92, 0.95, 1.0)
		sun.light_energy = 1.18
	elif floor_idx == 2:
		# Floor 2: Emerald Moss Ruins
		env.background_color = Color(0.06, 0.13, 0.14)
		env.ambient_light_color = Color(0.34, 0.56, 0.48)
		env.ambient_light_energy = 1.02
		env.fog_light_color = Color(0.09, 0.18, 0.18)
		sun.light_color = Color(0.88, 1.0, 0.92)
		sun.light_energy = 1.15
	else:
		# Floor 3: Crimson Ember Citadel (Boss Throne!)
		env.background_color = Color(0.14, 0.06, 0.09)
		env.ambient_light_color = Color(0.58, 0.34, 0.32)
		env.ambient_light_energy = 0.95
		env.fog_light_color = Color(0.20, 0.09, 0.12)
		sun.light_color = Color(1.0, 0.84, 0.72)
		sun.light_energy = 1.25

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)
	add_child(sun)


func _build_courtyard_geometry() -> void:
	var floor_tint: Color = Color.WHITE
	if GameState.current_floor == 2:
		floor_tint = Color(0.90, 1.0, 0.92)
	elif GameState.current_floor == 3:
		floor_tint = Color(1.0, 0.86, 0.82)

	var mat_floor := _make_surface_mat(Color(0.24, 0.28, 0.37), TEX_STONE, Vector3(0.5, 0.5, 0.5), floor_tint)
	var mat_moss := _make_surface_mat(Color(0.29, 0.50, 0.34), TEX_MOSS, Vector3(0.5, 0.5, 0.5), floor_tint)
	var mat_terrace := _make_surface_mat(Color(0.32, 0.35, 0.46), TEX_TERRACE, Vector3(0.5, 0.5, 0.5), floor_tint)
	var mat_wall := _make_surface_mat(Color(0.19, 0.22, 0.31), TEX_WALL, Vector3(0.5, 0.5, 0.5), floor_tint)

	# Main Plaza Floor: 24x24, top at Y = 0.0
	_add_solid_box("MainFloor", Vector3(24.0, 1.0, 24.0), Vector3(0.0, -0.5, 0.0), mat_floor)
	_add_visual_box("CenterCarpet", Vector3(6.4, 0.04, 10.0), Vector3(0.0, 0.02, 2.0), mat_terrace)

	# Outer Perimeter Walls (low south curb keeps camera unobstructed!)
	_add_solid_box("WallNorth", Vector3(25.2, 2.4, 1.2), Vector3(0.0, 1.2, -12.6), mat_wall)
	_add_solid_box("WallWest", Vector3(1.2, 2.2, 25.2), Vector3(-12.6, 1.1, 0.0), mat_wall)
	_add_solid_box("WallEast", Vector3(1.2, 2.2, 25.2), Vector3(12.6, 1.1, 0.0), mat_wall)
	_add_solid_box("WallSouthCurb", Vector3(25.2, 0.55, 1.0), Vector3(0.0, 0.275, 12.5), mat_wall)

	for i in range(-5, 6):
		_add_visual_box("MerlonN_%d" % i, Vector3(1.2, 0.65, 1.3), Vector3(float(i) * 2.2, 2.7, -12.6), mat_terrace)
	for j in range(-4, 5):
		_add_visual_box("MerlonW_%d" % j, Vector3(1.3, 0.6, 1.2), Vector3(-12.6, 2.5, float(j) * 2.4), mat_terrace)
		_add_visual_box("MerlonE_%d" % j, Vector3(1.3, 0.6, 1.2), Vector3(12.6, 2.5, float(j) * 2.4), mat_terrace)

	# North Shrine Terrace (Y = 1.5) + broad two-step stairway
	_add_solid_box("NorthTerrace", Vector3(9.0, 1.5, 6.0), Vector3(0.0, 0.75, -8.5), mat_terrace)
	_add_solid_box("NorthStep1", Vector3(4.6, 0.5, 1.1), Vector3(0.0, 0.25, -4.0), mat_terrace)
	_add_solid_box("NorthStep2", Vector3(4.6, 1.0, 1.1), Vector3(0.0, 0.50, -5.0), mat_terrace)

	# Seed-driven platforming archetype (all 3 guaranteed reachable!)
	var plat_mat: Material = mat_terrace if GameState.current_floor == 3 else mat_moss
	if layout_archetype == 0:
		# Archetype 0: Twin East/West Elevated Terraces
		_add_solid_box("WestPlatform", Vector3(4.6, 1.2, 5.2), Vector3(-7.8, 0.6, 0.0), plat_mat)
		_add_solid_box("WestStepStone", Vector3(1.8, 0.6, 2.0), Vector3(-4.4, 0.3, 0.0), mat_terrace)
		_add_solid_box("EastPlatform", Vector3(4.6, 1.2, 5.2), Vector3(7.8, 0.6, 0.0), plat_mat)
		_add_solid_box("EastStepStone", Vector3(1.8, 0.6, 2.0), Vector3(4.4, 0.3, 0.0), mat_terrace)
	elif layout_archetype == 1:
		# Archetype 1: Diagonal Staggered Bastions
		_add_solid_box("WestPlatform", Vector3(4.6, 1.2, 4.8), Vector3(-7.6, 0.6, 2.2), plat_mat)
		_add_solid_box("WestStepStone", Vector3(1.8, 0.6, 2.0), Vector3(-4.3, 0.3, 2.2), mat_terrace)
		_add_solid_box("EastPlatform", Vector3(4.6, 1.2, 4.8), Vector3(7.6, 0.6, -1.8), plat_mat)
		_add_solid_box("EastStepStone", Vector3(1.8, 0.6, 2.0), Vector3(4.3, 0.3, -1.8), mat_terrace)
	else:
		# Archetype 2: Raised Flanks + Central Dais
		_add_solid_box("WestPlatform", Vector3(4.4, 1.2, 4.8), Vector3(-7.8, 0.6, -1.2), plat_mat)
		_add_solid_box("WestStepStone", Vector3(1.8, 0.6, 2.0), Vector3(-4.5, 0.3, -1.2), mat_terrace)
		_add_solid_box("EastPlatform", Vector3(4.4, 1.2, 4.8), Vector3(7.8, 0.6, 1.4), plat_mat)
		_add_solid_box("EastStepStone", Vector3(1.8, 0.6, 2.0), Vector3(4.5, 0.3, 1.4), mat_terrace)


func _build_props_torches_and_traps() -> void:
	var fcfg: Dictionary = BalanceDB.get_floor_cfg(GameState.current_floor)

	# 4 Ruin Pillars framing central plaza
	var pillar_positions: Array[Vector3] = [
		Vector3(-4.8, 0.0, 5.4),
		Vector3(4.8, 0.0, 5.4),
		Vector3(-5.8, 0.0, -5.2),
		Vector3(5.8, 0.0, -5.2),
	]
	for idx in range(pillar_positions.size()):
		_place_pillar("Pillar_%d" % idx, pillar_positions[idx])

	# Seed-selected Breakable Voxel Crates!
	var crate_pool: Array[Vector3] = [
		Vector3(-9.4, 0.0, 7.6),
		Vector3(-8.2, 0.0, 8.2),
		Vector3(9.2, 0.0, 7.6),
		Vector3(8.2, 0.0, -8.8),
		Vector3(-8.2, 0.0, -8.8),
		Vector3(-2.6, 0.0, 5.8),
		Vector3(2.6, 0.0, 5.8),
	]
	_shuffle_vec3(crate_pool)
	var crate_cnt: int = mini(int(fcfg.get("crate_count", 4)), crate_pool.size())
	for idx in range(crate_cnt):
		var crate := BreakableCrate.new()
		crate.name = "Crate_%d" % idx
		crate.position = crate_pool[idx]
		crate.drop_heart_roll = _rng.randf()
		add_child(crate)

	# Seed-selected Rhythmic Floor Spike Traps!
	var spike_pool: Array[Vector3] = [
		Vector3(-2.6, 0.0, 1.8),
		Vector3(2.6, 0.0, 1.8),
		Vector3(-2.6, 0.0, -2.0),
		Vector3(2.6, 0.0, -2.0),
		Vector3(0.0, 0.0, 5.0),
	]
	_shuffle_vec3(spike_pool)
	var spike_cnt: int = mini(int(fcfg.get("spike_count", 2)), spike_pool.size())
	for idx in range(spike_cnt):
		var trap := SpikeTrap.new()
		trap.name = "SpikeTrap_%d" % idx
		trap.position = spike_pool[idx]
		trap.phase_offset = float(idx) * 1.15
		add_child(trap)

	# 6 Torch Braziers with 3-tier pixel flames
	var torch_positions: Array[Vector3] = [
		Vector3(-3.3, 1.5, -6.3),
		Vector3(3.3, 1.5, -6.3),
		Vector3(-6.4, 0.0, 4.4),
		Vector3(6.4, 0.0, 4.4),
		Vector3(-3.6, 0.0, 9.2),
		Vector3(3.6, 0.0, 9.2),
	]
	for idx in range(torch_positions.size()):
		_place_torch("Torch_%d" % idx, torch_positions[idx])

	_spawn_ambient_embers()


func _place_pillar(node_name: String, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = 1
	body.position = pos
	add_child(body)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.0, 3.0, 1.0)
	col.shape = shape
	col.position = Vector3(0.0, 1.5, 0.0)
	body.add_child(col)

	if ResourceLoader.exists(PILLAR_MODEL):
		var res: Resource = load(PILLAR_MODEL)
		if res is PackedScene:
			body.add_child((res as PackedScene).instantiate())
			return


func _place_torch(node_name: String, pos: Vector3) -> void:
	var root := StaticBody3D.new()
	root.name = node_name
	root.collision_layer = 1
	root.position = pos
	add_child(root)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.65, 1.3, 0.65)
	col.shape = shape
	col.position = Vector3(0.0, 0.65, 0.0)
	root.add_child(col)

	if ResourceLoader.exists(TORCH_MODEL):
		var res: Resource = load(TORCH_MODEL)
		if res is PackedScene:
			root.add_child((res as PackedScene).instantiate())

	# Upgraded 3-tier layered animated pixel flame (eliminates boxy single-cube flame!)
	var flame_root := Node3D.new()
	flame_root.position = Vector3(0.0, 1.34, 0.0)
	root.add_child(flame_root)

	var f_outer := _make_flame_layer(Vector3(0.32, 0.24, 0.32), Vector3(0.0, 0.08, 0.0), Color(1.0, 0.38, 0.08), 2.6)
	var f_mid := _make_flame_layer(Vector3(0.22, 0.30, 0.22), Vector3(0.0, 0.20, 0.0), Color(1.0, 0.72, 0.16), 3.2)
	var f_tip := _make_flame_layer(Vector3(0.12, 0.20, 0.12), Vector3(0.0, 0.36, 0.0), Color(1.0, 0.96, 0.65), 4.0)
	flame_root.add_child(f_outer)
	flame_root.add_child(f_mid)
	flame_root.add_child(f_tip)
	_torch_flames.append(flame_root)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.64, 0.24) if GameState.current_floor != 2 else Color(0.58, 1.0, 0.72)
	light.light_energy = 2.4
	light.omni_range = 8.8
	light.position = Vector3(0.0, 1.88, 0.0)
	root.add_child(light)
	_torch_lights.append(light)


func _make_flame_layer(sz: Vector3, pos: Vector3, col: Color, energy: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = energy
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	return mi


func _spawn_ambient_embers() -> void:
	var embers := CPUParticles3D.new()
	embers.name = "AmbientEmbers"
	embers.amount = 38
	embers.lifetime = 3.8
	embers.preprocess = 2.0
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	embers.emission_box_extents = Vector3(11.0, 1.5, 11.0)
	embers.direction = Vector3(0.15, 1.0, 0.0)
	embers.spread = 28.0
	embers.initial_velocity_min = 0.4
	embers.initial_velocity_max = 1.0
	embers.gravity = Vector3(0.0, 0.15, 0.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.09, 0.09, 0.09)
	var mat := StandardMaterial3D.new()
	var ecol := Color(1.0, 0.72, 0.26) if GameState.current_floor != 2 else Color(0.45, 1.0, 0.72)
	mat.albedo_color = ecol
	mat.emission_enabled = true
	mat.emission = ecol
	mat.emission_energy_multiplier = 2.6
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.material = mat
	embers.mesh = bm
	embers.position = Vector3(0.0, 1.8, 0.0)
	add_child(embers)


func _spawn_shrine() -> void:
	shrine = ShrineGoal.new()
	shrine.name = "AncientShrine"
	shrine.position = Vector3(0.0, 1.5, -9.4)
	add_child(shrine)


func _spawn_relics() -> void:
	# 3 Ember Relics per floor, positioned cleanly on the active layout's platforms & flanks!
	var west_z: float = 0.0 if layout_archetype == 0 else (2.2 if layout_archetype == 1 else -1.2)
	var east_z: float = 0.0 if layout_archetype == 0 else (-1.8 if layout_archetype == 1 else 1.4)
	var candidates: Array[Vector3] = [
		Vector3(0.0, 0.85, 3.6),        # Plaza entry sightline
		Vector3(-7.6, 2.05, west_z),    # West elevated platform
		Vector3(7.6, 2.05, east_z),     # East elevated platform
		Vector3(-7.4, 0.85, -7.2),      # NW courtyard flank
		Vector3(7.4, 0.85, -7.2),       # NE courtyard flank
	]
	# Always include plaza sightline or elevated platforms deterministically via seed
	var picked: Array[Vector3] = [candidates[0]]
	var rest: Array[Vector3] = [candidates[1], candidates[2], candidates[3], candidates[4]]
	_shuffle_vec3(rest)
	for k in range(GameState.relics_required - 1):
		picked.append(rest[k])

	for idx in range(picked.size()):
		var gem := RelicGem.new()
		gem.name = "EmberRelic_%d" % (idx + 1)
		gem.relic_id = idx
		gem.position = picked[idx]
		add_child(gem)


func _spawn_enemies_and_boss() -> void:
	var fcfg: Dictionary = BalanceDB.get_floor_cfg(GameState.current_floor)
	var slime_spots: Array[Vector3] = [
		Vector3(-6.4, 0.05, 5.2),
		Vector3(6.4, 0.05, 5.2),
		Vector3(0.0, 0.05, 0.2),
		Vector3(-6.0, 0.05, -7.0),
		Vector3(6.0, 0.05, -7.0),
	]
	_shuffle_vec3(slime_spots)
	var s_cnt: int = mini(int(fcfg.get("slime_count", 3)), slime_spots.size())
	for idx in range(s_cnt):
		var slime := EnemySlime.new()
		slime.name = "EmberSlime_%d" % (idx + 1)
		slime.position = slime_spots[idx]
		slime.patrol_offset = Vector3(2.4, 0.0, 0.0) if idx % 2 == 0 else Vector3(0.0, 0.0, 2.2)
		add_child(slime)

	var mage_spots: Array[Vector3] = [
		Vector3(0.0, 0.05, -2.6),
		Vector3(-8.4, 0.05, -5.8),
		Vector3(8.4, 0.05, -5.8),
		Vector3(0.0, 1.55, -7.4),
	]
	_shuffle_vec3(mage_spots)
	var m_cnt: int = mini(int(fcfg.get("mage_count", 1)), mage_spots.size())
	for idx in range(m_cnt):
		var mage := EnemyMage.new()
		mage.name = "CinderMage_%d" % (idx + 1)
		mage.position = mage_spots[idx]
		add_child(mage)

	if bool(fcfg.get("has_boss", false)):
		boss = BossWarden.new()
		boss.name = "BossWarden"
		boss.position = Vector3(0.0, 0.08, -1.2)
		add_child(boss)


func _spawn_player_and_camera() -> void:
	player = PlayerController.new()
	player.name = "HeroKnight"
	player.position = Vector3(0.0, 0.08, 8.4)
	add_child(player)

	camera_rig = CameraPixelRig.new()
	camera_rig.name = "CameraPixelRig"
	camera_rig.target = player
	add_child(camera_rig)
	camera_rig.snap_to_target()


func _process(delta: float) -> void:
	_flicker_time += delta * 8.2
	for i in range(_torch_lights.size()):
		var phase: float = _flicker_time + float(i) * 1.7
		var flick: float = 0.88 + 0.16 * sin(phase) + 0.08 * sin(phase * 2.7)
		_torch_lights[i].light_energy = 2.4 * flick
		if i < _torch_flames.size():
			_torch_flames[i].scale = Vector3(1.0, 0.86 + 0.26 * absf(sin(phase)), 1.0)
			_torch_flames[i].rotation.y = sin(phase * 0.7) * 0.25


func _shuffle_vec3(arr: Array[Vector3]) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: Vector3 = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _make_surface_mat(fallback_col: Color, tex_path: String, uv_scale: Vector3, tint: Color = Color.WHITE) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.92
	mat.metallic = 0.0
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	if ResourceLoader.exists(tex_path):
		var tex: Resource = load(tex_path)
		if tex is Texture2D:
			mat.albedo_texture = tex as Texture2D
			mat.albedo_color = tint
			mat.uv1_scale = uv_scale
			mat.uv1_triplanar = true
			mat.uv1_world_triplanar = true
			return mat
	mat.albedo_color = fallback_col * tint
	return mat


func _add_solid_box(node_name: String, sz: Vector3, pos: Vector3, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = 1
	body.position = pos
	add_child(body)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = sz
	col.shape = shape
	body.add_child(col)

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	body.add_child(mi)


func _add_visual_box(node_name: String, sz: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
