extends SceneTree

## Run from the repository root with a freshly imported, isolated project.
## godot --headless --path when-shadows-flow/game --script "$PWD/when-shadows-flow/tools/check_echo.gd"
## All four rooms are flat. Turning costs a step but changes no echo,
## flame or floor on these boards, so a shortest route needs no turns.
const Rules := preload("res://scripts/core/puzzle_engine.gd")
const LEVELS := "res://data/levels.json"
const ROUTES := "res://data/routes.json"
const EXPECTED := [9, 10, 12, 13]
enum Mode { PLAY, DISABLE, SYNCHRONOUS, NO_WAIT, NO_RELAY, NO_CATCH }
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr(message)
		_failures += 1


func _is_catch(op: Dictionary) -> bool:
	# Only count a moving fire and a moving droplet reaching the same cell
	# along different axes on a single command.
	if op.type != "slide" or op.echo.from == op.echo.to or op.echo.to != op.to:
		return false
	if int(op.echo.d) < 0 or int(op.echo.d) % 2 == int(op.d) % 2:
		return false
	for frame: Dictionary in op.get("auto", {}).get("frames", []):
		for wave: Dictionary in frame.waves:
			if wave.get("echo", false) and wave.to == op.to:
				return true
	return false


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
		for key: String in Rules.DIRS:
			var before := state
			if mode == Mode.SYNCHRONOUS:
				# Change only the stored direction, before the standard step.
				before = Rules.copy_state(state)
				before.worlds[0].pending = Rules.DIRS.find(key)
			var op := Rules.command_for(before, key)
			if op.has("error"):
				continue
			if mode == Mode.NO_WAIT and int(op.echo.d) >= 0 and op.echo.from == op.echo.to:
				continue
			if mode == Mode.NO_RELAY and op.echo.via != op.echo.to:
				continue
			if mode == Mode.NO_CATCH and _is_catch(op):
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
	var last := {}
	var label := "L%d " % number
	_check(not state.has_relief and state.worlds.size() == 1, label + "expected flat island")
	_check(state.worlds[0].echo >= 0 and state.worlds[0].pending == -1, label + "bad echo start")
	_check(Rules.remaining(state) == "".join(level.map).count("1"), label + "fire already cleared")
	for key: String in String(level.solution):
		_check(Rules.advice_from_routes(state, routes, cache) == key, label + "stale hint")
		var op := Rules.command_for(state, key)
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
		last = op
	_check(arrivals > 0 and Rules.remaining(state) == 0, label + "no echo contact or fire left")
	if number == 30:
		_check(_is_catch(last), label + "expected a cross-direction catch on the last beat")


func _run() -> void:
	var levels: Array = JSON.parse_string(FileAccess.get_file_as_string(LEVELS)).levels
	var tables: Array = JSON.parse_string(FileAccess.get_file_as_string(ROUTES))
	for number in range(27, 31):
		var level: Dictionary = levels[number - 1]
		var label := "L%d " % number
		_verify_route(level, tables[number - 1], number)
		var best := _shortest(level, Mode.PLAY)
		_check(best == EXPECTED[number - 27] and best == Rules.movement_cost(level.solution), label + "unexpected cost")
		_check(_shortest(level, Mode.DISABLE) < 0, label + "can win without the echo")
		print(label, "minimum ", best, ", echo required")
		match number:
			28:
				_check(_shortest(level, Mode.NO_WAIT) < 0, label + "can skip the blocked beat")
			29:
				_check(_shortest(level, Mode.NO_RELAY) < 0, label + "can bypass portal relay")
			30:
				var sync := _shortest(level, Mode.SYNCHRONOUS)
				var no_catch := _shortest(level, Mode.NO_CATCH)
				print(label, "synchronous minimum ", sync, ", without cross-direction catch ", no_catch)
				_check(sync < 0 or sync > best, label + "one-beat delay gives no advantage")
				_check(no_catch < 0 or no_catch > best, label + "optimal route skips the catch")
	print("ECHO CHECK PASSED" if _failures == 0 else "ECHO FAILURES %d" % _failures)
	quit(0 if _failures == 0 else 1)
