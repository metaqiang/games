extends SceneTree

## A shortest path shows one solution. These puzzles also need a
## counterexample search: can a player win *without* discovering the idea?
## Only the production engine computes movement, glides and light contacts.
const Rules := preload("res://scripts/core/puzzle_engine.gd")
enum Evidence {
	ROTATE = 1, NORTH = 2, EAST = 4, BRIDGE_PUSH = 8, UP_SLIDE = 16, STOPPER = 32,
	HIT = 64, WRONG_SOURCE = 128, ROW_PUSH = 256, WATER = 512, FIRE = 1024,
	BLUE_PUSH = 2048, RED_PUSH = 4096, DOWN_SLIDE = 8192, BLUE_SLIDE = 16384,
	RED_SLIDE = 32768, CROSSING = 65536, RIGHT_SLIDE = 131072, BLUE_TRANSIT = 262144,
	RETURN_CROSSING = 524288,
}
# Stable board IDs, independent of the itinerary.
const PROBES := {
	0: 0,
	1: Evidence.HIT | Evidence.ROW_PUSH,
	2: Evidence.HIT | Evidence.ROTATE | Evidence.NORTH | Evidence.EAST,
	3: Evidence.WATER,
	4: Evidence.ROTATE | Evidence.ROW_PUSH | Evidence.HIT,
	5: Evidence.BLUE_SLIDE | Evidence.RIGHT_SLIDE | Evidence.DOWN_SLIDE,
	6: Evidence.RED_SLIDE | Evidence.UP_SLIDE | Evidence.RIGHT_SLIDE,
	7: Evidence.WATER | Evidence.FIRE,
	18: Evidence.BLUE_PUSH | Evidence.CROSSING | Evidence.ROTATE,
	21: Evidence.BLUE_PUSH | Evidence.CROSSING | Evidence.RED_PUSH | Evidence.WATER | Evidence.FIRE,
	8: Evidence.ROTATE | Evidence.BLUE_PUSH | Evidence.RED_PUSH | Evidence.WATER | Evidence.FIRE,
	20: Evidence.HIT | Evidence.BRIDGE_PUSH | Evidence.DOWN_SLIDE | Evidence.UP_SLIDE | Evidence.ROTATE,
	22: Evidence.RED_SLIDE | Evidence.BLUE_SLIDE,
	26: Evidence.BLUE_PUSH | Evidence.ROTATE | Evidence.RED_SLIDE | Evidence.STOPPER | Evidence.RETURN_CROSSING,
	23: Evidence.HIT | Evidence.STOPPER,
	27: Evidence.BLUE_TRANSIT | Evidence.HIT
}


func _initialize() -> void:
	var book: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	var result: Dictionary = {}
	for idx: int in PROBES:
		var report: Dictionary = _probe(book.levels[idx])
		if report.is_empty():
			printerr("The lesson can be bypassed or is unsolvable: ", book.levels[idx].name_zh)
			quit(1)
			return
		result[str(idx)] = report
		print(book.levels[idx].name_zh, " checked ", report)
	var file: FileAccess = FileAccess.open("res://lessons.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(result))
	file.close()
	quit()


func _evidence(idx: int, before: Dictionary, op: Dictionary, prior_hits: int) -> int:
	var room: Dictionary = before.worlds[0]
	var seen: int = Evidence.ROTATE if op.type == "orbit" else 0
	if room.bridge >= 0 and room.p == room.bridge:
		seen |= Evidence.CROSSING
		# Last Delivery: both fires must be lined up before walking back
		# off the bridge onto the crystal bank. The outbound trip cannot count.
		# The newly quenched north tile and the west steps both belong
		# to the crystal bank. The ice track is on the east bank.
		if idx == 26 and op.state.worlds[0].p in [Rules.neighbor(room, room.bridge, 3), Rules.neighbor(room, room.bridge, 0)] \
				and room.c[6] > 0 and room.c[15] > 0:
			seen |= Evidence.RETURN_CROSSING
	if op.moves.size() >= 2:
		seen |= Evidence.ROW_PUSH
	for move: Dictionary in op.moves:
		if move.get("glide", 0) > 0:
			match int(move.get("d", op.d)):
				0: seen |= Evidence.UP_SLIDE
				1: seen |= Evidence.RIGHT_SLIDE
				2: seen |= Evidence.DOWN_SLIDE
		if move.kind == "blue":
			seen |= Evidence.BLUE_PUSH
			if move.get("glide", 0) > 0:
				seen |= Evidence.BLUE_SLIDE
		if move.kind != "red":
			continue
		seen |= Evidence.RED_PUSH
		if move.get("glide", 0) == 0:
			continue
		seen |= Evidence.RED_SLIDE
		if room.p == room.bridge and room.bridge >= 0:
			seen |= Evidence.BRIDGE_PUSH
		# On Brake Light, the ice square at (4,2) lies under the beam.
		# A fire in (5,2) must already have been pushed there to stop it.
		if idx == 23 and move.to == 18 and room.c[19] > 0:
			seen |= Evidence.STOPPER
		# The upward slide must stop at (6,1) against the fire at (6,0).
		if idx == 26 and move.to == 15 and room.c[6] > 0:
			seen |= Evidence.STOPPER
	if idx == 27 and op.has("warp") and op.warp.kind == "blue":
		seen |= Evidence.BLUE_TRANSIT
	if op.has("auto"):
		if idx == 27:
			# A single ray from the crystal after passage starts a local chain.
			var room_at_hit: Dictionary = op.arrived.worlds[0]
			var beams: int = 0
			for frame: Dictionary in op.auto.frames:
				for wave: Dictionary in frame.waves:
					if wave.shadow:
						beams += 1
						if wave.from != room_at_hit.b or wave.via != null:
							seen |= Evidence.WRONG_SOURCE
					elif room_at_hit.z[wave.from] != room_at_hit.z[wave.to] or Rules.neighbor(room_at_hit, wave.from, wave.d) != wave.to:
						seen |= Evidence.WRONG_SOURCE
			if beams != 1 or Rules.remaining(op.state) != 0:
				seen |= Evidence.WRONG_SOURCE
		var first: Dictionary = op.auto.frames[0].waves[0]
		if idx == 3:
			# Require two distinct initiating hits, in order. Merely displaying
			# a two-tile beam before a direct quench does not teach the drop.
			var expected := 2 - prior_hits
			for ray: Dictionary in op.auto.shadows_by_layer[0]:
				if first.shadow and ray.i == op.arrived.worlds[0].b and ray.i == first.from \
						and ray.j == first.to and ray.span == expected:
					return Evidence.WATER
			return Evidence.WRONG_SOURCE
		if idx == 7:
			# A turn can make both shadows connect at once. Check every
			# actual contact, without requiring the demo's fire-first order.
			for frame: Dictionary in op.auto.frames:
				for wave: Dictionary in frame.waves:
					if not wave.shadow or wave.from != op.arrived.worlds[0].b:
						continue
					for ray: Dictionary in op.auto.shadows_by_layer[0]:
						if ray.i == wave.from and ray.j == wave.to:
							seen |= Evidence.WATER
						elif ray.i == wave.to and ray.j == wave.from:
							seen |= Evidence.FIRE
		if first.shadow:
			seen |= Evidence.HIT
		if idx in [8, 21] and first.shadow:
			for ray: Dictionary in op.auto.shadows_by_layer[0]:
				if ray.i == first.from and ray.j == first.to:
					seen |= Evidence.WATER
				if ray.i == first.to and ray.j == first.from:
					seen |= Evidence.FIRE
		if idx <= 2 and bool(first.shadow) != (idx != 0):
			seen |= Evidence.WRONG_SOURCE
		if idx == 2 and first.shadow:
			if first.to == 14:
				seen |= Evidence.NORTH
			if first.to == 34:
				seen |= Evidence.EAST
	return seen


func _probe(level: Dictionary) -> Dictionary:
	var idx: int = level.id
	var initial: Dictionary = Rules.initial(level)
	var queue: Array[Dictionary] = [{"board": initial, "hits": 0, "seen": 0}]
	var visited: Dictionary = {}
	var head: int = 0
	var wins: int = 0
	while head < queue.size():
		var node: Dictionary = queue[head]
		queue[head] = {}
		head += 1
		var before: Dictionary = node.board
		# Same map, different evidence must be explored independently.
		var key: String = "%s/%d/%d/%d/%d" % [Rules.layout_key(before), Rules.part_id(before),
				before.worlds[0].bridge, node.hits, node.seen]
		if visited.has(key):
			continue
		visited[key] = true
		for command: String in Rules.GAME_KEYS:
			var op: Dictionary = Rules.command_for(before, command)
			if op.has("error"):
				continue
			var after: Dictionary = op.state
			var mask: int = PROBES[idx] | Evidence.WRONG_SOURCE
			var seen: int = int(node.seen) | (_evidence(idx, before, op, node.hits) & mask)
			var hits: int = 0 if idx == 7 else int(node.hits) + int(Rules.remaining(after) < Rules.remaining(before))
			if Rules.remaining(after) == 0:
				wins += 1
				if seen != PROBES[idx] or (idx in [0, 2, 3, 4, 8, 21] and hits != 2):
					return {}
			else:
				queue.append({"board": after, "hits": hits, "seen": seen})
	return {"positions": visited.size(), "wins": wins} if wins > 0 else {}
