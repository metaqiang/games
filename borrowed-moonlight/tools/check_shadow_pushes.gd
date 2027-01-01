extends SceneTree

## Check the light available BEFORE a legal push against what the same
## source actually hits on arrival. Run on an isolated, imported project.
const Rules := preload("res://scripts/core/puzzle_engine.gd")
const LEVELS := "res://data/levels.json"
const EXTRA_MOVES := 3
# Push the low court to an off-route position and check the square beyond it.
# Each entry gives board-local input, the light source and the exposed floor.
const OVER_RIM := {
	12: ["RUULDDURURR", 3, 17]
}

# Keep the original off-route low-wall captures when their puzzles change.
const BRASS_SAMPLES := [
	[{"map": ["###1##", "#...1#", "#.#..1", "##.G@.", "###..#"], "relief": ["000000", "000030", "000000", "000000", "000000"], "inside": ["#..##", "#.B..", "...1."], "door": "RUL", "drive": true, "light": "window"}, "LDR", 10, 28],
	[{"map": ["#1111#", "..1###", ".1G1#1", "#.@#11", "#..###"], "relief": ["000220", "000000", "020002", "000022", "000000"], "inside": ["..#", ".B.", "..1", "1.#", "#.#"], "door": "RDL", "light": "window"}, "UUULUURDQ", 13, 15]
]

# A previous North Dockyard layout. The court at 10 has one floor
# of clearance. Its low frame must not shadow the dock behind it.
const RETURN_CARGO := {
	"map": ["###B###", "#.G...#", "#.@..1#", "#..#..#", "##...##"],
	"relief": ["0002000", "0000000", "0000000", "0000000", "0000000"],
	"inside": ["#.1", "..1", "..."], "door": "UD", "light": "window"
}

# Preserve the old low-rim regression independently of the new bridge trail.
const LOW_RIM := {
	"map": ["#...#", "#...#", ".@G11", "1..1#", "##.##"],
	"relief": ["00000", "00000", "00000", "30000", "00000"],
	"inside": ["##.##", "#...#", "1.I..", "..B..", "#.#.#"], "door": "LR"
}

var _number := 0
var _seen := {}
var _failures := 0
var _views := 0
var _probes := 0
var _states := 0
var _legal := 0
var _pushes := 0
var _warnings := {}


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		if _failures <= 12:
			printerr("L%d " % _number, message)


func _preview(g: Dictionary) -> Dictionary:
	var blocked := []
	var gates := []
	var paths: Array[Dictionary] = Rules.trace(g, 0, blocked, gates)
	var spots := {}
	for ray: Dictionary in paths:
		spots[Vector2i(ray.i, ray.j)] = "floor"
		if ray.via != null:
			spots[Vector2i(ray.i, ray.via.entrance)] = "inlet"
	# A previously empty cell has no mark if the ray clears the floor.
	# A one-storey crate can catch that same ray on its top face.
	var room: Dictionary = g.worlds[0]
	var d: int = (int(g.view) + 2) % 4
	var clearance: Dictionary = {}
	for source: int in room.c.size():
		if source != room.b and room.c[source] <= 0:
			continue
		var cell: int = source
		for distance: int in range(1, int(room.z[source])):
			cell = Rules.neighbor(room, cell, d)
			if cell < 0:
				break
			if room.c[cell] == -2:
				continue
			var altitude: int = room.z[source] - distance
			var surface: int = room.z[cell]
			if cell in [room.b, room.bomb] or room.c[cell] > 0:
				surface += 1
			if surface >= altitude:
				break
			if surface + 1 == altitude and cell != room.gold and cell not in room.gaps:
				clearance[Vector2i(source, cell)] = true
	var stops := {}
	for hit: Dictionary in blocked:
		stops[hit.i] = hit.j
	return {"spots": spots, "stops": stops, "clearance": clearance}


# A low court cannot hide a downstream surface. Check all orientations
# independently, including the view after the final quench.
func _geometry(g: Dictionary, path: String) -> void:
	var m: Dictionary = g.worlds[0]
	var open := Rules.copy_state(g)
	open.worlds[0].gold = -1
	var filled := Rules.copy_state(g)
	for view in 4:
		_views += 1
		open.view = view
		filled.view = view
		var actual := _preview(filled)
		# A coloured floor must accept a one-block receiver of the
		# opposite element, without relying on a particular push route.
		for pair: Vector2i in actual.spots.keys() + actual.clearance.keys():
			if not Rules.is_free(m, pair.y) or pair.y in m.gaps or pair.y == m.mirror:
				continue
			var probe := Rules.copy_state(filled)
			if m.b == pair.x:
				probe.worlds[0].c[pair.y] = 1
			else:
				probe.worlds[0].b = pair.y
			_probes += 1
			var received := false
			var stopped := false
			var hits: Array[Dictionary] = []
			for ray: Dictionary in Rules.trace(probe, 0, hits, []):
				if ray.i == pair.x:
					received = ray.j == pair.y and ray.live and bool(ray.get("top_hit", false)) == actual.clearance.has(pair)
			for hit: Dictionary in hits:
				if hit.i == pair.x:
					stopped = hit.j == pair.y
			_check(received and not stopped,
					"%s view %d, wrong surface or obstruction %s" % [path, view, pair])
		if m.gold < 0:
			continue
		for ray: Dictionary in Rules.projections(open, 0):
			var cell: int = ray.i
			for distance in range(1, ray.span):
				cell = Rules.neighbor(m, cell, ray.d)
				if cell != m.gold:
					continue
				var above: int = m.z[ray.i] - distance - m.z[cell]
				if above <= 0:
					continue
				var label := "%s view %d, ray %d over court %d to %d" % [path, view, ray.i, cell, ray.j]
				_check(actual.spots.has(Vector2i(ray.i, ray.j)), "court hid landing: " + label)


func _expect(g: Dictionary, before: Dictionary, origin: int, target: int, water: bool,
		path: String, courtyard: bool = false, roof: bool = false) -> void:
	var m: Dictionary = g.worlds[0]
	# A moved caster, a filled cell or an upstream blocker moving away
	# changes the light path. Only the formerly empty receiver is in scope.
	if not Rules.is_free(m, target) or (m.b != origin if water else m.c[origin] <= 0):
		return
	var key := Vector2i(origin, target)
	if roof and before.clearance.has(key):
		_warnings["roof"] = _warnings.get("roof", 0) + 1
		return
	if before.spots.has(key) and not roof:
		var kind: String = "court" if courtyard else before.spots[key]
		_warnings[kind] = _warnings.get(kind, 0) + 1
		return
	if before.stops.has(origin) and before.stops[origin] != m.gold:
		return # A separate obstruction moved out of the way.
	_check(false, "%s missing light from %d on %d before push" % [path, origin, target])


func _push(g: Dictionary, op: Dictionary, before: Dictionary, path: String) -> void:
	_pushes += 1
	# Inspect the transient board before consumed flames disappear.
	var arrival: Dictionary = op.get("arrived", op.state)
	var m: Dictionary = arrival.worlds[0]
	var gates := []
	var blocked: Array[Dictionary] = []
	var contacts := {}
	for ray: Dictionary in Rules.trace(arrival, 0, blocked, gates):
		if not ray.live:
			continue
		var surface: int = ray.j if ray.via == null else ray.via.entrance
		var roof: bool = ray.get("top_hit", false)
		_check(m.z[ray.i] - ray.span == m.z[surface] + int(roof)
				and (not roof or ray.via == null), "unsupported projection " + path)
		contacts[Vector2i(ray.i, ray.j)] = true
		contacts[Vector2i(ray.j, ray.i)] = true
		var water: bool = m.b == ray.i
		if (water and m.c[ray.j] <= 0) or (not water and ray.j != m.b):
			continue
		if ray.via != null and g.worlds[0].p in [ray.via.entrance, ray.via.exit]:
			continue # The cat just opened a previously occupied ring.
		_expect(g, before, ray.i, ray.j, water, path, false, roof)
	# Direct and reverse shadow waves must both originate in a real
	# contact. Memories and the miniature have their own destinations.
	if op.has("auto"):
		var stage := Rules.copy_state(arrival)
		for frame: Dictionary in op.auto.frames:
			for wave: Dictionary in frame.waves:
				if wave.layer != 0 or not wave.shadow or wave.has("special"):
					continue
				var pair := Vector2i(wave.from, wave.to)
				if not contacts.has(pair):
					# A preceding wave can remove a blocker or free a ring.
					# Only allow the new contact once that change is visible.
					for ray: Dictionary in Rules.projections(stage, 0):
						if ray.live:
							contacts[Vector2i(ray.i, ray.j)] = true
							contacts[Vector2i(ray.j, ray.i)] = true
				_check(contacts.has(pair), "unlit shadow reaction " + path)
			for change: Dictionary in frame.changes:
				stage.worlds[change.layer].c[change.i] = change.after
	for hit: Dictionary in blocked:
		if before.clearance.has(Vector2i(hit.i, hit.j)):
			_warnings["blocked"] = _warnings.get("blocked", 0) + 1
	for gate: Dictionary in gates:
		if g.worlds[0].gold != m.gold:
			_expect(g, before, gate.src, m.gold, gate.blue, path, true)


func _scan(g: Dictionary, path: String, depth: int) -> void:
	if Rules.remaining(g) == 0:
		return
	var key := Rules.layout_key(g) + "|" + str(Rules.part_id(g))
	if _seen.get(key, -1) >= depth:
		return
	_seen[key] = depth
	_states += 1
	var before := {}
	for k in Rules.GAME_KEYS:
		var op := Rules.command_for(g, k)
		if op.has("error"):
			continue
		_legal += 1
		if not op.moves.is_empty() and k in Rules.DIRS:
			if before.is_empty():
				before = _preview(g)
			_push(g, op, before, path + "/" + k)
		if depth > 0:
			_scan(op.state, path + k, depth - 1)


func _court_18(level: Dictionary) -> void:
	# The low rim leaves the next tile lit until the court itself arrives.
	var walk := "RURULLRDDDDDDDLULLURUQ"
	var shot: Dictionary = Rules.replay(level, walk).state
	var m: Dictionary = shot.worlds[0]
	_check(m.b == 45 and m.gold == 47 and m.p == 40 and shot.view == 3, "screenshot setup")
	_check(_preview(shot).spots.has(Vector2i(45, 48)), "light ended over the low rim")
	var stop: Dictionary = Rules.replay(level, walk + "DDRRDR").state
	var centre := Rules.window_rays(stop)
	_check(stop.worlds[0].gold == 48 and centre.size() == 1 and centre[0].dst == 7
			and Rules.remaining(stop) == 10, "occupied side door changed the empty centre")
	var ready: Dictionary = Rules.replay(level, "RURULLRDDDDDDDQ").state
	var push := Rules.command_for(ready, "R")
	_push(ready, push, _preview(ready), "RURULLRDDDDDDDQ/R")
	var gates := Rules.window_rays(push.state)
	_check(gates.size() == 1 and gates[0].src == 45 and gates[0].dst == 7
			and Rules.remaining(push.state) == 4, "water missed occupied centre")


# Facing the flipped board, pressing right moves the fire left in world
# coordinates. It fills the gap under the beam, one step before the landing.
func _shuttle_55(level: Dictionary) -> void:
	var route := "URRQULUURDRDQLL"
	var prior := Rules.replay(level, route.left(-1))
	_check(not prior.has("error"), "could not reach shuttle corner")
	if prior.has("error"):
		return
	var state: Dictionary = prior.state
	var key := Rules.screen_to_world_key(state, "R")
	var preview := _preview(state)
	_check(state.view == 2 and key == route.right(1) and preview.spots.has(Vector2i(24, 10))
			and preview.clearance.has(Vector2i(24, 17)), "wrong shuttle sightline")
	var op := Rules.command_for(state, key)
	_check(op.has("auto"), "the moving flame did not catch the overhead beam")
	if not op.has("auto"):
		return
	var live := Rules.projections(op.arrived, 0)
	_check(live.size() == 1 and live[0].i == 24 and live[0].j == 17 and live[0].get("top_hit", false)
			and live[0].span == 1 and op.arrived.worlds[0].c[17] == 1, "beam leaked past the nearer fire")
	var wave: Dictionary = op.auto.frames[0].waves[0]
	_check(wave.get("top_hit", false) and wave.from == 24 and wave.to == 17
			and Rules.remaining(op.state) == 0 and _preview(op.state).spots.has(Vector2i(24, 10)),
			"quench did not restore the far landing")
	_push(state, op, preview, route)


func _initialize() -> void:
	for sample: Array in BRASS_SAMPLES:
		var run := Rules.replay(sample[0], sample[1])
		_check(not run.has("error") and _preview(run.state).spots.has(Vector2i(sample[2], sample[3])),
				"historical gold rim blocked the far landing after " + sample[1])
	var dock := Rules.replay(RETURN_CARGO, "URR")
	_check(not dock.has("error") and dock.state.worlds[0].gold == 10
			and _preview(dock.state).spots.has(Vector2i(3, 17)), "low court hid the old cargo dock")
	var low := Rules.replay(LOW_RIM, "QURD")
	_check(not low.has("error") and _preview(low.state).spots.has(Vector2i(15, 18)), "historical low rim swallowed the landing")
	var levels: Array = JSON.parse_string(FileAccess.get_file_as_string(LEVELS)).levels
	for level: Dictionary in levels:
		_number = int(level.id) + 1
		if _number == 18:
			_court_18(level)
		elif _number == 55:
			_shuttle_55(level)
		elif OVER_RIM.has(_number):
			var sample: Array = OVER_RIM[_number]
			var prior := Rules.replay(level, sample[0])
			_check(not prior.has("error") and _preview(prior.state).spots.has(Vector2i(sample[1], sample[2])),
					"missing preview beyond low rim after " + sample[0])
		var g := Rules.initial(level)
		var path := ""
		_seen.clear()
		for k in level.solution:
			_geometry(g, path)
			# Only valid turns can be followed by a legal push. The two
			# ways to turn around may differ after the first contact.
			for turns: String in ["", "E", "Q", "EE", "QQ"]:
				var orient := g
				for letter in turns:
					var turn := Rules.command_for(orient, letter)
					if turn.has("error") or Rules.remaining(turn.state) == 0:
						orient = {}
						break
					orient = turn.state
				if not orient.is_empty():
					_scan(orient, path + turns, EXTRA_MOVES)
			g = Rules.command_for(g, k).state
			path += k
		_geometry(g, path)
		_check(Rules.remaining(g) == 0, "solution no longer works")
	for kind in ["floor", "roof", "court", "inlet"]:
		_check(_warnings.get(kind, 0) > 0, "no warning examples for " + kind)
	print("Shadow checks: ", levels.size(), " levels, ", _views, " orientations, ", _states,
			" visits, ", _legal, " valid moves, ", _pushes, " pushes, ", _probes, " probes, contacts ", _warnings)
	print("SHADOW PUSH CHECK PASSED" if not _failures else "SHADOW PUSH FAILURES %d" % _failures)
	quit(1 if _failures else 0)
