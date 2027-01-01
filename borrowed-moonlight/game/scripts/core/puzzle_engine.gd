class_name PuzzleEngine
extends RefCounted

## Deterministic rules shared by the game, hints and solution replays.
## One accepted movement or quarter-turn costs one step, including any cascade.

const DIRS: String = "URDL"
const DX: Array[int] = [0, 1, 0, -1]
const DY: Array[int] = [-1, 0, 1, 0]
const DIR_NAMES_ZH: Array[String] = ["上", "右", "下", "左"]
const DIR_NAMES_EN: Array[String] = ["up", "right", "down", "left"]
const ALPHABET64: String = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
const ROOM_STRIDE := 128
const GAME_KEYS: String = "URDLQE"


static func parse_room(rows: Array, rings_override: Variant = null) -> Dictionary:
	var h: int = rows.size()
	var w: int = String(rows[0]).length()
	var s: String = ""
	for row_v in rows:
		var row: String = String(row_v)
		assert(row.length() == w, "Inconsistent row width")
		s += row
	assert(w * h < ROOM_STRIDE, "Room cell count must be < 128")

	var p_idx: int = -1
	var b_idx: int = -1
	var bomb_idx: int = -1
	var gold_idx: int = -1
	var mirror_idx: int = -1
	var c: Array[int] = []
	var dye: Array[bool] = []
	var portals: Array[int] = []
	var imprint: Array[int] = []
	c.resize(s.length())
	dye.resize(s.length())

	for i in range(s.length()):
		var ch: String = s.substr(i, 1)
		if ch == "@" or ch == "&":
			p_idx = i
		if ch == "B":
			b_idx = i
		if ch == "!":
			bomb_idx = i
		if ch == "G":
			gold_idx = i
		if ch == "M":
			mirror_idx = i
		if ch == "#":
			c[i] = -2
		elif ch == "~" or ch == "&":
			c[i] = -1
		elif ch == "1":
			c[i] = 1
		else:
			c[i] = 0
		dye[i] = (c[i] == -1)

	if rings_override is Array:
		for r in rings_override:
			portals.append(int(r))
	else:
		for i in range(s.length()):
			if s.substr(i, 1) == "O":
				portals.append(i)

	return {
		"w": w,
		"h": h,
		"p": p_idx,
		"b": b_idx,
		"bomb": bomb_idx,
		"gold": gold_idx,
		"mirror": mirror_idx,
		"echo": s.find("T"),
		"gaps": [],
		"bridge": -1,
		"trace": imprint,
		"trait": "",
		"pending": -1,
		"face": 1,
		"c": c,
		"dye": dye,
		"portals": portals,
		"ice": [],
		"moon": [],
		"breached": false,
		"z": []
	}


static func initial(level: Dictionary) -> Dictionary:
	var worlds: Array[Dictionary] = []
	var outer_rows: Array = level["map"]
	var rings_override: Variant = level.get("rings", null)
	worlds.append(parse_room(outer_rows, rings_override))

	var has_inside: bool = level.has("inside") and level["inside"] is Array and (level["inside"] as Array).size() > 0
	if has_inside:
		worlds.append(parse_room(level["inside"], null))

	var doors: Array[int] = []
	var gates: Dictionary = {}
	if has_inside:
		var door_str: String = String(level.get("door", ""))
		for k in range(door_str.length()):
			var d: int = DIRS.find(door_str.substr(k, 1))
			if d >= 0 and not doors.has(d):
				doors.append(d)
		var inner_m: Dictionary = worlds[1]
		for d in doors:
			var cell: int = rim_cell(inner_m, d)
			gates[d] = cell

	var door_primary: int = doors[0] if doors.size() > 0 else -1
	var gate_primary: int = int(gates.get(door_primary, -1)) if door_primary >= 0 else -1

	var has_relief: bool = false
	for l in range(worlds.size()):
		var m: Dictionary = worlds[l]
		var rows: Array = level["inside"] if l == 1 else outer_rows
		var joined: String = ""
		for r in rows:
			joined += String(r)
		if l == 0:
			m.trait = String(level.get("light", ""))
			for idx in joined.length():
				if joined[idx] == "=":
					m.gaps.append(idx)
		var has_ice_ch: bool = joined.find("I") >= 0
		var level_ice: Array = level.get("ice", []) if l == 0 else []
		if has_ice_ch or level_ice.size() > 0:
			var ice_arr: Array[bool] = []
			ice_arr.resize(joined.length())
			for idx in range(joined.length()):
				ice_arr[idx] = (joined.substr(idx, 1) == "I")
			for idx_v in level_ice:
				var idx: int = int(idx_v)
				if idx >= 0 and idx < ice_arr.size():
					ice_arr[idx] = true
			m["ice"] = ice_arr
			if l == 0 and level.has("moon"):
				for cell in level.moon:
					if int(cell) >= 0 and int(cell) < ice_arr.size() and ice_arr[int(cell)]:
						m.moon.append(int(cell))
		else:
			m["ice"] = []

		var z_arr: Array[int] = []
		z_arr.resize(m["c"].size())
		if l == 0 and level.has("relief") and level["relief"] is Array:
			var relief_str: String = ""
			for r in level["relief"]:
				relief_str += String(r)
			for idx in range(z_arr.size()):
				var zv: int = int(relief_str.substr(idx, 1))
				z_arr[idx] = zv
				if zv > 0:
					has_relief = true
		else:
			for idx in range(z_arr.size()):
				z_arr[idx] = 0
		m["z"] = z_arr

	var raw_state: Dictionary = {
		"view": 0,
		"layer": 0,
		# Every courtyard has the same solid-wall controls. Legacy level
		# flags survive only as part of the save layout fingerprint.
		"drive": has_inside,
		"has_relief": has_relief,
		"worlds": worlds,
		"doors": doors,
		"gates": gates,
		"door": door_primary,
		"gate": gate_primary,
		"steps": 0,
		"pushes": 0,
		"chain": 0,
		"best": 0
	}
	_bridge(raw_state)
	return pulse(raw_state)["state"]


static func copy_room(m: Dictionary) -> Dictionary:
	var room := {
		"w": int(m["w"]),
		"h": int(m["h"]),
		"p": int(m["p"]),
		"b": int(m["b"]),
		"bomb": int(m["bomb"]),
		"gold": int(m["gold"]),
		"mirror": int(m["mirror"]),
		"echo": int(m.get("echo", -1)),
		"gaps": m.gaps,
		"bridge": int(m.bridge),
		"trace": m.trace.duplicate(),
		"trait": String(m.trait),
		"pending": int(m.get("pending", -1)),
		"face": int(m["face"]),
		"c": (m["c"] as Array).duplicate(),
		"dye": (m["dye"] as Array).duplicate(),
		"portals": m["portals"],
		"ice": m["ice"],
		"moon": m.get("moon", []),
		"breached": bool(m.get("breached", false)),
		"z": m["z"]
	}
	# A portal may move the cat between the push and the contact.
	if m.get("fire_on_water", false):
		room["fire_on_water"] = true
	return room


static func copy_state(g: Dictionary) -> Dictionary:
	var worlds: Array[Dictionary] = []
	for m in g["worlds"]:
		worlds.append(copy_room(m))
	return {
		"view": int(g["view"]),
		"layer": int(g["layer"]),
		"drive": bool(g["drive"]),
		"has_relief": bool(g.get("has_relief", false)),
		"worlds": worlds,
		"doors": g["doors"],
		"gates": g["gates"],
		"door": int(g["door"]),
		"gate": int(g["gate"]),
		"steps": int(g["steps"]),
		"pushes": int(g["pushes"]),
		"chain": int(g["chain"]),
		"best": int(g["best"])
	}


static func tile_height(g: Dictionary, l: int, i: int, gold_override: int = -999) -> int:
	var outer: Dictionary = g["worlds"][0]
	var gold: int = int(outer["gold"]) if gold_override == -999 else gold_override
	var idx: int = gold if l == 1 else i
	var z_arr: Array = outer["z"]
	if idx < 0 or idx >= z_arr.size():
		return 0
	return int(z_arr[idx])


static func neighbor(m: Dictionary, i: int, d: int) -> int:
	if i < 0:
		return -1
	var w: int = int(m["w"])
	var h: int = int(m["h"])
	var x: int = (i % w) + DX[d]
	@warning_ignore("integer_division")
	var y: int = (i / w) + DY[d]
	if x < 0 or x >= w or y < 0 or y >= h:
		return -1
	return y * w + x


static func blast_area(m: Dictionary, target: int) -> Array[int]:
	var w: int = int(m["w"])
	var h: int = int(m["h"])
	var x: int = target % w
	@warning_ignore("integer_division")
	var y: int = target / w
	var cells: Array[int] = []
	var height := int(m["z"][target])
	for v in range(-1, 2):
		for u in range(-1, 2):
			if u == 0 and v == 0:
				continue
			if x + u < 0 or x + u >= w or y + v < 0 or y + v >= h:
				continue
			var cell := target + u + v * w
			if int(m["c"][cell]) != -2 and int(m["z"][cell]) >= height:
				cells.append(cell)
	return cells


# The charge stops just before the obstacle, including after an ice slide.
# A column with top z contains unit cubes at 0..z-1. Remove only the cube
# at the fuse's height. Cargo falls with the remaining column after the hit.
static func detonate(room: Dictionary, fuse: Dictionary) -> Dictionary:
	var target := int(fuse.get("ignition", fuse["from"]))
	var height := int(room["z"][target])
	var affected := blast_area(room, target)
	var fires: Array[int] = []
	var lowered: Array[int] = []
	var heights: Array = room["z"].duplicate()
	for cell in affected:
		if int(heights[cell]) == height and int(room["c"][cell]) > 0:
			fires.append(cell)
			room["c"][cell] = -1 if room["dye"][cell] else 0
		elif int(heights[cell]) > height:
			lowered.append(cell)
			heights[cell] -= 1
	room["z"] = heights
	room["breached"] = true
	room["bomb"] = -1
	return {"layer": int(fuse["tl"]), "from": target, "target": target,
			"impact": int(fuse["to"]), "height": height,
			"fires": fires, "lowered": lowered, "area": affected}


static func is_free(m: Dictionary, i: int) -> bool:
	if i < 0:
		return false
	var c: Array = m["c"]
	if i >= c.size():
		return false
	if m.gaps.has(i) and i != m.bridge:
		return false
	if i == int(m["b"]) or i == int(m["bomb"]) or i == int(m["gold"]):
		return false
	var v: int = int(c[i])
	return v == 0 or v == -1


static func portal_exit(m: Dictionary, i: int) -> int:
	var portals: Array = m["portals"]
	if portals.size() < 2:
		return -1
	return int(portals[1]) if int(portals[0]) == i else int(portals[0])


static func portal_dormant(m: Dictionary, i: int) -> bool:
	var out := portal_exit(m, i)
	return not is_free(m, out) or int(m["p"]) == out


static func mouth(g: Dictionary, d: int = -999) -> int:
	var dir_use: int = int(g["door"]) if d == -999 else d
	var outer: Dictionary = g["worlds"][0]
	var gold: int = int(outer["gold"])
	if gold < 0 or dir_use < 0:
		return -1
	return neighbor(outer, gold, dir_use)


# Only the cat needs a flush threshold. Cargo may still drop out of
# a gate and land on a lower flame or water crystal.
static func level_threshold(g: Dictionary, d: int) -> bool:
	var outer: Dictionary = g.worlds[0]
	var landing := mouth(g, d)
	return g.gates.has(d) and landing >= 0 and int(outer.c[landing]) != -2 \
		and int(outer.z[landing]) == int(outer.z[outer.gold])


static func is_door(g: Dictionary, d: int) -> bool:
	return (g["gates"] as Dictionary).has((d + 2) % 4)


static func remaining(g: Dictionary) -> int:
	var n: int = 0
	for m in g["worlds"]:
		for v in m["c"]:
			if int(v) > 0:
				n += 1
	return n


static func mirror_target(m: Dictionary) -> int:
	var mir: int = int(m["mirror"])
	var b: int = int(m["b"])
	if mir < 0 or b < 0:
		return -1
	# A reflected column off the quay must not wrap into the next row.
	var width: int = m.w
	var x := 2 * (mir % width) - b % width
	var cell := 2 * mir - b
	return cell if x >= 0 and x < width and cell >= 0 and cell < m.c.size() else -1


static func mirror_cell(m: Dictionary) -> int:
	var j: int = mirror_target(m)
	var c: Array = m["c"]
	if j >= 0 and j < c.size() and j != int(m["gold"]) and int(c[j]) > -2:
		return j
	return -1


static func rim_cell(m: Dictionary, d: int) -> int:
	var w: int = int(m["w"])
	var h: int = int(m["h"])
	var total: int = (m["c"] as Array).size()
	@warning_ignore("integer_division")
	var center: int = (total - 1) / 2
	@warning_ignore("integer_division")
	var half_w: int = (w - 1) / 2
	@warning_ignore("integer_division")
	var half_h: int = (h - 1) / 2
	return center + DX[d] * half_w + DY[d] * w * half_h


## One descending ray per raised piece. A wall hit is visual feedback only.
## Only raised rays missing a surface can fade into open air. Never
## emit a second receiver over a low tile or past the first landing.
static func trace(g: Dictionary, layer: int, blocked: Array, windows: Array, air: Variant = null) -> Array[Dictionary]:
	var paths: Array[Dictionary] = []
	blocked.clear()
	windows.clear()
	if air != null:
		air.clear()
	if (int(g.layer) if layer < 0 else layer) != 0:
		return paths
	var m: Dictionary = g.worlds[0]
	var z: Array = m.z
	var c: Array = m.c
	var d: int = (int(g.view) + 2) % 4
	for i in z.size():
		var height := int(z[i])
		if c[i] == -2 or i in m.gaps or i == m.gold or (i != m.b and c[i] <= 0):
			continue
		if height <= 0:
			continue
		var j := i
		for distance in range(1, height + 1):
			j = neighbor(m, j, d)
			# A bridge socket answers only to water. Without its deck it
			# has no floor for a red mark, even at the nominal elevation.
			if j < 0 or c[j] == -2 or (j in m.gaps and i != m.b):
				if j < 0 or distance == height:
					if air != null:
						air.append({"i": i, "span": height})
					break
				continue
			var altitude := height - distance
			var floor_z := int(z[j])
			var top := floor_z
			var cargo: bool = c[j] > 0 or j == m.b
			# The low rim of the miniature does not add a storey to the tile.
			if cargo or j == m.bomb:
				top += 1
			if top < altitude:
				continue
			# The first surface consumes the ray. The opposite element
			# can receive it on its roof as well as at its base. A roof
			# contact never continues to a portal or a second footprint.
			var opposite: bool = (i == m.b and int(c[j]) > 0) or (int(c[i]) > 0 and j == m.b)
			if opposite and top == altitude and j != m.gold and j != m.bomb:
				paths.append({"i": i, "j": j, "d": d, "span": distance,
						"via": null, "live": true, "top_hit": true})
				break
			if floor_z == altitude and j == m.gold and _receive_in_court(g, m, i, d, windows):
				break
			if floor_z != altitude or j == m.gold or j == m.bomb:
				# Like-coloured enamel can be lit without becoming a live
				# landing. A side hit, wall or bomb has no such footprint.
				var stop := {"i": i, "j": j, "d": d, "span": distance, "top": top}
				if cargo and top == altitude and j not in [m.gold, m.bomb]:
					stop.merge({"top_hit": true, "live": true, "via": null})
				blocked.append(stop)
				break
			var via: Variant = null
			var land := j
			if m.portals.has(j) and is_free(m, j) and m.p != j:
				var exit_cell := portal_exit(m, j)
				var beyond := neighbor(m, exit_cell, d)
				if is_free(m, exit_cell) and m.p != exit_cell and beyond >= 0 and beyond != j \
						and (beyond not in m.gaps or i == m.b) \
						and z[beyond] == 0 and c[beyond] > -2 and m.gold != beyond and m.bomb != beyond:
					via = {"entrance": j, "exit": exit_cell, "source": i, "land": beyond, "blue": i == m.b}
					land = beyond
			paths.append({"i": i, "j": land, "d": d, "span": distance, "via": via,
					"live": c[land] > 0 or land == m.b})
			break
	return paths


static func projections(g: Dictionary, layer: int = -1) -> Array[Dictionary]:
	return trace(g, layer, [], [])


static func blocked_rays(g: Dictionary, layer: int = -1) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	trace(g, layer, hits, [])
	return hits


# The outer tile represents the complete courtyard. Its low rim and
# doorways govern walking, not moonlight arriving from above.
static func _receive_in_court(g: Dictionary, m: Dictionary, source: int, d: int, windows: Array) -> bool:
	if g.worlds.size() != 2:
		return false
	var room: Dictionary = g.worlds[1]
	var center: int = (int(room.h) >> 1) * int(room.w) + (int(room.w) >> 1)
	if room.c[center] == -2 or center == room.bomb:
		return false
	windows.append({"src": source, "dst": center, "layer": 1, "blue": source == m.b, "d": d})
	return true


static func window_rays(g: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if g.worlds.size() > 1:
		trace(g, 0, [], result)
	return result


# Shadows only carry the cat. Never turn a gap into ordinary terrain
# (cargo, pathfinding, undo and replays must all agree).
static func _bridge(g: Dictionary) -> void:
	var m: Dictionary = g.worlds[0]
	if m.gaps.is_empty():
		return
	m.bridge = -1
	for ray: Dictionary in projections(g, 0):
		if ray.i == m.b and m.gaps.has(ray.j):
			m.bridge = ray.j
			return


# A memory is the one visible landing before the turn. Only an actual
# landing can be remembered. A blocked ray never leaves a mark.
static func _water_footprint(g: Dictionary) -> Array[int]:
	var room: Dictionary = g.worlds[0]
	var tiles: Array[int] = []
	if room.b >= 0:
		for ray: Dictionary in projections(g, 0):
			if ray.i == room.b and ray.j not in room.gaps and ray.j != room.mirror and is_free(room, ray.j):
				tiles.append(ray.j)
				break
	return tiles


static func _special_contacts(g: Dictionary, fringe: Array[Array], paths: Array, windows: Array) -> void:
	var m: Dictionary = g.worlds[0]
	if not m.trace.is_empty():
		for cell: int in m.trace:
			if m.c[cell] > 0:
				fringe.append([0, cell, "memory", cell])
		for ray: Dictionary in paths:
			if ray.i != m.b and ray.j in m.trace:
				# Preserve the actual return path when a newly opened
				# portal feeds a fire shadow into the retained landing.
				fringe.append([0, int(ray.i), "memory", int(ray.j), ray.via])
	for ray: Dictionary in windows:
		var room: Dictionary = g.worlds[1]
		if ray.blue and room.c[ray.dst] > 0:
			fringe.append([1, int(ray.dst), "window", int(ray.dst)])
		elif not ray.blue and ray.dst == room.b:
			fringe.append([0, int(ray.src), "window", int(m.gold)])


# Side contact is a movement event. A flat board has no projected
# reach, so inspecting or rotating it must never invent a new contact.
# Water already travelling through a chain still spreads to its neighbours.
static func _new_contact(before: Dictionary, layer: int, crystal: int, target: int) -> bool:
	if before.is_empty():
		return false
	var prior: Dictionary = before.worlds[layer]
	return crystal != prior.b or prior.c[target] <= 0 or prior.z[crystal] != prior.z[target]


static func pulse(g: Dictionary, before: Dictionary = {}) -> Dictionary:
	var windows: Array[Dictionary] = []
	var blocked: Array[Dictionary] = []
	var paths := trace(g, 0, blocked, windows)
	var shadows_by_layer: Array = [paths]
	if g.worlds.size() > 1:
		var interior: Array[Dictionary] = []
		shadows_by_layer.append(interior)

	var state: Dictionary = copy_state(g)
	var frames: Array[Dictionary] = []
	var touched: Dictionary = {}
	var exits: Dictionary = {}
	var count_ref: Array[int] = [0]
	var fringe: Array[Array] = []

	for l in range((state["worlds"] as Array).size()):
		var m: Dictionary = state["worlds"][l]
		var echo := int(m.echo)
		# A drop quenches only the square it lands on. Afterwards that
		# fire joins the regular wave and can carry water to its neighbours.
		if echo >= 0 and int(m.c[echo]) > 0:
			fringe.append([l, echo, true])
		if int(m["b"]) >= 0:
			fringe.append([l, int(m["b"])])

	_special_contacts(g, fringe, paths, windows)
	while not fringe.is_empty():
		var batch: Dictionary = {}
		var batch_order: Array[int] = []
		var next_fringe: Array[Array] = []

		var get_frame := func(layer_idx: int) -> Dictionary:
			if not batch.has(layer_idx):
				batch[layer_idx] = {"layer": layer_idx, "waves": [], "changes": [], "count": 0}
				batch_order.append(layer_idx)
			return batch[layer_idx]

		var try_contact := func(layer_idx: int, from_i: int, to_j: int, d_idx: int, shadow: bool = false, stack: bool = false, mirror: bool = false, via: Variant = null, meet: Variant = null) -> bool:
			var room: Dictionary = state["worlds"][layer_idx]
			var rc: Array = room["c"]
			if to_j < 0 or to_j >= rc.size():
				return false
			if int(rc[to_j]) <= 0:
				return false
			var code: int = to_j + ROOM_STRIDE * layer_idx
			if touched.has(code):
				return false
			touched[code] = true
			var fr: Dictionary = get_frame.call(layer_idx)
			(fr["waves"] as Array).append({
				"layer": layer_idx,
				"from": from_i,
				"to": to_j,
				"d": d_idx,
				"shadow": shadow,
				"stack": stack,
				"fire_on_water": stack and bool(g["worlds"][layer_idx].get("fire_on_water", false)),
				"mirror": mirror,
				"via": via,
				"meet": meet
			})
			(fr["changes"] as Array).append({
				"layer": layer_idx,
				"i": to_j,
				"old": int(rc[to_j]),
				"after": -1,
				"n": 1,
				"stack": stack
			})
			rc[to_j] = -1
			if stack:
				room.erase("fire_on_water")
			(room["dye"] as Array)[to_j] = true
			next_fringe.append([layer_idx, to_j])
			count_ref[0] += 1
			return true

		for item in fringe:
			var l: int = int(item[0])
			var i: int = int(item[1])
			var m: Dictionary = state["worlds"][l]
			var mc: Array = m["c"]
			var mz: Array = m["z"]

			if item.size() >= 4:
				var conduit: Variant = item[4] if item.size() == 5 else null
				if try_contact.call(l, int(item[3]), i, 0, true, false, false, conduit):
					batch[l].waves.back()["special"] = item[2]
				continue
			if item.size() == 3:
				if try_contact.call(l, i, i, 0):
					batch[l].waves.back()["echo"] = true
				continue
			if i == int(m["b"]) and int(mc[i]) > 0:
				try_contact.call(l, i, i, 0, false, true, false, null, null)
				continue
			if i == int(m["b"]) and int(m["mirror"]) >= 0:
				try_contact.call(l, i, mirror_cell(m), 0, false, false, true, null, null)

			for d in range(4):
				var j: int = neighbor(m, i, d)
				if j >= 0 and mc[j] > 0 and int(mz[j]) == int(mz[i]):
					if i == m.b and not _new_contact(before, l, i, j):
						continue
					try_contact.call(l, i, j, d, false, false, false, null, null)

			var layer_shadows: Array = shadows_by_layer[l]
			for ray: Dictionary in layer_shadows:
				# Rays describe the instant before the cascade. A quenched fire
				# cannot send water along its former ray. A still-burning fire
				# can cast onto the water, and the crystal keeps its own ray.
				if i == ray.i and i != m.b:
					continue
				if not ray.live or (i != ray.i and i != ray.j):
					continue
				var forward: bool = i == ray.i
				var other := int(ray.j if forward else ray.i)
				var direction := int(ray.d) if forward else (int(ray.d) + 2) % 4
				# When both pieces cast light, their colours meet on the
				# lower piece itself. Its outgoing ray has its own target
				# and cannot redirect this contact past the obstruction.
				var joint: Variant = null
				if i == m.b and mz[ray.j] > 0 and ray.via == null and not ray.has("top_hit"):
					for lower: Dictionary in layer_shadows:
						if lower.i == ray.j and not lower.live and lower.via == null \
								and lower.j not in m.gaps and lower.j != m.mirror:
							joint = ray.j
							break
				if try_contact.call(l, i, other, direction, true, false, false, ray.via, joint) and ray.has("top_hit"):
					batch[l].waves.back()["top_hit"] = true

			for d_v in g["doors"]:
				var d: int = int(d_v)
				var gate_cell: int = int(g["gates"][d])
				var out_cell: int = mouth(g, d)
				var expected_i: int = gate_cell if l == 1 else out_cell
				if out_cell < 0 or i != expected_i or tile_height(g, 0, out_cell) != tile_height(g, 1, gate_cell):
					continue
				var target_j: int = out_cell if l == 1 else gate_cell
				var other_world: Dictionary = state["worlds"][1 - l]
				if int(other_world["c"][target_j]) <= 0:
					continue
				var toward: int = d if l == 1 else (d + 2) % 4
				var cur_fr: Dictionary = get_frame.call(l)
				(cur_fr["waves"] as Array).append({
					"layer": l,
					"from": i,
					"to": -1,
					"d": toward,
					"shadow": false,
					"stack": false,
					"mirror": false,
					"via": null,
					"meet": null
				})
				if l == 1:
					exits[d] = true
				var src_other: int = int(g["worlds"][0]["gold"]) if l == 1 else -1
				try_contact.call(1 - l, src_other, target_j, toward, false, false, false, null, null)

		for layer_key in batch_order:
			var fr: Dictionary = batch[layer_key]
			fr["count"] = count_ref[0]
			frames.append(fr)
		fringe = next_fringe

	var count: int = count_ref[0]
	# Resolve a newly exposed surface in this action, never on a later
	# unrelated move. A second pass can only run after removing a flame.
	var outer_before: Dictionary = g.worlds[0]
	var retrace := false
	if count > 0:
		# A quench on a roof can expose a lower receiver. Let the
		# first flame vanish before casting the next, separate beam.
		for ray: Dictionary in paths:
			if ray.has("top_hit") and touched.has(ray.j):
				retrace = true
				break
		for ray: Dictionary in blocked:
			if touched.has(ray.j):
				retrace = true
				break
		for cell: int in outer_before.portals:
			if touched.has(cell):
				retrace = true
				break
		if state.worlds.size() > 1:
			retrace = true
	if retrace:
		_bridge(state)
		var more: Dictionary = pulse(state)
		var more_count: int = int(more["count"])
		if more_count > 0:
			var base_count: int = count
			state["worlds"] = more["state"]["worlds"]
			count += more_count
			for k in (more["touched"] as Dictionary).keys():
				touched[k] = true
			for d_k in (more["exits"] as Dictionary).keys():
				exits[d_k] = true
			for fr_v in more["frames"]:
				var fr_copy: Dictionary = (fr_v as Dictionary).duplicate()
				fr_copy["count"] = int(fr_copy["count"]) + base_count
				frames.append(fr_copy)

	state["chain"] = count
	state["best"] = maxi(int(state["best"]), count)
	return {
		"state": state,
		"frames": frames,
		"touched": touched,
		"exits": exits,
		"count": count,
		"shadows": shadows_by_layer[int(g["layer"])],
		"shadows_by_layer": shadows_by_layer
	}


static func advance(g: Dictionary, l: int, i: int, d: int) -> Array[int]:
	var m: Dictionary = g["worlds"][l]
	var j: int = neighbor(m, i, d)
	if l == 1 and (g["gates"] as Dictionary).has(d) and i == int(g["gates"][d]):
		return [0, mouth(g, d)]
	if l == 0 and j >= 0 and j == int(m["gold"]) and is_door(g, d):
		return [1, int(g["gates"][(d + 2) % 4])]
	return [l, j]


static func scoop_row(g: Dictionary, row: Array, d: int) -> Variant:
	if int(g["layer"]) != 0 or not (g["gates"] as Dictionary).has(d):
		return null
	var n: int = -1
	for idx in range(row.size()):
		if String((row[idx] as Dictionary)["kind"]) == "gold":
			n = idx
			break
	if n < 0 or n + 1 >= row.size():
		return null
	var cargo: Dictionary = row[n + 1]
	var gold_mv: Dictionary = row[n]
	if int(cargo["l"]) != 0 or int(cargo["from"]) != int(gold_mv["to"]):
		return null

	var inner: Dictionary = g["worlds"][1]
	var back: int = (d + 2) % 4
	var moves: Array = row.slice(0, n + 1)
	var i: int = int(g["gates"][d])
	moves.append({
		"l": 0,
		"from": int(cargo["from"]),
		"to": i,
		"tl": 1,
		"kind": String(cargo["kind"])
	})
	while i >= 0 and i != int(inner["p"]) and int(inner["c"][i]) != -2:
		if is_free(inner, i):
			return moves
		var j: int = neighbor(inner, i, back)
		var kind_inner: String = "blue" if i == int(inner["b"]) else "red"
		moves.append({
			"l": 1,
			"from": i,
			"to": j,
			"tl": 1,
			"kind": kind_inner
		})
		i = j
	return null


static func shift_row(g: Dictionary, moves: Array) -> Array[Dictionary]:
	var worlds: Array[Dictionary] = []
	for m in g["worlds"]:
		worlds.append(copy_room(m))
	for n in range(moves.size() - 1, -1, -1):
		var mv: Dictionary = moves[n]
		var l: int = int(mv["l"])
		var tl: int = int(mv["tl"])
		var i: int = int(mv["from"])
		var j: int = int(mv["to"])
		var kind: String = String(mv["kind"])
		var src: Dictionary = worlds[l]
		var dst: Dictionary = worlds[tl]
		if kind == "red":
			dst["c"][j] = src["c"][i]
			src["c"][i] = -1 if bool(src["dye"][i]) else 0
		elif kind == "bomb":
			src["bomb"] = -1
			dst["bomb"] = j
		elif kind == "gold":
			src["gold"] = j
		else:
			src["b"] = -1
			dst["b"] = j
	return worlds


static func is_solid_wall(g: Dictionary, cell: int, d: int) -> bool:
	# A gate cuts out a single segment. Corners can push in either outward
	# direction, but a hole within the floor is never an exterior wall.
	if g.worlds.size() < 2 or d < 0 or d >= 4:
		return false
	var room: Dictionary = g.worlds[1]
	return cell >= 0 and cell < room.c.size() and int(room.c[cell]) != -2 \
		and neighbor(room, cell, d) < 0 and int(g.gates.get(d, -1)) != cell


static func drive_target(g: Dictionary, d: int) -> Dictionary:
	# Used for wall previews even when the cat is elsewhere.
	if g.worlds.size() < 2:
		return {"error": "先进入小院，再推墙"}
	var outer: Dictionary = g.worlds[0]
	var room: Dictionary = g.worlds[1]
	var has_wall := false
	for cell in room.c.size():
		if is_solid_wall(g, cell, d):
			has_wall = true
			break
	if not has_wall:
		return {"error": "贴着实墙向外推"}
	var to: int = neighbor(outer, int(outer["gold"]), d)
	if to < 0 or int(outer["c"][to]) == -2:
		return {"error": "墙外没有落脚点"}
	if outer.gaps.has(to) or not is_free(outer, to):
		return {"error": "有方块挡住了小院"}
	if int(outer["z"][to]) > int(outer["z"][int(outer["gold"])]):
		return {"error": "小院无法爬上高台"}
	return {"d": d, "to": to}


static func drive_box(g: Dictionary, side: int) -> Dictionary:
	if int(g["layer"]) != 1:
		return {"error": "先进入小院，再推墙"}
	var room: Dictionary = g["worlds"][1]
	if not is_solid_wall(g, int(room.p), side):
		return {"error": "贴着实墙向外推"}
	var target: Dictionary = drive_target(g, side)
	if target.has("error"):
		return target
	var outer: Dictionary = g["worlds"][0]
	var from_cell: int = int(outer["gold"])
	var to_cell: int = int(target["to"])
	var moves: Array = [{"l": 0, "tl": 0, "from": from_cell, "to": to_cell, "kind": "gold"}]
	var next_state: Dictionary = copy_state(g)
	next_state["steps"] = int(g["steps"]) + 1
	next_state["pushes"] = int(g["pushes"]) + 1
	next_state["worlds"][0]["gold"] = to_cell
	return {
		"type": "drive",
		"d": side,
		"gold": true,
		"from": from_cell,
		"to": to_cell,
		"moves": moves,
		"state": next_state
	}


# Contact across a drop consumes the fire, not the lower piece's next
# square. The lower piece stays put even at an edge, on ice or on a portal.
static func _lands_on_opposite(kind: String, room: Dictionary, i: int, drop: int) -> bool:
	return drop > 0 and ((kind == "red" and int(room["b"]) == i) or
			(kind == "blue" and int(room["c"][i]) > 0))


# Only moon-marked ice changes with the light. Derive the phase from view
# so undo, hints, and the orbit animation cannot keep different tide clocks.
static func can_glide(m: Dictionary, cell: int, view: int) -> bool:
	return not m.ice.is_empty() and m.ice[cell] and (view % 2 == 0 or not m.moon.has(cell))


static func coast_row(worlds: Array[Dictionary], moves: Array, d: int, view: int = 0) -> void:
	for n in range(moves.size() - 1, -1, -1):
		var v: Dictionary = moves[n]
		var tl: int = int(v["tl"])
		var m: Dictionary = worlds[tl]
		var start_cell: int = int(v["to"])
		if not can_glide(m, start_cell, view) or int(v["l"]) != tl or String(v["kind"]) == "gold":
			continue
		var i: int = start_cell
		var kind: String = String(v["kind"])
		while can_glide(m, i, view) and not m["portals"].has(i) and not v.get("impact", false) and not v.get("stack", false):
			var j: int = neighbor(m, i, d)
			if j < 0 or j == int(m["p"]) or int(m["c"][j]) == -2 or m.gaps.has(j):
				break
			var drop := int(m["z"][i]) - int(m["z"][j])
			if kind == "bomb" and (drop < 0 or (drop == 0 and int(m["c"][j]) > 0)):
				v["ignition"] = i
				v["impact"] = true
			elif _lands_on_opposite(kind, m, j, drop):
				v["stack"] = true
			elif drop < 0 or not is_free(m, j):
				break
			i = j
			v["glide"] = int(v.get("glide", 0)) + 1
		if i == start_cell:
			continue
		if kind == "red":
			m["c"][i] = m["c"][start_cell]
			m["c"][start_cell] = -1 if bool(m["dye"][start_cell]) else 0
		elif kind == "blue":
			m["b"] = i
		else:
			m["bomb"] = i
		v["to"] = i


static func movement_cost(sequence: String) -> int:
	# Routes use world directions regardless of keyboard, pointer or gamepad.
	return sequence.length()


static func move_piece(g: Dictionary, key: String) -> Dictionary:
	var l: int = int(g["layer"])
	var m: Dictionary = g["worlds"][l]
	var big: Dictionary = g["worlds"][0]

	if key == "Q" or key == "E":
		var spin: int = -1 if key == "Q" else 1
		var next_state: Dictionary = copy_state(g)
		next_state["view"] = (int(g["view"]) + spin + 4) % 4
		next_state["steps"] = int(g["steps"]) + 1
		return {
			"type": "orbit",
			"spin": spin,
			"free_turn": false,
			"moves": [],
			"state": next_state
		}

	var d: int = DIRS.find(key)
	if d < 0 or key.length() != 1:
		return {"error": "请换个方向"}

	if l == 1 and is_solid_wall(g, int(m["p"]), d):
		return drive_box(g, d)

	var adv: Array[int] = advance(g, l, int(m["p"]), d)
	var layer: int = adv[0]
	var p: int = adv[1]
	var cross: bool = (layer != l)
	if cross and p >= 0 and int(g.worlds[layer].c[p]) != -2:
		var gate_side := d if l == 1 else (d + 2) % 4
		if not level_threshold(g, gate_side):
			return {"error": "院内外同高，白猫才能进出"}
	var here: int = layer
	var i: int = p
	var moves: Array = []
	var scoop: bool = false

	while true:
		var w: Dictionary = g["worlds"][here]
		if i < 0 or int(w["c"][i]) == -2:
			var alternate: Variant = scoop_row(g, moves, d)
			if alternate != null:
				moves = alternate
				scoop = true
				break
		if i < 0:
			if not moves.is_empty():
				return {"error": "把方块对准金墙的缺口" if here == 1 else "前方没有空格，换个方向"}
			if cross:
				return {"error": "缺口外没有落脚点"}
			return {"error": "从金墙的缺口走出去" if l == 1 else "到边缘了，换个方向"}
		if int(w["c"][i]) == -2:
			if not moves.is_empty():
				return {"error": "前面有墙，换个方向推", "show_notice": false}
			return {"error": "前面没有路"}
		if w.gaps.has(i) and (i != w.bridge or not moves.is_empty()):
			return {"error": "前面没有路"}
		var has_lead: bool = not moves.is_empty()
		var lead: Dictionary = moves.back() if has_lead else {}
		if has_lead and lead["kind"] == "bomb":
			var rise := tile_height(g, here, i) - tile_height(g, int(lead["l"]), int(lead["from"]))
			if rise > 0 or (rise == 0 and int(w["c"][i]) > 0):
				lead["impact"] = true
				break
		if is_free(w, i):
			break
		if has_lead:
			var drop := tile_height(g, int(lead["l"]), int(lead["from"])) - tile_height(g, here, i)
			if _lands_on_opposite(String(lead["kind"]), w, i, drop):
				lead["stack"] = true
				break
		if moves.is_empty() and tile_height(g, here, i) != tile_height(g, l, int(m["p"])):
			return {"error": "站到和方块一样高的地方再推"}
		var kind: String = "red" if int(w["c"][i]) > 0 else ("blue" if i == int(w["b"]) else ("bomb" if i == int(w["bomb"]) else "gold"))
		var nxt: Array[int] = advance(g, here, i, d)
		moves.append({"l": here, "from": i, "to": nxt[1], "tl": nxt[0], "kind": kind})
		here = nxt[0]
		i = nxt[1]

	var stance: int = tile_height(g, l, int(m["p"]))
	var is_aligned := func(row_arr: Array) -> bool:
		for mv_v in row_arr:
			var mv: Dictionary = mv_v
			if tile_height(g, int(mv["l"]), int(mv["from"])) != stance:
				return false
		return true

	if not moves.is_empty() and not is_aligned.call(moves):
		var alternate: Variant = null if scoop else scoop_row(g, moves, d)
		if alternate == null or not is_aligned.call(alternate):
			return {"error": "前后的方块不在同一高度"}
		moves = alternate
		scoop = true

	if absi(stance - tile_height(g, layer, p)) > 1:
		return {"error": "每次只能跨一层台阶"}

	var is_uphill := func(row_arr: Array) -> bool:
		var gold_pos: int = int(big["gold"])
		for mv_v in row_arr:
			var mv: Dictionary = mv_v
			if String(mv["kind"]) == "gold":
				gold_pos = int(mv["to"])
				break
		for mv_v in row_arr:
			var mv: Dictionary = mv_v
			if mv.get("impact", false):
				continue
			if tile_height(g, int(mv["tl"]), int(mv["to"]), gold_pos) > tile_height(g, int(mv["l"]), int(mv["from"]), gold_pos):
				return true
		return false

	if is_uphill.call(moves):
		var alternate: Variant = null if scoop else scoop_row(g, moves, d)
		if alternate == null or not is_aligned.call(alternate) or is_uphill.call(alternate):
			return {"error": "方块只能顺着台阶往下推"}
		moves = alternate
		scoop = true

	var worlds: Array[Dictionary] = shift_row(g, moves)
	worlds[l]["p"] = -1
	worlds[layer]["p"] = p
	worlds[layer]["face"] = DX[d] if DX[d] != 0 else int(m["face"])
	var has_first: bool = not moves.is_empty()
	if not (m["ice"] as Array).is_empty() and has_first:
		coast_row(worlds, moves, d, int(g.view))
	for mv: Dictionary in moves:
		if mv.get("stack", false) and mv.kind == "red":
			# Transient rendering order. The first pulse removes this flag.
			worlds[int(mv.tl)]["fire_on_water"] = true

	var next_state: Dictionary = {
		"view": int(g["view"]),
		"layer": layer,
		"drive": bool(g["drive"]),
		"has_relief": bool(g.get("has_relief", false)),
		"worlds": worlds,
		"doors": g["doors"],
		"gates": g["gates"],
		"door": int(g["door"]),
		"gate": int(g["gate"]),
		"steps": int(g["steps"]) + 1,
		"pushes": int(g["pushes"]) + (1 if has_first else 0),
		"chain": int(g["chain"]),
		"best": int(g["best"])
	}
	var op: Dictionary = {"state": next_state, "d": d, "moves": moves, "scoop": scoop}

	if has_first:
		var fuse: Dictionary = moves[moves.size() - 1]
		var first: Dictionary = moves[0]
		if String(fuse["kind"]) == "bomb" and fuse.get("impact", false):
			var room: Dictionary = worlds[int(fuse["tl"])]
			op["type"] = "blast"
			op["blast"] = detonate(room, fuse)
			next_state["has_relief"] = (room["z"] as Array).max() > 0
			op["from"] = int(first["from"])
			op["to"] = int(first["to"])
			return op

	if cross:
		op["type"] = "leave" if l == 1 else "enter"
		op["follow"] = has_first
		op["red"] = has_first and String((moves[0] as Dictionary)["kind"]) == "red"
		op["from"] = p
		op["to"] = int((moves[0] as Dictionary)["to"]) if has_first else -1
		return op

	if not has_first:
		op["type"] = "walk"
		return op

	var first_mv: Dictionary = moves[0]
	var f_kind: String = String(first_mv["kind"])
	op["from"] = int(first_mv["from"])
	op["to"] = int(first_mv["to"])
	if int(first_mv["tl"]) != l:
		op["type"] = "unload" if l == 1 else "load"
		op["red"] = (f_kind == "red")
		return op
	if f_kind == "red":
		op["type"] = "slide"
		return op
	op["type"] = "push"
	op["gold"] = (f_kind == "gold")
	return op


# The recorded direction is in world space. A turn only changes the camera
# and the light. Use the same edge check for the arrow and the next step.
static func echo_step(m: Dictionary) -> int:
	var at := int(m.echo)
	var d := int(m.pending)
	if at < 0 or d < 0:
		return at
	var ahead := neighbor(m, at, d)
	if ahead < 0 or int(m.c[ahead]) == -2 or int(m.z[ahead]) > int(m.z[at]):
		return at
	return ahead


static func _advance_echo(op: Dictionary, key: String) -> void:
	# Resolve the cat and solid objects first. A door that is now occupied
	# can't carry the echo. Don't activate a ring just by waiting on it.
	var room: Dictionary = op.state.worlds[0]
	var start := int(room.echo)
	var via := echo_step(room)
	var end := via
	if via != start and room.portals.has(via) and is_free(room, via) and via != room.p and not portal_dormant(room, via):
		end = portal_exit(room, via)
	op["echo"] = {"from": start, "via": via, "to": end, "d": int(room.pending)}
	room.echo = end
	room.pending = DIRS.find(key)
	if op.has("warp"):
		# The echo moves during the walk, before the cat's teleport animation.
		var transit: Dictionary = op.warp.transit.worlds[0]
		transit.echo = end
		transit.pending = room.pending


# Only the echo is intangible. Check the board after a row moves and
# before a water pulse could hide an illegal landing by removing the fire.
static func player_has_ground(g: Dictionary) -> bool:
	var room: Dictionary = g.worlds[int(g.layer)]
	return is_free(room, int(room.p))


static func command_for(g: Dictionary, key: String) -> Dictionary:
	var op: Dictionary = move_piece(g, key)
	if op.has("error"):
		return op
	var transit: Dictionary = op["state"]
	var coast: Dictionary = transit.worlds[0]
	if coast.trait == "memory":
		if coast.b != g.worlds[0].b:
			coast.trace.clear()
		elif op.type == "orbit" and coast.trace.is_empty():
			coast.trace = _water_footprint(g)
	_bridge(transit)
	if coast.gaps.has(coast.p) and coast.p != coast.bridge:
		# A gold-edged bridge carries its rider to the next illuminated dock.
		# An unlit gap or an ordinary landing never catches the cat.
		if coast.trait != "ferry" or op.type != "orbit" or coast.p != g.worlds[0].bridge:
			return {"error": "先走到岸上，再转动棋盘"}
		if coast.bridge < 0:
			return {"error": "请换个方向", "show_notice": false}
		coast.p = coast.bridge
		op["ferry"] = true
	if not player_has_ground(transit):
		return {"error": "落脚点被方块占住了"}
	var outer: Dictionary = transit["worlds"][0]
	var rings: Array = outer["portals"]

	if not rings.is_empty():
		var crate_mv: Variant = null
		for mv_v in op["moves"]:
			var mv: Dictionary = mv_v
			if not mv.get("impact", false) and not mv.get("stack", false) and int(mv["tl"]) == 0 and rings.has(int(mv["to"])):
				crate_mv = mv
				break
		var actor_arrived: bool = int(outer["p"]) != int(g["worlds"][0]["p"]) and rings.has(int(outer["p"]))
		# Resolve occupancy after pushing the whole row. Blocked portals
		# behave like ordinary floor for both the player and every cargo.
		var entrance := int(crate_mv["to"]) if crate_mv != null else int(outer["p"])
		if (crate_mv != null or actor_arrived) and not portal_dormant(outer, entrance):
			var kind: String = String((crate_mv as Dictionary)["kind"]) if crate_mv != null else "player"
			var exit_cell: int = portal_exit(outer, entrance)
			var warped_state: Dictionary = copy_state(transit)
			var dest: Dictionary = warped_state["worlds"][0]
			if kind == "red":
				dest["c"][exit_cell] = outer["c"][entrance]
				dest["c"][entrance] = -1 if bool(outer["dye"][entrance]) else 0
			elif kind == "gold":
				dest["gold"] = exit_cell
			elif kind == "blue":
				dest["b"] = exit_cell
			elif kind == "bomb":
				dest["bomb"] = exit_cell
			else:
				dest["p"] = exit_cell
			if dest.b != outer.b:
				dest.trace.clear()
			_bridge(warped_state)
			if not player_has_ground(warped_state):
				return {"error": "落脚点被方块占住了"}
			op["warp"] = {
				"kind": kind,
				"entrance": entrance,
				"exit": exit_cell,
				"transit": transit
			}
			op["state"] = warped_state

	if int(outer.echo) >= 0 and key in DIRS:
		_advance_echo(op, key)
	elif String(op["type"]) == "walk" and not rings.has(int(g["worlds"][0]["p"])):
		return op

	var auto: Dictionary = pulse(op["state"], g)
	if int(auto["count"]) > 0:
		op["arrived"] = op["state"]
		op["state"] = auto["state"]
		op["auto"] = auto
	return op


static func walkable(m: Dictionary, through_portals: bool = false) -> Dictionary:
	var p_start: int = int(m["p"])
	var q: Array[int] = [p_start]
	var paths: Dictionary = {p_start: ""}
	var min_cell: int = p_start
	var head: int = 0
	var portals: Array = m["portals"]
	var z_arr: Array = m["z"]

	while head < q.size():
		var j: int = q[head]
		head += 1
		for d in range(4):
			var v: int = neighbor(m, j, d)
			if not is_free(m, v):
				continue
			if not z_arr.is_empty() and absi(int(z_arr[v]) - int(z_arr[j])) > 1:
				continue
			# Stepping into a ring costs one move, regardless of the height
			# at the far end. The cat has already vacated the previous cell.
			var exit_cell := portal_exit(m, v) if portals.has(v) else -1
			var active := is_free(m, exit_cell)
			if active and through_portals:
				v = exit_cell
			# Check the arrival, not the entrance. When starting on a ring,
			# the cat can step off it and then back onto it to cross again.
			if paths.has(v):
				continue
			if not active or through_portals:
				q.append(v)
			paths[v] = String(paths[j]) + DIRS.substr(d, 1)
			min_cell = mini(min_cell, v)
	return {"paths": paths, "min": min_cell}


static func path_to(m: Dictionary, dest: int) -> Variant:
	var paths: Dictionary = walkable(m)["paths"]
	# Prefer a local walk. Clicking a ring itself still targets its entrance.
	if paths.has(dest) or m.portals.is_empty() or m.portals.has(dest) or not is_free(m, dest):
		return paths.get(dest, null)
	return walkable(m, true).paths.get(dest, null)


# Commands in saves and solutions describe the projection in board-local
# space. Rotating the physical board clockwise turns that projection left.
# This swap is its own inverse, so playback can show the actual key as well.
static func turn_key(key: String) -> String:
	return "E" if key == "Q" else "Q"


# Movement follows the screen, including a deliberate inspection heading.
static func as_screen(g: Dictionary, d: int, orbit: bool = true, offset: int = 0) -> String:
	var heading := offset + (int(g.view) if orbit else 0)
	return DIRS.substr(posmod(d - heading, 4), 1)


static func screen_to_world_key(g: Dictionary, screen_key: String, orbit: bool = true, offset: int = 0) -> String:
	if screen_key in ["Q", "E"]:
		return turn_key(screen_key)
	var idx: int = DIRS.find(screen_key)
	if idx < 0:
		return screen_key
	var heading := offset + (int(g.view) if orbit else 0)
	return DIRS.substr(posmod(idx + heading, 4), 1)


# Keep the existing hint and rescue keys for small boards. '+' is outside
# the cell alphabet and tags exactly one following character as an upper cell.
static func _cell_key(i: int) -> String:
	return ALPHABET64[i] if i < 64 else "+" + ALPHABET64[i - 64]


static func layout_key(g: Dictionary) -> String:
	var k: String = "."
	for m in g["worlds"]:
		var mc: Array = m["c"]
		for i in range(mc.size()):
			if int(mc[i]) > 0:
				k += _cell_key(i)
		if not m.trace.is_empty():
			k += "^"
			for cell: int in m.trace:
				k += _cell_key(cell)
		if int(m["bomb"]) >= 0:
			k += "!" + _cell_key(int(m["bomb"]))
		if int(m.echo) >= 0:
			# Equal boards with a different recorded input have different futures.
			k += "@" + _cell_key(int(m.echo)) + str(int(m.pending) + 1)
		if m.get("breached", false):
			# Equal block positions on different reliefs are distinct puzzles.
			k += "~"
			for height in m["z"]:
				k += str(height)
		k += ":"
	return k


static func part_id(g: Dictionary, zone_override: int = -1) -> int:
	var layer: int = int(g["layer"])
	var zone: int = int(g["worlds"][layer]["p"]) if zone_override < 0 else zone_override
	var big: Dictionary = g["worlds"][0]
	# Reserve zero for no courtyard, hence the extra slot for gold + 1.
	var wide: bool = big.c.size() >= 64 or (g.worlds.size() > 1 and g.worlds[1].c.size() >= 64)
	var stride := ROOM_STRIDE if wide else 64
	var b_val: int = int(big["b"]) if int(big["b"]) >= 0 else (stride + int(g["worlds"][1]["b"]))
	var mask: int = 0
	for d_v in g["doors"]:
		mask |= (1 << int(d_v))
	return ((((layer * stride + int(big["gold"]) + 1) * (2 * stride) + b_val) * stride + zone) * 16 + mask) * 4 + int(g["view"])


# Include the current bridge as well as the actor, pending echo, terrain
# and cargo. A dry gap cannot be treated as a walkable tile by the search.
static func position_key(g: Dictionary) -> String:
	return layout_key(g) + "/" + str(part_id(g)) + "/" + str(g.worlds[0].bridge)


static func decode_route_table(encoded: String) -> PackedInt64Array:
	var out: PackedInt64Array = PackedInt64Array()
	var n: int = 0
	var step: int = 1
	for i in range(encoded.length()):
		var x: int = ALPHABET64.find(encoded.substr(i, 1))
		n += (x % 32) * step
		if x < 32:
			out.append(n)
			step = 1
		else:
			step *= 32
	return out


static func advice_from_routes(g: Dictionary, level_routes: Dictionary, decoded_cache: Dictionary) -> String:
	if remaining(g) == 0:
		return "done"
	var key: String = layout_key(g)
	if not level_routes.has(key):
		return ""
	var table: PackedInt64Array
	if decoded_cache.has(key):
		table = decoded_cache[key]
	else:
		table = decode_route_table(String(level_routes[key]))
		decoded_cache[key] = table

	var step: int = 8
	var id_val: int = part_id(g) * step
	var lo: int = 0
	var hi: int = table.size()
	while lo < hi:
		@warning_ignore("integer_division")
		var mid: int = (lo + hi) >> 1
		if table[mid] < id_val:
			lo = mid + 1
		else:
			hi = mid
	if lo < table.size() and table[lo] < id_val + step:
		return GAME_KEYS.substr(int(table[lo] % step), 1)
	return ""


static func replay(level: Dictionary, steps_str: String) -> Dictionary:
	var g: Dictionary = initial(level)
	for i in range(steps_str.length()):
		var k: String = steps_str.substr(i, 1)
		var op: Dictionary = command_for(g, k)
		if op.has("error"):
			return {"error": "%s @ step %d (%s): %s" % [String(level.get("name_zh", "?")), i, k, String(op["error"])], "state": g}
		g = op["state"]
	return {"state": g}
