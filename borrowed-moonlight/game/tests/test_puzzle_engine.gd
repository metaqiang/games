extends SceneTree

const Awards := preload("res://scripts/core/achievements.gd")

## Every puzzle must be solvable. Quarter-turns and movement each cost one step.
func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	await process_frame
	var gd: Node = root.get_node_or_null("GameData")
	if gd == null:
		printerr("FAIL: GameData autoload missing")
		quit(1)
		return

	var levels: Array = gd.levels
	if levels.size() != 81 or gd.islands.size() != 9 or gd.routes_raw.size() != levels.size():
		printerr("FAIL: Expected 81 levels on 9 islands, got %d" % levels.size())
		quit(1)
		return

	var seen := {}
	for n in levels.size():
		var entry: Dictionary = levels[n]
		if entry.id != n or entry.island != int(n / gd.PER_ISLAND) or int(entry.legacy_id) in seen:
			printerr("Invalid island, display order or legacy ID at ", n + 1)
			quit(1)
			return
		seen[int(entry.legacy_id)] = true
	var projection_checks := 0
	var passed_solutions: int = 0
	var passed_hints: int = 0
	var failures: Array[String] = []
	var rescues: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rescues.json"))

	_check_room_keys(failures)
	_check_courtyard_light(levels, failures)
	_check_retained_light(levels[45], failures)
	_check_bridge_combinations(levels, failures)
	_check_blast(levels, failures)
	# Reflection must be inside the rectangle before converting to an
	# array index. Both side exits used to land on a fire one row away.
	for rows: Array in [["..1.", "M.B@", "...."], ["....", "@B.M", ".1.."]]:
		var edge := PuzzleEngine.initial({"map": rows})
		if PuzzleEngine.mirror_cell(edge.worlds[0]) != -1 or PuzzleEngine.pulse(edge).count != 0:
			failures.append("Reflected crystal wrapped across a map edge")
	if not levels[36].teach or levels[68].teach or not levels[72].teach:
		failures.append("Teach reflection at the shipyard and moon ice at Frostglass")
	var moon_test := {"map": ["@BI..1"], "moon": [2]}
	for turns in ["", "Q", "E", "QQ", "EE", "QE"]:
		var result := PuzzleEngine.replay(moon_test, turns + "R")
		var stop := 3 if turns.length() % 2 == 0 else 2
		if result.has("error") or result.state.worlds[0].b != stop or result.state.steps != turns.length() + 1:
			failures.append("Moon ice should alternate between sliding and stopping for " + turns)
	_check_shadow_lessons(levels, failures)
	_check_shadow_height(failures)
	_check_occlusion(levels, failures)
	_check_portal_walks(levels, failures)
	# L31, 出海口. Enter through the north gate and step to its left.
	var inside := PuzzleEngine.replay(levels[30], "DL")
	var north := PuzzleEngine.command_for(inside.state, "U")
	if inside.has("error") or north.get("type") != "drive" or north.from != 24 or north.to != 15 \
			or north.state.layer != 1 or north.state.worlds[1].p != 1 or north.state.worlds[0].gold != 15:
		failures.append("L31 must move the courtyard north from the wall beside its north gate")
	for i in range(levels.size()):
		var lv: Dictionary = levels[i]
		if rescues.get(str(i), {}).get("layout", "") != gd.Store.signature(lv):
			failures.append("L%02d rebuild data/rescues.json with tools/review_routes.py --write-rescues" % (i + 1))
		var sol: String = String(lv["solution"])
		var res: Dictionary = PuzzleEngine.replay(lv, sol)
		if res.has("error"):
			failures.append("L%02d (%s) replay error: %s" % [i + 1, String(lv["name_zh"]), String(res["error"])])
			continue
		var final_state: Dictionary = res["state"]
		var rem: int = PuzzleEngine.remaining(final_state)
		if rem != 0:
			failures.append("L%02d (%s) did not clear! remaining=%d" % [i + 1, String(lv["name_zh"]), rem])
			continue
		var paid := sol.length()
		if int(final_state["steps"]) != paid:
			failures.append("L%02d (%s) steps mismatch: got %d expected %d" % [i + 1, String(lv["name_zh"]), int(final_state["steps"]), paid])
			continue
		passed_solutions += 1

		# Verify routes.json optimal solver works from start and actually solves the level!
		var g: Dictionary = PuzzleEngine.initial(lv)
		var fires := "".join(lv.map).count("1") + "".join(lv.get("inside", [])).count("1")
		if PuzzleEngine.remaining(g) != fires:
			failures.append("L%02d lost fire at spawn" % (i + 1))
		_shadow_route(lv, failures)
		if i in [6, 12, 37, 41, 49]:
			_check_transfer(lv, failures)
		var starts := 0
		for direction in PuzzleEngine.DIRS:
			if not PuzzleEngine.command_for(g, direction).has("error"):
				starts += 1
		if starts < (4 if i in [4, 5, 12, 18, 21] else 3):
			failures.append("L%02d has just %d legal opening moves" % [i + 1, starts])
		# Even the opening puzzle needs a change of direction.
		for held in "URDLQE":
			var probe := g
			var visited := {}
			while true:
				var id := PuzzleEngine.layout_key(probe) + ":" + str(PuzzleEngine.part_id(probe))
				if visited.has(id):
					break
				visited[id] = true
				var attempt := PuzzleEngine.command_for(probe, held)
				if attempt.has("error"):
					break
				probe = attempt.state
				if PuzzleEngine.remaining(probe) == 0:
					failures.append("L%02d solved by holding %s" % [i + 1, held])
					break
		var guard: int = 0
		var path: Array[Dictionary] = []
		var solved_via_hint: bool = false
		while guard < 60:
			projection_checks += _check_reach(g, i + 1, failures)
			var k: String = gd.get_optimal_hint(g, i)
			if k == "done":
				solved_via_hint = true
				break
			if k.is_empty():
				failures.append("L%02d (%s) hint returned empty at step %d" % [i + 1, String(lv["name_zh"]), guard])
				break
			var op: Dictionary = PuzzleEngine.command_for(g, k)
			if op.has("error"):
				failures.append("L%02d (%s) hint move '%s' failed: %s" % [i + 1, String(lv["name_zh"]), k, String(op["error"])])
				break
			var checkpoint := g.duplicate()
			checkpoint._command = k
			path.append(checkpoint)
			g = op["state"]
			guard += 1
		if gd.rescue_distance(i, path) != 0:
			failures.append("L%02d suggested a rewind on a winning route" % (i + 1))
		if solved_via_hint and PuzzleEngine.remaining(g) == 0 and int(g.steps) == paid:
			passed_hints += 1
		else:
			failures.append("L%02d hint replay did not finish in %d steps" % [i + 1, paid])

		# Probe the four orientations from both sides, never masking a
		# bad layout with an explicit first-turn exemption in the engine.
		var g_turn := PuzzleEngine.initial(lv)
		var total := 0
		for key in "EEEEQQQQ":
			total += 1
			var op := PuzzleEngine.command_for(g_turn, key)
			g_turn = op["state"]
			if op.has("auto") or PuzzleEngine.remaining(g_turn) != fires:
				failures.append("L%02d lost fire from opening rotation %d" % [i + 1, total])
				break
			if int(g_turn["steps"]) != total or bool(op["free_turn"]):
				failures.append("L%02d incorrect turn cost" % (i+1))
	var flat: Dictionary = PuzzleEngine.command_for(PuzzleEngine.initial(levels[0]), "E")["state"]
	if int(flat["view"]) != 1 or gd.get_optimal_hint(flat, 0) in ["", "done"]:
		failures.append("Missing hint after rotation")

	print("==========================================")
	print("Borrowed Moonlight PuzzleEngine Verification:")
	print("  Projection checks at four orientations: ", projection_checks)
	print("  Solution Replays: %d / %d" % [passed_solutions, levels.size()])
	print("  Optimal Route Hints: %d / %d" % [passed_hints, levels.size()])
	print("  All quarter-turns charged, rotation-only shortcut closed: %s" % ("PASS" if failures.is_empty() else "CHECK"))
	print("==========================================")

	if not failures.is_empty():
		for f in failures:
			printerr("FAIL: " + f)
		quit(1)
		return

	print("ALL PUZZLE ENGINE TESTS PASSED!")
	quit(0)


func _check_room_keys(failures: Array[String]) -> void:
	var small := PuzzleEngine.initial({"map": ["@B.1"]})
	if PuzzleEngine.position_key(small) != ".D:/4096/-1":
		failures.append("Changed a legacy hint and rescue key")
	var wide := PuzzleEngine.initial({"map": ["@B.......", ".........", ".........", ".........",
			".........", ".........", ".........", "11..!.T.."]})
	wide.worlds[0].trace.append_array([0, 64])
	if PuzzleEngine.position_key(wide) != "._+A^A+A!+D@+F0:/8192/-1":
		failures.append("Fire, memory, bomb or echo folded across cell 64")
	# With six bits per position, (crystal 1, cat 65) aliases (crystal 2, cat 1).
	wide.worlds[0].p = 65
	var first := PuzzleEngine.part_id(wide)
	wide.worlds[0].b = 2
	wide.worlds[0].p = 1
	if first == PuzzleEngine.part_id(wide):
		failures.append("Wide-board positions share a route key")
	# One cascade quenches outer cell 67 and courtyard cell 3 via the west gate.
	var court := PuzzleEngine.initial({"map": ["..........", "..........", "..........",
			"..........", "..........", "..........", "....@B.1G."], "door": "L", "inside": ["...", "1..", "..."]})
	var push := PuzzleEngine.command_for(court, "R")
	if PuzzleEngine.remaining(court) != 2 or push.get("auto", {}).get("count") != 2:
		failures.append("Outer and inner fires must have distinct cascade keys")


func _check_portal_walks(levels: Array, failures: Array[String]) -> void:
	# L28: the unoccupied side of the exit lets the cat scout and return.
	var violet: Dictionary = levels[27]
	var away := PuzzleEngine.replay(violet, "RR")
	var back_home := PuzzleEngine.replay(violet, "RRUD")
	if away.has("error") or back_home.has("error") or away.state.worlds[0].p != 16 \
			or back_home.state.worlds[0].p != 40 or PuzzleEngine.remaining(back_home.state) != 7:
		failures.append("L28 must allow scouting without getting trapped or triggering a quench")
	var approach := PuzzleEngine.replay(violet, "UURDLD")
	if approach.has("error") or PuzzleEngine.remaining(approach.state) != 7:
		failures.append("L28 should wait for the crystal to enter the portal")
		return
	var delivery := PuzzleEngine.command_for(approach.state, "R")
	if not delivery.has("warp") or delivery.warp.kind != "blue" or delivery.warp.exit != 16 \
			or PuzzleEngine.remaining(delivery.state) != 0 or not delivery.has("auto"):
		failures.append("L28 crystal must clear the entire far bank on arrival")
		return
	var shore: Dictionary = delivery.arrived.worlds[0]
	var direct_hits: int = 0
	for frame: Dictionary in delivery.auto.frames:
		for wave: Dictionary in frame.waves:
			if wave.shadow:
				direct_hits += 1
				if wave.from != shore.b or wave.to != 34 or wave.via != null:
					failures.append("L28 needs a direct beam from the crystal across the channel")
			elif shore.z[wave.from] != shore.z[wave.to] \
					or PuzzleEngine.neighbor(shore, wave.from, wave.d) != wave.to:
				failures.append("L28 water jumped between fires instead of following the connected row")

	if direct_hits != 1:
		failures.append("L28 needs exactly one light contact")

	# L29: one step into the ring, then one more on the opposite island.
	var start := PuzzleEngine.initial(levels[28])
	var room: Dictionary = start.worlds[0]
	if PuzzleEngine.path_to(room, 23) != "U" or PuzzleEngine.path_to(room, 30) != "UU":
		failures.append("L29 needs distinct click routes to the ring and the far bank")
	var arrival := PuzzleEngine.command_for(start, "U")
	if not arrival.has("warp") or arrival.state.worlds[0].p != 41:
		failures.append("L29 should arrive at ring 41")
		return
	var state: Dictionary = arrival.state
	var back: Variant = PuzzleEngine.path_to(state.worlds[0], 34)
	if back == null or back.length() != 3:
		failures.append("L29 must step off the ring and re-enter it to return")
		return
	for key in back:
		var op := PuzzleEngine.command_for(state, key)
		if op.get("type") != "walk":
			failures.append("Returning through a ring must never push a block")
			return
		state = op.state
	if state.worlds[0].p != 34 or state.pushes != 0:
		failures.append("L29 reverse click route missed the original cell")

	var blocked: Dictionary = PuzzleEngine.initial({"map": ["@O.#B#1"], "rings": [1, 4]}).worlds[0]
	if PuzzleEngine.path_to(blocked, 2) != "RR" or PuzzleEngine.path_to(blocked, 4) != null:
		failures.append("Blocked exit should allow walking across the entrance but never through the crystal")
	var local: Dictionary = PuzzleEngine.initial({"map": ["@O...O.", "......."]}).worlds[0]
	if PuzzleEngine.path_to(local, 6) != "DRRRRRRU":
		failures.append("A local walk should take priority over a portal shortcut")


# Heights count support blocks, never the emitter itself. These are
# distinct from a deliberate push that brings two pieces into contact.
func _check_shadow_height(failures: Array[String]) -> void:
	for row in ["B1.@", "1B.@"]:
		var flat := PuzzleEngine.initial({"map": [row]})
		for turn in "QQQQEEEE":
			flat = PuzzleEngine.command_for(flat, turn).state
			if not PuzzleEngine.projections(flat).is_empty() or PuzzleEngine.remaining(flat) != 1:
				failures.append("Ground contact invented a shadow or quenched on rotation " + row)
		var one := PuzzleEngine.initial({"map": [row], "relief": ["1000"]})
		var hit := PuzzleEngine.command_for(one, "Q")
		if not hit.has("auto") or hit.auto.shadows[0].span != 1 or hit.auto.frames[0].waves[0].meet != null:
			failures.append("A supported one-layer drop should hit only the first tile " + row)
		var short := PuzzleEngine.initial({"map": [row], "relief": ["2000"]})
		var roof := PuzzleEngine.command_for(short, "Q")
		if not roof.has("auto") or roof.auto.count != 1 or roof.auto.shadows.size() != 1 \
				or not roof.auto.shadows[0].get("top_hit", false) or roof.auto.shadows[0].span != 1 \
				or not roof.auto.frames[0].waves[0].get("top_hit", false) or roof.auto.frames[0].waves[0].meet != null:
			failures.append("One tile away the ray must quench on the opposite piece's roof " + row)
		# With a clear layer of air above the same piece the ray passes over it.
		var high := PuzzleEngine.initial({"map": [row], "relief": ["3000"]})
		if PuzzleEngine.command_for(high, "Q").has("auto"):
			failures.append("A beam with air underneath touched a piece " + row)
	# A top hit stays on the receiver, even if it also casts a shadow of
	# its own. The two paths have distinct endpoints, not a shared pool.
	for row in ["B.1.@", "1.B.@"]:
		var raised := PuzzleEngine.initial({"map": [row], "relief": ["40100"]})
		raised.view = 3
		var hit := PuzzleEngine.pulse(raised)
		if hit.count != 1 or hit.shadows.size() != 2 or hit.shadows[0].j != 2 \
				or hit.shadows[1].j != 3 or hit.frames[0].waves[0].meet != null \
				or not hit.frames[0].waves[0].get("top_hit", false):
			failures.append("Top contact extended beyond a raised receiver " + row)
	# Moving into a live beam must match rotating it onto the same
	# receiver. The first tile catches the roof and the second the floor.
	for pair: Array in [["B", "1"], ["1", "B"]]:
		for depth: int in [1, 2]:
			var rows: Array = ["." + pair[0] + "..", "....", "...."]
			rows[depth] = ".." + pair[1] + "@"
			var lane := PuzzleEngine.initial({"map": rows, "relief": ["0200", "0000", "0000"]})
			var shoved := PuzzleEngine.command_for(lane, "L")
			if not shoved.has("auto") or shoved.auto.count != 1 or shoved.auto.shadows.size() != 1 \
					or shoved.auto.shadows[0].j != 1 + depth * 4 or shoved.auto.shadows[0].span != depth \
					or shoved.auto.shadows[0].get("top_hit", false) != (depth == 1) \
					or shoved.auto.frames[0].waves[0].get("top_hit", false) != (depth == 1):
				failures.append("Wrong moving receiver on a two-tile beam " + str(rows))
	for row in ["B.1@", "1.B@"]:
		for h in [0, 1, 2]:
			var tower := PuzzleEngine.initial({"map": [row], "relief": [str(h) + "000"]})
			var fall := PuzzleEngine.command_for(tower, "Q")
			if fall.has("auto") != (h == 2) or (h == 2 and fall.auto.shadows[0].span != 2):
				failures.append("Two tiles require two support blocks " + row)
	for row in ["B1#@", "1B#@", "B1!@", "1B!@"]:
		var probe := PuzzleEngine.initial({"map": [row], "relief": ["2100"]})
		var direct := PuzzleEngine.command_for(probe, "Q")
		if not direct.has("auto") or direct.auto.frames[0].waves[0].meet != null:
			failures.append("Invented a shared pool without a real receiver " + row)
	var push := PuzzleEngine.command_for(PuzzleEngine.initial({"map": ["@B.1"]}), "R")
	if not push.has("auto") or push.auto.frames[0].waves[0].shadow:
		failures.append("A deliberate side contact should remain a physical quench")


func _check_occlusion(levels: Array, failures: Array[String]) -> void:
	# Screen Q, left, down in Chasing Light. The second fire in a
	# column is hidden. The pushed flame then faces an empty high ledge.
	var state := PuzzleEngine.initial(levels[7])
	for key in "QLD":
		var op := PuzzleEngine.command_for(state, PuzzleEngine.screen_to_world_key(state, key))
		if op.has("error") or op.has("auto") or PuzzleEngine.remaining(op.state) != 9:
			failures.append("L8 unexpected contact after screen key " + key)
			return
		state = op.state
		var spots := {}
		for ray in PuzzleEngine.projections(state):
			spots[ray.i] = ray.j
		if spots.get(3) != 1 or spots.has(4) or spots.has(20):
			failures.append("L8 blocked shadow leaked: " + str(spots))
	if state.worlds[0].c[20] != 1 or state.worlds[0].p != 21:
		failures.append("L8 down should still push the fire")
	# Terrain can catch a beam before ground level. Test both colours.
	for row in ["B..1@", "1..B@"]:
		for terrain in ["33000", "31300", "34000", "31200", "32100", "31000"]:
			var probe := PuzzleEngine.initial({"map": [row], "relief": [terrain]})
			var result := PuzzleEngine.command_for(probe, "Q")
			if result.has("auto") != (terrain == "31000"):
				failures.append("Incorrect three-tile obstruction: " + row + terrain)
	for row in ["B#.1@", "1#.B@"]:
		var through_gap := PuzzleEngine.initial({"map": [row], "relief": ["30000"]})
		if not PuzzleEngine.command_for(through_gap, "Q").has("auto"):
			failures.append("Gap in the middle of a ray blocked the landing")
	# A two-storey emitter meets a one-storey shelf immediately.
	var shelf := PuzzleEngine.initial({"map": ["B.1@"], "relief": ["2100"]})
	shelf.view = 3
	var path := PuzzleEngine.projections(shelf)
	if path.size() != 1 or path[0].j != 1 or path[0].span != 1 or PuzzleEngine.pulse(shelf).count:
		failures.append("Lower shelf did not protect the tile behind it")
	# Bombs and same-colour pieces block light without quenching.
	for row in ["B!1@", "1!B@", "11B@"]:
		var probe := PuzzleEngine.initial({"map": [row], "relief": ["2000"]})
		probe.view = 3
		var clipped := PuzzleEngine.blocked_rays(probe)
		if not PuzzleEngine.projections(probe).is_empty() or clipped.size() != 1 \
				or clipped[0].j != 1 or clipped[0].top != 1 or PuzzleEngine.pulse(probe).count:
			failures.append("Cargo should clip the beam at its front edge: " + row)
	# A fire that just went out cannot turn its old projection into a water beam.
	var relay := PuzzleEngine.initial({"map": ["@B.1.1"], "relief": ["222200"]})
	relay.view = 3
	var push := PuzzleEngine.command_for(relay, "R")
	if not push.has("auto") or push.auto.count != 1 or push.state.worlds[0].c[3] != -1 \
			or push.state.worlds[0].c[5] != 1 or PuzzleEngine.pulse(push.state).count != 0:
		failures.append("The former fire shadow relayed water across the gap")
	# An exposed roof blocks the beam. A second flame may go out by
	# physical spread, never by a second landing behind the first.
	var row_hit := PuzzleEngine.initial({"map": ["B11@"], "relief": ["2000"]})
	row_hit.view = 3
	var chain := PuzzleEngine.pulse(row_hit)
	if chain.shadows.size() != 1 or chain.shadows[0].j != 1 or chain.frames.size() != 2 \
			or not chain.frames[0].waves[0].get("top_hit", false) or chain.frames[1].waves[0].shadow:
		failures.append("Roof hit must precede ordinary adjacent spread")
	# The near flame and the far flame are not connected. The second
	# beam exists only after the first receiver disappears.
	var steps := PuzzleEngine.initial({"map": ["B1.1@"], "relief": ["31000"]})
	steps.view = 3
	var cascade := PuzzleEngine.pulse(steps)
	if cascade.shadows.size() != 2 or cascade.shadows[0].j != 1 or cascade.shadows[1].i != 1 \
			or cascade.shadows[1].j != 2 or cascade.frames.size() != 2 \
			or cascade.frames[0].waves[0].to != 1 or cascade.frames[1].waves[0].to != 3 \
			or not cascade.frames[1].waves[0].shadow or PuzzleEngine.pulse(cascade.state).count != 0:
		failures.append("A newly exposed receiver must wait for the first quench, not for another input")
	for row in ["B1.@", "1B.@"]:
		var probe := PuzzleEngine.initial({"map": [row], "relief": ["2100"]})
		probe.view = 3
		var hit := PuzzleEngine.pulse(probe)
		if hit.count != 1 or hit.frames[0].waves[0].meet != 1 or hit.shadows[0].j != 1:
			failures.append("Contact must stop on the first piece: " + row)
		if "MEETING" not in Awards.from_action({"auto": hit}):
			failures.append("The original two-colour contact lost its achievement")
	# A crate below a three-storey beam leaves one full layer of air.
	var over := PuzzleEngine.initial({"map": ["B!.1@"], "relief": ["30000"]})
	if not PuzzleEngine.command_for(over, "Q").has("auto"):
		failures.append("A clear air gap over a crate must pass light")
	# At a door an inner piece never reaches a detached exterior piece.
	for blue in [true, false]:
		var outer := ["@G#1"] if blue else ["@G#B"]
		var middle := "..B" if blue else "..1"
		var courtyard := PuzzleEngine.initial({"map": outer, "inside": ["...", middle, "..."],
				"door": "R", "light": "window"})
		for turn in 4:
			courtyard.view = turn
			if not PuzzleEngine.window_rays(courtyard).is_empty() or not PuzzleEngine.projections(courtyard, 1).is_empty() \
					or not PuzzleEngine.blocked_rays(courtyard, 1).is_empty() or PuzzleEngine.pulse(courtyard).count:
				failures.append("Shadow escaped an occupied sill")
	for row in ["1....", ".1..."]:
		var court := PuzzleEngine.initial({"map": ["B.G@"], "relief": ["2000"], "door": "L",
				"light": "window", "inside": [".....", row, "....."]})
		court.view = 3
		if PuzzleEngine.window_rays(court).size() != 1 or not PuzzleEngine.blocked_rays(court).is_empty() \
				or PuzzleEngine.pulse(court).count:
			failures.append("A side occupant affected the empty courtyard centre")


# Independently walk each column in world coordinates. Check the first
# receiver or obstacle, uniqueness and true drop for every replay pose.
func _check_reach(state: Dictionary, number: int, failures: Array[String]) -> int:
	var room: Dictionary = state.worlds[0]
	var probe := state.duplicate()
	var width: int = room.w
	var checked := 0
	for turn in 4:
		probe.view = turn
		var offset: Vector2i = [Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT][turn]
		var expected := {}
		var roof_hits := {}
		for cell in room.c.size():
			var height: int = room.z[cell]
			if height <= 0 or cell == room.gold or (cell != room.b and room.c[cell] <= 0):
				continue
			checked += 1
			var target := Vector2i(cell % width, floori(float(cell) / width))
			for distance in range(1, height + 1):
				target += offset
				if not Rect2i(0, 0, width, room.h).has_point(target):
					break
				var index := target.y * width + target.x
				if room.c[index] == -2 or (index in room.gaps and cell != room.b):
					continue
				var rise := int(room.z[index])
				if index in [room.b, room.bomb] or room.c[index] > 0:
					rise += 1
				if rise + distance >= height:
					expected[cell] = index
					if rise + distance == height and rise > room.z[index] and index not in [room.gold, room.bomb] \
							and (cell == room.b) != (index == room.b):
						roof_hits[cell] = index
					break
		for ray in PuzzleEngine.projections(probe, 0):
			var first: int = ray.j if ray.via == null else ray.via.entrance
			var on_roof := roof_hits.has(ray.i)
			if on_roof != ray.get("top_hit", false) or (on_roof and (not ray.live or ray.via != null)) \
					or ray.span + room.z[first] + int(on_roof) != room.z[ray.i] or expected.get(ray.i, -1) != first \
					or first in [room.gold, room.bomb]:
				failures.append("L%d step %d turn %d incorrect projection %s" % [number, state.steps, turn, ray])
			expected.erase(ray.i)
		for hit in PuzzleEngine.blocked_rays(probe, 0):
			if roof_hits.has(hit.i) or expected.get(hit.i, -1) != hit.j or hit.top + hit.span < room.z[hit.i] \
					or (hit.j not in [room.gold, room.bomb] and room.z[hit.j] + hit.span == room.z[hit.i]):
				failures.append("L%d invalid obstruction %s" % [number, hit])
			expected.erase(hit.i)
		for incoming in PuzzleEngine.window_rays(probe):
			if incoming.layer != 1 or expected.get(incoming.src, -1) != room.gold:
				failures.append("L%d invalid court light %s" % [number, incoming])
			expected.erase(incoming.src)
		if not expected.is_empty():
			failures.append("L%d step %d turn %d missing rays %s" % [number, state.steps, turn, expected])
	return checked


func _check_shadow_lessons(levels: Array, failures: Array[String]) -> void:
	# The early boards should never start with elevated flames.
	for idx in 5:
		var state := PuzzleEngine.initial(levels[idx])
		var m: Dictionary = state.worlds[0]
		for i in m.c.size():
			if m.c[i] > 0 and m.z[i] > 0:
				failures.append("L%d introduces fire shadows too soon" % (idx + 1))
		if m.trait == "memory" or not m.trace.is_empty():
			failures.append("L%d introduces retained light too soon" % (idx + 1))
		if idx == 0:
			if state.has_relief or not PuzzleEngine.projections(state).is_empty():
				failures.append("L1 must teach direct contact on flat ground")
			continue
		var span := 2 if idx in [2, 4] else 1
		var target := int(m.b) + span * int(m.w)
		var visible_pool := false
		for ray in PuzzleEngine.projections(state):
			if ray.i != m.b:
				failures.append("L%d introduces a fire landing too soon" % (idx + 1))
			if ray.i == m.b and ray.span == span and ray.j == target and not ray.live:
				visible_pool = true
		if not visible_pool:
			failures.append("L%d needs an empty water landing %d tiles away" % [idx + 1, span])
	for idx: int in [3, 4, 5, 6, 7]:
		if levels[idx].teach != (idx in [3, 5, 6, 7]):
			failures.append("L4–8 must introduce height, each ice branch and red shadows")

	# A flood can include several flames in one move. Count the initiating
	# actions, not the number of flames or the number of wave frames.
	if _can_skip_contact(levels[0], "touch", 2):
		failures.append("L1 must require two direct contacts")
	if _can_skip_contact(levels[1], "one") or _can_skip_contact(levels[1], "row", 2):
		failures.append("L2 must require a water landing and two row pushes")
	if _can_skip_contact(levels[2], "two", 2):
		failures.append("L3 must aim twice from a fixed-height platform")
	# Even a mistaken push or an early quarter-turn must leave a way back
	# to a solution on these early puzzles, without using Undo.
	for idx: int in [0, 1, 2, 4, 5, 6, 8, 18, 19, 21]:
		_check_recoverable(levels[idx], failures)
	var lessons := {3: ["one", "two", "long"], 4: ["row"], 5: ["slide_blue"], 6: ["slide_red"]}
	for idx: int in lessons:
		for contact: String in lessons[idx]:
			if _can_skip_contact(levels[idx], contact):
				failures.append("L%d can skip shadow lesson: %s" % [idx + 1, contact])
	# Dropping first used to allow a direct push into the far cluster.
	var early_drop := PuzzleEngine.replay(levels[3], "RRDRULUQQR")
	if early_drop.has("error") or PuzzleEngine.remaining(early_drop.state) != 5:
		failures.append("L4 must retain the east walkway without permitting the short-shadow bypass")

	# The shelf in L4 is deliberately empty. RQQ must place a visible
	# one-tile shadow on it without quenching either of the two groups.
	var pose: Dictionary = PuzzleEngine.replay(levels[3], "RQ").state
	var impact := PuzzleEngine.command_for(pose, "Q")
	var ridge: Dictionary = impact.state.worlds[0]
	if impact.has("auto") or ridge.c[22] != 0 or ridge.z[22] != 1 or PuzzleEngine.remaining(impact.state) != 9 \
			or not PuzzleEngine.projections(impact.state).any(
				func(ray: Dictionary) -> bool: return ray.i == 31 and ray.j == 22 and ray.span == 1 and not ray.live):
		failures.append("L4 RQQ must land on the empty shelf with all nine flames intact")

	# Keep the pre-shelf layout independent of future campaign edits.
	# On the original lower support the same ray lands on the flame's
	# exposed top. Both shelf and roof are physical receiving surfaces.
	var lower := {
		"map": ["###111###", "##...1.##", "##..1..11", "#.@B..#11", "#......#1", "#......##", "##.....##"],
		"relief": ["000000000", "000110000", "001101000", "002222000", "001112000", "000000000", "000000000"]
	}
	var roof := PuzzleEngine.command_for(PuzzleEngine.replay(lower, "RQ").state, "Q")
	if not roof.has("auto") or roof.auto.count != 1 or roof.state.worlds[0].c[22] != -1 \
			or PuzzleEngine.remaining(roof.state) != 9 or not roof.auto.shadows.any(
				func(ray: Dictionary) -> bool: return ray.i == 31 and ray.j == 22 and ray.get("top_hit", false)):
		failures.append("Original L4 must quench only the raised target at 22")


# Walk every legal edge forward, then propagate reachability backwards
# from winning moves. Each key includes orientation and the retained mark.
func _check_recoverable(level: Dictionary, failures: Array[String]) -> void:
	var queue: Array[Dictionary] = [PuzzleEngine.initial(level)]
	var visited: Dictionary = {}
	var parents: Dictionary = {}
	var solved: Dictionary = {}
	var pending: Array[String] = []
	while not queue.is_empty():
		var state: Dictionary = queue.pop_back()
		var key: String = PuzzleEngine.layout_key(state) + "/" + str(PuzzleEngine.part_id(state))
		if visited.has(key):
			continue
		visited[key] = true
		for command: String in PuzzleEngine.GAME_KEYS:
			var op: Dictionary = PuzzleEngine.command_for(state, command)
			if op.has("error"):
				continue
			if PuzzleEngine.remaining(op.state) == 0:
				pending.append(key)
				continue
			var target: String = PuzzleEngine.layout_key(op.state) + "/" + str(PuzzleEngine.part_id(op.state))
			parents.get_or_add(target, []).append(key)
			if not visited.has(target):
				queue.append(op.state)
	while not pending.is_empty():
		var key: String = pending.pop_back()
		if solved.has(key):
			continue
		solved[key] = true
		pending.append_array(parents.get(key, []))
	if solved.size() != visited.size():
		failures.append("L%d has %d dead ends" % [level.id + 1, visited.size() - solved.size()])


func _can_skip_contact(level: Dictionary, contact: String, required: int = 1) -> bool:
	var initial := PuzzleEngine.initial(level)
	var queue: Array[Dictionary] = [initial]
	var counts: PackedInt32Array = PackedInt32Array([0])
	var seen: Dictionary = {PuzzleEngine.layout_key(initial): {PuzzleEngine.part_id(initial) * required: true}}
	var head := 0
	while head < queue.size():
		var state := queue[head]
		queue[head] = {}
		head += 1
		for key in PuzzleEngine.GAME_KEYS:
			var op := PuzzleEngine.command_for(state, key)
			if op.has("error"):
				continue
			var after: Dictionary = op.state
			var room: Dictionary = after.worlds[0]
			var hits: int = counts[head - 1]
			if contact == "row" and op.moves.size() > 1:
				hits += 1
			if contact.begins_with("slide_"):
				for move: Dictionary in op.moves:
					if "slide_" + move.kind == contact and int(move.get("glide", 0)) > 0:
						hits += 1
						break
			if op.has("auto"):
				for wave: Dictionary in op.auto.frames[0].waves:
					if wave.from == room.b and contact == "touch" and not wave.shadow and not wave.stack:
						hits += 1
						break
					if wave.from != room.b or not wave.shadow:
						continue
					var reach := "one" if room.z[room.b] - room.z[wave.to] == 1 else "two"
					var length: int = absi(wave.to - wave.from)
					if (contact == "long" and length in [2, 2 * room.w]) or reach == contact:
						hits += 1
						break
			if hits >= required:
				continue
			if PuzzleEngine.remaining(after) == 0:
				return true
			var bucket: Dictionary = seen.get_or_add(PuzzleEngine.layout_key(after), {})
			var part: int = PuzzleEngine.part_id(after) * required + hits
			if not bucket.has(part):
				bucket[part] = true
				queue.append(after)
				counts.append(hits)
	return false


# The contact test uses the board just before quenching. At that point
# the room or the cargo may have moved, but the source still exists.
func _check_courtyard_light(levels: Array, failures: Array[String]) -> void:
	# The first courtyard teaches moving a flame through it. The final
	# exterior push unites the two banks, with all flames still present.
	var first: Dictionary = levels[9]
	var before := PuzzleEngine.replay(first, String(first.solution).left(-1))
	var fires := PuzzleEngine.remaining(PuzzleEngine.initial(first))
	if before.has("error") or before.state.layer != 0 or fires < 3 or PuzzleEngine.remaining(before.state) != fires:
		failures.append("The first courtyard should leave both banks alight until the last push")
	else:
		var last := PuzzleEngine.command_for(before.state, String(first.solution).right(1))
		if last.get("moves", []).is_empty() or last.moves[0].kind != "red" or last.moves[0].l != 0 \
				or PuzzleEngine.remaining(last.state) != 0:
			failures.append("The first courtyard must join the banks with an exterior fire push")

	# The miniature never creates a second wall above the support.
	var cross := PuzzleEngine.initial({"map": ["B.G.@"], "relief": ["30000"],
			"inside": ["...", ".1.", "..."], "door": "R", "light": "window"})
	cross.view = 3
	var over := PuzzleEngine.projections(cross, 0)
	if not PuzzleEngine.window_rays(cross).is_empty() or not PuzzleEngine.blocked_rays(cross, 0).is_empty() \
			or over.size() != 1 or over[0].i != 0 or over[0].j != 3 or PuzzleEngine.pulse(cross).count:
		failures.append("Light must pass above the low court and land one stone beyond it")

	# Doors are for walking. Light reaches the centre from all directions
	# at the right height, unless an earlier obstacle intercepts the ray.
	for layout in [["2000", "L", true], ["2200", "L", false], ["1000", "L", false],
			["2000", "R", true], ["2000", "U", true], ["2000", "D", true]]:
		var sample := PuzzleEngine.initial({
			"map": ["B.G@"], "inside": ["...", "...", "..."],
			"relief": [layout[0]], "door": layout[1], "light": "window"})
		sample.view = 3
		var rays := PuzzleEngine.window_rays(sample)
		if bool(layout[2]) != (rays.size() == 1) or (not rays.is_empty() and rays[0].dst != 4):
			failures.append("Window alignment or obstruction " + str(layout))

	# Neither colour can cast OUT of an open gate, even with a matching
	# target on the second tile outside the court.
	for pair in [["B", "1"], ["1", "B"]]:
		var sill := PuzzleEngine.initial({
			"map": ["@G." + pair[1]], "inside": ["...", ".." + pair[0], "..."],
			"door": "R", "light": "window"})
		sill.view = 3
		if not PuzzleEngine.window_rays(sill).is_empty() or PuzzleEngine.pulse(sill).count != 0:
			failures.append("A piece on the sill cast a shadow outside " + str(pair))

	# A piece beside the centre cannot screen it from overhead light.
	for line: String in ["1.1..", ".11..", "..1.."]:
		var gate := PuzzleEngine.initial({
			"map": ["B.G@"], "inside": [".....", line, "....."],
			"relief": ["2000"], "door": "L", "light": "window"})
		gate.view = 3
		var rays := PuzzleEngine.window_rays(gate)
		if rays.size() != 1 or rays[0].dst != 7 or PuzzleEngine.pulse(gate).count < 1:
			failures.append("The central flame did not receive overhead light " + line)

	# Stable one-based IDs. The high and low berths of L14 each need a catch.
	for number in [11, 12, 13, 14, 15, 16, 17, 18, 39, 40, 42, 44]:
		var level: Dictionary = levels[number - 1]
		var g := PuzzleEngine.initial(level)
		var shots := {}
		var directions := {}
		var entered: bool = false
		for key: String in level.solution:
			var op := PuzzleEngine.command_for(g, key)
			if op.has("error"):
				failures.append("Broken projection route L%d" % number)
				break
			g = op.state
			entered = entered or g.layer == 1
			if number == 11 and op.moves.any(func(m: Dictionary) -> bool: return m.kind == "gold"):
				failures.append("L11 must be solvable without moving the courtyard")
			if not op.has("auto"):
				continue
			var room: Dictionary = op.arrived.worlds[1]
			var center: int = (int(room.h) >> 1) * int(room.w) + (int(room.w) >> 1)
			for ray in PuzzleEngine.window_rays(op.arrived):
				if ray.layer != 1 or ray.dst != center:
					failures.append("L%d projected outside the center of the court" % number)
					continue
				if (ray.blue and room.c[center] > 0) or (not ray.blue and room.b == center):
					if ray.blue != (number in [11, 12, 15, 18, 39, 40, 42]):
						failures.append("L%d received the wrong shadow" % number)
					shots[op.arrived.worlds[0].gold] = true
					directions[ray.d] = true
		if number == 11 and not entered:
			failures.append("L11 skipped the inner puzzle")
		if number == 14 and directions.size() != 3:
			failures.append("L%d should receive shadows from its three towers as designed" % number)
		var expected := 2 if number == 14 else 1
		if shots.size() != expected:
			failures.append("L%d should receive shadows at %d distinct court positions" % [number, expected])


func _check_blast(levels: Array, failures: Array[String]) -> void:
	# The centre is the fuse, not the obstacle. Test an elevated blast
	# against low fire, level fire, and fire on top of two different walls.
	var g := PuzzleEngine.initial({
		"map": ["B...1", ".111.", ".1!1.", ".1@1.", "....."],
		"relief": ["00001", "01310", "00120", "01110", "00000"]})
	var original := g.duplicate(true)
	var op := PuzzleEngine.command_for(g, "U")
	if not op.has("blast"):
		failures.append("Missing ledge impact")
		return
	var blast: Dictionary = op.blast
	var m: Dictionary = op.get("arrived", op.state).worlds[0]
	if g != original or blast.target != 12 or blast.impact != 7 or blast.height != 1 or m.bomb != -1:
		failures.append("Blast centre, height or undo state")
	if blast.fires != [6, 8, 16, 18] or blast.lowered != [7, 13] or blast.area != [6, 7, 8, 13, 16, 17, 18]:
		failures.append("Wrong neighbours on the fuse layer")
	if m.z[7] != 2 or m.z[13] != 1 or m.z[11] != 0 or m.c[7] != 1 or m.c[13] != 1 or m.c[11] != 1 or m.c[4] != 1:
		failures.append("Removed fire outside the blast plane or dropped multiple layers")
	var flat: Dictionary = PuzzleEngine.initial({"map": ["...", ".!.", ".@."]}).worlds[0]
	if PuzzleEngine.blast_area(flat, 4) != [0, 1, 2, 3, 5, 6, 7, 8] or PuzzleEngine.blast_area(flat, 0) != [1, 3, 4]:
		failures.append("Blast included the fuse or wrapped around an edge")
	var ice := PuzzleEngine.initial({"map": ["...1..B", "@!II1..", "......."]})
	var slide := PuzzleEngine.command_for(ice, "R")
	if not slide.has("blast") or slide.blast.target != 10 or slide.blast.impact != 11 or slide.blast.fires != [3, 11]:
		failures.append("Ice should carry the charge to the last tile before the flame")
	var lower := PuzzleEngine.command_for(PuzzleEngine.initial({"map": ["@!1."], "relief": ["1100"]}), "R")
	if lower.has("blast"):
		failures.append("A fire on a lower level triggered the bomb")
	var sample := PuzzleEngine.replay(levels[68], "UURRURD")
	var hit := PuzzleEngine.command_for(sample.state, "D")
	if not hit.has("blast") or hit.blast.target != 43 or hit.blast.area.size() != 8 or hit.blast.lowered != [42, 44, 51, 52, 53] or hit.state.worlds[0].z[42] != 1 or hit.state.worlds[0].c[52] != 1:
		failures.append("L69 must leave two one-cube walls and lower the fire unharmed")
	for level in levels:
		if "".join(level.map).contains("X"):
			failures.append("Obsolete obstacle in level %d" % (level.id + 1))


# Remember the sole receiver, never the stone below the shaft.
func _check_retained_light(level: Dictionary, failures: Array[String]) -> void:
	var before: Dictionary = PuzzleEngine.replay(level, "ULLDR").state
	var turn := PuzzleEngine.command_for(before, "Q")
	var held: Dictionary = turn.state
	var marks: Array = held.worlds[0].trace
	if marks != [31]:
		failures.append("L46 expected water only on the far tile, got " + str(marks))
		return
	var original := held.duplicate(true)
	var again := PuzzleEngine.command_for(held, "Q")
	var push := PuzzleEngine.command_for(held, "R")
	if again.state.worlds[0].trace != marks or push.has("error") or push.state.worlds[0].b == 17 \
			or not push.state.worlds[0].trace.is_empty():
		failures.append("L46 rotating should keep one mark and moving the crystal should clear it")
	if not before.worlds[0].trace.is_empty() or held != original:
		failures.append("L46 turn or push mutated the undo snapshot")
	for cell: int in marks:
		var partial := held.duplicate(true)
		partial.worlds[0].trace.erase(cell)
		if PuzzleEngine.layout_key(partial) == PuzzleEngine.layout_key(held):
			failures.append("L46 route key lost a retained tile at %d" % cell)

	# A crate on a previously dry intermediate tile must not receive
	# water after the light turns away.
	for row: int in [1, 2]:
		var rows: Array = [".B..", "....", "...."]
		rows[row] = "..1@"
		var lane: Dictionary = {"map": rows, "relief": ["0200", "0000", "0000"], "light": "memory"}
		var saved: Dictionary = PuzzleEngine.replay(lane, "Q").state
		var hit: Dictionary = PuzzleEngine.command_for(saved, "L")
		if saved.worlds[0].trace != [9] or hit.has("auto") != (row == 2):
			failures.append("A pushed flame used an incorrect memory on row %d" % row)
		elif row == 2 and hit.auto.frames[0].waves[0].get("special") != "memory":
			failures.append("Actual landing lost its water")
		if "MEETING" in Awards.from_action(hit):
			failures.append("Pushing a flame onto a mark must not award Meeting Point")
	for height: int in [1, 2, 3]:
		var high: Dictionary = PuzzleEngine.initial({"map": [".B.@", "....", "..1."],
				"relief": ["0200", "0000", "00%d0" % height], "light": "memory"})
		var turned: Dictionary = PuzzleEngine.command_for(high, "E")
		if turned.has("auto") != (height == 1):
			failures.append("An airborne red shaft contacted a memory at height %d" % height)
		if ("MEETING" in Awards.from_action(turned)) != (height == 1):
			failures.append("Meeting Point must use the fire landing, not its beam")
	# A temporary bridge can support the cat, but cannot store a mark.
	for sample in [["#.", "..", "00", [4]], ["=.", "..", "00", [4]], ["..", "=.", "00", []],
			["..", "..", "10", [2]], ["..", "..", "20", []]]:
		var lane := {"map": ["B@", sample[0], sample[1]], "relief": ["20", sample[2], "00"], "light": "memory"}
		var turned := PuzzleEngine.replay(lane, "Q")
		if turned.has("error") or turned.state.worlds[0].trace != sample[3]:
			failures.append("Retained light on a gap or behind a ledge: " + str(sample))


# A bridge is only useful if the player can predict when it appears.
# Guard the transitions, not just the end of the example playthrough.
func _check_bridge_combinations(levels: Array, failures: Array[String]) -> void:
	var relay := PuzzleEngine.replay(levels[32], "RDL")
	var occupied := PuzzleEngine.replay(levels[32], "RDLDDL")
	var vacated := PuzzleEngine.replay(levels[32], "RDLDDLL")
	if relay.has("error") or occupied.has("error") or vacated.has("error") \
			or relay.state.worlds[0].bridge < 0 or occupied.state.worlds[0].bridge >= 0 \
			or vacated.state.worlds[0].bridge != relay.state.worlds[0].bridge:
		failures.append("L33 standing on the ring must interrupt the bridge until the cat moves off")
	var trace := PuzzleEngine.replay(levels[46], "QD")
	if trace.has("error") or trace.state.worlds[0].trace.is_empty() \
			or trace.state.worlds[0].p != trace.state.worlds[0].bridge \
			or trace.state.worlds[0].p in trace.state.worlds[0].trace:
		failures.append("L47 the cat should cross while the old shadow stays on shore")
	var high: Dictionary = PuzzleEngine.initial(levels[64]).worlds[0]
	var lowered := PuzzleEngine.replay(levels[64], "ULURR")
	if high.z[high.b] != 3 or high.bridge >= 0 or lowered.has("error") \
			or lowered.state.worlds[0].z[high.b] != 2 or lowered.state.worlds[0].bridge < 0:
		failures.append("L65 a blast should shorten the shadow into a bridge")


# Exhaust the near bank with an ordinary bridge. A shorter replay that
# happens to ride the ferry is not enough to prove that it is required.
func _check_ferry_required(level: Dictionary, failures: Array[String]) -> void:
	var ordinary := level.duplicate()
	ordinary.erase("light")
	var start := PuzzleEngine.initial(ordinary)
	var queue := [start]
	var seen := {PuzzleEngine.layout_key(start): {PuzzleEngine.part_id(start): true}}
	while not queue.is_empty():
		var state: Dictionary = queue.pop_back()
		for key: String in PuzzleEngine.GAME_KEYS:
			var op := PuzzleEngine.command_for(state, key)
			if op.has("error"):
				continue
			if PuzzleEngine.remaining(op.state) == 0:
				failures.append("L%d solvable without riding the bridge" % (int(level.id) + 1))
				return
			var group: Dictionary = seen.get_or_add(PuzzleEngine.layout_key(op.state), {})
			var part := PuzzleEngine.part_id(op.state)
			if not group.has(part):
				group[part] = true
				queue.append(op.state)


# Observe the cargo crossing on the actual move, before a quench
# removes it. Data IDs stay stable when islands change display order.
func _check_transfer(level: Dictionary, failures: Array[String]) -> void:
	var state := PuzzleEngine.initial(level)
	var glides := ""
	var freight: Array[String] = []
	var outlets: Dictionary = {}
	var scooped := false
	var last: Dictionary = {}
	for key: String in level.solution:
		var op := PuzzleEngine.command_for(state, key)
		if op.has("error"):
			failures.append("Invalid transfer on " + level.name_en)
			return
		for move: Dictionary in op.moves:
			if move.kind == "red" and move.get("glide", 0) > 0:
				glides += key
			if move.l != move.tl:
				freight.append("%s:%d>%d:%s" % [move.kind, move.l, move.tl, key])
		scooped = scooped or op.get("scoop", false)
		if level.id == 41 and op.has("auto"):
			for frame: Dictionary in op.auto.frames:
				for wave: Dictionary in frame.waves:
					if wave.layer == 1 and wave.to == -1:
						outlets[wave.d] = true
		last = op
		state = op.state
	match int(level.id):
		6:
			if glides != "UR" or "Q" in level.solution or "E" in level.solution or not last.has("auto") \
					or last.auto.count != 2 or not last.auto.frames[0].waves[0].shadow:
				failures.append("Reverse Feed should catch both flames on the second slide without a turn")
		12:
			if freight != ["blue:0>1:R", "blue:1>0:D"] or not last.has("auto") \
					or not last.auto.shadows.any(func(ray: Dictionary) -> bool:
						return ray.live and ray.j == last.arrived.worlds[0].b):
				failures.append("Corner Relay needs two different gates and a final exterior fire shadow")
		37:
			if not scooped or freight != ["red:0>1:U", "red:1>0:R"] or last.type != "unload" or not last.has("auto"):
				failures.append("Reverse Loading must scoop the trapped flame and unload it onto water")
		41:
			if not outlets.has(1) or not outlets.has(3) or not last.has("auto") or last.auto.count != 9:
				failures.append("Twin Feeds must flow through both side doors in a single cascade")
		49:
			if not last.has("auto") or last.auto.count != 2 or not last.moves.any(
					func(move: Dictionary) -> bool: return move.kind == "red") \
					or not last.auto.frames[0].waves.any(func(wave: Dictionary) -> bool: return wave.get("echo", false)) \
					or not last.auto.frames[0].waves.any(func(wave: Dictionary) -> bool: return wave.shadow):
				failures.append("Remote Sync must finish with a flame push and a simultaneous echo quench")


# A lit tile alone is not a lesson. Follow the full route, recording
# actual beam contacts and the footprint of the cat on every gap.
func _shadow_route(level: Dictionary, failures: Array[String]) -> void:
	var number: int = int(level.id) + 1
	var game: Dictionary = PuzzleEngine.initial(level)
	var shots: int = 0
	var chains: Array[int] = []
	var retained: int = 0
	var special: Dictionary = {}
	var gaps: Dictionary = {}
	var stopped: bool = false
	var launched_from_bridge := false
	var rides := 0
	var reflections := 0
	if number in [19, 20, 22, 56] and game.worlds[0].bridge >= 0:
		failures.append("L%d should begin with the bridge out of alignment" % number)
	for key: String in level.solution:
		var room: Dictionary = game.worlds[0]
		if room.gaps.has(room.p):
			gaps[room.p] = true
			if room.bridge != room.p or PuzzleEngine.path_to(room, room.p) == null:
				failures.append("L%d unsupported cat" % number)
			for direction: String in "QE":
				var spin := PuzzleEngine.command_for(game, direction)
				if spin.has("error"):
					stopped = true
				elif room.trait != "ferry" or not spin.has("ferry") or spin.state.worlds[0].p != spin.state.worlds[0].bridge:
					failures.append("L%d illegal turn over a gap" % number)
		var op: Dictionary = PuzzleEngine.command_for(game, key)
		if op.has("error"):
			failures.append("L%d invalid move" % number)
			return
		if op.has("ferry"):
			rides += 1
			var landed: Dictionary = op.state.worlds[0]
			if room.p != room.bridge or landed.p == room.p or not landed.gaps.has(landed.p):
				failures.append("L%d invalid ferry crossing" % number)
		if room.gaps.has(room.p):
			for move: Dictionary in op.moves:
				if move.kind == "red" and int(move.get("glide", 0)) > 0:
					launched_from_bridge = true
		for frame: Dictionary in op.get("auto", {}).get("frames", []):
			for wave: Dictionary in frame.waves:
				if wave.get("mirror", false):
					reflections += 1
				if wave.shadow:
					shots += 1
				if wave.has("special"):
					special[wave.special] = true
					if wave.special == "memory":
						retained += 1
		if number == 9 and op.has("auto"):
			var pair: Vector2i = Vector2i(19, 27) if chains.is_empty() else Vector2i(21, 19)
			if not PuzzleEngine.projections(op.arrived).any(
					func(ray: Dictionary) -> bool: return ray.live and ray.i == pair.x and ray.j == pair.y):
				failures.append("L9 missed the return path across the gap")
		if (number in [1, 2, 3, 9] or number in range(10, 16)) and op.has("auto"):
			chains.append(PuzzleEngine.remaining(game) - PuzzleEngine.remaining(op.state))
		game = op.state
		if game.worlds[0].b != room.b and not game.worlds[0].trace.is_empty():
			failures.append("L%d water moved without erasing its trace" % number)
	# Corner Relay receives once in the court and once outside.
	var courtyard_waves := {10: [7], 11: [9], 12: [10], 13: [3, 3], 14: [2, 3, 3], 15: [6]}
	if courtyard_waves.has(number) and chains != courtyard_waves[number]:
		failures.append("L%d courtyard fire sequence changed: %s" % [number, chains])
	if number in [1, 2] and chains != ([2, 2] if number == 1 else [2]):
		failures.append("L%d opening fire sequence changed: %s" % [number, chains])
	if number == 3 and chains != [6, 3]:
		failures.append("L3 must solve each group with a separate turn")
	if number == 9 and chains != [4, 2]:
		failures.append("L9 must open the low crossing, then clear the two high flames")
	if number == 37 and reflections != 2:
		failures.append("Dual Berth must use the reflection once on each axis")
	if number in [38, 43, 69, 79] and reflections == 0:
		failures.append("L%d never used the reflection" % number)
	if number == 1 and shots != 0:
		failures.append("L1 must have only physical contact")
	if number != 1 and shots == 0:
		failures.append("L%d missing a shadow quench" % number)
	if (number in range(11, 19) or number in [39, 40, 42, 44, 77]) and not special.has("window"):
		failures.append("L%d skipped the courtyard centre" % number)
	if number in [46, 47, 48, 51, 52, 54, 78] and not special.has("memory"):
		failures.append("L%d skipped the afterimage" % number)
	if number == 76:
		_check_ferry_required(level, failures)
		if rides != 1:
			failures.append("L76 must carry the cat between the two banks")
	if number in [48, 52, 78] and retained != (3 if number == 52 else 2):
		failures.append("L%d lost a repeated catch" % number)
	if not game.worlds[0].gaps.is_empty() and (not stopped or gaps.size() != game.worlds[0].gaps.size()):
		failures.append("L%d unsafe or skipped bridge" % number)
	if number in range(55, 63):
		_check_ferry_required(level, failures)
		# L59 returns to its first dock and then changes banks.
		var expected := 3 if number == 59 else (2 if number in [60, 62] else 1)
		if rides != expected or gaps.size() != (3 if number == 59 else rides + 1):
			failures.append("L%d incomplete ferry journey" % number)
	if number in [25, 63] and gaps.size() != 2:
		failures.append("L%d must cross two distinct bridges" % number)
	if number in [21, 57, 61, 63] and not launched_from_bridge:
		failures.append("L%d must push a flame onto ice while on a bridge" % number)
	print("LESSON %02d contacts=%d special=%s gaps=%d" % [number, shots, special, gaps.size()])
