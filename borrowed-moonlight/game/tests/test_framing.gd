extends Node

## Headless camera integration test. Run via tools/studio/native_check.py in a
## throwaway game copy: start_level() saves progress to user:// on every call.

const SAMPLES := [
	# Window, actual high-resolution board, reduced-resolution board.
	[Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1280, 720)],
	[Vector2i(1600, 1000), Vector2i(2400, 1500), Vector2i(1214, 759)],
	[Vector2i(2520, 1080), Vector2i(2933, 1257), Vector2i(1466, 628)],
	[Vector2i(3840, 2160), Vector2i(3840, 2160), Vector2i(1280, 720)]
]

var game: Node
var failures := 0
var rooms := 0
var shots := 0
var picks := 0
var minimum := Vector2.ONE
var maximum := Vector2.ZERO
var coverage := Vector2(INF, 0)
var height_range := Vector2(INF, 0)
var crossings := 0
var max_shift := 0.0
var samples := 0
var reverse_drift := 0.0


func _check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		if failures <= 8:
			printerr("FAIL: ", msg)


func _ready() -> void:
	if DisplayServer.get_name() != "headless" or not OS.get_user_data_dir().get_file().begins_with("qa-"):
		printerr("Run with tools/studio/native_check.py in an isolated save directory.")
		get_tree().quit(1)
		return
	var prefs := GameData.prefs.duplicate(true)
	GameData.developer_mode = true
	GameData.prefs.reduced = false
	_check_glyphs()
	_check_profiles()
	_check_ice()
	_check_blast_layers()
	_check_blossom_fall()
	_check(GameData.levels.size() == 81, "Expected 81 levels")
	_check(GameData.prefs["graphics_high"], "Expected high resolution by default")
	get_window().size = SAMPLES[0][0]
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	_check(get_window().title == "Borrowed Moonlight", "Unexpected window title: " + get_window().title)
	print("Main window title: ", get_window().title)
	_check(game.pixel_viewport.size == SAMPLES[0][1], "Default viewport should supersample 720p")
	_check_adapter_budget()
	var total := GameData.levels.size() + GameData.voyage_ids.size()
	for i in total:
		var far := i >= GameData.levels.size()
		var idx: int = GameData.voyage_ids[i - GameData.levels.size()] if far else i
		GameData.change_board(idx, far)
		game.start_level(idx)
		_check_blossoms(i)
		await get_tree().process_frame
		await _measure_room(i, 0)
		if game.state["worlds"].size() == 2:
			_enter_courtyard(i)
			await _measure_room(i, 1)
	GameData.change_board(0)
	GameData.developer_mode = false
	GameData.prefs = prefs
	GameData.save_progress()
	_check(crossings > 0 and crossings == rooms - total, "Unverified courtyard hand-off")
	_check(max_shift < 0.5, "Courtyard hand-off drift exceeds half a pixel")
	print("Courtyard entries ", crossings, ", worst camera shift ", max_shift, " px")
	print("Passage samples ", samples, ", worst reversal drift ", reverse_drift, " px")
	_check(shots == rooms * 4 * SAMPLES.size() * 2, "Incomplete coverage")
	print("Rooms %d, views %d, click rays %d" % [rooms, shots, picks])
	print("Screen bounds ", minimum, " to ", maximum, ", max span / height ", coverage, ", height ", height_range)
	print("FRAMING CHECK PASSED" if not failures else "FRAMING FAILURES: %d" % failures)
	get_tree().quit(0 if not failures else 1)


func _check_adapter_budget() -> void:
	for name_tag in ["Intel(R) HD Graphics 530", "ANGLE (Intel, Intel HD 530, D3D11)"]:
		_check(BiomeEnvironment.is_hd530(name_tag), "unrecognized adapter " + name_tag)
	for name_tag in ["Intel UHD Graphics 630", "Intel HD Graphics 5300", "GeForce GT 530", ""]:
		_check(not BiomeEnvironment.is_hd530(name_tag), "wrong adapter cap " + name_tag)
	get_window().size = Vector2i(3840, 2160)
	for high in [true, false]:
		GameData.prefs.graphics_high = high
		game._size_board(true)
		var expected := Vector2i(1920, 1080) if high else Vector2i(1280, 720)
		_check(game.pixel_viewport.size == expected, "integrated GPU board budget")
		_check(game.pixel_container.material == null and not game._wave.get_shader_parameter("edge_focus"),
				"Integrated GPU must keep the direct blit")
		_check(game.pixel_viewport.msaa_3d == Viewport.MSAA_2X, "integrated GPU AA")
	GameData.prefs.graphics_high = true
	get_window().size = SAMPLES[0][0]
	game._sync_sampling()


# Inspect the indexed render data used by the shader. Godot triangles face
# clockwise, so use the reversed cross product when checking normal direction.
func _check_profiles() -> void:
	var meshes := [TabletopMesh.piece(false), TabletopMesh.piece(true), TabletopMesh.slate(),
			TabletopMesh.plinth(0.42), TabletopMesh.plinth(0.57), TabletopMesh.basalt(), TabletopMesh.fuse_band()]
	var size := TabletopMesh.basalt().get_aabb().size
	_check(size.is_equal_approx(Vector3.ONE * size.x) and size.x > 0.94 and size.x <= 1.0, "non-cubic wall unit")
	var vertex_count := 0
	var triangle_count := 0
	for mesh: ArrayMesh in meshes:
		var tag := mesh.resource_name + ": "
		_check(mesh.get_surface_count() == 1, tag + "missing surface")
		if not mesh.get_surface_count():
			continue
		_check(mesh.surface_get_primitive_type(0) == Mesh.PRIMITIVE_TRIANGLES, tag + "triangle list")
		var data := mesh.surface_get_arrays(0)
		if data.size() != Mesh.ARRAY_MAX or data[Mesh.ARRAY_VERTEX] == null or data[Mesh.ARRAY_NORMAL] == null \
				or data[Mesh.ARRAY_INDEX] == null or data[Mesh.ARRAY_TEX_UV] == null or data[Mesh.ARRAY_TEX_UV2] == null:
			_check(false, tag + "missing vertices, normals, indices or material coordinates")
			continue
		var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
		var bands: PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
		var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		var n := vertices.size()
		if n == 0 or normals.size() != n or uv.size() != n or bands.size() != n:
			_check(false, tag + "unequal vertex attribute lengths")
			continue
		var valid := not indices.is_empty() and indices.size() % 3 == 0
		for index in indices:
			if index < 0 or index >= n:
				valid = false
				break
		if not valid:
			_check(false, tag + "invalid index buffer")
			continue
		for i in n:
			_check(vertices[i].is_finite(), tag + "nonfinite vertex %d" % i)
			_check(normals[i].is_finite() and absf(normals[i].length() - 1.0) < 0.001, tag + "normal %d" % i)
			_check(uv[i].is_finite() and bands[i].is_finite() and bands[i].x >= 0 and bands[i].x <= 8, tag + "UV %d" % i)
		for j in range(0, indices.size(), 3):
			var a := indices[j]
			var b := indices[j + 1]
			var c := indices[j + 2]
			var face := (vertices[c] - vertices[a]).cross(vertices[b] - vertices[a])
			_check(face.length_squared() > 1.0e-14, tag + "degenerate triangle at index %d" % j)
			_check(bands[a] == bands[b] and bands[b] == bands[c], tag + "mixed shader bands at index %d" % j)
			for index in [a, b, c]:
				_check(face.dot(normals[index]) > 0.0, tag + "inverted normal at index %d" % j)
			triangle_count += 1
		vertex_count += n
	print("Mesh profiles ", meshes.size(), ", vertices ", vertex_count, ", triangles ", triangle_count)


# Keep the blast warning while leaving the ice clear of hints.
func _check_ice() -> void:
	var board := BoardRenderer3D.new()
	add_child(board)
	for row: String in ["@BII.", "@1II."]:
		var state := PuzzleEngine.initial({"map": [row, ".....", "....B" if row[1] == "1" else "...1."]})
		var push := PuzzleEngine.command_for(state, "R")
		_check(not push.has("error") and push.moves[0].glide == 2 and push.state.worlds[0].p == 1,
				"Ice must carry the piece while the cat advances one square")
		board.rebuild_for_level(state, 0)
		_check(board._preview_markers.is_empty(), "Ice gained a route arrow or a landing circle")
		for pose: Dictionary in [push.state, state]:
			board.sync_state(pose, {}, 1.0, false)
			_check(board._preview_markers.is_empty(), "Ice preview appeared after a move or undo")
	board.free()


func _check_blast_layers() -> void:
	# Same wall, two fuse heights. A neighbouring flame above the fuse
	# must drop with its support and must never receive a fire marker.
	var board := BoardRenderer3D.new()
	add_child(board)
	for h in [0, 1]:
		var level := {"map": ["11#.", "@!B.", "1..."],
				"relief": ["%d000" % h, "%d%d20" % [h, h], "2000"]}
		var state := PuzzleEngine.initial(level)
		var op := PuzzleEngine.command_for(state, "R")
		_check(op.get("type") == "blast", "fixture failed to detonate")
		if not op.has("blast"):
			continue
		board.rebuild_for_level(state, 8)
		var rings := 0
		var bands := 0
		for marker: MeshInstance3D in board._preview_markers:
			if marker.mesh == TabletopMesh.fuse_band():
				bands += 1
				_check(is_equal_approx(marker.position.y, h), "support preview on wrong course")
			else:
				rings += 1
				_check(is_equal_approx(marker.position.y, h + 0.986), "fire preview on wrong course")
		_check(bands == 2 and rings == (2 if h == 0 else 1), "blast preview ignores height")
		op.before = state
		var blocks: Array = board._tile_nodes[6].blocks
		for t in [0.0, 0.55, 1.0, 0.55, 0.0]:
			board.sync_state(op.state, op, t, false)
			var survivor: MeshInstance3D = blocks[1 - h]
			_check(survivor.visible and survivor.scale.is_equal_approx(Vector3.ONE), "surviving cube deformed")
			_check(blocks[h].visible == (t == 0.0), "wrong course removed or restored")
			var floor_y: float = board._tile_nodes[6].pos.y
			if h == 0:
				_check(is_equal_approx(survivor.position.y + 0.5, floor_y), "detached cap during fall")
			else:
				_check(is_equal_approx(survivor.position.y, 0.5), "lower course moved")
			_check(board._water_node.position.y >= floor_y, "cargo clips through falling wall")
			_check(board._fire_nodes[8].node.visible, "upper fire disappeared")
			_check(is_equal_approx(board._burst.position.y, h + 0.12), "blast left its floor")
	board.free()


func _check_blossoms(index: int) -> void:
	var board: BoardRenderer3D = game.board_outer
	var garden := board._blossoms
	var room: Dictionary = game.state.worlds[0]
	var tag := "L%d " % (index + 1)
	_check(garden != null and not garden.cells.is_empty(), tag + "no flowering slate")
	if garden == null or garden.cells.is_empty():
		return
	_check(garden.multimesh.instance_count == garden.cells.size() and garden.cells.size() <= 7, tag + "plant density")
	_check(garden.multimesh.mesh.get_aabb().size.y > 0.18, tag + "empty flower geometry")
	_check(game.board_inner._blossoms == null and game.hud.pip_board._blossoms == null, "flowers on miniature")
	var flowering := false
	for k in garden.cells.size():
		var i := garden.cells[k]
		var tile: Dictionary = board._tile_nodes[i]
		var local: Vector3 = garden._poses[k].origin - tile.pos
		_check(absf(local.y) < 0.0001 and absf(local.x) > 0.32 and absf(local.z) > 0.32, tag + "root outside corner")
		_check(room.c[i] == 0 and tile.ice_mat == null and not room.portals.has(i)
				and not room.gaps.has(i) and not i in [room.p, room.b, room.bomb, room.gold, room.mirror, room.echo],
				tag + "plant on special tile")
		if garden._traits[k].g > 0.5 and garden._traits[k].b > 0.5:
			flowering = true
	_check(flowering, tag + "all blooms hidden on entry")


func _check_blossom_fall() -> void:
	# The only empty square here is the breakable two-storey shelf.
	var level := {"map": ["1##", "@!.", "B##"], "relief": ["000", "002", "000"]}
	var state := PuzzleEngine.initial(level)
	var op := PuzzleEngine.command_for(state, "R")
	_check(op.has("blast"), "flower fixture failed to detonate")
	if not op.has("blast"):
		return
	var board := BoardRenderer3D.new()
	add_child(board)
	board.rebuild_for_level(state, 7)
	_check(board._blossoms.cells == [5], "flower fixture misplaced")
	op.before = state
	for t in [0.0, 0.55, 1.0, 0.55, 0.0]:
		board.sync_state(op.state, op, t, false)
		var cap: Node3D = board._tile_nodes[5].platform
		_check(is_equal_approx(board._blossoms._poses[0].origin.y, cap.position.y), "flowers floating during blast")
	board.sync_state(state, {}, 1.0, false)
	_check(is_equal_approx(board._blossoms._poses[0].origin.y, 2.0), "flower height not restored")
	board.free()


func _check_glyphs() -> void:
	var source := JSON.stringify(GameData.levels) + JSON.stringify(GameData.islands)
	for lang in GameData.Store.LANGUAGE_NAMES:
		if lang not in ["zh", "en"]:
			source += JSON.stringify(GameData._catalogue(lang))
	for path in ["res://scripts/", "res://scripts/ui/", "res://scripts/core/"]:
		for file in DirAccess.get_files_at(path):
			if file.ends_with(".gd") and file != "pixel_fallback.gd":
				source += FileAccess.get_file_as_string(path + file)
	var chars := {}
	for ch in source:
		if ch.unicode_at(0) > 127:
			chars[ch] = true
	var ts := TextServerManager.get_primary_interface()
	var shaped := ts.create_shaped_text()
	var font := UITheme.get_font()
	ts.shaped_text_add_string(shaped, "".join(chars.keys()), font.get_rids(), 24)
	for glyph in ts.shaped_text_get_glyphs(shaped):
		_check(glyph.font_rid.is_valid(), "Missing glyph " + String.chr(glyph.index))
	ts.free_rid(shaped)
	print("Checked ", chars.size(), " distinct non-ASCII glyphs")


func _edge_color(board: BoardRenderer3D, d: int) -> Color:
	return (board._sill_edges[d].material_override as StandardMaterial3D).albedo_color


func _check_gold(board: BoardRenderer3D, state: Dictionary) -> void:
	for d in 4:
		var trim: Node3D = board.courtyard_root.get_node_or_null("GoldTrim_%d" % d)
		if not state.gates.has(d):
			_check(trim == null, "Wall has a false doorway")
			continue
		_check(trim != null and trim.get_child_count() == 2, "Door needs two brass studs")
		if trim == null:
			continue
		for inlay: MeshInstance3D in trim.get_children():
			var ink: Color = inlay.material_override.albedo_color
			_check(ink.r > ink.g and ink.g > ink.b, "Non-gold cap on courtyard wall")


func _check_sills(board: BoardRenderer3D, state: Dictionary) -> void:
	_check_gold(board, state)
	_check(board._sill_edges.size() == state.gates.size(), "Sill count does not match actual doors")
	for d: int in state.gates:
		var edge: MeshInstance3D = board._sill_edges[d]
		var dims := edge.mesh.get_aabb().size
		var width := dims.x if d % 2 == 0 else dims.z
		var depth := dims.z if d % 2 == 0 else dims.x
		_check(width > 1.0 and depth < 0.12 and dims.y < 0.1, "Raised marker replaced the sill inlay")
		var inner: Dictionary = state.worlds[1]
		var rim := float(inner.h if d % 2 == 0 else inner.w) * 0.5 + CourtyardFrame.WALL
		var normal := Vector3(PuzzleEngine.DX[d], 0, PuzzleEngine.DY[d])
		_check(is_equal_approx(edge.position.dot(normal) + depth * 0.5, rim), "Sill sticks out past wall")
		_check(is_zero_approx(edge.position.y + dims.y * 0.5), "Sill should be flush with floor")
		_check(_edge_color(board, d).is_equal_approx(CourtyardFrame.STONE), "Neighbour leaked into miniature")


func _check_contacts(state: Dictionary) -> void:
	# L10 leaves a landing outside the northern door. Probe a fire there too.
	var room: BoardRenderer3D = game.board_inner
	var sample := state.duplicate(true)
	var ext: Dictionary = sample.worlds[0]
	var cell := PuzzleEngine.mouth(sample, 0)
	_check(ext.c[cell] == 0 and _edge_color(room, 0).is_equal_approx(CourtyardFrame.STONE), "L10 needs a clear step past the gate")
	ext.c[cell] = 1
	room._tint_sills(sample, 1.0)
	var warm := _edge_color(room, 0)
	_check(warm.r > 0.95 and warm.g < 0.4 and warm.b < 0.35, "Missing fire edge")
	_check(_edge_color(room, 2).is_equal_approx(CourtyardFrame.STONE), "Wrong edge lit")
	_check(int(sample.worlds[1].c[8]) > 0 and room._fire_nodes[8].node.visible, "Real inner fire vanished")
	ext.z[cell] += 1
	room._tint_sills(sample, 1.0)
	_check(_edge_color(room, 0).is_equal_approx(CourtyardFrame.BRONZE), "Height mismatch should mark the gate as blocked")
	ext.z[cell] -= 1
	ext.c[cell] = 0
	ext.b = cell
	room._tint_sills(sample, 1.0)
	var water := _edge_color(room, 0)
	_check(water.r < 0.2 and water.g > 0.8 and water.b > 0.8, "Missing water edge")
	ext.b = -1
	room._tint_sills(sample, 1.0)
	_check(_edge_color(room, 0).is_equal_approx(CourtyardFrame.STONE), "Stale contact colour")
	room._tint_sills(state, 1.0)


# Sample the actual camera and actor in both directions. A reversal reuses the
# same screen path even if the player rotated before crossing the threshold.
func _trace_passage(before: Dictionary, after: Dictionary, op: Dictionary, level: int) -> void:
	var outer: BoardRenderer3D = game.board_outer
	var inside := outer.nested_board
	var rig: CameraRig = game.camera_rig
	var leaving := {"type": "leave", "before": after}
	var shrine: MeshInstance3D = game.lagoon._shrine
	# An off-centre point catches both scaling and translation at hand-off.
	var anchor := Vector3(float(after.worlds[1].w) * 0.5 + 2.0, -0.4, -0.5)
	var tag := "L%02d: " % (level + 1)
	const FRAMES := 30
	for yaw in 4:
		game._sync_boards(before)
		rig.snap_to_board(yaw)
		var prev := rig.camera.unproject_position(outer._bud_node.global_position)
		var scale_prev := outer._bud_node.global_basis.x.length() / rig.camera.size
		var path := PackedVector2Array()
		var colors := PackedColorArray()
		_check_sills(inside, before)
		var prev_map := 0.0
		for step in FRAMES + 1:
			game._sync_boards(after, op, float(step) / FRAMES)
			if level == GameData.PER_ISLAND:
				var tint := _edge_color(inside, 0)
				if step <= FRAMES / 2:
					_check(tint.is_equal_approx(CourtyardFrame.STONE), "Fire visible before zoom")
				if step > 0:
					_check(absf(tint.g - colors[-1].g) < 0.13, "Abrupt change of sill colour")
				colors.append(tint)
			_check(outer._bud_node.is_visible_in_tree() != inside._bud_node.is_visible_in_tree(), tag + "missing or double cat")
			_check(outer._bud_shadow.visible != inside._bud_shadow.visible, tag + "missing or double shadow")
			var cat: Node3D = (inside if step == FRAMES else outer)._bud_node
			var spot := rig.camera.unproject_position(cat.global_position)
			path.append(spot)
			var size := cat.global_basis.x.length() / rig.camera.size
			var limit := 0.1 if step == 0 else float(game.pixel_viewport.size.y) * 0.06
			_check(spot.is_finite() and prev.distance_to(spot) < limit, tag + "jump at sample %d" % step)
			_check(absf(log(size / scale_prev)) < 0.13, tag + "size pop at sample %d" % step)
			var pip: Control = game.hud.pip_frame
			var amount := pip.scale.x if pip.visible else 0.0
			_check(amount >= prev_map and amount - prev_map < 0.16, tag + "mini-map appeared abruptly")
			prev_map = amount
			prev = spot
			scale_prev = size
			samples += 1
		_check(shrine.is_visible_in_tree(), tag + "interior missing during entry")
		var wall := rig.camera.unproject_position(shrine.to_global(anchor))
		game._sync_boards(after)
		_check(shrine.is_visible_in_tree() and wall.distance_to(rig.camera.unproject_position(shrine.to_global(anchor))) < 0.1,
				tag + "interior jumped on arrival")
		_check_sills(game.hud.pip_board.nested_board, after)
		_check_gold(game.board_inner, after)
		_check_gold(outer.nested_board, after)
		if level == GameData.PER_ISLAND:
			_check(colors[-1].is_equal_approx(_edge_color(game.board_inner, 0)), "Sill colour popped on arrival")
			_check_contacts(after)
		_check(prev.distance_to(rig.camera.unproject_position(game.board_inner._bud_node.global_position)) < 0.1, tag + "entry hand-off")
		for step in FRAMES + 1:
			game._sync_boards(before, leaving, float(step) / FRAMES)
			if step == 0:
				_check(shrine.is_visible_in_tree() and wall.distance_to(rig.camera.unproject_position(shrine.to_global(anchor))) < 0.1,
						tag + "interior jumped on departure")
			if level == GameData.PER_ISLAND:
				_check(colors[FRAMES - step].is_equal_approx(_edge_color(inside, 0)), "Tint failed to reverse")
			var cat: Node3D = (inside if step == 0 else outer)._bud_node
			var drift := path[FRAMES - step].distance_to(rig.camera.unproject_position(cat.global_position))
			reverse_drift = maxf(reverse_drift, drift)
			_check(drift < 0.1, tag + "exit path failed to reverse at sample %d" % step)
			samples += 1
		game._sync_boards(before)
		_check(not game.hud.pip_frame.visible, tag + "orphan mini-map")
		_check(not shrine.is_visible_in_tree(), tag + "interior still visible after exit")
	rig.snap_to_board(float(before.view))


# Compare the final miniature projection with the first full-size inner frame.
# Outside-only solutions need not enter the court. Still exercise a real
# crossing (including the external camera and minimap) for those boards.
func _entry_path(initial: Dictionary, solution: String) -> String:
	var g := initial
	for key in solution:
		g = PuzzleEngine.command_for(g, key).state
		if g.layer == 1:
			return solution
	var queue := [initial]
	var keys := [""]
	var visited := {}
	var index := 0
	while index < queue.size() and index < 2000:
		g = queue[index]
		var prefix: String = keys[index]
		index += 1
		# A shadow may have to clear the approach to the gate.
		for k: String in "URDLQE":
			var step := PuzzleEngine.command_for(g, k)
			if step.has("error"):
				continue
			var next: Dictionary = step.state
			if next.layer == 1:
				return prefix + k
			var group: Dictionary = visited.get_or_add(PuzzleEngine.layout_key(next), {})
			var part := PuzzleEngine.part_id(next)
			if not group.has(part) and PuzzleEngine.remaining(next) > 0:
				group[part] = true
				queue.append(next)
				keys.append(prefix + k)
	return ""


func _enter_courtyard(i: int) -> void:
	var before: Dictionary = game.state
	for key in _entry_path(before, GameData.play_board(game.level_idx)["solution"]):
		var op := PuzzleEngine.command_for(before, key)
		if op.has("error"):
			break
		var after: Dictionary = op["state"]
		if int(after["layer"]) == 1:
			var nested: BoardRenderer3D = game.board_outer.nested_board
			var rig: CameraRig = game.camera_rig
			var room: Dictionary = after["worlds"][1]
			op["before"] = before
			_trace_passage(before, after, op, i)
			game.state = after
			game._sync_boards(after, op, 1.0)
			rig.set_logical_turn(after["view"])
			var projection := PackedVector2Array()
			for cell in range(room["c"].size()):
				var pos := nested.to_global(nested.cell_to_local(room, cell))
				projection.append(rig.camera.unproject_position(pos))
			game._sync_boards(after)
			rig.set_logical_turn(after["view"])
			var board: BoardRenderer3D = game._active_board()
			for cell in projection.size():
				var pos := board.to_global(board.cell_to_local(room, cell))
				max_shift = maxf(max_shift, projection[cell].distance_to(rig.camera.unproject_position(pos)))
			# Reverse the crossing. The sprite should still be on the same
			# inner threshold even though the destination has no inner player.
			game._sync_boards(before, {"type":"leave","before":after}, 0.0)
			var actor: Vector3 = nested._bud_node.position
			var gate: Vector3 = nested.cell_to_local(room, room["p"])
			_check(actor.distance_to(gate) < 0.01, "Actor shifted at courtyard exit")
			game._sync_boards(after)
			crossings += 1
			return
		before = after
	_check(false, "L%d has no accessible doorway" % (i + 1))
	game.state["layer"] = 1
	game._sync_boards(game.state)


# Measure actual mesh bounds, independent of the camera's fitting algorithm.
func _geometry(board: BoardRenderer3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	for child in board.find_children("*", "MeshInstance3D", true, false):
		var item := child as MeshInstance3D
		if item.mesh == null or not item.is_visible_in_tree():
			continue
		var box := item.mesh.get_aabb()
		for corner in 8:
			points.append(board.to_local(item.to_global(box.get_endpoint(corner))))
	return points


func _check_shore(room: Dictionary) -> void:
	var pool: IslandLagoon = game.lagoon
	var width := int(room["w"])
	var stamp := IslandLagoon.DENSITY
	for cell in range(room["c"].size()):
		var x: int = (cell % width + IslandLagoon.BORDER) * stamp + (stamp >> 1)
		var y := (floori(float(cell) / width) + IslandLagoon.BORDER) * stamp + (stamp >> 1)
		var occupied := pool._field.get_pixel(x, y).r < 0.06
		_check(occupied == (room["c"][cell] != -2), "Shoreline does not follow tile %d" % cell)
	_check(pool.position.y > -0.57 and pool.position.y < -0.17, "Water must intersect the stone foundation")


# Check the actual articulated silhouette. A centre point still passed
# when only the plinth was in frame on the north pier.
func _check_keeper(label: String, size: Vector2) -> void:
	var cam: Camera3D = game.camera_rig.camera
	var watch: Node3D = game.lagoon._watch
	var bounds := Rect2(size * 0.01, size * 0.98)
	for part: MeshInstance3D in watch.find_children("*", "MeshInstance3D", true, false):
		var vertices: PackedVector3Array = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for p: Vector3 in part.global_transform * vertices:
			if not bounds.has_point(cam.unproject_position(p)):
				_check(false, label + " keeper cropped at " + str(size))
				return


func _measure_room(i: int, layer: int) -> void:
	var board: BoardRenderer3D = game._active_board()
	var room: Dictionary = game.state["worlds"][layer]
	_check(game.lagoon.visible == (layer == 0), "Pool visible in courtyard or missing in outer room")
	var shrine: MeshInstance3D = game.lagoon._shrine
	_check(shrine.is_visible_in_tree() == (layer == 1), "Interior visibility L%d" % (i + 1))
	if layer == 1:
		var inset: BoardRenderer3D = game.hud.pip_board
		_check(game.hud.pip_frame.visible and not game.board_outer.visible and inset.layer_index == 0
				and inset.get_world_3d() != shrine.get_world_3d(), "Outer board not isolated in mini-map L%d" % (i + 1))
		_check(shrine.mesh != null and shrine.mesh.resource_name == "MoonCasket", "Missing interior L%d" % (i + 1))
	if layer == 0:
		_check_shore(room)
		for cell: int in board._tile_nodes:
			var td: Dictionary = board._tile_nodes[cell]
			var height := int(room.z[cell])
			_check(td.blocks.size() == height and is_zero_approx(td.column.position.y), "terrain stack L%d" % (i + 1))
			for tier in height:
				var unit: MeshInstance3D = td.blocks[tier]
				_check(unit.mesh == TabletopMesh.basalt() and unit.visible and unit.scale == Vector3.ONE
						and is_equal_approx(unit.position.y, tier + 0.5), "wall geometry L%d" % (i + 1))
	var points := _geometry(board)
	var label := "L%02d room %d" % [i + 1, layer]
	_check(not points.is_empty(), label + " is not visible")
	rooms += 1
	for sample: Array in SAMPLES:
		get_window().size = sample[0]
		for mode in [1, 2]:
			GameData.prefs["graphics_high"] = mode == 1
			GameData.settings_changed.emit()
			await get_tree().process_frame
			var size: Vector2i = game.pixel_viewport.size
			if rooms == 1:
				print("Window ", get_window().size, ", high=", mode == 1, ", board ", size)
			_check(game.pixel_viewport.msaa_3d == (Viewport.MSAA_4X if mode == 1 and size.x * size.y <= 4200000 else Viewport.MSAA_2X), "AA quality")
			_check(game.pixel_container.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR, "3D resize filter")
			_check(size == sample[mode], "%s: viewport %s, expected %s" % [label, size, sample[mode]])
			for turn in 4:
				game.camera_rig.snap_to_board(turn)
				if layer == 0 and turn == 0 and mode == 1 and sample[0].x <= 1600:
					_check_keeper(label, Vector2(size))
				var ray: Vector3 = -game.biome_env.moon_light.global_basis.z
				var camera_space: Vector3 = game.camera_rig.camera.global_basis.inverse() * ray
				_check(camera_space.y < -0.87 and absf(camera_space.x) < 0.24, "Sun drifted away from the top")
				_check(is_equal_approx(Vector2(ray.x, ray.z).length(), -ray.y), "Shadow should travel one cell per layer")
				_project(label + " turn %d %s" % [turn, size], board, points, room, Vector2(size))
				if GameData.moon_idx < 0 and GameData.lesson_for(i) >= 0:
					_check_lesson_placement(board, room, label + " turn %d %s" % [turn, size])


func _check_lesson_placement(board: BoardRenderer3D, room: Dictionary, label: String) -> void:
	var hud: HudOverlay = game.hud
	var rig: CameraRig = game.camera_rig
	var original: String = GameData.prefs.lang
	var shadow_tile := -1
	for ray in PuzzleEngine.projections(game.state):
		if game.state.layer == 0 and ray.i == room.b:
			shadow_tile = int(ray.j)
			break
	# Check the complete panel and the real shadow landing. Text stays in
	# screen space when the player inspects the puzzle or changes zoom.
	for lang: String in GameData.Store.LANGUAGE_NAMES:
		GameData.prefs.lang = lang
		hud._on_device_changed(InputGlyphs.using_gamepad, InputGlyphs.pad_style)
		var strip := hud._caption_rect
		var context := "%s %s" % [label, lang]
		_check(hud.lbl_banner.visible and Rect2(Vector2.ZERO, hud.size).encloses(strip), "Missing or clipped cue " + context)
		if game.level_idx == 2:
			_check(hud.lbl_banner.text == GameData.level_cue(2) and hud.lbl_subtitle.visible
					and not hud.lbl_subtitle.text.is_empty(), "L3 needs the shadow rule and rotation controls " + context)
		var footroom: float = hud.size.y - InputGlyphs.safe_insets(hud.size).w - strip.end.y
		_check(strip.position.y >= hud.size.y * 0.65 and footroom >= 36.0 and footroom <= 48.0
				and strip.encloses(hud.lbl_banner.get_rect()) and hud.lbl_banner.get_theme_font_size("font_size") >= 26,
				"Misplaced reading " + context)
		_check(not hud.pip_frame.visible or not strip.intersects(hud.pip_frame.get_rect()), "Cue covers the outer map " + context)
		if hud.lbl_subtitle.visible:
			_check(strip.encloses(hud.lbl_subtitle.get_rect()), "Misplaced cue " + context)
			_check(not hud.lbl_subtitle.get_rect().intersects(hud.lbl_banner.get_rect()), "Overlapping captions " + context)
		for zoom in [1.0, 0.70, 1.48]:
			rig.zoom_factor = zoom
			rig._apply_transform()
			_check(hud._caption_rect == strip, "Camera moved the cue " + context)
			if zoom != 1.0:
				continue
			# Inspection may purposely enlarge a board beyond the viewport.
			# At normal zoom every piece needs to clear the lower panel.
			var unit := hud.size.y / rig.camera.size
			for cell in room.c.size():
				if cell not in [room.p, room.b, room.gold, room.bomb, shadow_tile] and room.c[cell] <= 0:
					continue
				var world := board.to_global(board.cell_to_local(room, cell))
				if cell != shadow_tile:
					world.y += 0.5
				var point: Vector2 = rig.camera.unproject_position(world) * game.pixel_container.scale
				_check(not strip.grow(unit * 0.48).has_point(point), "Cue covers a piece " + context)
	GameData.prefs.lang = original
	rig.zoom_factor = 1.0
	rig._apply_transform()
	hud._on_device_changed(InputGlyphs.using_gamepad, InputGlyphs.pad_style)


func _project(label: String, board: BoardRenderer3D, points: PackedVector3Array, room: Dictionary, size: Vector2) -> void:
	var camera: Camera3D = game.camera_rig.camera
	var lo := Vector2(INF, INF)
	var hi := -lo
	for point in points:
		var p := camera.unproject_position(board.to_global(point))
		lo = lo.min(p)
		hi = hi.max(p)
	var span := (hi - lo) / size.y
	lo /= size
	hi /= size
	minimum = minimum.min(lo)
	maximum = maximum.max(hi)
	coverage.x = minf(coverage.x, maxf(span.x, span.y))
	coverage.y = maxf(coverage.y, maxf(span.x, span.y))
	height_range.x = minf(height_range.x, span.y)
	height_range.y = maxf(height_range.y, span.y)
	shots += 1
	var hud: HudOverlay = game.hud
	var lesson := hud.lbl_banner.visible
	var top: float = 0.08
	var bottom: float = hud._caption_rect.position.y / hud.size.y if lesson else 0.88
	var frame_y := (top + bottom) * 0.5 if lesson else 0.47
	_check(lo.x > 0.03 and hi.x < 0.97 and lo.y > top and hi.y < bottom,
			"%s: geometry overlaps screen margins %s ... %s" % [label, lo, hi])
	_check(maxf(span.x, span.y) > 0.45, label + ": board too small")
	_check(((lo + hi) * 0.5).distance_to(Vector2(0.5, frame_y)) < 0.09, label + ": off-centre")

	# The highest playable cells are never occluded by a taller floor.
	var highest := -1
	var cells: Array = room["c"]
	for i in cells.size():
		if int(cells[i]) != -2:
			highest = maxi(highest, int(room["z"][i]))
	var count := 0
	for i in cells.size():
		if int(cells[i]) == -2 or int(room["z"][i]) != highest:
			continue
		var centre := board.to_global(board.cell_to_local(room, i))
		var screen: Vector2 = camera.unproject_position(centre) * game.pixel_container.scale
		var hit: int = game._ray_pick_cell(screen)
		_check(hit == i, "%s: ray hit %d instead of %d" % [label, hit, i])
		if cells[i] > 0 or room["b"] == i or room["gold"] == i or room["bomb"] == i:
			var icon := centre + Vector3.UP * (0.27 if room["gold"] == i else 0.97)
			var point: Vector2 = camera.unproject_position(icon) * game.pixel_container.scale
			var piece: int = game._ray_pick_cell(point)
			_check(piece == i, "%s: top hit %d instead of %d" % [label, piece, i])
			picks += 1
		count += 1
		picks += 1
	_check(count > 0, label + " no usable cells")
