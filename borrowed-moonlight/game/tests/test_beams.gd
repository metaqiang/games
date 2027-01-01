extends SceneTree

## Run on the disposable project with --script res://tests/test_beams.gd.
var checks := 0
var failures := 0
var board: Node3D
var off_board := Vector2i.ZERO # x: red, y: cyan
var in_hole := Vector2i.ZERO
var poses := 0


# The headless MultiMesh backend cannot read back instance transforms.
# Inspect the actual crest coordinates just before the instance write.
class FlowProbe extends ShadowFlow:
	var points: Array[Vector3] = []

	func _pixel(at: Vector3, size: Vector3, _color: Color, _axes := Basis.IDENTITY) -> void:
		if size[size.min_axis_index()] >= 0.004:
			points.append(at)


func _init() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures < 10:
			printerr("Beam failure ", message)


func _colour(shaft: MeshInstance3D) -> Color:
	return shaft.material_override.get_shader_parameter("tint")


func _tip(shaft: MeshInstance3D) -> Vector3:
	return shaft.position + shaft.basis.y * 0.5


func _cell_at(room: Dictionary, pos: Vector3) -> int:
	var x := roundi(pos.x + (room.w - 1) * 0.5)
	var z := roundi(pos.z + (room.h - 1) * 0.5)
	return z * room.w + x if x >= 0 and x < room.w and z >= 0 and z < room.h else -1


# Index a settled frame by the emitting cell, not the pool order. An extra
# shaft outside the board must not hide a missing one of the same colour.
func _sources(room: Dictionary, tag: String) -> Dictionary:
	var sources := {}
	for shaft: MeshInstance3D in board._beam_pool:
		if not shaft.visible:
			continue
		var cell := _cell_at(room, shaft.position - shaft.basis.y * 0.5)
		_check(cell >= 0 and not sources.has(cell), "%s duplicate or invalid source %d" % [tag, cell])
		_check(_colour(shaft).a > 0.05 and shaft.global_transform.is_finite(), "%s invalid shaft %d" % [tag, cell])
		sources[cell] = shaft
	return sources


func _red_roof(room: Dictionary, ray: Dictionary) -> bool:
	return ray.has("top") and room.c[ray.i] > 0 and room.c[ray.j] > 0 \
			and ray.j != room.gold and ray.j != room.bomb and room.z[ray.i] - ray.span == room.z[ray.j] + 1


func _check_landings(state: Dictionary, paths: Array[Dictionary], tag: String) -> void:
	var room: Dictionary = state.worlds[0]
	# Two colours can land on the same cell. Check both independently.
	var pending: Array[Vector3i] = []
	var roofs: Array[Vector3i] = []
	for path in paths:
		var target: int = path.via.entrance if path.via != null else path.j
		var key := Vector3i(path.j, int(path.i == room.b), int(path.via != null))
		if path.live:
			roofs.append(key)
		if path.get("top_hit", false):
			_check(path.live and path.via == null, tag + " roof did not intercept the light")
		_check(path.span > 0 and room.z[path.i] - path.span == room.z[target] + int(path.get("top_hit", false)),
				"%s wrong shadow reach" % tag)
		pending.append(key)
	# Red on red is a visible wash on the blocker, never a live projection.
	for hit in PuzzleEngine.blocked_rays(state, 0):
		if _red_roof(room, hit):
			var key := Vector3i(hit.j, 0, 0)
			roofs.append(key)
			pending.append(key)
	for mark: MeshInstance3D in board.shadows_root.get_children():
		if mark.is_queued_for_deletion():
			continue
		if not mark.visible or mark.material_override.get_shader_parameter("fade") <= 0.0:
			continue
		var mat: ShaderMaterial = mark.material_override
		var cell := _cell_at(room, mark.position)
		var key := Vector3i(cell, int(mat.get_shader_parameter("is_water")), int(mat.get_shader_parameter("is_relay") == true))
		_check(pending.has(key), "%s false receiver at %d" % [tag, cell])
		if cell >= 0:
			var offset: Vector3 = mark.position - board.cell_to_local(room, cell)
			# The floor plane, the raised portal disc and a crate's
			# enamel are different receiving surfaces.
			var height := offset.y - (0.965 if roofs.has(key) else (0.09 if cell in room.portals else 0.0))
			_check(offset.slide(Vector3.UP).length() < 0.001
					and height > 0.0 and height < 0.04, "%s misplaced receiver %d" % [tag, cell])
		pending.erase(key)
	_check(pending.is_empty(), "%s missing receivers %s" % [tag, pending])


# Observe every projection drawn, including any accidental extra nodes
# outside the regular effect pool. Rebuild frees the old board at frame end.
func _receiver_snapshot() -> Array:
	var result := []
	for mark: MeshInstance3D in board.shadows_root.get_children():
		if mark.is_queued_for_deletion() or not mark.visible:
			continue
		var mat: ShaderMaterial = mark.material_override
		if mat.get_shader_parameter("fade") > 0.0:
			result.append([mark.position, mat.get_shader_parameter("is_water"),
					mat.get_shader_parameter("fade"), mat.get_shader_parameter("flow")])
	return result


# The exact L28 arrangement from the player: 39 (high), 48 (step),
# 57 (floor). Only 48 receives water, including during undo and redo.
func _check_tide_gate(level: Dictionary) -> void:
	var state: Dictionary = PuzzleEngine.replay(level, "UURDLL").state
	var room: Dictionary = state.worlds[0]
	_check(room.p == 28 and room.b == 39 and room.z[39] == 2 and room.z[48] == 1
			and room.z[57] == 0 and room.portals.has(40), "L28 Tide Gate fixture")
	var paths := PuzzleEngine.projections(state)
	_check(paths.any(func(r: Dictionary) -> bool: return r.i == 39 and r.j == 48 and r.span == 1), "L28 logical water target")
	board.rebuild_for_level(state, level.island)
	_check_landings(state, paths, "L28")
	var sources := _sources(room, "L28")
	_check(sources.has(39), "L28 missing crystal mist")
	if sources.has(39):
		var mist: MeshInstance3D = sources[39]
		_check(_colour(mist).a > 0.25 and _cell_at(room, _tip(mist)) == 48
				and absf(_tip(mist).y - 1.0) < 0.05, "L28 beam missed the first step")
	var before: Dictionary = PuzzleEngine.replay(level, "UUR").state
	var op := PuzzleEngine.command_for(before, "D")
	op.before = before
	var snapshots := []
	for tick in 21:
		var t := 1.0 - absf(tick - 10) / 10.0
		board.sync_state(op.state, op, t, false)
		var drawn := _receiver_snapshot().filter(func(item: Array) -> bool: return item[1])
		_check(drawn.size() <= 1, "L28 duplicate shadows during push")
		# The column at 39 first blocks the caster at 30. On undo the
		# beam must come back to that face, with no mark behind it.
		var mist := board._beam_pool[0] as MeshInstance3D
		_check(mist.visible and _colour(mist).b > _colour(mist).r, "L28 shaft vanished on push")
		if t < 0.5:
			var face: Vector3 = board.cell_to_local(room, 39)
			_check(_cell_at(room, _tip(mist)) == 39 and (_tip(mist).z <= face.z - 0.479 or _tip(mist).y >= face.y - 0.001),
					"L28 beam crossed wall")
		for item in drawn:
			_check(t >= 0.5 and _cell_at(room, item[0]) == 48, "L28 moving light stained wrong tile")
		if tick <= 10:
			snapshots.append(drawn)
		else:
			_check(drawn == snapshots[20 - tick], "L28 push did not rewind correctly")
	_check(snapshots[0].is_empty() and snapshots[10].size() == 1, "L28 receiver timing")


# The starting crystal casts two tiles onto the ground. One push to the
# right puts two steps in front. Only the first one receives the shadow.
func _check_push() -> void:
	var initial := PuzzleEngine.initial({
		"map": ["@B.", "...", "..."],
		"relief": ["222", "001", "001"]
	})
	var op := PuzzleEngine.command_for(initial, "R")
	op.before = initial
	board.rebuild_for_level(initial, 0)
	_check(initial.worlds[0].b == 1 and _receiver_snapshot().size() == 1, "Step starting target")
	_check(op.state.worlds[0].b == 2 and op.state.worlds[0].z[5] == 1, "Step raised target")
	var paths := PuzzleEngine.projections(op.state)
	_check(paths.size() == 1 and paths[0].j == 5 and paths[0].span == 1, "Step must land on the first box")
	# Put a flame on the displayed receiver. Only the projected ray can
	# reach it across the height difference, not horizontal contact.
	var lit := PuzzleEngine.copy_state(op.state)
	lit.worlds[0].c[5] = 1
	var pulse := PuzzleEngine.pulse(lit)
	_check(pulse.state.worlds[0].c[5] == -1 and pulse.count == 1, "Step box-top shadow must extinguish a flame")
	lit = PuzzleEngine.copy_state(op.state)
	lit.worlds[0].c[8] = 1
	pulse = PuzzleEngine.pulse(lit)
	_check(pulse.state.worlds[0].c[8] == 1 and pulse.count == 0, "Step back tile incorrectly quenched")
	var original := Vector3.ZERO
	for tick in 21:
		var t := 1.0 - absf(tick - 10) / 10.0
		board.sync_state(op.state, op, t, false)
		var marks := _receiver_snapshot()
		_check(marks.size() <= 1, "Step duplicate receivers during push or undo")
		if not marks.is_empty():
			_check(_cell_at(op.state.worlds[0], marks[0][0]) == (7 if t < 0.5 else 5), "Step wrong tile in transition")
		var water: MeshInstance3D
		for shaft: MeshInstance3D in board._beam_pool:
			if shaft.visible and _colour(shaft).b > _colour(shaft).r:
				_check(water == null, "Duplicate Step water beam")
				water = shaft
		_check(water != null, "Step beam vanished at tick %d" % tick)
		if water == null:
			continue
		var base: Vector3 = board._water_node.position
		var end := _tip(water)
		_check(_colour(water).a > 0.05 and water.basis.y.z > 0.0, "Step beam faded or reversed")
		_check(is_equal_approx(end.x, base.x) and is_zero_approx(water.basis.y.x), "Step beam detached")
		if tick == 0:
			original = end
		if tick == 10:
			_check(end.y >= 1.0 and is_equal_approx(end.z, base.z + 1.0), "Step beam missed the first box top")
			_check_landings(op.state, paths, "Step box top")
		if tick == 0 or tick == 20:
			_check(_receiver_snapshot().size() == 1, "Step receiver missing at departure")
			_check(end.is_equal_approx(original), "Step beam did not rewind")
			_check_landings(initial, PuzzleEngine.projections(initial), "Step rewind")
	board.sync_state(initial, {}, 1.0, false)
	_check(_receiver_snapshot().size() == 1, "Undo did not restore Step floor light")
	_check_landings(initial, PuzzleEngine.projections(initial), "Step undo")


# The original Chasing Light report. Keep the exact geometry independent of
# campaign revisions so both a covered ledge and a bare one stay tested.
func _check_chasing_light() -> void:
	var state := PuzzleEngine.initial({
		"map": ["#..11###", ".1.111.#", ".#B..1..", "...1..@.", "#.1....#", "##..#..#"],
		"relief": ["00022000", "02222220", "00122222", "00022222", "00001110", "00000000"]
	})
	board.rebuild_for_level(state, 0)
	for key in "QLD":
		var op := PuzzleEngine.command_for(state, PuzzleEngine.screen_to_world_key(state, key))
		_check(not op.has("error"), "L6 blocked at %s" % key)
		if op.has("error"):
			return
		state = op.state
		var room: Dictionary = state.worlds[0]
		board.rotation.y = state.view * PI * 0.5
		board.sync_state(state, {}, 1.0, false)
		var sources := _sources(room, "L6 " + key)
		_check(sources.has(3) and sources.has(4) and _cell_at(room, _tip(sources[4])) == 3, "L6 missing front hit")
		var red: Array[int] = []
		for item in _receiver_snapshot():
			if not item[1]:
				red.append(_cell_at(room, item[0]))
		_check(red.count(1) == 1 and not red.has(2), "L6 only the far cell should light up in the left column")
		if key == "D":
			_check(room.c[20] == 1 and sources.has(20) and _cell_at(room, _tip(sources[20])) == 19 and not red.has(18),
					"L6 flame reached the crystal through an empty ledge")
		_check_landings(state, PuzzleEngine.projections(state), "L6 " + key)
	board.rotation.y = 0.0


func _check_turn(level: Dictionary, prefix := "") -> void:
	var initial: Dictionary = PuzzleEngine.replay(level, prefix).state
	board.rebuild_for_level(initial, level.island)
	var saw_relay := false
	for key in ["E", "Q"]:
		var op := PuzzleEngine.command_for(initial, key)
		op.before = initial
		var snapshots := []
		for tick in 21:
			var t := 1.0 - absf(tick - 10) / 10.0
			board.rotation.y = (initial.view + op.spin * smoothstep(0.0, 1.0, t)) * PI * 0.5
			board.sync_state(op.get("arrived", op.state), op, t, false)
			if tick <= 10:
				snapshots.append(_receiver_snapshot())
			else:
				_check(_receiver_snapshot() == snapshots[20 - tick], "Receiver lighting failed to rewind")
			for shaft: MeshInstance3D in board._beam_pool:
				if not shaft.visible:
					continue
				if is_equal_approx(t, 0.5):
					_check(_colour(shaft).a < 0.001, "Diagonal shaft lit an unrelated tile mid-turn")
				if 0.0 < t and t < 1.0 and _colour(shaft).a > 0.1:
					var source := _cell_at(initial.worlds[0], shaft.position - shaft.basis.y * 0.5)
					if initial.worlds[0].portals.has(source):
						saw_relay = true
				var ray := shaft.global_basis.y.slide(Vector3.UP).normalized()
				_check(ray.dot(Vector3.BACK) > 0.9999, "Bearing changed mid-turn")
		var data := root.get_node("GameData")
		data.prefs.reduced = true
		board.rotation.y = (initial.view + op.spin) * PI * 0.5
		var arrived: Dictionary = op.get("arrived", op.state)
		board.sync_state(arrived, op, 0.1, false)
		_check_landings(arrived, PuzzleEngine.projections(arrived), "Reduced motion")
		_check(_receiver_snapshot() == snapshots[10], "Reduced motion receiver mismatch")
		for shaft: MeshInstance3D in board._beam_pool:
			if shaft.visible:
				var ray := shaft.global_basis.y.slide(Vector3.UP).normalized()
				_check(ray.dot(Vector3.BACK) > 0.9999, "Reduced motion bearing lag")
		data.prefs.reduced = false
		var top := board.to_global(board.cell_to_local(initial.worlds[0], initial.worlds[0].b) + Vector3.UP * 0.97)
		_check(board.pick_piece_top(top + Vector3.UP, Vector3.DOWN, -999) == initial.worlds[0].b, "Rotated box picking")
		board.rotation.y = 0.0
	if not prefix.is_empty():
		_check(saw_relay, "No portal outlet exercised during rotation")


# Derive the expected atmospheric shafts from the ordinary puzzle contacts,
# independently of the renderer. Only a raised emitter missing a real surface leaves atmospheric mist.
func _check_air(state: Dictionary, tag: String) -> Dictionary:
	var room: Dictionary = state.worlds[0]
	var d := (int(state.view) + 2) % 4
	var direction := Vector3(PuzzleEngine.DX[d], 0.0, PuzzleEngine.DY[d])
	var pending := {}
	var stopped := {}
	for hit in PuzzleEngine.blocked_rays(state, 0):
		stopped[hit.i] = true
	for window in PuzzleEngine.window_rays(state):
		stopped[window.src] = true
	for path in PuzzleEngine.projections(state, 0):
		stopped[path.i] = true
	for cell: int in room.c.size():
		var water: bool = cell == room.b
		if stopped.has(cell) or cell == room.gold or cell in room.gaps or (not water and room.c[cell] <= 0):
			continue
		var target := cell
		for step in int(room.z[cell]):
			target = PuzzleEngine.neighbor(room, target, d)
			if target < 0:
				break
		if target < 0 or room.c[target] == -2 or (not water and target in room.gaps):
			pending[cell] = water
			if room.z[cell] > 0:
				if target < 0:
					off_board[int(water)] += 1
				else:
					in_hole[int(water)] += 1
	var shafts := {}
	for shaft: MeshInstance3D in board._air_pool:
		if not shaft.visible:
			continue
		var cell := _cell_at(room, shaft.position - shaft.basis.y * 0.5)
		_check(pending.has(cell), "%s duplicate or unexpected mist at %d" % [tag, cell])
		if not pending.has(cell):
			continue
		var water: bool = pending[cell]
		var tint := _colour(shaft)
		_check(shaft.material_override.get_shader_parameter("open_end") == true, "%s hard light at an open edge" % tag)
		_check((tint.b > tint.r) == water and tint.a > 0.0 and tint.a < (0.32 if water else 0.27),
				"%s wrong mist colour or opacity at %d" % [tag, cell])
		_check(shaft.global_transform.is_finite() and shaft.basis.y.y < 0.0
				and shaft.basis.y.slide(Vector3.UP).normalized().dot(direction) > 0.9999,
				"%s mist direction at %d" % [tag, cell])
		shafts[cell] = shaft
		pending.erase(cell)
	_check(pending.is_empty(), "%s missing mist at %s" % [tag, pending.keys()])
	return shafts


# A settled ray has exactly one outcome. A second mesh outside
# ShadowsRoot is just as misleading as a second logical receiver.
func _check_single_outcome(state: Dictionary, tag: String) -> void:
	var room: Dictionary = state.worlds[0]
	var blocked: Array[Dictionary] = []
	var gates: Array[Dictionary] = []
	var air: Array[Dictionary] = []
	var paths: Array[Dictionary] = PuzzleEngine.trace(state, 0, blocked, gates, air)
	var seen: Dictionary = {}
	for ray: Dictionary in paths + blocked + gates + air:
		var source: int = ray.get("i", ray.get("src", -1))
		_check(not seen.has(source) and room.z[source] > 0, tag + " extra projection or spill")
		seen[source] = true
	for ray: Dictionary in air:
		_check(ray.span == room.z[ray.i] and not ray.has("j"), tag + " open ray gained a target")
	for cell: int in room.c.size():
		if room.z[cell] > 0 and (room.b == cell or room.c[cell] > 0):
			_check(seen.has(cell), tag + " missing emitter")
	for child: Node3D in board.fx_root.get_children():
		if child.visible and child is MeshInstance3D and child.material_override is ShaderMaterial:
			_check(child.material_override.shader != preload("res://shaders/shadow_socket.gdshader"),
					tag + " stray floor mark outside the receiver pool")


func _check_room(level: Dictionary) -> int:
	var initial := PuzzleEngine.initial(level)
	board.rebuild_for_level(initial, level.island)
	var relays := 0
	var states := [initial]
	var current := initial
	for k in level.solution:
		var op := PuzzleEngine.command_for(current, k)
		if op.has("arrived"):
			states.append(op.arrived)
		current = op.state
		states.append(current)
	var seen := {}
	for state: Dictionary in states:
		# Include the frame BEFORE chain reactions remove the receiver.
		# Keep player position because a cat on a ring breaks the relay.
		var key := PuzzleEngine.layout_key(state) + str(PuzzleEngine.part_id(state) >> 2)
		if seen.has(key):
			continue
		seen[key] = true
		relays += _check_pose(state.duplicate(), level)
	return relays


func _check_pose(initial: Dictionary, level: Dictionary) -> int:
	var room: Dictionary = initial.worlds[0]
	var relays := 0
	for turn in 4:
		poses += 1
		initial.view = turn
		board.rotation.y = turn * PI * 0.5
		board.sync_state(initial, {}, 1.0, false)
		var paths := PuzzleEngine.projections(initial, 0)
		var tag := "L%d step %d view %d" % [level.id + 1, initial.steps, turn]
		var sources := _sources(room, tag)
		var blocked := PuzzleEngine.blocked_rays(initial, 0)
		for ray: Dictionary in paths + blocked:
			var water: bool = ray.i == room.b
			_check(sources.has(ray.i), "%s missing shaft %d" % [tag, ray.i])
			if not sources.has(ray.i):
				continue
			var shaft: MeshInstance3D = sources[ray.i]
			var tint := _colour(shaft)
			_check((tint.b > tint.r) == water, "%s wrong colour %d" % [tag, ray.i])
			var target: int = ray.j if ray.has("top") or ray.via == null else ray.via.entrance
			var tip := _tip(shaft)
			var delta: Vector3 = tip - board.cell_to_local(room, target)
			var dir := Vector3(PuzzleEngine.DX[ray.d], 0.0, PuzzleEngine.DY[ray.d])
			var reach := delta.dot(dir)
			_check(absf(delta.dot(dir.cross(Vector3.UP))) < 0.001, tag + " beam deflected")
			if _red_roof(room, ray):
				_check(ray.get("top_hit", false) and tip.is_equal_approx(ShadowFlow.crown(board.cell_to_local(room, target))),
						tag + " missed red roof")
			elif ray.has("top"):
				var ceiling: float = ray.top
				if target == room.gold:
					ceiling += board.nested_board.scale.y * (CourtyardFrame.DEPTH + 0.42)
				_check(reach >= -0.501 and reach < -0.15 and tip.y <= ceiling + 0.001,
						"%s crossed blocker %d -> %d" % [tag, ray.i, target])
				var plane: Vector4 = shaft.material_override.get_shader_parameter("stop_plane")
				_check(plane.w > 0.0 and is_equal_approx(plane.w, plane.y * 0.5), tag + " unclipped volume")
			elif ray.live and ray.via == null:
				_check(tip.is_equal_approx(ShadowFlow.crown(board.cell_to_local(room, target))), tag + " beam missed receiving block")
			elif target in room.portals:
				_check(delta.y > 0.09 and delta.length() < 0.11, tag + " beam missed portal")
			else:
				_check(delta.length() < 0.05, tag + " beam missed landing")
			sources.erase(ray.i)
		_check_air(initial, tag)
		_check_single_outcome(initial, tag)
		var active := {}
		for path in paths:
			if path.via != null:
				relays += 1
				var outlet: int = path.via.exit
				for ring in [path.via.entrance, outlet]:
					var mat: ShaderMaterial = board._portal_mats[ring]
					var tint: Color = mat.get_shader_parameter("relay_color")
					active[ring] = true
					_check(mat.get_shader_parameter("relay_glow") > 0.95 and (tint.b > tint.r) == (path.i == room.b),
							tag + " wrong portal glow")
				_check(sources.has(outlet), "%s missing portal outlet %d" % [tag, outlet])
				if sources.has(outlet):
					var tint := _colour(sources[outlet])
					_check((tint.b > tint.r) == (path.i == room.b), "%s relay colour" % tag)
					_check(_cell_at(room, _tip(sources[outlet])) == path.j, "%s relay destination" % tag)
					sources.erase(outlet)
		for ring in board._portal_mats:
			if not active.has(ring):
				_check(board._portal_mats[ring].get_shader_parameter("relay_glow") == 0.0, tag + " stale portal")
		_check(sources.is_empty(), "%s stray shafts from %s" % [tag, sources.keys()])
		_check_landings(initial, paths, tag)
		_check_surface_lights(room, paths, tag)
		if room.b >= 0:
			var top := board.to_global(board.cell_to_local(room, room.b) + Vector3.UP * 0.97)
			_check(board.pick_piece_top(top + Vector3.UP, Vector3.DOWN, -999) == room.b, "Water pick L%d" % (level.id + 1))
	board.rotation.y = 0.0
	return relays


func _check_step(level: Dictionary) -> void:
	var initial := PuzzleEngine.initial(level)
	board.rebuild_for_level(initial, level.island)
	var water := board._beam_pool[0] as MeshInstance3D
	_check(_cell_at(initial.worlds[0], _tip(water)) == 39, "L4 opening step")
	var state: Dictionary = PuzzleEngine.replay(level, "RRQDR").state
	var room: Dictionary = state.worlds[0]
	board.sync_state(state, {}, 1.0, false)
	var paths := PuzzleEngine.projections(state)
	_check(paths.size() == 1 and paths[0].i == 32 and paths[0].j == 34, "L4 far target")
	_check_landings(state, paths, "L4")
	var sources := _sources(room, "L4")
	_check(sources.has(32) and _colour(sources[32]).a > 0.25
			and _cell_at(room, _tip(sources[32])) == 34, "L4 missing water shaft")


func _check_reach_lesson(level: Dictionary) -> void:
	var data := root.get_node("GameData")
	board.teach_shadow = level.teach_shadow
	board.teach_reach = level.teach_reach
	board.rebuild_for_level(PuzzleEngine.initial(level), level.island)
	# A ledge catches the opening ray one tile away, even at full height.
	# On the ridge a wall blocks the ray altogether. The quarter turn then
	# exposes the full two tiles. Pushing down shortens the reach to one.
	for reduced: bool in [false, true]:
		data.prefs.reduced = reduced
		for sample: Array in [["", 30, 39], ["RR", 32, -1], ["RQQ", 31, 22],
				["RRQDR", 32, 34], ["RRQDRU", 23, 24], ["RRQDR", 32, 34]]:
			var state: Dictionary = PuzzleEngine.replay(level, sample[0]).state
			var room: Dictionary = state.worlds[0]
			board.sync_state(state, {}, 1.0, false)
			_check(room.b == sample[1], "L4 crystal location")
			_check(board._tile_nodes[room.b].surface.get_shader_parameter("source_tint") == 1.0, "L4 crystal reflection")
			_check(board._water_node.get_node("Enamel").cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Opaque crystal")
			for rec: Dictionary in board._fire_nodes.values():
				_check(rec.node.get_node("Enamel").cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Opaque flame")
			for cell: int in board._tile_nodes:
				_check((_tile_uniform(cell, &"pool_light").z > 0.0) == (cell == sample[2]), "L4 false receiver " + sample[0])
		if not reduced:
			var before := PuzzleEngine.replay(level, "RRQDR").state as Dictionary
			var drop := PuzzleEngine.command_for(before, "U")
			drop.before = before
			for t: float in [0.0, 0.5, 1.0, 0.5, 0.0]:
				board.sync_state(drop.state, drop, t, false)
				var hidden := _tile_uniform(34, &"pool_light").z <= 0.0 and _tile_uniform(24, &"pool_light").z <= 0.0
				_check(hidden == (t == 0.5), "L4 marked a false landing mid-drop or on undo")
	board.teach_shadow = false
	board.teach_reach = false
	data.prefs.reduced = false


# On the flipped board, a right press tucks a flame under the beam.
# The roof intercepts the beam before it reaches the stone. L20 is a fixed
# historical fixture. L55 is replayed directly from the current campaign.
func _check_intercept(level: Dictionary, route: String, screen_key: String,
		source: int, near_cell: int, far_cell: int) -> void:
	var tag := "L%d intercept " % (level.id + 1)
	var prior := PuzzleEngine.replay(level, route.left(-1))
	_check(not prior.has("error"), tag + "setup")
	if prior.has("error"):
		return
	var before: Dictionary = prior.state
	var room: Dictionary = before.worlds[0]
	var key := PuzzleEngine.screen_to_world_key(before, screen_key)
	var op := PuzzleEngine.command_for(before, key)
	_check(key == route.right(1) and before.view == 2 and room.b == source and not op.has("error"),
			tag + "screen direction")
	if op.has("error"):
		return
	op.before = before
	_check(op.has("arrived") and PuzzleEngine.remaining(op.state) == 0,
			tag + "moving the flame under the beam must quench it")
	if not op.has("arrived"):
		return
	var wave: Dictionary = op.auto.frames[0].waves[0]
	_check(wave.get("top_hit", false) and wave.from == source and wave.to == near_cell,
			tag + "first contact must be the flame's top face")
	var data := root.get_node("GameData")
	var previous: bool = data.prefs.reduced
	board.rebuild_for_level(before, level.island)
	for reduced: bool in [false, true]:
		data.prefs.reduced = reduced
		for pose: Dictionary in [before, op.arrived, before, op.arrived, op.state]:
			board.sync_state(pose, {}, 1.0, false)
			_check_single_outcome(pose, tag)
			var marks := _receiver_snapshot()
			var shafts := _sources(room, tag)
			_check(shafts.has(source), tag + "missing beam")
			if not shafts.has(source):
				continue
			if pose.worlds[0].c[near_cell] > 0:
				var roof := ShadowFlow.crown(board.cell_to_local(room, near_cell))
				_check(marks.size() == 1 and marks[0][1] and marks[0][0].is_equal_approx(roof)
						and _tip(shafts[source]).is_equal_approx(roof)
						and _tile_uniform(far_cell, &"pool_light") == Vector4.ZERO
						and _tile_uniform(near_cell, &"pool_light") == Vector4.ZERO, tag + "detached or duplicate landing")
			else:
				_check(marks.size() == 1 and _cell_at(room, marks[0][0]) == far_cell
						and _cell_at(room, _tip(shafts[source])) == far_cell, tag + "lost far tile")
		if not reduced:
			var forward := []
			for tick in 21:
				var t := 1.0 - absf(tick - 10) / 10.0
				board.sync_state(op.arrived, op, t, false)
				var marks := _receiver_snapshot()
				_check(marks.size() <= 1 and (marks.is_empty() or _cell_at(room, marks[0][0]) in [far_cell, near_cell]),
						tag + "extra light during the push")
				if tick <= 10:
					forward.append(marks)
				else:
					_check(marks == forward[20 - tick], tag + "undo changed the receiver")
	data.prefs.reduced = previous


# Keep the former Rain Catcher shelf as a regression fixture even after
# redesigning the island finale. No continuation over the lip.
func _check_rain() -> void:
	var level: Dictionary = {
		"island": 0,
		"map": ["##1111.#", "#11..1..", "###1#...", "..B..#1#", ".@.....#", "#..#..##"],
		"relief": ["00222220", "02222221", "00020111", "12220020", "11111110", "01101100"]
	}
	var state: Dictionary = PuzzleEngine.replay(level, "URRDRRREUUUQ").state
	var room: Dictionary = state.worlds[0]
	_check(room.b == 28 and room.p == 14 and room.c[13] > 0 and room.z[13] == 2
			and room.z[21] == 1 and room.c[29] == -2, "L9 Rain Catcher fixture")
	board.rebuild_for_level(state, level.island)
	var paths := PuzzleEngine.projections(state)
	_check(paths.any(func(ray: Dictionary) -> bool: return ray.i == 13 and ray.j == 21 and ray.span == 1),
			"L9 lost the shelf landing")
	_check_landings(state, paths, "L9")
	var air := _check_air(state, "L9")
	_check(not air.has(21), "L9 mist extended beyond first surface")
	room.c[29] = 1
	room.z[29] = 0
	board.rebuild_for_level(state, level.island)
	air = _check_air(state, "L9 with block")
	_check(not air.has(21) and not _sources(room, "L9").has(29), "L9 lit a second block past the ledge")
	_check_landings(state, paths, "L9 with block")


func _check_red_roof() -> void:
	var state := PuzzleEngine.initial({"map": ["B.@", ".1.", ".1.", "..."],
			"relief": ["000", "020", "000", "000"]})
	var room: Dictionary = state.worlds[0]
	var blocked := PuzzleEngine.blocked_rays(state)
	_check(blocked.size() == 1 and blocked[0].i == 4 and blocked[0].j == 7
			and PuzzleEngine.projections(state).is_empty() and PuzzleEngine.pulse(state).count == 0,
			"Red roof must remain an inactive blocker")
	board.rebuild_for_level(state, 0)
	var beams := _sources(room, "red roof")
	var roof := ShadowFlow.crown(board.cell_to_local(room, 7))
	_check(beams.has(4) and _tip(beams[4]).is_equal_approx(roof), "Red shaft missed the roof")
	var marks := _receiver_snapshot()
	_check(marks.size() == 1 and not marks[0][1] and marks[0][0].is_equal_approx(roof),
			"Red wash absent or not on the roof")
	_check(_check_air(state, "red roof").is_empty(), "Red light passed through a blocker")


func _check_blockers() -> void:
	# The front fire catches the beam on its roof. The one behind
	# can only be quenched by a later wave, never by this projection.
	var state := PuzzleEngine.initial({"map": ["@B", "..", ".."], "relief": ["22", "00", "00"]})
	var room: Dictionary = state.worlds[0]
	room.c[3] = 1
	room.c[5] = 1
	board.rebuild_for_level(state, 0)
	var pulse := PuzzleEngine.pulse(state)
	_check(pulse.count == 2 and pulse.frames.size() == 2 and pulse.frames[0].waves[0].to == 3
			and pulse.frames[0].waves[0].get("top_hit", false) and pulse.frames[1].waves[0].to == 5
			and not pulse.frames[1].waves[0].shadow, "roof and chain out of order")
	_check_landings(state, PuzzleEngine.projections(state), "roof before chain")
	var mist := board._beam_pool[0] as MeshInstance3D
	_check(mist.visible and _cell_at(room, _tip(mist)) == 3 and _tip(mist).y > 0.965
			and _receiver_snapshot().size() == 1, "missing roof beam")
	room.c[3] = 0
	pulse = PuzzleEngine.pulse(state)
	_check(pulse.count == 1 and pulse.frames[0].waves[0].to == 5 and pulse.frames[0].waves[0].shadow,
			"uncovered flame missed its shadow")
	room.c[5] = -2
	board.sync_state(state, {}, 1.0, false)
	_check(not mist.visible and _receiver_snapshot().is_empty(), "hole gained a spill")
	_check(_check_air(state, "hole").has(1), "Missing mist over an empty end")
	room.z[3] = 3
	board.rebuild_for_level(state, 0)
	var blocked := _sources(room, "tall wall")
	_check(blocked.has(1) and _cell_at(room, _tip(blocked[1])) == 3 and _receiver_snapshot().is_empty(), "lost wall before hole")
	_check(_check_air(state, "tall wall").is_empty(), "Mist crossed a wall before a hole")


# Other flames can cast independent floor marks while one ray hits enamel.
# Account for every shaft and mark, then match the live tip without relying
# on the order of the renderer's effect pool.
func _check_contact_lights(lit: Dictionary, expected: Dictionary, source: int, tag: String) -> Dictionary:
	var room: Dictionary = lit.worlds[0]
	var paths := PuzzleEngine.projections(lit)
	var blocked := PuzzleEngine.blocked_rays(lit, 0)
	var sources := _sources(room, tag)
	var marks := _receiver_snapshot()
	_check(paths.size() == expected.size() and marks.size() == expected.size()
			and sources.size() == expected.size() + blocked.size(),
			tag + "extra or missing light")
	for ray: Dictionary in blocked:
		_check(sources.has(ray.i), tag + "missing blocked shaft")
	for ray: Dictionary in paths:
		_check(expected.get(ray.i) == ray.j and ray.live == (ray.i == source)
				and sources.has(ray.i) and _cell_at(room, _tip(sources[ray.i])) == ray.j,
				tag + "wrong shaft or landing")
		# The live tip follows the shrinking piece. Floor marks sit just
		# below their shafts, so a fixed enamel height cannot test both.
		var hits := marks.filter(func(mark: Array) -> bool:
				return _cell_at(room, mark[0]) == ray.j and mark[1] == (room.b == ray.i))
		_check(hits.size() == 1 and sources.has(ray.i)
				and (hits[0][0].is_equal_approx(_tip(sources[ray.i])) if ray.live
				else hits[0][0].distance_to(_tip(sources[ray.i])) < 0.02),
				tag + "duplicate or detached receiver")
	return sources


# Exercise actual surface contacts in both directions, including link and undo.
func _check_shadow_contact(level: Dictionary, keys: String, source: int, receiver: int,
		floor_rays: Dictionary = {}) -> void:
	var before: Dictionary = PuzzleEngine.replay(level, keys.left(-1)).state
	var op := PuzzleEngine.command_for(before, keys.right(1))
	var tag := "L%d contact " % (level.id + 1)
	_check(op.has("arrived") and op.type == "orbit", tag + "missing turn")
	if not op.has("arrived"):
		return
	op.before = before
	var lit: Dictionary = op.arrived
	var room: Dictionary = lit.worlds[0]
	var frame: Dictionary = op.auto.frames[0]
	var wave: Dictionary = frame.waves[0]
	var expected_rays := floor_rays.duplicate()
	expected_rays[source] = receiver
	var target: Vector3 = board.cell_to_local(room, receiver)
	var high: Vector3 = board.cell_to_local(room, source)
	var forward: bool = room.b == source
	var direction := (target - high).slide(Vector3.UP).normalized()
	_check(wave.shadow and wave.from == room.b and wave.meet == null
			and wave.to == (receiver if forward else source), tag + "wrong contact")
	_check(ShadowFlow.is_water_landing(wave, room) == forward, tag + "misidentified caster")
	board.rebuild_for_level(before, level.island)
	var poses := []
	for tick in 21:
		var t := 1.0 - absf(tick - 10) / 10.0
		board.sync_state(lit, op, t, false)
		var marks := _receiver_snapshot()
		if tick <= 10:
			poses.append(marks)
		else:
			_check(marks == poses[20 - tick], tag + "undo changed the landing")
	var probe := FlowProbe.new()
	var first_radius: float = 0.0
	for t: float in [0.05, 0.35, 0.65, 0.96]:
		board.sync_state(lit, {"type": "link", "frame": frame}, t, false)
		var sources := _check_contact_lights(lit, expected_rays, source, tag)
		_check(sources.has(source), tag + "shaft vanished before contact")
		if not sources.has(source):
			continue
		var shaft: MeshInstance3D = sources[source]
		var tip := _tip(shaft)
		var start := tip - shaft.basis.y
		var tip_offset := start - high
		_check(tip_offset.dot(direction) > 0.0 and tip_offset.slide(Vector3.UP).length() < 0.095
				and tip_offset.y > 0.90 and tip_offset.y < 1.0 and _colour(shaft).a > 0.35, tag + "detached emitter")
		_check((tip - target).slide(Vector3.UP).length() < 0.001 and tip.y > target.y + 0.965
				and tip.y <= target.y + 1.0, tag + "shaft missed enamel")
		var fire: Node3D = board._fire_nodes[wave.to].node
		_check(fire.visible and is_equal_approx(fire.scale.x, 1.0), tag + "premature quench")
		probe.points.clear()
		probe.sample(board._tile_nodes, frame, "link", t, room, false)
		_check(probe.points.size() == board._shadow_flow.multimesh.visible_instance_count, tag + "wrong water mesh")
		if not forward:
			var expected := start.lerp(tip, 1.0 - t)
			_check(not probe.points.is_empty() and probe.points[0].distance_to(expected) < 0.01,
					tag + "return water left the fire shadow")
			continue
		_check(probe.points.is_empty() == (t < 0.12), tag + "water must follow the light")
		var radius: float = 0.0
		for point: Vector3 in probe.points:
			var offset := point - tip
			radius = maxf(radius, offset.slide(Vector3.UP).length())
			_check(offset.y >= 0.0 and offset.y < 0.035 and radius < 0.33
					and _cell_at(room, point) == receiver, tag + "water appeared outside the lit enamel")
		if t == 0.35:
			first_radius = radius
		elif t == 0.65:
			_check(radius > first_radius + 0.05, tag + "water failed to spread from the centre")
	probe.free()
	var data := root.get_node("GameData")
	data.prefs.reduced = true
	board.sync_state(lit, {"type": "link", "frame": frame}, 0.4, false)
	_check_contact_lights(lit, expected_rays, source, tag + "reduced ")
	_check(board._shadow_flow.multimesh.visible_instance_count == 0, tag + "extra flash in reduced motion")
	data.prefs.reduced = false
	board.sync_state(lit, {"type": "pulse", "frame": frame}, 0.5, false)
	_check_contact_lights(lit, expected_rays, source, tag + "quenching ")
	board.sync_state(op.state, {}, 1.0, false)
	_check_landings(op.state, PuzzleEngine.projections(op.state), tag + "after")


func _check_window() -> void:
	var state := PuzzleEngine.initial({"map": ["@B.", "...", ".G.", "...", "..."], "relief": ["020", "000", "000", "000", "000"],
			"inside": ["...", "...", "..."], "door": "UD", "light": "window"})
	var room: Dictionary = state.worlds[0]
	var inside: Dictionary = state.worlds[1]
	board.rebuild_for_level(state, 0)
	var nested: Node3D = board.nested_board
	var glow: Node3D = nested._sill_marks[1]
	var shaft := board._sill_rays[1] as MeshInstance3D
	_check(shaft.visible and glow.visible and _cell_at(inside, glow.position) == 4, "incoming beam missed courtyard centre")
	_check(_receiver_snapshot().is_empty() and board._beam_pool.is_empty(), "duplicated window ray")
	_check(_check_air(state, "window").is_empty(), "Window also cast empty mist")
	for occupied in [true, false]:
		inside.c[4] = int(occupied)
		board.sync_state(state, {}, 1.0, false)
		var height: float = glow.position.y - nested.cell_to_local(inside, 4).y
		_check(height > 0.98 if occupied else height < 0.07, "Courtyard mark under a cube or floating over bare stone")
		_check(board.to_global(_tip(shaft)).is_equal_approx(glow.global_position), "Courtyard beam and mark diverged")
	# Both doors are occupied. The beam arrives from above, independent
	# of the gate, and only an actual hole at the centre can stop it.
	inside.c[1] = 1
	inside.c[7] = 1
	for surface: int in [0, 1, -2, 0]:
		inside.c[4] = surface
		board.sync_state(state, {}, 1.0, false)
		var received := surface != -2
		_check(glow.visible == received and shaft.visible == received
				and not board._sill_rays[0].visible and _receiver_snapshot().is_empty(), "wrong centre receiver")
		if received:
			_check(board.to_global(_tip(shaft)).is_equal_approx(glow.global_position)
					and _sources(room, "occupied doors").is_empty(), "door stole the centre beam")
		else:
			var blocked := _sources(room, "missing centre")
			_check(blocked.has(1) and _cell_at(room, _tip(blocked[1])) == 7, "missing court stop")


# L18: the first stone is one layer below the beam. Both when bare and
# when carrying the low court, it must stay dark. Inspect actual nodes.
func _check_low_court(level: Dictionary) -> void:
	var bare: Dictionary = PuzzleEngine.replay(level, "RDDDQ").state
	var walk := "RURULLRDDDDDDDLULLURUQ"
	var state: Dictionary = PuzzleEngine.replay(level, walk).state
	var m: Dictionary = state.worlds[0]
	var empty_centre: Dictionary = PuzzleEngine.replay(level, walk + "DDRRDR").state
	var ready: Dictionary = PuzzleEngine.replay(level, "RURULLRDDDDDDDQ").state
	var received: Dictionary = PuzzleEngine.command_for(ready, "R").state
	_check(state.view == 3 and m.b == 45 and m.gold == 47 and m.p == 40, "L18 fixture")
	board.rebuild_for_level(state, level.island)
	var stone: Vector3 = board.cell_to_local(m, 48)
	var data := root.get_node("GameData")
	for reduced in [false, true]:
		data.prefs.reduced = reduced
		board.sync_state(bare, {}, 1.0, false)
		var bare_marks := _receiver_snapshot()
		var bare_lights := _sources(bare.worlds[0], "L18 bare")
		_check(bare.worlds[0].gold == 12 and bare.worlds[0].p == 40
				and bare_marks.size() == 1 and bare_marks[0][1] and _cell_at(m, bare_marks[0][0]) == 48
				and bare_lights.has(45) and _tip(bare_lights[45]).distance_to(stone) < 0.05,
				"L18 the beam must clear empty 47 and land only on 48")
		_check_single_outcome(bare, "L18 bare stone")
		for pose: Dictionary in [state, empty_centre, received, state]:
			board.sync_state(pose, {}, 1.0, false)
			var pools := _receiver_snapshot()
			var shafts := _sources(pose.worlds[0], "L18")
			var enters: bool = board._sill_rays[1].visible
			var centre: Node3D = board.nested_board._sill_marks[1]
			_check(centre.visible == enters, "L18 gate and centre disagree")
			if pose.worlds[0].gold == 47:
				_check(not enters and shafts.has(45) and _tip(shafts[45]).distance_to(stone) < 0.05,
						"L18 beam must cross the low rim to tile 48")
				if shafts.has(45):
					var beam: MeshInstance3D = shafts[45]
					var origin := beam.position - beam.basis.y * 0.5
					var rim: Vector3 = board.cell_to_local(m, 47)
					var above := origin.lerp(_tip(beam), (rim.x - origin.x) / beam.basis.y.x)
					_check(above.y - rim.y > 0.9, "L18 shaft runs inside the courtyard instead of clearing it")
				_check(pools.size() == 1 and pools[0][1] and pools[0][0].distance_to(stone) < 0.04,
						"L18 only the far stone may receive the shadow")
				_check_single_outcome(pose, "L18 low rim")
			else:
				_check(enters and _cell_at(pose.worlds[1], centre.position) == 7 and pools.is_empty()
						and shafts.is_empty(), "L18 must transfer the footprint to the centre only")
	data.prefs.reduced = false
	# Both miniature poses must show only the landing on 48.
	var pip: Node3D = board.get_script().new()
	pip.is_miniature = true
	root.add_child(pip)
	pip.rebuild_for_level(state, level.island)
	for prefix in [12, 13, 12]:
		var inside: Dictionary = PuzzleEngine.replay(level, walk.left(prefix) + "Q").state
		pip.sync_state(inside, {}, 1.0, false)
		var active: Array = pip._shadow_pool.filter(func(mark: Node3D) -> bool: return mark.visible)
		_check(inside.layer == 1 and active.size() == 1, "L18 extra miniature landing")
		_check(pip._shadow_pool[0].visible and _cell_at(m, pip._shadow_pool[0].position) == 48,
				"L18 missing final stone on corner map")
	pip.queue_free()


func _check_flat_ground() -> void:
	var flat := PuzzleEngine.initial({"map": ["@B.", "...", ".1."], "relief": ["000", "000", "000"]})
	board.rebuild_for_level(flat, 0)
	for turn in 4:
		flat.view = turn
		board.sync_state(flat, {}, 1.0, false)
		_check(_receiver_snapshot().is_empty() and _sources(flat.worlds[0], "flat").is_empty(),
				"ground-level crystal or fire lit a neighbouring tile")
		_check_air(flat, "flat view %d" % turn)


func _check_meeting() -> void:
	var probe := FlowProbe.new()
	for rising in [false, true]:
		var state := PuzzleEngine.initial({"map": ["@..", "...", "..."], "relief": ["220", "010", "000"]})
		var room: Dictionary = state.worlds[0]
		room.b = 4 if rising else 1
		room.c[1 if rising else 4] = 1
		board.rebuild_for_level(state, 0)
		var pulse := PuzzleEngine.pulse(state)
		_check(pulse.count == 1, "missed opposite colour")
		var frame: Dictionary = pulse.frames[0]
		var wave: Dictionary = frame.waves[0]
		_check(wave.meet == 4 and ShadowFlow.legs(wave) == [Vector2i(wave.from, wave.to)],
				"water must stop on the first block")
		for tick in range(17, 101):
			var t: float = tick * 0.01
			board.sync_state(state, {"type": "link", "frame": frame}, t, false)
			var joint: Vector3 = board.contact_point(room, wave)
			var lights: Dictionary = _sources(room, "first surface")
			_check(lights.size() == 2 and _tip(lights[1]).is_equal_approx(joint)
					and _cell_at(room, _tip(lights[4])) == 7, "incoming ray passed through a solid")
			_check_landings(state, PuzzleEngine.projections(state), "first surface")
			probe.points.clear()
			probe.sample(board._tile_nodes, frame, "link", t, room, false)
			_check(board._shadow_flow.multimesh.visible_instance_count == probe.points.size(), "incorrect crest")
			for point: Vector3 in probe.points:
				_check(point.z < 0.49 and point.y >= 1.96, "quench crossed the receiving surface")
		probe.points.clear()
		probe.sample(board._tile_nodes, frame, "link", 0.56, room, true)
		_check(probe.points.is_empty(), "animated water in reduced motion")
	probe.free()


func _tile_uniform(index: int, parameter: StringName) -> Vector4:
	var surface: ShaderMaterial = board._tile_nodes[index].surface
	var value: Variant = surface.get_shader_parameter(parameter)
	# Headless rendering may return null for a shader's untouched zero default.
	return value if value is Vector4 else Vector4.ZERO


# Check the actual receiving materials for every settled campaign pose. A
# marker over a block, bridge or portal must never paint the floor below it.
func _check_surface_lights(room: Dictionary, paths: Array[Dictionary], tag: String) -> void:
	var expected: Dictionary[int, Vector4] = {}
	for ray: Dictionary in paths:
		if ray.live or ray.j in room.portals or ray.j in room.gaps:
			continue
		var water: bool = ray.i == room.b
		expected[ray.j] = Vector4(PuzzleEngine.DX[ray.d], PuzzleEngine.DY[ray.d],
				1.0 if water else -1.0, float(water))
	for cell: int in board._tile_nodes:
		var light := _tile_uniform(cell, &"pool_light")
		var wanted: Vector4 = expected.get(cell, Vector4.ZERO)
		if not light.is_equal_approx(wanted):
			_check(false, "%s surface %d has %s, expected %s" % [tag, cell, light, wanted])
	_check(board._lit_tiles.size() == expected.size(), tag + " duplicate or stale surface lights")


func _check_contacts() -> void:
	var initial := PuzzleEngine.initial({
		"map": ["@B..1.", "..I...", "......"], "relief": ["111111", "000000", "000000"]
	})
	var push := PuzzleEngine.command_for(initial, "R")
	push.before = initial
	board.rebuild_for_level(initial, 0)
	_check(not (board._bud_shadow is MeshInstance3D), "Paw occlusion regressed to a floating disc")
	for mark: MeshInstance3D in board._shadow_pool:
		if mark.visible:
			_check(mark.material_override.get_shader_parameter("on_stone") == true,
					"A second floating decal still covers the stone")
	_check(_tile_uniform(0, &"paw_contact").w > 0.99 and _tile_uniform(1, &"box_contact").w > 0.99,
			"Missing paw or crystal contact")
	_check(_tile_uniform(6, &"paw_contact").w == 0.0 and _tile_uniform(7, &"box_contact").w == 0.0,
			"Contact crossed a ledge")
	_check(_tile_uniform(3, &"heat_edges").z > 0.99 and _tile_uniform(5, &"heat_edges").x > 0.99,
			"Fire failed to warm both neighbouring faces")
	_check(_tile_uniform(6, &"heat_edges") == Vector4.ZERO and _tile_uniform(0, &"heat_edges") == Vector4.ZERO,
			"Heat wrapped a row or leaked across a terrace")
	_check(board._cinders.visible_instance_count == 3, "Missing ember batch on a real fire receiver")
	var edge := _tile_uniform(6, &"contact_edges")
	_check(edge.y == 1.0 and edge.x == 0.0, "Contact missed the upper step or wrapped a row")
	_check(board._tile_nodes[7].top_mat != null and board._tile_nodes[8].ice_mat != null,
			"Contact test needs stone and ice")
	var stone: ShaderMaterial = board._tile_nodes[7].surface
	var ice: ShaderMaterial = board._tile_nodes[8].surface
	var samples: Array[Array] = []
	for tick in 21:
		var t := 1.0 - absf(tick - 10) / 10.0
		board.sync_state(push.state, push, t, false)
		var first := _tile_uniform(7, &"pool_light")
		var second := _tile_uniform(8, &"pool_light")
		var paw := _tile_uniform(0, &"paw_contact")
		var old_box := _tile_uniform(1, &"box_contact")
		var new_box := _tile_uniform(2, &"box_contact")
		var pose := [first, second, paw, old_box, new_box]
		if tick <= 10:
			samples.append(pose)
		else:
			_check(pose == samples[20 - tick], "Undo changed the contact pose")
		_check(stone == board._tile_nodes[7].surface and ice == board._tile_nodes[8].surface,
				"Moving a piece replaced tile materials")
		_check(first.z * second.z == 0.0 and _tile_uniform(10, &"pool_light").z < -0.99,
				"Moving water duplicated its landing or dimmed the stationary fire")
		if t == 0.0 or t == 1.0:
			_check((first.z > 0.99 if t == 0.0 else second.z > 0.99), "Missed stone or ice landing")
		if t == 0.5:
			_check(is_zero_approx(first.z) and is_zero_approx(second.z), "Mid-push light floated between tiles")
			_check(paw.w > 0 and paw.w < 1.0 and paw.x > 0.0, "Paw shadow did not lift with the cat")
			_check(old_box.x > 0.0 and new_box.x < 0.0 and old_box.w > 0.0 and new_box.w > 0.0,
					"Box shadow snapped across tile seam")
	var clear := PuzzleEngine.command_for(push.state, "R")
	for interrupted: bool in [false, true]:
		board.sync_state(clear.arrived, {"type":"pulse", "frame":clear.auto.frames[0]}, 0.20, false)
		var heat := _tile_uniform(4, &"box_contact").w
		var spill := _tile_uniform(5, &"heat_edges").x
		board.finish_quenching(clear.state)
		board.sync_state(clear.state, {}, 1.0, false)
		board._process(0.035)
		var cooled := _tile_uniform(4, &"box_contact").w
		_check(_tile_uniform(5, &"heat_edges").x < spill, "Neighbour stayed hot as flame cooled")
		_check(cooled > 0 and cooled < heat, "Shrinking fire left a full-size contact")
		if interrupted:
			board.clear_quench_tails()
		else:
			board._process(0.15)
		_check(_tile_uniform(4, &"box_contact") == Vector4.ZERO,
				"Cooling or cancelling the last flame left a stale contact")
	board.sync_state(clear.state, {}, 1.0, false)
	_check(_tile_uniform(4, &"box_contact").w == 0 and _tile_uniform(10, &"pool_light") == Vector4.ZERO,
			"Extinguished fire left a contact or lit tile")
	_check(_tile_uniform(5, &"heat_edges") == Vector4.ZERO and board._cinders.visible_instance_count == 0,
			"Extinguished fire left light or sparks")
	var away := PuzzleEngine.copy_state(initial)
	away.view = 2
	board.sync_state(away, {}, 1.0, false)
	_check_surface_lights(away.worlds[0], [], "turn into open air")
	var data := root.get_node("GameData")
	data.prefs.reduced = true
	board.sync_state(initial, {}, 1.0, false)
	_check(board._cinders.visible_instance_count == 0, "Reduced motion retained moving sparks")
	var still := _tile_uniform(7, &"pool_light")
	_check(still.z > 0.99 and still.w == 0.0, "Reduced motion lost the landing or kept its ripple")
	data.prefs.reduced = false


func _run() -> void:
	await process_frame
	var data := root.get_node("GameData")
	var reduced := bool(data.prefs.reduced)
	data.prefs.reduced = false
	board = load("res://scripts/world/board_renderer_3d.gd").new()
	root.add_child(board)
	_check_contacts()
	_check_push()
	_check_blockers()
	_check_red_roof()
	_check_rain()
	_check_intercept({"id": 19, "island": 2, "map": ["#....#", "..1...", ".....#", "##=#B#", "....##", ".@..##"],
			"relief": ["000000", "000000", "000000", "000020", "000000", "000000"]},
			"UREUURUULDLDRER", "L", 22, 16, 10)
	_check_intercept(data.levels[54], "URRQULUURDRDQLL", "R", 24, 17, 10)
	var near: Dictionary = PuzzleEngine.replay(data.levels[3], "RQQ").state
	var landings := PuzzleEngine.projections(near)
	_check(PuzzleEngine.remaining(near) == 9 and near.worlds[0].c[22] == 0
			and landings.size() == 1 and landings[0].i == 31 and landings[0].j == 22
			and landings[0].span == 1 and not landings[0].live,
			"L4 near ledge must receive a single water shadow on bare stone")
	board.rebuild_for_level(near, 0)
	_check_landings(near, landings, "L4 near ledge")
	_check_surface_lights(near.worlds[0], landings, "L4 near ledge")
	var step := PuzzleEngine.replay(data.levels[3], "RQQRE")
	_check(PuzzleEngine.remaining(step.state) == 4, "L4 long shadow must reach the distant cluster")
	_check_window()
	_check_low_court(data.levels[17])
	_check_flat_ground()
	_check_meeting()
	_check_chasing_light()
	_check_turn(data.levels[4])
	_check_turn(data.levels[31], "DLQ")
	_check_step(data.levels[3])
	_check_reach_lesson(data.levels[3])
	_check_shadow_contact(data.levels[2], "URQ", 32, 34)
	_check_shadow_contact(data.levels[3], "RQQRE", 32, 34)
	# Preserve the isolated red contact from the earlier L70. The current
	# finale of this puzzle also lights the two bare ledges above it.
	_check_shadow_contact({"id": 69, "island": 7, "map": ["##1###", "#.@.1#", "...IB.", "..!##1", "#..II.", "##.1##"],
			"relief": ["000000", "000030", "010000", "000001", "000001", "000000"]},
			"DDLDRRRRUULRDDLLLUUE", 10, 8)
	_check_shadow_contact(data.levels[69], data.levels[69].solution, 23, 21, {6: 4, 14: 12})
	_check_tide_gate(data.levels[27])
	var relays := 0
	for level: Dictionary in data.levels:
		relays += _check_room(level)
		await process_frame
	_check(relays > 0, "No split portal path exercised")
	_check(off_board.x > 0 and off_board.y > 0, "Missing red or cyan edge coverage")
	_check(in_hole.x > 0 and in_hole.y > 0, "Missing red or cyan hole coverage")
	data.prefs.reduced = reduced
	board.queue_free()
	await process_frame
	print("Beam checks ", checks, ", poses ", poses, ", portal splits ", relays, ", off-board (red, cyan) ", off_board,
			", holes ", in_hole, ", failures ", failures)
	if not failures:
		print("BEAM CHECK PASSED")
	quit(1 if failures else 0)
