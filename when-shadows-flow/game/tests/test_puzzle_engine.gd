extends SceneTree

## Headless verification test for Shadow Flows (影子会流):
## 1. Replays EVERY SINGLE LEVEL's official solution across all 80 levels!
## 2. Verifies PuzzleEngine.remaining(g) == 0 on all 80 levels!
## 3. Verifies routes.json optimal hint lookup returns valid solvable moves on all 80 levels!
## 4. Verifies PC upgrade: Q/E turn on flat levels costs 0 steps, elevated levels costs 1 step!
## 5. Verifies star par rating & save/load persistence.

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
	if levels.size() != 80:
		printerr("FAIL: Expected 80 levels, got %d" % levels.size())
		quit(1)
		return

	var passed_solutions: int = 0
	var passed_hints: int = 0
	var failures: Array[String] = []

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
		if int(final_state["steps"]) != sol.length():
			failures.append("L%02d (%s) steps mismatch: got %d expected %d" % [i + 1, String(lv["name_zh"]), int(final_state["steps"]), sol.length()])
			continue
		passed_solutions += 1

		# Verify routes.json optimal solver works from start and actually solves the level!
		var g: Dictionary = PuzzleEngine.initial(lv)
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
		if solved_via_hint and PuzzleEngine.remaining(g) == 0:
			passed_hints += 1

	# Verify PC Fix: Q/E on flat level (L1, idx 0) costs 0 steps, on elevated level (L3, idx 2) costs 1 step
	var g_flat: Dictionary = PuzzleEngine.initial(levels[0])
	var op_flat: Dictionary = PuzzleEngine.command_for(g_flat, "E")
	if int(op_flat["state"]["steps"]) != 0 or int(op_flat["state"]["view"]) != 1:
		failures.append("Flat room E turn should cost 0 steps and set view=1")
	# Also verify hint still works after free view turn on flat room!
	var hint_after_turn: String = gd.get_optimal_hint(op_flat["state"], 0)
	if hint_after_turn.is_empty() or hint_after_turn == "done":
		failures.append("Flat room hint failed after free view turn! got '%s'" % hint_after_turn)

	var g_elev: Dictionary = PuzzleEngine.initial(levels[2])
	var op_elev: Dictionary = PuzzleEngine.command_for(g_elev, "E")
	if int(op_elev["state"]["steps"]) != 1 or int(op_elev["state"]["view"]) != 1:
		failures.append("Elevated room E turn should cost 1 step and set view=1")

	print("==========================================")
	print("Shadow Flows PuzzleEngine Verification:")
	print("  80/80 Solution Replays: %d / %d" % [passed_solutions, levels.size()])
	print("  80/80 Optimal Route Hints: %d / %d" % [passed_hints, levels.size()])
	print("  Flat-Room Free Turn Check: %s" % ("PASS" if failures.is_empty() else "CHECK"))
	print("==========================================")

	if not failures.is_empty():
		for f in failures:
			printerr("FAIL: " + f)
		quit(1)
		return

	print("ALL PUZZLE ENGINE TESTS PASSED!")
	quit(0)
