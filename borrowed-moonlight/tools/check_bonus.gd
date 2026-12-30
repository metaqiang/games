extends SceneTree

## Exhaustively check the three short demo puzzles with the shipping rules.
## Run from the repository root with:
## godot --headless --path game --script "$PWD/tools/check_bonus.gd"
const Rules := preload("res://scripts/core/puzzle_engine.gd")
const ISLANDS := [1, 5, 6]
const REQUIRED := [3, 1, 2]


func _initialize() -> void:
	var puzzles: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/bonus.json"))
	var book: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	var existing: Array = []
	for level: Dictionary in book.levels:
		existing.append(level.map)
	if puzzles.size() != ISLANDS.size():
		printerr("Expected three demo puzzles")
		quit(1)
		return
	var passed := true
	for i in puzzles.size():
		var level: Dictionary = puzzles[i]
		if int(level.island) != ISLANDS[i] or not level.teach or level.has("id") or level.map in existing:
			printerr("Unexpected or repeated demo layout at index ", i)
			passed = false
			continue
		existing.append(level.map)
		if not _check(level, i):
			printerr("Invalid demo puzzle: ", level.name_en)
			passed = false
	if passed:
		print("BONUS CHECK PASSED")
	quit(0 if passed else 1)


func _uses(op: Dictionary, index: int) -> int:
	match index:
		0:
			return int(op.type == "drive")
		1:
			for frame: Dictionary in op.get("auto", {}).get("frames", []):
				for wave: Dictionary in frame.waves:
					if wave.get("echo", false):
						return 1
		2:
			return int(op.get("ferry", false))
	return 0


func _key(state: Dictionary, count: int) -> String:
	return "%s/%d/%d" % [Rules.layout_key(state), Rules.part_id(state), count]


func _check(level: Dictionary, index: int) -> bool:
	var start: Dictionary = Rules.initial(level)
	var solution: String = level.solution
	var replay: Dictionary = Rules.replay(level, solution)
	if replay.has("error") or Rules.remaining(replay.state) != 0:
		return false
	# No free fires by spinning in place. The echo lesson should also
	# demonstrate both banks going out together on the recorded last push.
	var rotated := start
	for _quarter in 4:
		rotated = Rules.command_for(rotated, "Q").state
		if Rules.remaining(rotated) != Rules.remaining(start):
			return false
	if index == 1:
		var before: Dictionary = Rules.replay(level, solution.left(-1)).state
		if Rules.remaining(before) != Rules.remaining(start):
			return false

	# Count actual wall pushes, water-drop contacts or rides. Preserve
	# distinct histories until the required number is reached, so that
	# alternative solutions cannot hide a bypass behind the same layout.
	var initial := _key(start, 0)
	var queue: Array[Dictionary] = [{"state": start, "count": 0, "key": initial}]
	var parents := {initial: []}
	var finishers := {}
	var head := 0
	var shortest := -1
	while head < queue.size():
		var node: Dictionary = queue[head]
		queue[head] = {}
		head += 1
		for key: String in Rules.GAME_KEYS:
			var op: Dictionary = Rules.command_for(node.state, key)
			if op.has("error"):
				continue
			var count := mini(REQUIRED[index], int(node.count) + _uses(op, index))
			var after: Dictionary = op.state
			if Rules.remaining(after) == 0:
				if count < REQUIRED[index]:
					printerr("Bypassed mechanic with ", count, " uses")
					return false
				if shortest < 0:
					shortest = int(after.steps)
				finishers[node.key] = true
				continue
			var next := _key(after, count)
			if not parents.has(next):
				parents[next] = []
				queue.append({"state": after, "count": count, "key": next})
			parents[next].append(node.key)

	# Every unsolved position should have a continuation without undo.
	var reachable: Array = finishers.keys()
	head = 0
	while head < reachable.size():
		for prior: String in parents[reachable[head]]:
			if not finishers.has(prior):
				finishers[prior] = true
				reachable.append(prior)
		head += 1
	print(level.name_en, " shortest=", shortest, " states=", parents.size(),
			" stranded=", parents.size() - finishers.size())
	return shortest == solution.length() and parents.size() == finishers.size()
