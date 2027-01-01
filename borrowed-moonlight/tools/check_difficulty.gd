extends SceneTree

## Fixed-seed, reproducible play probes using the production engine and screen
## controls. A bump consumes a key press. No solver look-ahead or undo.
const Rules = preload("res://scripts/core/puzzle_engine.gd")
const SAMPLES := 1024
const PRESSES := 96
const SEED := 241206
const PER_ISLAND := 9
const COPY_FIELDS := ["name_zh", "name_en", "cue_zh", "cue_en", "nudge_zh", "nudge_en", "hint_zh", "hint_en"]
var rng := RandomNumberGenerator.new()
var graph: Dictionary
var failures := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var far := args.has("--moonrise")
	if far:
		args.remove_at(args.find("--moonrise"))
	var source := args[0] if not args.is_empty() else "res://data/levels.json"
	var book: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(source))
	var levels: Array = book.levels
	if book.islands.size() != 9 or levels.size() != book.islands.size() * PER_ISLAND:
		printerr("Expected nine islands of nine puzzles each")
		quit(1)
		return
	var seen := {}
	var costs: Array[int] = []
	print("level,steps,rotations,pushes,changes,pattern_wins,random_wins,random_runs")
	for i in levels.size():
		var level: Dictionary = levels[i]
		if int(level.id) != i or int(level.island) != floori(float(i) / PER_ISLAND):
			_fail(i + 1, "Invalid display order")
		for field: String in COPY_FIELDS:
			var content := String(level.get(field, "")).strip_edges()
			if content.is_empty() or seen.has(field + content):
				_fail(i + 1, "Missing or reused " + field)
			seen[field + content] = true
		var board := _geometry(level)
		if seen.has(board):
			_fail(i + 1, "Repeated geometry from L%d" % seen[board])
		seen[board] = i + 1
		if far:
			continue

		# Compare groups of three. A branch may offer a shorter spatial
		# puzzle, and the fourth lesson removes walking to isolate height.
		var cost := String(level.solution).length()
		costs.append(cost)
		if costs.size() == PER_ISLAND:
			var early: int = costs[0] + costs[1] + costs[2]
			var middle: int = costs[3] + costs[4] + costs[5]
			var final: int = costs[6] + costs[7] + costs[8]
			if not (early < middle and middle < final and costs[8] == costs.max()):
				_fail(i + 1, "Island must build toward its longest challenge")
			costs.clear()
		var terrain := "".join(level.map) + "".join(level.get("inside", []))
		if (i < 9 or int(level.island) == 2) and terrain.contains("G") or i < 5 and terrain.contains("I") or i < 27 and terrain.contains("O") \
				or i < 18 and terrain.contains("=") or i < 54 and level.get("light") == "ferry":
			_fail(i + 1, "Mechanic appeared before its island")
		if terrain.contains("M") and not level.get("moon", []).is_empty():
			_fail(i + 1, "Keep moon ice separate from mirror puzzles")
		# Stable data IDs. Both ice branches can be a player's first slide.
		# Introduce moving through the rings before aiming light through them.
		var teaching := i + 1 in [1, 2, 3, 4, 6, 7, 8, 10, 11, 12, 19, 28, 32, 37, 46, 49, 55, 64, 73]
		if bool(level.get("teach", false)) != teaching:
			_fail(i + 1, "Unexpected teaching caption or missing new rule")
		if i < 2 and ("Q" in level.solution or "E" in level.solution):
			_fail(i + 1, "Opening solution must work before the turn lesson")
		if i == 2 and _can_skip(level, "turn"):
			_fail(i + 1, "The first rotation lesson must actually require turning")
		if i == 7:
			_check_parallel_circuits(level)
		if i == 25:
			_check_recovery(level, "RU", "RUQQLULDLDRRQQ")
			_check_recovery(level, "REEU", "RULULDLDRRQQ")
		if i == 26:
			var bridge := Rules.replay(level, "R")
			if bridge.has("error") or Rules.remaining(bridge.state) != 2 or bridge.state.worlds[0].bridge < 0:
				_fail(i + 1, "First push must put out one flame and open the return bridge")
			_check_recovery(level, "RDDRRRURURRUL", "DDLLDDRULLLLUURQ")
		if i == 50:
			_check_recovery(level, "RQU", "RRURLULLQDDRDLDLUU")
		if i + 1 in [6, 23, 48]:
			if _can_skip(level, "blue"):
				_fail(i + 1, "A shortest route can bypass the crystal slide")
		if i + 1 in [7, 21, 23, 24, 27, 41, 47, 53, 57, 61, 63] and _can_skip(level, "red"):
			_fail(i + 1, "A shortest route can bypass the fire slide")
		_probe(level)
	if far:
		var pairs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/moonrise.json"))
		var voyage: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/voyage.json"))
		for offset: int in voyage.ids.size():
			var key := str(int(voyage.ids[offset]))
			var board := _geometry(pairs[key])
			var number := levels.size() + offset + 1
			if seen.has(board):
				_fail(number, "Outer island repeats another geometry")
			seen[board] = number
			_probe(pairs[key], number)
	if failures == 0:
		print("DIFFICULTY CHECK PASSED")
	quit(1 if failures else 0)


func _fail(number: int, message: String) -> void:
	printerr("L%d %s" % [number, message])
	failures += 1


# These detours used to leave a stranded flame. Replay a known recovery
# from each one, including the long walk back around the left bank.
func _check_parallel_circuits(level: Dictionary) -> void:
	var detours := {
		"ULEL": "DDLDLULULUURQ",
		"UUQLL": "RRDLLDLE",
		"ULLLD": "URRRULLLLLLDDRDDRQULULUURRRRDDDLE",
	}
	for approach: String in detours:
		_check_recovery(level, approach, detours[approach])


func _check_recovery(level: Dictionary, approach: String, continuation: String) -> void:
	var opening := Rules.replay(level, approach)
	var finish := Rules.replay(level, approach + continuation)
	if opening.has("error") or Rules.remaining(opening.state) == 0 \
			or finish.has("error") or Rules.remaining(finish.state) != 0:
		_fail(int(level.id) + 1, "Lost the recovery after " + approach)


# Compare each pair of boards under the eight rotations/reflections of the
# grid. Changing the name or moving only the cat does not make a new layout.
func _geometry(level: Dictionary) -> String:
	var forms := PackedStringArray()
	for transform in 8:
		var form := ""
		for layer in (2 if level.has("inside") else 1):
			var rows: Array = level.map if layer == 0 else level.inside
			var width := String(rows[0]).length()
			var height := rows.size()
			var tiles := PackedStringArray()
			tiles.resize(width * height)
			for y in height:
				for x in width:
					var u := width - 1 - x if transform & 1 else x
					var v := height - 1 - y if transform & 2 else y
					var index := u * height + v if transform & 4 else v * width + u
					var z := String(level.relief[y])[x] if layer == 0 and level.has("relief") else "0"
					tiles[index] = String(rows[y])[x].replace("@", ".").replace("&", "~") + z
			form += "%d/%s/" % [height if transform & 4 else width, "".join(tiles)]
		forms.append(form)
	forms.sort()
	return forms[0]


# Check actual interactions on the route, including glides and light passing
# through rings. A tile printed on the board alone does not teach a rule.
func _mechanics(op: Dictionary, before: Dictionary, used: Dictionary) -> void:
	used[op.type] = true
	if op.moves.size() >= 2:
		used["row"] = true
		if op.moves.any(func(move: Dictionary) -> bool: return move.kind == "red") \
				and op.moves.any(func(move: Dictionary) -> bool: return move.kind == "blue"):
			used["joint_push"] = true
	if op.get("ferry", false):
		used["ride"] = true
	if op.state.worlds[0].gaps.has(op.state.worlds[0].p):
		used["bridge"] = true
	if op.has("warp"):
		used["warp"] = true
		used["warp_" + String(op.warp.kind)] = true
	# A dark crescent next to a wall might look like a brake even when the
	# wall alone stops the piece. Repeat that push on ordinary ice to tell.
	if not op.moves.is_empty() and not before.worlds[0].moon.is_empty() and int(before.view) % 2 == 1:
		var ordinary := Rules.copy_state(before)
		ordinary.worlds[0].moon = []
		var alternative := Rules.command_for(ordinary, Rules.DIRS[op.d])
		if alternative.has("error") or Rules.layout_key(op.state) != Rules.layout_key(alternative.state) \
				or Rules.part_id(op.state) != Rules.part_id(alternative.state):
			for move: Dictionary in op.moves:
				if move.to in before.worlds[0].moon:
					used["brake_" + String(move.kind)] = true
	for move: Dictionary in op.moves:
		if move.kind == "gold":
			used["move_gold"] = true
		if int(move.get("glide", 0)) > 0:
			used["glide"] = true
			used["glide_" + String(move.kind)] = true
			if move.kind == "red":
				var lane := Vector3i(move.l, move.from, move.to)
				if used.has(lane):
					used["repeat_lane"] = true
				used[lane] = true
		if Rules.tile_height(before, move.l, move.from) > Rules.tile_height(before, move.tl, move.to):
			used["drop"] = true
	for frame: Dictionary in op.get("auto", {}).get("frames", []):
		for wave: Dictionary in frame.waves:
			if wave.get("special") == "memory" and wave.from != wave.to:
				used["meet"] = true
			if wave.get("special") == "window":
				used["window"] = true
			if wave.get("echo", false):
				used["echo"] = true
			if wave.get("mirror", false):
				used["mirror"] = true
			if wave.get("via") != null:
				used["shadow_portal"] = true


func _check_lesson(number: int, used: Dictionary) -> void:
	# Check effects on the actual route, not just the presence of a tile.
	var lessons := {
		2: ["row"], 3: ["orbit"], 4: ["drop"], 5: ["orbit", "row"], 6: ["glide_blue"], 7: ["glide_red"], 10: ["enter"], 11: ["enter"], 12: ["drive"], 13: ["load", "unload", "orbit"],
		14: ["move_gold"], 15: ["move_gold", "load"], 16: ["drive", "unload", "glide_blue"],
		17: ["drive", "enter", "leave"], 18: ["drive", "enter", "orbit"],
		19: ["bridge", "orbit"], 20: ["bridge", "orbit"], 21: ["bridge", "glide_red", "orbit"],
		22: ["push", "bridge"], 23: ["glide_blue", "glide_red"], 24: ["glide_red"],
		25: ["bridge", "slide"], 26: ["drop", "glide"], 27: ["bridge", "glide_red"],
		28: ["warp_blue"], 33: ["bridge", "warp_player"], 47: ["bridge", "glide_red"], 53: ["glide_red"],
		56: ["push"], 57: ["glide_red", "warp_player", "warp_red"], 58: ["warp_player", "shadow_portal"],
		59: ["warp_player", "warp_red"], 60: ["ride", "drop"], 65: ["bridge"], 67: ["bridge", "warp_blue"],
		37: ["mirror"], 38: ["unload", "mirror"], 39: ["load", "drive", "bridge"], 40: ["drive", "warp_player"], 41: ["bridge", "unload", "glide_red", "warp_player", "warp_red", "drive"], 42: ["drive"], 50: ["slide"], 45: ["warp_player", "glide_red", "unload"], 43: ["warp_gold", "mirror"], 44: ["warp_gold"],
		48: ["glide_blue"], 61: ["glide_red", "warp_player", "warp_red"], 63: ["glide_red"], 69: ["mirror"],
		73: ["brake_blue"], 74: ["brake_blue", "bridge", "warp_player"], 75: ["brake_red"], 76: ["ride", "glide_red"], 77: ["brake_blue", "enter"], 78: ["warp_red", "shadow_portal", "meet"], 79: ["mirror"],
		80: ["blast"], 81: ["blast"],
		# The voyage uses chart numbers here, independent of the shared save IDs.
		82: ["row", "orbit"], 83: ["joint_push", "glide_blue"], 84: ["drive", "unload", "window"],
		85: ["bridge", "orbit"], 86: ["drive", "window"], 87: ["drive", "unload"],
		88: ["glide_blue", "orbit"], 89: ["bridge", "row", "glide_red"], 90: ["repeat_lane"],
		91: ["warp_player", "bridge", "warp_red"], 92: ["warp_player", "warp_blue"],
		93: ["bridge", "glide_red", "meet"], 94: ["drive", "window"], 95: ["mirror", "orbit"],
		96: ["echo"], 97: ["glide_red", "mirror", "unload"], 98: ["warp_blue", "shadow_portal"],
		99: ["meet"], 100: ["ride", "row"], 101: ["ride", "warp_red", "warp_player"],
		102: ["echo", "row", "glide_blue"], 103: ["blast", "warp_red"], 104: ["blast", "glide_blue"],
		105: ["ride", "glide_red"], 106: ["warp_red", "shadow_portal", "meet"],
		107: ["ride", "glide_red", "warp_red"], 108: ["blast", "bridge", "orbit"]
	}
	if number == 3 and used.get("drop", false):
		_fail(number, "Save the first drop for the next lesson")
	var expected: Array = lessons.get(number, [])
	if number >= 28 and number <= 36 and number not in [32,36]:
		expected.append("warp")
	if number in [49, 50, 53, 54, 75]:
		expected.append("echo")
	if number in [32,34,35,36,51]:
		expected.append("shadow_portal")
	if number >= 55 and number <= 63:
		expected.append("bridge")
	if number >= 55 and number <= 62:
		expected.append("ride")
	if number >= 64 and number <= 72:
		expected.append("blast")
	if number >= 73 and number <= 81:
		expected.append("glide")
	for effect: String in expected:
		if not used.has(effect):
			_fail(number, "Route skipped " + effect)


# Exhaust every non-turning position on the rotation lesson. For slides
# exhaust both ice lessons and the redesigned bridge boards. Bound the
# rest by demo length.
# On flat boards a turn just permutes the four world directions.
func _can_skip(level: Dictionary, kind: String) -> bool:
	var start := Rules.initial(level)
	var no_turn := kind == "turn"
	var commands := Rules.GAME_KEYS if start.has_relief and not no_turn else Rules.DIRS
	var limit := String(level.solution).length()
	var queue: Array[Dictionary] = [start]
	var seen := {Rules.layout_key(start): {Rules.part_id(start): true}}
	var head := 0
	while head < queue.size():
		var state := queue[head]
		queue[head] = {}
		head += 1
		for key: String in commands:
			var op := Rules.command_for(state, key)
			if op.has("error"):
				continue
			var skip := false
			for move: Dictionary in op.moves:
				if move.kind == kind and int(move.get("glide", 0)) > 0:
					skip = true
					break
			if skip:
				continue
			var after: Dictionary = op.state
			if Rules.remaining(after) == 0:
				return true
			if int(level.id) not in [5, 6, 20, 22, 26] and not no_turn and int(after.steps) >= limit:
				continue
			var group: Dictionary = seen.get_or_add(Rules.layout_key(after), {})
			var part := Rules.part_id(after)
			if not group.has(part):
				group[part] = true
				queue.append(after)
	return false


func _probe(level: Dictionary, stop: int = 0) -> void:
	var number := stop if stop > 0 else int(level.id) + 1
	var used := {}
	var start := Rules.initial(level)
	var state := start
	var seq: String = level.solution
	var last := ""
	var changes := 0
	var pushes := 0
	var orbit_hits: Array[int] = []
	for key in seq:
		var op := Rules.command_for(state, key)
		if op.has("error") or Rules.remaining(state) == 0:
			printerr("Broken replay ", level.name_zh)
			failures += 1
			return
		_mechanics(op, state, used)
		if number == 3 and op.type == "orbit":
			orbit_hits.append(Rules.remaining(state) - Rules.remaining(op.state))
		if not op.moves.is_empty() or op.type == "drive":
			pushes += 1
			var action := str(op.moves[0].kind if not op.moves.is_empty() else "drive") + key
			if last != action:
				changes += 1
			last = action
		state = op.state
	if Rules.remaining(state) > 0:
		_fail(number, "Route left fires burning")
	_check_lesson(number, used)
	if stop > 0 and pushes < 1:
		_fail(number, "Outer island can be solved without pushing")
	if number == 3 and orbit_hits != [6, 3]:
		_fail(number, "The two turns must quench six fires and then three")
	# Movement always follows the rotating board on screen. Test that same
	# mapping with a larger fixed sample instead of also simulating the
	# retired fixed-board controls. Keep the original seed and thresholds.
	_probe_inputs(start, number, seq, pushes, changes, int(level.id) + 1)


func _probe_inputs(start: Dictionary, number: int, seq: String, pushes: int, changes: int, seed_id: int) -> void:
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
	rng.seed = SEED + seed_id
	var won := 0
	for trial in SAMPLES:
		if _wins(start, ""):
			won += 1
	print("%02d,%d,%d,%d,%d,%d,%d,%d" % [number, seq.length(), seq.count("E") + seq.count("Q"), pushes, changes, patterns, won, SAMPLES])
	# Rotation practice begins after one deliberate push. Keep the
	# fixed-seed discovery rate capped at this lesson's tested baseline.
	if number == 3:
		if patterns > 23 or won > 588:
			_fail(number, "Rotation tutorial became easier to clear accidentally")
		return
	if patterns > 0:
		_fail(number, "Repeated key pattern solves puzzle")
	# Fixed seeds make this a regression guard, not an estimate of human
	# difficulty. Permit a wider margin in the opening lessons.
	var divisor := 6 if number <= 15 else (12 if number <= 60 else 24)
	if won * divisor > SAMPLES:
		_fail(number, "Random input solved too often (%d/%d)" % [won, SAMPLES])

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
