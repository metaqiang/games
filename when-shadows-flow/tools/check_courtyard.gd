extends SceneTree

## In an isolated copy of the game, run this file as a Godot --script.
## Remove one interaction at a time, leaving all other inputs and side
## effects unchanged. Search to exhaustion, not only up to the demo length.
const Rules := preload("res://scripts/core/puzzle_engine.gd")
enum Omit { RELAY, SCOOP_BLUE, BRIDGE, SCOOP_RED, REVERSE, DROP, CROSS, FERRY }
const CASES := {
	18: [Omit.RELAY],
	19: [Omit.SCOOP_BLUE, Omit.BRIDGE],
	20: [Omit.SCOOP_RED, Omit.REVERSE, Omit.DROP],
	22: [Omit.CROSS],
	23: [Omit.FERRY],
	25: [Omit.CROSS, Omit.RELAY]
}
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _skip(op: Dictionary, mode: int) -> bool:
	match mode:
		Omit.RELAY:
			for frame: Dictionary in op.get("auto", {}).get("frames", []):
				for wave: Dictionary in frame.waves:
					if wave.to == -1:
						return true
		Omit.BRIDGE:
			# Remove the option to put out all three flames in a single wave.
			return op.get("auto", {}).get("count", 0) == 3
		Omit.CROSS:
			return op.type == "leave" and Rules.remaining(op.state) > 0
		Omit.FERRY:
			return op.get("warp", {}).get("kind", "") == "gold"
	for move: Dictionary in op.moves:
		if mode in [Omit.SCOOP_BLUE, Omit.SCOOP_RED] and op.get("scoop", false) and move.l == 0 and move.tl == 1:
			return move.kind == ("blue" if mode == Omit.SCOOP_BLUE else "red")
		if mode == Omit.REVERSE and move.kind == "blue" and move.l == 1 and op.d == 1:
			return true
		if mode == Omit.DROP and move.kind == "blue" and move.l == 1 and move.tl == 0 and move.get("stack", false):
			return true
	return false


func _alternate_cost(level: Dictionary, mode: int) -> int:
	var first := Rules.initial(level)
	var queue: Array[Dictionary] = [first]
	var seen := {Rules.layout_key(first): {Rules.part_id(first): true}}
	var head := 0
	# A flat courtyard has no cast shadows. Rotating it only renames the
	# same four world directions, all of which we already explore.
	var commands := Rules.GAME_KEYS if first.has_relief else Rules.DIRS
	while head < queue.size():
		var state := queue[head]
		queue[head] = {}
		head += 1
		for command: String in commands:
			var op := Rules.command_for(state, command)
			if op.has("error") or _skip(op, mode):
				continue
			var next: Dictionary = op.state
			if Rules.remaining(next) == 0:
				return int(next.steps)
			var bucket: Dictionary = seen.get_or_add(Rules.layout_key(next), {})
			var part := Rules.part_id(next)
			if not bucket.has(part):
				bucket[part] = true
				queue.append(next)
	return -1


func _run() -> void:
	var levels: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json")).levels
	for number: int in CASES:
		var level: Dictionary = levels[number - 1]
		var demo := Rules.replay(level, level.solution)
		if demo.has("error") or Rules.remaining(demo.state) != 0:
			printerr("L", number, " demo failed")
			failures += 1
			continue
		for mode: int in CASES[number]:
			var alternative := _alternate_cost(level, mode)
			# Sliding the courtyard at a gate's shoulder opens longer solutions
			# on L18 and L20. The intended routes should still be cheaper.
			var expected: int = {Omit.BRIDGE: 19, Omit.DROP: 22, Omit.REVERSE: 22}.get(mode, -1)
			if number == 18 and mode == Omit.RELAY:
				expected = 18
			print("L", number, " without ", Omit.keys()[mode], " minimum ", alternative)
			if alternative != expected or (alternative >= 0 and alternative <= String(level.solution).length()):
				failures += 1
	# Different plans lead to the same outcome: take the crystal back
	# through the bottom gate, or unload it and drive the courtyard away.
	var cargo: Dictionary = levels[21]
	for route: String in ["LULDDRRDLDLU", "LULDRRDLULULRR", "LULDDULLRDDDRU"]:
		var result := Rules.replay(cargo, route)
		if result.has("error") or Rules.remaining(result.state) != 0 or result.state.steps != route.length():
			printerr("L22 lost route ", route)
			failures += 1
	print("COURTYARD CHECK PASSED" if failures == 0 else "COURTYARD FAILURES %d" % failures)
	quit(0 if failures == 0 else 1)
