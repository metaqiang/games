extends SceneTree

## Run on the disposable project with --script res://tests/test_beams.gd.
var checks := 0
var failures := 0
var board: Node3D
var off_board := Vector2i.ZERO # x: red, y: cyan
var in_hole := Vector2i.ZERO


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


func _check_landings(room: Dictionary, paths: Array[Dictionary], tag: String) -> void:
	# Two colours can land on the same cell. Check both independently.
	var pending: Array[Vector3i] = []
	for path in paths:
		if path.via == null:
			_check(path.span > 0 and room.z[path.i] - room.z[path.j] == path.span, "%s wrong drop distance" % tag)
		pending.append(Vector3i(path.j, int(path.i == room.b), int(path.via != null)))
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
			_check(offset.slide(Vector3.UP).length() < 0.001
					and offset.y > 0.0 and offset.y < 0.04, "%s misplaced receiver %d" % [tag, cell])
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


# The exact L21 arrangement from the player: 39 (high), 48 (step),
# 57 (floor). Only 57 receives water, including during undo and redo.
func _check_tide_gate(level: Dictionary) -> void:
	var state: Dictionary = PuzzleEngine.replay(level, "UURDLL").state
	var room: Dictionary = state.worlds[0]
	_check(room.p == 28 and room.b == 39 and room.z[39] == 2 and room.z[48] == 1
			and room.z[57] == 0 and room.portals.has(40), "L21 Tide Gate fixture")
	var paths := PuzzleEngine.projections(state)
	_check(paths.size() == 1 and paths[0].i == 39 and paths[0].j == 57, "L21 logical water target")
	board.rebuild_for_level(state, level.island)
	_check_landings(room, paths, "L21")
	var sources := _sources(room, "L21")
	_check(sources.has(39), "L21 missing crystal mist")
	if sources.has(39):
		var mist: MeshInstance3D = sources[39]
		_check(_colour(mist).a < 0.13 and mist.basis.y.length() < 0.67
				and _tip(mist).y > 1.04, "L21 bright second shadow on the step")
	var before: Dictionary = PuzzleEngine.replay(level, "UUR").state
	var op := PuzzleEngine.command_for(before, "D")
	op.before = before
	var snapshots := []
	for tick in 21:
		var t := 1.0 - absf(tick - 10) / 10.0
		board.sync_state(op.state, op, t, false)
		var drawn := _receiver_snapshot()
		_check(drawn.size() <= 1, "L21 duplicate shadows during push")
		for item in drawn:
			_check(_cell_at(room, item[0]) == 57 and item[1], "L21 moving light stained wrong tile")
		if tick <= 10:
			snapshots.append(drawn)
		else:
			_check(drawn == snapshots[20 - tick], "L21 push did not rewind correctly")
	_check(snapshots[0].is_empty() and snapshots[10].size() == 1, "L21 receiver timing")


# The starting crystal casts two tiles onto the floor. One push to the
# right puts two steps in front. Only the nearer one can catch the shadow.
func _check_push(level: Dictionary) -> void:
	var initial: Dictionary = PuzzleEngine.replay(level, "QEEQU").state
	var op := PuzzleEngine.command_for(initial, "R")
	op.before = initial
	board.rebuild_for_level(initial, level.island)
	_check(initial.worlds[0].b == 31 and _receiver_snapshot().size() == 1, "L3 starting target")
	_check(op.state.worlds[0].b == 32 and op.state.worlds[0].z[50] == 1, "L3 raised target")
	var paths := PuzzleEngine.projections(op.state)
	_check(paths.size() == 1 and paths[0].j == 41 and paths[0].span == 1, "L3 must land one tile away on the box")
	# Put a flame on the displayed receiver. Only the projected ray can
	# reach it across the height difference, not horizontal contact.
	var lit := PuzzleEngine.copy_state(op.state)
	lit.worlds[0].c[41] = 1
	var pulse := PuzzleEngine.pulse(lit)
	_check(pulse.state.worlds[0].c[41] == -1 and pulse.count == 1, "L3 box-top shadow must extinguish a flame")
	var original := Vector3.ZERO
	for tick in 21:
		var t := 1.0 - absf(tick - 10) / 10.0
		board.sync_state(op.state, op, t, false)
		var marks := _receiver_snapshot()
		_check(marks.size() <= 1, "L3 duplicate receivers during push or undo")
		if not marks.is_empty():
			_check(_cell_at(op.state.worlds[0], marks[0][0]) == (49 if t < 0.5 else 41), "L3 wrong tile in transition")
		var water: MeshInstance3D
		for shaft: MeshInstance3D in board._beam_pool:
			if shaft.visible and _colour(shaft).b > _colour(shaft).r:
				_check(water == null, "Duplicate L3 water beam")
				water = shaft
		_check(water != null, "L3 beam vanished at tick %d" % tick)
		if water == null:
			continue
		var base: Vector3 = board._water_node.position
		var end := _tip(water)
		_check(_colour(water).a > 0.05 and water.basis.y.z > 0.0, "L3 beam faded or reversed")
		_check(is_equal_approx(end.x, base.x) and is_zero_approx(water.basis.y.x), "L3 beam detached")
		if tick == 0:
			original = end
		if tick == 10:
			_check(end.y >= 1.0 and end.z < base.z + 2.0, "L3 beam went through the raised tile")
			_check_landings(op.state.worlds[0], paths, "L3 box top")
		if tick == 0 or tick == 20:
			_check(_receiver_snapshot().size() == 1, "L3 receiver missing at departure")
			_check(end.is_equal_approx(original), "L3 beam did not rewind")
			_check_landings(initial.worlds[0], PuzzleEngine.projections(initial), "L3 rewind")
	board.sync_state(initial, {}, 1.0, false)
	_check(_receiver_snapshot().size() == 1, "Undo did not restore L3 floor light")
	_check_landings(initial.worlds[0], PuzzleEngine.projections(initial), "L3 undo")


func _check_high_wall(level: Dictionary) -> void:
	# Half turn, push sideways, stand behind the crystal. Screen keys
	# differ from stored commands after the turn.
	var state := PuzzleEngine.initial(level)
	for key in "EERDLUL":
		var op := PuzzleEngine.command_for(state, PuzzleEngine.screen_to_world_key(state, key))
		_check(not op.has("error"), "L5 blocked at %s" % key)
		if op.has("error"):
			return
		state = op.state
	var room: Dictionary = state.worlds[0]
	_check(state.view == 2 and room.p == 31 and room.b == 24 and room.z[17] == 2, "L5 high ledge fixture")
	var paths := PuzzleEngine.projections(state)
	_check(paths.size() == 1 and paths[0].i == 24 and paths[0].j == 10, "L5 logical projection")
	board.rotation.y = PI
	board.rebuild_for_level(state, level.island)
	var sources := _sources(room, "L5 high ledge")
	for i in range(2, 7):
		_check(room.c[i] > 0 and not sources.has(i), "L5 red spill over edge at %d" % i)
	_check(sources.has(24), "L5 water beam removed instead of clipped")
	if sources.has(24):
		var end := _tip(sources[24])
		_check(end.y > 2.0 and _colour(sources[24]).a < 0.13, "L5 water beam leaked through plateau")
	_check_landings(room, paths, "L5 high ledge")
	board.rotation.y = 0.0


func _check_turn(level: Dictionary) -> void:
	var initial := PuzzleEngine.initial(level)
	board.rebuild_for_level(initial, level.island)
	for key in ["E", "Q"]:
		var op := PuzzleEngine.command_for(initial, key)
		op.before = initial
		var snapshots := []
		for tick in 21:
			var t := 1.0 - absf(tick - 10) / 10.0
			board.rotation.y = op.spin * PI * 0.5 * smoothstep(0.0, 1.0, t)
			board.sync_state(op.get("arrived", op.state), op, t, false)
			if tick <= 10:
				snapshots.append(_receiver_snapshot())
			else:
				_check(_receiver_snapshot() == snapshots[20 - tick], "L5 receiver lighting failed to rewind")
			for shaft: MeshInstance3D in board._beam_pool:
				if not shaft.visible:
					continue
				var ray := shaft.global_basis.y.slide(Vector3.UP).normalized()
				_check(ray.dot(Vector3.BACK) > 0.9999, "Bearing changed mid-turn")
		var data := root.get_node("GameData")
		data.prefs.reduced = true
		board.rotation.y = op.spin * PI * 0.5
		var arrived: Dictionary = op.get("arrived", op.state)
		board.sync_state(arrived, op, 0.1, false)
		_check(_receiver_snapshot().size() == PuzzleEngine.projections(arrived).size(), "Reduced motion receiver lag")
		_check(_receiver_snapshot() == snapshots[10], "Reduced motion receiver mismatch")
		for shaft: MeshInstance3D in board._beam_pool:
			if shaft.visible:
				var ray := shaft.global_basis.y.slide(Vector3.UP).normalized()
				_check(ray.dot(Vector3.BACK) > 0.9999, "Reduced motion bearing lag")
		data.prefs.reduced = false
		var top := board.to_global(board.cell_to_local(initial.worlds[0], initial.worlds[0].b) + Vector3.UP * 0.97)
		_check(board.pick_piece_top(top + Vector3.UP, Vector3.DOWN, -999) == initial.worlds[0].b, "Rotated box picking")
		board.rotation.y = 0.0


func _check_room(level: Dictionary) -> int:
	var initial := PuzzleEngine.initial(level)
	board.rebuild_for_level(initial, level.island)
	var room: Dictionary = initial.worlds[0]
	var relays := 0
	for turn in 4:
		initial.view = turn
		board.rotation.y = turn * PI * 0.5
		board.sync_state(initial, {}, 1.0, false)
		var paths := PuzzleEngine.projections(initial, 0)
		var tag := "L%d view %d" % [level.id + 1, turn]
		var sources := _sources(room, tag)
		for cell: int in room.c.size():
			var water: bool = cell == room.b
			if not water and room.c[cell] <= 0:
				continue
			# Check the intended endpoint before physical clipping. At
			# ground level the short spill tests the adjacent tile.
			var target := cell
			for step in maxi(1, room.z[cell]):
				target = PuzzleEngine.neighbor(room, target, (turn + 2) % 4)
			if target < 0:
				off_board[int(water)] += 1
			elif room.c[target] == -2:
				in_hole[int(water)] += 1
			else:
				_check(sources.has(cell), "%s missing shaft %d" % [tag, cell])
				if sources.has(cell):
					var tint := _colour(sources[cell])
					_check((tint.b > tint.r) == water, "%s wrong colour %d" % [tag, cell])
					if room.z[target] > 0 and room.z[cell] >= room.z[target]:
						_check(tint.a < 0.13 and sources[cell].basis.y.length() < 0.67,
								"%s false lighting at %d" % [tag, target])
					sources.erase(cell)
		for path in paths:
			if path.via != null:
				relays += 1
				var outlet: int = path.via.exit
				_check(sources.has(outlet), "%s missing portal outlet %d" % [tag, outlet])
				if sources.has(outlet):
					var tint := _colour(sources[outlet])
					_check((tint.b > tint.r) == (path.i == room.b), "%s relay colour" % tag)
					_check(_cell_at(room, _tip(sources[outlet])) == path.j, "%s relay destination" % tag)
					sources.erase(outlet)
		_check(sources.is_empty(), "%s stray shafts from %s" % [tag, sources.keys()])
		_check_landings(room, paths, tag)
		if room.b >= 0:
			var top := board.to_global(board.cell_to_local(room, room.b) + Vector3.UP * 0.97)
			_check(board.pick_piece_top(top + Vector3.UP, Vector3.DOWN, -999) == room.b, "Water pick L%d" % (level.id + 1))
	board.rotation.y = 0.0
	return relays


func _run() -> void:
	await process_frame
	var data := root.get_node("GameData")
	var reduced := bool(data.prefs.reduced)
	data.prefs.reduced = false
	board = load("res://scripts/world/board_renderer_3d.gd").new()
	root.add_child(board)
	_check_push(data.levels[2])
	_check_high_wall(data.levels[4])
	_check_turn(data.levels[4])
	_check_tide_gate(data.levels[20])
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
	print("Beam checks ", checks, ", portal splits ", relays, ", off-board (red, cyan) ", off_board,
			", holes ", in_hole, ", failures ", failures)
	if not failures:
		print("BEAM CHECK PASSED")
	quit(1 if failures else 0)
