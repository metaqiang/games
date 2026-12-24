class_name KeepArena
extends Node3D

const PILLAR_MODEL := "res://assets/models/pillar_ruin.glb"
const TORCH_MODEL := "res://assets/models/torch_brazier.glb"

var _court: CourtArt
var _brick: StandardMaterial3D
var _wall: StandardMaterial3D

var weave: TimeWeave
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
	layout_archetype = 0 if GameState.tutorial else GameState.layout_for(GameState.current_floor)
	_rng.randi() # Preserve the established decoration and encounter roll order.
	_build_environment_and_sun()
	_court = CourtArt.new()
	_court.name = "Courtyard"
	_court.setup(GameState.current_floor)
	add_child(_court)
	_build_courtyard_geometry()
	if GameState.route_config().get("side_bridges", false):
		for wing: String in ["West", "East"]:
			var platform := get_node(wing + "Platform") as StaticBody3D
			var reach: float = 2.6 if layout_archetype == 0 else 2.4
			var start: float = platform.position.z - reach
			var end: float = -5.7
			var middle := Vector3(platform.position.x, 0.6, (start + end) * 0.5)
			_add_solid_box(wing + "Bridge", Vector3(1.7, 1.2, start - end), middle, _brick)
			_court.bridge(middle, start - end)
	_build_props_torches_and_traps()
	_court.finish()
	_spawn_shrine()
	weave = TimeWeave.new()
	if GameState.tutorial:
		_spawn_training_encounter()
	else:
		_spawn_relics(_roll_relic_positions())
		_spawn_enemies_and_boss()
	_spawn_player_and_camera()
	weave.name = "TimeWeave"
	weave.hero = player
	weave.camera = camera_rig
	weave.guard = boss
	add_child(weave)
	if GameState.tutorial:
		add_child(TrainingCourt.new())


func _build_environment_and_sun() -> void:
	var floor_idx: int = GameState.current_floor
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	var palette: int = floor_idx - 1
	env.background_color = Color("#081631")
	env.ambient_light_color = Color(["#94bef0", "#88ccbe", "#b0a0d6"][palette])
	env.ambient_light_energy = 0.60
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.06
	env.glow_enabled = true
	env.glow_strength = 0.88
	env.glow_intensity = 0.53
	env.glow_hdr_threshold = 1.12
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 22.0
	env.fog_depth_end = 47.0
	env.fog_density = 0.86
	env.fog_light_color = Color(["#102b5c", "#0c3f49", "#3a1e40"][palette])

	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.shadow_enabled = true
	sun.shadow_bias = 0.028
	sun.shadow_normal_bias = 0.75
	sun.directional_shadow_max_distance = 42.0
	sun.light_angular_distance = 1.1
	sun.rotation_degrees = Vector3(-53.0, -29.0, 0.0)
	sun.light_color = Color(["#c5ecff", "#d2ffde", "#ffcfab"][palette])
	sun.light_energy = 1.18
	var rim := DirectionalLight3D.new()
	rim.name = "EdgeLight"
	rim.rotation_degrees = Vector3(-19, 142, 0)
	rim.light_energy = 0.76
	rim.light_color = Color(["#65e3ff", "#6cfbd8", "#ff9556"][palette])
	add_child(rim)

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)
	add_child(sun)


func _build_courtyard_geometry() -> void:
	var layer: int = GameState.current_floor - 1
	_brick = _masonry(Color(CourtArt.WALL[layer]))
	_wall = _masonry(Color(CourtArt.WALL[layer]).lightened(0.065))

	# Main Plaza Floor: 24x24, top at Y = 0.0
	_add_solid_box("MainFloor", Vector3(24.0, 1.0, 24.0), Vector3(0.0, -0.5, 0.0), _brick)

	# Outer Perimeter Walls (low south curb keeps camera unobstructed!)
	_add_solid_box("WallNorth", Vector3(25.2, 2.4, 1.2), Vector3(0.0, 1.2, -12.6), _wall)
	_add_solid_box("WallWest", Vector3(1.2, 2.2, 25.2), Vector3(-12.6, 1.1, 0.0), _wall)
	_add_solid_box("WallEast", Vector3(1.2, 2.2, 25.2), Vector3(12.6, 1.1, 0.0), _wall)
	_add_solid_box("WallSouthCurb", Vector3(25.2, 0.55, 1.0), Vector3(0.0, 0.275, 12.5), _wall)

	for i in range(-5, 6):
		_add_visual_box("MerlonN_%d" % i, Vector3(1.2, 0.65, 1.3), Vector3(float(i) * 2.2, 2.7, -12.6), _brick)
	for j in range(-4, 5):
		_add_visual_box("MerlonW_%d" % j, Vector3(1.3, 0.6, 1.2), Vector3(-12.6, 2.5, float(j) * 2.4), _brick)
		_add_visual_box("MerlonE_%d" % j, Vector3(1.3, 0.6, 1.2), Vector3(12.6, 2.5, float(j) * 2.4), _brick)

	# North Shrine Terrace (Y = 1.5) + broad two-step stairway
	_add_solid_box("NorthTerrace", Vector3(9.0, 1.5, 6.0), Vector3(0.0, 0.75, -8.5), _brick)
	_add_solid_box("NorthStep1", Vector3(4.6, 0.5, 1.1), Vector3(0.0, 0.25, -4.0), _brick)
	_add_solid_box("NorthStep2", Vector3(4.6, 1.0, 1.1), Vector3(0.0, 0.50, -5.0), _brick)

	# Seed-driven platforming archetype (all 3 guaranteed reachable!)
	if layout_archetype == 0:
		# Archetype 0: Twin East/West Elevated Terraces
		_add_solid_box("WestPlatform", Vector3(4.6, 1.2, 5.2), Vector3(-7.8, 0.6, 0.0), _brick)
		_add_solid_box("WestStepStone", Vector3(1.8, 0.6, 2.0), Vector3(-4.4, 0.3, 0.0), _brick)
		_add_solid_box("EastPlatform", Vector3(4.6, 1.2, 5.2), Vector3(7.8, 0.6, 0.0), _brick)
		_add_solid_box("EastStepStone", Vector3(1.8, 0.6, 2.0), Vector3(4.4, 0.3, 0.0), _brick)
	elif layout_archetype == 1:
		# Archetype 1: Diagonal Staggered Bastions
		_add_solid_box("WestPlatform", Vector3(4.6, 1.2, 4.8), Vector3(-7.6, 0.6, 2.2), _brick)
		_add_solid_box("WestStepStone", Vector3(1.8, 0.6, 2.0), Vector3(-4.3, 0.3, 2.2), _brick)
		_add_solid_box("EastPlatform", Vector3(4.6, 1.2, 4.8), Vector3(7.6, 0.6, -1.8), _brick)
		_add_solid_box("EastStepStone", Vector3(1.8, 0.6, 2.0), Vector3(4.3, 0.3, -1.8), _brick)
	else:
		# Archetype 2: Raised Flanks + Central Dais
		_add_solid_box("WestPlatform", Vector3(4.4, 1.2, 4.8), Vector3(-7.8, 0.6, -1.2), _brick)
		_add_solid_box("WestStepStone", Vector3(1.8, 0.6, 2.0), Vector3(-4.5, 0.3, -1.2), _brick)
		_add_solid_box("EastPlatform", Vector3(4.4, 1.2, 4.8), Vector3(7.8, 0.6, 1.4), _brick)
		_add_solid_box("EastStepStone", Vector3(1.8, 0.6, 2.0), Vector3(4.5, 0.3, 1.4), _brick)


func _build_props_torches_and_traps() -> void:
	# 4 Ruin Pillars framing central plaza
	var pillar_positions: Array[Vector3] = [
		Vector3(-4.8, 0.0, 5.4),
		Vector3(4.8, 0.0, 5.4),
		Vector3(-5.8, 0.0, -5.2),
		Vector3(5.8, 0.0, -5.2),
	]
	for idx in range(pillar_positions.size()):
		_place_pillar("Pillar_%d" % idx, pillar_positions[idx])

	if not GameState.tutorial:
		_spawn_random_props()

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


func _spawn_random_props() -> void:
	var fcfg: Dictionary = BalanceDB.get_floor_cfg(GameState.current_floor)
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
		_court.contact(crate.position.x, crate.position.z, 2.1, 2.1)
		crate.drop_heart_roll = _rng.randf()
		add_child(crate)

	# Seed-selected Rhythmic Floor Spike Traps!
	var spike_pool: Array[Vector3] = [
		Vector3(-2.6, 0.0, 1.8),
		Vector3(2.6, 0.0, 1.8),
		Vector3(-2.6, 0.0, -2.0),
		Vector3(2.6, 0.0, -2.0),
		Vector3(0.0, 0.0, -1.3),
	]
	_shuffle_vec3(spike_pool)
	var spike_cnt: int = mini(int(fcfg["spike_count"]) + int(GameState.route_config().get("extra_traps", 0)), spike_pool.size())
	for idx in range(spike_cnt):
		var trap := SpikeTrap.new()
		trap.name = "SpikeTrap_%d" % idx
		trap.position = spike_pool[idx]
		trap.phase_offset = float(idx) * 1.15
		add_child(trap)


func _place_pillar(node_name: String, pos: Vector3) -> void:
	_court.column(pos)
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

	_court.contact(pos.x, pos.z, 1.8, 1.8, pos.y)
	CourtArt.aura(root, Vector3(0, 1.74, 0.17), Vector2(2.55, 2.55), Color(1.0, 0.51, 0.15, 0.36))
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
	light.light_color = Color("#ffab59")
	light.light_energy = 4.1
	light.omni_range = 5.5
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
	embers.amount = 62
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
	bm.size = Vector3(0.055, 0.055, 0.055)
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


func _spawn_training_encounter() -> void:
	# Locked relics come first, as in a seeded run. Keep the central lane
	# clear of optional hazards so every route can follow the same lesson.
	var terrace := Vector3(0.0, 2.35, -6.8)
	match GameState.current_floor:
		1:
			_spawn_relics([Vector3(0, 0.85, 0.6), Vector3(0, 0.85, 5.6), terrace])
			var crate := BreakableCrate.new()
			crate.name = "TrainingCrate"
			crate.position = Vector3(0, 0, 3)
			_court.contact(crate.position.x, crate.position.z, 2.1, 2.1)
			add_child(crate)
		2:
			_spawn_relics([Vector3(-2.8, 0.85, 0.5), Vector3(2.8, 0.85, 0.5), Vector3(0, 0.85, 4.75)])
			var trap := SpikeTrap.new()
			trap.name = "TrainingTrap"
			trap.position = Vector3(0, 0, 2.65)
			add_child(trap)
		3:
			_spawn_relics([Vector3(0, 0.85, -0.7), Vector3(0, 0.85, 5.5), terrace])
			var mage := EnemyMage.new()
			mage.name = "TrainingMage"
			mage.position = Vector3(0, 0.05, 2.2)
			add_child(mage)
			_spawn_boss(Vector3(0, 0, -1.7))
			# Its usual turn-to-face-player update is paused until the shield breaks.
			(boss.get_node("VisualRoot") as Node3D).rotation.y = PI
			boss.set_physics_process(false)
	if int(GameState.route_config().get("extra_traps", 0)) > 0:
		var extra := SpikeTrap.new()
		extra.name = "TrainingForgeTrap"
		extra.position = Vector3(7.8, 0, 6.0)
		add_child(extra)


func _roll_relic_positions() -> Array[Vector3]:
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
	return picked


func _spawn_relics(picked: Array[Vector3]) -> void:
	var cfg: Dictionary = BalanceDB.data["time_weave"] as Dictionary
	for idx in range(picked.size()):
		var gem := RelicGem.new()
		gem.name = "EmberRelic_%d" % (idx + 1)
		gem.relic_id = idx
		if idx < int(cfg.sealed_relics[GameState.current_floor - 1]):
			gem.time_locked = true
			weave.locks.append(gem)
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
		_spawn_boss(Vector3(0.0, 0.08, -1.2))


func _spawn_boss(at: Vector3) -> void:
	boss = BossWarden.new()
	boss.name = "BossWarden"
	boss.position = at
	add_child(boss)


func _spawn_player_and_camera() -> void:
	player = PlayerController.new()
	player.name = "HeroKnight"
	if GameState.tutorial and GameState.current_floor == 2:
		player.position = Vector3(-2.8, 0.08, 6.8)
	else:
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
		_torch_lights[i].light_energy = 4.1 * flick
		if i < _torch_flames.size():
			_torch_flames[i].scale = Vector3(1.0, 0.86 + 0.26 * absf(sin(phase)), 1.0)
			_torch_flames[i].rotation.y = sin(phase * 0.7) * 0.25


func _shuffle_vec3(arr: Array[Vector3]) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: Vector3 = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _masonry(tint: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.85
	mat.albedo_color = tint
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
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
	# Recess the backing below the slab tops. Collision keeps the original footprint.
	bm.size = sz - Vector3(0.0, 0.14, 0.0)
	mi.position.y = -0.07
	mi.mesh = bm
	mi.material_override = mat
	body.add_child(mi)
	_court.surface(node_name, pos, sz)


func _add_visual_box(node_name: String, sz: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
