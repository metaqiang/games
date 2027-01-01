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
		if candidate["shadow"] or ShadowFlow.is_neighbor(candidate, phase.state.worlds[candidate.layer]):
			wave = candidate
			break
	if wave.is_empty() or wave["layer"] != game._active_layer_visual:
		check(count == 0, "unrelated water L%d %s" % [game.level_idx + 1, kind])
		if not wave.is_empty() and int(wave.layer) == 0 and kind == "pulse" and game._phase_elapsed == 0.0:
			check(game.hud.pip_frame.visible and flow_count(true) > 0, "no outer-island splash on minimap L%d" % (game.level_idx + 1))
		if kind == "pulse" and game._phase_elapsed == 0.0:
			flow_samples["ordinary" if wave.is_empty() else "minimap"] += 1
		return
	var target := 0.30 if kind == "link" else 0.25
	if absf(game._phase_elapsed - target * float(phase["dur"])) > 0.5 / 30.0:
		return
	check(count > 0, "missing water L%d %s %s" % [game.level_idx + 1, kind, wave])
	flow_samples[kind] += 1
	if not wave.shadow and kind == "pulse":
		var active_board = game.board_outer if wave.layer == 0 else game.board_inner
		check(active_board._shadow_flow.steam.multimesh.visible_instance_count > 0, "Adjacent flame must steam")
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
			check(meet in [src, dst] and legs == [Vector2i(src, dst)], "water missed meeting cell L%d" % (game.level_idx + 1))
			check_meeting_pose(wave)
		else:
			check(legs == [Vector2i(src, dst)], "wrong water direction L%d" % (game.level_idx + 1))


# Chasing Light, after reaching the two-tier ledge in the screenshot.
# Clicking either the upper fire or the receiving crystal must give the same push.
func check_ledge_landing() -> void:
	for target in [18, 19]:
		game.start_level(7)
		for key in "ULL":
			game.execute_world_key(key)
			settle()
		var prior: Dictionary = game.state.duplicate(true)
		var board: BoardRenderer3D = game.board_outer
		var water := board._water_node.position
		var room: Dictionary = prior.worlds[0]
		check(room.p == 20 and room.c[19] > 0 and room.b == 18, "L8 ledge fixture")
		var aim := board.to_global(board.cell_to_local(room, target) + Vector3.UP * 0.96)
		var mouse: Vector2 = game.camera_rig.camera.unproject_position(aim)
		mouse *= get_viewport().get_visible_rect().size / Vector2(game.pixel_viewport.size)
		check(game._ray_pick_cell(mouse) == target, "L8 piece hit test")
		if target == 19:
			finger(0, mouse, true)
			finger(0, mouse, false)
		else:
			game._click_board_at(mouse)
		check(game._busy, "L8 click/tap drop")
		if not game._busy:
			continue
		game._process(0.09)
		var top: Node3D = board._fire_nodes[18].node
		check(top.position.y > water.y + 0.93 and top.position.x > water.x, "fire should be moving above water")
		for tick in 60:
			if not game._busy:
				break
			check(board._water_node.position.is_equal_approx(water), "L8 receiving crystal moved")
			game._process(1.0 / 60.0)
		check(game.state.worlds[0].c[18] == -1 and game.state.steps == prior.steps + 1, "L8 did not quench")
		game.undo_move()
		settle()
		check(game.state == prior and board._water_node.position.is_equal_approx(water), "L8 undo drop")
	print("L8 fire drop: both mouse targets, contact, fixed receiver and undo verified")


# Check the visible arrow against the recorded world-space intent after a
# forward move or undo. A stop still has a direction and a distinct expression.
func check_shadow_pose() -> void:
	var room: Dictionary = game.state.worlds[0]
	var board: BoardRenderer3D = game.board_outer
	if not board.visible:
		board = game.hud.pip_board
	for gap: int in room.gaps:
		var tile: Dictionary = board._tile_nodes[gap]
		check(not tile.platform.visible and not tile.column.visible, "bridge has permanent floor")
		check(tile.deck.visible == (room.bridge == gap), "bridge disagrees with landing")
	var targets: Array[Vector3] = []
	for cell: int in room.trace:
		var lift := 1.004 if room.c[cell] > 0 or cell == room.b else (0.096 if cell in room.portals else 0.042)
		var target := board.cell_to_local(room, cell) + Vector3.UP * lift
		check(target not in targets, "duplicate afterimage")
		targets.append(target)
	for mark in board._trace_markers:
		if mark.visible:
			check(mark.position in targets, "stale or misplaced afterimage")
			targets.erase(mark.position)
	check(targets.is_empty(), "missing afterimage")
	if game.state.worlds.size() == 2:
		# Any courtyard can receive outside light. The same square must light
		# on the miniature and inside, regardless of the side of its doors.
		var active: BoardRenderer3D = game.board_inner if game._active_layer_visual == 1 else board.nested_board
		var interior: Dictionary = game.state.worlds[1]
		var center: int = (int(interior.h) >> 1) * int(interior.w) + (int(interior.w) >> 1)
		var lit: Array[int] = []
		for ray: Dictionary in PuzzleEngine.window_rays(game.state):
			check(ray.layer == 1 and ray.dst == center, "court light missed center")
			var index := int(ray.blue)
			lit.append(index)
			var lift := 1.004 if interior.c[center] > 0 or center == interior.b else 0.052
			var dest := active.cell_to_local(interior, center) + Vector3.UP * lift
			check(active._sill_marks[index].position.is_equal_approx(dest), "court mark missed its surface")
		for i in active._sill_marks.size():
			check(active._sill_marks[i].visible == lit.has(i), "stale court light")


func check_echo_pose(restoring := false) -> void:
	check_shadow_pose()
	var board: BoardRenderer3D = game.board_outer if game.board_outer.visible else game.hud.pip_board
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
	check(drop._drop.mesh.get_aabb().size.z > 0.4, "echo has no volume")
	check(drop._drop.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "echo projected a puzzle shadow")
	var grounded := absf(drop.position.y - floor_pos.y) < 0.23
	check(drop._shadow.visible == grounded, "missing or floating echo contact shadow")
	if grounded:
		check(is_equal_approx(drop.position.y + drop._shadow.position.y, floor_pos.y + 0.03), "shadow off floor")
	if d >= 0:
		var intended := Vector3(PuzzleEngine.DX[d], 0, PuzzleEngine.DY[d])
		var stopped := PuzzleEngine.echo_step(m) == cell
		check(drop._sign.basis.y.is_equal_approx(intended), "echo arrow rotated with camera")
		check(drop._sign.frame == int(stopped) and (drop._expression == 2) == stopped, "wrong echo stop mark")
		if restoring:
			echo_samples.restored += 1


func sample_echo() -> void:
	var phase: Dictionary = game._cur_phase
	var trace: Dictionary = phase.get("op", {}).get("echo", {})
	if trace.is_empty() or GameData.prefs["reduced"] or phase.get("reverse", false):
		return
	var board: BoardRenderer3D = game.board_outer if game.board_outer.visible else game.hud.pip_board
	var drop := board._echo_drop
	if not is_instance_valid(drop):
		check(false, "no echo during move")
		return
	check(drop._drop.visible or not drop._shadow.visible, "echo shadow remained in portal")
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


func check_single_afterimage() -> void:
	var saved := bool(GameData.prefs.reduced)
	for reduced in [false, true]:
		GameData.prefs.reduced = reduced
		game.start_level(45)
		# On the high ledge only the far tile can retain water.
		for key in "ULLDR":
			game.execute_world_key(key)
			settle()
		var ledge: Dictionary = game.state.duplicate(true)
		check(ledge.worlds[0].b == 17 and ledge.worlds[0].trace.is_empty(), "L46 setup")
		game.execute_world_key("Q")
		settle()
		var turned: Dictionary = game.state.duplicate(true)
		var marks: Array = turned.worlds[0].trace
		check(marks == [31], "L46 stored light below the shaft")
		check_shadow_pose()
		game.execute_world_key("R")
		settle()
		check(game.state.worlds[0].b == 18 and game.state.worlds[0].trace.is_empty(), "L46 push kept a trace")
		check_shadow_pose()
		for previous: Dictionary in [turned, ledge]:
			game.undo_move()
			settle()
			check(game.state == previous, "L46 undo lost the remembered surfaces")
			check_shadow_pose()
	GameData.prefs.reduced = saved


func check_turns_and_echo() -> void:
	# A quarter-turn costs a step but has no direction to feed the echo.
	# The queued movement stays in world space through both turn and undo.
	game.start_level(48)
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
		check(game.state.steps == prior.size() and game.hud.btn_undo.visible, "L49 turn not counted")
	check(game.state.steps == 5 and game.state.worlds[0].echo == 32, "L49 one-beat delay")
	while not prior.is_empty():
		game.undo_move()
		settle()
		check_echo_pose(true)
		check(game.state == prior.pop_back(), "L49 undo lost queued intent or orientation")
	check(game.history.is_empty() and not game.hud.btn_undo.visible, "L49 undo past first turn")


# Approach the two distant groups from opposite quarter-turns.
# At the starting position even a full rotation must leave both groups lit.
func prepare_shadow_turn(turn: String) -> void:
	game.start_level(2)
	var prefix := "UR" if turn == "Q" else "URE"
	for key in prefix:
		game.execute_world_key(key)
		settle()
	check(game.state.worlds[0].b == 32 and PuzzleEngine.remaining(game.state) == 9,
			"L3 must align the crystal before the first shadow hits")


# Inspect the actual material and scale at the start, midpoint and end of Z,
# including untouched neighbours.
func check_fire_regrowth() -> void:
	for turn in ["Q", "E"]:
		prepare_shadow_turn(turn)
		var opening: Dictionary = game.state.duplicate(true)
		var heading: float = game.camera_rig.current_turn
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
		var group_size := 6 if turn == "Q" else 3
		check(changed.has(34 if turn == "Q" else 14) and changed.size() == group_size and untouched.size() == 9 - group_size,
				"L3 orbit must quench only the group under the crystal shadow")
		game.undo_move()
		var reverse: Dictionary = game._cur_phase
		check(reverse.get("reverse", false) and reverse.get("type", "") == "orbit", "L3 missing reverse orbit")
		var half := float(reverse.get("dur", CameraRig.ROTATE_SECONDS)) * 0.5
		for part in 3:
			if part == 1:
				game._process(half)
				game.camera_rig._process(half)
				var angle: float = game.camera_rig.current_turn - heading
				check(is_equal_approx(angle, -0.5 if turn == "Q" else 0.5), "orbit rewind took long path")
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
		check(game.state == opening and is_equal_approx(game.camera_rig.current_turn, heading), "L3 undo did not restore light and fire")
	print("L3 Q and E reverse orbit: camera, material and fire scale verified")


func check_meeting_pose(wave: Dictionary) -> Vector3:
	var board: BoardRenderer3D = game.board_outer
	var joint: Vector3 = board.contact_point(game.state.worlds[0], wave)
	var stage := Vector3.ZERO
	var receivers := 0
	for stone in board._shadow_pool:
		if not stone.visible or stone.position.distance_to(joint) > 0.05:
			continue
		receivers += 1
		var mat := stone.material_override as ShaderMaterial
		if not mat.get_shader_parameter("meeting"):
			check(false, "missing two-tone shadow")
			continue
		if GameData.prefs.reduced:
			check(not mat.get_shader_parameter("ripples"), "ripples in reduced motion")
		stage = mat.get_shader_parameter("stage")
	check(receivers == 1, "expected one shared shadow on L%d" % (game.level_idx + 1))
	var lights := [0, 0]
	for beam in board._beam_pool:
		if not beam.visible:
			continue
		var mat := beam.material_override as ShaderMaterial
		var contact: Vector4 = mat.get_shader_parameter("meeting")
		if is_zero_approx(contact.z):
			continue
		var water := contact.z > 0.0
		lights[int(water)] += 1
		check(beam.mesh is BoxMesh and mat.shader == preload("res://shaders/light_shaft.gdshader"),
				"overlap replaced the volume with a different effect")
		check(beam.basis.x.length() > 0.7 and beam.basis.z.length() > 0.7, "shaft narrowed at overlap")
		check(is_equal_approx(contact.x, stage.x if water else stage.z)
				and is_equal_approx(contact.y, stage.y), "shaft and stone out of sync")
		var caster: Vector3 = board._tile_nodes[wave.from if water else wave.to].pos
		var start := beam.position - beam.basis.y * 0.5
		check(start.slide(Vector3.UP).distance_to(caster.slide(Vector3.UP)) < 0.5, "shaft detached from caster")
		check((beam.position + beam.basis.y * 0.5).distance_to(joint) < 0.1, "shaft missed stone")
	check(lights == ([1, 0] if wave.meet == wave.from else [0, 1]), "expected only incoming shaft on L%d" % (game.level_idx + 1))
	return stage


func check_meeting_sequence(level: int) -> void:
	var saved := bool(GameData.prefs.reduced)
	for reduced in [false, true]:
		GameData.prefs.reduced = reduced
		game.start_level(level)
		var before: Dictionary
		var wave: Dictionary = {}
		for key in String(GameData.get_level(level).solution):
			before = game.state.duplicate(true)
			game.execute_world_key(key)
			for tick in 200:
				if not game._busy:
					break
				if game._cur_phase.get("type") == "link":
					for candidate in game._cur_phase.op.frame.waves:
						if candidate.meet != null and candidate.via == null:
							wave = candidate
							break
				if not wave.is_empty():
					break
				game._process(1.0 / 30.0)
			if not wave.is_empty():
				break
		check(not wave.is_empty(), "Missing shadow meeting L%d" % (level + 1))
		if wave.is_empty():
			continue
		if level == 7:
			check(not wave.has("special") and wave.meet == 18 and wave.from == 18 and wave.to == 10,
					"L8 fire shadow must reach the crystal itself")
		else:
			check(wave.get("special") == "memory" and wave.meet == wave.from
					and wave.from == 31 and wave.to == 32, "L46 missed the retained water shadow")
		var initial := check_meeting_pose(wave)
		check(flow_count() == 0, "water moved before showing both shadows")
		for t in [0.31, 0.56, 0.82]:
			game._process(t * game._cur_phase.dur - game._phase_elapsed)
			var stage := check_meeting_pose(wave)
			if reduced:
				check(flow_count() == 0 and stage == initial, "animated shadow in reduced motion")
				continue
			check(flow_count() > 0, "missing water at %s" % t)
			if t == 0.31:
				check(stage.x > 0 and stage.x < 1 and stage.y == 0 and stage.z == 0, "missing incoming water")
			elif t == 0.56:
				check(stage.x == 1 and stage.y > 0 and stage.z == 0, "water did not pause on the stone")
			else:
				check(stage.x == 1 and stage.z > 0 and stage.z < 1, "missing return to fire")
		game.undo_move()
		settle()
		check(game.state == before and flow_count() == 0, "Meeting undo left water")
		for beam in game.board_outer._beam_pool:
			var mist := beam.material_override as ShaderMaterial
			check(not beam.visible or mist.get_shader_parameter("meeting") == Vector4.ZERO, "Meeting undo left the shaft illuminated")
		for stone in game.board_outer._shadow_pool:
			check(not stone.visible or not stone.material_override.get_shader_parameter("meeting"), "Meeting undo left a shared shadow")
	GameData.prefs.reduced = saved


func check_water_mark(expected: int = -1) -> void:
	var board: BoardRenderer3D = game.board_outer
	var count: int = 0
	for mark: MeshInstance3D in board._shadow_pool:
		if not mark.visible:
			continue
		var mat: ShaderMaterial = mark.material_override
		var progress: float = mat.get_shader_parameter("contact_pool")
		if progress < 0.0:
			continue
		count += 1
		check(mat.get_shader_parameter("is_water") and mat.get_shader_parameter("is_live"),
				"Contact highlighted an empty tile or a fire shadow")
		if expected >= 0:
			var roof: Vector3 = ShadowFlow.crown(board._tile_nodes[expected].pos)
			check(mark.position.is_equal_approx(roof), "Water missed the lit fire surface")
			check(is_equal_approx(progress, game._phase_elapsed / game._cur_phase.dur), "Water and light out of sync")
	check(count == int(expected >= 0), "Expected a single water contact only on a direct hit")


func check_flow_interruptions() -> void:
	# On the first visit a second turn waits for the receiving tile to
	# light up. Undo, reset and replays stay immediately responsive.
	var reduced := bool(GameData.prefs["reduced"])
	var record: Dictionary = GameData.prefs.record.duplicate()
	for action: String in ["undo", "reset", "Q", "replay", "reduced"]:
		GameData.prefs.record["2"] = action == "replay"
		GameData.prefs["reduced"] = action == "reduced"
		prepare_shadow_turn("Q")
		check_water_mark()
		var before: Dictionary = game.state.duplicate(true)
		game.execute_world_key("Q")
		for tick in 40:
			if game._cur_phase.get("type") == "link":
				break
			check(flow_count() == 0, "Water appeared during the rotation")
			check_water_mark()
			game._process(1.0 / 30.0)
		check(game._cur_phase.get("type") == "link", "L3 missing shadow link")
		var duration: float = game._cur_phase.get("dur", 0.0)
		check(game._cur_phase.op.get("show_landing", false) == (action not in ["replay", "reduced"]),
				"Wrong L3 landing hold")
		game._process(0.3 * duration)
		if action == "reduced":
			check(flow_count() == 0, "moving water in reduced motion")
		else:
			check(flow_count() > 0, "no water to interrupt")
			check_water_mark(34)
			game._handle_action("Q" if action == "replay" else action)
			if action == "Q":
				game._process(0.20 * duration)
				check(game._input_queue == ["Q"] and game._cur_phase.type == "link" and flow_count() > 0,
						"Rapid turn skipped the first landing")
				check_water_mark(34)
				game._process(0.10 * duration)
				check(game._input_queue.is_empty() and game._cur_phase.type == "orbit"
						and PuzzleEngine.remaining(game.state) == 3, "Buffered turn was lost or released too late")
			check(flow_count() == 0, "water lingered after " + action)
			check_water_mark()
		settle()
		if action in ["Q", "replay"]:
			check(game.state.steps == before.steps + 2 and game.state.view == before.view, "Second turn applied incorrectly")
		if action == "undo":
			check(game.state == before and game.hud.btn_undo.visible and game.history.size() == before.steps, "L3 interrupted turn did not rewind")
			check(is_zero_approx(game.continuous_turn), "L3 interrupted turn left lens rotated")
			for step in before.steps:
				game.undo_move()
				settle()
			check(not game.hud.btn_undo.visible and game.history.is_empty(), "L3 interrupted turn left phantom history")
		check(flow_count() == 0, "water lingered after settling " + action)
		check_water_mark()
	GameData.prefs.record = record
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
		if game._cur_phase.get("type") == "blast" and game.level_idx == 63 and not game._cur_phase.get("reverse", false):
			var crystal_y: float = game.board_outer._water_node.position.y
			var floor_y: float = game.board_outer._tile_nodes[22].pos.y
			if crystal_y > 0.1 and crystal_y < 0.99 and crystal_y > floor_y + 0.05:
				saw_fall = true
		if game.level_idx == 68 and game._cur_phase.get("type") == "link" and game._cur_phase.op.frame.waves[0].get("mirror", false):
			var board: BoardRenderer3D = game.board_outer
			for beam in board._beam_pool:
				var tint: Color = (beam.material_override as ShaderMaterial).get_shader_parameter("tint")
				if beam.visible and Color(tint, 1.0).is_equal_approx(Color("#d1b5ff")):
					mirror_contacts += 1
					check(beam.basis.y.length() < 1.4 and beam.basis.x.length() >= 0.8, "mirror tether during quench")
		if not game._cur_phase.is_empty():
			types[game._cur_phase["type"]] = true
		check(game.camera_rig.camera.size > 0.0 and game.camera_rig.camera.global_transform.is_finite(), "camera")
	check(false, "never settled")


func check_clear_map(level: int, replay: bool = false) -> void:
	var map: LevelPickerUI = game.picker
	check(GameData.resume_level() == level, "saved selection L%d" % (level + 1))
	var seen_ending := false
	var arrival := -1
	for frame in 150:
		game._process(1.0 / 30.0)
		if frame == 25:
			var court := game.lagoon._quay as MeshInstance3D
			var glass := court.get_active_material(0) as ShaderMaterial
			check(glass.get_shader_parameter("relit") == 1.0, "Unlit beacon at clear L%d" % (level + 1))
		if game.story.visible:
			check(game.story.ending and level == GameData.levels.size() - 1 and not replay, "Unexpected interlude")
			seen_ending = game.story.ending and game.story.page == game.story.PROLOGUE_PAGES and not map.visible
			game.story.skip()
		if map.visible:
			if arrival < 0:
				arrival = frame
			if frame == arrival + 12:
				# The key that finished a push can still be repeating.
				var held := InputEventKey.new()
				held.keycode = KEY_RIGHT
				held.pressed = true
				held.echo = true
				game._unhandled_input(held)
			check(map.is_zoomed() and map.selected_level == level and map.station_level() == level,
					"left the cleared stop L%d" % (level + 1))
	check(seen_ending == (level == GameData.levels.size() - 1 and not replay), "incorrect homecoming film")
	check(arrival >= 0 and map.visible and map.island_id == GameData.island_for(level), "missing local map L%d" % (level + 1))
	check(not game.hud.visible and not game.transition.visible and game.is_win and not game.modals.visible, "unclean arrival")
	check(game.level_idx == level and not game.history.is_empty(), "automatically started another puzzle")


func _check_interrupted_crossing(level: int) -> void:
	var rig: CameraRig = game.camera_rig
	var shrine: MeshInstance3D = game.lagoon._shrine
	for key in ["U", "D"]:
		for part in [0.15, 0.43, 0.8]:
			game.start_level(level)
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
			var shown := shrine.is_visible_in_tree()
			var wall_pose := shrine.global_transform
			game.undo_move()
			check(game._busy and game._cur_phase.get("reverse", false), "interrupted crossing snapped")
			check(is_equal_approx(span, rig.camera.size) and pose.is_equal_approx(rig.camera.global_transform), "camera skipped on Z")
			check(is_equal_approx(size, inset.scale.x if inset.visible else 0.0), "mini-map flicker on Z")
			check(shown == shrine.is_visible_in_tree() and (not shown or wall_pose.is_equal_approx(shrine.global_transform)),
					"interior jumped on Z in L%d" % (level + 1))
			settle()
			check(game.state.layer == layer and game.state.steps == layer, "wrong layer after partial reversal")
			check(game.board_inner.visible == (layer == 1) and inset.visible == (layer == 1), "incorrect visibility on Z")
			check(shrine.is_visible_in_tree() == (layer == 1) and game.lagoon.visible == (layer == 0),
					"wrong scenery after Z in L%d" % (level + 1))


func check_threshold_undo() -> void:
	_check_interrupted_crossing(9)
	_check_interrupted_crossing(10)
	game.start_level(9)
	game.execute_world_key("U")
	settle()
	game.execute_world_key("D")
	settle()
	game.undo_move()
	game._process(0.11)
	game.undo_move()
	settle()
	check(game.state.steps == 0 and game.state.layer == 0 and game.history.is_empty(), "double Z at doorway")
	print("L10 and L11 interrupted entry and exit, L10 double undo verified")


func mouse_button(at: Vector2, down: bool, button := MOUSE_BUTTON_LEFT, canceled := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = button
	event.pressed = down
	event.canceled = canceled
	get_viewport().push_input(event, true)


func mouse_move(at: Vector2, mask := MOUSE_BUTTON_MASK_LEFT) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.button_mask = mask
	get_viewport().push_input(event, true)


func check_walk_interruptions() -> void:
	for mode in ["tap", "map", "focus", "pause"]:
		game.start_level(0)
		var initial: Dictionary = game.state.duplicate(true)
		var room: Dictionary = initial.worlds[0]
		var board: BoardRenderer3D = game.board_outer
		var camera: Camera3D = game.camera_rig.camera
		if mode == "pause":
			# The second right press would extinguish the first group.
			game._handle_key_press(KEY_RIGHT)
			game._handle_key_press(KEY_RIGHT)
			check(game._input_queue.size() == 1, "L1 buffered push fixture")
			game._handle_key_press(KEY_ESCAPE)
			game._handle_key_press(KEY_ESCAPE)
		else:
			var dest := board.to_global(board.cell_to_local(room, 0))
			game._click_board_at(camera.unproject_position(dest) * game.pixel_container.scale)
			game._process(1.0 / 60.0)
			game._process(1.0 / 60.0)
			check(game._busy and not game._walk_route.is_empty(), "L1 multi-step walk fixture")
			match mode:
				"tap":
					var cat := board.to_global(board.cell_to_local(room, room.p))
					var point: Vector2 = camera.unproject_position(cat) * game.pixel_container.scale
					finger(0, point, true)
					finger(0, point, false)
				"map":
					game._handle_key_press(KEY_L)
					game._handle_key_press(KEY_BACKSPACE)
					game._handle_key_press(KEY_BACKSPACE)
					check(not game.picker.visible and game.hud.visible, "Interrupted walk did not return to board")
				"focus":
					game._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
		check(game._walk_route.is_empty() and game._input_queue.is_empty(), "Stale actions after " + mode)
		settle()
		game._process(1.0 / 60.0)
		check(not game._busy and not game.is_win and game.state.steps == 1 and game.history.size() == 1, "Unrequested movement after " + mode)
		game.undo_move()
		settle()
		check(game.state == initial, "Lost undo after " + mode)
	print("Auto-walk, buffered push, focus and menu interruptions checked")


func check_input_safety() -> void:
	game.start_level(0)
	var key := InputEventKey.new()
	key.keycode = KEY_RIGHT
	key.pressed = true
	get_viewport().push_input(key, true)
	key.echo = true
	for repeat in 12:
		get_viewport().push_input(key, true)
	key.echo = false
	key.pressed = false
	get_viewport().push_input(key, true)
	settle()
	game._process(0.5)
	check(game.state.steps == 1 and not game._busy and game._input_queue.is_empty(), "OS repeat outlived key-up")
	game.start_level(0)
	key.pressed = true
	get_viewport().push_input(key, true)
	for tick in 110:
		game._process(1.0 / 60.0)
	check(game.state.steps == 2 and game._walk_dir == Vector2i.ZERO and PuzzleEngine.remaining(game.state) == 2, "hold should stop at first cascade")
	key.pressed = false
	get_viewport().push_input(key, true)
	game.start_level(0)
	game.execute_world_key("R")
	game._handle_action("reset")
	game._handle_action("undo")
	check(game.state.steps == 1 and game.history.size() == 1, "restart lost a push in flight")
	for i in [2, 11, 27, 48, 63]:
		game.start_level(i)
		var route := String(GameData.get_level(i).solution)
		for command in route.left(-1):
			game.execute_world_key(command)
			settle()
		var snapshot: Dictionary = game.state.duplicate(true)
		var sequence: Array = game.history.duplicate(true)
		var turn: float = game.continuous_turn
		game._handle_action("reset")
		check(game.state.steps == 0 and game.history.is_empty(), "restart did not reset")
		game._handle_gamepad_button(JOY_BUTTON_B)
		check(game.state == snapshot and game.history == sequence and game.continuous_turn == turn, "undo restart lost state L%d" % i)
		game._handle_action("reset")
		game.execute_world_key(route[0])
		settle()
		check(game._before_restart.is_empty(), "fresh move retained obsolete restart")
	game._handle_action("reset")
	game.start_level(1)
	check(game._before_restart.is_empty(), "restart crossed levels")
	print("Keyboard repeat, mid-push restart and controller recovery checked")


func tap_key(code: Key) -> void:
	for down: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = down
		get_viewport().push_input(key, true)


func check_input_timing() -> void:
	var reduced := bool(GameData.prefs.reduced)
	var speed := float(GameData.prefs.anim_speed)
	GameData.prefs.reduced = false
	GameData.prefs.anim_speed = 1.0

	# L58: tap Right and E during the same orbit. Right becomes world Down
	# only after that turn commits. An extra tap must not evict either key.
	game.start_level(57)
	tap_key(KEY_DOWN)
	settle()
	tap_key(KEY_Q)
	for key: Key in [KEY_RIGHT, KEY_E]:
		for tick in 9:
			game._process(1.0 / 60.0)
			game.camera_rig._process(1.0 / 60.0)
		tap_key(key)
	check(game._cur_phase.get("type") == "orbit" and game._input_queue == ["R", "E"], "L58 lost buffered taps during turn")
	tap_key(KEY_Q)
	check(game._input_queue == ["R", "E"], "L58 overflow replaced a buffered tap")
	settle()
	var expected := PuzzleEngine.replay(GameData.get_level(57), "DEDQ")
	check(not expected.has("error") and game.state == expected.state and game._input_queue.is_empty(), "L58 buffered turn order")
	check(game.history.size() == 4 and GameData.prefs.session.get("moves") == "DEDQ", "L58 wrong buffered history")

	# L3: the last turn has solved the puzzle but the first clear is unsaved.
	GameData.prefs.record.erase("2")
	game.start_level(2)
	for command in "URQ":
		game.execute_world_key(command)
		settle()
	var before: Dictionary = game.state.duplicate(true)
	game.execute_world_key("Q")
	game._process(0.15)
	check(game._busy and not game._phases.is_empty() and PuzzleEngine.remaining(game._phases.back().commit) == 0
			and not GameData.is_cleared(2), "L3 expected pending first clear")
	tap_key(KEY_R)
	check(game._busy and game.history.size() == 4 and game._before_restart.is_empty(), "L3 restart interrupted pending win")
	settle()
	check(game.is_win and GameData.is_cleared(2) and game.transition.phase == StageTransition.Phase.CLEAR, "L3 lost first clear")
	check(GameData.store.read(GameData.Store.PROGRESS).get("record", {}).get("2", false), "L3 first clear missing from disk")
	tap_key(KEY_Z)
	settle()
	check(not game.is_win and game.state == before and game.history.size() == 3, "L3 could not rewind protected win")
	check(GameData.is_cleared(2) and GameData.prefs.session.get("moves") == "URQ", "L3 undo lost first clear or route")
	GameData.prefs.reduced = reduced
	GameData.prefs.anim_speed = speed
	print("Buffered screen taps and restart during an unsaved win checked")


func check_far_bank() -> void:
	# In L29 the landing is on the far bank beyond the starting portal.
	# Go through actual screen picking, warp animation and command history.
	game.start_level(28)
	var initial: Dictionary = game.state.duplicate(true)
	var board: BoardRenderer3D = game.board_outer
	var tile := board.to_global(board.cell_to_local(initial.worlds[0], 30))
	var click: Vector2 = game.camera_rig.camera.unproject_position(tile) * game.pixel_container.scale
	finger(0, click, true)
	finger(0, click, false)
	check(game._walk_route == "UU", "L29 far bank click did not cross the ring")
	for cell in [41, 30]:
		game._process(1.0 / 60.0)
		settle()
		check(game.state.worlds[0].p == cell and game.state.pushes == 0, "L29 misdirected after warp")
	check(game.history.size() == 2 and game._walk_route.is_empty(), "L29 route length changed")
	for step in 2:
		game.undo_move()
		settle()
	check(game.state == initial, "L29 could not rewind far bank walk")


func check_mouse_blocked() -> void:
	game.start_level(0)
	var rig: CameraRig = game.camera_rig
	var board: BoardRenderer3D = game.board_outer
	var room: Dictionary = game.state.worlds[0]
	var crystal := board.cell_to_local(room, room.b) + Vector3.UP * 0.5
	var start: Vector2 = rig.camera.unproject_position(board.to_global(crystal)) * game.pixel_container.scale
	var end := start + Vector2(200, 0)
	check(game._ray_pick_cell(start) == room.b, "drag fixture missed crystal")
	var before: Dictionary = game.state.duplicate(true)
	var cat: Vector2 = rig.camera.unproject_position(board.to_global(board.cell_to_local(room, room.p))) * game.pixel_container.scale
	game._walk_route = "R"
	game._click_board_at(cat)
	check(game._walk_route.is_empty() and game.state == before, "click on the cat did not cancel walk")
	InputGlyphs.select_pad(0)
	for button in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		mouse_button(start, true, button)
		mouse_button(start, false, button)
		check(not game._busy and game._walk_route.is_empty(), "Mouse pushed or moved on the board")
		check(is_equal_approx(rig.target_zoom, 1.0), "Wheel changed the zoom")
	for button in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		mouse_button(start, true, button)
		mouse_move(end, MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT)
		rig._process(0.05)
		check(is_zero_approx(rig.peek_yaw) and not rig._is_peeking_mouse, "Drag moved the camera")
		mouse_button(end, false, button)
	for control in [game.hud.flank_left_btn, game.hud.flank_right_btn, game.hud.btn_menu, game.hud.btn_levels]:
		var pos: Vector2 = control.get_global_rect().get_center()
		mouse_move(pos)
		mouse_button(pos, true)
		mouse_button(pos, false)
	check(not game.modals.is_open() and not game.picker.visible and not game._busy, "HUD accepted mouse")
	check(InputGlyphs.using_gamepad and not InputGlyphs.using_touch, "Mouse switched device")
	check(game.state == before and game.history.is_empty() and rig.camera_offset == 0, "Mouse changed the puzzle")
	for reduced in [false, true]:
		GameData.prefs.reduced = reduced
		GameData.settings_changed.emit()
		game._handle_key_press(KEY_Q, true)
		check(rig.camera_offset == 1 and game.state == before, "Shift+Q moved the board")
		mouse_button(start, true, MOUSE_BUTTON_MIDDLE)
		check(rig.camera_offset == 1, "Middle click reset the camera")
		game._handle_key_press(KEY_E, true)
		check(rig.camera_offset == 0 and game.state == before, "Shift+E moved the board")
	InputGlyphs.select_keyboard()
	GameData.prefs.reduced = false
	GameData.settings_changed.emit()
	print("Mouse buttons, wheel, drag and hover blocked; keyboard camera checked")


func magnify(factor: float, at := Vector2(640, 360)) -> void:
	var event := InputEventMagnifyGesture.new()
	event.position = at
	event.factor = factor
	get_viewport().push_input(event, true)


func check_trackpad_zoom() -> void:
	game.start_level(0)
	var rig: CameraRig = game.camera_rig
	for input in [[KEY_EQUAL, KEY_MINUS], [KEY_PLUS, KEY_MINUS], [KEY_KP_ADD, KEY_KP_SUBTRACT]]:
		game._handle_key_press(input[0])
		check(rig.target_zoom < 1.0, "keyboard zoom direction")
		game._handle_key_press(input[1])
		check(is_equal_approx(rig.target_zoom, 1.0) and game.state.steps == 0, "keyboard zoom cost or drift")
	for factor in [1.1, 0.9, 3.0, 0.1]:
		magnify(factor)
		check(is_equal_approx(rig.target_zoom, 1.0), "Trackpad pinch changed the camera")
	for i in 8:
		game._handle_key_press(KEY_PLUS)
	check(is_equal_approx(rig.target_zoom, 0.70), "keyboard zoom-in bound")
	for i in 12:
		game._handle_key_press(KEY_MINUS)
	check(is_equal_approx(rig.target_zoom, 1.48), "keyboard zoom-out bound")
	game._handle_key_press(KEY_C)
	magnify(1.2, game.hud.btn_menu.get_global_rect().get_center())
	game._handle_action("menu")
	magnify(1.2)
	game._handle_action("menu")
	game._handle_action("levels")
	magnify(1.2)
	game.picker.closed.emit()
	game.story.begin(false)
	magnify(1.2)
	game.story.hide()
	check(is_equal_approx(rig.target_zoom, 1.0), "trackpad pinch leaked through UI or story")
	check(game.state.steps == 0 and rig.camera_offset == 0 and game.history.is_empty(), "trackpad pinch moved board")
	print("Keyboard zoom range and trackpad isolation checked")


func finger(id: int, at: Vector2, down: bool, cancelled := false) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = id
	touch.position = at
	touch.pressed = down
	touch.canceled = cancelled
	game._input(touch)


func drag(id: int, at: Vector2) -> void:
	var motion := InputEventScreenDrag.new()
	motion.index = id
	motion.position = at
	game._input(motion)


func check_touch() -> void:
	game.start_level(0)
	var a := Vector2(540, 420)
	var b := a + Vector2(160, 0)
	finger(0, a, true)
	drag(0, b)
	finger(0, b, false)
	settle()
	check(InputGlyphs.using_touch and game.state.steps == 1 and game.history.back()._command == "R", "touch swipe")
	game.undo_move()
	settle()
	finger(0, a, true)
	finger(0, b, false, true)
	var menu: Vector2 = game.hud.btn_menu.get_global_rect().get_center()
	finger(0, menu, true)
	finger(0, menu - Vector2(140,0), false)
	check(game.state.steps == 0 and game._touch._touches.is_empty(), "touch cancel or control leak")
	finger(4, a, true)
	finger(7, b, true)
	drag(7, b + Vector2(56, 0))
	finger(7, b, false)
	finger(4, a, false)
	check(game.camera_rig.target_zoom < 1 and game.state.steps == 0, "pinch cost or zoom")
	finger(4, a, true)
	finger(7, b, true)
	finger(4, a, false)
	finger(7, b, false)
	check(is_equal_approx(game.camera_rig.target_zoom, 1.0), "two-finger reset")
	finger(4, a, true)
	finger(7, a + Vector2.DOWN * 96, true)
	drag(4, a + Vector2(44, 0))
	drag(7, a + Vector2(44, 96))
	check(game.camera_rig._is_peeking_mouse, "touch look")
	finger(4, a, false, true)
	finger(7, b, false)
	check(not game.camera_rig._is_peeking_mouse and game.state.steps == 0, "touch look cancellation")
	InputGlyphs.select_pad(0)
	check(InputGlyphs.using_gamepad and not InputGlyphs.using_touch, "switch from touch to controller")
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_Z
	InputGlyphs._input(key)
	check(not InputGlyphs.using_gamepad and not InputGlyphs.using_touch, "keyboard restore")
	print("Touch gestures, UI isolation and input handoff checked")


func check_memory_window() -> void:
	var saved_ambient: bool = GameData.prefs.ambient
	var saved_reduced: bool = GameData.prefs.reduced
	var lagoon: IslandLagoon = game.lagoon
	var light: ShaderMaterial = lagoon._rays.material_override as ShaderMaterial
	for flags: Array in [[true, false], [true, true], [false, false]]:
		GameData.prefs.ambient = flags[0]
		GameData.prefs.reduced = flags[1]
		GameData.settings_changed.emit()
		var animate: bool = flags[0] and not flags[1]
		game.start_level(45)
		for key: String in "ULLDR":
			game.execute_world_key(key)
			settle()
		check(is_zero_approx(light.get_shader_parameter("imprint")), "window bright before turn")
		game.execute_world_key("Q")
		settle()
		lagoon._process(0.14)
		var rising: float = light.get_shader_parameter("imprint")
		check(is_equal_approx(rising, 0.5 if animate else 1.0), "window missed imprint or motion preference")
		lagoon._process(0.3)
		game.execute_world_key("R")
		settle()
		lagoon._process(0.31)
		var fading: float = light.get_shader_parameter("imprint")
		check(is_equal_approx(fading, 0.5 if animate else 0.0), "window did not release the old landing")
		lagoon._process(0.5)
		check(is_zero_approx(light.get_shader_parameter("imprint")), "lingering light on crystal move")
		game.undo_move()
		settle()
		lagoon._process(0.4)
		check(is_equal_approx(light.get_shader_parameter("imprint"), 1.0), "window missed restored mark")
		game.start_level(48)
		check(not light.get_shader_parameter("memory_window") and is_zero_approx(light.get_shader_parameter("imprint")), "window leaked to echo level")
	GameData.prefs.ambient = saved_ambient
	GameData.prefs.reduced = saved_reduced
	GameData.settings_changed.emit()
	print("Memory window, fade, undo and static modes checked")


func check_moon() -> void:
	var env: BiomeEnvironment = game.biome_env
	var old_ambient: bool = GameData.prefs.ambient
	var old_reduced: bool = GameData.prefs.reduced
	game.start_level(10)
	for flags in [[true, false], [false, false], [true, true]]:
		GameData.prefs.ambient = flags[0]
		GameData.prefs.reduced = flags[1]
		GameData.settings_changed.emit()
		var time := env.moon_time
		var power := env.moon_light.light_energy
		env.turn_light()
		check((env._arrival < 1.0) == bool(flags[0] and not flags[1]), "sweep ignores motion preference")
		for frame in 96:
			env._process(1.0 / 60.0)
		check(is_equal_approx(env._arrival, 1.0), "moon sweep never settled")
		var active: bool = flags[0] and not flags[1]
		check(env._motes.visible == active, "moon dust ignores ambient/reduced setting")
		check(env._motes.multimesh.instance_count == BiomeEnvironment.HIGH_BUDGET and env._motes.multimesh.visible_instance_count == (BiomeEnvironment.HIGH_BUDGET if GameData.prefs.graphics_high else 68), "incorrect rain budget")
		check((env.moon_time > time) == active and (power != env.moon_light.light_energy) == active, "moon clock while ambient/reduced")
		for eighth in 8:
			var turn := float(eighth) * 0.5
			env.update_moon_direction(turn)
			var ray := -env.moon_light.basis.z
			var projected := Vector2(ray.x, ray.z).normalized()
			check(projected.is_equal_approx(env.moon_ray), "projected pattern slipped")
			check(env.moon_ray.is_equal_approx(Vector2.DOWN.rotated(turn * PI * 0.5)), "wrong cast bearing")
	env.update_moon_direction(0)
	GameData.prefs.ambient = old_ambient
	GameData.prefs.reduced = old_reduced
	GameData.settings_changed.emit()
	var lagoon: IslandLagoon = game.lagoon
	check(lagoon._bed_material.albedo_color.v < 0.45, "seabed too bright")
	check(lagoon._rays.visible and lagoon._seabed.visible, "missing moon window or floor")
	print("Moon direction, phase and reduced-motion checks passed")


func check_independent_view() -> void:
	var rig: CameraRig = game.camera_rig
	var cam := rig.camera
	var check_cast := func() -> void:
		# Free look moves the camera, while the floor light and its shader
		# must keep pointing along the same fixed world-space direction.
		var light: Vector3 = -game.biome_env.moon_light.global_basis.z
		var floor_ray := light.slide(Vector3.UP).normalized()
		check(floor_ray.is_equal_approx(Vector3.BACK), "inspection moved the moon")
		var axis: Vector2 = game.biome_env.moon_ray
		var base := rig.pivot.global_position
		var projected_light := cam.unproject_position(base + floor_ray)
		var projected_pattern := cam.unproject_position(base + Vector3(axis.x, 0, axis.y))
		check(projected_light.distance_to(projected_pattern) < 0.01, "moon pattern disagrees with floor light")
	prepare_shadow_turn("Q")
	check_cast.call()
	var pose := cam.global_transform
	var size := cam.size
	var ray: Basis = game.biome_env.moon_light.basis
	var quay: Transform3D = game.lagoon._quay.global_transform
	var pool: Transform3D = game.lagoon.global_transform
	# Include cascade and reverse ticks: even a sub-frame kick or a zoom
	# pulse may break the player's fixation on a landing tile.
	for key in ["Q", "undo", "E", "undo"]:
		game._handle_action(key)
		for tick in 160:
			game._process(1.0 / 60.0)
			rig._process(1.0 / 60.0)
			check(pose.is_equal_approx(cam.global_transform) and is_equal_approx(size, cam.size), "fixed camera drift")
			check_cast.call()
			check(is_zero_approx(game.cavern._turn) and quay.is_equal_approx(game.lagoon._quay.global_transform)
					and pool.is_equal_approx(game.lagoon.global_transform), "fixed background drift")
			check(ray.is_equal_approx(game.biome_env.moon_light.basis), "moon moved during turn")
			check(game.board_outer.global_basis.is_equal_approx(game.lagoon._edging.global_basis), "edging drift")
			var cat: Node3D = game.board_outer._bud_node
			cat._process(0.0)
			var look := (cat.get("_toy") as Node3D).global_basis.z.slide(Vector3.UP).normalized()
			check(look.dot(cam.global_basis.z.slide(Vector3.UP).normalized()) > 0.99, "kitten facing away")
			if not game._busy:
				break
		var back: bool = key == "undo"
		var expected := Vector3.RIGHT if back else (Vector3.FORWARD if key == "Q" else Vector3.BACK)
		check(game.board_outer.global_basis.x.is_equal_approx(expected), "wrong deck spin " + key)
		check(game.state.steps == 2 + int(not back), "deck turn cost")
	# Interrupt a rotation at half time. No pop to a cardinal direction.
	game._handle_key_press(KEY_E)
	game._process(float(game._cur_phase.dur) * 0.5)
	var halfway: Basis = game.turntable.basis
	check(is_equal_approx(halfway.x.z, sqrt(0.5)), "missing 45 degree midpoint")
	game.undo_move()
	check(halfway.is_equal_approx(game.turntable.basis), "mid-turn undo jumped")
	settle()
	check(game.turntable.basis.is_equal_approx(Basis.IDENTITY) and game.state.steps == 2, "mid-turn undo stuck")

	game.start_level(30)
	for key in "DL":
		game.execute_world_key(key)
		settle()
	var inset: Camera3D = game.hud.pip_camera
	var inset_pose := inset.global_transform
	game._handle_action("E")
	settle()
	check(game.hud.pip_frame.visible and not inset_pose.is_equal_approx(inset.global_transform), "minimap ignored deck rotation")
	var snapshot: Dictionary = game.state.duplicate(true)
	game._handle_key_press(KEY_Q, true)
	rig._process(0.5)
	check(inset_pose.is_equal_approx(inset.global_transform) and game.hud.camera_offset == 1, "minimap ignored inspection")
	check_cast.call()
	check(game.state == snapshot and game.history.size() == snapshot.steps, "inspection advanced the puzzle")
	game.undo_move()
	settle()
	check(game.state.view == 0 and rig.camera_offset == 1, "undo moved the viewing position")
	game._handle_key_press(KEY_C)
	check(rig.camera_offset == 0 and inset_pose.is_equal_approx(inset.global_transform), "inspection reset")
	rig.set_mouse_peek_active(true)
	rig.add_mouse_peek(Vector2(38, 10))
	rig._process(0.08)
	check_cast.call()
	rig.set_mouse_peek_active(false)
	check(rig.camera_offset == 0, "small drag latched")
	rig.set_mouse_peek_active(true)
	rig.add_mouse_peek(Vector2(-255, 0))
	rig.set_mouse_peek_active(false)
	check(rig.camera_offset == 3, "drag did not latch")
	rig.set_stick_peek(Vector2.ZERO)
	for tick in 20:
		rig.set_stick_peek(Vector2.RIGHT)
	check(rig.camera_offset == 3, "held stick spun continuously")
	rig.set_stick_peek(Vector2.ZERO)
	check(rig.camera_offset == 0, "stick did not latch on release")
	for reduced in [false, true]:
		GameData.prefs.reduced = reduced
		GameData.settings_changed.emit()
		for offset in 4:
			game.start_level(2)
			for i in offset:
				game._handle_key_press(KEY_Q, true)
			game._handle_action("Q")
			settle()
			var left := PuzzleEngine.as_screen(game.state, 3, true, offset)
			check(left == PuzzleEngine.DIRS[posmod(2 - offset, 4)], "screen mapping")
			game._handle_action(left)
			settle()
			check(game.history.back()._command == "L" and game.state.steps == 2, "screen action after turn")
			check(game.hud.camera_offset == offset and rig.camera_offset == offset, "heading diverged")
			check_cast.call()
	GameData.prefs.reduced = true
	GameData.settings_changed.emit()
	game.start_level(72)
	pose = cam.global_transform
	game._handle_action("E")
	settle()
	check(pose.is_equal_approx(cam.global_transform) and game.state.view == 3 and game.board_outer.global_basis.x.is_equal_approx(Vector3.BACK), "reduced motion still needs final bearing")
	check_cast.call()
	GameData.prefs.reduced = false
	GameData.settings_changed.emit()
	print("Fixed view, light, minimap, echo, free inspection and orientation checks complete")


func check_wall_push() -> void:
	# L31: push the actual strip of gold to the left of the teal opening.
	# Replay once per camera heading and test both the rim and the arrow.
	for turn in 4:
		game.start_level(30)
		for key in "DL" + "E".repeat(turn):
			game.execute_world_key(key)
			settle()
		var prior: Dictionary = game.state.duplicate(true)
		var room: BoardRenderer3D = game.board_inner
		var pip: BoardRenderer3D = game.hud.pip_board
		var arrow: Node3D = room._drive_arrows[0]
		check(arrow.visible and is_equal_approx(arrow.position.x, -1.0), "L31 missing off-centre push marker")
		var start := pip._gold_node.position
		var end := pip.cell_to_local(prior.worlds[0], 15)
		for aim: Vector3 in [Vector3(-1, 0.417, -2.67), arrow.position]:
			var mouse: Vector2 = game.camera_rig.camera.unproject_position(room.to_global(aim))
			mouse *= get_viewport().get_visible_rect().size / Vector2(game.pixel_viewport.size)
			check(game._ray_pick_cell(mouse) == BoardRenderer3D.wall_hit(1, 0), "L31 wrong wall at turn %d" % turn)
			game._click_board_at(mouse)
			if not game._busy:
				check(false, "L31 no mouse push")
				continue
			game._process(0.5 * float(game._cur_phase.dur))
			var midpoint := pip._gold_node.position
			check(midpoint.z < start.z and midpoint.z > end.z, "L31 minimap snapped")
			settle()
			check(game.state.worlds[0].gold == 15 and game.state.worlds[1].p == 1 and game.state.layer == 1, "L31 drove through door")
			check(pip._gold_node.position.is_equal_approx(end), "L31 stale minimap")
			game.undo_move()
			settle()
			check(game.state == prior and pip._gold_node.position.is_equal_approx(start), "L31 drive undo")
	# L18: reach the real upper ledge, then click the gold frame below it.
	game.start_level(17)
	for key in "RURULDDULLLURURD":
		game.execute_world_key(key)
		settle()
	var before: Dictionary = game.state.duplicate(true)
	var board: BoardRenderer3D = game.board_outer
	var hit: Vector2 = game.camera_rig.camera.unproject_position(board._gold_node.global_position + Vector3.UP * 0.27)
	hit *= get_viewport().get_visible_rect().size / Vector2(game.pixel_viewport.size)
	check(before.worlds[0].p == 13 and before.worlds[0].gold == 12 and game._ray_pick_cell(hit) == 12, "L18 high ledge fixture")
	game._click_board_at(hit)
	check(not game._busy and game.state == before and not game.hud.pip_frame.visible, "L18 entered a lower courtyard")
	print("L31 rail, arrow and minimap checked at four headings. L18 high ledge blocked.")


func check_live_cascade() -> void:
	var keys := {"Q":KEY_Q, "E":KEY_E, "U":KEY_UP, "L":KEY_LEFT, "R":KEY_RIGHT, "D":KEY_DOWN}
	var overlap := 0
	var turns := 0
	var trails := 0
	for i in GameData.levels.size():
		game.start_level(i)
		var expected: Dictionary = game.state
		for key in String(GameData.get_level(i)["solution"]):
			var prev: Dictionary = expected
			var screen: String = PuzzleEngine.turn_key(key) if key in ["Q", "E"] else PuzzleEngine.as_screen(prev, PuzzleEngine.DIRS.find(key))
			expected = PuzzleEngine.command_for(prev, key)["state"]
			var during: bool = game._busy
			game._handle_key_press(keys[screen])
			if during and i < GameData.PER_ISLAND and not GameData.is_cleared(i) and not game._input_queue.is_empty():
				var op: Dictionary = game._cur_phase.op
				check(game._cur_phase.type == "link" and (op.get("first_pour", false) or op.get("show_landing", false) or op.frame.waves.any(
						func(w: Dictionary) -> bool: return w.get("meet") != null)), "L%d buffered outside a projection lesson" % (i + 1))
				for tick in 90:
					if game._input_queue.is_empty():
						break
					game._process(1.0 / 30.0)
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
		check_clear_map(i, true)
		await get_tree().process_frame
	check(overlap > 0 and turns > 0 and trails > 0, "cascade coverage")
	print("Live input during cascades: ", overlap, " (turns ", turns, ", cooling ", trails, ")")


func check_courtyard_clear() -> void:
	var rig: CameraRig = game.camera_rig
	var outer: BoardRenderer3D = game.board_outer
	var saved := bool(GameData.prefs.reduced)
	for reduced: bool in [false, true]:
		GameData.prefs.reduced = reduced
		# The last pulse crosses a gate. L15 now feeds the right bank from the center.
		for level: int in [11, 13, 14]:
			game.start_level(level)
			var solution := String(GameData.get_level(level).solution)
			for key: String in solution.left(-1):
				game.execute_world_key(key)
				settle()
			var prior: Dictionary = game.state.duplicate(true)
			game.execute_world_key(solution[-1])
			var screen_foot := Vector2.ZERO
			for tick in 200:
				if not game._busy or game._cur_phase.type == "pullback":
					break
				screen_foot = rig.camera.unproject_position(game.board_inner._bud_node.global_position)
				game._process(1.0 / 60.0)
				rig._process(1.0 / 60.0)
			if game._cur_phase.get("type") != "pullback":
				check(false, "missing courtyard pullback L%d" % (level + 1))
				continue
			var snapshot: Dictionary = game._cur_phase.state
			check(not game.transition.visible and snapshot.layer == 1, "clear before camera reveal")
			check(PuzzleEngine.remaining(snapshot) == {11: 5, 13: 3, 14: 4}[level], "wrong side of the gate quenched first L%d" % (level + 1))
			if reduced:
				check(is_zero_approx(rig.dive_amount) and not game.hud.pip_frame.visible, "moving reduced pullback")
			else:
				var foot := rig.camera.unproject_position(outer.nested_board._bud_node.global_position)
				check(screen_foot.distance_to(foot) < 0.1, "cat jumped at pullback handoff")
			game._process(game._cur_phase.dur * 0.46)
			check((rig.dive_amount > 0.0 and rig.dive_amount < 1.0) != reduced, "missing animated pullback")
			check(not game.hud.pip_frame.visible and not game.is_win, "duplicate map or early celebration")
			game.undo_move()
			settle()
			check(game.state == prior and game.board_inner.visible and game.hud.pip_frame.visible and not game.transition.visible
					and game.lagoon.scale == Vector3.ONE, "interrupted pullback left stale outside view")
			game.execute_world_key(solution[-1])
			settle()
			check(game.is_win and game.transition.visible and game.state.layer == 1 and outer.visible
					and not game.hud.pip_frame.visible and game.lagoon.visible, "clear must show the real island")
	GameData.prefs.reduced = saved
	print("Courtyard pullback, indoor/outdoor chains, interruption and reduced motion checked")


func check_clear_camera() -> void:
	var rig: CameraRig = game.camera_rig
	var cam := rig.camera
	for mode in ["undo", "reset", "reduced"]:
		GameData.prefs.reduced = mode == "reduced"
		game.start_level(0)
		rig._process(0.25)
		var initial := cam.global_transform
		var full_size := cam.size
		rig.inspect(1)
		rig.adjust_zoom(0.08)
		rig._process(0.25)
		var before := cam.global_transform
		var span := cam.size
		for command in String(GameData.get_level(0).solution):
			game.execute_world_key(command)
			settle()
		check(game.is_win and rig.celebrating, "real clear missed its camera cue")
		var previous := before.basis.z.y
		for frame in 30:
			game._process(1.0 / 30.0)
			rig._process(1.0 / 30.0)
			var current := cam.global_basis.z.y
			check(current >= previous - 0.00001 and current - previous < 0.004, "clear tilt jerked")
			check(cam.global_basis.x.is_equal_approx(before.basis.x), "clear changed inspected yaw")
			previous = current
		if mode == "reduced":
			check(cam.global_transform.is_equal_approx(before) and is_equal_approx(cam.size, span), "reduced motion lifted camera")
		else:
			var rise := rad_to_deg(asin(previous) - asin(before.basis.z.y))
			check(absf(rise - CameraRig.CLEAR_RISE_DEG) < 0.01 and cam.size > span, "clear tilt missed target")
		if mode == "reset":
			game._handle_key_press(KEY_R)
			check(cam.global_transform.is_equal_approx(initial) and is_equal_approx(cam.size, full_size), "R kept celebration camera")
		else:
			game.undo_move()
			settle()
			check(cam.global_transform.is_equal_approx(before) and is_equal_approx(cam.size, span), "Z lost inspection pose")
		check(not rig.celebrating and not game.is_win, "celebration outlived level")
	GameData.prefs.reduced = false
	print("Level-clear camera rise, inspection, undo, replay and reduced motion checked")


func check_blocked_push() -> void:
	# Keep the collision fixture independent of changes to the campaign layout.
	var original: Dictionary = GameData.levels[49]
	var fixture: Dictionary = original.duplicate(true)
	fixture.map = ["#..###1.#", "#..##..O#", "....##1.#", ".@B######", "#..#1.T.#", "##11#O.1.", "##1###..#"]
	fixture.relief = ["000000000", "000000000", "000000000", "000000000", "000020000", "000000000", "000000000"]
	GameData.levels[49] = fixture
	game.start_level(49)
	GameData.levels[49] = original
	var initial: Dictionary = game.state.duplicate(true)
	var lesson: String = game.hud.lbl_banner.text
	for press in 2:
		game._handle_key_press(KEY_RIGHT)
		check(not game.hud.lbl_notice.visible, "Collision fixture: wall notice on blocked push")
		check(game.state == initial and game.history.is_empty() and not game._busy, "Collision fixture: blocked push changed state")
		check(not game.hud.lbl_banner.visible and lesson.is_empty(), "Collision fixture: displayed a solution hint")
	game._handle_key_press(KEY_LEFT)
	settle()
	game._handle_key_press(KEY_LEFT)
	check(game.hud.lbl_notice.visible and game.state.steps == 1, "Collision fixture: unrelated edge notice missing")


func check_time_wave() -> void:
	GameData.prefs.reduced = false
	game.start_level(1)
	var board: SubViewportContainer = game.pixel_container
	var idle: ShaderMaterial = game._rest_filter
	check(idle == null or (idle != game._wave and idle.get_shader_parameter("strength") == 0.0), "resting lens changed time")
	check(board.material == idle, "level load must not play a restart")
	game.undo_move()
	check(board.material == idle, "empty undo played a rewind")
	var start: Dictionary = game.state.duplicate(true)
	for key in "UR":
		game.execute_world_key(key)
		settle()
	game.undo_move()
	game._process(0.06)
	var mat := board.material as ShaderMaterial
	check(mat != null, "no rewind on accepted undo")
	if mat == null:
		return
	check(mat.get_shader_parameter("rewind") and mat.get_shader_parameter("strength") > 0.9, "missing quick grayscale attack")
	check(game.hud.material == null, "HUD should stay still")
	settle()
	var carry: float = mat.get_shader_parameter("strength")
	game.undo_move()
	check(is_equal_approx(carry, mat.get_shader_parameter("strength")), "continuous undo flashed between steps")
	settle()
	game._process(0.07)
	var fading: float = mat.get_shader_parameter("strength")
	check(fading > 0.0 and fading < 1.0, "undo must smoothly restore colour")
	game._process(0.15)
	check(game.state == start and board.material == idle, "rewind left residual state or colour")
	game.execute_world_key("U")
	settle()
	game._handle_action("reset")
	check(game.state == start and board.material == mat and not mat.get_shader_parameter("rewind"), "wrong restart wave")
	var origin: Vector2 = mat.get_shader_parameter("focus_uv")
	check(Rect2(0, 0, 1, 1).has_point(origin), "restart focus off the board")
	game._process(0.08)
	game._handle_action("menu")
	game._process(0.01)
	check(board.material == idle, "pause held a frozen crest")
	game._handle_action("menu")
	game.execute_world_key("U")
	settle()
	game.undo_move()
	game._process(0.04)
	GameData.prefs.reduced = true
	game._process(0.01)
	check(board.material == idle, "reduced motion did not cancel a running wave")
	settle()
	for action in ["undo", "reset"]:
		game.execute_world_key("U")
		settle()
		game._handle_action(action)
		check(board.material == idle and game.state == start, "reduced motion wave on " + action)
	GameData.prefs.reduced = false
	print("Rewind, repeat, restart and reduced-motion wave checks complete")


func check_district(index: int) -> void:
	const Inks := preload("res://scripts/world/district_lights.gd")
	var id := int(GameData.get_island(GameData.island_for(index)).previous_id)
	var lagoon: IslandLagoon = game.lagoon
	var quay := lagoon._quay.get_active_material(0) as ShaderMaterial
	var coast: Color = quay.get_shader_parameter("concrete")
	var water: Color = lagoon._water.get_shader_parameter("deep")
	var tag := " L%d" % (index + 1)
	check(water.is_equal_approx(Inks.DEEP[id]) and coast.is_equal_approx(Inks.STONE[id]), "district palette" + tag)
	check(lagoon._rays.mesh is BoxMesh and game.biome_env.moon_light.shadow_enabled, "missing moon volume or shadow" + tag)
	var boards: Array[BoardRenderer3D] = [game.board_outer]
	if game.state.worlds.size() > 1:
		var case_mat := lagoon._shrine.get_active_material(0) as ShaderMaterial
		var bus: Color = case_mat.get_shader_parameter("bus")
		check(bus.is_equal_approx(Inks.BUS[id]), "courtyard signal" + tag)
		boards.append(game.board_inner)
		boards.append(game.board_outer.nested_board)
	for deck in boards:
		if deck.is_miniature:
			check(deck._spill_lights.is_empty(), "miniature light leak" + tag)
		for tile: Dictionary in deck._tile_nodes.values():
			if tile.top_mat != null and is_zero_approx(tile.pos.y):
				var rock: Color = tile.top_mat.get_shader_parameter("rock")
				check(rock.is_equal_approx(coast), "mismatched slate in " + str(deck.name) + tag)
				break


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
	await get_tree().process_frame
	failures += preload("res://tests/cat_motion_checks.gd").verify()
	for i in GameData.levels.size():
		var level := GameData.get_level(i)
		game.start_level(i)
		check_district(i)
		var haze: ShaderMaterial = game.lagoon._rays.material_override as ShaderMaterial
		check(haze.get_shader_parameter("memory_window") == (level.get("light", "") == "memory"), "wrong moon window L%d" % (i + 1))
		if i == 2:
			check(game.state.worlds[0].p == 39 and game.state.worlds[0].b == 31, "L3 starting position")
		if i in [2, 3]:
			var board: BoardRenderer3D = game.board_outer
			var beam := board._beam_pool[0]
			var land := board.cell_to_local(game.state.worlds[0], 49 if i == 2 else 39)
			var tip := beam.position + 0.5 * beam.basis.y
			check(beam.visible and beam.basis.x.length() > 0.5, "L%d needs a visible shaft" % (i + 1))
			check(tip.distance_to(land) < 0.05, "L%d beam missed its receiver" % (i + 1))
			var pools := 0
			for pool: MeshInstance3D in board.shadows_root.get_children():
				if pool.is_queued_for_deletion() or not pool.visible:
					continue
				if pool.material_override.get_shader_parameter("is_water") and pool.material_override.get_shader_parameter("fade") > 0.0:
					pools += 1
					check(pool.position.distance_to(land + Vector3.UP * 0.022) < 0.005, "L%d water on the wrong tile" % (i + 1))
			check(pools == 1, "L%d needs one water shadow" % (i + 1))
		if i == 3:
			check(game.state.worlds[0].p == 29 and game.state.worlds[0].b == 30, "L4 starting position")
		if i in [36, 68]:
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
			if i == 3 and snapshots.size() == 6:
				var room: Dictionary = game.state.worlds[0]
				check(room.b == 23 and room.z[room.b] == 1 and is_equal_approx(game.board_outer._water_node.position.y, 1.0),
						"L4 crystal did not land on the lower step")
			if i == 4:
				var room: Dictionary = game.state.worlds[0]
				check(room.trace.is_empty() and room.b == 23, "L5 left a stored water shadow")
				check(PuzzleEngine.remaining(game.state) == (3 if snapshots.size() < 9 else (1 if snapshots.size() == 9 else 0)),
						"L5 must clear the lower row before the turn")
			if i == 63 and snapshots.back().worlds[0].bomb >= 0 and game.state.worlds[0].bomb < 0:
				check(saw_fall, "L64 missed gravity animation")
				check(is_zero_approx(game.board_outer._tile_nodes[22].pos.y) and is_zero_approx(game.board_outer._water_node.position.y), "L64 landing")
			steps += 1
			var expected_layer := 0 if game.is_win else int(game.state.layer)
			check(game._active_layer_visual == expected_layer, "wrong layer L%d" % (i + 1))
			if game.is_win and game.state.layer == 1:
				check(game.board_outer.visible and not game.board_inner.visible and not game.camera_rig._inner
						and game.lagoon.visible and not game.hud.pip_frame.visible, "courtyard clear stayed inside L%d" % (i + 1))
				check(game.board_outer.nested_board._bud_node.is_visible_in_tree() and not game.board_outer._bud_node.visible,
						"cat moved outside the case L%d" % (i + 1))
			check(game.camera_rig.dive_amount == 0.0, "dive did not finish")
		check(game.is_win and game.transition.phase == StageTransition.Phase.CLEAR and not game.modals.visible, "victory %d" % i)
		if i == 2:
			check(game.state.steps == level.solution.length() and GameData.is_cleared(i), "L3 combined victory")
		check_clear_map(i)
		while not snapshots.is_empty():
			var expected: Dictionary = snapshots.pop_back()
			var turn: bool = game.state.view != expected.view
			if turn:
				rewound_turns += 1
			if game.picker.visible:
				game._handle_key_press(KEY_Z)
				check(not game.picker.visible and game.hud.visible and not game.is_win, "map undo")
				check(GameData.resume_level() == i and GameData.is_cleared(i), "map undo lost progress L%d" % (i + 1))
			else:
				game.undo_move()
			settle()
			check_echo_pose(true)
			if turn:
				# An orbit can finish on the camera clock after the piece animation.
				game.camera_rig._process(CameraRig.ROTATE_SECONDS + 0.01)
				check(posmod(roundi(game.camera_rig.current_turn), 4) == expected.view, "undo lens L%d" % (i + 1))
			if i == 63 and snapshots.is_empty():
				check(is_equal_approx(game.board_outer._tile_nodes[22].pos.y, 1.0) and is_equal_approx(game.board_outer._water_node.position.y, 1.0), "L64 undo height")
			undos += 1
			check(game.state == expected, "L%d undo %d" % [i + 1, undos])
			check(game.history.size() == snapshots.size() and game.state.steps == snapshots.size(), "undo one command")
			check(game._active_layer_visual == expected["layer"], "undo layer")
			check(posmod(roundi(game.continuous_turn), 4) == int(expected["view"]), "undo rotation")
		check(not game.is_win and not game.modals.is_open(), "undo victory")
		await get_tree().process_frame
	check(rewound_turns > 0 and steps == undos, "every step should rewind, including turns")
	check_clear_camera()
	check_courtyard_clear()
	check_blocked_push()
	check_time_wave()
	check_single_afterimage()
	check_turns_and_echo()
	for name_tag in echo_samples:
		check(echo_samples[name_tag] > 0, "missing echo " + name_tag)
	print("Echo samples ", echo_samples, ", rewound turns ", rewound_turns)
	check(mirror_contacts > 0, "L69 never lit the reflection")
	print("Mirror contact samples ", mirror_contacts)
	for route in flow_samples:
		check(flow_samples[route] > 0, "missing shadow flow coverage " + route)
	print("Shadow water samples ", flow_samples)
	check_fire_regrowth()
	check_meeting_sequence(7)
	check_meeting_sequence(45)
	check_flow_interruptions()
	check_ledge_landing()
	check_threshold_undo()
	check_independent_view()
	check_moon()
	check_memory_window()
	check_walk_interruptions()
	check_input_safety()
	check_input_timing()
	check_far_bank()
	check_mouse_blocked()
	check_trackpad_zoom()
	check_touch()
	for reduced in [false, true]:
		GameData.prefs.reduced = reduced
		GameData.settings_changed.emit()
		check_wall_push()
	GameData.prefs.reduced = false
	await check_live_cascade()
	GameData.settings_changed.emit()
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
		check(game.picker.visible and game.picker.is_zoomed() and game.picker.island_canvas.zoom_progress == 1.0, "overview flashed on entry")
		game.picker.go_back()
		game.picker.go_back()
		game._handle_action("R")
		game._process(0.035)
		game.undo_move()
		settle()
		check(game.history.is_empty() and game.state["steps"] == 0, "mid-action undo")
	GameData.prefs = prefs
	GameData.save_progress()
	print("Clear → stay on map → undo: ", GameData.levels.size(), " levels")
	print("Motion: ", steps, " commands, ", undos, " undos. Phases ", types.keys())
	print("MOTION CHECK PASSED" if not failures else "MOTION FAILURES %d" % failures)
	get_tree().quit(0 if not failures else 1)
