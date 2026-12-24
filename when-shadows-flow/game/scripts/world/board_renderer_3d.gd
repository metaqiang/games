class_name BoardRenderer3D
extends Node3D

## High-craft 3D Stylized Diorama Renderer for any puzzle layer (0 = Outer Island, 1 = Golden Courtyard).
## Reused for BOTH the full-resolution Main 3D Stage AND the live 3D Picture-in-Picture Outer Map!
## Supports:
## - Beveled terraced basalt tiles (z=0/1/2), mineral trim, teal water-dyed ripples, reflective ice slabs
## - Blender 5.3 GLB entities (SpringBud, WaterCrystal, FireCube, BasaltRock, BrassBomb, MirrorGem, PortalRing)
## - Custom shaders (water refraction, ember glow, ice reflections, portal vortex, shadow rune sockets)
## - Real-time smooth animation poses (walk/hop, push, downhill drop, ice glide + skate wake, portal warp,
##   water wave splashes, shadow beams & portal-shadow relay arcs, mirror reflection ghost + dashed beam,
##   3x3 bomb blast shockwave & rock shatter, Golden Courtyard walls/gates/mini-outside-preview/drive arrows)
## - Crisp 3D Hover reticle, Ice glide landing preview, and Bomb 3x3 blast radius highlight!

const ELEV_STEP: float = 0.72

var layer_index: int = 0
var is_miniature: bool = false

# Loaded Blender GLB packed scenes & shaders (const preloads — zero exit leaks)
const _scn_bud: PackedScene = preload("res://assets/models/spring_bud.glb")
const _scn_water: PackedScene = preload("res://assets/models/water_crystal.glb")
const _scn_fire: PackedScene = preload("res://assets/models/fire_cube.glb")
const _scn_rock: PackedScene = preload("res://assets/models/basalt_rock.glb")
const _scn_bomb: PackedScene = preload("res://assets/models/brass_bomb.glb")
const _scn_mirror: PackedScene = preload("res://assets/models/mirror_gem.glb")
const _scn_portal: PackedScene = preload("res://assets/models/portal_ring.glb")
const _sh_water: Shader = preload("res://shaders/water_crystal.gdshader")
const _sh_fire: Shader = preload("res://shaders/fire_ember.gdshader")
const _sh_ice: Shader = preload("res://shaders/ice_tile.gdshader")
const _sh_portal: Shader = preload("res://shaders/portal_vortex.gdshader")
const _sh_shadow: Shader = preload("res://shaders/shadow_socket.gdshader")
const _sh_outline: Shader = preload("res://shaders/ink_outline.gdshader")

var terrain_root: Node3D
var courtyard_root: Node3D
var pieces_root: Node3D
var shadows_root: Node3D
var fx_root: Node3D
var overlay_root: Node3D

var _state: Dictionary = {}
var _island_idx: int = 0
var _tile_nodes: Dictionary = {}        # cell_i -> {top_mat, dye_ring, ice_mat, pos}
var _portal_mats: Dictionary = {}       # cell_i -> ShaderMaterial
var _portal_nodes: Dictionary = {}      # cell_i -> Node3D
var _piece_nodes: Dictionary = {}       # key -> Node3D
var _bud_node: Node3D
var _bud_leaf_l: Node3D
var _bud_leaf_r: Node3D
var _water_node: Node3D
var _water_mat: ShaderMaterial
var _gold_node: Node3D
var _gold_inner_fire_dot: MeshInstance3D
var _gold_inner_water_dot: MeshInstance3D
var _bomb_node: Node3D
var _mirror_node: Node3D
var _mirror_ghost: Node3D
var _mirror_beam_a: MeshInstance3D
var _mirror_beam_b: MeshInstance3D
var _hover_mesh: MeshInstance3D
var _fire_nodes: Dictionary = {}        # cell_i -> {node, mat}
var _rock_nodes: Dictionary = {}        # cell_i -> Node3D
var _shadow_pool: Array[MeshInstance3D] = []
var _beam_pool: Array[MeshInstance3D] = []
var _wave_pool: Array[MeshInstance3D] = []
var _preview_markers: Array[Node3D] = []
var _courtyard_sill_markers: Array[Node3D] = []
var _drive_arrows: Dictionary = {}      # dir_d -> Node3D
var _courtyard_walls: Dictionary = {}   # dir_d -> Node3D

var _hover_cell: int = -999
var _clock: float = 0.0
var _anim_info: Dictionary = {}
var _anim_t: float = 1.0
var _is_win: bool = false
var _last_facing_yaw: float = 0.0
var _current_facing_yaw: float = 0.0


func _ready() -> void:
	terrain_root = _make_child("TerrainRoot")
	courtyard_root = _make_child("CourtyardRoot")
	shadows_root = _make_child("ShadowsRoot")
	pieces_root = _make_child("PiecesRoot")
	fx_root = _make_child("FxRoot")
	overlay_root = _make_child("OverlayRoot")

	_build_hover_reticle()


func _make_child(n: String) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = n
	add_child(node)
	return node


func _clear_node(n: Node) -> void:
	for ch in n.get_children():
		ch.queue_free()


func cell_to_local(m: Dictionary, cell_i: int, elev_override: float = -999.0) -> Vector3:
	var w: int = int(m["w"])
	var h: int = int(m["h"])
	var gx: float = float(cell_i % w) - float(w - 1) * 0.5
	@warning_ignore("integer_division")
	var gz: float = float(cell_i / w) - float(h - 1) * 0.5
	var z_val: float = float(m["z"][cell_i]) if elev_override < -900.0 else elev_override
	return Vector3(gx, z_val * ELEV_STEP, gz)


func pick_cell_from_ray(ray_origin: Vector3, ray_dir: Vector3) -> int:
	if _state.is_empty():
		return -999
	var worlds: Array = _state["worlds"]
	if layer_index >= worlds.size():
		return -999
	var m: Dictionary = worlds[layer_index]
	var w: int = int(m["w"])
	var h: int = int(m["h"])
	var c: Array = m["c"]

	# Check elevated planes from highest (2) down to lowest (0) so taller ledges occlude lower ones accurately
	var best_cell: int = -999
	var best_dist: float = INF
	for z_lvl in [2, 1, 0]:
		var plane_y: float = float(z_lvl) * ELEV_STEP
		if absf(ray_dir.y) < 0.0001:
			continue
		var t: float = (plane_y - ray_origin.y) / ray_dir.y
		if t <= 0.0 or t >= best_dist:
			continue
		var hit: Vector3 = ray_origin + ray_dir * t
		var local_hit: Vector3 = to_local(hit)
		var gx: int = int(round(local_hit.x + float(w - 1) * 0.5))
		var gz: int = int(round(local_hit.z + float(h - 1) * 0.5))
		if gx >= 0 and gx < w and gz >= 0 and gz < h:
			var idx: int = gz * w + gx
			if int(c[idx]) != -2 and int(m["z"][idx]) == z_lvl:
				best_cell = idx
				best_dist = t
	if best_cell != -999:
		return best_cell

	# Check Golden Courtyard door sills & drive arrows on layer 1
	if layer_index == 1 and absf(ray_dir.y) > 0.0001:
		var t0: float = (0.05 - ray_origin.y) / ray_dir.y
		if t0 > 0.0:
			var local_h: Vector3 = to_local(ray_origin + ray_dir * t0)
			for d_idx in range((_state["doors"] as Array).size()):
				var d: int = int(_state["doors"][d_idx])
				var sill_pos: Vector3 = Vector3(float(PuzzleEngine.DX[d]) * (float(w) * 0.5 + 0.45), 0.05, float(PuzzleEngine.DY[d]) * (float(h) * 0.5 + 0.45))
				if local_h.distance_to(sill_pos) < 0.55:
					return -1 - d_idx
			if bool(_state["drive"]):
				for d in range(4):
					if not (_state["gates"] as Dictionary).has(d):
						var arr_pos: Vector3 = Vector3(float(PuzzleEngine.DX[d]) * (float(w) * 0.5 + 0.55), 0.05, float(PuzzleEngine.DY[d]) * (float(h) * 0.5 + 0.55))
						if local_h.distance_to(arr_pos) < 0.52:
							return -10 - d
	return -999


func set_hover_cell(cell_i: int) -> void:
	_hover_cell = cell_i
	_update_hover_visual()


func rebuild_for_level(state: Dictionary, island_idx: int) -> void:
	_state = state
	_island_idx = island_idx
	_anim_info = {}
	_anim_t = 1.0
	_is_win = false
	_hover_cell = -999

	_clear_node(terrain_root)
	_clear_node(courtyard_root)
	_clear_node(pieces_root)
	_clear_node(shadows_root)
	_clear_node(fx_root)
	_clear_node(overlay_root)
	_tile_nodes.clear()
	_portal_mats.clear()
	_portal_nodes.clear()
	_fire_nodes.clear()
	_rock_nodes.clear()
	_shadow_pool.clear()
	_beam_pool.clear()
	_wave_pool.clear()
	_preview_markers.clear()
	_courtyard_sill_markers.clear()
	_drive_arrows.clear()
	_courtyard_walls.clear()
	_bud_node = null
	_water_node = null
	_gold_node = null
	_bomb_node = null
	_mirror_node = null
	_mirror_ghost = null

	var worlds: Array = state["worlds"]
	if layer_index >= worlds.size():
		visible = false
		return
	visible = true

	var m: Dictionary = worlds[layer_index]
	_build_terrain(m)
	if layer_index == 1:
		_build_courtyard_frame(m, state)
	_build_persistent_pieces(m, state)
	_build_fx_pools()
	sync_state(state, {}, 1.0, false)


func _build_terrain(m: Dictionary) -> void:
	var isl: Dictionary = GameData.get_island(_island_idx)
	var grotto: Array = isl.get("grotto", ["#091028", "#154459", "#36d7c0", "#8affd0", "#edbb6f"])
	var c_min1: Color = Color(String(grotto[1]))
	var c_min2: Color = Color(String(grotto[2]))
	var c_min3: Color = Color(String(grotto[3]))

	var shelf_cols: Array[Color] = [
		Color("#353d63").lerp(c_min2, 0.24),
		Color("#65799b").lerp(c_min2, 0.22),
		Color("#adbed9").lerp(c_min3, 0.20)
	]
	var cliff_mat: StandardMaterial3D = StandardMaterial3D.new()
	cliff_mat.albedo_color = Color("#242b52").lerp(c_min1, 0.35)
	cliff_mat.roughness = 0.78

	var trim_mat: StandardMaterial3D = StandardMaterial3D.new()
	trim_mat.albedo_color = c_min2.lerp(c_min3, 0.35)
	trim_mat.roughness = 0.45

	var inner_floor_col: Color = Color("#cfa761")
	var inner_block_mat: StandardMaterial3D = StandardMaterial3D.new()
	inner_block_mat.albedo_color = Color("#704229")
	inner_block_mat.roughness = 0.55
	inner_block_mat.metallic = 0.25

	var c: Array = m["c"]
	var z_arr: Array = m["z"]
	var ice_arr: Array = m["ice"]
	var portals: Array = m["portals"]

	var top_box: BoxMesh = BoxMesh.new()
	top_box.size = Vector3(0.96, 0.14, 0.96)
	var ripple_mesh: TorusMesh = TorusMesh.new()
	ripple_mesh.inner_radius = 0.22
	ripple_mesh.outer_radius = 0.265
	ripple_mesh.rings = 18
	ripple_mesh.ring_segments = 6

	for i in range(c.size()):
		if int(c[i]) == -2:
			# Inside Golden Courtyard, fill solid '#' cells with warm recessed bronze masonry blocks!
			if layer_index == 1:
				var wall_pos: Vector3 = cell_to_local(m, i, 0.0)
				var wall_blk: MeshInstance3D = MeshInstance3D.new()
				var wb: BoxMesh = BoxMesh.new()
				wb.size = Vector3(0.95, 0.52, 0.95)
				wall_blk.mesh = wb
				wall_blk.position = Vector3(wall_pos.x, 0.18, wall_pos.z)
				wall_blk.material_override = inner_block_mat
				terrain_root.add_child(wall_blk)
			continue
		var elev: int = int(z_arr[i])
		var pos: Vector3 = cell_to_local(m, i)
		var is_ice: bool = not ice_arr.is_empty() and bool(ice_arr[i])

		# Solid basalt plinth column extending below the island
		var col_h: float = 0.65 + float(elev) * ELEV_STEP
		var plinth: MeshInstance3D = MeshInstance3D.new()
		var p_box: BoxMesh = BoxMesh.new()
		p_box.size = Vector3(0.955, col_h, 0.955)
		plinth.mesh = p_box
		plinth.position = Vector3(pos.x, pos.y - col_h * 0.5 - 0.08, pos.z)
		plinth.material_override = cliff_mat
		terrain_root.add_child(plinth)

		# Mineral strata collar rim right below the tile top
		if layer_index == 0:
			var collar: MeshInstance3D = MeshInstance3D.new()
			var c_box: BoxMesh = BoxMesh.new()
			c_box.size = Vector3(0.975, 0.065, 0.975)
			collar.mesh = c_box
			collar.position = Vector3(pos.x, pos.y - 0.10, pos.z)
			collar.material_override = trim_mat
			terrain_root.add_child(collar)

		# Tile surface slab
		var slab: MeshInstance3D = MeshInstance3D.new()
		slab.mesh = top_box
		slab.position = Vector3(pos.x, pos.y - 0.07, pos.z)

		var top_mat: StandardMaterial3D = null
		var ice_mat: ShaderMaterial = null
		if is_ice:
			ice_mat = ShaderMaterial.new()
			ice_mat.shader = _sh_ice
			slab.material_override = ice_mat
		else:
			top_mat = StandardMaterial3D.new()
			top_mat.albedo_color = inner_floor_col if layer_index == 1 else shelf_cols[clampi(elev, 0, 2)]
			top_mat.roughness = 0.52 if layer_index == 0 else 0.44
			slab.material_override = top_mat
		terrain_root.add_child(slab)

		# Teal water-dye ripple decal (delicate jewel shimmer, never overpowering pieces!)
		var dye_ring: MeshInstance3D = MeshInstance3D.new()
		dye_ring.mesh = ripple_mesh
		dye_ring.scale = Vector3(1.0, 0.20, 1.0)
		dye_ring.position = Vector3(pos.x, pos.y + 0.012, pos.z)
		var r_mat: StandardMaterial3D = StandardMaterial3D.new()
		r_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		r_mat.albedo_color = Color(0.82, 1.0, 0.96, 0.52)
		r_mat.emission_enabled = true
		r_mat.emission = Color("#6ce8d6")
		r_mat.emission_energy_multiplier = 0.28
		dye_ring.material_override = r_mat
		dye_ring.visible = false
		terrain_root.add_child(dye_ring)

		_tile_nodes[i] = {
			"top_mat": top_mat,
			"ice_mat": ice_mat,
			"base_col": inner_floor_col if layer_index == 1 else shelf_cols[clampi(elev, 0, 2)],
			"dye_ring": dye_ring,
			"pos": pos
		}

		# Portal ring pedestal + animated vortex disc
		if portals.has(i):
			var p_root: Node3D = Node3D.new()
			p_root.position = Vector3(pos.x, pos.y + 0.005, pos.z)
			if _scn_portal != null:
				p_root.add_child(_scn_portal.instantiate())
			var disc: MeshInstance3D = MeshInstance3D.new()
			var plane: PlaneMesh = PlaneMesh.new()
			plane.size = Vector2(0.76, 0.76)
			disc.mesh = plane
			disc.position = Vector3(0.0, 0.048, 0.0)
			var pmat: ShaderMaterial = ShaderMaterial.new()
			pmat.shader = _sh_portal
			disc.material_override = pmat
			p_root.add_child(disc)
			terrain_root.add_child(p_root)
			_portal_mats[i] = pmat
			_portal_nodes[i] = p_root


func _build_courtyard_frame(m: Dictionary, state: Dictionary) -> void:
	# Ornate brass perimeter frame around layer 1 courtyard with open golden door sills & drive arrows
	var w: float = float(m["w"])
	var h: float = float(m["h"])
	var brass_mat: StandardMaterial3D = StandardMaterial3D.new()
	brass_mat.albedo_color = Color("#b87b2d")
	brass_mat.metallic = 0.58
	brass_mat.roughness = 0.38
	brass_mat.emission_enabled = true
	brass_mat.emission = Color("#6e3d12")
	brass_mat.emission_energy_multiplier = 0.08

	var sill_mat: StandardMaterial3D = StandardMaterial3D.new()
	sill_mat.albedo_color = Color("#dfb665")
	sill_mat.roughness = 0.44
	sill_mat.emission_enabled = true
	sill_mat.emission = Color("#b88232")
	sill_mat.emission_energy_multiplier = 0.12

	var gates: Dictionary = state["gates"]
	var wall_t: float = 0.24
	var wall_h: float = 0.56

	for d in range(4):
		var wall_group: Node3D = Node3D.new()
		courtyard_root.add_child(wall_group)
		_courtyard_walls[d] = wall_group
		var is_horiz: bool = (d == 0 or d == 2)
		var span: float = w if is_horiz else h
		var dist: float = (h * 0.5 if is_horiz else w * 0.5) + wall_t * 0.5
		var open_door: bool = gates.has(d)

		if not open_door:
			var mi: MeshInstance3D = MeshInstance3D.new()
			var bx: BoxMesh = BoxMesh.new()
			bx.size = Vector3(span + wall_t * 2.0, wall_h, wall_t) if is_horiz else Vector3(wall_t, wall_h, span + wall_t * 2.0)
			mi.mesh = bx
			mi.position = Vector3(float(PuzzleEngine.DX[d]) * dist, wall_h * 0.5 - 0.08, float(PuzzleEngine.DY[d]) * dist)
			mi.material_override = brass_mat
			wall_group.add_child(mi)
		else:
			# Split wall with centered 1.0m golden gate doorway + apron sill!
			var seg_len: float = maxf(0.15, (span - 0.92) * 0.5 + wall_t)
			for sgn in [-1.0, 1.0]:
				var mi: MeshInstance3D = MeshInstance3D.new()
				var bx: BoxMesh = BoxMesh.new()
				bx.size = Vector3(seg_len, wall_h, wall_t) if is_horiz else Vector3(wall_t, wall_h, seg_len)
				mi.mesh = bx
				var off_along: float = sgn * (0.46 + seg_len * 0.5)
				mi.position = Vector3(off_along, wall_h * 0.5 - 0.08, float(PuzzleEngine.DY[d]) * dist) if is_horiz else Vector3(float(PuzzleEngine.DX[d]) * dist, wall_h * 0.5 - 0.08, off_along)
				mi.material_override = brass_mat
				wall_group.add_child(mi)

			# Golden gate apron sill sticking outward
			var sill: MeshInstance3D = MeshInstance3D.new()
			var sb: BoxMesh = BoxMesh.new()
			sb.size = Vector3(0.90, 0.12, 0.74) if is_horiz else Vector3(0.74, 0.12, 0.90)
			sill.mesh = sb
			sill.position = Vector3(float(PuzzleEngine.DX[d]) * (dist + 0.25), -0.06, float(PuzzleEngine.DY[d]) * (dist + 0.25))
			sill.material_override = sill_mat
			courtyard_root.add_child(sill)

			# Dynamic outside-neighbor miniature preview marker
			var marker_root: Node3D = Node3D.new()
			marker_root.name = "DoorPreview_%d" % d
			marker_root.set_meta("dir", d)
			marker_root.position = Vector3(float(PuzzleEngine.DX[d]) * (dist + 0.42), 0.04, float(PuzzleEngine.DY[d]) * (dist + 0.42))
			courtyard_root.add_child(marker_root)
			_courtyard_sill_markers.append(marker_root)

		# Drivable golden courtyard arrow handles on solid walls
		if bool(state["drive"]) and not open_door:
			var arr_root: Node3D = Node3D.new()
			arr_root.position = Vector3(float(PuzzleEngine.DX[d]) * (dist + 0.42), 0.52, float(PuzzleEngine.DY[d]) * (dist + 0.42))
			var chevron: MeshInstance3D = MeshInstance3D.new()
			var pr: PrismMesh = PrismMesh.new()
			pr.size = Vector3(0.50, 0.46, 0.14)
			chevron.mesh = pr
			chevron.rotation_degrees = Vector3(90.0, _dir_to_deg(d), 0.0)
			var am: StandardMaterial3D = StandardMaterial3D.new()
			am.albedo_color = Color("#ffcf54")
			am.roughness = 0.28
			am.metallic = 0.45
			am.emission_enabled = true
			am.emission = Color("#f0a42e")
			am.emission_energy_multiplier = 0.62
			chevron.material_override = am
			arr_root.add_child(chevron)
			courtyard_root.add_child(arr_root)
			_drive_arrows[d] = arr_root


func _dir_to_deg(d: int) -> float:
	match d:
		0: return 180.0
		1: return 90.0
		2: return 0.0
		3: return -90.0
	return 0.0


func _apply_storybook_outline(root_node: Node, width: float = 0.017) -> void:
	var out_mat: ShaderMaterial = ShaderMaterial.new()
	out_mat.shader = _sh_outline
	out_mat.set_shader_parameter("outline_color", Color("#112138"))
	out_mat.set_shader_parameter("outline_width", width)
	for ch in root_node.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = ch as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		# Skip tiny eye shines / spark tips / internal core so outlines stay crisp!
		var nm: String = mi.name
		if nm.begins_with("Shine") or nm.begins_with("Blush") or nm.begins_with("Eye") or nm == "CrystalCore" or nm == "SparkCore" or nm.begins_with("Droplet") or nm.begins_with("Flame"):
			continue
		if mi.material_override != null:
			var dup_ov: Material = mi.material_override.duplicate()
			dup_ov.next_pass = out_mat
			mi.material_override = dup_ov
		else:
			var surf_c: int = mi.mesh.get_surface_count()
			for s_i in range(surf_c):
				var sm: Material = mi.get_active_material(s_i)
				if sm != null:
					var dup_m: Material = sm.duplicate()
					dup_m.next_pass = out_mat
					mi.set_surface_override_material(s_i, dup_m)


func _build_persistent_pieces(m: Dictionary, state: Dictionary) -> void:
	# 1. SpringBud Hero
	_bud_node = Node3D.new()
	_bud_node.name = "SpringBud"
	if _scn_bud != null:
		var inst: Node = _scn_bud.instantiate()
		_bud_node.add_child(inst)
		_apply_storybook_outline(inst, 0.015)
		_bud_leaf_l = inst.find_child("LeafL", true, false) as Node3D
		_bud_leaf_r = inst.find_child("LeafR", true, false) as Node3D
	pieces_root.add_child(_bud_node)

	# 2. Water Crystal
	_water_node = Node3D.new()
	_water_node.name = "WaterCrystal"
	if _scn_water != null:
		var winst: Node = _scn_water.instantiate()
		_water_node.add_child(winst)
		var shell: MeshInstance3D = winst.find_child("CrystalShell", true, false) as MeshInstance3D
		if shell != null:
			_water_mat = ShaderMaterial.new()
			_water_mat.shader = _sh_water
			shell.material_override = _water_mat
		_apply_storybook_outline(winst, 0.017)
	pieces_root.add_child(_water_node)

	# 3. Bomb
	_bomb_node = Node3D.new()
	_bomb_node.name = "BrassBomb"
	if _scn_bomb != null:
		var binst: Node = _scn_bomb.instantiate()
		_bomb_node.add_child(binst)
		_apply_storybook_outline(binst, 0.016)
	pieces_root.add_child(_bomb_node)

	# 4. Golden Courtyard outer miniature cube (on layer 0)
	if layer_index == 0 and (state["worlds"] as Array).size() > 1:
		_gold_node = _create_golden_box_visual(state)
		pieces_root.add_child(_gold_node)

	# 5. Mirror Gem & Ghost Reflection + Dashed Mirror Beam (on layer 0)
	if layer_index == 0 and int(m["mirror"]) >= 0:
		_mirror_node = Node3D.new()
		_mirror_node.name = "MirrorGem"
		if _scn_mirror != null:
			_mirror_node.add_child(_scn_mirror.instantiate())
		pieces_root.add_child(_mirror_node)

		_mirror_ghost = Node3D.new()
		_mirror_ghost.name = "MirrorGhost"
		if _scn_water != null:
			var ginst: Node = _scn_water.instantiate()
			_mirror_ghost.add_child(ginst)
			var gmat: StandardMaterial3D = StandardMaterial3D.new()
			gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			gmat.albedo_color = Color(0.44, 0.88, 0.96, 0.42)
			gmat.emission_enabled = true
			gmat.emission = Color("#74c8ff")
			gmat.emission_energy_multiplier = 0.52
			for ch in ginst.find_children("*", "MeshInstance3D", true, false):
				(ch as MeshInstance3D).material_override = gmat
		pieces_root.add_child(_mirror_ghost)

		var bm: StandardMaterial3D = StandardMaterial3D.new()
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.albedo_color = Color("#d8ccff")
		bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mirror_beam_a = _make_beam_rod(bm)
		_mirror_beam_b = _make_beam_rod(bm)
		fx_root.add_child(_mirror_beam_a)
		fx_root.add_child(_mirror_beam_b)


func _create_golden_box_visual(state: Dictionary) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "GoldenCourtyardCube"

	var brass: StandardMaterial3D = StandardMaterial3D.new()
	brass.albedo_color = Color("#f0b548")
	brass.metallic = 0.72
	brass.roughness = 0.28
	brass.emission_enabled = true
	brass.emission = Color("#c4751c")
	brass.emission_energy_multiplier = 0.25

	var floor_m: StandardMaterial3D = StandardMaterial3D.new()
	floor_m.albedo_color = Color("#f5d48c")
	floor_m.roughness = 0.42

	# Recessed warm floor inside the miniature brass box
	var base: MeshInstance3D = MeshInstance3D.new()
	var bb: BoxMesh = BoxMesh.new()
	bb.size = Vector3(0.86, 0.14, 0.86)
	base.mesh = bb
	base.position = Vector3(0.0, 0.07, 0.0)
	base.material_override = floor_m
	root.add_child(base)

	var gates: Dictionary = state["gates"]
	for d in range(4):
		var is_h: bool = (d == 0 or d == 2)
		var open: bool = gates.has(d)
		if not open:
			var w_mesh: MeshInstance3D = MeshInstance3D.new()
			var wb: BoxMesh = BoxMesh.new()
			wb.size = Vector3(0.90, 0.44, 0.12) if is_h else Vector3(0.12, 0.44, 0.90)
			w_mesh.mesh = wb
			w_mesh.position = Vector3(float(PuzzleEngine.DX[d]) * 0.39, 0.22, float(PuzzleEngine.DY[d]) * 0.39)
			w_mesh.material_override = brass
			root.add_child(w_mesh)
		else:
			for sgn in [-1.0, 1.0]:
				var post: MeshInstance3D = MeshInstance3D.new()
				var pb: BoxMesh = BoxMesh.new()
				pb.size = Vector3(0.24, 0.44, 0.12) if is_h else Vector3(0.12, 0.44, 0.24)
				post.mesh = pb
				post.position = Vector3(sgn * 0.33, 0.22, float(PuzzleEngine.DY[d]) * 0.39) if is_h else Vector3(float(PuzzleEngine.DX[d]) * 0.39, 0.22, sgn * 0.33)
				post.material_override = brass
				root.add_child(post)
			# Glowing golden threshold strip on open door side
			var thr: MeshInstance3D = MeshInstance3D.new()
			var tb: BoxMesh = BoxMesh.new()
			tb.size = Vector3(0.42, 0.06, 0.18) if is_h else Vector3(0.18, 0.06, 0.42)
			thr.mesh = tb
			thr.position = Vector3(float(PuzzleEngine.DX[d]) * 0.42, 0.05, float(PuzzleEngine.DY[d]) * 0.42)
			var tm: StandardMaterial3D = StandardMaterial3D.new()
			tm.albedo_color = Color("#fff3b0")
			tm.emission_enabled = true
			tm.emission = Color("#ffe066")
			tm.emission_energy_multiplier = 1.15
			thr.material_override = tm
			root.add_child(thr)

	# Miniature live status crystal/fire jewels inside the brass courtyard cube!
	var f_dot: MeshInstance3D = MeshInstance3D.new()
	var fb: BoxMesh = BoxMesh.new()
	fb.size = Vector3(0.22, 0.22, 0.22)
	f_dot.mesh = fb
	f_dot.position = Vector3(-0.14, 0.24, -0.10)
	var fm: StandardMaterial3D = StandardMaterial3D.new()
	fm.albedo_color = Color("#ff5e47")
	fm.emission_enabled = true
	fm.emission = Color("#ff7340")
	fm.emission_energy_multiplier = 1.2
	f_dot.material_override = fm
	root.add_child(f_dot)
	_gold_inner_fire_dot = f_dot

	var w_dot: MeshInstance3D = MeshInstance3D.new()
	w_dot.mesh = fb
	w_dot.position = Vector3(0.14, 0.24, 0.10)
	var wm: StandardMaterial3D = StandardMaterial3D.new()
	wm.albedo_color = Color("#3cf0e0")
	wm.emission_enabled = true
	wm.emission = Color("#54fff0")
	wm.emission_energy_multiplier = 1.2
	w_dot.material_override = wm
	root.add_child(w_dot)
	_gold_inner_water_dot = w_dot

	return root


func _make_beam_rod(mat: Material) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 0.045
	cyl.bottom_radius = 0.045
	cyl.height = 1.0
	cyl.radial_segments = 8
	mi.mesh = cyl
	mi.material_override = mat
	mi.visible = false
	return mi


func _build_fx_pools() -> void:
	# Shadow socket decal pool
	var quad: PlaneMesh = PlaneMesh.new()
	quad.size = Vector2(0.92, 0.92)
	for _i in range(24):
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = quad
		var sm: ShaderMaterial = ShaderMaterial.new()
		sm.shader = _sh_shadow
		mi.material_override = sm
		mi.visible = false
		shadows_root.add_child(mi)
		_shadow_pool.append(mi)

	# Connecting moonlight/water energy beam pool
	for _i in range(20):
		var bmat: StandardMaterial3D = StandardMaterial3D.new()
		bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bmat.albedo_color = Color(0.45, 0.98, 0.92, 0.72)
		var rod: MeshInstance3D = _make_beam_rod(bmat)
		fx_root.add_child(rod)
		_beam_pool.append(rod)

	# Water splash / blast shockwave ring pool
	var tor: TorusMesh = TorusMesh.new()
	tor.inner_radius = 0.36
	tor.outer_radius = 0.50
	tor.rings = 24
	tor.ring_segments = 8
	for _i in range(18):
		var ring: MeshInstance3D = MeshInstance3D.new()
		ring.mesh = tor
		var rm: StandardMaterial3D = StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.albedo_color = Color(0.55, 1.0, 0.94, 0.85)
		ring.material_override = rm
		ring.visible = false
		fx_root.add_child(ring)
		_wave_pool.append(ring)


func _build_hover_reticle() -> void:
	_hover_mesh = MeshInstance3D.new()
	var frame: BoxMesh = BoxMesh.new()
	frame.size = Vector3(0.98, 0.04, 0.98)
	_hover_mesh.mesh = frame
	var hm: StandardMaterial3D = StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.albedo_color = Color(0.68, 0.98, 0.96, 0.36)
	_hover_mesh.material_override = hm
	_hover_mesh.visible = false
	add_child(_hover_mesh)


func _update_hover_visual() -> void:
	if _hover_mesh == null or _state.is_empty():
		return
	if _hover_cell >= 0 and _tile_nodes.has(_hover_cell) and _anim_info.is_empty() and not _is_win:
		var pos: Vector3 = _tile_nodes[_hover_cell]["pos"]
		_hover_mesh.position = pos + Vector3(0.0, 0.025, 0.0)
		_hover_mesh.visible = true
	else:
		_hover_mesh.visible = false


func _ensure_fire_node(cell_i: int) -> Dictionary:
	if _fire_nodes.has(cell_i):
		return _fire_nodes[cell_i]
	var holder: Node3D = Node3D.new()
	var fmat: ShaderMaterial = ShaderMaterial.new()
	fmat.shader = _sh_fire
	if _scn_fire != null:
		var finst: Node = _scn_fire.instantiate()
		holder.add_child(finst)
		var body: MeshInstance3D = finst.find_child("FireBody", true, false) as MeshInstance3D
		if body != null:
			body.material_override = fmat
		_apply_storybook_outline(finst, 0.017)
	pieces_root.add_child(holder)
	var rec: Dictionary = {"node": holder, "mat": fmat}
	_fire_nodes[cell_i] = rec
	return rec


func _ensure_rock_node(cell_i: int) -> Node3D:
	if _rock_nodes.has(cell_i):
		return _rock_nodes[cell_i]
	var holder: Node3D = Node3D.new()
	if _scn_rock != null:
		var rinst: Node = _scn_rock.instantiate()
		holder.add_child(rinst)
		_apply_storybook_outline(rinst, 0.018)
	pieces_root.add_child(holder)
	_rock_nodes[cell_i] = holder
	return holder


func sync_state(state: Dictionary, anim_info: Dictionary, anim_t: float, is_win: bool) -> void:
	_state = state
	_anim_info = anim_info
	_anim_t = anim_t
	_is_win = is_win
	if state.is_empty():
		return
	var worlds: Array = state["worlds"]
	if layer_index >= worlds.size():
		visible = false
		return
	visible = true

	var m: Dictionary = worlds[layer_index]
	var c: Array = m["c"]
	var dye: Array = m["dye"]
	var a_type: String = String(anim_info.get("type", ""))
	var is_step: bool = a_type in ["walk", "push", "slide", "enter", "leave", "load", "unload", "drive", "blast"]
	var before_state: Dictionary = anim_info.get("before", state)
	var before_m: Dictionary = before_state["worlds"][layer_index] if layer_index < (before_state["worlds"] as Array).size() else m
	var ease_t: float = anim_t * anim_t * (3.0 - 2.0 * anim_t)

	# 1. Update floor dye & ice states
	for cell_i in _tile_nodes.keys():
		var td: Dictionary = _tile_nodes[cell_i]
		var is_dyed: bool = bool(dye[cell_i])
		var ring: MeshInstance3D = td["dye_ring"]
		ring.visible = is_dyed and int(c[cell_i]) <= 0 and cell_i != int(m["b"]) and cell_i != int(m["gold"])
		if td["ice_mat"] != null:
			(td["ice_mat"] as ShaderMaterial).set_shader_parameter("is_dyed", 1.0 if is_dyed else 0.0)
		elif td["top_mat"] != null:
			var tmat: StandardMaterial3D = td["top_mat"]
			var base_c: Color = td["base_col"]
			tmat.albedo_color = Color("#2e9c98") if is_dyed else base_c
			tmat.emission_enabled = is_dyed
			if is_dyed:
				tmat.emission = Color("#238c88")
				tmat.emission_energy_multiplier = 0.14

	# 2. Update Portal vortex states (dormant / active / warp flash)
	var warping: bool = (a_type == "warp" and layer_index == 0)
	var warp_flash: float = sin(anim_t * PI) if warping else 0.0
	for p_cell in _portal_mats.keys():
		var pmat: ShaderMaterial = _portal_mats[p_cell]
		var dorm: float = 1.0 if PuzzleEngine.portal_dormant(m, int(p_cell)) else 0.0
		pmat.set_shader_parameter("dormant", dorm)
		pmat.set_shader_parameter("flash", warp_flash)
		pmat.set_shader_parameter("relay_glow", 0.0)

	# Helper to interpolate any cell's moving piece position smoothly
	var piece_pos := func(cell_i: int, is_actor: bool) -> Dictionary:
		var dst_p: Vector3 = cell_to_local(m, cell_i)
		var scl: float = 1.0
		if warping:
			var ent: int = int(anim_info.get("entrance", -1))
			var ext: int = int(anim_info.get("exit", -1))
			if cell_i == (ent if anim_t < 0.5 else ext):
				var k: float = clampf((absf(anim_t - 0.5) - 0.05) / 0.40, 0.0, 1.0)
				scl = k * k * (3.0 - 2.0 * k)
				return {"pos": dst_p, "scale": scl}
		if not is_step:
			return {"pos": dst_p, "scale": scl}

		var mv_found: Dictionary = {}
		for mv_v in anim_info.get("moves", []):
			var mv: Dictionary = mv_v
			if int(mv["tl"]) == layer_index and int(mv["to"]) == cell_i:
				mv_found = mv
				break

		var src_i: int = cell_i
		if is_actor and int(before_m["p"]) >= 0:
			src_i = int(before_m["p"])
		elif not mv_found.is_empty() and int(mv_found["l"]) == layer_index:
			src_i = int(mv_found["from"])
		elif not mv_found.is_empty() and int(mv_found["l"]) != layer_index:
			# Crossing golden courtyard gate: emerge cleanly from doorway edge
			var d_mv: int = int(anim_info.get("d", 0))
			var gate_edge: Vector3 = dst_p - Vector3(float(PuzzleEngine.DX[d_mv]), 0.0, float(PuzzleEngine.DY[d_mv])) * 0.75
			var f_cross: float = clampf(anim_t * 2.0 - 0.5, 0.0, 1.0)
			return {"pos": gate_edge.lerp(dst_p, f_cross * f_cross * (3.0 - 2.0 * f_cross)), "scale": lerpf(0.35, 1.0, f_cross)}

		var src_p: Vector3 = cell_to_local(before_m, src_i)
		var pos_lerp: Vector3 = src_p.lerp(dst_p, ease_t)
		var dz: float = src_p.y - dst_p.y
		if absf(dz) > 0.05:
			# Crisp gravity drop off ledge / nimble step-up arc
			var drop_f: float = 1.0 - pow(clampf((anim_t - 0.52) / 0.48, 0.0, 1.0), 2.0) if dz > 0.0 else 1.0 - ease_t
			pos_lerp.y = dst_p.y + dz * drop_f
		return {"pos": pos_lerp, "scale": scl}

	# 3. Position SpringBud Hero
	var p_cell: int = int(m["p"])
	if p_cell >= 0:
		_bud_node.visible = true
		var p_pose: Dictionary = piece_pos.call(p_cell, true)
		var hop: float = 0.0
		if is_step and not bool(GameData.prefs["reduced"]):
			var is_pushing: bool = not (anim_info.get("moves", []) as Array).is_empty()
			hop = sin(PI * anim_t) * (0.09 if is_pushing else 0.24)
			var d_step: int = int(anim_info.get("d", -1))
			if d_step >= 0:
				_last_facing_yaw = atan2(float(PuzzleEngine.DX[d_step]), float(PuzzleEngine.DY[d_step]))
		_bud_node.position = (p_pose["pos"] as Vector3) + Vector3(0.0, hop, 0.0)
		var s_b: float = float(p_pose["scale"])
		_bud_node.scale = Vector3(s_b, s_b, s_b)
	else:
		_bud_node.visible = false

	# 4. Position Water Crystal (supports temporary stack on top of fire lid!)
	var b_cell: int = int(m["b"])
	if b_cell >= 0:
		_water_node.visible = true
		var b_pose: Dictionary = piece_pos.call(b_cell, false)
		var stack_lift: float = 0.85 if int(c[b_cell]) > 0 else 0.0
		_water_node.position = (b_pose["pos"] as Vector3) + Vector3(0.0, stack_lift, 0.0)
		var sb: float = float(b_pose["scale"])
		_water_node.scale = Vector3(sb, sb, sb)
	else:
		_water_node.visible = false

	# 5. Position Bomb
	var bomb_cell: int = int(m["bomb"])
	if bomb_cell >= 0:
		_bomb_node.visible = true
		var bm_pose: Dictionary = piece_pos.call(bomb_cell, false)
		_bomb_node.position = bm_pose["pos"]
		var sbm: float = float(bm_pose["scale"])
		_bomb_node.scale = Vector3(sbm, sbm, sbm)
	elif a_type == "blast" and anim_t < 0.45:
		var bl: Dictionary = anim_info.get("blast", {})
		if int(bl.get("layer", -1)) == layer_index:
			_bomb_node.visible = true
			var fp: Vector3 = cell_to_local(before_m, int(bl["from"]))
			var tp: Vector3 = cell_to_local(before_m, int(bl["target"]))
			var u: float = clampf(anim_t / 0.42, 0.0, 1.0)
			_bomb_node.position = fp.lerp(tp, u * 0.65) + Vector3(0.0, sin(u * PI) * 0.14, 0.0)
			var shrink: float = 1.0 - clampf((u - 0.4) / 0.6, 0.0, 1.0)
			_bomb_node.scale = Vector3(shrink, shrink, shrink)
		else:
			_bomb_node.visible = false
	else:
		_bomb_node.visible = false

	# 6. Position Golden Courtyard outer cube (layer 0)
	if _gold_node != null:
		var g_cell: int = int(m["gold"])
		if g_cell >= 0:
			_gold_node.visible = true
			var g_pose: Dictionary = piece_pos.call(g_cell, false)
			_gold_node.position = g_pose["pos"]
			var sg: float = float(g_pose["scale"])
			_gold_node.scale = Vector3(sg, sg, sg)
			# Reflect live inner fires & water crystal inside the miniature box!
			var inner_m: Dictionary = worlds[1]
			var inner_has_fire: bool = false
			for cv in inner_m["c"]:
				if int(cv) > 0:
					inner_has_fire = true
					break
			_gold_inner_fire_dot.visible = inner_has_fire
			_gold_inner_water_dot.visible = int(inner_m["b"]) >= 0
		else:
			_gold_node.visible = false

	# 7. Position all Fire Cubes (plus quenching animation!)
	var pulse_changes: Dictionary = {}
	if a_type == "pulse":
		var fr: Dictionary = anim_info.get("frame", {})
		if int(fr.get("layer", -1)) == layer_index:
			for ch_v in fr.get("changes", []):
				var ch: Dictionary = ch_v
				pulse_changes[int(ch["i"])] = true

	var active_fires: Dictionary = {}
	for i in range(c.size()):
		if int(c[i]) > 0 or pulse_changes.has(i):
			active_fires[i] = true
			var rec: Dictionary = _ensure_fire_node(i)
			var fnode: Node3D = rec["node"]
			var fmat: ShaderMaterial = rec["mat"]
			fnode.visible = true
			var f_pose: Dictionary = piece_pos.call(i, false)
			fnode.position = f_pose["pos"]
			var sf: float = float(f_pose["scale"])
			if pulse_changes.has(i):
				var qt: float = clampf(anim_t * 1.35, 0.0, 1.0)
				fmat.set_shader_parameter("quench_t", qt)
				var s_quench: float = sf * (1.0 - qt * qt)
				fnode.scale = Vector3(maxf(0.001, s_quench), maxf(0.001, s_quench), maxf(0.001, s_quench))
			else:
				fmat.set_shader_parameter("quench_t", 0.0)
				fnode.scale = Vector3(sf, sf, sf)

	for old_f in _fire_nodes.keys():
		if not active_fires.has(old_f):
			(_fire_nodes[old_f]["node"] as Node3D).visible = false

	# 8. Position all Cracked Basalt Rocks (with blast fracture shrink!)
	var blast_rocks: Array = []
	if a_type == "blast":
		var bl2: Dictionary = anim_info.get("blast", {})
		if int(bl2.get("layer", -1)) == layer_index:
			blast_rocks = bl2.get("rocks", [])

	var active_rocks: Dictionary = {}
	for i in range(c.size()):
		if int(c[i]) == -3 or blast_rocks.has(i):
			active_rocks[i] = true
			var rnode: Node3D = _ensure_rock_node(i)
			rnode.visible = true
			rnode.position = cell_to_local(m, i)
			if blast_rocks.has(i):
				var frac: float = clampf((anim_t - 0.25) / 0.55, 0.0, 1.0)
				var s_r: float = maxf(0.001, 1.0 - frac * frac)
				rnode.scale = Vector3(s_r, s_r, s_r)
			else:
				rnode.scale = Vector3.ONE

	for old_r in _rock_nodes.keys():
		if not active_rocks.has(old_r):
			(_rock_nodes[old_r] as Node3D).visible = false

	# 9. Mirror Gem + Live Point-Reflection Ghost Crystal & Connecting Line
	if _mirror_node != null:
		var mir_i: int = int(m["mirror"])
		var m_pos: Vector3 = cell_to_local(m, mir_i)
		var covered: bool = (mir_i == int(m["p"]) or mir_i == int(m["b"]) or mir_i == int(m["gold"]) or int(c[mir_i]) > 0)
		_mirror_node.visible = not covered
		_mirror_node.position = m_pos + Vector3(0.0, 0.02, 0.0)

		var target_i: int = PuzzleEngine.mirror_target(m)
		if _water_node.visible and target_i >= 0 and target_i < c.size() and int(c[target_i]) > -2 and target_i != int(m["gold"]) and int(c[target_i]) != -3 and b_cell != mir_i:
			var w_p: Vector3 = _water_node.position
			var gx: float = m_pos.x * 2.0 - w_p.x
			var gz: float = m_pos.z * 2.0 - w_p.z
			var gy: float = float(m["z"][target_i]) * ELEV_STEP + 0.05
			var g_pos: Vector3 = Vector3(gx, gy, gz)
			_mirror_ghost.visible = true
			_mirror_ghost.position = g_pos
			var on_ring: bool = (m["portals"] as Array).has(target_i)
			var gs: float = 0.72 if on_ring else 0.94
			_mirror_ghost.scale = Vector3(gs, gs, gs)
			_place_rod(_mirror_beam_a, w_p + Vector3(0, 0.35, 0), m_pos + Vector3(0, 0.28, 0), 0.032)
			_place_rod(_mirror_beam_b, m_pos + Vector3(0, 0.28, 0), g_pos + Vector3(0, 0.35, 0), 0.032)
		else:
			_mirror_ghost.visible = false
			_mirror_beam_a.visible = false
			_mirror_beam_b.visible = false

	# 10. Moonlight Shadow Sockets, Beams & Portal-Shadow Relay Visuals
	_update_shadows_and_fx(state, m, anim_info, anim_t)

	# 11. Golden Courtyard Live Door Outside Previews & Drive Arrows (layer 1)
	if layer_index == 1:
		_update_courtyard_indicators(state)

	# 12. PC Hover, Ice Slide Trajectory & 3x3 Bomb Blast Forecast Markers
	_update_tactical_previews(state, m)
	_update_hover_visual()


func _place_rod(rod: MeshInstance3D, a: Vector3, b: Vector3, thickness: float) -> void:
	var diff: Vector3 = b - a
	var dist: float = diff.length()
	if dist < 0.02:
		rod.visible = false
		return
	rod.visible = true
	rod.position = (a + b) * 0.5
	var up_axis: Vector3 = diff / dist
	var ref: Vector3 = Vector3.RIGHT if absf(up_axis.y) > 0.96 else Vector3.UP
	var x_axis: Vector3 = ref.cross(up_axis).normalized()
	var z_axis: Vector3 = x_axis.cross(up_axis).normalized()
	rod.basis = Basis(x_axis * thickness * 22.0, up_axis * dist, z_axis * thickness * 22.0)


func _update_shadows_and_fx(state: Dictionary, m: Dictionary, anim_info: Dictionary, anim_t: float) -> void:
	for s_mi in _shadow_pool:
		s_mi.visible = false
	for b_mi in _beam_pool:
		b_mi.visible = false
	for w_mi in _wave_pool:
		w_mi.visible = false

	var sh_used: int = 0
	var bm_used: int = 0
	var wv_used: int = 0

	# Draw projected shadow sockets on layer 0
	if layer_index == 0:
		var projs: Array[Dictionary] = PuzzleEngine.projections(state, 0)
		for sh in projs:
			if sh_used >= _shadow_pool.size():
				break
			var src_i: int = int(sh["i"])
			var land_i: int = int(sh["j"])
			var is_water: bool = (src_i == int(m["b"]))
			var is_live: bool = bool(sh["live"])
			var via: Variant = sh["via"]

			var smi: MeshInstance3D = _shadow_pool[sh_used]
			sh_used += 1
			smi.visible = true
			var lp: Vector3 = cell_to_local(m, land_i)
			smi.position = lp + Vector3(0.0, 0.022, 0.0)
			var smat: ShaderMaterial = smi.material_override as ShaderMaterial
			smat.set_shader_parameter("is_water", is_water)
			smat.set_shader_parameter("is_live", is_live)
			smat.set_shader_parameter("is_relay", via != null)
			smat.set_shader_parameter("fade", 1.0)

			# Subtle glowing diagonal moonlight shaft from elevated caster down to its shadow socket!
			if bm_used < _beam_pool.size() and not is_miniature:
				var rod: MeshInstance3D = _beam_pool[bm_used]
				bm_used += 1
				var sp: Vector3 = cell_to_local(m, src_i) + Vector3(0.0, 0.38, 0.0)
				var ep: Vector3 = (cell_to_local(m, int(via["entrance"])) if via != null else lp) + Vector3(0.0, 0.04, 0.0)
				var rmat: StandardMaterial3D = rod.material_override as StandardMaterial3D
				var col_r: Color = Color(0.32, 0.96, 0.90, 0.34 if not is_live else 0.65) if is_water else Color(1.0, 0.56, 0.38, 0.28 if not is_live else 0.58)
				rmat.albedo_color = col_r
				_place_rod(rod, sp, ep, 0.022 if not is_live else 0.036)

			# Portal-shadow relay violet energy arc connecting entrance & exit rings!
			if via != null:
				var ent_i: int = int(via["entrance"])
				var ext_i: int = int(via["exit"])
				if _portal_mats.has(ent_i):
					(_portal_mats[ent_i] as ShaderMaterial).set_shader_parameter("relay_glow", 1.0)
				if _portal_mats.has(ext_i):
					(_portal_mats[ext_i] as ShaderMaterial).set_shader_parameter("relay_glow", 1.0)
				if bm_used + 1 < _beam_pool.size():
					var arc1: MeshInstance3D = _beam_pool[bm_used]
					var arc2: MeshInstance3D = _beam_pool[bm_used + 1]
					bm_used += 2
					var p_ent: Vector3 = cell_to_local(m, ent_i) + Vector3(0.0, 0.08, 0.0)
					var p_ext: Vector3 = cell_to_local(m, ext_i) + Vector3(0.0, 0.08, 0.0)
					var mid_pt: Vector3 = (p_ent + p_ext) * 0.5 + Vector3(0.0, 0.85, 0.0)
					(arc1.material_override as StandardMaterial3D).albedo_color = Color(0.78, 0.65, 1.0, 0.72)
					(arc2.material_override as StandardMaterial3D).albedo_color = Color(0.78, 0.65, 1.0, 0.72)
					_place_rod(arc1, p_ent, mid_pt, 0.026)
					_place_rod(arc2, mid_pt, p_ext, 0.026)

	# Draw active water-cascade pulse splashes, link beams & bomb blast shockwaves!
	var a_type: String = String(anim_info.get("type", ""))
	if a_type == "pulse" or a_type == "link":
		var fr: Dictionary = anim_info.get("frame", {})
		if int(fr.get("layer", -1)) == layer_index:
			for w_v in fr.get("waves", []):
				var wv: Dictionary = w_v
				var to_i: int = int(wv["to"])
				var from_i: int = int(wv["from"])
				if to_i >= 0 and wv_used < _wave_pool.size():
					var ring: MeshInstance3D = _wave_pool[wv_used]
					wv_used += 1
					ring.visible = true
					ring.position = cell_to_local(m, to_i) + Vector3(0.0, 0.14 + anim_t * 0.30, 0.0)
					var s: float = lerpf(0.35, 1.55, anim_t)
					ring.scale = Vector3(s, 0.45, s)
					(ring.material_override as StandardMaterial3D).albedo_color = Color(0.45, 1.0, 0.94, (1.0 - anim_t) * 0.90)
				if from_i >= 0 and to_i >= 0 and bm_used < _beam_pool.size():
					var rod2: MeshInstance3D = _beam_pool[bm_used]
					bm_used += 1
					var a_pos: Vector3 = cell_to_local(m, from_i) + Vector3(0.0, 0.36, 0.0)
					var b_pos: Vector3 = cell_to_local(m, to_i) + Vector3(0.0, 0.36, 0.0)
					var is_mir: bool = bool(wv.get("mirror", false))
					(rod2.material_override as StandardMaterial3D).albedo_color = Color(0.88, 0.78, 1.0, 0.92) if is_mir else Color(0.42, 1.0, 0.95, 0.92)
					_place_rod(rod2, a_pos, a_pos.lerp(b_pos, clampf(anim_t * 1.4, 0.0, 1.0)), 0.055)
	elif a_type == "blast":
		var bl: Dictionary = anim_info.get("blast", {})
		if int(bl.get("layer", -1)) == layer_index and anim_t >= 0.22 and wv_used < _wave_pool.size():
			var bt: float = clampf((anim_t - 0.22) / 0.78, 0.0, 1.0)
			var ring_b: MeshInstance3D = _wave_pool[wv_used]
			wv_used += 1
			ring_b.visible = true
			ring_b.position = cell_to_local(m, int(bl["target"])) + Vector3(0.0, 0.25, 0.0)
			var sb2: float = lerpf(0.5, 3.3, bt)
			ring_b.scale = Vector3(sb2, 0.65, sb2)
			(ring_b.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.64, 0.26, (1.0 - bt) * 0.95)


func _update_courtyard_indicators(state: Dictionary) -> void:
	var ext: Dictionary = state["worlds"][0]
	var inner: Dictionary = state["worlds"][1]
	var gates: Dictionary = state["gates"]

	for mk in _courtyard_sill_markers:
		_clear_node(mk)
		var d: int = int(mk.get_meta("dir"))
		var gate_i: int = int(gates.get(d, -1))
		var around: int = PuzzleEngine.neighbor(ext, int(ext["gold"]), d)
		var valid: bool = around >= 0 and int(ext["c"][around]) != -2
		var aligned: bool = valid and PuzzleEngine.tile_height(state, 0, around) == PuzzleEngine.tile_height(state, 1, gate_i)
		var out_red: bool = aligned and int(ext["c"][around]) > 0
		var out_blue: bool = aligned and int(ext["b"]) == around

		if out_red or out_blue:
			var mini: MeshInstance3D = MeshInstance3D.new()
			var bx: BoxMesh = BoxMesh.new()
			bx.size = Vector3(0.36, 0.36, 0.36)
			mini.mesh = bx
			mini.position = Vector3(0.0, 0.18, 0.0)
			var mm: StandardMaterial3D = StandardMaterial3D.new()
			mm.albedo_color = Color("#20d6cc") if out_blue else Color("#f25341")
			mm.emission_enabled = true
			mm.emission = mm.albedo_color
			mm.emission_energy_multiplier = 0.85
			mini.material_override = mm
			mk.add_child(mini)
		elif not valid or absi(PuzzleEngine.tile_height(state, 0, around) - PuzzleEngine.tile_height(state, 1, gate_i)) > 1:
			# Blocked X sign outside door
			var bar_m: StandardMaterial3D = StandardMaterial3D.new()
			bar_m.albedo_color = Color("#7a4427")
			for rot_y in [45.0, -45.0]:
				var bar: MeshInstance3D = MeshInstance3D.new()
				var bb: BoxMesh = BoxMesh.new()
				bb.size = Vector3(0.34, 0.05, 0.07)
				bar.mesh = bb
				bar.rotation_degrees = Vector3(0, rot_y, 0)
				bar.material_override = bar_m
				mk.add_child(bar)
		elif (ext["portals"] as Array).has(around):
			var ring_m: MeshInstance3D = MeshInstance3D.new()
			var tor: TorusMesh = TorusMesh.new()
			tor.inner_radius = 0.12
			tor.outer_radius = 0.22
			ring_m.mesh = tor
			var pm: StandardMaterial3D = StandardMaterial3D.new()
			pm.albedo_color = Color("#9b7dff")
			pm.emission_enabled = true
			pm.emission = Color("#b59cff")
			pm.emission_energy_multiplier = 0.95
			ring_m.material_override = pm
			mk.add_child(ring_m)

	# Show drive arrows only on walls that can actually drive right now
	for d_k in _drive_arrows.keys():
		var d: int = int(d_k)
		var arr: Node3D = _drive_arrows[d]
		var can_drive: bool = not PuzzleEngine.drive_target(state, d).has("error")
		var rim_i: int = PuzzleEngine.rim_cell(inner, d)
		arr.visible = can_drive and not _is_win
		if arr.visible:
			var active: bool = (int(inner["p"]) == rim_i)
			arr.scale = Vector3(1.22, 1.22, 1.22) if active else Vector3(0.88, 0.88, 0.88)


func _update_tactical_previews(state: Dictionary, m: Dictionary) -> void:
	for mk in _preview_markers:
		mk.queue_free()
	_preview_markers.clear()
	if is_miniature or _is_win or not _anim_info.is_empty():
		return
	if int(m["p"]) < 0 or (int(m["bomb"]) < 0 and (m["ice"] as Array).is_empty()):
		return

	var p_i: int = int(m["p"])
	for d in range(4):
		var adj: int = PuzzleEngine.neighbor(m, p_i, d)
		if adj < 0:
			continue
		if not (adj == int(m["b"]) or adj == int(m["bomb"]) or int(m["c"][adj]) > 0):
			continue
		var op: Dictionary = PuzzleEngine.command_for(state, PuzzleEngine.DIRS.substr(d, 1))
		if op.has("error"):
			continue
		# 3x3 Bomb Blast Forecast glow ring on rocks that will shatter!
		if op.has("blast"):
			var bl: Dictionary = op["blast"]
			for r_cell in bl["rocks"]:
				var mk: MeshInstance3D = MeshInstance3D.new()
				var tor: TorusMesh = TorusMesh.new()
				tor.inner_radius = 0.42
				tor.outer_radius = 0.50
				mk.mesh = tor
				mk.position = cell_to_local(m, int(r_cell)) + Vector3(0.0, 0.08, 0.0)
				var rm: StandardMaterial3D = StandardMaterial3D.new()
				rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				rm.albedo_color = Color("#ff8f3a")
				mk.material_override = rm
				overlay_root.add_child(mk)
				_preview_markers.append(mk)

		# Ice slide full trajectory chevrons + destination landing reticle!
		var mvs: Array = op["moves"]
		if not mvs.is_empty():
			var last_mv: Dictionary = mvs[mvs.size() - 1]
			var glide: int = int(last_mv.get("glide", 0))
			if glide > 0:
				var end_i: int = int(last_mv["to"])
				var step_delta: int = PuzzleEngine.DX[d] + PuzzleEngine.DY[d] * int(m["w"])
				var im_chev: StandardMaterial3D = StandardMaterial3D.new()
				im_chev.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				im_chev.albedo_color = Color("#6ef7ff")
				for j_g in range(1, glide + 1):
					var path_cell: int = end_i - j_g * step_delta
					if path_cell >= 0 and path_cell < (m["c"] as Array).size():
						var chev: MeshInstance3D = MeshInstance3D.new()
						var pr: PrismMesh = PrismMesh.new()
						pr.size = Vector3(0.32, 0.28, 0.05)
						chev.mesh = pr
						chev.rotation_degrees = Vector3(90.0, _dir_to_deg(d), 0.0)
						chev.position = cell_to_local(m, path_cell) + Vector3(0.0, 0.045, 0.0)
						chev.material_override = im_chev
						overlay_root.add_child(chev)
						_preview_markers.append(chev)
				if int(m["c"][end_i]) != -3:
					var mk2: MeshInstance3D = MeshInstance3D.new()
					var tor2: TorusMesh = TorusMesh.new()
					tor2.inner_radius = 0.30
					tor2.outer_radius = 0.42
					mk2.mesh = tor2
					mk2.position = cell_to_local(m, end_i) + Vector3(0.0, 0.048, 0.0)
					var im: StandardMaterial3D = StandardMaterial3D.new()
					im.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					im.albedo_color = Color("#e0ffff")
					mk2.material_override = im
					overlay_root.add_child(mk2)
					_preview_markers.append(mk2)


func _process(delta: float) -> void:
	if bool(GameData.prefs["reduced"]):
		return
	_clock += delta

	# Smooth SpringBud idle breathing, leaf sway, facing turn, and victory bounce!
	if _bud_node != null and _bud_node.visible:
		_current_facing_yaw = lerp_angle(_current_facing_yaw, _last_facing_yaw, clampf(delta * 14.0, 0.0, 1.0))
		_bud_node.rotation.y = _current_facing_yaw
		var breathe: float = sin(_clock * 2.8) * 0.032
		if _is_win:
			var win_hop: float = absf(sin(_clock * 5.2)) * 0.20
			_bud_node.position.y = cell_to_local(_state["worlds"][layer_index], int(_state["worlds"][layer_index]["p"])).y + win_hop
		if _bud_leaf_l != null:
			_bud_leaf_l.rotation.z = sin(_clock * 3.1) * 0.14
		if _bud_leaf_r != null:
			_bud_leaf_r.rotation.z = -sin(_clock * 3.1 + 0.6) * 0.14
		_bud_node.scale.y = 1.0 + breathe

	# Gentle mirror prism spin & bob
	if _mirror_node != null and _mirror_node.visible:
		var pt: Node3D = _mirror_node.find_child("PrismTop", true, false) as Node3D
		var pb: Node3D = _mirror_node.find_child("PrismBot", true, false) as Node3D
		if pt != null:
			pt.rotation.y = _clock * 1.15
		if pb != null:
			pb.rotation.y = _clock * 1.15
