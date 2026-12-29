extends SceneTree

## Export settled snapshots; never implement a second copy of the rules in JS.
const Rules = preload("res://scripts/core/puzzle_engine.gd")


func _init() -> void:
	var book: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	var proof: Array = JSON.parse_string(FileAccess.get_file_as_string("res://results.json"))
	var records: Array[Dictionary] = []
	for i: int in proof.size():
		var result: Dictionary = _record(book.levels[i], proof[i].route)
		if result.is_empty():
			printerr("Invalid screen replay at level ", i + 1)
			quit(1)
			return
		if i == 2:
			# Show precisely one difference: whether the crystal was pushed
			# right before the same clockwise turn. Use production arrivals
			# and the real cascade count, independent of the optimal route.
			result["turn_examples"] = []
			for moves: String in ["U", "UR"]:
				var board: Dictionary = Rules.initial(book.levels[i])
				for key: String in moves:
					board = Rules.command_for(board, key).state
				var op: Dictionary = Rules.command_for(board, Rules.screen_to_world_key(board, "E"))
				var contact: Dictionary = _snapshot(op.get("arrived", op.state))
				var extinguished: int = Rules.remaining(board) - Rules.remaining(op.state)
				var stopped: bool = contact.blocked.any(func(b: Dictionary) -> bool: return b.blue and b.j == 32)
				var lit: bool = contact.rays.any(func(r: Dictionary) -> bool: return r.blue and r.live and r.j == 34)
				if (moves == "U" and (extinguished != 0 or not stopped)) or (moves == "UR" and (extinguished != 6 or not lit)):
					printerr("Unexpected L3 comparison")
					quit(1)
					return
				result.turn_examples.append({"before": _snapshot(board), "hit": contact, "count": extinguished})
		if i == 54:
			# Alternate approach from the playtest. A one-layer box intercepts
			# the ray one tile before the former landing on the floor.
			var before: Dictionary = Rules.replay(book.levels[i], "URRQULUURDRDQL").state
			var push: Dictionary = Rules.command_for(before, Rules.screen_to_world_key(before, "R"))
			if not push.has("arrived") or not push.has("auto") or Rules.remaining(push.state) != 0:
				printerr("L55 right push no longer quenches the fire")
				quit(1)
				return
			var wave: Dictionary = push.auto.frames[0].waves[0]
			var phases: Array[Dictionary] = [_snapshot(before), _snapshot(push.arrived), _snapshot(push.state)]
			var targets: Array[int] = [10, 17, 10]
			for phase: int in phases.size():
				var water: Array = phases[phase].rays.filter(func(ray: Dictionary) -> bool: return ray.blue)
				if not wave.get("top_hit", false) or water.size() != 1 or water[0].j != targets[phase]:
					printerr("Unexpected L55 landing at phase ", phase)
					quit(1)
					return
			result["interception"] = phases
		records.append(result)
	var output: FileAccess = FileAccess.open("res://frames.json", FileAccess.WRITE)
	output.store_string(JSON.stringify(records))
	output.close()
	var lab: FileAccess = FileAccess.open("res://profiles.json", FileAccess.WRITE)
	lab.store_string(JSON.stringify(_profiles()))
	lab.close()
	print("Screen replays passed: ", records.size())
	quit(0)


# Section through L18's outer approach (gap, near stone, far stone).
# Compute even the teaching diagrams in Godot, including misses and walls.
func _profiles() -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	for red: bool in [false, true]:
		for height: int in 4:
			for mode: String in ["flat", "shore", "piece", "wall", "void"]:
				var source: String = "1" if red else "B"
				var rows: Array[String] = [source + "@", ".#" if mode == "flat" else "##",
						"##" if mode == "void" else ".#", "##" if mode == "void" else ".#"]
				var level: Dictionary = {"map":rows,
						"relief":[str(height) + "0", "00", "20" if mode == "wall" else "00", "00"]}
				var state: Dictionary = Rules.initial(level)
				# initial() resolves any existing contact. Place the second
				# piece after setup to capture the instant before the quench.
				if mode == "piece":
					if red:
						state.worlds[0].b = 4
					else:
						state.worlds[0].c[4] = 1
				var blocked: Array[Dictionary] = []
				var air: Array[Dictionary] = []
				var rays: Array[Dictionary] = Rules.trace(state, 0, blocked, [], air)
				assert(rays.size() + blocked.size() + air.size() == int(height > 0), str([mode, red, height]))
				var hits: Array[Dictionary] = rays + blocked + air
				var row: Dictionary = {"red":red, "h":height, "mode":mode, "span":0, "kind":"none"}
				if not hits.is_empty():
					row.span = hits[0].span
					row.kind = "wall" if blocked else ("air" if air else ("piece" if hits[0].live else "floor"))
				if mode == "piece":
					assert((Rules.pulse(state).count == 1) == (row.kind == "piece"))
				results.append(row)
	return results


func _record(level: Dictionary, route: String) -> Dictionary:
	var state: Dictionary = Rules.initial(level)
	var boards: Array[Dictionary] = []
	for room: Dictionary in state.worlds:
		var holes: Array[int] = []
		var ice: Array[int] = []
		for i: int in room.c.size():
			if room.c[i] == -2:
				holes.append(i)
			if not room.ice.is_empty() and room.ice[i]:
				ice.append(i)
		boards.append({"w":room.w, "h":room.h, "ice":ice, "moon":room.moon, "holes":holes,
			"portals":room.portals, "gaps":room.gaps, "mirror":room.mirror, "z":room.z})
	var steps: Array[Dictionary] = [_snapshot(state)]
	var keys: String = ""
	for key: String in route:
		var screen: String = Rules.turn_key(key) if key in "QE" else Rules.as_screen(state, Rules.DIRS.find(key))
		var command: String = Rules.screen_to_world_key(state, screen)
		if command != key or Rules.remaining(state) == 0:
			return {}
		var action: Dictionary = Rules.command_for(state, command)
		if action.has("error"):
			return {}
		keys += screen
		var data: Dictionary = _snapshot(action.state)
		data["type"] = action.type
		if action.has("warp"):
			data["warp"] = action.warp.kind
		if action.get("ferry", false):
			data["ride"] = true
		if action.get("scoop", false):
			data["scoop"] = true
		if action.has("blast"):
			data["blast"] = action.blast
		if action.has("echo") and action.echo.via != action.echo.to:
			data["echo_warp"] = true
		if not action.moves.is_empty():
			data["moves"] = action.moves
			for move: Dictionary in action.moves:
				if not move.get("impact", false) and Rules.tile_height(state, move.l, move.from) > Rules.tile_height(action.state, move.tl, move.to):
					data["drop"] = true
		if action.has("auto"):
			# Before the first water pulse a fire can still cast its own ray.
			# A later settled frame alone cannot explain such extinguishes.
			data["contact"] = _snapshot(action.arrived)
			data["waves"] = []
			for wave_group: Dictionary in action.auto.frames:
				data.waves.append_array(wave_group.waves)
		steps.append(data)
		state = action.state
	if state.steps != route.length() or Rules.remaining(state) != 0:
		return {}
	return {"boards":boards, "states":steps, "doors":state.doors, "gates":state.gates,
		"keys":keys, "trait":state.worlds[0].trait, "pushes":state.pushes}


func _snapshot(state: Dictionary) -> Dictionary:
	var rooms: Array[Dictionary] = []
	for room: Dictionary in state.worlds:
		var fires: Array[int] = []
		for i: int in room.c.size():
			if int(room.c[i]) > 0:
				fires.append(i)
		var row: Dictionary = {"p":room.p, "b":room.b, "fires":fires}
		if room.gold >= 0:
			row["gold"] = room.gold
		if room.bomb >= 0:
			row["bomb"] = room.bomb
		if room.breached:
			row["z"] = room.z
		if room.echo >= 0:
			row["echo"] = room.echo
			row["pending"] = room.pending
		if room.mirror >= 0:
			row["image"] = Rules.mirror_cell(room)
		if room.bridge >= 0:
			row["bridge"] = room.bridge
		if not room.trace.is_empty():
			row["trace"] = room.trace
		rooms.append(row)
	var blocked: Array[Dictionary] = []
	var windows: Array[Dictionary] = []
	var rays: Array[Dictionary] = Rules.trace(state, 0, blocked, windows)
	for ray: Dictionary in rays:
		ray["blue"] = ray.i == state.worlds[0].b
	for hit: Dictionary in blocked:
		hit["blue"] = hit.i == state.worlds[0].b
	return {"rooms":rooms, "view":state.view, "remaining":Rules.remaining(state),
		"rays":rays, "blocked":blocked, "windows":windows}
