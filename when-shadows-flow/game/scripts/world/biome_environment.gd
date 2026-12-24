class_name BiomeEnvironment
extends Node3D

## Builds and transitions the 10 distinct 3D floating-island diorama atmospheres:
## - Physically aligned directional Moonlight that rotates with puzzle view (Q/E) so real 3D shadows
##   match logical shadow sockets!
## - WorldEnvironment with ACES Filmic tonemapping, subtle Bloom, biome-tinted atmospheric fog.
## - Stylized moonlit ocean shader plane, flanking rocky headlands, drifting glowing motes,
##   aurora curtains on Aurora Reef & Frostglass, and 10 iconic 3D island monuments!

var world_env: WorldEnvironment
var env_res: Environment
var moon_light: DirectionalLight3D
var fill_light: DirectionalLight3D
var rim_light: DirectionalLight3D
var ocean_mesh: MeshInstance3D
var ocean_mat: ShaderMaterial
var backdrop_root: Node3D
var monument_root: Node3D
var motes_root: Node3D
var aurora_root: Node3D

var _current_island: int = -1
var _motes: Array[Dictionary] = []
var _spinner_nodes: Array[Node3D] = []
var _clock: float = 0.0


func _ready() -> void:
	_setup_environment()
	_setup_lights()
	_setup_ocean()

	backdrop_root = Node3D.new()
	backdrop_root.name = "BackdropRoot"
	add_child(backdrop_root)

	monument_root = Node3D.new()
	monument_root.name = "MonumentRoot"
	backdrop_root.add_child(monument_root)

	aurora_root = Node3D.new()
	aurora_root.name = "AuroraRoot"
	backdrop_root.add_child(aurora_root)

	motes_root = Node3D.new()
	motes_root.name = "MotesRoot"
	backdrop_root.add_child(motes_root)

	GameData.settings_changed.connect(_apply_graphics_settings)


func _setup_environment() -> void:
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	env_res = Environment.new()
	env_res.background_mode = Environment.BG_SKY
	var sky: Sky = Sky.new()
	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#080e24")
	sky_mat.sky_horizon_color = Color("#183c54")
	sky_mat.ground_bottom_color = Color("#070b1d")
	sky_mat.ground_horizon_color = Color("#133046")
	sky_mat.sun_angle_max = 18.0
	sky.sky_material = sky_mat
	env_res.sky = sky

	env_res.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env_res.ambient_light_color = Color("#6a8eb8")
	env_res.ambient_light_energy = 0.58

	env_res.tonemap_mode = Environment.TONE_MAPPER_ACES
	env_res.tonemap_exposure = 0.96
	env_res.glow_enabled = true
	env_res.glow_intensity = 0.42
	env_res.glow_strength = 0.68
	env_res.glow_bloom = 0.075
	env_res.glow_hdr_threshold = 1.12
	env_res.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	env_res.fog_enabled = true
	env_res.fog_light_color = Color("#163952")
	env_res.fog_density = 0.011
	env_res.fog_sky_affect = 0.35

	world_env.environment = env_res
	add_child(world_env)


func _setup_lights() -> void:
	# Primary Moonlight — rotates with puzzle view so 3D shadows align with shadow-socket direction!
	moon_light = DirectionalLight3D.new()
	moon_light.name = "MoonLight"
	moon_light.light_color = Color("#e8f4ff")
	moon_light.light_energy = 1.12
	moon_light.shadow_enabled = true
	moon_light.shadow_bias = 0.035
	moon_light.shadow_normal_bias = 1.25
	moon_light.shadow_blur = 1.65
	moon_light.directional_shadow_max_distance = 45.0
	add_child(moon_light)

	# Cool atmospheric fill from opposite side so cliff faces retain readable relief
	fill_light = DirectionalLight3D.new()
	fill_light.name = "FillLight"
	fill_light.light_color = Color("#6f9ad6")
	fill_light.light_energy = 0.42
	fill_light.shadow_enabled = false
	fill_light.rotation_degrees = Vector3(-34.0, 145.0, 0.0)
	add_child(fill_light)

	# Gentle warm rim accent
	rim_light = DirectionalLight3D.new()
	rim_light.name = "RimLight"
	rim_light.light_color = Color("#ffd59c")
	rim_light.light_energy = 0.28
	rim_light.shadow_enabled = false
	rim_light.rotation_degrees = Vector3(-22.0, -130.0, 0.0)
	add_child(rim_light)


func _setup_ocean() -> void:
	ocean_mesh = MeshInstance3D.new()
	ocean_mesh.name = "MoonlitOcean"
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(140.0, 140.0)
	plane.subdivide_width = 1
	plane.subdivide_depth = 1
	ocean_mesh.mesh = plane
	ocean_mesh.position = Vector3(0.0, -3.2, 0.0)

	var sh: Shader = load("res://shaders/ocean_backdrop.gdshader")
	ocean_mat = ShaderMaterial.new()
	ocean_mat.shader = sh
	ocean_mesh.material_override = ocean_mat
	add_child(ocean_mesh)


func update_moon_direction(turn_steps: float) -> void:
	# Shadow casts along d = (view + 2) % 4:
	# At view=0, shadow travels toward +Z, so light shines FROM (0, +Y, -Z) TOWARD (0, 0, +Z)!
	# In Godot DirectionalLight3D shines along its local -Z axis.
	var ang: float = -turn_steps * PI * 0.5
	var shadow_dir: Vector3 = Vector3(-sin(ang), 0.0, cos(ang)).normalized()
	var light_dir: Vector3 = (shadow_dir * 0.72 + Vector3(0.0, -1.0, 0.0)).normalized()
	var right_v: Vector3 = Vector3.UP.cross(-light_dir).normalized()
	if right_v.length_squared() < 0.001:
		right_v = Vector3.RIGHT
	var up_v: Vector3 = (-light_dir).cross(right_v).normalized()
	moon_light.global_basis = Basis(right_v, up_v, -light_dir)


func apply_island(island_idx: int) -> void:
	var idx: int = clampi(island_idx, 0, 9)
	if idx == _current_island:
		return
	_current_island = idx
	var isl: Dictionary = GameData.get_island(idx)
	var grotto: Array = isl.get("grotto", ["#091028", "#154459", "#36d7c0", "#8affd0", "#edbb6f"])
	var c_night: Color = Color(String(grotto[0]))
	var c_fog: Color = Color(String(grotto[1]))
	var c_lit: Color = Color(String(grotto[2]))
	var c_lamp: Color = Color(String(grotto[3]))
	var c_accent: Color = Color(String(grotto[4]))

	var sky_mat: ProceduralSkyMaterial = env_res.sky.sky_material as ProceduralSkyMaterial
	if sky_mat != null:
		sky_mat.sky_top_color = c_night.darkened(0.15)
		sky_mat.sky_horizon_color = c_fog.lightened(0.08)
		sky_mat.ground_bottom_color = c_night.darkened(0.25)
		sky_mat.ground_horizon_color = c_fog.darkened(0.15)

	env_res.fog_light_color = c_fog.lerp(c_lit, 0.22)
	env_res.ambient_light_color = c_fog.lerp(Color.WHITE, 0.48)
	moon_light.light_color = Color.WHITE.lerp(c_lamp, 0.28)
	fill_light.light_color = c_lit.lerp(Color.WHITE, 0.35)
	rim_light.light_color = c_accent.lerp(Color.WHITE, 0.25)

	ocean_mat.set_shader_parameter("deep_color", c_night)
	ocean_mat.set_shader_parameter("fog_color", c_fog)
	ocean_mat.set_shader_parameter("glint_color", c_lit)
	ocean_mat.set_shader_parameter("accent_color", c_lamp)

	_rebuild_scenery(idx, c_night, c_fog, c_lit, c_lamp, c_accent)
	_apply_graphics_settings()


func _apply_graphics_settings() -> void:
	var amb: bool = bool(GameData.prefs["ambient"])
	var hi: bool = bool(GameData.prefs["graphics_high"])
	var red: bool = bool(GameData.prefs["reduced"])
	backdrop_root.visible = amb
	ocean_mat.set_shader_parameter("anim_on", 0.0 if red else 1.0)
	env_res.glow_enabled = hi
	moon_light.shadow_blur = 1.65 if hi else 0.7


func _clear_children(node: Node) -> void:
	for ch in node.get_children():
		ch.queue_free()


func _make_mat(col: Color, rough: float = 0.65, metal: float = 0.0, emit: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = rough
	mat.metallic = metal
	if emit_e > 0.0:
		mat.emission_enabled = true
		mat.emission = emit
		mat.emission_energy_multiplier = emit_e
	return mat


func _add_mesh(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _rebuild_scenery(island_idx: int, c_night: Color, c_fog: Color, c_lit: Color, c_lamp: Color, c_accent: Color) -> void:
	_clear_children(monument_root)
	_clear_children(aurora_root)
	_clear_children(motes_root)
	_motes.clear()
	_spinner_nodes.clear()

	var m_cliff: StandardMaterial3D = _make_mat(c_fog.lerp(c_night, 0.45), 0.82)
	var m_top: StandardMaterial3D = _make_mat(c_fog.lerp(c_lit, 0.38), 0.65)
	var m_glow: StandardMaterial3D = _make_mat(c_lamp, 0.15, 0.0, c_lamp, 1.8)
	var m_acc: StandardMaterial3D = _make_mat(c_accent, 0.25, 0.35, c_accent, 1.1)

	# Surrounding floating scenic sea-stacks & distant islets (framed cleanly in 16:9 corners!)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 9001 + island_idx * 777
	for k in range(14):
		var ang: float = float(k) * TAU / 14.0 + rng.randf_range(-0.14, 0.14)
		var dist: float = rng.randf_range(12.2, 21.5)
		var rad: float = rng.randf_range(1.0, 2.3)
		var ht: float = rng.randf_range(1.8, 3.8)
		var cyl: CylinderMesh = CylinderMesh.new()
		cyl.top_radius = rad * 0.84
		cyl.bottom_radius = rad * 0.38
		cyl.height = ht
		cyl.radial_segments = 7
		var pos: Vector3 = Vector3(cos(ang) * dist, -3.5 + ht * 0.36, sin(ang) * dist)
		_add_mesh(monument_root, cyl, pos, m_cliff, Vector3(0, rng.randf_range(0, 360), 0))

		var cap: CylinderMesh = CylinderMesh.new()
		cap.top_radius = rad * 0.88
		cap.bottom_radius = rad * 0.86
		cap.height = 0.22
		cap.radial_segments = 7
		_add_mesh(monument_root, cap, pos + Vector3(0, ht * 0.5, 0), m_top)

		if k % 3 == 0:
			var sp: PrismMesh = PrismMesh.new()
			sp.size = Vector3(0.42, rng.randf_range(0.8, 1.45), 0.42)
			_add_mesh(monument_root, sp, pos + Vector3(0, ht * 0.5 + 0.45, 0), m_glow if k % 2 == 0 else m_acc)

	# Iconic Hero Landmark framed completely inside upper-left scenic third (zero top-edge clipping!)
	var landmark_anchor: Node3D = Node3D.new()
	landmark_anchor.position = Vector3(-7.4, -2.65, -5.8)
	landmark_anchor.scale = Vector3(0.56, 0.56, 0.56)
	monument_root.add_child(landmark_anchor)

	var base_cyl: CylinderMesh = CylinderMesh.new()
	base_cyl.top_radius = 2.8
	base_cyl.bottom_radius = 1.5
	base_cyl.height = 3.2
	base_cyl.radial_segments = 8
	_add_mesh(landmark_anchor, base_cyl, Vector3(0, -1.6, 0), m_cliff)
	var base_cap: CylinderMesh = CylinderMesh.new()
	base_cap.top_radius = 2.9
	base_cap.bottom_radius = 2.85
	base_cap.height = 0.24
	base_cap.radial_segments = 8
	_add_mesh(landmark_anchor, base_cap, Vector3(0, 0.05, 0), m_top)

	_build_island_monument(island_idx, landmark_anchor, m_cliff, m_top, m_glow, m_acc)

	# Second smaller companion sanctuary islet in upper-right scenic third
	var comp_anchor: Node3D = Node3D.new()
	comp_anchor.position = Vector3(8.0, -2.55, -5.4)
	monument_root.add_child(comp_anchor)
	var c_cyl: CylinderMesh = CylinderMesh.new()
	c_cyl.top_radius = 1.9
	c_cyl.bottom_radius = 1.0
	c_cyl.height = 2.8
	c_cyl.radial_segments = 7
	_add_mesh(comp_anchor, c_cyl, Vector3(0, -1.4, 0), m_cliff)
	var c_cap: CylinderMesh = CylinderMesh.new()
	c_cap.top_radius = 1.98
	c_cap.bottom_radius = 1.94
	c_cap.height = 0.22
	c_cap.radial_segments = 7
	_add_mesh(comp_anchor, c_cap, Vector3(0, 0.05, 0), m_top)
	# Twin glowing crystals / lantern shrine on companion islet
	for s_off in [Vector3(-0.5, 0.9, 0.2), Vector3(0.45, 0.65, -0.3)]:
		var cr: CylinderMesh = CylinderMesh.new()
		cr.top_radius = 0.05
		cr.bottom_radius = 0.34
		cr.height = s_off.y * 2.0
		cr.radial_segments = 6
		_add_mesh(comp_anchor, cr, s_off, m_glow if s_off.x < 0.0 else m_acc)

	# Aurora curtains on Aurora Reef (6) and Frostglass (9)
	if island_idx == 6 or island_idx == 9:
		for a_i in range(3):
			var ribbon: PlaneMesh = PlaneMesh.new()
			ribbon.size = Vector2(36.0, 9.5)
			var r_mat: StandardMaterial3D = StandardMaterial3D.new()
			r_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			r_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			r_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			var col_a: Color = c_lamp if a_i % 2 == 0 else c_accent
			r_mat.albedo_color = Color(col_a.r, col_a.g, col_a.b, 0.16)
			var ang_a: float = -0.6 + float(a_i) * 0.55
			var mi: MeshInstance3D = _add_mesh(aurora_root, ribbon, Vector3(sin(ang_a) * 24.0, 10.0 + float(a_i) * 1.4, -26.0), r_mat, Vector3(78.0, float(a_i - 1) * 22.0, 0.0))
			_spinner_nodes.append(mi)

	# Floating atmospheric lantern/crystal motes around the arena perimeter
	var mote_mesh: SphereMesh = SphereMesh.new()
	mote_mesh.radius = 0.085
	mote_mesh.height = 0.17
	mote_mesh.radial_segments = 8
	mote_mesh.rings = 4
	for m_i in range(28):
		var a: float = rng.randf_range(0.0, TAU)
		var r: float = rng.randf_range(6.8, 17.5)
		var y: float = rng.randf_range(-0.6, 5.8)
		var mi: MeshInstance3D = _add_mesh(motes_root, mote_mesh, Vector3(cos(a) * r, y, sin(a) * r), m_glow if m_i % 3 != 0 else m_acc)
		_motes.append({
			"node": mi,
			"base": mi.position,
			"phase": rng.randf_range(0.0, TAU),
			"speed": rng.randf_range(0.55, 1.25),
			"amp": rng.randf_range(0.28, 0.72)
		})


func _build_island_monument(id: int, root: Node3D, m_dark: Material, m_top: Material, m_glow: Material, m_acc: Material) -> void:
	match id:
		0: # 晴潮岛: Sunwake Lighthouse
			var tower: CylinderMesh = CylinderMesh.new()
			tower.top_radius = 0.72
			tower.bottom_radius = 1.15
			tower.height = 4.6
			_add_mesh(root, tower, Vector3(0, 2.3, 0), m_top)
			var lamp: CylinderMesh = CylinderMesh.new()
			lamp.top_radius = 0.58
			lamp.bottom_radius = 0.58
			lamp.height = 1.1
			_add_mesh(root, lamp, Vector3(0, 5.1, 0), m_glow)
			var roof: CylinderMesh = CylinderMesh.new()
			roof.top_radius = 0.05
			roof.bottom_radius = 0.95
			roof.height = 1.2
			_add_mesh(root, roof, Vector3(0, 6.2, 0), m_dark)
		1: # 暮照岭: Duskfell Stepped Obelisks + Sun Orb
			for pair in [[Vector3(-1.2, 1.5, 0.2), 3.0], [Vector3(0.0, 2.5, -0.3), 5.0], [Vector3(1.3, 1.2, 0.3), 2.4]]:
				var bx: BoxMesh = BoxMesh.new()
				bx.size = Vector3(0.9, float(pair[1]), 0.9)
				_add_mesh(root, bx, pair[0], m_dark)
			var sun: SphereMesh = SphereMesh.new()
			sun.radius = 0.85
			sun.height = 1.7
			_add_mesh(root, sun, Vector3(0.0, 6.1, -0.3), m_glow)
		2: # 星洄湾: Eddy Bay Twin Portal Arch
			var tor: TorusMesh = TorusMesh.new()
			tor.inner_radius = 1.55
			tor.outer_radius = 2.05
			_add_mesh(root, tor, Vector3(0, 2.8, 0), m_acc, Vector3(90.0, 25.0, 0.0))
			var orb: SphereMesh = SphereMesh.new()
			orb.radius = 0.52
			orb.height = 1.04
			_add_mesh(root, orb, Vector3(0, 2.8, 0), m_glow)
		3: # 金叶庭: Gilded Grove Pagoda
			for tier in range(3):
				var w: float = 2.5 - float(tier) * 0.55
				var body: BoxMesh = BoxMesh.new()
				body.size = Vector3(w * 0.72, 1.25, w * 0.72)
				_add_mesh(root, body, Vector3(0, 0.7 + float(tier) * 1.55, 0), m_dark)
				var eave: BoxMesh = BoxMesh.new()
				eave.size = Vector3(w, 0.22, w)
				_add_mesh(root, eave, Vector3(0, 1.45 + float(tier) * 1.55, 0), m_acc)
			var finial: SphereMesh = SphereMesh.new()
			finial.radius = 0.38
			finial.height = 0.76
			_add_mesh(root, finial, Vector3(0, 5.5, 0), m_glow)
		4: # 流云港: Cloudhaven Spinning Windmill
			var mill: CylinderMesh = CylinderMesh.new()
			mill.top_radius = 0.7
			mill.bottom_radius = 1.15
			mill.height = 4.8
			_add_mesh(root, mill, Vector3(0, 2.4, 0), m_top)
			var hub: Node3D = Node3D.new()
			hub.position = Vector3(0.0, 4.1, 0.95)
			root.add_child(hub)
			for b_i in range(4):
				var blade: BoxMesh = BoxMesh.new()
				blade.size = Vector3(0.32, 2.2, 0.08)
				var rot_z: float = float(b_i) * 90.0
				var pivot_b: Node3D = Node3D.new()
				pivot_b.rotation_degrees = Vector3(0, 0, rot_z)
				hub.add_child(pivot_b)
				_add_mesh(pivot_b, blade, Vector3(0, 1.15, 0), m_acc)
			_spinner_nodes.append(hub)
		5: # 镜花洲: Mirrorbloom Blossom Tree
			var trunk: CylinderMesh = CylinderMesh.new()
			trunk.top_radius = 0.32
			trunk.bottom_radius = 0.55
			trunk.height = 3.2
			_add_mesh(root, trunk, Vector3(0, 1.6, 0), m_dark)
			for p in [Vector3(0, 3.8, 0), Vector3(-1.3, 3.2, 0.4), Vector3(1.2, 3.3, -0.3), Vector3(0.2, 4.4, -0.5)]:
				var crown: SphereMesh = SphereMesh.new()
				crown.radius = 1.05
				crown.height = 1.5
				_add_mesh(root, crown, p, m_glow)
		6: # 极光礁: Aurora Crystal Spires
			for cfg in [[Vector3(-1.2, 1.6, 0.4), 3.2, 0.7], [Vector3(0.1, 2.8, -0.2), 5.6, 1.0], [Vector3(1.4, 1.9, 0.2), 3.8, 0.8]]:
				var prism: CylinderMesh = CylinderMesh.new()
				prism.top_radius = 0.04
				prism.bottom_radius = float(cfg[2])
				prism.height = float(cfg[1])
				prism.radial_segments = 6
				_add_mesh(root, prism, cfg[0], m_glow if float(cfg[1]) > 4.0 else m_acc)
		7: # 星落海: Starfall Celestial Orrery
			var ped: CylinderMesh = CylinderMesh.new()
			ped.top_radius = 0.5
			ped.bottom_radius = 1.1
			ped.height = 2.1
			_add_mesh(root, ped, Vector3(0, 1.05, 0), m_dark)
			var orrery: Node3D = Node3D.new()
			orrery.position = Vector3(0, 3.8, 0)
			root.add_child(orrery)
			var core: SphereMesh = SphereMesh.new()
			core.radius = 0.75
			core.height = 1.5
			_add_mesh(orrery, core, Vector3.ZERO, m_glow)
			for r_i in range(2):
				var ring: TorusMesh = TorusMesh.new()
				ring.inner_radius = 1.45 + float(r_i) * 0.45
				ring.outer_radius = 1.62 + float(r_i) * 0.45
				_add_mesh(orrery, ring, Vector3.ZERO, m_acc, Vector3(32.0 if r_i == 0 else -48.0, float(r_i) * 55.0, 22.0))
			_spinner_nodes.append(orrery)
		8: # 烬石岛: Ember Crag Volcano Spire
			var cone: CylinderMesh = CylinderMesh.new()
			cone.top_radius = 0.65
			cone.bottom_radius = 2.35
			cone.height = 4.6
			cone.radial_segments = 7
			_add_mesh(root, cone, Vector3(0, 2.3, 0), m_dark)
			var lava: SphereMesh = SphereMesh.new()
			lava.radius = 0.72
			lava.height = 1.2
			_add_mesh(root, lava, Vector3(0, 4.75, 0), m_glow)
		9: # 霜镜岛: Frostglass Ice Vault
			for side in [-1.0, 1.0]:
				var pillar: BoxMesh = BoxMesh.new()
				pillar.size = Vector3(0.62, 3.6, 0.75)
				_add_mesh(root, pillar, Vector3(side * 1.45, 1.8, 0), m_top)
				var arch: BoxMesh = BoxMesh.new()
				arch.size = Vector3(0.55, 2.2, 0.70)
				_add_mesh(root, arch, Vector3(side * 0.72, 4.15, 0), m_top, Vector3(0, 0, side * 38.0))
			var star_c: PrismMesh = PrismMesh.new()
			star_c.size = Vector3(0.9, 1.4, 0.9)
			var star_node: MeshInstance3D = _add_mesh(root, star_c, Vector3(0, 2.6, 0), m_glow)
			_spinner_nodes.append(star_node)


func _process(delta: float) -> void:
	if bool(GameData.prefs["reduced"]):
		return
	_clock += delta
	for m in _motes:
		var node: Node3D = m["node"]
		if is_instance_valid(node):
			var base: Vector3 = m["base"]
			var ph: float = float(m["phase"])
			var sp: float = float(m["speed"])
			var amp: float = float(m["amp"])
			node.position = base + Vector3(sin(_clock * sp * 0.7 + ph) * amp * 0.4, sin(_clock * sp + ph) * amp, cos(_clock * sp * 0.6 + ph) * amp * 0.4)
	for sp_node in _spinner_nodes:
		if is_instance_valid(sp_node):
			if _current_island == 4:
				sp_node.rotate_z(delta * 0.75)
			elif _current_island == 7:
				sp_node.rotate_y(delta * 0.55)
				sp_node.rotate_x(delta * 0.25)
			elif _current_island == 9:
				sp_node.rotate_y(delta * 0.85)
			else:
				sp_node.position.y += sin(_clock * 0.9) * delta * 0.12
