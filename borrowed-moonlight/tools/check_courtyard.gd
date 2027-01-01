extends SceneTree

## Try every sequence up to the demonstrated cost after removing one
## interaction. Exhaust the small moving-room lessons even beyond the
## demo depth.
const Rules := preload("res://scripts/core/puzzle_engine.gd")
enum Omit { ENTER, WINDOW, DRIVE, MOVE_ROOM, SCOOP, EXTERIOR_PUSH, FERRY, MEMORY, CROSS, SHADOW, BRAKE, LOAD, UNLOAD, MIRROR }
const CASES := {
	10: [Omit.EXTERIOR_PUSH], 11: [Omit.WINDOW, Omit.ENTER], 12: [Omit.WINDOW, Omit.DRIVE],
	13: [Omit.WINDOW, Omit.LOAD, Omit.UNLOAD], 14: [Omit.WINDOW, Omit.MOVE_ROOM], 15: [Omit.WINDOW, Omit.MOVE_ROOM, Omit.LOAD],
	16: [Omit.WINDOW, Omit.DRIVE, Omit.UNLOAD], 17: [Omit.WINDOW], 18: [Omit.WINDOW, Omit.SCOOP, Omit.DRIVE],
	37: [Omit.MIRROR, Omit.SHADOW], 38: [Omit.SCOOP, Omit.MIRROR], 42: [Omit.WINDOW], 43: [Omit.FERRY, Omit.MIRROR],
	19: [Omit.CROSS], 20: [Omit.CROSS], 22: [Omit.CROSS, Omit.SHADOW], 25: [Omit.CROSS], 27: [Omit.CROSS],
	33: [Omit.CROSS], 39: [Omit.CROSS], 41: [Omit.CROSS], 65: [Omit.CROSS], 67: [Omit.CROSS],
	46: [Omit.MEMORY], 47: [Omit.MEMORY, Omit.CROSS], 48: [Omit.MEMORY],
	51: [Omit.MEMORY], 52: [Omit.MEMORY], 53: [Omit.SHADOW], 54: [Omit.MEMORY, Omit.SHADOW],
	55: [Omit.CROSS], 56: [Omit.CROSS], 57: [Omit.CROSS], 58: [Omit.CROSS],
	59: [Omit.CROSS], 60: [Omit.CROSS], 61: [Omit.CROSS], 62: [Omit.CROSS], 63: [Omit.CROSS],
	73: [Omit.BRAKE], 74: [Omit.CROSS, Omit.BRAKE]
}
# Run separately with -- --finale. These larger boards combine mechanics
# and we want to rule out longer detours, not just shorter solutions.
const FINALE := {76: [Omit.CROSS], 77: [Omit.WINDOW, Omit.ENTER, Omit.BRAKE], 78: [Omit.MEMORY]}
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _skip(op: Dictionary, mode: int) -> bool:
	match mode:
		Omit.LOAD:
			return op.type == "load"
		Omit.UNLOAD:
			return op.type == "unload"
		Omit.ENTER:
			return op.type == "enter"
		Omit.MOVE_ROOM:
			for move: Dictionary in op.moves:
				if move.kind == "gold":
					return true
		Omit.SCOOP:
			return op.get("scoop", false)
		Omit.EXTERIOR_PUSH:
			return op.type == "slide" and not op.moves.is_empty() and op.moves[0].kind == "red" and op.moves[0].l == 0
		Omit.CROSS:
			var room: Dictionary = op.state.worlds[0]
			return room.gaps.has(room.p)
		Omit.DRIVE:
			return op.type == "drive"
		Omit.FERRY:
			return op.get("warp", {}).get("kind", "") == "gold"
	for frame: Dictionary in op.get("auto", {}).get("frames", []):
		for wave: Dictionary in frame.waves:
			if mode == Omit.MIRROR and wave.get("mirror", false):
				return true
			if (mode == Omit.SHADOW and wave.shadow) or wave.get("special", "") == Omit.keys()[mode].to_lower():
				return true
	return false


func _alternate_cost(level: Dictionary, mode: int) -> int:
	var first := Rules.initial(level)
	# Force ordinary slippery ice and exhaust the moon-ice lesson. Its
	# normal solution is short, but an old 24-step detour missed the brake.
	if mode == Omit.BRAKE:
		first.worlds[0].moon = []
	var queue: Array[Dictionary] = [first]
	var seen := {Rules.layout_key(first): {Rules.part_id(first): true}}
	var head := 0
	var commands := Rules.GAME_KEYS
	var exhaustive := FINALE.has(int(level.id) + 1) or int(level.id) + 1 in [10, 11, 14, 17, 19, 20, 22, 25, 27, 33, 37, 39, 41, 46, 47, 65, 67, 73, 74]
	while head < queue.size():
		var state := queue[head]
		queue[head] = {}
		head += 1
		if not exhaustive and state.steps >= String(level.solution).length():
			continue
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
	# Full campaign search is opt-in to keep the everyday courtyard check fast.
	if "--no-shadow" in OS.get_cmdline_user_args():
		for n in range(1, levels.size()):
			var shortest := _alternate_cost(levels[n], Omit.SHADOW)
			if shortest >= 0:
				printerr("L", n + 1, " bypasses shadows in ", shortest, " steps")
				failures += 1
		print("SHADOW CHECK PASSED 80/80" if failures == 0 else "SHADOW BYPASSES %d" % failures)
		quit(0 if failures == 0 else 1)
		return
	var cases: Dictionary = FINALE if "--finale" in OS.get_cmdline_user_args() else CASES
	for number: int in cases:
		var level: Dictionary = levels[number - 1]
		var demo := Rules.replay(level, level.solution)
		if demo.has("error") or Rules.remaining(demo.state) != 0:
			printerr("L", number, " demo failed")
			failures += 1
			continue
		for mode: int in cases[number]:
			var alternative := _alternate_cost(level, mode)
			print("L", number, " without ", Omit.keys()[mode], " bypass cost: ", alternative)
			if alternative >= 0:
				failures += 1
	print("COURTYARD CHECK PASSED" if failures == 0 else "COURTYARD FAILURES %d" % failures)
	quit(0 if failures == 0 else 1)
