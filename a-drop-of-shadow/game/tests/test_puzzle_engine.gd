extends SceneTree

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
	if levels.size() != 100 or gd.islands.size() != 10 or gd.routes_raw.size() != levels.size():
		printerr("FAIL: Expected 100 levels on 10 islands, got %d" % levels.size())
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
	var passed_solutions: int = 0
	var passed_hints: int = 0
	var failures: Array[String] = []

	_check_blast(levels, failures)
	var moon_test := {"map": ["@BI..1"], "moon": [2]}
	for turns in ["", "Q", "E", "QQ", "EE", "QE"]:
		var result := PuzzleEngine.replay(moon_test, turns + "R")
		var stop := 3 if turns.length() % 2 == 0 else 2
		if result.has("error") or result.state.worlds[0].b != stop or result.state.steps != turns.length() + 1:
			failures.append("Moon ice should alternate between sliding and stopping for " + turns)
	_check_shadow_lessons(levels, failures)
	_check_portal_walks(levels, failures)
	# L32, 出海口. Enter through the north gate and step to its left.
	var inside := PuzzleEngine.replay(levels[31], "DL")
	var north := PuzzleEngine.command_for(inside.state, "U")
	if inside.has("error") or north.get("type") != "drive" or north.from != 24 or north.to != 15 \
			or north.state.layer != 1 or north.state.worlds[1].p != 1 or north.state.worlds[0].gold != 15:
		failures.append("L32 must move the courtyard north from the wall beside its north gate")
	for i in range(levels.size()):
		var lv: Dictionary = levels[i]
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
		var starts := 0
		for direction in PuzzleEngine.DIRS:
			if not PuzzleEngine.command_for(g, direction).has("error"):
				starts += 1
		if starts < 3:
			failures.append("L%02d has just %d legal opening moves" % [i + 1, starts])
		# Holding one key must not bypass a puzzle beyond the introductory push.
		if i != 0:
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
		var solved_via_hint: bool = false
		while guard < 60:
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
			g = op["state"]
			guard += 1
		if solved_via_hint and PuzzleEngine.remaining(g) == 0 and int(g.steps) == paid:
			passed_hints += 1
		else:
			failures.append("L%02d hint replay did not finish in %d steps" % [i + 1, paid])

		# Even when the light hits nothing, a quarter-turn costs one move.
		var g_turn := PuzzleEngine.initial(lv)
		g_turn["steps"] = 7
		var total := 7
		for key in "EQEQQEEE":
			total += 1
			var op := PuzzleEngine.command_for(g_turn, key)
			g_turn = op["state"]
			if int(g_turn["steps"]) != total or bool(op["free_turn"]):
				failures.append("L%02d incorrect turn cost" % (i+1))
	var only_turns: Dictionary = PuzzleEngine.replay(levels[2], "QQQ")["state"]
	if PuzzleEngine.remaining(only_turns) == 0 or int(only_turns["steps"]) != 3:
		failures.append("Level 3 must require more than just turning")
	var flat: Dictionary = PuzzleEngine.command_for(PuzzleEngine.initial(levels[0]), "E")["state"]
	if int(flat["view"]) != 1 or gd.get_optimal_hint(flat, 0) in ["", "done"]:
		failures.append("Missing hint after rotation")

	print("==========================================")
	print("A Drop of Shadow PuzzleEngine Verification:")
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


func _check_portal_walks(levels: Array, failures: Array[String]) -> void:
	# L22: one step into the ring, then one more on the opposite island.
	var start := PuzzleEngine.initial(levels[21])
	var room: Dictionary = start.worlds[0]
	if PuzzleEngine.path_to(room, 23) != "U" or PuzzleEngine.path_to(room, 30) != "UU":
		failures.append("L22 needs distinct click routes to the ring and the far bank")
	var arrival := PuzzleEngine.command_for(start, "U")
	if not arrival.has("warp") or arrival.state.worlds[0].p != 41:
		failures.append("L22 should arrive at ring 41")
		return
	var state: Dictionary = arrival.state
	var back: Variant = PuzzleEngine.path_to(state.worlds[0], 34)
	if back == null or back.length() != 3:
		failures.append("L22 must step off the ring and re-enter it to return")
		return
	for key in back:
		var op := PuzzleEngine.command_for(state, key)
		if op.get("type") != "walk":
			failures.append("Returning through a ring must never push a block")
			return
		state = op.state
	if state.worlds[0].p != 34 or state.pushes != 0:
		failures.append("L22 reverse click route missed the original cell")

	var blocked: Dictionary = PuzzleEngine.initial({"map": ["@O.#B#1"], "rings": [1, 4]}).worlds[0]
	if PuzzleEngine.path_to(blocked, 2) != "RR" or PuzzleEngine.path_to(blocked, 4) != null:
		failures.append("Blocked exit should allow walking across the entrance but never through the crystal")
	var local: Dictionary = PuzzleEngine.initial({"map": ["@O...O.", "......."]}).worlds[0]
	if PuzzleEngine.path_to(local, 6) != "DRRRRRRU":
		failures.append("A local walk should take priority over a portal shortcut")


# A walkthrough alone doesn't catch an easier route bypassing a lesson.
# Search the real puzzle with one kind of water contact disallowed per run.
func _check_shadow_lessons(levels: Array, failures: Array[String]) -> void:
	# These five boards have no lifts or portals, and pushing uphill is
	# forbidden. Ground-level flames therefore cannot cast an early shadow.
	for idx in 5:
		var state := PuzzleEngine.initial(levels[idx])
		var m: Dictionary = state.worlds[0]
		if idx < 4:
			for i in m.c.size():
				if m.c[i] > 0 and m.z[i] > 0:
					failures.append("L%d must leave the first fire shadow for L5" % (idx + 1))
		if idx == 0:
			continue
		var span := 1 if idx == 1 else 2
		var target := int(m.b) + span * int(m.w)
		var visible_pool := false
		var fire_pool := false
		for ray in PuzzleEngine.projections(state):
			if ray.i == m.b and ray.span == span and ray.j == target and not ray.live:
				visible_pool = true
			elif ray.i != m.b and ray.j != target and not ray.live:
				fire_pool = true
		if not visible_pool:
			failures.append("L%d needs an empty water landing %d tiles away" % [idx + 1, span])
		if idx == 4 and not fire_pool:
			failures.append("L5 needs two distinct opening shadows for the player to compare")

	var lessons := {1: ["one"], 3: ["two", "one"], 4: ["meeting"]}
	for idx: int in lessons:
		for contact: String in lessons[idx]:
			if _can_skip_contact(levels[idx], contact):
				failures.append("L%d can skip shadow lesson: %s" % [idx + 1, contact])


func _can_skip_contact(level: Dictionary, contact: String) -> bool:
	var initial := PuzzleEngine.initial(level)
	var queue: Array[Dictionary] = [initial]
	var seen := {PuzzleEngine.layout_key(initial): {PuzzleEngine.part_id(initial): true}}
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
			var skip := false
			if op.has("auto"):
				for wave: Dictionary in op.auto.frames[0].waves:
					if wave.from != room.b or not wave.shadow:
						continue
					var reach := "one" if room.z[room.b] == 1 else "two"
					if reach == contact or (contact == "meeting" and wave.meet != null):
						skip = true
						break
			if skip:
				continue
			if PuzzleEngine.remaining(after) == 0:
				return true
			var bucket: Dictionary = seen.get_or_add(PuzzleEngine.layout_key(after), {})
			var part := PuzzleEngine.part_id(after)
			if not bucket.has(part):
				bucket[part] = true
				queue.append(after)
	return false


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
	var sample := PuzzleEngine.replay(levels[83], "UURURRD")
	var hit := PuzzleEngine.command_for(sample.state, "D")
	if not hit.has("blast") or hit.blast.target != 43 or hit.blast.area.size() != 8 or hit.blast.lowered != [42, 44, 51, 52, 53] or hit.state.worlds[0].z[42] != 1 or hit.state.worlds[0].c[52] != 1:
		failures.append("L84 must leave two one-cube walls and lower the fire unharmed")
	for level in levels:
		if "".join(level.map).contains("X"):
			failures.append("Obsolete obstacle in level %d" % (level.id + 1))
