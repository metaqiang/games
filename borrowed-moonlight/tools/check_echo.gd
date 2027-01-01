extends SceneTree

## Run from the repository root with a freshly imported, isolated project.
## godot --headless --path borrowed-moonlight/game --script "$PWD/borrowed-moonlight/tools/check_echo.gd"
const Rules := preload("res://scripts/core/puzzle_engine.gd")
const LEVELS := "res://data/levels.json"
const ROUTES := "res://data/routes.json"
const EXPECTED := {49: 19, 50: 20, 53: 22, 54: 28, 75: 19}
enum Mode { PLAY, DISABLE, NO_RELAY }
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr(message)
		_failures += 1


func _shortest(level: Dictionary, mode: Mode) -> int:
	var first := Rules.initial(level)
	if mode == Mode.DISABLE:
		first.worlds[0].echo = -1
	var states: Array[Dictionary] = [first]
	var seen := {Rules.layout_key(first): {Rules.part_id(first): true}}
	var cursor := 0
	while cursor < states.size():
		var state := states[cursor]
		states[cursor] = {}
		cursor += 1
		if Rules.remaining(state) == 0:
			return int(state.steps)
		if mode != Mode.DISABLE and int(state.steps) >= String(level.solution).length():
			continue
		for key: String in Rules.GAME_KEYS:
			var op := Rules.command_for(state, key)
			if op.has("error"):
				continue
			if mode == Mode.NO_RELAY and op.has("echo") and op.echo.via != op.echo.to:
				continue
			var after: Dictionary = op.state
			var group: Dictionary = seen.get_or_add(Rules.layout_key(after), {})
			var id := Rules.part_id(after)
			if not group.has(id):
				group[id] = true
				states.append(after)
	return -1


func _verify_route(level: Dictionary, routes: Dictionary, number: int) -> void:
	var state := Rules.initial(level)
	var cache := {}
	var arrivals := 0
	var label := "L%d " % number
	_check(state.has_relief and state.worlds.size() == (2 if number == 54 else 1), label + "expected a shadow ledge")
	_check(state.worlds[0].echo >= 0 and state.worlds[0].pending == -1, label + "bad echo start")
	_check(Rules.remaining(state) == "".join(level.map).count("1"), label + "fire already cleared")
	for key: String in String(level.solution):
		_check(Rules.advice_from_routes(state, routes, cache) == key, label + "stale hint")
		var op := Rules.command_for(state, key)
		if not op.has("error") and key in ["Q", "E"]:
			_check(op.state.worlds[0].pending == state.worlds[0].pending, label + "turn erased a beat")
			state = op.state
			continue
		if op.has("error") or not op.has("echo"):
			_check(false, label + "failed to play " + key)
			return
		_check(op.echo.d == state.worlds[0].pending, label + "wrong previous direction")
		_check(op.echo.via == Rules.echo_step(state.worlds[0]), label + "prediction mismatch")
		for frame: Dictionary in op.get("auto", {}).get("frames", []):
			for wave: Dictionary in frame.waves:
				if wave.get("echo", false):
					arrivals += 1
		state = op.state
		_check(state.worlds[0].pending == Rules.DIRS.find(key), label + "did not record move")
	_check(arrivals > 0 and Rules.remaining(state) == 0, label + "no echo contact or fire left")


func _run() -> void:
	var levels: Array = JSON.parse_string(FileAccess.get_file_as_string(LEVELS)).levels
	var tables: Array = JSON.parse_string(FileAccess.get_file_as_string(ROUTES))
	for index in levels.size():
		var entry: Dictionary = levels[index]
		var echo := "".join(entry.map).contains("T")
		_check(echo == EXPECTED.has(index + 1), "Echo campaign mismatch L%d" % (index + 1))
		if echo:
			_check(entry.teach == (index == 48), "Only L49 should explain the delay")
	for number: int in EXPECTED:
		var level: Dictionary = levels[number - 1]
		var label := "L%d " % number
		_verify_route(level, tables[number - 1], number)
		var best := _shortest(level, Mode.PLAY)
		_check(best == EXPECTED[number] and best == Rules.movement_cost(level.solution), label + "unexpected cost")
		_check(_shortest(level, Mode.DISABLE) < 0, label + "can win without the echo")
		print(label, "minimum ", best, ", echo required")
		if number == 50:
			_check(_shortest(level, Mode.NO_RELAY) < 0, label + "can bypass portal relay")
	print("ECHO CHECK PASSED" if _failures == 0 else "ECHO FAILURES %d" % _failures)
	quit(0 if _failures == 0 else 1)
