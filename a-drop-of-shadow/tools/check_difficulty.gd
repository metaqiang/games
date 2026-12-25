extends SceneTree

## Fixed-seed, reproducible play probes using the production engine and screen
## controls. A bump consumes a key press. No solver look-ahead or undo.
const Rules = preload("res://scripts/core/puzzle_engine.gd")
const SAMPLES := 1024
const PRESSES := 96
const SEED := 241206
const ARC_SIZE := 5
const PER_ISLAND := 2 * ARC_SIZE
const COPY_FIELDS := ["name_zh", "name_en", "cue_zh", "cue_en", "nudge_zh", "nudge_en", "hint_zh", "hint_en"]
var rng := RandomNumberGenerator.new()
var graph: Dictionary
var failures := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var source := args[0] if not args.is_empty() else "res://data/levels.json"
	var book: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(source))
	var levels: Array = book.levels
	if book.islands.size() != 10 or levels.size() != book.islands.size() * PER_ISLAND:
		printerr("Expected ten islands with two five-puzzle arcs each")
		quit(1)
		return
	var seen := {}
	var arc_total := 0
	var first_total := 0
	print("level,steps,rotations,pushes,changes,pattern_wins,random_wins,random_runs")
	var previous := 0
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

		# A new idea can begin with a shorter introduction halfway through an
		# island. The five follow-ups together should still demand more planning.
		var cost := String(level.solution).length()
		if i % ARC_SIZE != 0 and cost <= previous:
			_fail(i + 1, "Non-increasing cost within arc")
		previous = cost
		arc_total += cost
		if (i + 1) % ARC_SIZE == 0:
			if (i + 1) % PER_ISLAND != 0:
				first_total = arc_total
			elif arc_total <= first_total:
				_fail(i + 1, "Second arc no longer exceeds first arc in total steps")
			arc_total = 0
		if i + 1 in [6, 7, 8, 9]:
			if _can_skip_slide(level, "blue"):
				_fail(i + 1, "A shortest route can bypass the crystal slide")
			if i + 1 in [7, 8] and _can_skip_slide(level, "red"):
				_fail(i + 1, "A shortest route can bypass the fire slide")
		_probe(level)
	if failures == 0:
		print("DIFFICULTY CHECK PASSED")
	quit(1 if failures else 0)


func _fail(number: int, message: String) -> void:
	printerr("L%d %s" % [number, message])
	failures += 1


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
	if op.has("warp"):
		used["warp"] = true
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
		if int(move.get("glide", 0)) > 0:
			used["glide"] = true
			used["glide_" + String(move.kind)] = true
		if Rules.tile_height(before, move.l, move.from) > Rules.tile_height(before, move.tl, move.to):
			used["drop"] = true
	for frame: Dictionary in op.get("auto", {}).get("frames", []):
		for wave: Dictionary in frame.waves:
			if wave.get("echo", false):
				used["echo"] = true
			if wave.get("mirror", false):
				used["mirror"] = true
			if wave.get("via") != null:
				used["shadow_portal"] = true


func _check_lesson(number: int, used: Dictionary) -> void:
	var expected := ""
	match number:
		6, 9:
			expected = "glide_blue"
		7, 8:
			expected = "glide_red"
			if not used.has("glide_blue"):
				_fail(number, "Expected a crystal slide as well as a fire slide")
		16, 17, 18, 19, 20:
			expected = "drop"
		26, 27, 28, 29, 30:
			expected = "warp"
		36, 37, 38, 39, 40:
			expected = "enter"
		46, 47, 48, 49, 50:
			expected = "drive"
		56, 57, 58, 59, 60:
			expected = "echo"
		66, 67, 68, 69, 70:
			expected = "shadow_portal"
		76, 77, 78, 79, 80:
			var count := 0
			for mechanic in ["mirror", "warp", "enter", "glide", "shadow_portal"]:
				count += int(used.has(mechanic))
			if count < 2:
				_fail(number, "Expected a combination of mechanics")
		91, 92, 93, 94, 95:
			expected = "glide"
			var piece: String = {93: "red", 95: "bomb"}.get(number, "blue")
			if not used.has("brake_" + piece):
				_fail(number, "Dark moon ice did not change the " + piece + " landing")
		_:
			if number >= 81 and number <= 90:
				expected = "blast"
			elif number >= 96:
				expected = "glide"
	if not expected.is_empty() and not used.has(expected):
		_fail(number, "Route skipped " + expected)


# Search all prefixes no longer than the demo while omitting just one
# interaction. Longer alternative plans are welcome. Quarter-turns matter
# on raised terrain, but on the three flat introductory boards they only
# rename the four world directions that the search already covers.
func _can_skip_slide(level: Dictionary, kind: String) -> bool:
	var start := Rules.initial(level)
	var commands := Rules.GAME_KEYS if start.has_relief else Rules.DIRS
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
			if int(after.steps) >= limit:
				continue
			var group: Dictionary = seen.get_or_add(Rules.layout_key(after), {})
			var part := Rules.part_id(after)
			if not group.has(part):
				group[part] = true
				queue.append(after)
	return false


func _probe(level: Dictionary) -> void:
	var number := int(level.id) + 1
	var used := {}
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
		_mechanics(op, state, used)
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
	# Movement always follows the rotating board on screen. Test that same
	# mapping with a larger fixed sample instead of also simulating the
	# retired fixed-board controls. Keep the original seed and thresholds.
	_probe_inputs(start, number, seq, pushes, changes)


func _probe_inputs(start: Dictionary, number: int, seq: String, pushes: int, changes: int) -> void:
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
	rng.seed = SEED + number
	var won := 0
	for trial in SAMPLES:
		if _wins(start, ""):
			won += 1
	print("%02d,%d,%d,%d,%d,%d,%d,%d" % [number, seq.length(), seq.count("E") + seq.count("Q"), pushes, changes, patterns, won, SAMPLES])
	if patterns > 0 and number > 1:
		_fail(number, "Repeated key pattern solves puzzle")
	# Fixed seeds make this a regression guard, not an estimate of human
	# difficulty. Permit a wider margin in the opening lessons.
	var divisor := 6 if number <= 15 else (12 if number <= 60 else 24)
	if number > 1 and won * divisor > SAMPLES:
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
