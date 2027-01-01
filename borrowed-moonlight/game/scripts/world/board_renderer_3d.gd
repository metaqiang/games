class_name BoardRenderer3D
extends Node3D

## The outer island and the courtyard share the same board renderer.
## Also used for the live miniature and the corner map.
## Supports:
## - Beveled terraced basalt tiles (z=0/1/2), mineral trim, wet slate, reflective ice slabs
## - Voxel cat, cut crystal, enamel cubes, bombs, mirror and portals
## - Custom shaders (pixel sigils, ice reflections, portal vortex, diffuse cast shadows)
## - Real-time smooth animation poses (walk/hop, push, downhill drop, ice glide + skate wake, portal warp,
##   water wave splashes, shadow beams & portal-shadow relay arcs, mirror ghost and two local light blooms,
##   eight-way blast & terrain collapse, Golden Courtyard walls/gates/contact inlays/drive arrows)
## - Layer-specific blast markers. Ice landings are intentionally unmarked.

const ELEV_STEP: float = 1.0
# A portal disc and its bezel sit above the stone. Light belongs on
# the exposed surface, even if the other end is occupied.
const PORTAL_SURFACE := 0.096

var layer_index: int = 0
var is_miniature: bool = false

# Loaded Blender GLB packed scenes & shaders (const preloads — zero exit leaks)
const _scn_bomb: PackedScene = preload("res://assets/models/brass_bomb.glb")
const _scn_mirror: PackedScene = preload("res://assets/models/mirror_gem.glb")
const _scn_portal: PackedScene = preload("res://assets/models/portal_ring.glb")
const _sh_slate: Shader = preload("res://shaders/moon_slate.gdshader")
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
var teach_reach := false
var _tile_nodes: Dictionary = {}        # cell_i -> {top_mat, wet, ice_mat, pos}
var _portal_mats: Dictionary = {}       # cell_i -> ShaderMaterial
var _portal_nodes: Dictionary = {}      # cell_i -> Node3D
var _piece_nodes: Dictionary = {}       # key -> Node3D
var _bud_node: SproutActor
var _bud_shadow: Node3D
var _lit_tiles: Array[ShaderMaterial] = []
var _water_node: Node3D
var _echo_drop: EchoDrop
var _gold_node: Node3D
var nested_board: BoardRenderer3D
const ENAMEL := preload("res://shaders/enamel.gdshader")
var _bomb_node: Node3D
var _mirror_node: Node3D
var _mirror_ghost: Node3D
var _mirror_beam_a: MeshInstance3D
var _mirror_beam_b: MeshInstance3D
var _hover_mesh: MeshInstance3D
var _fire_nodes: Dictionary = {}        # cell_i -> {node, mat}
var _blossoms: SlateBlossoms
var _burst: BlastBurst
var _shadow_flow: ShadowFlow
var _trace_markers: Array[Node3D] = []
var _sill_rays: Array[MeshInstance3D] = []
var _sill_marks: Array[Node3D] = []
var _shadow_pool: Array[MeshInstance3D] = []
var _beam_pool: Array[MeshInstance3D] = []
var _air_pool: Array[MeshInstance3D] = []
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
var _spill_lights: Array[OmniLight3D] = []
var _reflections: MultiMesh
var _cinders: MultiMesh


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
		# A restart can build a new miniature in this same frame. Detach
		# the previous rails now so names, doorways and colours are unique.
		if n == courtyard_root:
			n.remove_child(ch)


func cell_to_local(m: Dictionary, cell_i: int, elev_override: float = -999.0) -> Vector3:
	var w: int = int(m["w"])
	var h: int = int(m["h"])
	var gx: float = float(cell_i % w) - float(w - 1) * 0.5
	@warning_ignore("integer_division")
	var gz: float = float(cell_i / w) - float(h - 1) * 0.5
	var z_val: float = float(m["z"][cell_i]) if elev_override < -900.0 else elev_override
	return Vector3(gx, z_val * ELEV_STEP, gz)


# Tapping a crystal or flame tip should select its cell. A ground-only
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
		var delta := to_local(origin + direction * distance) - top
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

	# Pick the highest visible surface, including towers before and after a blast.
	var best_cell: int = -999
	var best_dist: float = INF
	for z_lvl in range(int(m.z.max()), -1, -1):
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

	# Allow a little space beyond the gap for touch input.
	if layer_index == 1 and absf(ray_dir.y) > 0.0001:
		var t0: float = -ray_origin.y / ray_dir.y
		if t0 > 0.0:
			var local_h: Vector3 = to_local(ray_origin + ray_dir * t0)
			for d_idx in range((_state["doors"] as Array).size()):
				var d: int = int(_state["doors"][d_idx])
				var normal := Vector3(PuzzleEngine.DX[d], 0, PuzzleEngine.DY[d])
				var edge := float(h if d % 2 == 0 else w) * 0.5
				var outward := local_h.dot(normal) - edge
				var across := absf(local_h.dot(Vector3(normal.z, 0, -normal.x)))
				if across < CourtyardFrame.HALF_GAP and outward >= 0.0 and outward < CourtyardFrame.WALL + 0.55:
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
	_spill_lights.clear()
	_reflections = null
	_cinders = null
	_fire_nodes.clear()
	_blossoms = null
	_burst = null
	_shadow_flow = null
	_trace_markers.clear()
	_sill_rays.clear()
	_sill_marks.clear()
	_shadow_pool.clear()
	_lit_tiles.clear()
	_beam_pool.clear()
	_air_pool.clear()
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
	if layer_index == 0 and not is_miniature:
		_blossoms = SlateBlossoms.new()
		_blossoms.plant(state, _tile_nodes, island_idx)
		terrain_root.add_child(_blossoms)
	if layer_index == 1:
		_build_courtyard_frame(m, state)
	_build_persistent_pieces(m, state)
	_build_fx_pools()
	if layer_index == 0 and not is_miniature:
		_build_reflections(m)
	if worlds.size() > 1:
		# Only the outer board emits. The miniature receives light at its center.
		for slot in 2:
			var tint := Color("#63fff2") if slot == 1 else Color("#ff9168")
			var shaft := _make_shaft(Color(tint, 0.37))
			fx_root.add_child(shaft)
			_sill_rays.append(shaft)
			_sill_marks.append(_light_mark(tint, false))
	_shadow_flow = ShadowFlow.new()
	fx_root.add_child(_shadow_flow)
	sync_state(state, {}, 1.0, false)


# Painted on the top face in board coordinates so the mineral flecks stay
# put when the camera turns. Keep the central landing area quiet for shadows.
static var _slate_samples: Dictionary = {}


static func _slate_texture(pattern: int, brass: bool) -> Texture2D:
	var key := pattern + (8 if brass else 0)
	if _slate_samples.has(key):
		return _slate_samples[key]
	var img := Image.create_empty(32, 32, false, Image.FORMAT_RGB8)
	for y in 32:
		for x in 32:
			var inset := mini(mini(x, 31 - x), mini(y, 31 - y))
			var vein := posmod(x * 37 + y * 71 + x * y + pattern * 109, 113)
			var tone := lerpf(0.98, 0.87, y / 31.0)
			if inset <= 1:
				tone = 0.70 if y > 27 else 0.92
			elif inset == 2:
				tone = 1.0 if y < 25 else 0.79
			elif inset == 3 and vein < 66:
				tone -= 0.028
			elif vein < 5 or vein > 110:
				tone += 0.012 if vein < 5 else -0.016
			var colour := Color(tone, tone, minf(1.0, tone + 0.045))
			var u := 31 - x if pattern % 2 else x
			var v := 31 - y if pattern & 2 else y
			# Thin mica inclusions run in clusters, brightest on a chipped
			# lip. Keep the centre quiet for the actual puzzle projection.
			if inset >= 2:
				var row := v + floori(u * 0.28) + pattern * 7
				var seam := posmod(row, 13)
				var span := posmod(u + 5 * floori(row / 13.0), 19)
				if span <= 6 and inset <= 8:
					if seam == 0:
						colour = colour.darkened(0.094 if span < 4 else 0.038)
					elif seam == 1 and span in [1, 2, 4]:
						colour = colour.lightened(0.73)
				if inset <= 4 and vein in [4, 13, 28, 79]:
					colour = colour.darkened(0.14)
			# Hairline fractures enter from a single corner. Stop well
			# short of the centre, leaving both types of landing legible.
			if not brass and pattern in [1, 4, 7] and v < 11:
				var distance := u - (5 + pattern + int(v * 0.54) - int(v >= 6) * 2)
				if distance == 0 or (pattern == 4 and v > 5 and v < 9 and distance == 6 - v):
					colour = colour.darkened(0.29 if v <= 4 else 0.122)
				elif distance == 1 and v < 8:
					colour = colour.lightened(0.27)
			if not brass and pattern in [3, 6] and inset < 3 and u < 12 and v < 7 and vein < 61:
				colour = colour.lerp(Color("#708e71"), 0.54)
			if not brass and pattern == 6 and u > 1 and v > 1 and u + v < 7:
				colour = colour.lerp(Color("#91c8ad"), 0.25)
			if brass and u > 2 and v > 2 and u + v < 10 and (u == 3 or v == 3):
				colour = Color("#c59770")
			img.set_pixel(x, y, colour)
	img.generate_mipmaps()
	var sample := ImageTexture.create_from_image(img)
	_slate_samples[key] = sample
	return sample


func _build_terrain(m: Dictionary) -> void:
	const Grid := preload("res://scripts/world/district_lights.gd")
	var district := int(GameData.get_island(_island_idx).previous_id)
	var slab_color := Grid.STONE[district]
	# One progression of value for each height, continuous through the gate.
	# Only the hairline inlay and brass case identify the nested courtyard.
	var shelf_cols: Array[Color] = [
		slab_color, slab_color.lerp(Color("#d6ebff"), 0.43),
		slab_color.lerp(Color("#e4f1ff"), 0.73)
	]
	var cliff_mat := ShaderMaterial.new()
	cliff_mat.shader = preload("res://shaders/wet_masonry.gdshader")
	cliff_mat.set_shader_parameter("mineral", Grid.DEEP[district].lerp(slab_color, 0.31))
	cliff_mat.set_shader_parameter("shore", layer_index == 0)
	cliff_mat.set_shader_parameter("tide", IslandLagoon.WATERLINE)

	var basalt_mat := ShaderMaterial.new()
	basalt_mat.shader = cliff_mat.shader
	basalt_mat.set_shader_parameter("mineral", slab_color.lerp(Grid.DEEP[district], 0.21))
	basalt_mat.set_shader_parameter("strata", true)

	var trim_mat: StandardMaterial3D = StandardMaterial3D.new()
	trim_mat.albedo_color = Grid.DEEP[district].lerp(slab_color, 0.36)
	trim_mat.roughness = 0.65

	var inner_block_mat: StandardMaterial3D = StandardMaterial3D.new()
	inner_block_mat.albedo_color = Grid.DEEP[district].lerp(slab_color, 0.22)
	inner_block_mat.roughness = 0.55
	inner_block_mat.metallic = 0.25

	var c: Array = m["c"]
	var z_arr: Array = m["z"]
	var ice_arr: Array = m["ice"]
	var portals: Array = m["portals"]

	var top_box := TabletopMesh.slate()

	for i in range(c.size()):
		if int(c[i]) == -2:
			# Inside Golden Courtyard, fill solid '#' cells with recessed steel blocks.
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

		var base_col := shelf_cols[clampi(elev, 0, shelf_cols.size() - 1)]
		var top_mat: ShaderMaterial = null
		var ice_mat: ShaderMaterial = null
		if is_ice:
			ice_mat = ShaderMaterial.new()
			ice_mat.shader = _sh_ice
			ice_mat.set_shader_parameter("cell", pos)
			ice_mat.set_shader_parameter("miniature", is_miniature)
			slab.material_override = ice_mat
		else:
			top_mat = ShaderMaterial.new()
			top_mat.shader = _sh_slate
			var pattern := posmod(i * 19 + int(i / m.w) * 3 + int(i / 7) * 5 + _island_idx, 8)
			top_mat.set_shader_parameter("slate", _slate_texture(pattern, layer_index == 1))
			top_mat.set_shader_parameter("rock", base_col)
			top_mat.set_shader_parameter("cell", pos)
			top_mat.set_shader_parameter("brass", layer_index == 1)
			top_mat.set_shader_parameter("miniature", is_miniature)
			slab.material_override = top_mat
		terrain_root.add_child(slab)

		_tile_nodes[i] = {
			"surface": ice_mat if is_ice else top_mat, "platform": slab, "column": plinth, "collar": collar,
			"blocks": blocks, "shelf_cols": shelf_cols,
			"top_mat": top_mat,
			"ice_mat": ice_mat,
			"wet": false,
			"pos": pos
		}

		if m.gaps.has(i):
			slab.visible = false
			plinth.visible = false
			if collar != null:
				collar.visible = false
			_tile_nodes[i].deck = _build_bridge(pos, m.trait == "ferry")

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


# Sparse luminous joinery matches the pixel scale of the water crest.
func _inlay(parent: Node3D, at: Vector3, size: Vector3, tint: Color) -> void:
	var node := MeshInstance3D.new()
	var block := BoxMesh.new()
	block.size = size
	node.mesh = block
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = tint
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = at
	parent.add_child(node)


func _build_bridge(pos: Vector3, ferry: bool) -> Node3D:
	var deck := Node3D.new()
	deck.name = "MoonBridge"
	deck.position = pos
	terrain_root.add_child(deck)
	for x in [-1, 1]:
		for z in [-1, 1]:
			_inlay(terrain_root, pos + Vector3(x * 0.433, -0.042, z * 0.433),
					Vector3(0.09, 0.08, 0.09), Color("#ffe193") if ferry else Color("#baaa7b"))
			if ferry:
				_inlay(terrain_root, pos + Vector3(x * 0.30, -0.042, z * 0.433),
						Vector3(0.075, 0.08, 0.09), Color("#ffe193"))
	for plank in range(-2, 3):
		_inlay(deck, Vector3(0.0, -0.048, plank * 0.195), Vector3(0.94, 0.096, 0.174),
				Color("#1a8397") if plank % 2 == 0 else Color("#236b84"))
	for x in [-1, 1]:
		_inlay(deck, Vector3(x * 0.435, 0.004, 0.0), Vector3(0.075 if ferry else 0.055, 0.024, 0.79),
				Color("#ffcf66") if ferry else Color("#87fff2"))
	if ferry:
		# Stepped crescent inlaid just above the translucent water shadow.
		var gold := Color("#ffedab")
		_inlay(deck, Vector3(-0.18, 0.034, 0), Vector3(0.105, 0.02, 0.23), gold)
		for z in [-1, 1]:
			_inlay(deck, Vector3(-0.105, 0.034, 0.145 * z), Vector3(0.135, 0.02, 0.086), gold)
			_inlay(deck, Vector3(0.03, 0.034, 0.205 * z), Vector3(0.17, 0.02, 0.08), gold)
			_inlay(deck, Vector3(0.149, 0.034, 0.152 * z), Vector3(0.072, 0.02, 0.058), gold)
	return deck


func _light_mark(tint: Color, memory: bool) -> Node3D:
	var mark := Node3D.new()
	fx_root.add_child(mark)
	for i in 4:
		var arm := Node3D.new()
		mark.add_child(arm)
		arm.rotation.y = i * PI * 0.5
		if memory:
			_inlay(arm, Vector3(0.0, 0.0, 0.34), Vector3(0.25, 0.034, 0.062), tint)
			_inlay(arm, Vector3(0.22, 0.0, 0.22), Vector3(0.11, 0.034, 0.11), Color("#849eea"))
			_inlay(arm, Vector3(0.0, 0.0, 0.061), Vector3(0.08, 0.04, 0.14), Color("#e1faff"))
		else:
			_inlay(arm, Vector3(0.285, 0.0, 0.37), Vector3(0.23, 0.045, 0.065), tint)
			_inlay(arm, Vector3(0.37, 0.0, 0.25), Vector3(0.065, 0.045, 0.17), tint)
	return mark


func _sync_light(state: Dictionary, windows: Array[Dictionary], moving: Dictionary, strength: float) -> void:
	var outer: Dictionary = state.worlds[0]
	if layer_index == 0:
		for gap: int in outer.gaps:
			_tile_nodes[gap].deck.visible = gap == outer.bridge
			_tile_nodes[gap].deck.position = _tile_nodes[gap].pos
		# Reuse one inlay per remembered surface. The same snapshot drives
		# the main board and miniature, including at the pivot of an undo.
		while _trace_markers.size() < outer.trace.size():
			_trace_markers.append(_light_mark(Color("#a6edfc"), true))
		for i in _trace_markers.size():
			var mark := _trace_markers[i]
			mark.visible = i < outer.trace.size()
			if mark.visible:
				mark.position = cell_to_local(outer, outer.trace[i]) + Vector3.UP * _mark_lift(outer, outer.trace[i], 0.042)
	if _sill_rays.is_empty():
		return
	for k in _sill_rays.size():
		_sill_rays[k].visible = false
		_sill_marks[k].visible = false
	for ray: Dictionary in windows:
		var which := int(ray.blue)
		var start: Vector3
		var end: Vector3
		if layer_index == 0:
			# Follow the actual crystal, flame and moving miniature. The
			# orientation of the doorway has no effect on the receiver.
			var source: int = moving.get(ray.src, ray.src)
			if not ray.blue and not _fire_nodes.has(source):
				continue
			var emitter: Node3D = _water_node if ray.blue else _fire_nodes[source].node
			if not emitter.visible:
				continue
			start = emitter.position + Vector3.UP * 0.87 * emitter.scale.y
			# The miniature has already placed the mark on the visible
			# surface. Project that exact point through both transforms.
			end = _gold_node.transform * (nested_board.transform * nested_board._sill_marks[which].position)
		else:
			var d := Vector3(PuzzleEngine.DX[ray.d], 0.0, PuzzleEngine.DY[ray.d])
			var room: Dictionary = state.worlds[1]
			var lift := _mark_lift(room, ray.dst, 0.052)
			end = cell_to_local(room, ray.dst) + Vector3.UP * lift
			start = end + Vector3.UP * 2.4 - d * 0.82
			_sill_marks[which].visible = strength > 0.001
			_sill_marks[which].position = end
			_sill_marks[which].scale = Vector3.ONE * maxf(0.001, strength)
		if not is_miniature:
			var tint := Color("#63fff2") if ray.blue else Color("#ff9168")
			(_sill_rays[which].material_override as ShaderMaterial).set_shader_parameter("tint", Color(tint, 0.37 * strength))
			_place_shaft(_sill_rays[which], start, end, 0.71)
			_cap_shaft(_sill_rays[which], Vector3.DOWN)


func _build_courtyard_frame(m: Dictionary, state: Dictionary) -> void:
	var district := int(GameData.get_island(_island_idx).previous_id)
	courtyard_root.add_child(CourtyardFrame.new().build(m, state.gates, district))
	for d in 4:
		var edge := float(m.h if d % 2 == 0 else m.w) * 0.5
		var open_door := (state.gates as Dictionary).has(d)
		if open_door:
			var trim := Node3D.new()
			trim.name = "GoldTrim_%d" % d
			courtyard_root.add_child(trim)
			trim.rotation.y = PI - d * PI * 0.5
			var rim := edge + CourtyardFrame.WALL * 0.5
			for side: int in [-1, 1]:
				_inlay(trim, Vector3(side * 0.68, 0.475, rim), Vector3(0.22, 0.11, 0.22), Color("#ffe3a0"))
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
	var material := ShaderMaterial.new()
	material.shader = ENAMEL
	material.set_shader_parameter("water", water)
	var body := MeshInstance3D.new()
	body.name = "Enamel"
	# Only the puzzle ray casts a piece's silhouette. An opaque sun shadow
	# would imply another landing, even on level ground.
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.mesh = TabletopMesh.piece(water)
	body.material_override = material
	holder.add_child(body)
	# Keep the reflection local. A light in the cutaway would still have a
	# world-space radius and bathe the entire gate and outer board in colour.
	if not is_miniature:
		var pool := OmniLight3D.new()
		pool.name = "EnamelBounce"
		pool.light_color = Color("#50ddeb") if water else Color("#ff913b")
		pool.light_specular = 0.32
		pool.position.y = 0.48 if water else 0.57
		pool.omni_attenuation = 1.3
		pool.omni_range = 1.45 if water else 1.85
		pool.light_energy = 0.0
		holder.add_child(pool)
		_spill_lights.append(pool)
	return material


func _build_reflections(room: Dictionary) -> void:
	# One batch of small planes below the deck, even for the largest chain.
	# A fire may come through the door, so reserve all current pieces.
	var faces := MultiMeshInstance3D.new()
	faces.name = "ReflectedEnamel"
	_reflections = MultiMesh.new()
	_reflections.transform_format = MultiMesh.TRANSFORM_3D
	_reflections.use_custom_data = true
	_reflections.mesh = PlaneMesh.new()
	_reflections.instance_count = PuzzleEngine.remaining(_state) + 1
	_reflections.visible_instance_count = 0
	faces.multimesh = _reflections
	faces.extra_cull_margin = 6.0
	faces.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sheen := ShaderMaterial.new()
	sheen.shader = preload("res://shaders/reflected_enamel.gdshader")
	sheen.set_shader_parameter("waterline", IslandLagoon.WATERLINE)
	var gaps := PackedVector2Array()
	for i: int in room.gaps:
		var gap := cell_to_local(room, i) - CameraRig.deck_center(room)
		gaps.append(Vector2(gap.x, gap.z))
	sheen.set_shader_parameter("gap_count", gaps.size())
	gaps.resize(64)
	sheen.set_shader_parameter("gaps", gaps)
	sheen.render_priority = -99
	faces.material_override = sheen
	fx_root.add_child(faces)

	# One batch for every glowing landing. A ray ending in a gap, on
	# another piece, or behind a wall never owns embers on the ground.
	var sparks := MultiMeshInstance3D.new()
	sparks.name = "FireShadowEmbers"
	_cinders = MultiMesh.new()
	_cinders.transform_format = MultiMesh.TRANSFORM_3D
	_cinders.use_custom_data = true
	_cinders.mesh = QuadMesh.new()
	_cinders.instance_count = 3 * _reflections.instance_count
	_cinders.visible_instance_count = 0
	sparks.multimesh = _cinders
	sparks.extra_cull_margin = 1.0
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var spark_mat := ShaderMaterial.new()
	spark_mat.shader = preload("res://shaders/cinders.gdshader")
	sparks.material_override = spark_mat
	fx_root.add_child(sparks)


func _sync_spill() -> void:
	var count := 0
	for pool in _spill_lights:
		var piece := pool.get_parent_node_3d()
		if piece.visible:
			var size := clampf(piece.scale.x, 0.0, 1.0)
			var crystal := piece == _water_node
			# Light reaches the riser next to the flame. Shrink its footprint
			# with the dying flame, independently of the puzzle projection.
			pool.light_energy = (0.38 if crystal else 0.78) * size * size
			pool.omni_range = (1.45 if crystal else 1.85) * maxf(0.05, size)
			if _reflections != null and size > 0.02 and count < _reflections.instance_count:
				_reflections.set_instance_transform(count, Transform3D(Basis.IDENTITY, piece.position))
				_reflections.set_instance_custom_data(count, Color(float(piece == _water_node), size, 0, 1))
				count += 1
	if _reflections != null:
		_reflections.visible_instance_count = count


func _build_persistent_pieces(m: Dictionary, state: Dictionary) -> void:
	_bud_node = SproutActor.new()
	_bud_node.name = "PixelCat"
	pieces_root.add_child(_bud_node)
	# A pose anchor for the shared entrance animation, never a shadow disc.
	_bud_shadow = Node3D.new()
	_bud_shadow.name = "GroundContact"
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
	if int(m["bomb"]) >= 0 and _scn_bomb != null:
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
	for key: String in ["platform", "column", "collar"]:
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


# The final pullback uses the same aperture as a threshold crossing, but
# keeps the camera anchored to the cat's actual place inside the case.
func frame_courtyard(inside: Dictionary, t: float) -> Dictionary:
	var outer: Dictionary = inside.worlds[0]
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
	var foot := to_local(nested_board.to_global(nested_board.cell_to_local(inner, inner.p)))
	return {"start": foot, "end": foot, "foot": foot, "focus": focus, "extent": extent}


func cross_threshold(outside: Dictionary, inside: Dictionary, t: float, motion: Dictionary) -> Dictionary:
	var travel := frame_courtyard(inside, t)
	var outer: Dictionary = outside.worlds[0]
	var inner: Dictionary = inside.worlds[1]
	var focus := float(travel.focus)
	var k := nested_board.scale.x
	var anchor := cell_to_local(outer, outer.gold)
	var stance := _doorstep(outside)
	var start := cell_to_local(outer, outer.p) + Vector3(stance.x, 0, stance.z)
	var end: Vector3 = travel.end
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
	travel.start = start
	travel.foot = foot
	_set_contacts(outer)
	nested_board._set_contacts(inner)
	return travel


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


func _make_projection(quad: PlaneMesh) -> MeshInstance3D:
	var mark := MeshInstance3D.new()
	mark.mesh = quad
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = _sh_shadow
	mark.material_override = mat
	mark.visible = false
	shadows_root.add_child(mark)
	return mark


func _build_fx_pools() -> void:
	# Full-cell pools of transmitted light. Their feather stays inside the tile.
	var quad: PlaneMesh = PlaneMesh.new()
	quad.size = Vector2.ONE
	for _i in range(24):
		_shadow_pool.append(_make_projection(quad))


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
	var tones: Array[Color] = td.shelf_cols
	if td.ice_mat != null:
		(td.ice_mat as ShaderMaterial).set_shader_parameter("cell", td.pos)
	if td.top_mat != null:
		var stone := td.top_mat as ShaderMaterial
		stone.set_shader_parameter("cell", td.pos)
		var tier_color := tones[clampi(height, 0, tones.size() - 1)]
		stone.set_shader_parameter("rock", tier_color.lerp(tones[mini(height + 1, tones.size() - 1)], rise - height))
	if _portal_nodes.has(i):
		_portal_nodes[i].position.y = y + 0.005


# A cat reaches the lip before its hind paws leave the lower stone. In
# descent the front paws clear the edge before gravity takes over. Sample
# the same path backwards for undo, including the pause at touchdown.
static func _ledge_pose(start: Vector3, end: Vector3, t: float) -> Dictionary:
	var rise := end.y - start.y
	var climbing := rise > 0.0
	var travel := smoothstep(0.20, 0.90, t) if climbing else smoothstep(0.0, 0.77, t)
	var pos := start.lerp(end, travel)
	var lift := smoothstep(0.095, 0.46, t) if climbing else pow(clampf((t - 0.52) / 0.30, 0.0, 1.0), 2)
	var spring := smoothstep(0.18, 0.84, t) if climbing else smoothstep(0.06, 0.76, t)
	pos.y = start.y + rise * lift + 0.12 * sin(PI * spring)
	var ground := start.y if travel < 0.5 else end.y
	return {"pos": pos, "rise": rise, "ground": ground, "scale": 1.0}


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
	var cargo: Array = anim_info.get("moves", [])
	var load_factor := 1.25 if cargo.size() > 1 or a_type == "drive" else 1.0
	if a_type in ["push", "slide"] and not cargo.is_empty() and not GameData.prefs.reduced:
		# Share the travel curve so the paws and the block stay together.
		# Let ice, falls and threshold crossings keep their own timing.
		var grounded: bool = before_m.p >= 0 and m.p >= 0 and before_m.z[before_m.p] == m.z[m.p]
		for piece: Dictionary in cargo:
			if piece.get("glide", 0) > 0:
				load_factor = 0.65
				grounded = false
			if piece.l != layer_index or piece.tl != layer_index or before_m.z[piece.from] != m.z[piece.to]:
				grounded = false
		if grounded:
			ease_t = smoothstep(0.12 * load_factor, 0.95, anim_t)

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
		if td["ice_mat"] != null:
			var ice := td["ice_mat"] as ShaderMaterial
			ice.set_shader_parameter("is_dyed", 1.0 if is_dyed else 0.0)
			if m.moon.has(cell_i):
				ice.set_shader_parameter("moon_phase", 1.0 if PuzzleEngine.can_glide(m, cell_i, state.view) else 2.0)
		elif td["top_mat"] != null and td.wet != is_dyed:
			td.wet = is_dyed
			(td.top_mat as ShaderMaterial).set_shader_parameter("wet", is_dyed)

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
			if is_actor and not local_blast and not GameData.prefs.reduced:
				return _ledge_pose(src_p, dst_p, cat_t)
			# Cargo and the floor of a collapsing bomb tile have independent timing.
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
		if anim_info.get("ferry", false) and not GameData.prefs.reduced:
			# In board space the ferry follows the counter-rotating water ray.
			# Sampling this same arc backwards also handles undo.
			var pivot := cell_to_local(m, m.b)
			var start := cell_to_local(before_m, before_m.p)
			var end := cell_to_local(m, m.p)
			var arc := (start - pivot).rotated(Vector3.UP, -float(anim_info.spin) * PI * 0.5 * ease_t)
			# Lift the planks clear of the quay as the corners sweep past.
			var lift := 0.13 * sin(PI * ease_t)
			p_pose.pos = Vector3(pivot.x + arc.x, lerpf(start.y, end.y, ease_t) + lift, pivot.z + arc.z)
		var stance := _doorstep(state)
		if is_step and int(before_m.p) >= 0:
			stance = _doorstep(before_state).lerp(stance, ease_t)
		p_pose.pos += Vector3(stance.x, 0, stance.z)
		p_pose.scale *= stance.w
		var pushing := not (anim_info.get("moves", []) as Array).is_empty()
		var rise := float(p_pose.get("rise", 0.0))
		var hop := 0.0
		if is_step and is_zero_approx(rise) and not GameData.prefs.reduced:
			hop = sin(PI * cat_t) * (0.045 if pushing else 0.16)
		var d_step := int(anim_info.get("d", -1))
		var direction := Vector2.ZERO
		if d_step >= 0 and d_step < 4:
			direction = Vector2(PuzzleEngine.DX[d_step], PuzzleEngine.DY[d_step])
		# Cell parity chooses the leading paw independently of frame rate.
		var paw := 1.0 if ((p_cell % int(m.w)) + floori(float(p_cell) / int(m.w))) % 2 == 0 else -1.0
		_bud_node.set_motion(direction.x, direction.y, is_step, cat_t, pushing, is_win, rise, paw, load_factor)
		var foot: Vector3 = p_pose.pos
		var ground := float(p_pose.get("ground", foot.y))
		_bud_shadow.position = Vector3(foot.x, ground, foot.z) + Vector3(0, 0.028, 0.065) * stance.w
		var cast_scale := maxf(0.001, float(p_pose.scale) - hop - 0.32 * clampf(foot.y - ground, 0.0, 1.0))
		_bud_shadow.scale = Vector3(1.0, 1.0, 0.66) * cast_scale
		_bud_node.position = foot + Vector3.UP * hop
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

		var target_i: int = PuzzleEngine.mirror_cell(m)
		if _water_node.visible and target_i >= 0 and b_cell != mir_i:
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
	_sync_spill()
	_set_contacts(m)
	_update_shadows_and_fx(state, m, anim_info, anim_t)

	# 11. Doorway contacts and drive handles on the courtyard walls
	if layer_index == 1:
		if not is_miniature:
			_tint_sills(state, 1.0, before_state, ease_t)
		_update_drive_arrows(state)

	# 12. PC Hover, Ice Slide Trajectory & 3x3 Bomb Blast Forecast Markers
	_update_tactical_previews(state, m)
	_update_hover_visual()


func _set_contacts(room: Dictionary) -> void:
	# Work from the actual poses, including warp scale, falls and undo. The
	# nearest solid per tile and its four edges suffice for this short range.
	var nearest: Dictionary = {}
	var sources := {}
	var heights: Dictionary = {}
	var pieces: Array[Node3D] = [_water_node, _bomb_node, _gold_node, _mirror_node]
	for item: Dictionary in _fire_nodes.values():
		if item.node.visible:
			pieces.append(item.node)
	var width: int = room.w
	var depth: int = room.h
	for piece: Node3D in pieces:
		if piece == null or not piece.visible or piece.scale.x < 0.015:
			continue
		var pos: Vector3 = piece.position
		var gx: float = pos.x + (width - 1) * 0.5
		var gz: float = pos.z + (depth - 1) * 0.5
		var radius: float = 0.42 if piece != _bomb_node and piece != _mirror_node else 0.29
		for z: int in range(maxi(0, floori(gz)), mini(depth, ceili(gz) + 1)):
			for x: int in range(maxi(0, floori(gx)), mini(width, ceili(gx) + 1)):
				var index: int = z * width + x
				if not _tile_nodes.has(index):
					continue
				var diff: Vector3 = pos - Vector3(_tile_nodes[index].pos)
				var size_now: float = minf(1.0, piece.scale.x)
				var weight: float = size_now * (1.0 - smoothstep(0.02, 0.58, absf(diff.y)))
				var candidate := Vector4(diff.x, diff.z, radius * size_now, weight)
				if weight <= 0 or (nearest.has(index) and nearest[index].w >= weight and heights[index] < diff.length_squared()):
					continue
				nearest[index] = candidate
				heights[index] = diff.length_squared()
				sources[index] = 1.0 if piece == _water_node else (0.0 if piece in [_gold_node, _bomb_node, _mirror_node] else -1.0)
	for key: int in _tile_nodes:
		var info: Dictionary = _tile_nodes[key]
		var mat: ShaderMaterial = info.surface
		var centre: Vector3 = info.pos
		var paw := Vector4.ZERO
		if _bud_node.visible:
			var delta: Vector3 = _bud_node.position - centre
			if absf(delta.x) < 1.1 and absf(delta.z) < 1.1 and absf(delta.y) < 0.62:
				var lift := 1.0 - smoothstep(0.0, 0.54, absf(delta.y))
				paw = Vector4(delta.x, delta.z, _bud_node.scale.x * (1.22 - 0.22 * lift), lift * _bud_node.scale.x)
		var block: Vector4 = nearest.get(key, Vector4.ZERO)
		var source: float = sources.get(key, 0.0)
		if info.get("source") != source:
			mat.set_shader_parameter("source_tint", source)
			info.source = source
		var sides := Vector4.ZERO
		var heat := Vector4.ZERO
		for axis: int in 4:
			var adj: int = key + [-1, -width, 1, width][axis]
			if not _tile_nodes.has(adj) or room.gaps.has(adj):
				continue
			var shift: Vector3 = Vector3(_tile_nodes[adj].pos) - centre
			if absf(shift.x) > 1.01 or (absf(shift.x) > 0.01 and absf(shift.z) > 0.01):
				continue
			# The four edges collect light independently. A torch can
			# warm two sides of a corner without creating a second ray.
			if sources.get(adj, 0.0) < 0.0:
				var flame: Vector4 = nearest[adj]
				var offset := absf(flame.x) + absf(flame.y)
				# A lower flame lights the riser, not the upper floor.
				var altitude := 1.0 - smoothstep(0.04, 1.24 if shift.y > 0.0 else 0.85, absf(shift.y))
				heat[axis] = altitude * flame.w * maxf(0.0, 1.0 - offset)
			if shift.y > 0.0:
				sides[axis] = minf(shift.y, 1.0)
			elif is_zero_approx(shift.y) and nearest.has(adj):
				var b: Vector4 = nearest[adj]
				sides[axis] = b.w * 0.62 * (1.0 - smoothstep(0.0, 0.55, absf(b.x) + absf(b.y)))
		if info.get("heat") != heat:
			mat.set_shader_parameter("heat_edges", heat)
			info.heat = heat
		if info.get("paw") != paw:
			mat.set_shader_parameter("paw_contact", paw)
			info.paw = paw
		if info.get("box") != block:
			mat.set_shader_parameter("box_contact", block)
			info.box = block
		if info.get("sides") != sides:
			mat.set_shader_parameter("contact_edges", sides)
			info.sides = sides
	if _bud_node.visible:
		_bud_node.set_firelight(_fire_nodes)


# Follow the top of the shared tile through quench and undo.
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
	_echo_drop.sync_pose(at, at + offset, d >= 0, d >= 0 and PuzzleEngine.echo_step(room) == cell, reduced, size, cell_to_local(room, cell).y)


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


# Allocate to the high-water mark of this board and reuse on every pose.
func _shaft_at(index: int) -> MeshInstance3D:
	if index == _beam_pool.size():
		var shaft := _make_shaft()
		fx_root.add_child(shaft)
		_beam_pool.append(shaft)
	var ray := _beam_pool[index]
	var mist := ray.material_override as ShaderMaterial
	mist.set_shader_parameter("stop_plane", Vector4(0, 0, 0, 1))
	mist.set_shader_parameter("meeting", Vector4.ZERO)
	return ray


# A sloping box extends beyond its centreline. Clip the volume itself at
# the contact plane, so even the soft edge cannot light the far side.
func _cap_shaft(shaft: MeshInstance3D, normal: Vector3) -> void:
	var axes := shaft.basis
	var n := Vector3(normal.dot(axes.x), normal.dot(axes.y), normal.dot(axes.z))
	(shaft.material_override as ShaderMaterial).set_shader_parameter("stop_plane", Vector4(n.x, n.y, n.z, 0.5 * n.y))


# The light, pooling colour and moving water meet on the same enamel.
func contact_point(room: Dictionary, wave: Dictionary) -> Vector3:
	var tile: int = wave.meet
	if wave.get("special") == "memory":
		return cell_to_local(room, tile) + Vector3.UP * _surface_lift(tile, 0.035)
	return ShadowFlow.crown(cell_to_local(room, tile), _receiver_scale(room, tile))


# Between grid poses the emitter can sweep diagonally past a corner or
# approach the very wall stopping it. Restrict the moving beam to the
# visible solids, without inventing a gameplay receiver mid-animation.
func _moving_solids() -> Array[AABB]:
	var solids: Array[AABB] = []
	if GameData.prefs.reduced or _anim_t <= 0.0 or _anim_t >= 1.0 \
			or _anim_info.get("type", "") not in ["orbit", "push", "slide", "drive", "blast", "load", "unload"]:
		return solids
	for tile: Dictionary in _tile_nodes.values():
		var pos: Vector3 = tile.pos
		if pos.y > 0:
			solids.append(AABB(Vector3(pos.x - 0.48, 0, pos.z - 0.48), Vector3(0.96, pos.y, 0.96)))
	if _gold_node != null and _gold_node.visible:
		var inner: Dictionary = _state.worlds[1]
		var footprint := (Vector3(inner.w, 0, inner.h) + Vector3(2 * CourtyardFrame.WALL,
				CourtyardFrame.DEPTH + 0.42, 2 * CourtyardFrame.WALL)) * nested_board.scale * _gold_node.scale
		solids.append(AABB(_gold_node.position - footprint * Vector3(0.5, 0, 0.5), footprint))
	var pieces: Array[Node3D] = [_water_node, _bomb_node]
	for ember: Dictionary in _fire_nodes.values():
		pieces.append(ember.node)
	for block in pieces:
		if block.visible:
			solids.append(AABB(block.position - Vector3(0.48, 0, 0.48) * block.scale, block.scale * 0.96))
	return solids


func _receiver_scale(room: Dictionary, cell: int) -> float:
	if cell == room.b:
		return _water_node.scale.x
	if _fire_nodes.has(cell) and _fire_nodes[cell].node.visible:
		return _fire_nodes[cell].node.scale.x
	return 1.0


func _cast_beam(index: int, piece: Node3D, direction: Vector3, water: bool, room: Dictionary, path: Dictionary, pair: Dictionary, solids: Array[AABB], strength: float) -> int:
	var size := piece.scale.x
	if not piece.visible or size < 0.01:
		return index
	var origin := piece.position
	var tint := Color("#4feadf") if water else Color("#ff7850")
	var alpha := 0.32 if water else 0.27
	if not path.is_empty():
		var blocked := path.has("top")
		var cell: int = path.j if blocked or path.via == null else path.via.entrance
		var live: bool = not blocked and path.live and path.via == null
		var endpoint := origin + direction * float(path.span)
		var ground: float = _tile_nodes[cell].pos.y
		endpoint.y = ground + _surface_lift(cell, 0.035)
		var start := origin + (Vector3.UP * 0.57 + direction * 0.24) * size
		var normal := Vector3.DOWN
		if path.get("top_hit", false) or live:
			# Aim from the tapered tip to clear even a two-storey drop.
			start = ShadowFlow.pour_edge(origin, direction, size)
			endpoint.y = ground
			endpoint = ShadowFlow.crown(endpoint, _receiver_scale(room, cell))
			alpha *= 1.42
		elif blocked:
			# Stop on the face, never colour the ground behind it.
			start = ShadowFlow.pour_edge(origin, direction, size)
			if cell == room.gold:
				var inner: Dictionary = _state.worlds[1]
				var span := float(inner.h if path.d % 2 == 0 else inner.w) * 0.5 + CourtyardFrame.WALL
				endpoint -= direction * span * nested_board.scale.x
				endpoint.y = ground + nested_board.scale.y * (CourtyardFrame.DEPTH + 0.42)
			else:
				var height := float(room.z[path.i] - path.span) * ELEV_STEP
				var top := float(path.top) * ELEV_STEP
				var grazing := is_equal_approx(top, height)
				endpoint -= direction * (0.42 if grazing else 0.48)
				# The ray now leaves a narrow tip near the centre. Skim the
				# caster's own lip before meeting an adjacent vertical face.
				endpoint.y = minf(top, height + 0.97 * ELEV_STEP)
			normal = direction
		for solid in solids:
			if solid.has_point(start) or solid.has_point(origin + Vector3.UP * (0.5 * size)):
				continue
			var hit: Variant = solid.intersects_segment(start, endpoint)
			if hit is Vector3:
				endpoint = hit
				normal = Vector3.DOWN if is_equal_approx(endpoint.y, solid.end.y) else direction
		var shaft := _shaft_at(index)
		index += 1
		var mist := shaft.material_override as ShaderMaterial
		mist.set_shader_parameter("tint", Color(tint, alpha * size * strength))
		if not pair.is_empty():
			var stage: Vector3 = pair.stage
			mist.set_shader_parameter("meeting", Vector4(stage.x if water else stage.z, stage.y,
					pair.weight if water else -pair.weight, pair.fade))
		_place_shaft(shaft, start, endpoint, (0.79 if blocked else 0.94) * size)
		_cap_shaft(shaft, normal)
	return index


func _moon_heading(state: Dictionary, anim_info: Dictionary, anim_t: float) -> Vector3:
	# Both legs of a relay counter-rotate to stay aligned with the moon.
	# Undo samples the same curve backwards.
	var turn := float(state.view)
	if anim_info.get("type") == "orbit" and not GameData.prefs.reduced:
		turn -= float(anim_info.spin) * (1.0 - smoothstep(0.0, 1.0, anim_t))
	return Vector3.BACK.rotated(Vector3.UP, -turn * PI * 0.5)


func _mark_lift(room: Dictionary, cell: int, stone: float) -> float:
	if cell == room.b or room.c[cell] > 0:
		# The inlaid corners have thickness, unlike a flat wash.
		return maxf(stone, ShadowFlow.crown(Vector3.ZERO, _receiver_scale(room, cell)).y + 0.02)
	return _surface_lift(cell, stone)


func _surface_lift(cell: int, stone: float) -> float:
	return PORTAL_SURFACE if _portal_mats.has(cell) else stone


# Only the imprint disappears in transit. Suspended light must stay
# attached to its source even on the frame between the two receivers.
func _cast_strength(source: int, moving: Dictionary, strength: float, shaft: bool = false) -> float:
	if not moving.has(source):
		return strength
	var focus := smoothstep(0.18, 0.50, absf(_anim_t - 0.5))
	return strength * (lerpf(0.56, 1.0, focus) if shaft else focus)


func _cast_open_light(room: Dictionary, direction: Vector3, air: Array[Dictionary], moving: Dictionary,
		paired: Dictionary, solids: Array[AABB], strength: float) -> void:
	var used := 0
	for ray in air:
		if is_miniature:
			continue
		var cell: int = moving.get(ray.i, ray.i)
		var water: bool = ray.i == room.b
		if paired.has(cell) or (not water and (not _fire_nodes.has(cell) or _quench_tails.has(cell))):
			continue
		var piece: Node3D = _water_node if water else _fire_nodes[cell].node
		var size := piece.scale.x
		if not piece.visible or size < 0.01:
			continue
		var fade := _cast_strength(ray.i, moving, strength, true)
		if fade <= 0.0:
			continue
		# An unreceived shaft spends the same height budget, fading
		# before the ground plane. It owns no decal and no contacts.
		var origin: Vector3 = piece.position
		var start := origin + (direction * 0.32 + Vector3.UP * 0.62) * size
		var end := origin + (direction - Vector3.UP * ELEV_STEP) * float(ray.span)
		var normal := Vector3.DOWN
		for solid in solids:
			if solid.has_point(start):
				continue
			var hit: Variant = solid.intersects_segment(start, end)
			if hit is Vector3:
				end = hit
				normal = Vector3.DOWN if is_equal_approx(end.y, solid.end.y) else direction
		if used == _air_pool.size():
			var beam := _make_shaft()
			(beam.material_override as ShaderMaterial).set_shader_parameter("open_end", true)
			fx_root.add_child(beam)
			_air_pool.append(beam)
		var shaft := _air_pool[used]
		used += 1
		var color := Color("#4feadf") if water else Color("#ff7850")
		color.a = (0.16 if water else 0.14) * fade * size
		(shaft.material_override as ShaderMaterial).set_shader_parameter("tint", color)
		_place_shaft(shaft, start, end, 0.76 * size)
		_cap_shaft(shaft, normal)


func _cast_piece_beams(state: Dictionary, room: Dictionary, direction: Vector3, casters: Dictionary,
		paired: Dictionary, air: Array[Dictionary], moving: Dictionary, strength: float) -> int:
	if layer_index != 0:
		return 0
	var water: int = state.worlds[0].b
	var solids: Array[AABB] = []
	if not is_miniature:
		solids = _moving_solids()
	_cast_open_light(room, direction, air, moving, paired, solids, strength)
	if is_miniature:
		return 0
	var used := _cast_beam(0, _water_node, direction, true, room, casters.get(water, {}), paired.get(water, {}), solids,
			_cast_strength(room.b, moving, strength, true))
	for cell: int in _fire_nodes:
		if cell != water and not _quench_tails.has(cell) and (casters.has(cell) or paired.has(cell)):
			used = _cast_beam(used, _fire_nodes[cell].node, direction, false, room, casters.get(cell, {}), paired.get(cell, {}), solids,
					_cast_strength(casters.get(cell, {}).get("i", cell), moving, strength, true))
	return used


# Resolve only contacts accepted by the simulation. Two marks that
# merely cross on screen do not count as an accepted memory contact.
func _meeting_casters(frame: Dictionary, phase: String, t: float, reduced: bool) -> Dictionary:
	var paired := {}
	if phase not in ["link", "pulse"] or layer_index != 0 or frame.get("layer", -1) != 0:
		return paired
	for wave: Dictionary in frame.waves:
		if wave.get("meet") == null or wave.get("via") != null:
			continue
		var stage := Vector3(0.0, 0.28, 0.0)
		var weight := 1.0
		if not reduced:
			var time := t if phase == "link" else 1.0
			var incoming := clampf(inverse_lerp(ShadowFlow.FLOW_START, ShadowFlow.POOL_START, time), 0.0, 1.0)
			var dwell := smoothstep(ShadowFlow.POOL_START, 0.54, time) * (1.0 - smoothstep(ShadowFlow.RETURN_START, ShadowFlow.POOL_END, time))
			var returning := clampf(inverse_lerp(ShadowFlow.RETURN_START, 1.0, time), 0.0, 1.0)
			stage = Vector3(incoming, dwell, returning)
			weight = 0.15 + 0.85 * smoothstep(0.0, ShadowFlow.FLOW_START, time)
		# The old fire is removed from the projection list 35% into pulse.
		var fade := 1.0 - smoothstep(0.0, 0.35, t) if phase == "pulse" else 1.0
		if fade <= 0.0:
			continue
		var source: int = wave.from if wave.meet == wave.to else wave.to
		paired[source] = {"wave": wave, "stage": stage, "weight": weight * fade, "fade": fade}
	return paired


func _update_shadows_and_fx(state: Dictionary, m: Dictionary, anim_info: Dictionary, anim_t: float) -> void:
	for surface: ShaderMaterial in _lit_tiles:
		surface.set_shader_parameter("pool_light", Vector4.ZERO)
	_lit_tiles.clear()
	for s_mi in _shadow_pool:
		s_mi.visible = false
	for b_mi in _beam_pool:
		b_mi.visible = false
	for mist in _air_pool:
		mist.visible = false

	var reduced := bool(GameData.prefs["reduced"])
	var sh_used: int = 0
	var spark_count := 0
	var a_type: String = anim_info.get("type", "")
	var fr: Dictionary = anim_info.get("frame", {})
	var paired := _meeting_casters(fr, a_type, anim_t, reduced)
	var water_receiver: int = -1
	if a_type in ["link", "pulse"] and fr.get("layer", -1) == layer_index:
		for wave: Dictionary in fr.waves:
			if ShadowFlow.is_water_landing(wave, m):
				water_receiver = wave.to
				break

	# The shaft and landing must use the same logical snapshot. Moving
	# pieces are keyed by their destination, even on the first frame.
	var casters := {}
	var projs: Array[Dictionary] = []
	var source_room := m
	var strength := 1.0
	var moving := {}
	var light_state := state
	# The miniature uses the same snapshot and receiver as the outer board.
	if not reduced and anim_info.has("before"):
		if a_type in ["orbit", "blast"]:
			var pivot := 0.5 if a_type == "orbit" else 0.32
			if anim_t < pivot:
				light_state = anim_info.before
			strength = smoothstep(0.0, 0.36 if a_type == "orbit" else 0.2, absf(anim_t - pivot))
		else:
			# Keep the old receiver until lift-off, then reveal the new one on
			# approach. Never light an intermediate tile of a slide or a drop.
			for move: Dictionary in anim_info.get("moves", []):
				if anim_t < 0.5:
					light_state = anim_info.before
				if move.kind in ["blue", "red"] and move.l == 0 and move.tl == 0:
					moving[move.from if anim_t < 0.5 else move.to] = move.to
	var windows: Array[Dictionary] = []
	var air: Array[Dictionary] = []
	if layer_index == 0:
		source_room = light_state.worlds[0]
		var stopped: Array[Dictionary] = []
		projs = PuzzleEngine.trace(light_state, 0, stopped, windows, air)
		if _blossoms != null:
			var previous: Dictionary = anim_info.before.worlds[0] if anim_info.has("before") else m
			_blossoms.follow(_tile_nodes, m, previous, anim_t, projs)
		# A red roof can catch red light. Colour the enamel, but keep
		# this a blocker in the solver, never an extra contact or relay.
		for stop in stopped:
			if stop.get("top_hit", false):
				projs.append(stop)
		if not is_miniature:
			for path: Dictionary in projs + stopped:
				casters[moving.get(path.i, path.i)] = path
	elif not _sill_rays.is_empty():
		windows = PuzzleEngine.window_rays(light_state)
	_sync_light(light_state, windows, moving, strength)
	var riding: bool = layer_index == 0 and anim_info.get("ferry", false) and not reduced
	if riding:
		_tile_nodes[light_state.worlds[0].bridge].deck.position = _bud_node.position
	var heading := _moon_heading(state, anim_info, anim_t)
	var bm_used := _cast_piece_beams(state, source_room, heading, casters, paired, air, moving, strength)
	if layer_index == 0:
		for sh in projs:
			if sh_used == _shadow_pool.size():
				_shadow_pool.append(_make_projection(_shadow_pool[0].mesh as PlaneMesh))
			var src_i: int = int(sh["i"])
			var fade := _cast_strength(src_i, moving, strength)
			var land_i: int = int(sh["j"])
			var is_water: bool = (src_i == int(source_room["b"]))
			var is_live: bool = bool(sh["live"])
			var via: Variant = sh["via"]
			var meeting: bool = paired.has(src_i) and paired[src_i].wave.meet == land_i
			var smi: MeshInstance3D = _shadow_pool[sh_used]
			sh_used += 1
			smi.visible = true
			var lp: Vector3 = _tile_nodes[land_i].pos
			if riding and is_water:
				lp = _bud_node.position
				fade = 1.0
			var source := cell_to_local(source_room, src_i)
			var flow := Vector2(lp.x - source.x, lp.z - source.z)
			if via != null:
				var exit_pos := cell_to_local(m, int(via["exit"]))
				flow = Vector2(lp.x - exit_pos.x, lp.z - exit_pos.z)
			# A moving receiver dims its own wash, not the upstream
			# portal mouths or their outgoing light.
			var surface_fade := fade
			if is_live:
				# Keep a small halo on the tip of the flame or crystal.
				var size := _receiver_scale(source_room, land_i)
				smi.transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.48 * size), ShadowFlow.crown(lp, size))
				surface_fade *= 0.76 * size
				if moving.has(land_i):
					surface_fade *= smoothstep(0.18, 0.50, absf(anim_t - 0.5))
			else:
				smi.transform = Transform3D(Basis.IDENTITY, lp + Vector3.UP * _surface_lift(land_i, 0.022))
			if meeting:
				surface_fade *= paired[src_i].fade
			var smat: ShaderMaterial = smi.material_override as ShaderMaterial
			var on_stone: bool = not is_live and not meeting and not _portal_mats.has(land_i) and not m.gaps.has(land_i)
			smat.set_shader_parameter("on_stone", on_stone)
			if on_stone:
				var lit: ShaderMaterial = _tile_nodes[land_i].surface
				var vec: Vector2 = flow.normalized()
				var power: float = surface_fade * (1.12 if teach_shadow else 1.0) if is_water else -surface_fade
				lit.set_shader_parameter("pool_light", Vector4(vec.x, vec.y, power, float(is_water and not reduced and not is_miniature)))
				_lit_tiles.append(lit)
				if power < -0.01 and not reduced and _cinders != null and spark_count + 3 <= _cinders.instance_count:
					for k in 3:
						_cinders.set_instance_transform(spark_count, Transform3D(Basis.IDENTITY, lp))
						_cinders.set_instance_custom_data(spark_count, Color(float(k) / 3.0, -power, 0.0, 1.0))
						spark_count += 1
			smat.set_shader_parameter("flow", flow.normalized())
			smat.set_shader_parameter("meeting", meeting)
			if meeting:
				smat.set_shader_parameter("stage", paired[src_i].stage)
				smat.set_shader_parameter("water_side", 1.0 if is_water else -1.0)
				smat.set_shader_parameter("weight", paired[src_i].weight)
			smat.set_shader_parameter("is_water", is_water)
			smat.set_shader_parameter("show_landing", teach_shadow and is_water and not is_live)
			# Drive the glaze on the actual receiving mesh. Reused slots must
			# lose it immediately on undo, rotation or a change of receiver.
			var contact: float = -1.0
			if land_i == water_receiver and is_live and is_water:
				contact = 1.0 if reduced or a_type == "pulse" else anim_t
			smat.set_shader_parameter("contact_pool", contact)
			smat.set_shader_parameter("ripples", is_water and not reduced and not is_miniature)
			smat.set_shader_parameter("is_live", is_live)
			smat.set_shader_parameter("is_relay", via != null)
			smat.set_shader_parameter("fade", surface_fade)

			# Light disappears into one aperture and resumes from its partner.
			if via != null:
				var ent_i: int = int(via["entrance"])
				var ext_i: int = int(via["exit"])
				var tint := Color("#4feadf") if is_water else Color("#ff7850")
				for aperture_cell in [ent_i, ext_i]:
					var mat: ShaderMaterial = _portal_mats[aperture_cell]
					mat.set_shader_parameter("relay_color", tint)
					mat.set_shader_parameter("relay_glow", fade)
				if not is_miniature:
					tint.a = fade * (0.35 if is_live else 0.26)
					var out_light := _shaft_at(bm_used)
					bm_used += 1
					var aperture := cell_to_local(m, ext_i) + Vector3.UP * (1.09 if is_live else 0.32)
					(out_light.material_override as ShaderMaterial).set_shader_parameter("tint", tint)
					var target := aperture + heading
					target.y = lp.y
					var tip := ShadowFlow.crown(target, _receiver_scale(source_room, land_i)) if is_live else target + Vector3.UP * _surface_lift(land_i, 0.035)
					if a_type == "orbit":
						# Retract into the outlet while crossing the diagonal.
						# The beam cannot brush a third, unrelated tile.
						tip = aperture.lerp(tip, lerpf(0.28, 1.0, fade))
					_place_shaft(out_light, aperture, tip, 0.94)
					_cap_shaft(out_light, Vector3.DOWN)

	if _cinders != null:
		_cinders.visible_instance_count = spark_count
	if _shadow_flow != null:
		_shadow_flow.sample(_tile_nodes, fr if fr.get("layer", -1) == layer_index else {}, a_type, anim_t, m, reduced)
	if a_type == "pulse" or a_type == "link":
		if int(fr.get("layer", -1)) == layer_index:
			for w_v in fr.get("waves", []):
				var wv: Dictionary = w_v
				# The travelling crest replaces the generic flash. Adjacent
				# contacts in the same wave only pulse once the water arrives.
				if ShadowFlow.is_neighbor(wv, m) or ShadowFlow.is_water_landing(wv, m) or wv.get("meet") != null or wv.get("top_hit", false) \
						or (wv.get("shadow", false) and _shadow_flow != null):
					continue
				if a_type == "link" and not wv.get("mirror", false) and not wv.get("shadow", false):
					continue
				var to_i: int = int(wv["to"])
				var from_i: int = int(wv["from"])
				if from_i >= 0 and to_i >= 0 and from_i != to_i:
					var contact := _shaft_at(bm_used)
					bm_used += 1
					var a_pos: Vector3 = cell_to_local(m, from_i) + Vector3(0.0, 0.36, 0.0)
					var b_pos: Vector3 = cell_to_local(m, to_i) + Vector3(0.0, 0.36, 0.0)
					var is_mir: bool = bool(wv.get("mirror", false))
					var glow := Color("#d1b5ff") if is_mir else Color("#5bfff1")
					glow.a = 0.53 * (1.0 - smoothstep(0.68, 1.0, anim_t))
					(contact.material_override as ShaderMaterial).set_shader_parameter("tint", glow)
					if is_mir or wv.get("shadow", false) or wv.get("via") != null:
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
	return CourtyardFrame.STONE


func _tint_sills(state: Dictionary, reveal: float, before: Dictionary = {}, progress: float = 1.0) -> void:
	for d: int in _sill_edges:
		var finish := _sill_edges[d].material_override as StandardMaterial3D
		var tint := CourtyardFrame.STONE
		if reveal > 0.0:
			tint = _outside_tint(state, d)
			if not before.is_empty() and progress < 1.0:
				tint = _outside_tint(before, d).lerp(tint, progress)
			tint = CourtyardFrame.STONE.lerp(tint, reveal)
		if finish.albedo_color != tint:
			finish.albedo_color = tint


func _update_drive_arrows(state: Dictionary) -> void:
	var inner: Dictionary = state.worlds[1]
	# One arrow per possible push from the cat's feet. A corner may
	# offer two choices. The opening itself never gets an arrow.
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
	if int(m["p"]) < 0 or int(m["bomb"]) < 0:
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
		_shadow_flow.clear_flow()
	if nested_board != null:
		nested_board.clear_quench_tails()
	for i in _quench_tails:
		_fire_nodes[i]["node"].visible = false
	if not _quench_tails.is_empty() and not _state.is_empty() and layer_index < _state.worlds.size():
		_set_contacts(_state.worlds[layer_index])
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
		_sync_spill()
		if not _state.is_empty() and layer_index < _state.worlds.size():
			_set_contacts(_state.worlds[layer_index])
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
