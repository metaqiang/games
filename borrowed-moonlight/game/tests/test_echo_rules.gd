extends SceneTree

## Run with --headless --script res://tests/test_echo_rules.gd in an imported
## test project. Checkpoints are round-tripped in memory without writing saves.
const Rules := preload("res://scripts/core/puzzle_engine.gd")
const Store := preload("res://scripts/core/save_store.gd")
const POOL := {"map": ["......B", ".T.....", "....@..", "1......"]}
const CASCADE := {"map": [".....B", "T.11..", "..@...", "1....."]}
var checks := 0
var failures := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("Echo failure: ", message)


func _init() -> void:
	_drop_atlas()
	_delay_and_rotation()
	_blocking_and_overlap()
	_contacts()
	_portals()
	_history()
	_hint_keys()
	_campaign()
	print("Echo checks %d, failures %d" % [checks, failures])
	quit(1 if failures else 0)


func _drop_atlas() -> void:
	var faces := EchoDrop._atlas(true)
	for pose in 3:
		var water := faces.get_pixel(24 * pose + 12, 13)
		check(water.r < 0.25 and minf(water.g, water.b) > 0.78, "echo is not cyan: pose %d" % pose)
		check(water.a > 0.45 and water.a < 0.75, "echo is not translucent: pose %d" % pose)
		var rim := faces.get_pixel(24 * pose + 2, 14)
		check(rim.a > 0.92 and rim.get_luminance() < 0.25, "lost water outline")
	var signs := EchoDrop._atlas(false)
	check(signs.get_pixel(5, 4).a == 1.0 and signs.get_pixel(16, 1).a == 1.0, "faded echo intention")
	var drop := EchoDrop.new()
	var shell := drop._drop.mesh
	check(shell is ArrayMesh and shell.get_aabb().size.z > 0.4, "echo must have a sculpted body")
	check(EchoDrop._thickness(12, 16) > EchoDrop._thickness(3, 16), "flat water profile")
	drop.sync_pose(Vector3.UP * 0.16, Vector3.RIGHT, true, false, false, 0.5, 0.0)
	check(drop._shadow.visible and is_equal_approx(drop.position.y + drop._shadow.position.y * drop.scale.y, 0.03), "contact shadow lifted during hop")
	drop.sync_pose(Vector3.UP * 0.95, Vector3.RIGHT, true, true, false, 1.0, 0.0)
	check(not drop._shadow.visible and drop._expression == 2 and drop._sign.frame == 1, "floating shadow or missing frown")
	drop.sync_pose(Vector3.ZERO, Vector3.ZERO, false, false, false, 0.0, 0.0)
	check(not drop._drop.visible and not drop._shadow.visible, "portal left a silhouette")
	drop.sync_pose(Vector3.ZERO, Vector3.ZERO, false, false, true)
	drop._clock = 4.0
	drop._pose()
	check(drop._expression == 0 and drop._shadow.visible and drop._drop.position.is_equal_approx(Vector3.UP * 0.53), "reduced motion moved the echo")
	drop.sync_pose(Vector3.ZERO, Vector3.ZERO, false, false, false)
	check(drop._expression == 1 and is_equal_approx(drop._skin.uv1_offset.x, 1.0 / 3.0), "lost blink frame")
	drop.free()


func _delay_and_rotation() -> void:
	var start := Rules.initial(POOL)
	var m: Dictionary = start.worlds[0]
	check(m.echo == 8 and m.pending == -1 and Rules.echo_step(m) == 8, "echo spawn")
	for key in Rules.DIRS:
		var d := Rules.DIRS.find(key)
		var first := Rules.command_for(start, key)
		var before: Dictionary = first.state.worlds[0]
		var expected := Rules.neighbor(m, 8, d)
		check(before.echo == 8 and before.pending == d and Rules.echo_step(before) == expected, "prime " + key)
		for spin in ["Q", "E"]:
			var turn := Rules.command_for(first.state, spin)
			check(turn.state.worlds[0] == before and turn.state.steps == 2 and not turn.has("echo"), "pause " + key + spin)
			var back := (d + 2) % 4
			var screen := Rules.as_screen(turn.state, back)
			var world_key := Rules.screen_to_world_key(turn.state, screen)
			var result := Rules.command_for(turn.state, world_key)
			var room: Dictionary = result.state.worlds[0]
			check(room.p == m.p and room.echo == expected and room.pending == back, "world-space delay " + key + spin)
			check(result.echo.from == 8 and result.echo.d == d and result.echo.via == expected
				and result.echo.to == expected, "motion descriptor")
			check(result.state.steps == 3 and result.state.pushes == 0, "echo does not charge extra moves")
	check(start == Rules.initial(POOL), "previous state mutated")
	var edge: Dictionary = Rules.replay(POOL, "D").state
	var before_error := edge.duplicate(true)
	var invalid := Rules.command_for(edge, "D")
	check(invalid.has("error") and edge == before_error, "invalid movement consumed a beat")
	var resumed := Rules.command_for(edge, "U")
	check(resumed.state.worlds[0].echo == 15, "lost pending movement after error")


func _blocking_and_overlap() -> void:
	var wall := {"map": ["..B...", "T#....", "..@...", "1....."]}
	for sequence in ["RU", "LD"]:
		var blocked := Rules.replay(wall, sequence)
		var room: Dictionary = blocked.state.worlds[0]
		check(room.echo == 6 and room.pending == Rules.DIRS.find(sequence[1]), "obstacle failed to spend beat " + sequence)
		var next := Rules.command_for(blocked.state, "R")
		check(next.state.worlds[0].echo == (0 if sequence == "RU" else 12), "obstacle repeated old beat " + sequence)
	var through_cat := Rules.replay({"map": ["B.....", "T..@..", ".....1"]}, "LLL")
	check(through_cat.state.worlds[0].echo == 6 and through_cat.state.worlds[0].p == 6, "cat and echo overlap")
	var through_water := Rules.replay({"map": ["......", "TB.@..", ".....1"]}, "RL")
	check(through_water.state.worlds[0].echo == 7 and through_water.state.worlds[0].b == 7, "crystal blocked echo")
	var lane := {"map": ["@.....", "TG!B..", ".....1"]}
	var through := Rules.replay(lane, "RRRR")
	var shared: Dictionary = through.state.worlds[0]
	check(shared.echo == 9 and shared.gold == 7 and shared.bomb == 8 and shared.b == 9 and through.state.pushes == 0, "echo displaced a solid")
	var push := Rules.replay({"map": ["@B....", ".T....", ".....1"]}, "RD")
	check(push.state.pushes == 1 and push.state.worlds[0].b == 2 and push.state.worlds[0].echo == 8, "push failed to prime echo")


func _contacts() -> void:
	var adjacent: Dictionary = Rules.replay(CASCADE, "RR").state
	check(adjacent.worlds[0].echo == 7 and Rules.remaining(adjacent) == 3, "adjacency alone extinguished a flame")
	var landed := Rules.command_for(adjacent, "L")
	check(landed.has("auto") and landed.state.chain == 2 and Rules.remaining(landed.state) == 1, "wrong chain length")
	if not landed.has("auto") or landed.auto.frames.size() != 2:
		check(false, "expected initial contact and one spread wave")
		return
	var hit: Dictionary = landed.auto.frames[0].waves[0]
	var spread: Dictionary = landed.auto.frames[1].waves[0]
	check(hit.get("echo", false) and hit.from == 8 and hit.to == 8 and not hit.shadow, "direct contact attribution")
	check(not spread.get("echo", false) and spread.from == 8 and spread.to == 9, "ordinary adjacent propagation")
	check(landed.state.worlds[0].dye[8] and landed.state.worlds[0].dye[9] and landed.state.worlds[0].b == 5, "dye and real crystal")


func _portals() -> void:
	for lane in ["TO..O..", "T1..O..", "TO..1..", "TB..O..", "TO..B.."]:
		var first_row := "......." if lane.contains("B") else "......B"
		var level := {"map": [first_row, lane, "..@....", "......1"], "rings": [8, 11]}
		var step: Dictionary = Rules.replay(level, "R").state
		check(Rules.echo_step(step.worlds[0]) == 8, "preview used exit " + lane)
		var op := Rules.command_for(step, "L")
		var dst := 11 if lane == "TO..O.." else 8
		check(op.echo.via == 8 and op.echo.to == dst and op.state.worlds[0].echo == dst, "portal occupancy " + lane)
		check(op.has("auto") == (lane == "T1..O.."), "occupied gate contact " + lane)
		check(Rules.remaining(op.state) == (2 if lane == "TO..1.." else 1), "gate reached a remote flame " + lane)
	# Resolve the cat's warp first. Whichever end the cat now occupies must
	# prevent the delayed drop from traversing the same gate this turn.
	for row in ["...@...", "@......"]:
		var level := {"map": ["......B", "TO..O..", row, "......1"]}
		var step: Dictionary = Rules.replay(level, "R").state
		var op := Rules.command_for(step, "U")
		check(op.has("warp") and op.state.worlds[0].echo == 8, "cat at portal " + row)
		if op.has("warp"):
			check(op.warp.transit.worlds[0].echo == 8 and op.warp.transit.worlds[0].pending == 0, "transit playback")


func _history() -> void:
	var state := Rules.initial(CASCADE)
	var history: Array[Dictionary] = []
	for key in "RQRLE":
		var prev := state.duplicate(true)
		prev["_command"] = key
		history.append(prev)
		state = Rules.command_for(state, key).state
	var saved: Dictionary = JSON.parse_string(JSON.stringify(Store.checkpoint(0, CASCADE, history)))
	var loaded := Store.restore(0, CASCADE, saved)
	check(loaded.get("state") == state and loaded.get("history") == history and loaded.get("turn") == 0, "checkpoint round-trip")
	check(Rules.replay(CASCADE, "RQRLE").state == state, "deterministic replay")
	var changed := CASCADE.duplicate(true)
	changed.map[1] = ".T11.."
	check(Store.restore(0, changed, saved).is_empty(), "old echo origin accepted")
	# Rewind to the state just before contact. Replaying the very next input
	# must yield the same extinguishing action, including the pending direction.
	if not loaded.is_empty():
		var before: Dictionary = loaded.history[3].duplicate(true)
		before.erase("_command")
		check(before.worlds[0].pending == 1 and before.worlds[0].echo == 7 and Rules.remaining(before) == 3, "undo state")
		check(Rules.command_for(before, "L").state == Rules.replay(CASCADE, "RQRL").state, "redo contact")


func _hint_keys() -> void:
	var keys := {}
	var state := Rules.initial(POOL)
	for cell in [7, 8, 9]:
		for pending in range(-1, 4):
			var sample := Rules.copy_state(state)
			sample.worlds[0].echo = cell
			sample.worlds[0].pending = pending
			var key := Rules.layout_key(sample)
			check(not keys.has(key), "aliased hint layout " + key)
			keys[key] = true
	var plain := Rules.initial({"map": ["@.B.1"]})
	check(plain.worlds[0].echo == -1 and plain.worlds[0].pending == -1 and Rules.layout_key(plain) == ".E:", "changed legacy hint key")
	check(not Rules.command_for(plain, "R").has("echo"), "ordinary level recorded an echo")


func _campaign() -> void:
	var levels: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json")).levels
	var routes: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/routes.json"))
	for i in levels.size():
		var level: Dictionary = levels[i]
		if not "".join(level.map).contains("T"):
			continue
		var state := Rules.initial(level)
		# The crystal can start inside a courtyard while the echo follows outside.
		var crystals := 0
		for room: Dictionary in state.worlds:
			if room.b >= 0:
				crystals += 1
		check(crystals == 1 and state.worlds[0].echo >= 0, "missing crystal or echo L%d" % (i + 1))
		check(Rules.remaining(state) == "".join(level.map).count("1"), "flames extinguished on spawn L%d" % (i + 1))
		var cache := {}
		var hits := 0
		for _step in 100:
			if Rules.remaining(state) == 0:
				break
			var key := Rules.advice_from_routes(state, routes[i], cache)
			if key not in Rules.GAME_KEYS or key.is_empty():
				break
			var op := Rules.command_for(state, key)
			if op.has("error"):
				break
			for frame: Dictionary in op.get("auto", {}).get("frames", []):
				for wave: Dictionary in frame.waves:
					hits += int(wave.get("echo", false))
			state = op.state
		check(Rules.remaining(state) == 0 and hits > 0, "missing echo contact on hint solution L%d" % (i + 1))
