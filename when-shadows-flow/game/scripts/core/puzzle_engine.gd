class_name PuzzleEngine
extends RefCounted

## 100% deterministic puzzle engine faithfully porting every mechanic from demo.html
## (影子会流 / When Shadows Flow), with PC quality fix: rotating camera on flat rooms
## (has_relief == false) costs 0 steps while preserving full 80-level solution & hint compatibility.

const DIRS: String = "URDL"
const DX: Array[int] = [0, 1, 0, -1]
const DY: Array[int] = [-1, 0, 1, 0]
const DIR_NAMES_ZH: Array[String] = ["上", "右", "下", "左"]
const DIR_NAMES_EN: Array[String] = ["up", "right", "down", "left"]
const ALPHABET64: String = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
const GAME_KEYS: String = "URDLQE"


static func parse_room(rows: Array, rings_override: Variant = null) -> Dictionary:
	var h: int = rows.size()
	var w: int = String(rows[0]).length()
	var s: String = ""
	for row_v in rows:
		var row: String = String(row_v)
		assert(row.length() == w, "Inconsistent row width")
		s += row
	assert(w * h < 64, "Room cell count must be < 64")

	var p_idx: int = -1
	var b_idx: int = -1
	var bomb_idx: int = -1
	var gold_idx: int = -1
	var mirror_idx: int = -1
	var c: Array[int] = []
	var dye: Array[bool] = []
	var portals: Array[int] = []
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
		elif ch == "X":
			c[i] = -3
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
		"face": 1,
		"c": c,
		"dye": dye,
		"portals": portals,
		"ice": [],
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
		"drive": bool(level.get("drive", false)),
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
	return pulse(raw_state)["state"]


static func copy_room(m: Dictionary) -> Dictionary:
	return {
		"w": int(m["w"]),
		"h": int(m["h"]),
		"p": int(m["p"]),
		"b": int(m["b"]),
		"bomb": int(m["bomb"]),
		"gold": int(m["gold"]),
		"mirror": int(m["mirror"]),
		"face": int(m["face"]),
		"c": (m["c"] as Array).duplicate(),
		"dye": (m["dye"] as Array).duplicate(),
		"portals": m["portals"],
		"ice": m["ice"],
		"z": m["z"]
	}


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
	var cells: Array[int] = [target]
	for v in range(-1, 2):
		for u in range(-1, 2):
			if u == 0 and v == 0:
				continue
			if x + u < 0 or x + u >= w or y + v < 0 or y + v >= h:
				continue
			cells.append(target + u + v * w)
	return cells


static func rock_cluster(m: Dictionary, target: int) -> Array[int]:
	var c: Array = m["c"]
	if target < 0 or target >= c.size() or int(c[target]) != -3:
		return []
	var out: Array[int] = []
	for cell in blast_area(m, target):
		if int(c[cell]) == -3:
			out.append(cell)
	return out


static func is_free(m: Dictionary, i: int) -> bool:
	if i < 0:
		return false
	var c: Array = m["c"]
	if i >= c.size():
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
	return not is_free(m, portal_exit(m, i))


static func mouth(g: Dictionary, d: int = -999) -> int:
	var dir_use: int = int(g["door"]) if d == -999 else d
	var outer: Dictionary = g["worlds"][0]
	var gold: int = int(outer["gold"])
	if gold < 0 or dir_use < 0:
		return -1
	return neighbor(outer, gold, dir_use)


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
	if mir >= 0 and b >= 0:
		return 2 * mir - b
	return -1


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


static func projections(g: Dictionary, layer: int = -1) -> Array[Dictionary]:
	var l: int = int(g["layer"]) if layer < 0 else layer
	var paths: Array[Dictionary] = []
	if l != 0:
		return paths
	var m: Dictionary = g["worlds"][0]
	var z_arr: Array = m["z"]
	if z_arr.is_empty():
		return paths
	var d: int = (int(g["view"]) + 2) % 4
	var c: Array = m["c"]
	var portals: Array = m["portals"]

	for i in range(z_arr.size()):
		var span: int = int(z_arr[i])
		if span <= 0 or i == int(m["gold"]):
			continue
		if not (int(c[i]) > 0 or i == int(m["b"])):
			continue
		var j: int = i
		for _step in range(span):
			if j < 0:
				break
			j = neighbor(m, j, d)
		if j < 0:
			continue
		var ground: bool = int(z_arr[j]) == 0 and int(c[j]) > -2 and j != int(m["bomb"])
		if not ground or j == int(m["gold"]):
			continue
		var via: Variant = null
		if portals.has(j) and is_free(m, j) and int(m["p"]) != j:
			var exit_cell: int = portal_exit(m, j)
			var land: int = neighbor(m, exit_cell, d)
			if is_free(m, exit_cell) and int(m["p"]) != exit_cell and land >= 0 and land != j and int(z_arr[land]) == 0 and int(c[land]) > -2 and int(m["gold"]) != land and int(m["bomb"]) != land:
				via = {
					"entrance": j,
					"exit": exit_cell,
					"source": i,
					"land": land,
					"blue": i == int(m["b"])
				}
				j = land
		paths.append({
			"i": i,
			"j": j,
			"d": d,
			"span": span,
			"via": via,
			"live": int(c[j]) > 0 or j == int(m["b"])
		})
	return paths


static func pulse(g: Dictionary) -> Dictionary:
	var shadows_by_layer: Array = []
	for l in range((g["worlds"] as Array).size()):
		shadows_by_layer.append(projections(g, l))

	var state: Dictionary = copy_state(g)
	var frames: Array[Dictionary] = []
	var touched: Dictionary = {}
	var exits: Dictionary = {}
	var count_ref: Array[int] = [0]
	var fringe: Array[Array] = []

	for l in range((state["worlds"] as Array).size()):
		var m: Dictionary = state["worlds"][l]
		if int(m["b"]) >= 0:
			fringe.append([l, int(m["b"])])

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
			var code: int = to_j + 64 * layer_idx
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

			if i == int(m["b"]) and int(mc[i]) > 0:
				try_contact.call(l, i, i, 0, false, true, false, null, null)
				continue
			if i == int(m["b"]) and int(m["mirror"]) >= 0:
				try_contact.call(l, i, mirror_cell(m), 0, false, false, true, null, null)

			for d in range(4):
				var j: int = neighbor(m, i, d)
				if j >= 0 and int(mz[j]) == int(mz[i]):
					try_contact.call(l, i, j, d, false, false, false, null, null)

			var layer_shadows: Array = shadows_by_layer[l]
			if i == int(m["b"]) and layer_shadows.size() > 1:
				var water_sh: Variant = null
				for p_sh in layer_shadows:
					var sh: Dictionary = p_sh
					if int(sh["i"]) == i and sh["via"] == null and is_free(m, int(sh["j"])) and not (m["portals"] as Array).has(int(sh["j"])):
						water_sh = sh
						break
				if water_sh != null:
					var ws: Dictionary = water_sh
					for f_sh in layer_shadows:
						var fsh: Dictionary = f_sh
						if fsh["via"] == null and int(fsh["i"]) != i and int(fsh["j"]) == int(ws["j"]) and int(fsh["span"]) != int(ws["span"]):
							try_contact.call(l, i, int(fsh["i"]), int(ws["d"]), true, false, false, null, int(ws["j"]))

			for s_v in layer_shadows:
				var s: Dictionary = s_v
				if bool(s["live"]):
					if i == int(s["i"]):
						try_contact.call(l, i, int(s["j"]), int(s["d"]), true, false, false, s["via"], null)
					if i == int(s["j"]):
						try_contact.call(l, i, int(s["i"]), (int(s["d"]) + 2) % 4, true, false, false, s["via"], null)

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
	# Second pass if clearing a fire sitting on a portal opened a new shadow path
	var outer_before: Dictionary = g["worlds"][0]
	var outer_after: Dictionary = state["worlds"][0]
	var opened_ring: bool = false
	if count > 0:
		for p_v in outer_before["portals"]:
			var p_idx: int = int(p_v)
			if int(outer_before["c"][p_idx]) > 0 and int(outer_after["c"][p_idx]) <= 0:
				opened_ring = true
				break
	if opened_ring:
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


static func drive_target(g: Dictionary, d: int) -> Dictionary:
	var worlds: Array = g["worlds"]
	if worlds.size() < 2:
		return {"error": "请从实墙中间向外推"}
	var outer: Dictionary = worlds[0]
	var room: Dictionary = worlds[1]
	if (g["gates"] as Dictionary).has(d) or int(room["c"][rim_cell(room, d)]) == -2:
		return {"error": "请从实墙中间向外推"}
	var to: int = neighbor(outer, int(outer["gold"]), d)
	if to < 0 or int(outer["c"][to]) == -2:
		return {"error": "墙外没有落脚点"}
	if not is_free(outer, to):
		return {"error": "有方块挡住了小院"}
	if (outer["portals"] as Array).has(to):
		var exit_cell: int = portal_exit(outer, to)
		if exit_cell != int(outer["gold"]) and (not is_free(outer, exit_cell) or int(outer["p"]) == exit_cell):
			return {"error": "先清空传送门出口"}
	if int(outer["z"][to]) > int(outer["z"][int(outer["gold"])]):
		return {"error": "小院无法爬上高台"}
	return {"d": d, "to": to}


static func drive_box(g: Dictionary, side: int) -> Dictionary:
	if not bool(g["drive"]):
		return {"error": "这座小院不能从内部推动"}
	if int(g["layer"]) != 1:
		return {"error": "先进入小院，再推墙"}
	var room: Dictionary = g["worlds"][1]
	var found_d: int = -1
	for v in range(4):
		if rim_cell(room, v) == int(room["p"]) and not (g["gates"] as Dictionary).has(v):
			found_d = v
			break
	if found_d < 0 or found_d != side:
		return {"error": "站在实墙中间，向外推"}
	var target: Dictionary = drive_target(g, found_d)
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
		"d": found_d,
		"gold": true,
		"from": from_cell,
		"to": to_cell,
		"moves": moves,
		"state": next_state
	}


static func coast_row(worlds: Array[Dictionary], moves: Array, d: int) -> void:
	for n in range(moves.size() - 1, -1, -1):
		var v: Dictionary = moves[n]
		var tl: int = int(v["tl"])
		var m: Dictionary = worlds[tl]
		var ice_arr: Array = m["ice"]
		var start_cell: int = int(v["to"])
		if ice_arr.is_empty() or not bool(ice_arr[start_cell]) or int(v["l"]) != tl or String(v["kind"]) == "gold":
			continue
		var i: int = start_cell
		var kind: String = String(v["kind"])
		while bool(ice_arr[i]):
			var j: int = neighbor(m, i, d)
			if j < 0 or j == int(m["p"]) or int(m["z"][j]) > int(m["z"][i]):
				break
			if not is_free(m, j) and not (kind == "bomb" and int(m["c"][j]) == -3):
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


static func move_piece(g: Dictionary, key: String) -> Dictionary:
	var l: int = int(g["layer"])
	var m: Dictionary = g["worlds"][l]
	var big: Dictionary = g["worlds"][0]

	if key == "Q" or key == "E":
		var spin: int = -1 if key == "Q" else 1
		var next_state: Dictionary = copy_state(g)
		next_state["view"] = (int(g["view"]) + spin + 4) % 4
		# PC improvement: rotating view on completely flat rooms (no heights/shadows) costs 0 steps!
		var step_cost: int = 1 if bool(g.get("has_relief", false)) else 0
		next_state["steps"] = int(g["steps"]) + step_cost
		return {
			"type": "orbit",
			"spin": spin,
			"free_turn": step_cost == 0,
			"moves": [],
			"state": next_state
		}

	var d: int = DIRS.find(key)
	if d < 0 or key.length() != 1:
		return {"error": "请换个方向"}

	if l == 1 and bool(g["drive"]) and int(m["p"]) == rim_cell(m, d) and not (g["gates"] as Dictionary).has(d):
		return drive_box(g, d)

	var adv: Array[int] = advance(g, l, int(m["p"]), d)
	var layer: int = adv[0]
	var p: int = adv[1]
	var cross: bool = (layer != l)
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
				return {"error": "把方块对准金门" if here == 1 else "前方没有空格，换个方向"}
			if cross:
				return {"error": "门外没有空格"}
			return {"error": "从金色开口离开" if l == 1 else "到边缘了，换个方向"}
		if int(w["c"][i]) == -2:
			return {"error": "前面有墙，换个方向推" if not moves.is_empty() else "前面没有路"}
		if is_free(w, i):
			break
		var has_lead: bool = not moves.is_empty()
		var lead: Dictionary = moves[moves.size() - 1] if has_lead else {}
		if int(w["c"][i]) == -3:
			if has_lead and String(lead["kind"]) == "bomb":
				break
			return {"error": "裂岩需要炸弹才能炸开"}
		if has_lead and String(lead["kind"]) == "blue" and int(w["c"][i]) > 0 and tile_height(g, int(lead["l"]), int(lead["from"])) == tile_height(g, here, i) + 1:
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
			return {"error": "站到和方块一样高的地方再推"}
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
		coast_row(worlds, moves, d)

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
		if String(fuse["kind"]) == "bomb" and int(worlds[int(fuse["tl"])]["c"][int(fuse["to"])]) == -3:
			var room: Dictionary = worlds[int(fuse["tl"])]
			var rocks: Array[int] = rock_cluster(room, int(fuse["to"]))
			for r_idx in rocks:
				room["c"][r_idx] = -1 if bool(room["dye"][r_idx]) else 0
			room["bomb"] = -1
			op["type"] = "blast"
			op["blast"] = {
				"layer": int(fuse["tl"]),
				"from": int(fuse["from"]),
				"target": int(fuse["to"]),
				"rocks": rocks
			}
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


static func command_for(g: Dictionary, key: String) -> Dictionary:
	var op: Dictionary = move_piece(g, key)
	if op.has("error"):
		return op
	var transit: Dictionary = op["state"]
	var outer: Dictionary = transit["worlds"][0]
	var rings: Array = outer["portals"]

	if not rings.is_empty():
		var crate_mv: Variant = null
		for mv_v in op["moves"]:
			var mv: Dictionary = mv_v
			if int(mv["tl"]) == 0 and rings.has(int(mv["to"])):
				crate_mv = mv
				break
		var actor_arrived: bool = int(outer["p"]) != int(g["worlds"][0]["p"]) and rings.has(int(outer["p"]))
		if crate_mv != null or (actor_arrived and not portal_dormant(outer, int(outer["p"]))):
			var entrance: int = int((crate_mv as Dictionary)["to"]) if crate_mv != null else int(outer["p"])
			var kind: String = String((crate_mv as Dictionary)["kind"]) if crate_mv != null else "player"
			var exit_cell: int = portal_exit(outer, entrance)
			if not is_free(outer, exit_cell) or int(outer["p"]) == exit_cell:
				return {"error": "先清空传送门出口"}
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
			op["warp"] = {
				"kind": kind,
				"entrance": entrance,
				"exit": exit_cell,
				"transit": transit
			}
			op["state"] = warped_state

	if String(op["type"]) == "walk" and not rings.has(int(g["worlds"][0]["p"])):
		return op

	var auto: Dictionary = pulse(op["state"])
	if int(auto["count"]) > 0:
		op["arrived"] = op["state"]
		op["state"] = auto["state"]
		op["auto"] = auto
	return op


static func walkable(m: Dictionary) -> Dictionary:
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
			if not is_free(m, v) or paths.has(v):
				continue
			if not z_arr.is_empty() and absi(int(z_arr[v]) - int(z_arr[j])) > 1:
				continue
			if not portals.has(v) or portal_dormant(m, v):
				q.append(v)
			paths[v] = String(paths[j]) + DIRS.substr(d, 1)
			min_cell = mini(min_cell, v)
	return {"paths": paths, "min": min_cell}


static func path_to(m: Dictionary, dest: int) -> Variant:
	var paths: Dictionary = walkable(m)["paths"]
	return paths.get(dest, null)


static func as_screen(g: Dictionary, d: int) -> String:
	return DIRS.substr((d - int(g["view"]) + 4) % 4, 1)


static func screen_to_world_key(g: Dictionary, screen_key: String) -> String:
	var idx: int = DIRS.find(screen_key)
	if idx < 0:
		return screen_key
	return DIRS.substr((idx + int(g["view"])) % 4, 1)


static func wall_push_key(g: Dictionary) -> String:
	if not bool(g["drive"]) or int(g["layer"]) != 1:
		return ""
	var m: Dictionary = g["worlds"][1]
	for d in range(4):
		if int(m["p"]) == rim_cell(m, d) and not drive_target(g, d).has("error"):
			return as_screen(g, d)
	return ""


static func layout_key(g: Dictionary) -> String:
	var k: String = "."
	for m in g["worlds"]:
		var mc: Array = m["c"]
		for i in range(mc.size()):
			if int(mc[i]) > 0:
				k += ALPHABET64.substr(i, 1)
		if int(m["bomb"]) >= 0:
			k += "!" + ALPHABET64.substr(int(m["bomb"]), 1)
		var has_rock: bool = false
		for v in mc:
			if int(v) == -3:
				has_rock = true
				break
		if has_rock:
			k += "~"
			for i in range(mc.size()):
				if int(mc[i]) == -3:
					k += ALPHABET64.substr(i, 1)
		k += ":"
	return k


static func part_id(g: Dictionary, zone_override: int = -1) -> int:
	var layer: int = int(g["layer"])
	var zone: int = int(g["worlds"][layer]["p"]) if zone_override < 0 else zone_override
	var big: Dictionary = g["worlds"][0]
	var b_val: int = int(big["b"]) if int(big["b"]) >= 0 else (64 + int(g["worlds"][1]["b"]))
	var mask: int = 0
	for d_v in g["doors"]:
		mask |= (1 << int(d_v))
	return ((((layer * 64 + int(big["gold"]) + 1) * 128 + b_val) * 64 + zone) * 16 + mask) * 4 + int(g["view"])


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
