extends Node
## Real-time 3D Pixel-Art Stage for Closing Bell.
## Renders four live 3D voxel worlds (Title Diorama, Trade Tabletop, Reward Vault,
## Ending Skyline) into an exact 1/3-scale SubViewport (480x270 at 1440x810)
## with MSAA disabled, NEAREST upscaling, and a 4x4 Bayer-dither post shader.

const DITHER_SHADER := preload("res://shaders/pixel_dither.gdshader")
const RAVEN_SCENE := preload("res://models/voxel_raven.glb")
const BELL_SCENE := preload("res://models/voxel_bell.glb")
const PROPS_SCENE := preload("res://models/voxel_props.glb")
const Stage := preload("res://exchange.gd")
const Epiphany := preload("res://epiphany.gd")

const PIXEL_SCALE := 2.0
const TRADE_TILT_DEG := 58.0
const TRADE_SIN := 0.8480481  # sin(58 deg)
const TRADE_COS := 0.5299193  # cos(58 deg)
const MAX_LANES := 8
const COIN_COUNT := 16

var _vp: SubViewport
var _backdrop: Sprite2D
var _shader_mat: ShaderMaterial
var _env: Environment
var _props_src: Node3D

# Four live 3D worlds
var _title_root: Node3D
var _trade_root: Node3D
var _reward_root: Node3D
var _end_root: Node3D

var _title_cam: Camera3D
var _trade_cam: Camera3D
var _reward_cam: Camera3D
var _end_cam: Camera3D

# Title animated rigs
var _title_raven: Dictionary = {}
var _title_bell: Dictionary = {}
var _title_ring_fx: Node3D
var _title_motes: Array[Node3D] = []
var _title_moon: Node3D
var _title_eclipse_disc: Node3D
var _title_eclipse_halo: Node3D
var _title_stars: Array[Node3D] = []
var _title_star_mats: Array[StandardMaterial3D] = []

# Trade tabletop live rigs
var _trade_bell: Dictionary = {}
var _trade_bell_ring_a: Node3D
var _trade_bell_ring_b: Node3D
var _trade_bell_glow: Node3D
var _trade_lamp_light: OmniLight3D
var _trade_board_fill: OmniLight3D
var _trade_boss_light: OmniLight3D
var _trade_watcher: Dictionary = {}
var _trade_coin_stacks: Array[Node3D] = []
var _trade_coin_base_y: PackedFloat32Array = PackedFloat32Array()
var _trade_flying_coins: Array[Node3D] = []
var _trade_stop_rail: MeshInstance3D
var _trade_zero_wire: MeshInstance3D
var _trade_zero_pin_l: MeshInstance3D
var _trade_zero_pin_r: MeshInstance3D
var _mat_zero_wire: StandardMaterial3D
var _trade_aim_glow: MeshInstance3D
var _trade_lanes: Array[Dictionary] = []

# Reward vault rigs
var _reward_motes: Array[Node3D] = []
var _reward_lanterns: Array[OmniLight3D] = []

# Ending skyline rigs
var _end_raven: Dictionary = {}
var _end_bell: Dictionary = {}
var _end_sun: Node3D
var _end_moon: Node3D
var _end_key: DirectionalLight3D
var _end_rain: Array[Node3D] = []
var _end_confetti: Array[Node3D] = []
var _end_stars: Array[Node3D] = []
var _end_star_mats: Array[StandardMaterial3D] = []

# Shared procedural materials
var _mat_mahogany: StandardMaterial3D
var _mat_mahogany_dark: StandardMaterial3D
var _mat_brass: StandardMaterial3D
var _mat_brass_bright: StandardMaterial3D
var _mat_obsidian: StandardMaterial3D
var _mat_felt: StandardMaterial3D
var _mat_pit: StandardMaterial3D
var _mat_stop_laser: StandardMaterial3D
var _mat_aim_pad: StandardMaterial3D
var _mat_gold_ring: StandardMaterial3D
var _mat_ring_a: StandardMaterial3D
var _mat_ring_b: StandardMaterial3D

var _last_vp_size := Vector2i.ZERO
var _active_mode := ""
var _ready_built := false


func _ready() -> void:
	name = "PixelStage"
	_init_materials()

	_vp = SubViewport.new()
	_vp.name = "Pixel3DViewport"
	_vp.own_world_3d = true
	_vp.gui_disable_input = true
	_vp.msaa_3d = Viewport.MSAA_DISABLED
	_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_vp.use_taa = false
	_vp.scaling_3d_scale = 1.0
	_vp.size = Vector2i(720, 405)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)

	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color("0b0714")
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color("463768")
	_env.ambient_light_energy = 0.58
	_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = _env
	_vp.add_child(we)

	_props_src = PROPS_SCENE.instantiate() as Node3D

	_build_title_world()
	_build_trade_world()
	_build_reward_world()
	_build_end_world()

	if is_instance_valid(_props_src):
		_props_src.free()
		_props_src = null

	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = DITHER_SHADER
	_shader_mat.set_shader_parameter("tex_size", Vector2(720, 405))

	_backdrop = Sprite2D.new()
	_backdrop.name = "Pixel3DBackdrop"
	_backdrop.centered = false
	_backdrop.show_behind_parent = true
	_backdrop.z_index = -1
	_backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_backdrop.texture = _vp.get_texture()
	_backdrop.material = _shader_mat
	get_parent().add_child.call_deferred(_backdrop)

	_ready_built = true


func _exit_tree() -> void:
	if is_instance_valid(_backdrop):
		_backdrop.queue_free()


func _init_materials() -> void:
	_mat_mahogany = _flat_mat("4f1e1c", 0.05, 0.72)
	_mat_mahogany_dark = _flat_mat("2b0f13", 0.04, 0.78)
	_mat_brass = _flat_mat("c98128", 0.52, 0.34)
	_mat_brass_bright = _flat_mat("ffd466", 0.45, 0.26, "ffbe3d", 0.18)
	_mat_obsidian = _flat_mat("120d1d", 0.04, 0.76)
	_mat_felt = _flat_mat("140f24", 0.0, 0.96)
	_mat_felt.metallic_specular = 0.05
	_mat_pit = _flat_mat("0a0714", 0.0, 0.98)
	_mat_pit.metallic_specular = 0.04
	_mat_stop_laser = _flat_mat("ff4b5c", 0.0, 0.25, "ff384b", 1.9)
	_mat_zero_wire = _flat_mat("d49a4c", 0.45, 0.30, "ffb838", 0.35)
	_mat_aim_pad = _flat_mat("ffd066", 0.0, 0.5, "ffb833", 0.75)
	_mat_aim_pad.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_aim_pad.albedo_color = Color("ffd06636")
	_mat_gold_ring = _flat_mat("ffe28a", 0.0, 0.2, "ffbe3b", 1.8)
	_mat_gold_ring.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_ring_a = _mat_gold_ring.duplicate() as StandardMaterial3D
	_mat_ring_b = _mat_gold_ring.duplicate() as StandardMaterial3D


static func _flat_mat(hex_c: String, metal := 0.05, rough := 0.55, emit_hex := "", emit_e := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(hex_c)
	m.metallic = metal
	m.roughness = rough
	if emit_hex != "" and emit_e > 0.0:
		m.emission_enabled = true
		m.emission = Color(emit_hex)
		m.emission_energy_multiplier = emit_e
	return m


func _box_node(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _voxel_disc(parent: Node3D, diameter: float, depth: float, pos: Vector3, mat: Material) -> Node3D:
	var disc := Node3D.new()
	disc.position = pos
	parent.add_child(disc)
	_box_node(disc, Vector3(diameter * 0.78, diameter * 0.78, depth), Vector3.ZERO, mat, false)
	_box_node(disc, Vector3(diameter, diameter * 0.52, depth * 0.95), Vector3.ZERO, mat, false)
	_box_node(disc, Vector3(diameter * 0.52, diameter, depth * 0.95), Vector3.ZERO, mat, false)
	return disc


func _voxel_star(parent: Node3D, span: float, pos: Vector3, mat: Material) -> Node3D:
	var star := Node3D.new()
	star.position = pos
	parent.add_child(star)
	var arm := span * 0.30
	_box_node(star, Vector3(span, arm, arm), Vector3.ZERO, mat, false)
	_box_node(star, Vector3(arm, span, arm), Vector3.ZERO, mat, false)
	_box_node(star, Vector3(arm * 1.35, arm * 1.35, arm * 1.2), Vector3.ZERO, mat, false)
	return star


func title_project(d: Node2D, world_pos: Vector3) -> Vector2:
	if not _ready_built or _title_cam == null or _vp == null or _vp.size.x <= 0 or _vp.size.y <= 0:
		return Vector2(900.0, 240.0)
	var bounds: Rect2 = d._bounds()
	var vp_pt: Vector2 = _title_cam.unproject_position(world_pos)
	return bounds.position + vp_pt * (bounds.size / Vector2(_vp.size))


func title_moon_screen(d: Node2D) -> Vector2:
	if _title_moon == null:
		return Vector2(890.0, 235.0)
	return title_project(d, _title_moon.position)


func title_monocle_screen(d: Node2D) -> Vector2:
	return title_project(d, Vector3(1.68, 1.54, 0.25))


func title_bell_screen(d: Node2D) -> Vector2:
	if _title_bell.is_empty():
		return Vector2(960.0, 520.0)
	var root_node: Node3D = _title_bell.root
	return title_project(d, root_node.position + Vector3(0.0, 0.68, 0.0))


func _hollow_ring(parent: Node3D, span: float, bar_w: float, pos: Vector3, mat: Material) -> Node3D:
	var ring := Node3D.new()
	ring.position = pos
	parent.add_child(ring)
	var half := span * 0.5
	_box_node(ring, Vector3(span, 0.035, bar_w), Vector3(0, 0, -half), mat, false)
	_box_node(ring, Vector3(span, 0.035, bar_w), Vector3(0, 0, half), mat, false)
	_box_node(ring, Vector3(bar_w, 0.035, span - bar_w * 2.0), Vector3(-half, 0, 0), mat, false)
	_box_node(ring, Vector3(bar_w, 0.035, span - bar_w * 2.0), Vector3(half, 0, 0), mat, false)
	return ring


func _clone_prop(prop_name: String, parent: Node3D, pos := Vector3.ZERO, rot_deg := Vector3.ZERO, sc := Vector3.ONE) -> Node3D:
	if _props_src == null:
		return Node3D.new()
	var found := _props_src.find_child(prop_name, true, false)
	if found == null:
		return Node3D.new()
	var copy := found.duplicate() as Node3D
	copy.position = pos
	copy.rotation_degrees = rot_deg
	copy.scale = sc
	parent.add_child(copy)
	return copy


func _spawn_raven(parent: Node3D, pos: Vector3, rot_deg := Vector3.ZERO, sc := 1.0) -> Dictionary:
	var inst := RAVEN_SCENE.instantiate() as Node3D
	inst.position = pos
	inst.rotation_degrees = rot_deg
	inst.scale = Vector3.ONE * sc
	parent.add_child(inst)
	var torso := inst.find_child("Torso", true, false) as Node3D
	var head := inst.find_child("Head", true, false) as Node3D
	var jaw := inst.find_child("Jaw", true, false) as Node3D
	var hat := inst.find_child("Hat", true, false) as Node3D
	var arm := inst.find_child("WingArm", true, false) as Node3D
	return {
		"root": inst,
		"torso": torso,
		"head": head,
		"jaw": jaw,
		"hat": hat,
		"arm": arm,
		"torso_y": torso.position.y if torso else 0.0,
		"hat_rot": hat.rotation if hat else Vector3.ZERO,
	}


func _spawn_bell(parent: Node3D, pos: Vector3, sc := 1.0) -> Dictionary:
	var inst := BELL_SCENE.instantiate() as Node3D
	inst.position = pos
	inst.scale = Vector3.ONE * sc
	parent.add_child(inst)
	var dome := inst.find_child("Dome", true, false) as Node3D
	var plunger := inst.find_child("Plunger", true, false) as Node3D
	return {
		"root": inst,
		"dome": dome,
		"plunger": plunger,
		"plunger_y": plunger.position.y if plunger else 0.96,
	}


## Exact screen-to-table mapping for the orthographic Trade Tabletop camera!
static func desk_pos(sx: float, sy: float, height := 0.0) -> Vector3:
	var cx := (sx - 720.0) / 90.0
	var cy := (405.0 - sy) / 90.0
	return Vector3(cx, height, -cy / TRADE_SIN)


# ============================================================================
# WORLD 1: TITLE DIORAMA (Live 3D Voxel Raven + Bell + Moonlit Skyline)
# ============================================================================
func _build_title_world() -> void:
	_title_root = Node3D.new()
	_title_root.name = "TitleWorld"
	_vp.add_child(_title_root)

	_title_cam = Camera3D.new()
	_title_cam.fov = 35.0
	_title_cam.position = Vector3(-0.42, 1.92, 5.85)
	_title_root.add_child(_title_cam)
	_title_cam.look_at(Vector3(0.10, 1.32, -0.35), Vector3.UP)

	# Dark velvet architectural wall on the left (keeps left 43% dramatic & quiet for menu!)
	_box_node(_title_root, Vector3(7.0, 8.0, 0.4), Vector3(-3.3, 2.5, -3.1), _mat_obsidian, false)
	_box_node(_title_root, Vector3(0.55, 8.0, 0.7), Vector3(-0.1, 2.5, -2.95), _mat_mahogany_dark, false)
	_box_node(_title_root, Vector3(0.14, 8.0, 0.78), Vector3(0.15, 2.5, -2.90), _mat_brass, false)
	# Right wall framing the Art-Deco window
	_box_node(_title_root, Vector3(2.8, 8.0, 0.4), Vector3(5.3, 2.5, -3.1), _mat_obsidian, false)
	# Window mullions (stepped Art-Deco brass & obsidian arch frame)
	for mx in [0.95, 2.15, 3.35]:
		_box_node(_title_root, Vector3(0.09, 5.2, 0.14), Vector3(mx, 2.9, -2.95), _mat_obsidian, false)
	for my in [1.75, 3.05, 4.15]:
		_box_node(_title_root, Vector3(3.8, 0.09, 0.14), Vector3(2.05, my, -2.95), _mat_obsidian, false)
	# Stepped arch header
	_box_node(_title_root, Vector3(4.2, 0.25, 0.22), Vector3(2.05, 4.55, -2.92), _mat_brass, false)

	# Giant Glowing Golden Voxel Harvest Moon positioned behind the Raven's beak & head
	# so his dark sculpted profile cuts a razor-sharp silhouette against warm moonlight!
	var moon_mat := _flat_mat("ffeb9e", 0.0, 0.2, "ffc54d", 2.0)
	_title_moon = _voxel_disc(_title_root, 2.65, 0.22, Vector3(0.92, 2.72, -7.4), moon_mat)
	# Silent Witness-style Eclipse shadow & outer golden halo (revealed only on Moon-Bell alignment!)
	var eclipse_shadow_mat := _flat_mat("0a0614", 0.0, 1.0)
	_title_eclipse_disc = _voxel_disc(_title_root, 2.38, 0.24, Vector3(0.92, 2.72, -7.12), eclipse_shadow_mat)
	_title_eclipse_disc.visible = false
	var halo_mat := _flat_mat("fff4c2", 0.0, 0.2, "ffd266", 2.8)
	_title_eclipse_halo = _voxel_disc(_title_root, 2.92, 0.14, Vector3(0.92, 2.72, -7.62), halo_mat)
	_title_eclipse_halo.visible = false

	# Six Silent 3D Voxel Constellations in the twilight window sky (ignite permanently when discovered!)
	var sky_positions: Array[Vector3] = [
		Vector3(0.28, 3.85, -7.55),
		Vector3(1.18, 4.35, -7.55),
		Vector3(2.26, 4.52, -7.55),
		Vector3(3.38, 4.32, -7.55),
		Vector3(4.22, 3.88, -7.55),
		Vector3(2.82, 3.42, -7.55),
	]
	for p in sky_positions:
		var sm := _flat_mat("fff4cc", 0.0, 0.2, "ffcf66", 2.4)
		var st := _voxel_star(_title_root, 0.21, p, sm)
		st.visible = false
		_title_stars.append(st)
		_title_star_mats.append(sm)

	# Distant 3D Voxel Manhattan Skyline framed lower so the Raven's beak & monocle read cleanly!
	_clone_prop("SkylineTowerMed", _title_root, Vector3(0.35, -1.35, -6.5), Vector3(0, 12, 0), Vector3(0.54, 0.48, 0.54))
	_clone_prop("SkylineTowerTall", _title_root, Vector3(2.45, -1.20, -6.9), Vector3(0, -10, 0), Vector3(0.56, 0.52, 0.56))
	_clone_prop("SkylineTowerMed", _title_root, Vector3(3.65, -1.30, -7.3), Vector3(0, 16, 0), Vector3(0.54, 0.50, 0.54))
	_clone_prop("SkylineTowerMed", _title_root, Vector3(-0.65, -1.25, -7.0), Vector3(0, -14, 0), Vector3(0.50, 0.46, 0.50))

	# Subtle warm twilight backdrop behind the Art-Deco window
	var night_sky := _flat_mat("16102b", 0.0, 1.0)
	_box_node(_title_root, Vector3(9.5, 8.5, 0.2), Vector3(2.2, 2.5, -9.2), night_sky, false)

	# Foreground Mahogany Trading Desk + Brass Rail
	_box_node(_title_root, Vector3(9.5, 0.5, 2.6), Vector3(0.8, -0.25, 0.75), _mat_mahogany)
	_box_node(_title_root, Vector3(9.5, 0.07, 0.10), Vector3(0.8, 0.02, 2.02), _mat_brass_bright)
	# Scattered gold coins, cards & vintage ticker machine on desk
	_clone_prop("CoinStack5", _title_root, Vector3(-0.18, 0.0, 1.08), Vector3(0, 18, 0), Vector3.ONE * 0.82)
	_clone_prop("CoinSingle", _title_root, Vector3(1.56, 0.0, 1.25), Vector3(0, 42, 0), Vector3.ONE * 0.90)
	_clone_prop("TickerMachine", _title_root, Vector3(3.25, 0.0, 0.78), Vector3(0, -35, 0), Vector3.ONE * 0.82)
	# Two tiny crisp ivory voxel playing cards resting left of the Bell
	var card_mat := _flat_mat("f7e8c6", 0.02, 0.72)
	var red_pip := _flat_mat("d92b3a", 0.02, 0.48)
	for k in 2:
		var cp := Vector3(-0.62 + k * 0.34, 0.025 + k * 0.015, 1.22 - k * 0.08)
		var card := _box_node(_title_root, Vector3(0.32, 0.02, 0.46), cp, card_mat)
		card.rotation_degrees = Vector3(0, -18 + k * 29, 0)
		_box_node(card, Vector3(0.09, 0.026, 0.09), Vector3.ZERO, red_pip if k == 1 else _mat_obsidian, false)

	# HERO #1: Live Animated High-Craft 3D Voxel Raven Broker!
	_title_raven = _spawn_raven(_title_root, Vector3(1.88, -0.02, -0.15), Vector3(0, -15, 0), 1.05)

	# HERO #2: Live 3D Voxel Brass Service Bell (aligned with Marquee bell hitbox!)
	_title_bell = _spawn_bell(_title_root, Vector3(0.76, 0.0, 0.96), 0.70)

	# Crisp hollow golden voxel shockwave ring when title bell is clicked
	_title_ring_fx = _hollow_ring(_title_root, 1.05, 0.07, Vector3(0.76, 0.06, 0.96), _mat_gold_ring)
	_title_ring_fx.visible = false

	# Floating golden pixel motes drifting through the moonlight
	var mote_mat := _flat_mat("ffe28a", 0.0, 0.2, "ffbe3b", 2.0)
	for i in 18:
		var m := _box_node(_title_root, Vector3(0.04, 0.04, 0.04), Vector3.ZERO, mote_mat, false)
		_title_motes.append(m)

	# Theatrical 3-point Noir Portrait Lighting (carves crisp beak, monocle & top hat edges!)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-26, 146, 0)
	rim.light_color = Color("ffc24d")
	rim.light_energy = 2.45
	_title_root.add_child(rim)

	var desk_lamp := OmniLight3D.new()
	desk_lamp.position = Vector3(0.32, 2.25, 1.85)
	desk_lamp.light_color = Color("ffd991")
	desk_lamp.light_energy = 2.25
	desk_lamp.omni_range = 6.5
	desk_lamp.shadow_enabled = true
	_title_root.add_child(desk_lamp)

	var raven_key := OmniLight3D.new()
	raven_key.position = Vector3(1.10, 2.55, 2.55)
	raven_key.light_color = Color("d8c8ff")
	raven_key.light_energy = 1.65
	raven_key.omni_range = 7.2
	_title_root.add_child(raven_key)


# ============================================================================
# WORLD 2: TRADE TABLETOP (Orthographic Pixel-Locked 3D Voxel Trading Desk!)
# ============================================================================
func _build_trade_world() -> void:
	_trade_root = Node3D.new()
	_trade_root.name = "TradeWorld"
	_vp.add_child(_trade_root)

	_trade_cam = Camera3D.new()
	_trade_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_trade_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_trade_cam.size = 9.0
	_trade_cam.near = 0.5
	_trade_cam.far = 60.0
	var dist := 18.0
	_trade_cam.position = Vector3(0.0, dist * TRADE_SIN, dist * TRADE_COS)
	_trade_cam.rotation_degrees = Vector3(-TRADE_TILT_DEG, 0.0, 0.0)
	_trade_root.add_child(_trade_cam)

	# 1) Massive Oxblood Mahogany Voxel Desk Slab (recessed below the quotation pit floor so zero Z-fighting!)
	_box_node(_trade_root, Vector3(28.0, 0.5, 22.0), Vector3(0.0, -0.58, 0.0), _mat_mahogany, false)
	# Raised mahogany desk aprons around the playing mat (top surface at Y=-0.04)
	_box_node(_trade_root, Vector3(9.0, 0.30, 22.0), Vector3(desk_pos(1010.0, 405.0).x + 4.5, -0.19, 0.0), _mat_mahogany, false)
	_box_node(_trade_root, Vector3(7.0, 0.30, 22.0), Vector3(desk_pos(22.0, 405.0).x - 3.5, -0.19, 0.0), _mat_mahogany, false)
	_box_node(_trade_root, Vector3(12.0, 0.30, 5.0), Vector3(desk_pos(516.0, 12.0).x, -0.19, desk_pos(516.0, 12.0).z - 2.5), _mat_mahogany, false)
	_box_node(_trade_root, Vector3(12.0, 0.30, 5.0), Vector3(desk_pos(516.0, 798.0).x, -0.19, desk_pos(516.0, 798.0).z + 2.5), _mat_mahogany, false)
	# Plank groove inlays & gilt brass string lines across right/left wood surface
	for sx in [12.0, 1018.0, 1396.0]:
		var p := desk_pos(sx, 405.0, -0.032)
		_box_node(_trade_root, Vector3(0.045, 0.015, 16.0), p, _mat_brass, false)
	for sx in [-220.0, 1095.0, 1275.0, 1520.0]:
		var p := desk_pos(sx, 405.0, -0.036)
		_box_node(_trade_root, Vector3(0.035, 0.01, 16.0), p, _mat_mahogany_dark, false)

	# 2) Non-Overlapping Recessed Velvet Playing Mat + Raised Brass Frame (x: 26..1006, y: 14..796)
	# Build four crisp perimeter mat panels around the sunken Quotation Pit (x: 78..958, y: 102..394)!
	var top_strip := desk_pos(516.0, 58.0, -0.03)
	_box_node(_trade_root, Vector3(980.0 / 90.0, 0.06, (88.0 / 90.0) / TRADE_SIN), top_strip, _mat_felt, false)
	var bot_strip := desk_pos(516.0, 595.0, -0.03)
	_box_node(_trade_root, Vector3(980.0 / 90.0, 0.06, (402.0 / 90.0) / TRADE_SIN), bot_strip, _mat_felt, false)
	var lft_strip := desk_pos(52.0, 248.0, -0.03)
	_box_node(_trade_root, Vector3(52.0 / 90.0, 0.06, (292.0 / 90.0) / TRADE_SIN), lft_strip, _mat_felt, false)
	var rgt_strip := desk_pos(982.0, 248.0, -0.03)
	_box_node(_trade_root, Vector3(48.0 / 90.0, 0.06, (292.0 / 90.0) / TRADE_SIN), rgt_strip, _mat_felt, false)

	# Outer machined brass & obsidian frame rails around the Playing Mat (never overlaps felt!)
	var m_w := 980.0 / 90.0
	var m_d := (782.0 / 90.0) / TRADE_SIN
	_box_node(_trade_root, Vector3(m_w + 0.18, 0.10, 0.11), desk_pos(516.0, 14.0, 0.01), _mat_brass)
	_box_node(_trade_root, Vector3(m_w + 0.18, 0.10, 0.11), desk_pos(516.0, 796.0, 0.01), _mat_brass)
	_box_node(_trade_root, Vector3(0.11, 0.10, m_d + 0.18), desk_pos(26.0, 405.0, 0.01), _mat_brass)
	_box_node(_trade_root, Vector3(0.11, 0.10, m_d + 0.18), desk_pos(1006.0, 405.0, 0.01), _mat_brass)

	# 3) TRUE RECESSED 3D Mechanical Quotation Trough (x: 78..958, y: 102..394, pit floor at Y=-0.26!)
	var q_c := desk_pos(518.0, 248.0, -0.14)
	var q_w := 882.0 / 90.0
	var q_d := (292.0 / 90.0) / TRADE_SIN
	_box_node(_trade_root, Vector3(q_w, 0.06, q_d), Vector3(q_c.x, -0.28, q_c.z), _mat_pit, false)
	# Recessed vertical obsidian trough side walls (creates crisp physical 3D recessed depth!)
	var q_top := desk_pos(518.0, 102.0, 0.02)
	var q_bot := desk_pos(518.0, 394.0, 0.02)
	var q_lft := desk_pos(78.0, 248.0, 0.02)
	var q_rgt := desk_pos(958.0, 248.0, 0.02)
	_box_node(_trade_root, Vector3(q_w + 0.14, 0.28, 0.10), Vector3(q_top.x, -0.13, q_top.z), _mat_obsidian, false)
	_box_node(_trade_root, Vector3(q_w + 0.14, 0.28, 0.10), Vector3(q_bot.x, -0.13, q_bot.z), _mat_obsidian, false)
	_box_node(_trade_root, Vector3(0.10, 0.28, q_d + 0.14), Vector3(q_lft.x, -0.13, q_lft.z), _mat_obsidian, false)
	_box_node(_trade_root, Vector3(0.10, 0.28, q_d + 0.14), Vector3(q_rgt.x, -0.13, q_rgt.z), _mat_obsidian, false)
	# Raised machined brass bezel lips around the Quotation Pit
	_box_node(_trade_root, Vector3(q_w + 0.22, 0.09, 0.12), q_top, _mat_brass)
	_box_node(_trade_root, Vector3(q_w + 0.22, 0.09, 0.12), q_bot, _mat_brass)
	_box_node(_trade_root, Vector3(0.12, 0.09, q_d + 0.22), q_lft, _mat_brass)
	_box_node(_trade_root, Vector3(0.12, 0.09, q_d + 0.22), q_rgt, _mat_brass)
	# Corner brass guard cubes
	for cx in [78.0, 958.0]:
		for cy in [102.0, 394.0]:
			_box_node(_trade_root, Vector3(0.24, 0.15, 0.24), desk_pos(cx, cy, 0.04), _mat_brass_bright)

	# 4) Dynamic 3D Voxel Candlestick Pillars (8 reusable 3D lane rigs!)
	var track_mat := _flat_mat("1f1733", 0.05, 0.85)
	for i in MAX_LANES:
		var lane_node := Node3D.new()
		lane_node.name = "CandleLane%d" % i
		_trade_root.add_child(lane_node)

		var body_mat := _flat_mat("ff5964", 0.06, 0.48, "ff4b5c", 0.18)
		var cap_mat := _flat_mat("ffe6ba", 0.08, 0.40, "ffd080", 0.20)
		var bulb_mat := _flat_mat("ffbe3d", 0.05, 0.22, "ffaa22", 1.8)

		var track := _box_node(lane_node, Vector3(0.10, 0.03, q_d - 0.36), Vector3(0, -0.23, q_c.z), track_mat, false)
		var wick := _box_node(lane_node, Vector3(0.065, 0.12, 0.6), Vector3.ZERO, cap_mat, false)
		var body := _box_node(lane_node, Vector3(0.54, 0.24, 0.5), Vector3.ZERO, body_mat, true)
		var top_cap := _box_node(lane_node, Vector3(0.50, 0.035, 0.46), Vector3.ZERO, cap_mat, false)
		var bulb_socket := _box_node(lane_node, Vector3(0.20, 0.09, 0.20), Vector3(0, 0.07, q_top.z), _mat_obsidian, false)
		var bulb := _box_node(lane_node, Vector3(0.13, 0.11, 0.13), Vector3(0, 0.14, q_top.z), bulb_mat, false)
		var hatches: Array[MeshInstance3D] = []
		for h in 6:
			var hb := _box_node(lane_node, Vector3(0.52, 0.025, 0.045), Vector3.ZERO, _mat_obsidian, false)
			hb.visible = false
			hatches.append(hb)

		_trade_lanes.append({
			"node": lane_node,
			"track": track,
			"wick": wick,
			"body": body,
			"cap": top_cap,
			"body_mat": body_mat,
			"cap_mat": cap_mat,
			"bulb_socket": bulb_socket,
			"bulb": bulb,
			"bulb_mat": bulb_mat,
			"hatches": hatches,
		})

	# 3D Stop-Loss Crimson Laser Rail (trimmed strictly to chart x: 118..934 so -8 & 停 labels stay crisp!)
	_trade_stop_rail = _box_node(_trade_root, Vector3(816.0 / 90.0, 0.036, 0.045), Vector3(desk_pos(526.0, 248.0).x, 0.025, q_c.z), _mat_stop_laser, false)
	_trade_stop_rail.visible = false
	# Diegetic 3D Origin Brass Tension Wire (price = 0) spanning the sunken Quotation Pit!
	_trade_zero_wire = _box_node(_trade_root, Vector3(836.0 / 90.0, 0.022, 0.028), Vector3(desk_pos(518.0, 248.0).x, -0.18, q_c.z), _mat_zero_wire, false)
	_trade_zero_pin_l = _box_node(_trade_root, Vector3(0.11, 0.08, 0.11), Vector3(desk_pos(86.0, 248.0).x, -0.14, q_c.z), _mat_brass_bright, false)
	_trade_zero_pin_r = _box_node(_trade_root, Vector3(0.11, 0.08, 0.11), Vector3(desk_pos(950.0, 248.0).x, -0.14, q_c.z), _mat_brass_bright, false)
	_trade_aim_glow = _box_node(_trade_root, Vector3(1.5, 0.025, q_d - 0.28), Vector3(q_c.x, -0.22, q_c.z), _mat_aim_pad, false)
	_trade_aim_glow.visible = false

	# 5) LIVE 3D BRASS SERVICE BELL at exact desk_pos(1180, 154) matching zones["gong"]!
	var bell_p := desk_pos(1180.0, 154.0, -0.02)
	_trade_bell = _spawn_bell(_trade_root, bell_p, 1.62)
	_trade_bell_glow = _hollow_ring(_trade_root, 2.02, 0.06, bell_p + Vector3(0, 0.04, 0), _mat_gold_ring)
	_trade_bell_glow.visible = false
	_trade_bell_ring_a = _hollow_ring(_trade_root, 1.88, 0.045, bell_p + Vector3(0, 0.06, 0), _mat_ring_a)
	_trade_bell_ring_a.visible = false
	_trade_bell_ring_b = _hollow_ring(_trade_root, 1.88, 0.045, bell_p + Vector3(0, 0.06, 0), _mat_ring_b)
	_trade_bell_ring_b.visible = false

	# 6) Tabletop 3D Voxel Raven Watcher Bust beside the Bell (watches your trades!)
	_trade_watcher = _spawn_raven(_trade_root, desk_pos(1338.0, 148.0, -0.02), Vector3(0, -34, 0), 0.44)

	# 7) Authentic 3D Voxel Exchange Desk Props framing the play area!
	_clone_prop("BankerLamp", _trade_root, desk_pos(1062.0, 38.0, -0.03), Vector3(0, -28, 0), Vector3.ONE * 1.08)
	for entry in [
		[1288.0, 206.0, 1.15, true],
		[1346.0, 224.0, 0.95, false],
		[1318.0, 238.0, 1.0, false],
		[-36.0, 372.0, 1.25, true],
		[-62.0, 405.0, 1.05, false],
		[1442.0, 118.0, 1.10, true],
	]:
		var p := desk_pos(entry[0], entry[1], -0.02)
		var coin := _clone_prop("CoinStack5" if entry[3] else "CoinSingle", _trade_root, p, Vector3(0, entry[0] * 0.3, 0), Vector3.ONE * entry[2])
		_trade_coin_stacks.append(coin)
		_trade_coin_base_y.append(p.y)

	# Glass-Dome Ticker Machine neatly tucked on the far-left mahogany margin (clear of +10 axis!)
	_clone_prop("TickerMachine", _trade_root, desk_pos(-125.0, 108.0, -0.03), Vector3(0, 145, 0), Vector3.ONE * 1.28)
	_clone_prop("FountainPen", _trade_root, desk_pos(1422.0, 565.0, 0.02), Vector3(0, -14, 0), Vector3.ONE * 1.45)
	_clone_prop("LedgerBook", _trade_root, desk_pos(-96.0, 680.0, -0.02), Vector3(0, 11, 0), Vector3.ONE * 1.45)
	_clone_prop("LedgerBook", _trade_root, desk_pos(1525.0, 650.0, -0.02), Vector3(0, -7, 0), Vector3.ONE * 1.45)
	_clone_prop("BrassRuler", _trade_root, desk_pos(510.0, -14.0, -0.02), Vector3(0, 4, 0), Vector3.ONE * 1.35)

	# 8) 3D Flying Voxel Gold Coins for Golden Bell eruption!
	for i in COIN_COUNT:
		var fc := _clone_prop("CoinSingle", _trade_root, Vector3(0, -10, 0), Vector3.ZERO, Vector3.ONE * 1.25)
		fc.visible = false
		_trade_flying_coins.append(fc)

	# 9) Intimate Noir Desk Lamp Pool + Crisp Key Light + Boss Crimson Alert!
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-50, 28, 0)
	key.light_color = Color("ffe0a8")
	key.light_energy = 1.05
	key.shadow_enabled = true
	_trade_root.add_child(key)

	_trade_lamp_light = OmniLight3D.new()
	_trade_lamp_light.position = desk_pos(1155.0, 128.0, 2.2)
	_trade_lamp_light.light_color = Color("ffc45c")
	_trade_lamp_light.light_energy = 2.4
	_trade_lamp_light.omni_range = 6.8
	_trade_lamp_light.omni_attenuation = 1.6
	_trade_root.add_child(_trade_lamp_light)

	_trade_board_fill = OmniLight3D.new()
	_trade_board_fill.position = desk_pos(500.0, 250.0, 4.4)
	_trade_board_fill.light_color = Color("7b70b0")
	_trade_board_fill.light_energy = 0.65
	_trade_board_fill.omni_range = 13.0
	_trade_root.add_child(_trade_board_fill)

	_trade_boss_light = OmniLight3D.new()
	_trade_boss_light.position = desk_pos(520.0, 180.0, 3.6)
	_trade_boss_light.light_color = Color("ff2e44")
	_trade_boss_light.light_energy = 0.0
	_trade_boss_light.omni_range = 14.0
	_trade_root.add_child(_trade_boss_light)


# ============================================================================
# WORLD 3: REWARD VAULT (3D Voxel Midnight Exchange Auction Hall!)
# ============================================================================
func _build_reward_world() -> void:
	_reward_root = Node3D.new()
	_reward_root.name = "RewardWorld"
	_vp.add_child(_reward_root)

	_reward_cam = Camera3D.new()
	_reward_cam.fov = 38.0
	_reward_cam.position = Vector3(0.0, 2.35, 6.2)
	_reward_root.add_child(_reward_cam)
	_reward_cam.look_at(Vector3(0.0, 1.35, -1.5), Vector3.UP)

	# Velvet-lined foreground auction display counter
	_box_node(_reward_root, Vector3(12.0, 0.7, 3.0), Vector3(0.0, -0.35, 1.8), _mat_mahogany)
	_box_node(_reward_root, Vector3(12.0, 0.08, 0.12), Vector3(0.0, 0.04, 3.25), _mat_brass_bright)
	_clone_prop("CoinStack5", _reward_root, Vector3(-3.3, 0.0, 2.0), Vector3(0, 22, 0), Vector3.ONE * 1.1)
	_clone_prop("CoinStack5", _reward_root, Vector3(3.4, 0.0, 1.8), Vector3(0, -14, 0), Vector3.ONE * 1.0)
	_clone_prop("TickerMachine", _reward_root, Vector3(-3.8, 0.0, 1.1), Vector3(0, 35, 0), Vector3.ONE * 0.95)

	# Exchange gallery floor & grand Art-Deco fluted columns + glowing wall lanterns
	_box_node(_reward_root, Vector3(20.0, 0.3, 18.0), Vector3(0.0, -1.1, -4.5), _mat_obsidian, false)
	_box_node(_reward_root, Vector3(18.0, 9.0, 0.4), Vector3(0.0, 3.0, -8.5), _mat_mahogany_dark, false)
	for x in [-5.4, -2.7, 2.7, 5.4]:
		_box_node(_reward_root, Vector3(0.75, 8.0, 0.75), Vector3(x, 2.6, -4.2), _mat_mahogany)
		_box_node(_reward_root, Vector3(0.88, 0.24, 0.88), Vector3(x, 0.2, -4.2), _mat_brass)
		_box_node(_reward_root, Vector3(0.88, 0.24, 0.88), Vector3(x, 4.8, -4.2), _mat_brass)
		_clone_prop("WallLantern", _reward_root, Vector3(x, 2.35, -3.65), Vector3.ZERO, Vector3.ONE * 1.15)
		var l := OmniLight3D.new()
		l.position = Vector3(x, 2.6, -3.1)
		l.light_color = Color("ffb844")
		l.light_energy = 2.4
		l.omni_range = 6.5
		_reward_root.add_child(l)
		_reward_lanterns.append(l)

	# Subtle Art-Deco Golden Sunburst Arch lower on the back wall (keeps header clear!)
	var glow_mat := _flat_mat("c9842c", 0.0, 0.35, "b86818", 0.55)
	for i in 7:
		var ang := -60.0 + i * 20.0
		var ray := _box_node(_reward_root, Vector3(0.14, 2.4, 0.14), Vector3(0.0, 1.55, -7.8), glow_mat, false)
		ray.rotation_degrees = Vector3(0, 0, ang)
	_box_node(_reward_root, Vector3(1.5, 1.0, 0.2), Vector3(0.0, 0.9, -7.6), _mat_brass, false)

	# Floating golden celebration sparks
	var mote_mat := _flat_mat("ffe494", 0.0, 0.2, "ffbe3b", 2.2)
	for i in 24:
		_reward_motes.append(_box_node(_reward_root, Vector3(0.055, 0.055, 0.055), Vector3.ZERO, mote_mat, false))

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-40, 18, 0)
	key.light_color = Color("ffd588")
	key.light_energy = 1.6
	_reward_root.add_child(key)


# ============================================================================
# WORLD 4: ENDING SKYLINE (Live Rainy Midnight -> Golden Dawn + 3D Raven!)
# ============================================================================
func _build_end_world() -> void:
	_end_root = Node3D.new()
	_end_root.name = "EndingWorld"
	_vp.add_child(_end_root)

	_end_cam = Camera3D.new()
	_end_cam.fov = 36.0
	_end_cam.position = Vector3(-0.4, 2.0, 5.8)
	_end_root.add_child(_end_cam)
	_end_cam.look_at(Vector3(0.3, 1.35, -0.8), Vector3.UP)

	# Rooftop parapet & wet stone balcony ledge
	_box_node(_end_root, Vector3(14.0, 0.5, 4.0), Vector3(0.5, -0.25, 0.5), _mat_obsidian)
	_box_node(_end_root, Vector3(14.0, 0.35, 0.45), Vector3(0.5, 0.18, -1.2), _mat_mahogany_dark)
	_box_node(_end_root, Vector3(14.0, 0.08, 0.52), Vector3(0.5, 0.38, -1.2), _mat_brass)
	# Monolithic Art-Deco exchange buttress on the far left (anchors left typography cleanly!)
	_box_node(_end_root, Vector3(3.8, 9.0, 3.2), Vector3(-4.2, 3.2, -2.5), _mat_obsidian, false)

	# Layered 3D Voxel Manhattan Skyline Panorama!
	var towers := [
		["SkylineTowerMed", Vector3(-1.4, -1.6, -7.2), 0.72],
		["SkylineTowerTall", Vector3(0.2, -1.4, -8.5), 0.85],
		["SkylineTowerMed", Vector3(1.9, -1.8, -7.4), 0.68],
		["SkylineTowerTall", Vector3(3.6, -1.3, -9.0), 0.92],
		["SkylineTowerMed", Vector3(-2.6, -1.8, -9.2), 0.76],
		["SkylineTowerTall", Vector3(5.2, -1.6, -7.8), 0.78],
	]
	for t in towers:
		_clone_prop(t[0], _end_root, t[1], Vector3(0, t[1].x * 7.0, 0), Vector3.ONE * t[2])

	# Stepped octagonal voxel Harvest Moon & Rising Dawn Sun (cross-animated on Victory!)
	var moon_mat := _flat_mat("ffebad", 0.0, 0.2, "ffd275", 1.85)
	_end_moon = _voxel_disc(_end_root, 2.15, 0.22, Vector3(0.6, 3.65, -11.5), moon_mat)
	var sun_mat := _flat_mat("ffaa42", 0.0, 0.2, "ff7722", 2.4)
	_end_sun = _voxel_disc(_end_root, 2.45, 0.22, Vector3(1.0, -1.5, -11.8), sun_mat)

	# Six Silent Constellations watching over the Ending Skyline (clear of left header!)
	var end_star_positions: Array[Vector3] = [
		Vector3(-0.15, 4.35, -11.2),
		Vector3(0.95, 4.85, -11.2),
		Vector3(2.15, 5.10, -11.2),
		Vector3(3.35, 4.88, -11.2),
		Vector3(4.45, 4.42, -11.2),
		Vector3(2.55, 3.85, -11.2),
	]
	for p in end_star_positions:
		var sm := _flat_mat("fff4cc", 0.0, 0.2, "ffcf66", 2.4)
		var st := _voxel_star(_end_root, 0.25, p, sm)
		st.visible = false
		_end_stars.append(st)
		_end_star_mats.append(sm)

	# HERO: Live 3D Voxel Raven Broker & Brass Bell on the right half of the balcony!
	_end_raven = _spawn_raven(_end_root, Vector3(2.05, 0.0, 0.15), Vector3(0, -24, 0), 1.02)
	_end_bell = _spawn_bell(_end_root, Vector3(0.95, 0.0, 0.95), 0.56)

	# Pixel rain streaks (Loss) & serene ascending dawn-light motes (Win — replacing arcade confetti!)
	var rain_mat := _flat_mat("a6c2e8", 0.0, 0.3, "8fb5eb", 0.8)
	rain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rain_mat.albedo_color = Color("a6c2e855")
	for i in 28:
		var r := _box_node(_end_root, Vector3(0.025, 0.48, 0.025), Vector3.ZERO, rain_mat, false)
		r.rotation_degrees = Vector3(0, 0, -18)
		_end_rain.append(r)

	var conf_mat := _flat_mat("fff0bf", 0.0, 0.2, "ffd266", 2.0)
	for i in 18:
		_end_confetti.append(_box_node(_end_root, Vector3(0.055, 0.055, 0.055), Vector3.ZERO, conf_mat, false))

	_end_key = DirectionalLight3D.new()
	_end_key.rotation_degrees = Vector3(-25, 138, 0)
	_end_key.light_color = Color("ffb848")
	_end_key.light_energy = 2.4
	_end_root.add_child(_end_key)

	var fill := OmniLight3D.new()
	fill.position = Vector3(1.2, 2.2, 2.6)
	fill.light_color = Color("ffd28a")
	fill.light_energy = 2.6
	fill.omni_range = 8.0
	_end_root.add_child(fill)


# ============================================================================
# REAL-TIME FRAME SYNCHRONIZATION (Driven by Desk every frame & before draw!)
# ============================================================================
func sync(d: Node2D) -> void:
	if not _ready_built:
		return

	var bounds: Rect2 = d._bounds()
	var vp_size := Vector2i(
		maxi(160, ceili(bounds.size.x / PIXEL_SCALE)),
		maxi(90, ceili(bounds.size.y / PIXEL_SCALE))
	)
	if vp_size != _last_vp_size:
		_last_vp_size = vp_size
		_vp.size = vp_size
		_shader_mat.set_shader_parameter("tex_size", Vector2(vp_size))

	if is_instance_valid(_backdrop):
		_backdrop.position = bounds.position
		_backdrop.scale = bounds.size / Vector2(vp_size)
		_backdrop.texture = _vp.get_texture()

	# Decide which 3D world is active
	var mode := "trade"
	if d.screen == "title" or d.overlay in ["palette", "menu", "setup"]:
		mode = "title"
	elif d.screen == "reward":
		mode = "reward"
	elif d.screen in ["won", "lost"]:
		mode = "end"

	if mode != _active_mode:
		_active_mode = mode
		_title_root.visible = mode == "title"
		_trade_root.visible = mode == "trade"
		_reward_root.visible = mode == "reward"
		_end_root.visible = mode == "end"
		match mode:
			"title": _title_cam.current = true
			"trade": _trade_cam.current = true
			"reward": _reward_cam.current = true
			"end": _end_cam.current = true

	var t: float = d._now()
	var calm: bool = d.calm
	_shader_mat.set_shader_parameter("scanline_alpha", 0.0 if calm else 0.025)
	_shader_mat.set_shader_parameter("boss_pulse", 0.0)
	_shader_mat.set_shader_parameter("dawn_mix", 0.0)
	_shader_mat.set_shader_parameter("rewind_pulse", 0.0)
	_shader_mat.set_shader_parameter("eclipse_glow", 0.0)
	_shader_mat.set_shader_parameter("perspective_mix", 1.0)

	match mode:
		"title": _update_title(d, t, calm)
		"trade": _update_trade(d, bounds, t, calm)
		"reward": _update_reward(d, t, calm)
		"end": _update_end(d, t, calm)


func _update_title(d: Node2D, t: float, calm: bool) -> void:
	_env.background_color = Color("0c0818")
	_env.ambient_light_color = Color("443366")
	_env.ambient_light_energy = 0.62

	var ring_t: float = d.title_ring
	var ringing := ring_t >= 0.0
	var wind := smoothstep(0.0, 0.09, ring_t) * (1.0 - smoothstep(0.09, 0.14, ring_t)) if ringing else 0.0
	var strike := smoothstep(0.08, 0.115, ring_t) * (1.0 - smoothstep(0.14, 0.34, ring_t)) if ringing else 0.0
	var after := maxf(0.0, ring_t - d.STRIKE) if ringing else 0.0
	var shake := exp(-8.0 * after) * sin(58.0 * after) if ringing and ring_t >= d.STRIKE else 0.0

	# Animate 3D Voxel Raven Broker
	var torso: Node3D = _title_raven.torso
	var head: Node3D = _title_raven.head
	var hat: Node3D = _title_raven.hat
	var arm: Node3D = _title_raven.arm
	var jaw: Node3D = _title_raven.jaw
	if torso:
		torso.position.y = _title_raven.torso_y + sin(t * 2.1) * 0.025 - strike * 0.06
	if head:
		head.rotation = Vector3(sin(t * 1.4) * 0.04 + strike * 0.10, sin(t * 0.9) * 0.08, -0.03 + wind * 0.08 - strike * 0.12)
	if hat:
		hat.rotation = _title_raven.hat_rot + Vector3(0, 0, sin(t * 1.4 - 0.4) * 0.03 + strike * 0.09)
	if jaw:
		jaw.rotation = Vector3(0, 0, -0.08 * strike)
	if arm:
		var hover_lift := 0.08 if d.hover == "ring" else 0.0
		var idle_bob := sin(t * 2.8) * 0.05
		arm.rotation = Vector3(0.0, 0.0, idle_bob + hover_lift + wind * 0.24 - strike * 0.34)

	# Animate 3D Brass Bell
	var plunger: Node3D = _title_bell.plunger
	var dome: Node3D = _title_bell.dome
	if plunger:
		plunger.position.y = _title_bell.plunger_y - strike * 0.14
	if dome:
		dome.rotation = Vector3(shake * 0.06, 0.0, shake * 0.11)

	if _title_ring_fx:
		var fx_u := clampf(after / 0.48, 0.0, 1.0)
		_title_ring_fx.visible = ringing and not calm and after > 0.0 and fx_u < 1.0
		if _title_ring_fx.visible:
			var sc := 0.8 + fx_u * 1.9
			_title_ring_fx.scale = Vector3(sc, 1.0, sc)
			_mat_gold_ring.albedo_color = Color(1.0, 0.88, 0.54, (1.0 - fx_u) * 0.72)

	# Subtle camera breathing parallax
	if not calm:
		_title_cam.position = Vector3(-0.42 + sin(t * 0.45) * 0.04, 1.92 + cos(t * 0.38) * 0.025, 5.85)
		_title_cam.look_at(Vector3(0.10, 1.32, -0.35), Vector3.UP)

	# Drift 3D pixel motes in the moonlight beam
	for i in _title_motes.size():
		var m := _title_motes[i]
		var u := fposmod(i * 0.237 + t * (0.045 + (i % 4) * 0.012), 1.0)
		m.position = Vector3(0.1 + fposmod(i * 0.73, 2.9) + sin(t * 1.2 + i) * 0.18, 0.2 + u * 3.2, -2.0 + fposmod(i * 0.41, 2.2))
		var sc := 0.65 + 0.55 * sin(u * PI)
		m.scale = Vector3.ONE * sc
		m.visible = not calm

	# Witness-style Lunar Eclipse Corona & Awakened 3D Constellation Stars!
	var eclipse_t: float = d.clock - d.eclipse_at if d.eclipse_at >= 0.0 else 99.0
	var eclipse_active := eclipse_t >= 0.0 and eclipse_t < 3.6
	var eclipse_u := clampf(eclipse_t / 3.6, 0.0, 1.0) if eclipse_active else 0.0
	var eclipse_peak := sin(eclipse_u * PI) if eclipse_active else 0.0
	var moon_linked: bool = d.moon_link >= 0.0
	var has_eclipse: bool = d.stars.has("eclipse")
	if _title_eclipse_disc:
		_title_eclipse_disc.visible = eclipse_active and not calm
		if _title_eclipse_disc.visible:
			var slide := (eclipse_u * 2.0 - 1.0) * 1.65
			_title_eclipse_disc.position = Vector3(0.92 + slide, 2.72 + sin(eclipse_u * PI) * 0.04, -7.12)
	if _title_eclipse_halo:
		_title_eclipse_halo.visible = eclipse_active or moon_linked or has_eclipse
		if _title_eclipse_halo.visible:
			var halo_sc := 1.0 + eclipse_peak * 0.14 + (0.04 * sin(t * 2.4) if not calm else 0.0)
			_title_eclipse_halo.scale = Vector3(halo_sc, halo_sc, 1.0)
	_shader_mat.set_shader_parameter("eclipse_glow", eclipse_peak * 0.85 if not calm else 0.0)

	for i in mini(_title_stars.size(), Epiphany.ORDER.size()):
		var awake: bool = d.stars.has(Epiphany.ORDER[i])
		var st := _title_stars[i]
		st.visible = awake
		if awake:
			var pulse := 1.0 + (0.18 * sin(t * 2.3 + i * 1.3) if not calm else 0.0)
			st.scale = Vector3.ONE * pulse
			_title_star_mats[i].emission_energy_multiplier = 2.0 + 0.8 * pulse


func _update_trade(d: Node2D, bounds: Rect2, t: float, calm: bool) -> void:
	# Lock exact orthographic scale to viewport height so 1440x810 aligns 1:1 at every aspect ratio!
	_trade_cam.size = 9.0 * (bounds.size.y / 810.0)
	# Subtle 3-Act Atmospheric Arc (Direction -> Restraint -> Rhythm before dawn)
	var act: int = clampi(d.game.act, 1, 3)
	var act_bg: Array[Color] = [Color("140a12"), Color("18080c"), Color("140b1a")]
	var act_amb: Array[Color] = [Color("463766"), Color("543148"), Color("573f6b")]
	var persp: float = d.perspective_mix
	var short_amt := clampf((1.0 - persp) * 0.5, 0.0, 1.0)
	_env.background_color = act_bg[act - 1].lerp(Color("0b101c"), short_amt * 0.42)
	_env.ambient_light_color = act_amb[act - 1].lerp(Color("3a4d75"), short_amt * 0.45)
	_env.ambient_light_energy = 0.60

	# Boss Audit Night & 2x Leverage dynamic dramatic lighting!
	var is_boss: bool = d.game.boss != ""
	var is_2x: bool = d.stake == 2
	var pulse := 0.5 + 0.5 * sin(t * 3.6) if not calm else 0.5
	var danger_energy := (2.6 + 1.1 * pulse if is_boss else 0.0) + (1.35 if is_2x else 0.0)
	_trade_boss_light.light_energy = danger_energy
	_shader_mat.set_shader_parameter("boss_pulse", (0.55 + 0.25 * pulse) if is_boss else (0.28 if is_2x else 0.0))
	_shader_mat.set_shader_parameter("perspective_mix", persp)

	# Braid-inspired Time-Rewind Fold pulse when pressing Z!
	var rw_t: float = d.clock - d.rewound_at
	var rw_pulse := 0.0
	if not calm and rw_t >= 0.0 and rw_t < 0.42:
		var ru := rw_t / 0.42
		rw_pulse = sin(ru * PI) * (1.0 - ru * 0.25)
	_shader_mat.set_shader_parameter("rewind_pulse", rw_pulse)

	var bell_hover: bool = d.hover == "gong" and d.reel < 0 and d.selected < 0 and d.overlay == ""
	_trade_lamp_light.light_color = Color("ffc45c").lerp(Color("b6d6ff"), short_amt * 0.52)
	_trade_lamp_light.light_energy = 3.2 if bell_hover else (2.4 + 0.18 * sin(t * 2.4))
	if _trade_board_fill:
		_trade_board_fill.light_color = Color("7b70b0").lerp(Color("5c82ad"), short_amt * 0.55)

	# Animate Trade Tabletop 3D Brass Bell (press + wobble + golden voxel rings!)
	var bell_t: float = d.reel - d.STRIKE if d.reel >= 0 else d.clock - d.apparatus.chime_at
	var depth := smoothstep(-0.10, 0.0, bell_t) * (1.0 - smoothstep(0.045, 0.17, bell_t)) if (not calm and bell_t >= -0.10 and bell_t < 0.17) else 0.0
	var dome_shake := exp(-7.5 * bell_t) * sin(54.0 * bell_t) if (not calm and bell_t >= 0.0 and bell_t < 0.8) else 0.0
	var plunger: Node3D = _trade_bell.plunger
	var dome: Node3D = _trade_bell.dome
	if plunger:
		plunger.position.y = _trade_bell.plunger_y - depth * 0.15
	if dome:
		dome.rotation = Vector3(dome_shake * 0.07, 0.0, dome_shake * 0.13)
	_trade_bell_glow.visible = bell_hover

	# Expanding hollow golden voxel wave rings on ring/chime
	for idx in 2:
		var ring_mesh: Node3D = _trade_bell_ring_a if idx == 0 else _trade_bell_ring_b
		var ring_mat: StandardMaterial3D = _mat_ring_a if idx == 0 else _mat_ring_b
		var u := clampf((bell_t - idx * 0.11) / 0.62, 0.0, 1.0)
		ring_mesh.visible = not calm and bell_t >= 0.0 and u > 0.0 and u < 1.0
		if ring_mesh.visible:
			var sc := 0.96 + sqrt(u) * 0.68
			ring_mesh.scale = Vector3(sc, 1.0, sc)
			ring_mat.albedo_color = Color(1.0, 0.88, 0.54, (1.0 - u) * 0.68)
			ring_mat.emission_energy_multiplier = 1.8 * (1.0 - u)

	# Rattle nearby coin stacks on Bell impact!
	for i in _trade_coin_stacks.size():
		var hop := absf(dome_shake) * 0.12 * (1.0 if i < 3 else 0.35)
		_trade_coin_stacks[i].position.y = _trade_coin_base_y[i] + hop

	# Animate Tabletop 3D Raven Watcher (reacts to plays, 2x risk, settlement!)
	var wt: Node3D = _trade_watcher.torso
	var wh: Node3D = _trade_watcher.head
	var wa: Node3D = _trade_watcher.arm
	var wj: Node3D = _trade_watcher.jaw
	var play_kick := sin(PI * clampf((d.clock - d.played_at) / 0.25, 0.0, 1.0)) if not calm else 0.0
	if wt:
		wt.position.y = _trade_watcher.torso_y + sin(t * 2.2) * 0.02 + play_kick * 0.06
	if wh:
		var lean := 0.18 if is_2x else (0.12 if bell_hover else 0.0)
		var mirror_tilt := lerpf(-0.04, 0.12, short_amt)
		wh.rotation = Vector3(lean + play_kick * 0.12 - rw_pulse * 0.16, sin(t * 1.1) * 0.12, (-0.08 if d.selected >= 0 else mirror_tilt))
	if wa:
		wa.rotation = Vector3(0.0, 0.0, -depth * 0.42 + sin(t * 2.6) * 0.04)
	if wj:
		wj.rotation = Vector3(0.0, 0.0, -0.14 * play_kick)

	# Synchronize LIVE 3D VOXEL CANDLESTICK PILLARS with exchange.gd!
	var values: Array[int] = d.game.deltas
	var count := values.size()
	var quote: Dictionary = d.game.preview(d.side, d.stake) if d.reel < 0 else d.game.last
	var stop_val: int = -quote.stop * d.side
	var danger: bool = not d._simple_ticket() or quote.liquidated
	var guide: Dictionary = Stage._scale(values, stop_val, danger, d.coaching())
	var ys: PackedFloat32Array = d.apparatus.smooth_y
	if ys.size() != count + 1:
		ys = guide.ys

	# 3D Crimson Stop-Loss Laser Rail (strictly within chart grid x: 118..934!)
	_trade_stop_rail.visible = danger
	if danger:
		var risk_y: float = guide.zero - stop_val * guide.step
		var rp := desk_pos(526.0, risk_y, 0.025)
		_trade_stop_rail.position = rp

	# Diegetic 3D Origin Brass Wire (price = 0) — pixel-locked to guide.zero, softly gleams on 0 equilibrium!
	if _trade_zero_wire:
		var wire_h := -0.05
		var z_comp := wire_h * TRADE_COS / TRADE_SIN
		var zp := desk_pos(518.0, guide.zero, wire_h)
		zp.z += z_comp
		_trade_zero_wire.position = zp
		var pl := desk_pos(86.0, guide.zero, wire_h + 0.02)
		pl.z += (wire_h + 0.02) * TRADE_COS / TRADE_SIN
		var pr := desk_pos(950.0, guide.zero, wire_h + 0.02)
		pr.z += (wire_h + 0.02) * TRADE_COS / TRADE_SIN
		_trade_zero_pin_l.position = pl
		_trade_zero_pin_r.position = pr
		var balanced: bool = guide.last == 0
		_mat_zero_wire.albedo_color = Color("ffd87a") if balanced else Color("8a6434")
		_mat_zero_wire.emission = Color("ffb838")
		_mat_zero_wire.emission_energy_multiplier = 0.85 if balanced else 0.14

	# 3D Aim Pedestal Highlight
	var show_aim: bool = d.selected >= 0 and d.aim >= 0 and d.aim < count and d.overlay == ""
	_trade_aim_glow.visible = show_aim
	if show_aim:
		var ar: Rect2 = Stage.lane(d.aim, count)
		var ap := desk_pos(ar.get_center().x, 248.0, -0.20)
		_trade_aim_glow.position = ap
		_trade_aim_glow.scale = Vector3((ar.size.x - 14.0) / 90.0 / 1.5, 1.0, 1.0)

	# Update each 3D Voxel Candlestick Pillar!
	var projected: Array[int] = d.game.inspect_card(d.selected, d.aim)
	var ghost := not projected.is_empty()
	for i in MAX_LANES:
		var rig: Dictionary = _trade_lanes[i]
		var active := i < count
		rig.node.visible = active
		if not active:
			continue

		var r: Rect2 = Stage.lane(i, count)
		var cx := r.get_center().x
		var a := ys[i]
		var rise: float = d._step(i * 0.048, 0.27)
		var b := lerpf(a, ys[i + 1], rise)
		var top_y := minf(a, b)
		var bot_y := maxf(a, b)
		var h_px := maxf(bot_y - top_y, 6.0)

		var now: bool = d.reel >= 0 and d.tick == i
		var faded: bool = i > quote.exit or (d.reel >= 0 and d.tick < i)
		var edited: bool = ghost and projected[i] != values[i]
		var kick := 0.0
		if not calm and d.reel < 0 and d.previous.size() == count and d.previous[i] != values[i]:
			kick = sin(PI * clampf((d.clock - d.played_at) / 0.24, 0.0, 1.0))
		elif now and not calm:
			kick = sin(PI * clampf((d.reel - d.STRIKE - i * d.BEAT) / d.BEAT, 0.0, 1.0))

		var size_factor := clampf(r.size.x / (Stage.WIDTH / 5.0), 0.78, 1.35)
		var w_world := ((54.0 if now else 48.0) + kick * 10.0) * size_factor / 90.0
		var d_world := maxf(0.10, (h_px / 90.0) / TRADE_SIN)
		var mid_p := desk_pos(cx, (top_y + bot_y) * 0.5, 0.0)

		# Top face sits cleanly at Y=0.0 when at rest (pixel-exact alignment with 2D rulings!),
		# drops slightly when faded, and leaps UP (+Y) on play/settlement kick!
		var top_elev := (-0.08 if faded else 0.0) + kick * 0.24 + (0.06 if now else 0.0)
		var pillar_h := 0.22 + maxf(0.0, top_elev)
		var body: MeshInstance3D = rig.body
		body.position = Vector3(mid_p.x, top_elev - pillar_h * 0.5, mid_p.z)
		body.scale = Vector3(w_world / 0.54, pillar_h / 0.24, d_world / 0.5)

		var cap: MeshInstance3D = rig.cap
		cap.position = Vector3(mid_p.x, top_elev + 0.018, mid_p.z)
		cap.scale = Vector3(w_world * 0.88 / 0.50, 1.0, maxf(0.08, d_world * 0.88) / 0.46)

		# 3D Brass Wick extending past top & bottom of candle body
		var wick_extra := minf(16.0, 9.0 + h_px * 0.09) * rise
		var wick_d := ((h_px + wick_extra * 2.0) / 90.0) / TRADE_SIN
		var wick: MeshInstance3D = rig.wick
		wick.position = Vector3(mid_p.x, top_elev - 0.05, mid_p.z)
		wick.scale = Vector3(1.0, 1.0, maxf(0.18, wick_d) / 0.6)

		# Track & Top Brass Amber Indicator Bulb aligned to lane center
		rig.track.position.x = mid_p.x
		rig.bulb_socket.position.x = mid_p.x
		rig.bulb.position.x = mid_p.x

		# Dynamic color (respects Red-Up / Green-Up preference + rich saturation!)
		var tone: Color = d._amount_color(values[i])
		var base_col := tone.lerp(Color("262038"), 0.72) if faded else tone.darkened(0.08)
		base_col = base_col.lerp(Color("fff3cf"), kick * 0.40)
		var bm: StandardMaterial3D = rig.body_mat
		bm.albedo_color = base_col
		bm.emission = base_col
		bm.emission_energy_multiplier = 0.06 if faded else (0.28 + kick * 0.75 + (0.28 if edited else 0.0))

		var cm: StandardMaterial3D = rig.cap_mat
		var cap_col := Color("ffd466") if edited else base_col.lightened(0.24)
		cm.albedo_color = cap_col
		cm.emission = cap_col
		cm.emission_energy_multiplier = 0.08 if faded else (0.34 + kick * 0.85)

		# Amber indicator bulb state
		var bmat: StandardMaterial3D = rig.bulb_mat
		var lit_bulb: bool = now or edited or (d.selected >= 0 and d.aim == i) or (d.hover == "bar%d" % i)
		if quote.liquidated and quote.exit == i:
			bmat.albedo_color = Color("ff4b5c")
			bmat.emission = Color("ff2e44")
			bmat.emission_energy_multiplier = 3.2
		elif lit_bulb:
			bmat.albedo_color = Color("fff0a8")
			bmat.emission = Color("ffbe3d")
			bmat.emission_energy_multiplier = 3.0
		elif faded:
			bmat.albedo_color = Color("3a2f42")
			bmat.emission = Color("241a2b")
			bmat.emission_energy_multiplier = 0.15
		else:
			bmat.albedo_color = Color("c9842c")
			bmat.emission = Color("b86818")
			bmat.emission_energy_multiplier = 0.85

		# 3D Negative-Move Horizontal Hatch Ribs on top face
		var hatches: Array[MeshInstance3D] = rig.hatches
		var show_hatch := values[i] < 0 and h_px >= 16.0
		var rib_count := clampi(int(h_px / 18.0), 1, hatches.size()) if show_hatch else 0
		for h in hatches.size():
			var hb := hatches[h]
			hb.visible = h < rib_count
			if hb.visible:
				var frac := float(h + 1) / float(rib_count + 1)
				var hy := lerpf(top_y, bot_y, frac)
				var hp := desk_pos(cx, hy, top_elev + 0.036)
				hb.position = hp
				hb.scale = Vector3(w_world * 0.90 / 0.52, 1.0, 1.0)

	# 3D Flying Gold Coin Eruption on Golden Bell!
	var coin_elapsed: float = d.clock - d.coins_at
	var coins_active: bool = not calm and coin_elapsed >= 0.0 and coin_elapsed <= 1.28 and String(d.overlay) == ""
	var start_p := desk_pos(729.0, 446.0, 0.25)
	var end_p := desk_pos(1209.0, 563.0, 0.35)
	for i in _trade_flying_coins.size():
		var fc := _trade_flying_coins[i]
		if not coins_active:
			fc.visible = false
			continue
		var u := clampf((coin_elapsed - i * 0.016) / 0.92, 0.0, 1.0)
		fc.visible = u > 0.0 and u < 1.0
		if fc.visible:
			var p := start_p.lerp(end_p, u * u)
			p.x += sin(i * 2.33) * 1.4 * sin(u * PI)
			p.y += (1.9 + 0.8 * cos(i * 1.7)) * sin(u * PI)
			fc.position = p
			fc.rotation = Vector3(u * 11.0 + i, u * 8.0, i * 0.7)


func _update_reward(d: Node2D, t: float, calm: bool) -> void:
	_env.background_color = Color("120a18")
	_env.ambient_light_color = Color("4f3148")
	_env.ambient_light_energy = 0.65

	if not calm:
		_reward_cam.position = Vector3(sin(t * 0.35) * 0.16, 2.35 + cos(t * 0.28) * 0.05, 6.2)
		_reward_cam.look_at(Vector3(0.0, 1.35, -1.5), Vector3.UP)

	var streak_boost := 1.25 if d.game.can_reroll() else 1.0
	for i in _reward_lanterns.size():
		_reward_lanterns[i].light_energy = (2.2 + 0.35 * sin(t * 3.1 + i * 1.3)) * streak_boost

	for i in _reward_motes.size():
		var m := _reward_motes[i]
		var u := fposmod(i * 0.193 + t * (0.05 + (i % 5) * 0.012), 1.0)
		m.position = Vector3(-4.5 + fposmod(i * 1.17, 9.0) + sin(t + i) * 0.22, -0.2 + u * 4.4, -3.5 + fposmod(i * 0.83, 5.0))
		m.scale = Vector3.ONE * (0.6 + 0.6 * sin(u * PI))
		m.visible = not calm


func _update_end(d: Node2D, t: float, calm: bool) -> void:
	var won: bool = d.screen == "won"
	var daybreak: float = d._step(0.0, 1.75) if won else 0.0
	_shader_mat.set_shader_parameter("dawn_mix", daybreak)

	# Crossfade live 3D sky from midnight velvet-indigo to blazing golden-coral dawn!
	_env.background_color = Color("0c081a").lerp(Color("451d2e"), daybreak)
	_env.ambient_light_color = Color("3c3366").lerp(Color("ffb066"), daybreak)
	_env.ambient_light_energy = lerpf(0.55, 0.95, daybreak)

	_end_moon.visible = daybreak < 0.85
	_end_moon.position.y = lerpf(3.7, 5.6, daybreak)
	_end_sun.visible = daybreak > 0.05
	_end_sun.position.y = lerpf(-1.6, 2.35, daybreak)
	_end_key.light_color = Color("9ab0e6").lerp(Color("ffba52"), daybreak)
	_end_key.light_energy = lerpf(1.4, 3.2, daybreak)

	# Animate 3D Voxel Raven Win/Lose performance!
	var prog := 1.0 if calm else clampf(d.elapsed / 0.85, 0.0, 1.0)
	var torso: Node3D = _end_raven.torso
	var head: Node3D = _end_raven.head
	var jaw: Node3D = _end_raven.jaw
	var hat: Node3D = _end_raven.hat
	var arm: Node3D = _end_raven.arm
	if won:
		var cheer := smoothstep(0.0, 1.0, prog)
		if torso:
			torso.position.y = _end_raven.torso_y + cheer * 0.08 + sin(t * 3.0) * 0.03
		if head:
			head.rotation = Vector3(-0.14 * cheer, sin(t * 1.4) * 0.12, 0.10 * cheer)
		if jaw:
			jaw.rotation = Vector3(0.0, 0.0, -0.22 * cheer)
		if hat:
			hat.rotation = _end_raven.hat_rot + Vector3(0.0, 0.0, -0.18 * cheer)
		if arm:
			arm.rotation = Vector3(0.0, 0.0, 0.38 * cheer + sin(t * 3.5) * 0.08)
	else:
		var slump := smoothstep(0.0, 1.0, prog)
		if torso:
			torso.position.y = _end_raven.torso_y - slump * 0.14
		if head:
			head.rotation = Vector3(0.24 * slump, 0.0, -0.18 * slump)
		if jaw:
			jaw.rotation = Vector3.ZERO
		if hat:
			hat.rotation = _end_raven.hat_rot + Vector3(0.14 * slump, 0.0, 0.16 * slump)
		if arm:
			arm.rotation = Vector3(0.0, 0.0, -0.22 * slump)

	# Six Silent Constellations glowing above the Ending Skyline (persist into Dawn when all 6 awake!)
	var all_awake: bool = d.stars.size() >= Epiphany.ORDER.size()
	for i in mini(_end_stars.size(), Epiphany.ORDER.size()):
		var awake: bool = d.stars.has(Epiphany.ORDER[i])
		var st := _end_stars[i]
		st.visible = awake and (not won or all_awake or daybreak < 0.78)
		if st.visible:
			var pulse := 1.0 + (0.16 * sin(t * 2.1 + i * 1.4) if not calm else 0.0)
			st.scale = Vector3.ONE * (pulse * (1.25 if all_awake else 1.0))
			_end_star_mats[i].emission_energy_multiplier = (3.0 if all_awake else 2.2) * pulse

	# Rain streaks on loss, serene ascending dawn-light motes on victory!
	for i in _end_rain.size():
		var r := _end_rain[i]
		r.visible = not calm and daybreak < 0.7
		if r.visible:
			var u := fposmod(i * 0.173 + t * (0.95 + (i % 4) * 0.18), 1.0)
			r.position = Vector3(-3.0 + fposmod(i * 1.31, 8.2) - u * 1.6, 4.6 - u * 5.8, -1.5 + fposmod(i * 0.77, 4.0))

	for i in _end_confetti.size():
		var cf := _end_confetti[i]
		cf.visible = not calm and won and daybreak > 0.20
		if cf.visible:
			var u := fposmod(i * 0.211 + t * (0.045 + (i % 3) * 0.012), 1.0)
			cf.position = Vector3(-1.4 + fposmod(i * 1.43, 5.8) + sin(t * 0.9 + i) * 0.22, -0.3 + u * 4.5, -1.2 + fposmod(i * 0.63, 3.0))
			var sc := 0.55 + 0.65 * sin(u * PI)
			cf.scale = Vector3.ONE * sc
