extends SceneTree

## Run with Godot 4.8 from the project root against a clean copy of game:
## godot --headless --path game --script "$PWD/tools/check_physics.gd"
const Rules := preload("res://scripts/core/puzzle_engine.gd")
const ICE_MINIMUM := {76: 22, 78: 25, 79: 27, 80: 30, 81: 39}
# For each puzzle, the first two routes tackle different targets first.
# These are world-space moves, just like the developer replay.
const FORKS := {
	76: ["UUULURRLDDERQRURRRDLDLUQQ", "LUURULURRQQQLDDRQRURRRDLDLUQ",
			"RULUULURRLDDERQRURRRDLDLUQQ"],
	78: ["LLURRRDRULLLUUURULULDLDRQ", "LLUUUURRULULDLDRQDDDRRRDRU",
			"UQDLLURRRDRULLLUUURULULDLDR", "RQLLLURRRDRULLLUUURULULDLDR"],
	79: ["URULDLURUULDQDDDLDRRDRUQQUU", "RULULDRDDDLUUUQULURURRDDDQQD",
			"LURURDDLDDRUEURULLULDRDDDLUUUQQULUR"]
}
const VERTICAL := 1
const HORIZONTAL := 2
const GLIDE := 4
const TURN := 8
const SHADOW := 16
const FIRE_PORTAL := 32
const SHADOW_PORTAL := 64
const REFLECTION := 128
var failures := 0
var branches := 0
var checks := 0
var blasts := 0
var courts := 0
var walls := 0
var doors := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, context: String) -> void:
	if not ok:
		failures += 1
		if failures <= 20:
			printerr("FAIL ", context)


func _ground(g: Dictionary, context: String) -> void:
	checks += 1
	for layer in g.worlds.size():
		var m: Dictionary = g.worlds[layer]
		# Water and fire can briefly share a landing tile. Only test the cat.
		if layer == g.layer:
			_expect(Rules.is_free(m, m.p), context + " cat blocked at " + str(m.p))
		else:
			_expect(m.p == -1, context + " cat in two rooms")


func _check_blast(g: Dictionary, op: Dictionary, transit: Dictionary, context: String) -> void:
	blasts += 1
	var bl: Dictionary = op.blast
	var fuse: Dictionary = op.moves.back()
	var before: Dictionary = g.worlds[fuse.tl]
	var after: Dictionary = transit.worlds[fuse.tl]
	# Reconstruct the last occupied square from the direction of impact.
	# An ice slide can travel several tiles before the explosion.
	var center := Rules.neighbor(before, fuse.to, (int(op.d) + 2) % 4)
	var z: int = before.z[center]
	_expect(bl.target == center and bl.from == center and bl.height == z and
			bl.impact == fuse.to and bl.layer == fuse.tl and after.bomb == -1, context + " ignition")
	var area: Array[int] = []
	var fires: Array[int] = []
	var lowered: Array[int] = []
	# Apply the row push but no blast or pulse. A trailing fire might have moved.
	var cargo: Dictionary = Rules.shift_row(g, op.moves)[fuse.tl]
	var width: int = before.w
	for i in before.c.size():
		var height: int = before.z[i]
		var contents: int = cargo.c[i]
		@warning_ignore("integer_division")
		var dy := absi(i / width - center / width)
		var dx := absi(i % width - center % width)
		if maxi(dx, dy) == 1 and contents != -2 and height >= z:
			area.append(i)
			if height > z:
				lowered.append(i)
				height -= 1
			elif contents > 0:
				fires.append(i)
				contents = -1 if cargo.dye[i] else 0
		_expect(after.z[i] == height and after.c[i] == contents, context + " blast tile " + str(i))
	_expect(bl.area == area and bl.fires == fires and bl.lowered == lowered, context + " blast footprint")


func _check_op(g: Dictionary, op: Dictionary, context: String) -> void:
	var transit: Dictionary = op.get("arrived", op.state)
	if op.has("warp"):
		transit = op.warp.transit
		_ground(transit, context + " transit")
	if op.has("arrived"):
		_ground(op.arrived, context + " arrived")
	_ground(op.state, context + " final")
	_expect(op.state.steps == g.steps + 1, context + " cost")
	if op.has("blast"):
		_check_blast(g, op, transit, context)


func _replay(level: Dictionary, route: String, probe: bool) -> int:
	var number := int(level.id) + 1
	var game := Rules.initial(level)
	var first_fire := -1
	var detonations := 0
	_ground(game, "L%d start" % number)
	for step in route.length():
		var context := "L%d #%d " % [number, step + 1]
		var chosen := {}
		var exits := 0
		var keys := Rules.GAME_KEYS if probe else route[step]
		var snapshot := game.duplicate(true)
		for key: String in keys:
			var op := Rules.command_for(game, key)
			if probe:
				branches += 1
			if op.has("error"):
				continue
			if key in Rules.DIRS:
				exits += 1
			_check_op(snapshot, op, context + key)
			if key == route[step]:
				chosen = op
		_expect(game == snapshot, context + " previous state mutated")
		if probe and step == 0:
			_expect(exits >= 3, context + " fewer than three opening directions")
		if chosen.is_empty() or Rules.remaining(game) == 0:
			_expect(false, context + " invalid route " + route)
			return -1
		if first_fire < 0 and chosen.has("auto"):
			first_fire = int(chosen.auto.frames[0].waves[0].to)
		if chosen.has("blast"):
			detonations += 1
			var b: Dictionary = chosen.blast
			if number == 69:
				var m: Dictionary = chosen.state.worlds[0]
				_expect(b.target == 43 and b.area.size() == 8 and b.lowered == [42, 44, 51, 52, 53]
						and m.z[42] == 1 and m.z[44] == 1 and m.z[52] == 0 and m.c[52] == 1,
						context + " two side walls and raised flame")
			if number == 80:
				_expect(Rules.remaining(game) == 23 and b.target == 48 and b.lowered == [38, 39, 49, 58],
						context + " light the upper lane before dropping it")
			if number == 81:
				_expect(Rules.remaining(game) == 11 and b.target == 60 and b.fires == [70]
						and b.lowered == [51, 52, 68] and chosen.state.worlds[0].c[52] == 1,
						context + " distinguish falling and extinguished flames")
		game = chosen.state
	_expect(Rules.remaining(game) == 0, "L%d unfinished %s" % [number, route])
	if "".join(level.map).contains("!"):
		_expect(detonations == 1, "L%d missing blast" % number)
	return first_fire


func _courtyard(level: Dictionary) -> void:
	courts += 1
	var first := Rules.initial(level)
	var altered := level.duplicate(true)
	altered.drive = not level.get("drive", false)
	var context := "L%d courtyard" % (int(level.id) + 1)
	_expect(first.drive and first == Rules.initial(altered), context + " legacy flag")
	# A corner has two independent outward moves. A door occupies exactly
	# one of the cells on a side, and recessed holes are not exterior walls.
	var inner: Dictionary = first.worlds[1]
	for cell in inner.c.size():
		for d in 4:
			var edge: bool = inner.c[cell] != -2 and Rules.neighbor(inner, cell, d) < 0
			var door: bool = Rules.DIRS[d] in String(level.door) and cell == Rules.rim_cell(inner, d)
			var detail := context + " %d %s" % [cell, Rules.DIRS[d]]
			_expect(Rules.is_solid_wall(first, cell, d) == (edge and not door), detail + " incorrect wall segment")
			if edge:
				_probe_edge(first, cell, d, door, detail)


func _probe_edge(first: Dictionary, cell: int, d: int, door: bool, context: String) -> void:
	var game := Rules.copy_state(first)
	var outer: Dictionary = game.worlds[0]
	var inner: Dictionary = game.worlds[1]
	# Test initially occupied rim tiles after the local cargo has moved away.
	# Leave the actual exterior, including heights and portals, untouched.
	if inner.b == cell:
		inner.b = -1
	if inner.c[cell] > 0:
		inner.c[cell] = -1 if inner.dye[cell] else 0
	game.layer = 1
	outer.p = -1
	inner.p = cell
	var target := Rules.neighbor(outer, outer.gold, d)
	var free := Rules.is_free(outer, target)
	var op := Rules.command_for(game, Rules.DIRS[d])
	if not op.has("error"):
		_check_op(game, op, context)
	if door:
		doors += 1
		# A level threshold may have movable cargo outside it. A step or
		# a missing tile blocks the cat, even with an empty landing.
		var aligned: bool = target >= 0 and outer.c[target] != -2 and outer.z[target] == outer.z[outer.gold]
		_expect(Rules.level_threshold(game, d) == aligned, context + " wrong threshold preview")
		if not aligned:
			_expect(op.has("error"), context + " exited across a step")
		elif free:
			_expect(not op.has("error"), context + " blocked doorway")
		_probe_threshold(game, d, target, context)
		if not op.has("error"):
			_expect(op.type == "leave" and op.state.layer == 0 and op.state.worlds[0].gold == outer.gold,
					context + " doorway moved the courtyard")
		return
	walls += 1
	var preview := Rules.drive_target(game, d)
	if not free or outer.z[target] > outer.z[outer.gold]:
		_expect(op.has("error") and preview.has("error"), context + " invalid wall push")
		return
	_expect(preview.get("to") == target and op.get("type") == "drive" and op.to == target and op.state.layer == 1
			and op.state.worlds[1].p == cell and op.state.pushes == game.pushes + 1,
			context + " solid wall did not move")
	if not op.has("error"):
		var transit: Dictionary = op.get("warp", {}).get("transit", op.state)
		_expect(transit.worlds[0].gold == target, context + " wrong landing before portal")


func _probe_threshold(game: Dictionary, d: int, target: int, context: String) -> void:
	# Clear the landing and vary its height relative to each actual door.
	# A blocker could otherwise mask an invalid crossing.
	_expect(target >= 0, context + " missing test landing")
	if target < 0:
		return
	var trial := Rules.copy_state(game)
	var outer: Dictionary = trial.worlds[0]
	var inner: Dictionary = trial.worlds[1]
	var cell: int = game.gates[d]
	outer.c[target] = 0
	outer.z = outer.z.duplicate()
	outer.z[outer.gold] = 1
	trial.has_relief = true
	for offset: int in [-1, 0, 1]:
		var detail := context + " outside height offset %d" % offset
		outer.z[target] = 1 + offset
		_expect(Rules.level_threshold(trial, d) == (offset == 0), detail + " wrong threshold preview")
		for leaving: bool in [true, false]:
			trial.layer = 1 if leaving else 0
			inner.p = cell if leaving else -1
			outer.p = -1 if leaving else target
			var op := Rules.command_for(trial, Rules.DIRS[d if leaving else (d + 2) % 4])
			var action := "leave" if leaving else "enter"
			if offset == 0:
				_expect(op.get("type") == action and op.state.layer == 1 - trial.layer, detail + " cannot " + action)
				if not op.has("error"):
					_check_op(trial, op, detail)
					var transit: Dictionary = op.get("warp", {}).get("transit", op.state)
					var landing: int = transit.worlds[transit.layer].p
					_expect(landing == (target if leaving else cell), detail + " wrong threshold landing")
			else:
				_expect(op.has("error"), detail + " allowed " + action)


func _check_east_gate(level: Dictionary) -> void:
	# The lower-right tile is two steps below the ledge. Bring the
	# courtyard back down and approach the ledge from the north.
	var approach := Rules.replay(level, "RURULDDULLLURURD")
	_expect(not approach.has("error"), "L18 reach the ledge east of the courtyard")
	if approach.has("error"):
		return
	var game: Dictionary = approach.state
	var outer: Dictionary = game.worlds[0]
	_expect(game.layer == 0 and outer.p == 13 and outer.gold == 12 and outer.z[13] == 2 and outer.z[12] == 1
			and Rules.is_free(game.worlds[1], game.gates[1]), "L18 expected an unobstructed lower gate")
	var snapshot := game.duplicate(true)
	_expect(Rules.command_for(game, "L").has("error") and game == snapshot, "L18 entered lower courtyard from ledge")

	# Only the cat needs a level threshold. A crystal can still fall through.
	var drop := Rules.replay({"map": ["@G..1"], "relief": ["11000"],
			"inside": ["...", ".B.", "..."], "door": "LR"}, "RRR")
	_expect(not drop.has("error") and drop.state.layer == 1 and drop.state.worlds[0].b == 2
			and drop.state.worlds[1].p == 5, "Crystal did not fall through the gate")


func _synthetic_blast() -> void:
	# Four approach directions, each at ground level and up a step.
	for d in 4:
		for z: int in [0, 1]:
			for rise: int in [-1, 0, 1]:
				if z + rise < 0:
					continue
				var g := Rules.initial({"map": [".....", ".....", ".....", ".....", "....."]})
				var m: Dictionary = g.worlds[0]
				m.bomb = 12
				m.p = Rules.neighbor(m, 12, (d + 2) % 4)
				for i in m.c.size():
					m.c[i] = 1
					m.z[i] = i % 4
				m.c[m.p] = 0
				m.c[12] = 0
				m.z[m.p] = z
				m.z[12] = z
				m.z[Rules.neighbor(m, 12, d)] = z + rise
				var op := Rules.command_for(g, Rules.DIRS[d])
				var context := "synthetic %s z%d rise%d" % [Rules.DIRS[d], z, rise]
				_expect(op.has("blast") == (rise >= 0), context + " wrong trigger")
				if not op.has("error"):
					_check_op(g, op, context)
	# A bomb descends during the slide. Its final height governs the blast.
	var slide := Rules.initial({"map": ["...11.", "@!II..", "...11."],
			"relief": ["000120", "221010", "000010"]})
	var hit := Rules.command_for(slide, "R")
	_expect(hit.has("blast") and hit.blast.target == 9 and hit.blast.height == 0,
			"slide uses final elevation")
	if not hit.has("error"):
		_check_op(slide, hit, "descending slide")


func _run() -> void:
	var levels: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json")).levels
	_expect(levels.size() == 81, "campaign length")
	for level: Dictionary in levels:
		var number := int(level.id) + 1
		_replay(level, level.solution, true)
		if level.has("inside"):
			_courtyard(level)
		if number == 31:
			var door := Rules.replay(level, "DU")
			_expect(not door.has("error") and door.state.layer == 0 and door.state.worlds[0].gold == 24,
					"L31 north threshold should exit without driving")
			var left := Rules.replay(level, "DLU")
			_expect(not left.has("error") and left.state.layer == 1 and left.state.worlds[1].p == 1
					and left.state.worlds[0].gold == 15, "L31 north wall left of the door must move 24 to 15")
			var wall := Rules.replay(level, "DDDDD")
			_expect(not wall.has("error") and wall.state.worlds[0].gold == 24, "L31 reach south wall")
			if not wall.has("error"):
				var drive := Rules.command_for(wall.state, "D")
				_expect(drive.get("type") == "drive" and drive.state.worlds[0].gold == 33
						and drive.state.layer == 1, "L31 DDDDDD must move 24 to 33")
				if not drive.has("error"):
					_check_op(wall.state, drive, "L31 south wall")
		if number == 18:
			_check_east_gate(level)
		if ICE_MINIMUM.has(number):
			_expect(String(level.solution).length() >= ICE_MINIMUM[number], "L%d ice route shortened" % number)
			_ice_search(level)
		if FORKS.has(number):
			var starts := {}
			var targets: Array[int] = []
			for route: String in FORKS[number]:
				starts[route[0]] = true
				targets.append(_replay(level, route, false))
			_expect(starts.size() >= 3, "L%d alternate openings" % number)
			_expect(not targets.has(-1) and targets[0] != targets[1], "L%d alternate target order" % number)
	_expect(courts >= 14 and courts == levels.filter(func(entry: Dictionary) -> bool: return entry.has("inside")).size(), "courtyard count")
	_synthetic_blast()
	print("Probed %d commands, %d landings, %d blasts and %d courtyards" % [branches, checks, blasts, courts])
	print("Probed %d solid walls and %d doorways" % [walls, doors])
	print("PHYSICS CHECK PASSED" if failures == 0 else "PHYSICS FAILURES %d" % failures)
	quit(0 if failures == 0 else 1)


# Stop exploring a branch once it has used every required mechanism.
# An ice glide, pushes on both axes, rotation and shadow contact are
# required on all five maps. L78 also needs a physical and a projected
# flame through the gate. L79 also needs its reflection.
# Without portals, ordinary walks are reversible and have no side
# effects in these five stages. Explore each reachable push from
# one position per connected region. Use exact steps on portal maps.
func _ice_search(level: Dictionary) -> void:
	var first := Rules.initial(level)
	var required := VERTICAL | HORIZONTAL | GLIDE | TURN | SHADOW
	match int(level.id) + 1:
		78: required |= FIRE_PORTAL | SHADOW_PORTAL
		79: required |= REFLECTION
	var queue: Array[Dictionary] = [first]
	var flags := PackedByteArray([0])
	var seen := {}
	var has_rings: bool = not first.worlds[0].portals.is_empty()
	var turn_keys := "QE" if first.has_relief else ""
	var head := 0
	while head < queue.size():
		var game := queue[head]
		var mask := int(flags[head])
		queue[head] = {}
		head += 1
		var room: Dictionary = game.worlds[0]
		var reachable: Dictionary = {room.p: ""} if has_rings else Rules.walkable(room).paths
		var zone: int = reachable.keys().min()
		var bucket: Dictionary = seen.get_or_add(Rules.layout_key(game), {})
		var id := Rules.part_id(game, zone) * 256 + mask
		if bucket.has(id):
			continue
		bucket[id] = true
		var candidates: Array = []
		for key: String in turn_keys:
			candidates.append([room.p, key])
		for at: int in reachable:
			for d in 4:
				var cell := Rules.neighbor(room, at, d)
				if cell >= 0 and room.c[cell] != -2 and (has_rings or not Rules.is_free(room, cell)):
					candidates.append([at, Rules.DIRS[d]])
		for candidate: Array in candidates:
			room.p = candidate[0]
			var op := Rules.command_for(game, candidate[1])
			if op.has("error"):
				continue
			var used := mask
			if op.type == "orbit":
				used |= TURN
			for move: Dictionary in op.moves:
				used |= VERTICAL if int(op.d) % 2 == 0 else HORIZONTAL
				if move.get("glide", 0) > 0:
					used |= GLIDE
			if op.get("warp", {}).get("kind") == "red":
				used |= FIRE_PORTAL
			if op.has("auto"):
				for frame: Dictionary in op.auto.frames:
					for wave: Dictionary in frame.waves:
						if wave.get("shadow", false):
							used |= SHADOW
							if wave.get("via") != null:
								used |= SHADOW_PORTAL
						if wave.get("mirror", false):
							used |= REFLECTION
			if (used & required) == required:
				continue
			var next: Dictionary = op.state
			if Rules.remaining(next) == 0:
				_expect(false, "L%d bypass mask %d" % [int(level.id) + 1, used])
				return
			queue.append(next)
			flags.append(used)
	print("L%d checked %d shortcut candidates" % [int(level.id) + 1, head])
