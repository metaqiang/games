extends Node

## Exercise the real controller, including phase changes, undo and scene resets.
## Every accepted movement or quarter-turn costs a step and has its own undo.
var game: Node
var steps := 0
var undos := 0
var failures := 0
var types := {}
var saw_fall := false
var mirror_contacts := 0
var echo_samples := {"move": 0, "stop": 0, "inlet": 0, "outlet": 0, "restored": 0}
var rewound_turns := 0
var flow_samples := {
	"link": 0, "pulse": 0, "ordinary": 0, "minimap": 0,
	"meet": 0, "portal": 0, "reverse_portal": 0, "chain": 0
}


func flow_count(minimap: bool = false) -> int:
	var board: BoardRenderer3D = game.board_outer if game.board_outer.visible else game.board_inner
	if minimap:
		board = game.hud.pip_board
	var flow: MultiMeshInstance3D = board._shadow_flow
	if not is_instance_valid(flow) or not flow.visible or flow.multimesh == null:
		return 0
	return flow.multimesh.visible_instance_count


# Sample the tick closest to the moving front, before pulse changes the fire tile.
# Contacts outside the current courtyard must not leak onto its board.
func sample_flow() -> void:
	var phase: Dictionary = game._cur_phase
	var kind := String(phase.get("type", ""))
	var count := flow_count()
	if kind not in ["link", "pulse"] or GameData.prefs["reduced"]:
		check(count == 0, "stale water L%d %s" % [game.level_idx + 1, kind])
		return
	var wave: Dictionary = {}
	for candidate in phase["op"]["frame"]["waves"]:
		if candidate["shadow"]:
			wave = candidate
			break
	if wave.is_empty() or wave["layer"] != game._active_layer_visual:
		check(count == 0, "unrelated water L%d %s" % [game.level_idx + 1, kind])
		if not wave.is_empty() and kind == "pulse" and game._phase_elapsed == 0.0:
			check(game.hud.pip_frame.visible and flow_count(true) > 0, "no outer-island splash on minimap L%d" % (game.level_idx + 1))
		if kind == "pulse" and game._phase_elapsed == 0.0:
			flow_samples["ordinary" if wave.is_empty() else "minimap"] += 1
		return
	var target := 0.30 if kind == "link" else 0.25
	if absf(game._phase_elapsed - target * float(phase["dur"])) > 0.5 / 30.0:
		return
	check(count > 0, "missing water L%d %s %s" % [game.level_idx + 1, kind, wave])
	flow_samples[kind] += 1
	if kind == "link":
		var room: Dictionary = phase["state"]["worlds"][wave["layer"]]
		var src := int(wave["from"])
		var dst := int(wave["to"])
		var legs := ShadowFlow.legs(wave)
		if src != room["b"]:
			flow_samples["chain"] += 1
		if wave["via"] != null:
			var via: Dictionary = wave["via"]
			var forward: bool = via["source"] == src
			flow_samples["portal" if forward else "reverse_portal"] += 1
			var first := int(via["entrance"] if forward else via["exit"])
			var last := int(via["exit"] if forward else via["entrance"])
			check(legs == [Vector2i(src, first), Vector2i(last, dst)], "water spanned portal L%d" % (game.level_idx + 1))
		elif wave["meet"] != null:
			flow_samples["meet"] += 1
			var meet := int(wave["meet"])
			check(legs == [Vector2i(src, meet), Vector2i(meet, dst)], "water missed meeting cell L%d" % (game.level_idx + 1))
		else:
			check(legs == [Vector2i(src, dst)], "wrong water direction L%d" % (game.level_idx + 1))


# Chasing Light, after reaching the two-tier ledge in the screenshot.
# Clicking either the upper fire or the receiving crystal must give the same push.
func check_ledge_landing() -> void:
	for target in [18, 19]:
		game.start_level(6)
		for key in "ULL":
			game.execute_world_key(key)
			settle()
		var prior: Dictionary = game.state.duplicate(true)
		var board: BoardRenderer3D = game.board_outer
		var water := board._water_node.position
		var room: Dictionary = prior.worlds[0]
		check(room.p == 20 and room.c[19] > 0 and room.b == 18, "L7 ledge fixture")
		var aim := board.to_global(board.cell_to_local(room, target) + Vector3.UP * 0.96)
		var mouse: Vector2 = game.camera_rig.camera.unproject_position(aim)
		mouse *= get_viewport().get_visible_rect().size / Vector2(game.pixel_viewport.size)
		check(game._ray_pick_cell(mouse) == target, "L7 piece hit test")
		game._click_board_at(mouse)
		check(game._busy, "L7 mouse drop")
		if not game._busy:
			continue
		game._process(0.09)
		var top: Node3D = board._fire_nodes[18].node
		check(top.position.y > water.y + 0.93 and top.position.x > water.x, "fire should be moving above water")
		for tick in 60:
			if not game._busy:
				break
			check(board._water_node.position.is_equal_approx(water), "L7 receiving crystal moved")
			game._process(1.0 / 60.0)
		check(game.state.worlds[0].c[18] == -1 and game.state.steps == prior.steps + 1, "L7 did not quench")
		game.undo_move()
		settle()
		check(game.state == prior and board._water_node.position.is_equal_approx(water), "L7 undo drop")
	print("L7 fire drop: both mouse targets, contact, fixed receiver and undo verified")


# Check the visible arrow against the recorded world-space intent after a
# forward move or undo. A stop still has a direction and a distinct expression.
func check_echo_pose(restoring := false) -> void:
	var board: BoardRenderer3D = game.board_outer
	var drop := board._echo_drop
	var m: Dictionary = game.state.worlds[0]
	var cell := int(m.echo)
	if cell < 0:
		check(drop == null, "echo leaked into another level")
		return
	check(drop != null and drop.is_visible_in_tree() and drop._drop.visible, "missing echo")
	if drop == null:
		return
	var d := int(m.pending)
	var floor_pos := board.cell_to_local(m, cell)
	check((drop.position - floor_pos).slide(Vector3.UP).length() < 0.001, "echo off tile")
	check(drop.scale.is_equal_approx(Vector3.ONE), "echo did not recover after warp")
	check(drop._sign.visible == (d >= 0), "wrong echo intent visibility")
	check(drop._drop.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "ghost casts a shadow")
	if d >= 0:
		var intended := Vector3(PuzzleEngine.DX[d], 0, PuzzleEngine.DY[d])
		var stopped := PuzzleEngine.echo_step(m) == cell
		check(drop._sign.basis.y.is_equal_approx(intended), "echo arrow rotated with camera")
		check(drop._sign.frame == int(stopped) and (drop._drop.frame == 2) == stopped, "wrong echo stop mark")
		if restoring:
			echo_samples.restored += 1


func sample_echo() -> void:
	var phase: Dictionary = game._cur_phase
	var trace: Dictionary = phase.get("op", {}).get("echo", {})
	if trace.is_empty() or GameData.prefs["reduced"] or phase.get("reverse", false):
		return
	var board: BoardRenderer3D = game.board_outer
	var drop := board._echo_drop
	if not is_instance_valid(drop):
		check(false, "no echo during move")
		return
	var m: Dictionary = phase.state.worlds[0]
	var origin := board.cell_to_local(m, trace.from).slide(Vector3.UP)
	var inlet := board.cell_to_local(m, trace.via).slide(Vector3.UP)
	var pos := drop.position.slide(Vector3.UP)
	var t: float = game._phase_elapsed / phase.dur
	if trace.via != trace.to:
		# The drop sinks at one ring, then grows in place at the other.
		var outlet := board.cell_to_local(m, trace.to).slide(Vector3.UP)
		check(pos.distance_to(Geometry3D.get_closest_point_to_segment(pos, origin, inlet)) < 0.001 or pos.is_equal_approx(outlet), "echo crossed the portal gap")
		if t > 0.36 and t < 0.58:
			echo_samples.inlet += 1
			check(pos.distance_to(inlet) < 0.5 and drop.scale.x < 1.0, "echo inlet")
		if t > 0.62 and t < 0.90:
			echo_samples.outlet += 1
			check(pos.is_equal_approx(outlet) and drop.scale.x < 1.0, "echo outlet")
	elif t > 0.25 and t < 0.75:
		if trace.from != trace.to:
			echo_samples.move += 1
			check(pos.distance_to(origin) > 0.01 and pos.distance_to(inlet) > 0.01, "echo jumped without a tween")
		elif trace.d >= 0:
			echo_samples.stop += 1
			check(pos.distance_to(origin) < 0.15, "echo crossed a wall")
		else:
			check(pos.is_equal_approx(origin), "echo advanced on the first move")


func check_turns_and_echo() -> void:
	# A quarter-turn costs a step but has no direction to feed the echo.
	# The queued movement stays in world space through both turn and undo.
	game.start_level(26)
	var prior: Array[Dictionary] = []
	for key in "QUERQ":
		prior.append(game.state.duplicate(true))
		game.execute_world_key(key)
		settle()
		check_echo_pose()
		var before: Dictionary = prior.back().worlds[0]
		var now: Dictionary = game.state.worlds[0]
		if key in ["Q", "E"]:
			check(before.echo == now.echo and before.pending == now.pending, "turn consumed echo intent")
		check(game.state.steps == prior.size() and game.hud.btn_undo.visible, "L27 turn not counted")
	check(game.state.steps == 5 and game.state.worlds[0].echo == 32, "L27 one-beat delay")
	while not prior.is_empty():
		game.undo_move()
		settle()
		check_echo_pose(true)
		check(game.state == prior.pop_back(), "L27 undo lost queued intent or orientation")
	check(game.history.is_empty() and not game.hud.btn_undo.visible, "L27 undo past first turn")


# Both rotations light different arms of L3. Inspect the actual material and
# scale at the start, midpoint and end of Z, including untouched neighbours.
func check_fire_regrowth() -> void:
	for turn in ["Q", "E"]:
		game.start_level(2)
		var opening: Dictionary = game.state.duplicate(true)
		game.execute_world_key(turn)
		settle()
		var rotated: Dictionary = game.state.duplicate(true)
		var board: BoardRenderer3D = game.board_outer
		var changed: Array[int] = []
		var untouched: Array[int] = []
		for cell in opening.worlds[0].c.size():
			if opening.worlds[0].c[cell] > 0:
				if rotated.worlds[0].c[cell] <= 0:
					changed.append(cell)
				else:
					untouched.append(cell)
		check(not changed.is_empty() and not untouched.is_empty(), "L3 orbit must quench one arm")
		game.undo_move()
		var reverse: Dictionary = game._cur_phase
		check(reverse.get("reverse", false) and reverse.get("type", "") == "orbit", "L3 missing reverse orbit")
		var half := float(reverse.get("dur", CameraRig.ROTATE_SECONDS)) * 0.5
		for part in 3:
			if part == 1:
				game._process(half)
				game.camera_rig._process(half)
				var angle: float = game.camera_rig.current_turn
				check(angle * (-1 if turn == "Q" else 1) > 0.0 and absf(angle) < 1.0, "orbit rewind took long path")
			elif part == 2:
				settle()
			for cell in changed:
				var flame: Dictionary = board._fire_nodes[cell]
				var growth := float(flame.node.scale.x)
				var quench := float(flame.mat.get_shader_parameter("quench_t"))
				check(flame.node.visible and absf(growth + quench - 1.0) < 0.01, "regrowth material mismatch")
				if part == 0:
					check(growth < 0.01, "fire reappeared instantly on undo")
				elif part == 1:
					check(growth > 0.1 and growth < 0.9, "missing mid-orbit regrowth")
				else:
					check(is_equal_approx(growth, 1.0), "fire did not fully regrow")
			for cell in untouched:
				var other: Dictionary = board._fire_nodes[cell]
				check(other.node.visible and is_equal_approx(other.node.scale.x, 1.0), "unrelated fire regrew")
		check(game.state == opening and is_zero_approx(game.camera_rig.current_turn), "L3 undo did not restore light and fire")
	print("L3 Q and E reverse orbit: camera, material and fire scale verified")


func check_flow_interruptions() -> void:
	# L3's first quarter turn sends water downhill without winning the puzzle.
	var reduced := bool(GameData.prefs["reduced"])
	for action in ["undo", "reset", "Q", "reduced"]:
		GameData.prefs["reduced"] = action == "reduced"
		game.start_level(2)
		var before: Dictionary = game.state.duplicate(true)
		game.execute_world_key("Q")
		for tick in 40:
			if game._cur_phase.get("type") == "link":
				break
			game._process(1.0 / 30.0)
		check(game._cur_phase.get("type") == "link", "L3 missing shadow link")
		game._process(0.3 * float(game._cur_phase.get("dur", 0.0)))
		if action == "reduced":
			check(flow_count() == 0, "moving water in reduced motion")
		else:
			check(flow_count() > 0, "no water to interrupt")
			game._handle_action(action)
			check(flow_count() == 0, "water lingered after " + action)
		settle()
		if action == "undo":
			check(game.state == before and not game.hud.btn_undo.visible and game.history.is_empty(), "L3 interrupted turn did not rewind")
			check(is_zero_approx(game.continuous_turn), "L3 interrupted turn left lens rotated")
		check(flow_count() == 0, "water lingered after settling " + action)
	GameData.prefs["reduced"] = reduced


func check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		if failures < 6:
			printerr("Motion failure ", msg)


func settle() -> void:
	for tick in 200:
		if not game._busy:
			return
		game._process(1.0 / 30.0)
		game.camera_rig._process(1.0 / 30.0)
		sample_flow()
		sample_echo()
		if game._cur_phase.get("type") == "blast" and game.level_idx == 40 and not game._cur_phase.get("reverse", false):
			var crystal_y: float = game.board_outer._water_node.position.y
			var floor_y: float = game.board_outer._tile_nodes[22].pos.y
			if crystal_y > 0.1 and crystal_y < 0.99 and crystal_y > floor_y + 0.05:
				saw_fall = true
		if game.level_idx == 25 and game._cur_phase.get("type") == "link":
			var board: BoardRenderer3D = game.board_outer
			for beam in board._beam_pool:
				if beam.visible:
					mirror_contacts += 1
					check(beam.basis.y.length() < 1.4 and beam.basis.x.length() >= 0.8, "mirror tether during quench")
		if not game._cur_phase.is_empty():
			types[game._cur_phase["type"]] = true
		check(game.camera_rig.camera.size > 0.0 and game.camera_rig.camera.global_transform.is_finite(), "camera")
	check(false, "never settled")


func check_clear_trip(level: int) -> void:
	var map: LevelPickerUI = game.picker
	var next := mini(level + 1, GameData.levels.size() - 1)
	var seen_start := false
	var seen_mid := false
	for frame in 110:
		game._process(1.0 / 30.0)
		if map.visible:
			if not seen_start:
				seen_start = true
				check(map.selected_level == level and map.is_travelling(), "wrong departure L%d" % (level + 1))
				map.change_island(1)
				map.confirm_selected()
				check(map.selected_level == level and game.level_idx == level, "premature input L%d" % (level + 1))
			map._process(1.0 / 30.0)
			seen_mid = seen_mid or (map.is_travelling() and map.selected_level == next)
	check(seen_start and seen_mid and not map.is_travelling(), "incomplete walk L%d" % (level + 1))
	check(map.visible and map.selected_level == next and map.island_id == GameData.island_for(next), "map destination L%d" % (level + 1))
	check(not game.hud.visible and not game.transition.visible and game.is_win and not game.modals.visible, "unclean arrival")
	check(game.level_idx == level and not game.history.is_empty(), "automatically started next puzzle")


func check_threshold_undo() -> void:
	var rig: CameraRig = game.camera_rig
	for key in ["U", "D"]:
		for part in [0.15, 0.43, 0.8]:
			game.start_level(15)
			if key == "D":
				game.execute_world_key("U")
				settle()
			var layer := int(game.state.layer)
			game.execute_world_key(key)
			game._process(float(game._cur_phase.dur) * part)
			var span := rig.camera.size
			var pose := rig.camera.global_transform
			var inset: Control = game.hud.pip_frame
			var size := inset.scale.x if inset.visible else 0.0
			game.undo_move()
			check(game._busy and game._cur_phase.get("reverse", false), "interrupted crossing snapped")
			check(is_equal_approx(span, rig.camera.size) and pose.is_equal_approx(rig.camera.global_transform), "camera skipped on Z")
			check(is_equal_approx(size, inset.scale.x if inset.visible else 0.0), "mini-map flicker on Z")
			settle()
			check(game.state.layer == layer and game.state.steps == layer, "wrong layer after partial reversal")
			check(game.board_inner.visible == (layer == 1) and inset.visible == (layer == 1), "incorrect visibility on Z")
	game.start_level(15)
	game.execute_world_key("U")
	settle()
	game.execute_world_key("D")
	settle()
	game.undo_move()
	game._process(0.11)
	game.undo_move()
	settle()
	check(game.state.steps == 0 and game.state.layer == 0 and game.history.is_empty(), "double Z at doorway")
	print("L16 interrupted entry, exit and double undo verified")


func check_wall_push() -> void:
	# L17: push the actual strip of gold to the left of the teal opening.
	# Replay once per camera heading and test both the rim and the arrow.
	for turn in 4:
		game.start_level(16)
		for key in "DL" + "E".repeat(turn):
			game.execute_world_key(key)
			settle()
		var prior: Dictionary = game.state.duplicate(true)
		var room: BoardRenderer3D = game.board_inner
		var pip: BoardRenderer3D = game.hud.pip_board
		var arrow: Node3D = room._drive_arrows[0]
		check(arrow.visible and is_equal_approx(arrow.position.x, -1.0), "L17 missing off-centre push marker")
		var start := pip._gold_node.position
		var end := pip.cell_to_local(prior.worlds[0], 15)
		for aim: Vector3 in [Vector3(-1, 0.417, -2.67), arrow.position]:
			var mouse: Vector2 = game.camera_rig.camera.unproject_position(room.to_global(aim))
			mouse *= get_viewport().get_visible_rect().size / Vector2(game.pixel_viewport.size)
			check(game._ray_pick_cell(mouse) == BoardRenderer3D.wall_hit(1, 0), "L17 wrong wall at turn %d" % turn)
			game._click_board_at(mouse)
			if not game._busy:
				check(false, "L17 no mouse push")
				continue
			game._process(0.12)
			var midpoint := pip._gold_node.position
			check(midpoint.z < start.z and midpoint.z > end.z, "L17 minimap snapped")
			settle()
			check(game.state.worlds[0].gold == 15 and game.state.worlds[1].p == 1 and game.state.layer == 1, "L17 drove through door")
			check(pip._gold_node.position.is_equal_approx(end), "L17 stale minimap")
			game.undo_move()
			settle()
			check(game.state == prior and pip._gold_node.position.is_equal_approx(start), "L17 drive undo")
	# L20: reach the real upper ledge, then click the gold frame below it.
	game.start_level(19)
	for key in "URULULLDDDUUURD":
		game.execute_world_key(key)
		settle()
	var before: Dictionary = game.state.duplicate(true)
	var board: BoardRenderer3D = game.board_outer
	var hit: Vector2 = game.camera_rig.camera.unproject_position(board._gold_node.global_position + Vector3.UP * 0.27)
	hit *= get_viewport().get_visible_rect().size / Vector2(game.pixel_viewport.size)
	check(before.worlds[0].p == 9 and before.worlds[0].gold == 8 and game._ray_pick_cell(hit) == 8, "L20 high ledge fixture")
	game._click_board_at(hit)
	check(not game._busy and game.state == before and not game.hud.pip_frame.visible, "L20 entered a lower courtyard")
	print("L17 rail, arrow and minimap checked at four headings. L20 high ledge blocked.")


func check_live_cascade() -> void:
	var overlap := 0
	var turns := 0
	var trails := 0
	for i in GameData.levels.size():
		game.start_level(i)
		var expected: Dictionary = game.state
		for key in String(GameData.get_level(i)["solution"]):
			var prev: Dictionary = expected
			var screen: String = key if key in ["Q", "E"] else PuzzleEngine.as_screen(prev, PuzzleEngine.DIRS.find(key))
			expected = PuzzleEngine.command_for(prev, key)["state"]
			var during: bool = game._busy
			game._handle_action(screen)
			if during:
				overlap += 1
				check(game.state == prev and game._input_queue.is_empty(), "cascade input delayed L%d" % (i+1))
				if key in ["Q", "E"]:
					turns += 1
					check(game._cur_phase.get("type") == "orbit", "turn delayed")
				var board: BoardRenderer3D = game._active_board()
				if not board._quench_tails.is_empty():
					trails += 1
					board._process(0.2)
					check(board._quench_tails.is_empty(), "stale quench")
			for tick in 200:
				if not game._busy or game._cur_phase.get("type") in ["pulse", "link"]:
					break
				game._process(1.0 / 30.0)
				game.camera_rig._process(1.0 / 30.0)
		settle()
		check(game.is_win and game.state == expected, "rapid replay L%d" % (i+1))
		await get_tree().process_frame
	check(overlap > 0 and turns > 0 and trails > 0, "cascade coverage")
	print("Live input during cascades: ", overlap, " (turns ", turns, ", cooling ", trails, ")")


func _ready() -> void:
	if DisplayServer.get_name() != "headless" or not OS.get_user_data_dir().get_file().begins_with("qa-"):
		printerr("Use tools/studio/native_check.py with an isolated save.")
		get_tree().quit(1)
		return
	var prefs := GameData.prefs.duplicate(true)
	GameData.prefs["record"] = {}
	GameData.prefs["level"] = 0
	get_window().size = Vector2i(1280, 720)
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	game.set_process(false)
	for i in GameData.levels.size():
		var level := GameData.get_level(i)
		game.start_level(i)
		if i == 2:
			var board: BoardRenderer3D = game.board_outer
			var beam := board._beam_pool[0]
			var land := board.cell_to_local(game.state.worlds[0], 49)
			check(beam.visible and beam.basis.x.length() > 1.0, "missing diffuse shaft")
			check((beam.position + 0.5 * beam.basis.y).distance_to(land + Vector3.UP * 0.035) < 0.005, "L3 projection is off target")
		if i == 25:
			var board: BoardRenderer3D = game.board_outer
			for beam in [board._mirror_beam_a, board._mirror_beam_b]:
				check(beam.visible and beam.basis.y.length() < 1.1 and beam.basis.x.length() >= 1.0, "mirror tether")
			check(board._mirror_ghost.visible and board._mirror_ghost.get_child(0).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "ghost casts a shadow")
		check_echo_pose()
		var snapshots: Array[Dictionary] = []
		for key in String(level["solution"]):
			snapshots.append(game.state.duplicate(true))
			game.execute_world_key(key)
			check(game._busy, "L%d input %s was dropped" % [i + 1, key])
			settle()
			check_echo_pose()
			check(game.history.size() == snapshots.size() and game.state.steps == snapshots.size(), "turn/move accounting")
			if i == 40 and snapshots.back().worlds[0].bomb >= 0 and game.state.worlds[0].bomb < 0:
				check(saw_fall, "L41 missed gravity animation")
				check(is_zero_approx(game.board_outer._tile_nodes[22].pos.y) and is_zero_approx(game.board_outer._water_node.position.y), "L41 landing")
			steps += 1
			check(game._active_layer_visual == game.state["layer"], "wrong layer")
			check(game.camera_rig.dive_amount == 0.0, "dive did not finish")
		check(game.is_win and game.transition.phase == StageTransition.Phase.CLEAR and not game.modals.visible, "victory %d" % i)
		if i == 2:
			check(game.state.steps == level.solution.length() and GameData.is_cleared(i), "L3 combined victory")
		check_clear_trip(i)
		while not snapshots.is_empty():
			var expected: Dictionary = snapshots.pop_back()
			var turn: bool = game.state.view != expected.view
			if turn:
				rewound_turns += 1
			if game.picker.visible:
				game._handle_key_press(KEY_Z)
				check(not game.picker.visible and game.hud.visible and not game.is_win, "map undo")
			else:
				game.undo_move()
			settle()
			check_echo_pose(true)
			if turn:
				# An orbit can finish on the camera clock after the piece animation.
				game.camera_rig._process(CameraRig.ROTATE_SECONDS + 0.01)
				check(posmod(roundi(game.camera_rig.current_turn), 4) == expected.view, "undo lens L%d" % (i + 1))
			if i == 40 and snapshots.is_empty():
				check(is_equal_approx(game.board_outer._tile_nodes[22].pos.y, 1.0) and is_equal_approx(game.board_outer._water_node.position.y, 1.0), "L41 undo height")
			undos += 1
			check(game.state == expected, "L%d undo %d" % [i + 1, undos])
			check(game.history.size() == snapshots.size() and game.state.steps == snapshots.size(), "undo one command")
			check(game._active_layer_visual == expected["layer"], "undo layer")
			check(posmod(roundi(game.continuous_turn), 4) == int(expected["view"]), "undo rotation")
		check(not game.is_win and not game.modals.is_open(), "undo victory")
		await get_tree().process_frame
	check(rewound_turns > 0 and steps == undos, "every step should rewind, including turns")
	check_turns_and_echo()
	for name_tag in echo_samples:
		check(echo_samples[name_tag] > 0, "missing echo " + name_tag)
	print("Echo samples ", echo_samples, ", rewound turns ", rewound_turns)
	check(mirror_contacts > 0, "L26 never lit the reflection")
	print("Mirror contact samples ", mirror_contacts)
	for route in flow_samples:
		check(flow_samples[route] > 0, "missing shadow flow coverage " + route)
	print("Shadow water samples ", flow_samples)
	check_fire_regrowth()
	check_flow_interruptions()
	check_ledge_landing()
	check_threshold_undo()
	check_wall_push()
	await check_live_cascade()
	# Menus recede smoothly, and reduced motion skips the camera effect.
	game.start_level(0)
	for reduced in [false, true]:
		GameData.prefs["reduced"] = reduced
		game._handle_action("menu")
		game._process(0.25)
		game.camera_rig._process(0.25)
		check(game.modals.is_open() and (game.camera_rig._recede > 0) != reduced, "pause")
		game._handle_action("menu")
		game._handle_action("levels")
		check(game.picker.visible, "level picker")
		game.picker.closed.emit()
		game._handle_action("R")
		game._process(0.035)
		game.undo_move()
		settle()
		check(game.history.is_empty() and game.state["steps"] == 0, "mid-action undo")
	GameData.prefs = prefs
	GameData.save_progress()
	print("Clear → walk on map → undo: ", GameData.levels.size(), " levels")
	print("Motion: ", steps, " commands, ", undos, " undos. Phases ", types.keys())
	print("MOTION CHECK PASSED" if not failures else "MOTION FAILURES %d" % failures)
	get_tree().quit(0 if not failures else 1)
