extends SceneTree

## Fixed-seed, reproducible play probes using the production engine and screen
## controls. A bump consumes a key press. No solver look-ahead or undo.
const Rules = preload("res://scripts/core/puzzle_engine.gd")
const SAMPLES := 256
const PRESSES := 96
const SEED := 241206
var rng := RandomNumberGenerator.new()
var graph: Dictionary
var failures := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var source := args[0] if not args.is_empty() else "res://data/levels.json"
	var levels: Array = JSON.parse_string(FileAccess.get_file_as_string(source)).levels
	print("level,steps,rotations,pushes,changes,pattern_wins,random_wins,random_runs")
	var previous := 0
	for level: Dictionary in levels:
		var cost := String(level.solution).length()
		if int(level.id) % 5 != 0 and cost <= previous:
			printerr("Check stage order on ", int(level.id) + 1)
			failures += 1
		previous = cost
		_probe(level)
	if failures == 0:
		print("DIFFICULTY CHECK PASSED")
	quit(1 if failures else 0)

func _probe(level: Dictionary) -> void:
	var start := Rules.initial(level)
	var state := start
	var seq: String = level.solution
	var last := ""
	var changes := 0
	var pushes := 0
	for key in seq:
		var op := Rules.command_for(state, key)
		if op.has("error") or Rules.remaining(state) == 0:
			printerr("Broken replay ", level.name_zh)
			failures += 1
			return
		if not op.moves.is_empty() or op.type == "drive":
			pushes += 1
			var action := str(op.moves[0].kind if not op.moves.is_empty() else "drive") + key
			if last != action:
				changes += 1
			last = action
		state = op.state
	if Rules.remaining(state) > 0:
		failures += 1
	# Cache only outgoing edges reached by these probes. Repeated inputs must
	# change direction after a camera turn, exactly as they would on a keyboard.
	graph = {}
	var patterns := 0
	for k in Rules.GAME_KEYS:
		if _wins(start, k):
			patterns += 1
		for m in Rules.GAME_KEYS:
			if m != k and _wins(start, k + m):
				patterns += 1
			for n in Rules.GAME_KEYS:
				if (k != m or k != n) and _wins(start, k + m + n):
					patterns += 1
	var number := int(level.id) + 1
	rng.seed = SEED + number
	var won := 0
	for trial in SAMPLES:
		if _wins(start, ""):
			won += 1
	print("%02d,%d,%d,%d,%d,%d,%d,%d" % [number, seq.length(), seq.count("E") + seq.count("Q"), pushes, changes, patterns, won, SAMPLES])
	if patterns > 0 and number > 1:
		printerr("Check repeated keys on ", number)
		failures += 1

func _wins(start: Dictionary, pattern: String) -> bool:
	var state := start
	var node := "start"
	for t in PRESSES:
		var key: String = Rules.GAME_KEYS[rng.randi_range(0, 5)] if pattern.is_empty() else pattern[t % pattern.length()]
		var edge := node + key
		if not graph.has(edge):
			var op := Rules.command_for(state, Rules.screen_to_world_key(state, key))
			if op.has("error"):
				graph[edge] = []
			else:
				var dest: Dictionary = op.state
				graph[edge] = [dest, Rules.layout_key(dest) + str(Rules.part_id(dest)), Rules.remaining(dest) == 0]
		var record: Array = graph[edge]
		if not record.is_empty():
			if record[2]:
				return true
			state = record[0]
			node = record[1]
	return false
