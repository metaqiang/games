class_name BoardRenderer3D
extends Node3D

## The outer island and the courtyard share the same board renderer.
## Also used for the live miniature and the corner map.
## Supports:
## - Beveled terraced basalt tiles (z=0/1/2), mineral trim, teal water-dyed ripples, reflective ice slabs
## - Voxel cat, cut crystal, enamel cubes, bombs, mirror and portals
## - Custom shaders (pixel sigils, ice reflections, portal vortex, diffuse cast shadows)
## - Real-time smooth animation poses (walk/hop, push, downhill drop, ice glide + skate wake, portal warp,
##   water wave splashes, shadow beams & portal-shadow relay arcs, mirror ghost and two local light blooms,
##   eight-way blast & terrain collapse, Golden Courtyard walls/gates/contact inlays/drive arrows)
## - 3D hover reticle, ice landing preview and layer-specific blast markers.

const ELEV_STEP: float = 1.0

var layer_index: int = 0
var is_miniature: bool = false

# Loaded Blender GLB packed scenes & shaders (const preloads — zero exit leaks)
const _scn_bomb: PackedScene = preload("res://assets/models/brass_bomb.glb")
const _scn_mirror: PackedScene = preload("res://assets/models/mirror_gem.glb")
const _scn_portal: PackedScene = preload("res://assets/models/portal_ring.glb")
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
var teach_shadow := false
var _tile_nodes: Dictionary = {}        # cell_i -> {top_mat, dye_ring, ice_mat, pos}
var _portal_mats: Dictionary = {}       # cell_i -> ShaderMaterial
var _portal_nodes: Dictionary = {}      # cell_i -> Node3D
var _piece_nodes: Dictionary = {}       # key -> Node3D
var _bud_node: SproutActor
var _bud_shadow: MeshInstance3D
var _water_node: Node3D
var _echo_drop: EchoDrop
var _gold_node: Node3D
var nested_board: BoardRenderer3D
const ENAMEL := preload("res://shaders/enamel.gdshader")
const WATER_RUNE := ["....1....","....1....","...111...","...111...","..11111..",".1111111.",".1111111.","112111111","112111111",".1121111.","..11111.."]
const FIRE_RUNE := ["....1.....","....11....","...111....","...1111.1.","..1111111.","1.1111111.","1111111111","1111211111",".11222111.",".11222211.","...2222..."]
static var _sigils := {}
var _bomb_node: Node3D
var _mirror_node: Node3D
var _mirror_ghost: Node3D
var _mirror_beam_a: MeshInstance3D
var _mirror_beam_b: MeshInstance3D
var _hover_mesh: MeshInstance3D
var _fire_nodes: Dictionary = {}        # cell_i -> {node, mat}
var _burst: BlastBurst
var _shadow_flow: ShadowFlow
var _shadow_pool: Array[MeshInstance3D] = []
var _beam_pool: Array[MeshInstance3D] = []
var _wave_pool: Array[MeshInstance3D] = []
var _preview_markers: Array[Node3D] = []
var _sill_edges: Dictionary[int, MeshInstance3D] = {}
var _drive_arrows: Dictionary = {}      # dir_d -> Node3D
var _portal_tile := -1

var _hover_cell: int = -999
var _clock: float = 0.0
var _anim_info: Dictionary = {}
var _anim_t: float = 1.0
var _is_win: bool = false
var _quench_tails: Dictionary = {}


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


# A tap on the water or flame icon should select its box. A ground-only
# test projects that tap behind the piece at this camera pitch.
func pick_piece_top(origin: Vector3, direction: Vector3, ground: int) -> int:
	if _state.is_empty() or direction.y >= -0.001:
		return -999
	var room: Dictionary = _state["worlds"][layer_index]
	# Cap the ray at the first floor hit. A lower block cannot be
	# selected through the top of the next terrace.
	var nearest := INF
	if ground >= 0:
		nearest = (cell_to_local(room, ground).y - origin.y) / direction.y
	# Inset the top target to leave the floor centre behind the lip clickable.
	var cell := -999
	for i in range(room["c"].size()):
		var water: bool = i == room["b"]
		var fire: bool = room["c"][i] > 0
		var gold: bool = i == room["gold"]
		if not water and not fire and not gold and i != room["bomb"]:
			continue
		var top := cell_to_local(room, i)
		top.y += 0.27 if gold else (1.94 if water and fire else 0.97)
		var distance := (top.y - origin.y) / direction.y
		var delta := origin + direction * distance - top
		if distance > 0.0 and distance < nearest and maxf(absf(delta.x), absf(delta.z)) < 0.41:
			nearest = distance
			cell = i
	return cell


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

	# Test the brass rail at its actual height before the floor. At an
	# oblique angle the near rail projects over a walkable tile. Each
	# wall segment belongs to its own cell, including the two beside a gate.
	if layer_index == 1 and _state.drive and ray_dir.y < -0.0001:
		var rail_t := (0.417 - ray_origin.y) / ray_dir.y
		var rail := to_local(ray_origin + ray_dir * rail_t)
		var x := clampi(floori(rail.x + w * 0.5), 0, w - 1)
		var y := clampi(floori(rail.z + h * 0.5), 0, h - 1)
		var cell := y * w + x
		var offset := rail - cell_to_local(m, cell)
		for d in 4:
			if not PuzzleEngine.is_solid_wall(_state, cell, d):
				continue
			var normal := Vector3(PuzzleEngine.DX[d], 0, PuzzleEngine.DY[d])
			var across := absf(offset.dot(Vector3(normal.z, 0, -normal.x)))
			var along := offset.dot(normal)
			if across <= 0.5 and along >= 0.5 and along <= 0.5 + CourtyardFrame.WALL:
				return wall_hit(cell, d)
			var arrow: Node3D = _drive_arrows.get(d)
			if arrow and arrow.visible and cell == m.p:
				var t_arrow := (arrow.position.y - ray_origin.y) / ray_dir.y
				if to_local(ray_origin + ray_dir * t_arrow).distance_to(arrow.position) <= 0.34:
					return wall_hit(cell, d)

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

	# The teal sill stays at floor height.
	if layer_index == 1 and absf(ray_dir.y) > 0.0001:
		var t0: float = (0.05 - ray_origin.y) / ray_dir.y
		if t0 > 0.0:
			var local_h: Vector3 = to_local(ray_origin + ray_dir * t0)
			for d_idx in range((_state["doors"] as Array).size()):
				var d: int = int(_state["doors"][d_idx])
				var sill_pos: Vector3 = Vector3(float(PuzzleEngine.DX[d]) * (float(w) * 0.5 + 0.45), 0.05, float(PuzzleEngine.DY[d]) * (float(h) * 0.5 + 0.45))
				if local_h.distance_to(sill_pos) < 0.55:
					return -1 - d_idx
	return -999


# -1 ... -4 identify gates. Wall hits also carry the tile to approach.
const WALL_HIT := -10


static func wall_hit(cell: int, direction: int) -> int:
	return WALL_HIT - 4 * cell - direction


func react(event: String) -> void:
	if _bud_node != null and _bud_node.visible:
		_bud_node.react(event)


func set_hover_cell(cell_i: int) -> void:
	_hover_cell = cell_i
	_update_hover_visual()


func rebuild_for_level(state: Dictionary, island_idx: int) -> void:
	reset_passage()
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
	_quench_tails.clear()
	_fire_nodes.clear()
	_burst = null
	_shadow_flow = null
	_shadow_pool.clear()
	_beam_pool.clear()
	_wave_pool.clear()
	_preview_markers.clear()
	_sill_edges.clear()
	_drive_arrows.clear()
	_bud_node = null
	_water_node = null
	_echo_drop = null
	_gold_node = null
	nested_board = null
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
	if layer_index == 0:
		_shadow_flow = ShadowFlow.new()
		fx_root.add_child(_shadow_flow)
	sync_state(state, {}, 1.0, false)


func _build_terrain(m: Dictionary) -> void:
	var isl: Dictionary = GameData.get_island(_island_idx)
	var grotto: Array = isl.get("grotto", ["#091028", "#154459", "#36d7c0", "#8affd0", "#edbb6f"])
	var c_min1: Color = Color(String(grotto[1]))
	var c_min2: Color = Color(String(grotto[2]))
	var c_min3: Color = Color(String(grotto[3]))

	var shelf_cols: Array[Color] = [
		Color("#3b4367").lerp(c_min2, 0.20),
		Color("#65799b").lerp(c_min2, 0.22),
		Color("#adbed9").lerp(c_min3, 0.20)
	]
	var cliff_mat: StandardMaterial3D = StandardMaterial3D.new()
	cliff_mat.albedo_color = Color("#242b52").lerp(c_min1, 0.35)
	cliff_mat.roughness = 0.78

	var basalt_mat := StandardMaterial3D.new()
	basalt_mat.albedo_color = Color("#596991").lerp(c_min2, 0.28)
	basalt_mat.vertex_color_use_as_albedo = true
	basalt_mat.vertex_color_is_srgb = true
	basalt_mat.roughness = 0.73

	var trim_mat: StandardMaterial3D = StandardMaterial3D.new()
	trim_mat.albedo_color = c_min2.lerp(Color("#33426c"), 0.65)
	trim_mat.roughness = 0.65

	var inner_floor_col: Color = Color("#eed3a0")
	var inner_block_mat: StandardMaterial3D = StandardMaterial3D.new()
	inner_block_mat.albedo_color = Color("#704229")
	inner_block_mat.roughness = 0.55
	inner_block_mat.metallic = 0.25

	var c: Array = m["c"]
	var z_arr: Array = m["z"]
	var ice_arr: Array = m["ice"]
	var portals: Array = m["portals"]

	# Dimpled rear lip, clean centre, darker contact edge. No noise on the glyphs.
	var glaze := GradientTexture2D.new()
	glaze.width = 32
	glaze.height = 32
	glaze.fill_to = Vector2(0, 1)
	glaze.gradient = Gradient.new()
	glaze.gradient.offsets = PackedFloat32Array([0, 0.05, 0.22, 0.78, 1])
	glaze.gradient.colors = PackedColorArray([Color.WHITE, Color("#ffffff"), Color("#e6edfc"), Color("#e0e7fa"), Color("#b9c6e0")])
	var top_box := TabletopMesh.slate()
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
				wb.size = Vector3(0.99, 0.25, 0.99)
				wall_blk.mesh = wb
				wall_blk.position = Vector3(wall_pos.x, -0.21, wall_pos.z)
				wall_blk.material_override = inner_block_mat
				terrain_root.add_child(wall_blk)
			continue
		var elev: int = int(z_arr[i])
		var pos: Vector3 = cell_to_local(m, i)
		var is_ice: bool = not ice_arr.is_empty() and bool(ice_arr[i])

		# Keep the shallow foot at water level. Each rise is its own cube.
		var plinth: MeshInstance3D = MeshInstance3D.new()
		plinth.mesh = TabletopMesh.plinth(0.42 if layer_index == 1 else 0.57)
		plinth.position = Vector3(pos.x, 0.0, pos.z)
		plinth.material_override = cliff_mat
		terrain_root.add_child(plinth)
		var blocks: Array[MeshInstance3D] = []
		for level in elev:
			var block := MeshInstance3D.new()
			block.mesh = TabletopMesh.basalt()
			block.material_override = basalt_mat
			block.position.y = (level + 0.5) * ELEV_STEP
			plinth.add_child(block)
			blocks.append(block)

		# Mineral strata collar rim right below the tile top
		var collar: MeshInstance3D
		if layer_index == 0:
			collar = MeshInstance3D.new()
			collar.mesh = top_box
			collar.scale = Vector3(1.002, 0.295, 1.002)
			collar.position = Vector3(pos.x, pos.y - 0.132, pos.z)
			collar.material_override = trim_mat
			terrain_root.add_child(collar)

		# Tile surface slab
		var slab: MeshInstance3D = MeshInstance3D.new()
		slab.mesh = top_box
		slab.position = pos

		var top_mat: StandardMaterial3D = null
		var ice_mat: ShaderMaterial = null
		if is_ice:
			ice_mat = ShaderMaterial.new()
			ice_mat.shader = _sh_ice
			slab.material_override = ice_mat
		else:
			top_mat = StandardMaterial3D.new()
			top_mat.albedo_color = inner_floor_col if layer_index == 1 else shelf_cols[clampi(elev, 0, 2)]
			top_mat.roughness = 0.76 if layer_index == 0 else 0.53
			top_mat.albedo_texture = glaze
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
		r_mat.emission_energy_multiplier = 0.18
		dye_ring.material_override = r_mat
		dye_ring.visible = false
		terrain_root.add_child(dye_ring)

		_tile_nodes[i] = {
			"platform": slab, "column": plinth, "collar": collar,
			"blocks": blocks, "shelf_cols": shelf_cols,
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
	courtyard_root.add_child(CourtyardFrame.new().build(m, state.gates))
	for d in 4:
		var edge := float(m.h if d % 2 == 0 else m.w) * 0.5
		var open_door := (state.gates as Dictionary).has(d)
		if open_door:
			var lip := CourtyardFrame.sill_edge(d, edge)
			courtyard_root.add_child(lip)
			_sill_edges[d] = lip
		# Drivable golden courtyard arrow handles on solid walls
		if bool(state["drive"]) and not is_miniature:
			var arr_root: Node3D = Node3D.new()
			arr_root.visible = false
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


func _enamel(holder: Node3D, water: bool) -> ShaderMaterial:
	if not _sigils.has(water):
		var rows: Array = WATER_RUNE if water else FIRE_RUNE
		var img := Image.create(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
		var colors := [Color.TRANSPARENT, Color("#f0fffe" if water else "#fffbc6"), Color("#118f9a" if water else "#ffd463")]
		for y in range(img.get_height()):
			for x in range(img.get_width()):
				img.set_pixel(x, y, colors[int(rows[y][x]) if rows[y][x] != "." else 0])
		_sigils[water] = ImageTexture.create_from_image(img)
	var material := ShaderMaterial.new()
	material.shader = ENAMEL
	material.set_shader_parameter("water", water)
	material.set_shader_parameter("sigil", _sigils[water])
	var body := MeshInstance3D.new()
	body.name = "Enamel"
	body.mesh = TabletopMesh.piece(water)
	body.material_override = material
	holder.add_child(body)
	return material


func _build_persistent_pieces(m: Dictionary, state: Dictionary) -> void:
	_bud_node = SproutActor.new()
	_bud_node.name = "PixelCat"
	pieces_root.add_child(_bud_node)
	_bud_shadow = MeshInstance3D.new()
	var footprint := CylinderMesh.new()
	footprint.top_radius = 0.35
	footprint.bottom_radius = 0.35
	footprint.height = 0.002
	footprint.radial_segments = 12
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.albedo_color = Color("#10123255")
	_bud_shadow.mesh = footprint
	_bud_shadow.material_override = ink
	_bud_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pieces_root.add_child(_bud_shadow)

	_water_node = Node3D.new()
	_water_node.name = "WaterCrystal"
	_enamel(_water_node, true)
	pieces_root.add_child(_water_node)
	if layer_index == 0 and int(m.echo) >= 0:
		_echo_drop = EchoDrop.new()
		pieces_root.add_child(_echo_drop)

	# 3. Bomb
	_bomb_node = Node3D.new()
	_bomb_node.name = "BrassBomb"
	if _scn_bomb != null:
		var binst: Node = _scn_bomb.instantiate()
		_bomb_node.add_child(binst)
		_apply_storybook_outline(binst, 0.016)
	pieces_root.add_child(_bomb_node)
	if int(m["bomb"]) >= 0:
		_burst = BlastBurst.new()
		_burst.visible = false
		fx_root.add_child(_burst)

	# 4. Golden Courtyard outer miniature cube (on layer 0)
	if layer_index == 0 and (state["worlds"] as Array).size() > 1:
		_gold_node = _create_golden_box_visual(state)
		pieces_root.add_child(_gold_node)
		nested_board.rebuild_for_level(state, _island_idx)

	# 5. Mirror Gem & Ghost Reflection + Dashed Mirror Beam (on layer 0)
	if layer_index == 0 and int(m["mirror"]) >= 0:
		_mirror_node = Node3D.new()
		_mirror_node.name = "MirrorGem"
		if _scn_mirror != null:
			_mirror_node.add_child(_scn_mirror.instantiate())
		pieces_root.add_child(_mirror_node)

		_mirror_ghost = Node3D.new()
		_mirror_ghost.name = "MirrorGhost"
		var glass := MeshInstance3D.new()
		glass.mesh = TabletopMesh.piece(true)
		glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var film := StandardMaterial3D.new()
		film.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		film.albedo_color = Color(0.45, 0.96, 0.93, 0.35)
		film.emission_enabled = true
		film.emission = Color("#6be7f7")
		film.emission_energy_multiplier = 0.36
		film.rim_enabled = true
		film.rim = 0.87
		glass.material_override = film
		_mirror_ghost.add_child(glass)
		pieces_root.add_child(_mirror_ghost)

		_mirror_beam_a = _make_shaft(Color("#62eadc54"))
		_mirror_beam_b = _make_shaft(Color("#c9a6ff5b"))
		fx_root.add_child(_mirror_beam_a)
		fx_root.add_child(_mirror_beam_b)


func _create_golden_box_visual(state: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "GoldenCourtyard"
	var room: Dictionary = state.worlds[1]
	var factor := 0.98 / (maxf(room.w, room.h) + 2.0 * CourtyardFrame.WALL)
	nested_board = BoardRenderer3D.new()
	nested_board.name = "NestedRoom"
	nested_board.layer_index = 1
	nested_board.is_miniature = true
	nested_board.scale = Vector3.ONE * factor
	nested_board.position.y = CourtyardFrame.DEPTH * factor
	root.add_child(nested_board)
	return root


# The camera looks through a one-tile aperture. Widen the foreground
# around the actual gate, keeping the room still. No stage is dropped
# through the water and no model is dissolved to conceal a cut.
func _open_aperture(anchor: Vector3, extent: float, floor_size: Vector2) -> void:
	var planar := Vector3(extent, 1.0, extent)
	var foreground := Transform3D(Basis.from_scale(planar), anchor - anchor * planar)
	for group: Node3D in [terrain_root, pieces_root, shadows_root, fx_root, overlay_root]:
		group.transform = foreground
	_gold_node.transform = foreground.affine_inverse() * Transform3D(Basis.IDENTITY, anchor)
	var recess := smoothstep(1.0, 1.8, extent)
	var base := Vector3(lerpf(1.0, floor_size.x, recess), 1.0, lerpf(1.0, floor_size.y, recess))
	var tile: Dictionary = _tile_nodes[_portal_tile]
	# The stone that supports the case must stay underneath it.
	for key: String in ["platform", "column", "collar", "dye_ring"]:
		var part: MeshInstance3D = tile[key]
		if not part.has_meta("at_rest"):
			part.set_meta("at_rest", part.transform)
		var original: Transform3D = part.get_meta("at_rest")
		var fit := Vector3(base.x / extent, 1.0 - 0.94 * recess, base.z / extent)
		part.transform = Transform3D(Basis.from_scale(fit) * original.basis, anchor + (original.origin - anchor) * fit)
	if _portal_nodes.has(_portal_tile):
		_portal_nodes[_portal_tile].scale = base / planar


func reset_passage() -> void:
	if _portal_tile < 0:
		return
	_open_aperture(_tile_nodes[_portal_tile].pos, 1.0, Vector2.ONE)
	nested_board._tint_sills(_state, 0.0)
	_portal_tile = -1


# At a real threshold the cat draws its paws in before stepping through.
# Keep the near edge of the door visible even when facing away from the camera.
func _doorstep(state: Dictionary) -> Vector4:
	if layer_index == 0:
		var player := int(state.worlds[0].p)
		for d: int in state.doors:
			if player >= 0 and PuzzleEngine.mouth(state, d) == player and PuzzleEngine.level_threshold(state, d):
				return Vector4(0.12 * PuzzleEngine.DX[d], 0, 0.12 * PuzzleEngine.DY[d], 0.72)
	return Vector4(0, 0, 0, 1)


func cross_threshold(outside: Dictionary, inside: Dictionary, t: float, motion: Dictionary) -> Dictionary:
	var outer: Dictionary = outside.worlds[0]
	var inner: Dictionary = inside.worlds[1]
	var focus := smoothstep(0.0, 1.0, t)
	# Once the outer island leaves the frame, tint the existing edge. The
	# miniature in the corner HUD never enters this camera path.
	nested_board._tint_sills(inside, smoothstep(0.54, 0.96, focus))
	var k := nested_board.scale.x
	var extent := 1.0 + 5.5 * smoothstep(0.32, 0.97, focus)
	var anchor := cell_to_local(outer, outer.gold)
	_portal_tile = int(outer.gold)
	_open_aperture(anchor, extent, Vector2(inner.w, inner.h) * k)
	var stance := _doorstep(outside)
	var start := cell_to_local(outer, outer.p) + Vector3(stance.x, 0, stance.z)
	var end := to_local(nested_board.to_global(nested_board.cell_to_local(inner, inner.p)))
	var normal := (start - anchor).slide(Vector3.UP).normalized()
	# Traverse the OUTSIDE edge, the open sill and the inner floor in that
	# order. The same curve runs backwards for exit and for both undos.
	var radius := maxf(0.001, (end - anchor).dot(normal))
	var r := exp(lerpf(log((start - anchor).dot(normal)), log(radius), focus))
	var foot := anchor + normal * r
	foot.y = lerpf(start.y, end.y, smoothstep(0.0, 0.58, focus))
	var scale_now := exp(lerpf(log(stance.w), log(k), focus))
	var lift := scale_now * 0.105 * sin(PI * focus)
	var facing := -normal if motion.type == "enter" else normal
	var heading := Vector2(facing.x, facing.z)
	var phase := t if motion.type == "enter" else 1.0 - t
	var pushing := not (motion.get("moves", []) as Array).is_empty()
	_bud_node.set_motion(heading.x, heading.y, true, phase, pushing, false)
	_bud_node.visible = t < 1.0
	_bud_shadow.visible = t < 1.0
	var inverse := pieces_root.transform.affine_inverse()
	_bud_node.transform = inverse * Transform3D(Basis.from_scale(Vector3.ONE * scale_now), foot + Vector3.UP * lift)
	_bud_shadow.transform = inverse * Transform3D(Basis.from_scale(Vector3(1, 1, 0.66) * scale_now), foot + Vector3(0, 0.028, 0.065) * scale_now)
	var local_end := nested_board.cell_to_local(inner, inner.p)
	nested_board._bud_node.visible = t >= 1.0
	nested_board._bud_node.position = local_end
	nested_board._bud_node.scale = Vector3.ONE
	nested_board._bud_shadow.visible = t >= 1.0
	nested_board._bud_shadow.position = local_end + Vector3(0, 0.028, 0.065)
	nested_board._bud_shadow.scale = Vector3(1, 1, 0.66)
	nested_board._bud_node.set_motion(heading.x, heading.y, false, phase, false, false)
	nested_board._bud_node.match_pose(_bud_node)
	return {"start": start, "end": end, "foot": foot, "focus": focus, "extent": extent}


func _make_shaft(tint := Color.WHITE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mist := ShaderMaterial.new()
	mist.shader = preload("res://shaders/light_shaft.gdshader")
	mist.set_shader_parameter("tint", tint)
	mi.mesh = BoxMesh.new()
	mi.material_override = mist
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	return mi


func _build_fx_pools() -> void:
	# Full-cell pools of transmitted light. Their feather stays inside the tile.
	var quad: PlaneMesh = PlaneMesh.new()
	quad.size = Vector2.ONE
	for _i in range(24):
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = quad
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var sm: ShaderMaterial = ShaderMaterial.new()
		sm.shader = _sh_shadow
		mi.material_override = sm
		mi.visible = false
		shadows_root.add_child(mi)
		_shadow_pool.append(mi)

	for _i in range(24):
		var shaft := _make_shaft()
		fx_root.add_child(shaft)
		_beam_pool.append(shaft)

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
	var fmat := _enamel(holder, false)
	pieces_root.add_child(holder)
	var rec: Dictionary = {"node": holder, "mat": fmat}
	_fire_nodes[cell_i] = rec
	return rec


# The struck cube breaks in place. Every intact course above it drops one
# unit under gravity. Sampling the same pose backwards restores it on undo.
func _set_platform(i: int, td: Dictionary, height: int, struck: int, t: float) -> void:
	if struck < 0 and not td.get("breaking", false) and is_equal_approx(td.pos.y, height * ELEV_STEP):
		return
	td["breaking"] = struck >= 0
	var blocks: Array[MeshInstance3D] = td.blocks
	var fall := clampf((t - 0.32) / 0.36, 0.0, 1.0)
	var drop := fall * fall
	var rise := height + (1.0 - drop if struck >= 0 else 0.0)
	var y := rise * ELEV_STEP
	for tier in blocks.size():
		var block := blocks[tier]
		var size := 1.0
		var centre := tier + 0.5
		if struck < 0:
			block.visible = tier < height
		elif tier == struck:
			size -= smoothstep(0.27, 0.44, t)
			block.visible = size > 0.001
		else:
			block.visible = tier <= height
			if tier > struck:
				centre -= drop
		block.position.y = centre * ELEV_STEP
		block.scale = Vector3.ONE * maxf(0.001, size)
	if is_equal_approx(td["pos"].y, y):
		return
	td["pos"] = Vector3(td["pos"].x, y, td["pos"].z)
	td["platform"].position.y = y
	td["collar"].position.y = y - 0.132
	td["dye_ring"].position.y = y + 0.012
	var tones: Array[Color] = td.shelf_cols
	td.base_col = tones[height].lerp(tones[mini(height + 1, tones.size() - 1)], rise - height)
	if _portal_nodes.has(i):
		_portal_nodes[i].position.y = y + 0.005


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

	var blast: Dictionary = anim_info.get("blast", {}) if a_type == "blast" else {}
	var local_blast := int(blast.get("layer", -1)) == layer_index
	var destroyed: Array = blast.get("fires", []) if local_blast else []
	var lowered: Array = blast.get("lowered", []) if local_blast else []
	var blast_height := int(blast.get("height", -1))
	# Keep the cat one square behind a stationary fuse until it has burst.
	var follow_blast := local_blast and int(m.p) == int(blast.target)
	var cat_t := clampf((anim_t - 0.26) / 0.51, 0.0, 1.0) if follow_blast else anim_t
	if _burst != null:
		_burst.visible = local_blast
		if local_blast:
			_burst.position = cell_to_local(m, blast.target, blast_height) + Vector3.UP * 0.12
			_burst.sample(clampf((anim_t - 0.26) / 0.74, 0.0, 1.0), GameData.prefs["reduced"], blast, m.w)

	# 1. Update floor dye & ice states
	for cell_i in _tile_nodes.keys():
		var td: Dictionary = _tile_nodes[cell_i]
		if layer_index == 0 and not td.blocks.is_empty():
			var struck := blast_height if lowered.has(cell_i) else -1
			_set_platform(cell_i, td, int(m.z[cell_i]), struck, anim_t)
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
				tmat.emission_energy_multiplier = 0.085

	# 2. Update Portal vortex states (dormant / active / warp flash)
	var warping: bool = (a_type == "warp" and layer_index == 0)
	var warp_flash: float = sin(anim_t * PI) if warping else 0.0
	for p_cell in _portal_mats.keys():
		var pmat: ShaderMaterial = _portal_mats[p_cell]
		var dorm: float = 1.0 if PuzzleEngine.portal_dormant(m, int(p_cell)) else 0.0
		pmat.set_shader_parameter("dormant", dorm)
		pmat.set_shader_parameter("flash", warp_flash)
		pmat.set_shader_parameter("relay_glow", 0.0)

	# Two pieces share a tile for one landing. Only the upper one travels.
	# After the pulse switches logical states, its wave still owns the pose.
	var b_cell: int = int(m["b"])
	var stack_at := b_cell if b_cell >= 0 and int(c[b_cell]) > 0 else -1
	var fire_above := bool(m.get("fire_on_water", false))
	var support_height := 0.97
	if a_type == "pulse" and anim_info.frame.layer == layer_index:
		for contact: Dictionary in anim_info.frame.waves:
			if contact.get("stack", false):
				stack_at = int(contact.to)
				fire_above = bool(contact.get("fire_on_water", false))
				if not fire_above:
					var shrink := clampf(anim_t * 1.35, 0.0, 1.0)
					support_height *= 1.0 - shrink * shrink
				break

	var piece_pos := func(cell_i: int, is_actor: bool, crystal: bool = false) -> Dictionary:
		var dst_p: Vector3 = cell_to_local(m, cell_i)
		if not is_actor and cell_i == stack_at:
			if crystal == fire_above:
				return {"pos": dst_p, "scale": 1.0}
			dst_p.y += support_height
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
			if not mv.get("impact", false) and int(mv["tl"]) == layer_index and int(mv["to"]) == cell_i:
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
		var travel := smoothstep(0.0, 0.31, anim_t) if local_blast else ease_t
		if is_actor and follow_blast:
			travel = smoothstep(0.0, 1.0, cat_t)
		var pos_lerp: Vector3 = src_p.lerp(dst_p, travel)
		var dz: float = src_p.y - dst_p.y
		if absf(dz) > 0.05:
			# Crisp gravity drop off ledge / nimble step-up arc
			var drop_f: float = 1.0 - pow(clampf((anim_t - 0.52) / 0.48, 0.0, 1.0), 2.0) if dz > 0.0 else 1.0 - ease_t
			pos_lerp.y = dst_p.y + dz * drop_f
			if local_blast and dz > 0.0:
				# The floor gives way first. Cargo falls under gravity and settles.
				var fall := clampf((anim_t - 0.32) / (0.36 + 0.08 * sqrt(dz)), 0.0, 1.0)
				var rebound := clampf((anim_t - 0.68 - 0.08 * sqrt(dz)) / 0.17, 0.0, 1.0)
				pos_lerp.y = dst_p.y + dz * (1.0 - fall * fall) + 0.065 * sin(rebound * PI)
		return {"pos": pos_lerp, "scale": scl}

	# 3. Position pixel cat
	var p_cell: int = int(m["p"])
	_bud_shadow.visible = p_cell >= 0
	if p_cell >= 0:
		_bud_node.visible = true
		var p_pose: Dictionary = piece_pos.call(p_cell, true)
		var stance := _doorstep(state)
		if is_step and int(before_m.p) >= 0:
			stance = _doorstep(before_state).lerp(stance, ease_t)
		p_pose.pos += Vector3(stance.x, 0, stance.z)
		p_pose.scale *= stance.w
		var hop: float = 0.0
		if is_step and not bool(GameData.prefs["reduced"]):
			var is_pushing: bool = not (anim_info.get("moves", []) as Array).is_empty()
			hop = sin(PI * cat_t) * (0.09 if is_pushing else 0.24)
		var d_step := int(anim_info.get("d", -1))
		var direction := Vector2.ZERO
		if d_step >= 0 and d_step < 4:
			direction = Vector2(PuzzleEngine.DX[d_step], PuzzleEngine.DY[d_step])
		_bud_node.set_motion(direction.x, direction.y, is_step, cat_t,
			not (anim_info.get("moves", []) as Array).is_empty(), is_win)
		_bud_shadow.position = (p_pose["pos"] as Vector3) + Vector3(0, 0.028, 0.065) * stance.w
		_bud_shadow.scale = Vector3(1.0, 1.0, 0.66) * maxf(0.001, float(p_pose["scale"]) - hop)
		_bud_node.position = (p_pose["pos"] as Vector3) + Vector3(0.0, hop, 0.0)
		var s_b: float = float(p_pose["scale"])
		_bud_node.scale = Vector3(s_b, s_b, s_b)
	else:
		_bud_node.visible = false

	# 4. Position the water crystal.
	if b_cell >= 0:
		_water_node.visible = true
		var b_pose: Dictionary = piece_pos.call(b_cell, false, true)
		_water_node.position = b_pose["pos"]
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
	elif local_blast and anim_t < 0.33 and int(before_m.bomb) >= 0:
		_bomb_node.visible = true
		# Ice can carry the fuse to a different cell. Stop at the obstacle's
		# near face, keeping the blast and its preview centred on the fuse.
		var fp := cell_to_local(before_m, before_m.bomb)
		var tp := cell_to_local(before_m, blast.target, blast_height)
		var nudge := cell_to_local(before_m, blast.impact, blast_height) - tp
		var u := smoothstep(0.0, 0.26, anim_t)
		_bomb_node.position = fp.lerp(tp + nudge * 0.10, u) + Vector3.UP * sin(u * PI) * 0.045
		var shrink := maxf(0.001, 1.0 - smoothstep(0.21, 0.33, anim_t))
		_bomb_node.scale = Vector3.ONE * shrink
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
			nested_board.sync_state(state, anim_info, anim_t, is_win)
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
		if int(c[i]) > 0 or pulse_changes.has(i) or (anim_t < 0.48 and destroyed.has(i)):
			active_fires[i] = true
			var rec: Dictionary = _ensure_fire_node(i)
			var fnode: Node3D = rec["node"]
			var fmat: ShaderMaterial = rec["mat"]
			fnode.visible = true
			var f_pose: Dictionary = piece_pos.call(i, false)
			fnode.position = f_pose["pos"]
			var sf: float = float(f_pose["scale"])
			if destroyed.has(i):
				fmat.set_shader_parameter("quench_t", 0.0)
				fnode.scale = Vector3.ONE * maxf(0.001, 1.0 - smoothstep(0.26, 0.48, anim_t))
			elif anim_info.has("undo_fires") and int(anim_info.undo_fires.worlds[layer_index].c[i]) <= 0:
				# As the orbit runs backwards, regrow only the fires it put out.
				var regain := smoothstep(0.13, 0.85, 1.0 - anim_t)
				fmat.set_shader_parameter("quench_t", 1.0 - regain)
				fnode.scale = Vector3.ONE * maxf(0.001, regain)
			elif pulse_changes.has(i):
				var qt: float = clampf(anim_t * 1.35, 0.0, 1.0)
				fmat.set_shader_parameter("quench_t", qt)
				var s_quench: float = sf * (1.0 - qt * qt)
				fnode.scale = Vector3(maxf(0.001, s_quench), maxf(0.001, s_quench), maxf(0.001, s_quench))
			else:
				fmat.set_shader_parameter("quench_t", 0.0)
				fnode.scale = Vector3(sf, sf, sf)

	for old_f in _fire_nodes.keys():
		if active_fires.has(old_f):
			_quench_tails.erase(old_f)
		elif not _quench_tails.has(old_f):
			(_fire_nodes[old_f]["node"] as Node3D).visible = false

	# 8. Mirror and its projected crystal
	if _mirror_node != null:
		var mir_i: int = int(m["mirror"])
		var m_pos: Vector3 = _tile_nodes[mir_i]["pos"]
		var covered: bool = (mir_i == int(m["p"]) or mir_i == int(m["b"]) or mir_i == int(m["gold"]) or int(c[mir_i]) > 0)
		_mirror_node.visible = not covered
		_mirror_node.position = m_pos + Vector3(0.0, 0.02, 0.0)

		var target_i: int = PuzzleEngine.mirror_target(m)
		if _water_node.visible and target_i >= 0 and target_i < c.size() and int(c[target_i]) > -2 and target_i != int(m["gold"]) and b_cell != mir_i:
			var w_p: Vector3 = _water_node.position
			var gx: float = m_pos.x * 2.0 - w_p.x
			var gz: float = m_pos.z * 2.0 - w_p.z
			var gy: float = _tile_nodes[target_i].pos.y + 0.05
			var g_pos: Vector3 = Vector3(gx, gy, gz)
			_mirror_ghost.visible = true
			_mirror_ghost.position = g_pos
			var on_ring: bool = (m["portals"] as Array).has(target_i)
			var gs: float = 0.72 if on_ring else 0.94
			_mirror_ghost.scale = Vector3(gs, gs, gs)
			_mirror_light(_mirror_beam_a, m_pos, w_p)
			_mirror_light(_mirror_beam_b, m_pos, g_pos)
		else:
			_mirror_ghost.visible = false
			_mirror_beam_a.visible = false
			_mirror_beam_b.visible = false

	if _echo_drop != null:
		_sync_echo(m, before_m, anim_info, anim_t, pulse_changes.has(int(m.echo)))

	# 10. Moonlight Shadow Sockets, Beams & Portal-Shadow Relay Visuals
	_update_shadows_and_fx(state, m, anim_info, anim_t)

	# 11. Doorway contacts and drive handles on the courtyard walls
	if layer_index == 1:
		if not is_miniature:
			_tint_sills(state, 1.0, before_state, ease_t)
		_update_drive_arrows(state)

	# 12. PC Hover, Ice Slide Trajectory & 3x3 Bomb Blast Forecast Markers
	_update_tactical_previews(state, m)
	_update_hover_visual()


# The spirit may share a tile with a solid piece. Follow its top through
# the quench, including when replaying exactly the same phase in reverse.
func _echo_anchor(room: Dictionary, cell: int) -> Vector3:
	var anchor := cell_to_local(room, cell)
	if cell == int(room.p):
		anchor += Vector3.UP * 1.12
	elif cell in [int(room.b), int(room.gold), int(room.bomb)] or int(room.c[cell]) > 0:
		anchor += Vector3.UP * 0.95
	return anchor


func _sync_echo(room: Dictionary, prior: Dictionary, anim: Dictionary, t: float, quenching: bool) -> void:
	var reduced := bool(GameData.prefs["reduced"])
	var cell := int(room.echo)
	var at := _echo_anchor(room, cell)
	var d := int(room.pending)
	var size := 1.0
	if quenching:
		at.y -= 0.95 * pow(minf(1.0, 1.35 * t), 2)
	elif anim.has("echo") and not reduced:
		var trace: Dictionary = anim.echo
		var origin := _echo_anchor(prior, int(trace.from))
		var via := int(trace.via)
		if via != cell:
			# Dip into the inlet and rise at the other end. Do not draw
			# a path across the empty space between two islands.
			if t < 0.6:
				at = origin.lerp(cell_to_local(room, via), smoothstep(0.0, 0.6, t))
				size = 1.0 - smoothstep(0.33, 0.6, t)
			else:
				size = smoothstep(0.6, 0.93, t)
		else:
			at = origin.lerp(at, smoothstep(0.0, 1.0, t))
			if via != int(trace.from):
				at.y += sin(PI * t) * 0.16
			elif int(trace.d) >= 0:
				at += Vector3(PuzzleEngine.DX[trace.d], 0, PuzzleEngine.DY[trace.d]) * sin(PI * t) * 0.09
		if t < 0.76:
			d = -1
	var offset := Vector3(PuzzleEngine.DX[d], 0, PuzzleEngine.DY[d]) if d >= 0 else Vector3.ZERO
	_echo_drop.sync_pose(at, at + offset, d >= 0, d >= 0 and PuzzleEngine.echo_step(room) == cell, reduced, size)


# Short, opposing lobes at the mirror. No light bridge across open water.
func _mirror_light(shaft: MeshInstance3D, focus: Vector3, toward: Vector3) -> void:
	var side := toward - focus
	side.y = 0.0
	_place_shaft(shaft, focus + Vector3.UP * 0.16,
			focus + side.limit_length(0.98) + Vector3.UP * 0.60, 1.06)


func _place_shaft(shaft: MeshInstance3D, a: Vector3, b: Vector3, width: float) -> void:
	var diff: Vector3 = b - a
	var dist: float = diff.length()
	if dist < 0.02:
		shaft.visible = false
		return
	shaft.visible = true
	shaft.position = (a + b) * 0.5
	var up_axis: Vector3 = diff / dist
	var ref: Vector3 = Vector3.RIGHT if absf(up_axis.y) > 0.96 else Vector3.UP
	var x_axis: Vector3 = ref.cross(up_axis).normalized()
	var z_axis: Vector3 = x_axis.cross(up_axis).normalized()
	var diameter := maxf(0.46, width)
	shaft.basis = Basis(x_axis * diameter, up_axis * dist, z_axis * diameter)


func _update_shadows_and_fx(state: Dictionary, m: Dictionary, anim_info: Dictionary, anim_t: float) -> void:
	for s_mi in _shadow_pool:
		s_mi.visible = false
	for b_mi in _beam_pool:
		b_mi.visible = false
	for w_mi in _wave_pool:
		w_mi.visible = false

	var reduced := bool(GameData.prefs["reduced"])
	var sh_used: int = 0
	var bm_used: int = 0
	var wv_used: int = 0

	# Keep the solver's actual landing tile, even when a portal relays the light.
	if layer_index == 0:
		var light_state := state
		var strength := 1.0
		var motion: String = anim_info.get("type", "")
		if motion in ["orbit", "blast"] and anim_info.has("before"):
			var pivot := 0.5 if motion == "orbit" else 0.32
			if anim_t < pivot:
				light_state = anim_info.before
			strength = smoothstep(0.0, 0.36 if motion == "orbit" else 0.2, absf(anim_t - pivot))
		var source_room: Dictionary = light_state.worlds[0]
		var projs: Array[Dictionary] = PuzzleEngine.projections(light_state, 0)
		for sh in projs:
			if sh_used >= _shadow_pool.size():
				break
			var src_i: int = int(sh["i"])
			var land_i: int = int(sh["j"])
			var is_water: bool = (src_i == int(source_room["b"]))
			var is_live: bool = bool(sh["live"])
			var via: Variant = sh["via"]

			var smi: MeshInstance3D = _shadow_pool[sh_used]
			sh_used += 1
			smi.visible = true
			var lp: Vector3 = _tile_nodes[land_i].pos
			var source := cell_to_local(source_room, src_i)
			var flow := Vector2(lp.x - source.x, lp.z - source.z)
			if via != null:
				var exit_pos := cell_to_local(m, int(via["exit"]))
				flow = Vector2(lp.x - exit_pos.x, lp.z - exit_pos.z)
			smi.position = lp + Vector3.UP * 0.022
			var smat: ShaderMaterial = smi.material_override as ShaderMaterial
			smat.set_shader_parameter("flow", flow.normalized())
			smat.set_shader_parameter("is_water", is_water)
			smat.set_shader_parameter("show_landing", teach_shadow and is_water and not is_live)
			smat.set_shader_parameter("ripples", is_water and not reduced and not is_miniature)
			smat.set_shader_parameter("is_live", is_live)
			smat.set_shader_parameter("is_relay", via != null)
			smat.set_shader_parameter("fade", strength)

			var tint := Color("#4feadf") if is_water else Color("#ff9755")
			tint.a = strength * (0.35 if is_live else 0.26)
			if bm_used < _beam_pool.size() and not is_miniature:
				var shaft: MeshInstance3D = _beam_pool[bm_used]
				bm_used += 1
				var landing := cell_to_local(m, int(via["entrance"])) if via != null else lp
				(shaft.material_override as ShaderMaterial).set_shader_parameter("tint", tint)
				_place_shaft(shaft, source + Vector3.UP * 0.49, landing + Vector3.UP * 0.035, 1.14)

			# Light disappears into one aperture and resumes from its partner.
			if via != null:
				var ent_i: int = int(via["entrance"])
				var ext_i: int = int(via["exit"])
				if _portal_mats.has(ent_i):
					(_portal_mats[ent_i] as ShaderMaterial).set_shader_parameter("relay_glow", strength)
				if _portal_mats.has(ext_i):
					(_portal_mats[ext_i] as ShaderMaterial).set_shader_parameter("relay_glow", strength)
				if bm_used < _beam_pool.size() and not is_miniature:
					var out_light := _beam_pool[bm_used]
					bm_used += 1
					var aperture := cell_to_local(m, ext_i) + Vector3.UP * 0.32
					(out_light.material_override as ShaderMaterial).set_shader_parameter("tint", tint)
					_place_shaft(out_light, aperture, lp + Vector3.UP * 0.035, 0.94)

	var a_type: String = String(anim_info.get("type", ""))
	var fr: Dictionary = anim_info.get("frame", {})
	if _shadow_flow != null:
		_shadow_flow.sample(_tile_nodes, fr, a_type, anim_t, int(m.b), reduced)
	if a_type == "pulse" or a_type == "link":
		if int(fr.get("layer", -1)) == layer_index:
			for w_v in fr.get("waves", []):
				var wv: Dictionary = w_v
				# The travelling crest replaces the generic flash. Adjacent
				# contacts in the same wave only pulse once the water arrives.
				if wv.get("shadow", false) and _shadow_flow != null and not reduced:
					continue
				if a_type == "link" and not wv.get("mirror", false) and not wv.get("shadow", false):
					continue
				var to_i: int = int(wv["to"])
				var from_i: int = int(wv["from"])
				if to_i >= 0 and wv_used < _wave_pool.size():
					var ring: MeshInstance3D = _wave_pool[wv_used]
					wv_used += 1
					ring.visible = true
					var impact_y := 1.0 if wv.get("stack", false) or wv.get("echo", false) else 0.14
					ring.position = cell_to_local(m, to_i) + Vector3.UP * (impact_y + anim_t * 0.30)
					var s: float = lerpf(0.35, 1.55, anim_t)
					ring.scale = Vector3(s, 0.45, s)
					var tint := Color("#73fff0")
					(ring.material_override as StandardMaterial3D).albedo_color = Color(tint, (1.0 - anim_t) * 0.90)
				if from_i >= 0 and to_i >= 0 and from_i != to_i and bm_used < _beam_pool.size():
					var contact: MeshInstance3D = _beam_pool[bm_used]
					bm_used += 1
					var a_pos: Vector3 = cell_to_local(m, from_i) + Vector3(0.0, 0.36, 0.0)
					var b_pos: Vector3 = cell_to_local(m, to_i) + Vector3(0.0, 0.36, 0.0)
					var is_mir: bool = bool(wv.get("mirror", false))
					var glow := Color("#d1b5ff") if is_mir else Color("#5bfff1")
					glow.a = 0.53 * (1.0 - smoothstep(0.68, 1.0, anim_t))
					(contact.material_override as ShaderMaterial).set_shader_parameter("tint", glow)
					if is_mir or wv.get("shadow", false) or wv.get("via") != null:
						# On overlap, let the meeting tile light up just before the flame.
						if a_type == "link" and wv.get("meet") != null:
							b_pos = cell_to_local(m, int(wv["meet"])) + Vector3.UP * 0.36
						var spread := 0.88 + 0.45 * smoothstep(0.0, 1.0, anim_t)
						_place_shaft(contact, b_pos - Vector3.UP * 0.32, b_pos + Vector3.UP * 0.88, spread)
					else:
						_place_shaft(contact, a_pos, a_pos.lerp(b_pos, clampf(anim_t * 1.4, 0.0, 1.0)), 0.68)


# Only things physically touching this edge at the same height can colour
# it. A fire just above or below a gate must not imply a connection.
func _outside_tint(state: Dictionary, d: int) -> Color:
	var outer: Dictionary = state.worlds[0]
	var cell := PuzzleEngine.mouth(state, d)
	if not PuzzleEngine.level_threshold(state, d):
		return CourtyardFrame.BRONZE
	if int(outer.c[cell]) > 0:
		return Color("#ff493e")
	if cell == int(outer.b):
		return Color("#17d9dd")
	if cell in outer.portals:
		return Color("#ae85ff")
	return CourtyardFrame.FOAM


func _tint_sills(state: Dictionary, reveal: float, before: Dictionary = {}, progress: float = 1.0) -> void:
	for d: int in _sill_edges:
		var finish := _sill_edges[d].material_override as StandardMaterial3D
		var tint := CourtyardFrame.FOAM
		if reveal > 0.0:
			tint = _outside_tint(state, d)
			if not before.is_empty() and progress < 1.0:
				tint = _outside_tint(before, d).lerp(tint, progress)
			tint = CourtyardFrame.FOAM.lerp(tint, reveal)
		if finish.albedo_color != tint:
			finish.albedo_color = tint


func _update_drive_arrows(state: Dictionary) -> void:
	var inner: Dictionary = state.worlds[1]
	# One arrow per possible push from the cat's feet. A corner may
	# offer two choices. The teal threshold itself never gets an arrow.
	for d: int in _drive_arrows:
		var arrow: Node3D = _drive_arrows[d]
		arrow.visible = not _is_win and PuzzleEngine.is_solid_wall(state, inner.p, d) \
				and not PuzzleEngine.drive_target(state, d).has("error")
		if arrow.visible:
			var normal := Vector3(PuzzleEngine.DX[d], 0, PuzzleEngine.DY[d])
			arrow.position = cell_to_local(inner, inner.p) + normal * 0.98 + Vector3.UP * 0.52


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
		if not (adj == int(m["b"]) or adj == int(m["bomb"]) or adj == int(m.gold) or int(m["c"][adj]) > 0):
			continue
		var op: Dictionary = PuzzleEngine.command_for(state, PuzzleEngine.DIRS.substr(d, 1))
		if op.has("error"):
			continue
		# Show the exact local area that will change before the player commits.
		if op.has("blast") and int(op.blast.layer) == layer_index:
			var bl: Dictionary = op["blast"]
			var rm := StandardMaterial3D.new()
			rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			rm.albedo_color = Color("#ffc571")
			var tor := TorusMesh.new()
			tor.inner_radius = 0.322
			tor.outer_radius = 0.364
			tor.rings = 20
			tor.ring_segments = 6
			for r_cell in bl.fires + bl.lowered:
				var flame: bool = bl.fires.has(r_cell)
				var mk := MeshInstance3D.new()
				mk.mesh = tor if flame else TabletopMesh.fuse_band()
				mk.position = cell_to_local(m, int(r_cell), bl.height)
				if flame:
					mk.position.y += 0.986
				mk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
				if not op.has("blast"):
					var mk2: MeshInstance3D = MeshInstance3D.new()
					var tor2: TorusMesh = TorusMesh.new()
					tor2.inner_radius = 0.30
					tor2.outer_radius = 0.42
					mk2.mesh = tor2
					var landing := end_i
					if op.has("warp") and op.warp.entrance == end_i and op.warp.kind == last_mv.kind:
						landing = int(op.warp.exit)
					var offset := 0.99 if last_mv.get("stack", false) else 0.048
					mk2.position = cell_to_local(m, landing) + Vector3.UP * offset
					var im: StandardMaterial3D = StandardMaterial3D.new()
					im.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					im.albedo_color = Color("#e0ffff")
					mk2.material_override = im
					overlay_root.add_child(mk2)
					_preview_markers.append(mk2)


# Pool entries can finish cooling while the player is already moving.
# They are visual only and never become a collision or an undo record.
func finish_quenching(resolved: Dictionary) -> void:
	if bool(GameData.prefs["reduced"]):
		return
	if nested_board != null:
		nested_board.finish_quenching(resolved)
	var cells: Array = resolved["worlds"][layer_index]["c"]
	for i in _fire_nodes:
		var rec: Dictionary = _fire_nodes[i]
		if rec["node"].visible and int(cells[i]) == -1 and not _quench_tails.has(i):
			_quench_tails[i] = float(rec["mat"].get_shader_parameter("quench_t"))


func clear_quench_tails() -> void:
	if _shadow_flow != null:
		_shadow_flow.multimesh.visible_instance_count = 0
	if nested_board != null:
		nested_board.clear_quench_tails()
	for i in _quench_tails:
		_fire_nodes[i]["node"].visible = false
	_quench_tails.clear()


func _process(delta: float) -> void:
	if not _quench_tails.is_empty():
		for i in _quench_tails.keys():
			var t: float = _quench_tails[i] + delta / 0.135
			var rec: Dictionary = _fire_nodes[i]
			if t >= 1.0 or bool(GameData.prefs["reduced"]):
				rec["node"].visible = false
				_quench_tails.erase(i)
			else:
				rec["mat"].set_shader_parameter("quench_t", t)
				rec["node"].scale = Vector3.ONE * (1.0 - t * t)
				_quench_tails[i] = t
	if bool(GameData.prefs["reduced"]):
		return
	_clock += delta

	# Gentle mirror prism spin & bob
	if _mirror_node != null and _mirror_node.visible:
		var pt: Node3D = _mirror_node.find_child("PrismTop", true, false) as Node3D
		var pb: Node3D = _mirror_node.find_child("PrismBot", true, false) as Node3D
		if pt != null:
			pt.rotation.y = _clock * 1.15
		if pb != null:
			pb.rotation.y = _clock * 1.15
