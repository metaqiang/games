extends SceneTree

## Compare every reachable 1.6.14 input with its replay on the revised boards.
## Run in a disposable project after solve_bombs.gd -- 26 27 51.
const Rules := preload("res://scripts/core/puzzle_engine.gd")
const Store := preload("res://scripts/core/save_store.gd")
const PREVIOUS := {
	25: {
		"map": ["##11###", "#.....#", "..BI.1.", ".@..1.#", "#...###"],
		"relief": ["0000000", "0011100", "0111110", "0110000", "0000000"],
	},
	26: {
		"map": ["#...##I1.", ".@B..#I..", "...##.I..", "...=..1##", "#..##...#", "######..#"],
		"relief": ["022200000", "222220000", "111000000", "000000000", "000000000", "000000000"],
	},
	50: {
		"map": ["..#####11#", "11#####111", "....O#O111", "..B.###11#", ".@..###1##", "#..#######"],
		"relief": ["0000000000", "1100000000", "2220000000", "2222000000", "2222000200", "0220000000"],
		"light": "memory",
	},
}


func _initialize() -> void:
	var levels: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json")).levels
	var routes: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/routes.json"))
	for idx: int in PREVIOUS:
		var prior := {"level": idx, "layout": Store.signature(PREVIOUS[idx]), "moves": "", "single_landing": true}
		if Store.restore(idx, levels[idx], prior).is_empty() or not _compare(PREVIOUS[idx], levels[idx], routes[idx]):
			printerr("Failed to migrate ", levels[idx].name_en)
			quit(1)
			return
	print("DETOUR CHECK PASSED")
	quit()


func _compare(old: Dictionary, level: Dictionary, routes: Dictionary) -> bool:
	# Distinct histories arriving at the same old position may light different
	# tiles on the new layout. Explore the pair and count each old position once.
	var start := Rules.initial(old)
	var revised := Rules.initial(level)
	var queue: Array[Array] = [[start, revised]]
	var visited := {Rules.position_key(start) + "|" + Rules.position_key(revised): true}
	var reverse := {}
	var wins := {}
	var covered := {}
	var cache := {}
	var cursor := 0
	var edges := 0
	while cursor < queue.size():
		var before: Dictionary = queue[cursor][0]
		var after: Dictionary = queue[cursor][1]
		queue[cursor] = []
		cursor += 1
		var key := Rules.position_key(before)
		covered[key] = covered.get(key, true) and not Rules.advice_from_routes(after, routes, cache).is_empty()
		for command: String in Rules.GAME_KEYS:
			var legacy := Rules.command_for(before, command)
			if legacy.has("error"):
				continue
			edges += 1
			var replay := Rules.command_for(after, command)
			var won := Rules.remaining(legacy.state) == 0
			if replay.has("error") or Rules.part_id(legacy.state) != Rules.part_id(replay.state) \
					or won != (Rules.remaining(replay.state) == 0):
				printerr("Old position diverged on ", key, " ", command)
				return false
			if won:
				wins[key] = true
				continue
			var child := Rules.position_key(legacy.state)
			reverse.get_or_add(child, []).append(key)
			var pair := child + "|" + Rules.position_key(replay.state)
			if not visited.has(pair):
				visited[pair] = true
				queue.append([legacy.state, replay.state])

	# The old hint tables had a limited search depth. Find old dead ends from
	# the full graph instead. Revised boards have complete solution tables.
	var pending := wins.keys()
	while not pending.is_empty():
		var next: String = pending.pop_back()
		for parent: String in reverse.get(next, []):
			if not wins.has(parent):
				wins[parent] = true
				pending.append(parent)
	var gained := 0
	for key: String in covered:
		if wins.has(key) and not covered[key]:
			printerr("Lost a playable route from ", key)
			return false
		if not wins.has(key) and covered[key]:
			gained += 1
	print(level.name_en, " old positions ", covered.size(), ", transitions ", edges, ", recoveries ", gained)
	return gained > 0
