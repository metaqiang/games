extends SceneTree

## From the repository root, use Godot 4.8 with a clean project copy:
## godot --headless --path borrowed-moonlight/game --script "$PWD/borrowed-moonlight/tools/solve_bombs.gd"
## Add -- --write to replace only the targeted solutions and hint tables.
## Pass level numbers after -- to recompute any island, including regular puzzles.
const Rules = preload("res://scripts/core/puzzle_engine.gd")
const TARGETS := [64, 65, 66, 67, 68, 69, 70, 71, 72, 80, 81]
# Zero-based data IDs of chart puzzles 04, 17, 18, 46, 48 and 51. Include
# longer routes after a misleading first push or from an older checkpoint.
const RECOVERY_BOARDS := [3, 25, 26, 45, 47, 50]
const LEVELS := "res://data/levels.json"
const ROUTES := "res://data/routes.json"
const STATE_LIMIT := 100000
# L63's extra fire and two bridge crossings yield 243,365 positions at
# the standard hint horizon. Keep the usual guard on every other board.
const STATE_LIMITS := {62: 260000}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LEVELS))
	var routes: Array = JSON.parse_string(FileAccess.get_file_as_string(ROUTES))
	var args := OS.get_cmdline_user_args()
	var selected: Array = []
	for value in args:
		if value != "--write":
			if not value.is_valid_int() or int(value) < 1 or int(value) > all.levels.size():
				printerr("Expected a level number, got ", value)
				quit(1)
				return
			selected.append(int(value))
	if selected.is_empty():
		selected = TARGETS
	var failed := false
	for n: int in selected:
		var started := Time.get_ticks_msec()
		var level: Dictionary = all.levels[n - 1]
		if n in TARGETS and not "".join(level.map).contains("!"):
			printerr("Missing charge on level ", n)
			failed = true
			continue
		var result := _solve(level, n == 64)
		if result.has("error"):
			printerr("L", n, " ", result.error)
			failed = true
			continue
		# The ordinary hint horizon depends on the saved length. When an edit
		# changes it, regenerate at that depth so a second run is reproducible.
		if args.has("--write") and String(level.solution).length() != result.cost and not "".join(level.map).contains("!"):
			level.solution = result.solution
			result = _solve(level, false)
			if result.has("error"):
				printerr("L", n, " ", result.error)
				failed = true
				continue
		print("L%d %d steps %s | %d starts, %d states, %d hints, %d ms | %s" % [
			n, result.cost, result.solution, result.exits, result.size, result.hints,
			Time.get_ticks_msec() - started, result.effects])
		if args.has("--write"):
			level.solution = result.solution
			routes[n - 1] = result.routes
		elif level.solution != result.solution or not _same_table(result.routes, routes[n - 1]):
			printerr("L%d solution or routes are stale. Run with --write." % n)
			failed = true
	if args.has("--write") and not failed:
		for path in [LEVELS, ROUTES]:
			var output := FileAccess.open(path, FileAccess.WRITE)
			if output == null:
				printerr("Cannot write ", path)
				quit(1)
				return
			var content := JSON.stringify(all, "  ", false) if path == LEVELS else JSON.stringify(routes, "", false)
			if path == LEVELS:
				var whole := RegEx.create_from_string("(?m)^(\\s*(?:\"[^\"]+\": )?-?[0-9]+)\\.0(,?)$")
				content = whole.sub(content, "$1$2", true)
			output.store_line(content)
			output.close()
	quit(1 if failed else 0)


func _same_table(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for key in a:
		if a[key] != b.get(key):
			return false
	return true


func _encode(values: Array) -> String:
	# The native decoder accumulates unsigned deltas in base 32.
	values.sort()
	var text := ""
	var previous := 0
	for value: int in values:
		var delta := value - previous
		while delta >= 32:
			text += Rules.ALPHABET64[(delta & 31) | 32]
			delta >>= 5
		text += Rules.ALPHABET64[delta]
		previous = value
	return text


func _solve(level: Dictionary, must_drop: bool) -> Dictionary:
	var first := Rules.initial(level)
	if Rules.remaining(first) == 0:
		return {"error": "Initially solved"}
	# Capture the entire reachable graph. State identity uses exactly the
	# same geometry and player keys as the in-game hint lookup.
	var bomb_level := int(first.worlds[0].bomb) >= 0
	# Optional ordinary puzzles have a very large number of movable-fire
	# arrangements. Bound their hint coverage, never the bomb proof.
	var horizon := String(level.solution).length() + (2 if level.has("light") else 5)
	var state_limit: int = STATE_LIMITS.get(int(level.id), STATE_LIMIT)
	var depth := PackedInt32Array([0])
	var states: Array[Dictionary] = [first]
	var groups := {Rules.layout_key(first): {Rules.part_id(first): 0}}
	var previous: Array = [[]]
	var goals: Array[int] = []
	var missed_drops: Array[int] = []
	# Keep both location and outcome. Two firing directions against one
	# wall are not a choice if they always remove exactly the same tiles.
	var detonations: Dictionary = {}
	var exits := 0
	var cursor := 0
	while cursor < states.size():
		var game := states[cursor]
		var source := cursor
		cursor += 1
		states[source] = {}
		if Rules.remaining(game) == 0:
			if game.worlds[0].bomb >= 0:
				return {"error": "Can win without detonating the bomb"}
			goals.append(source)
			continue
		if not bomb_level and int(level.id) not in RECOVERY_BOARDS and depth[source] >= horizon:
			continue
		for k in Rules.GAME_KEYS.length():
			var op := Rules.command_for(game, Rules.GAME_KEYS[k])
			if op.has("error"):
				continue
			if source == 0 and k < 4:
				exits += 1
			var after: Dictionary = op.state
			if int(after.steps) != int(game.steps) + 1:
				return {"error": "Expected one step for " + Rules.GAME_KEYS[k]}
			var layout := Rules.layout_key(after)
			var index := Rules.part_id(after)
			var bucket: Dictionary = groups.get_or_add(layout, {})
			if not bucket.has(index):
				if states.size() >= state_limit:
					return {"error": "State limit reached"}
				depth.append(depth[source] + 1)
				bucket[index] = states.size()
				states.append(after)
				previous.append([])
			previous[bucket[index]].append(source * 8 + k)
			if op.has("blast"):
				var blast: Dictionary = op.blast
				var sites: Dictionary = detonations.get_or_add(int(blast.target), {})
				var signature: String = str(blast.lowered) + "/" + str(blast.fires)
				var outcomes: Dictionary = sites.get_or_add(signature, {})
				var arrival: int = depth[source] + 1
				var dst: int = bucket[index]
				outcomes[dst] = mini(arrival, int(outcomes.get(dst, arrival)))
			# In the introductory blast puzzle, every winning route must dislodge
			# the raised crystal, including routes that detonate off-center.
			if must_drop and op.has("blast") and after.worlds[0].b not in op.blast.lowered:
				missed_drops.append(bucket[index])
	if exits < 3 or goals.is_empty():
		return {"error": "No solution or fewer than three opening directions (%d states)" % states.size()}

	# Every legal command, including Q/E, costs one step. Reverse BFS from
	# all solved boards discovers each predecessor by its shortest route.
	var cost := PackedInt32Array()
	cost.resize(states.size())
	cost.fill(-1)
	var choice := PackedInt32Array()
	choice.resize(states.size())
	choice.fill(-1)
	for goal in goals:
		cost[goal] = 0
	cursor = 0
	var order := goals.duplicate()
	while cursor < order.size():
		var dst: int = order[cursor]
		cursor += 1
		for edge: int in previous[dst]:
			var src := edge >> 3
			if cost[src] == -1:
				cost[src] = cost[dst] + 1
				choice[src] = edge & 7
				order.append(src)
	for missed in missed_drops:
		if cost[missed] >= 0:
			return {"error": "Can win without lowering the crystal"}

	if bomb_level:
		var viable: Dictionary = {}
		var earliest: Dictionary = {}
		var impacts: Dictionary = {}
		for center: int in detonations:
			for effect: String in detonations[center]:
				var destinations: Dictionary = detonations[center][effect]
				impacts[effect] = true
				for dst: int in destinations:
					var steps: int = destinations[dst]
					earliest[center] = mini(steps, int(earliest.get(center, steps)))
					if cost[dst] >= 0:
						var total: int = steps + cost[dst]
						viable[center] = mini(total, int(viable.get(center, total)))
		print("L%d blast sites (first reachable step) %s, %d outcomes, winning sites (best total) %s" % [
				int(level.id) + 1, earliest, impacts.size(), viable])
		if int(level.id) + 1 in TARGETS and (earliest.size() < 2 or impacts.size() < 2):
			return {"error": "The charge needs a choice of blast sites with different consequences"}

	# Keep a teaching route only when it still solves in the minimum number
	# of steps. Equally short routes may demonstrate different mechanics.
	var demo := String(level.solution)
	if demo.length() == cost[0]:
		var pos := first
		var selected := {}
		for key: String in demo:
			var op := Rules.command_for(pos, key)
			if op.has("error") or Rules.remaining(pos) == 0:
				break
			var index: int = groups[Rules.layout_key(pos)][Rules.part_id(pos)]
			selected[index] = Rules.GAME_KEYS.find(key)
			pos = op.state
		if Rules.remaining(pos) == 0 and selected.size() == cost[0]:
			for index: int in selected:
				choice[index] = selected[index]

	var routes := {}
	for layout in groups:
		var values := []
		for index: int in groups[layout]:
			var key := choice[groups[layout][index]]
			if key >= 0:
				values.append(index * 8 + key)
		if not values.is_empty():
			var text := _encode(values)
			if Rules.decode_route_table(text) != PackedInt64Array(values):
				return {"error": "Hint round-trip mismatch"}
			routes[layout] = text

	var cache := {}
	var current := first
	var solution := ""
	var effects := PackedStringArray()
	while Rules.remaining(current):
		var key := Rules.advice_from_routes(current, routes, cache)
		if key.length() != 1 or solution.length() >= states.size():
			return {"error": "Incomplete or cyclic hint path"}
		var op := Rules.command_for(current, key)
		if op.has("error"):
			return {"error": "Invalid recommendation"}
		solution += key
		if op.has("blast"):
			effects.append("blast@%d (%d lowered, %d flames)" % [
				op.blast.target, op.blast.lowered.size(), op.blast.fires.size()])
			if current.worlds[0].b in op.blast.lowered:
				effects.append("crystal dropped")
		if op.has("warp"):
			effects.append("warp(%s)" % op.warp.kind)
		if op.has("auto"):
			effects.append("quench(%d)" % op.auto.count)
		current = op.state
	if solution.length() != cost[0] or Rules.movement_cost(solution) != cost[0] or current.steps != cost[0]:
		return {"error": "Step cost mismatch"}
	return {"solution": solution, "cost": cost[0], "routes": routes, "size": states.size(),
		"exits": exits, "hints": order.size() - goals.size(), "effects": ", ".join(effects)}
