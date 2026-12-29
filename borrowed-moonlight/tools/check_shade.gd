extends SceneTree

## The miniature receives at its center. Doorways control travel only.
## Check legacy shutters, surface height, and the actual campaign independently.
const Rules := preload("res://scripts/core/puzzle_engine.gd")
var failures: int = 0


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr(message)


func _court() -> void:
	for mode: String in ["window", "shade", "catch", ""]:
		for door: String in Rules.DIRS:
			var label: String = mode + " " + door
			var board: Dictionary = {"map": [".B.", ".G.", ".1.", ".@."],
					"inside": ["...", "...", "..."], "door": door, "light": mode,
					"relief": ["020", "000", "000", "000"]}
			var high: Dictionary = Rules.initial(board)
			_expect(Rules.remaining(high) == 0 and Rules.window_rays(high).is_empty(),
					"Low rim intercepted a passing beam " + label)
			board.map = [".B.", "...", ".G.", ".@."]
			board.inside = [".1.", "...", "..."]
			var sill: Dictionary = Rules.initial(board)
			var rays: Array[Dictionary] = Rules.window_rays(sill)
			_expect(Rules.remaining(sill) == 1 and rays.size() == 1 and rays[0].dst == 4,
					"A flame outside the center received light " + label)
			board.inside = [".1.", ".1.", "..."]
			_expect(Rules.remaining(Rules.initial(board)) == 0, "Sill hid the center " + label)
			board.inside = ["...", ".B.", "..."]
			board.map = [".1.", "...", ".G.", ".@."]
			_expect(Rules.remaining(Rules.initial(board)) == 0, "Fire missed the crystal " + label)
	# The five-row room from Moving Base Station, with a loaded doorway.
	var station: Dictionary = {"map": ["##.B.##", "#..@.##", "#..G.##", "#..111#", "#..11##"],
			"inside": [".1.", "11.", "11.", "...", "..."], "door": "DU",
			"relief": ["0002000", "0000000", "0000000", "0000000", "0000000"]}
	var result: Dictionary = Rules.initial(station)
	_expect(result.worlds[1].c[7] <= 0 and Rules.remaining(result) == 5,
			"Moving Base Station must quench the connected five inside, starting in the center")


# The miniature has no extra storey. A one-storey block on precisely
# the same tile does, and must intercept the ray at its top.
func _heights() -> void:
	for water: bool in [true, false]:
		var state := Rules.initial({"map": ["@B" if water else "@1", "..", ".."],
				"relief": ["02", "00", "00"]})
		var room: Dictionary = state.worlds[0]
		var far := Rules.projections(state)
		_expect(far.size() == 1 and far[0].j == 5 and not far[0].live, "Empty air caught a beam")
		if water:
			room.c[3] = 1
		else:
			room.b = 3
		var roof := Rules.projections(state)
		_expect(roof.size() == 1 and roof[0].j == 3 and roof[0].get("top_hit", false)
				and Rules.pulse(state).count == 1, "Raised receiver missed the first ray")
		room.z[1] = 3
		var through := Rules.projections(state)
		_expect(Rules.pulse(state).count == 0 and not through.any(func(ray: Dictionary) -> bool:
			return ray.i == 1 and ray.j == 3), "A receiver below the beam triggered")


func _initialize() -> void:
	_court()
	_heights()
	var levels: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json")).levels
	for level: Dictionary in levels:
		var number: int = int(level.id) + 1
		var label: String = "L%d " % number
		var start: Dictionary = Rules.initial(level)
		var count: int = ("".join(level.map) + "".join(level.get("inside", []))).count("1")
		_expect(count == Rules.remaining(start), label + "lost a flame before the first move")
		_expect(level.get("light", "") not in ["shade", "catch"], label + "still uses shutters")
		if number < 46:
			_expect(level.get("light", "") != "memory", label + "unexpected retained light")
		if number == 19:
			_expect(start.worlds[0].bridge < 0, "The first bridge must be made by the player")
		var exits: int = 0
		for key: String in Rules.DIRS:
			if not Rules.command_for(start, key).has("error"):
				exits += 1
		_expect(exits >= 3, label + "fewer than three opening moves")
		var check: Dictionary = start
		for turn: int in 4:
			var op: Dictionary = Rules.command_for(check, "Q")
			if op.has("error"):
				break
			check = op.state
			_expect(Rules.remaining(check) == count, label + "rotation alone removed a flame")
	if failures == 0:
		print("SHADE CHECK PASSED")
	quit(1 if failures else 0)
