extends SceneTree

## Full six-action BFS in the production engine. No depth cap or hint lookup.
const Rules = preload("res://scripts/core/puzzle_engine.gd")


func _init() -> void:
	var book: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	var ok: bool = true
	for index: String in OS.get_cmdline_user_args():
		var level: Dictionary = book.levels[int(index) - 1]
		var start_ms: int = Time.get_ticks_msec()
		var solution: Dictionary = _solve(level)
		if solution.is_empty():
			printerr("L", index, " unsolved")
			ok = false
			continue
		var route: String = solution.route
		var demo: String = level.solution
		print("L%02d  %2d steps  %d turns  %5d positions  %5d ms  %s%s" % [
			int(index), route.length(), solution.turns, solution.expanded,
			Time.get_ticks_msec() - start_ms, route, "  DEMO=" + demo if route != demo else ""])
		var output: FileAccess = FileAccess.open("res://proof_" + index + ".json", FileAccess.WRITE)
		output.store_string(JSON.stringify(solution))
		output.close()
	quit(0 if ok else 1)


func _turns(route: String) -> int:
	return route.count("Q") + route.count("E")


func _identity(state: Dictionary) -> String:
	# The native identifiers encode every moving piece, the side of each door,
	# cat, phase, trace, echo, blast terrain and player heading. Wet/normal
	# floor has identical future moves. Keep bridges explicit for safety.
	return Rules.layout_key(state) + "/" + str(Rules.part_id(state)) + "/" + str(state.worlds[0].bridge)


func _solve(level: Dictionary) -> Dictionary:
	var start: Dictionary = Rules.initial(level)
	var first: String = _identity(start)
	var frontier: Dictionary = {first: {"state":start, "route":"", "turns":0}}
	var visited: Dictionary = {}
	var expanded: int = 0
	while not frontier.is_empty():
		# Mark a layer only when complete, so cheaper turn counts from
		# equal-length paths can still propagate to all descendants.
		for id: String in frontier:
			visited[id] = true
		var pending: Dictionary = {}
		var best: String = ""
		var turns: int = 2147483647
		for node: Dictionary in frontier.values():
			expanded += 1
			for key: String in Rules.GAME_KEYS:
				var action: Dictionary = Rules.command_for(node.state, key)
				if action.has("error"):
					continue
				var after: Dictionary = action.state
				var n: int = node.turns + int(key in "QE")
				if Rules.remaining(after) == 0:
					if n < turns:
						best = node.route + key
						turns = n
					continue
				if not best.is_empty():
					continue
				var id: String = _identity(after)
				if not visited.has(id) and (not pending.has(id) or n < pending[id].turns):
					pending[id] = {"state":after, "route":node.route + key, "turns":n}
		if not best.is_empty():
			# Keep a teaching replay when it is optimal on both counts.
			var demo: String = level.solution
			if demo.length() == best.length() and _turns(demo) == turns:
				var end: Dictionary = Rules.replay(level, demo)
				if not end.has("error") and Rules.remaining(end.state) == 0:
					best = demo
			return {"route":best, "turns":turns, "expanded":expanded}
		frontier = pending
	return {}
