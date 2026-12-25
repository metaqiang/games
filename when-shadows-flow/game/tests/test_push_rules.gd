extends SceneTree

## Godot --headless --path game --script res://tests/test_push_rules.gd
## Small independent fixtures survive renumbering or replacing the campaign.
const Rules := preload("res://scripts/core/puzzle_engine.gd")
var checks := 0
var failures := 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("Push failure: ", message)


func _init() -> void:
	for d in 4:
		for drop in [1, 2]:
			for fire_on_top in [false, true]:
				check_drop(d, drop, fire_on_top)
	check_rows()
	check_portals()
	check_courtyard_walls()
	check_courtyard_threshold()
	check_chasing_light()
	print("Push checks %d, failures %d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func check_drop(d: int, drop: int, fire_on_top: bool) -> void:
	var g := Rules.initial({"map": [".....", ".....", "..@..", ".....", "....."]})
	var room: Dictionary = g.worlds[0]
	var key := Rules.DIRS.substr(d, 1)
	var label := "%s drop %d fire_on_top=%s" % [key, drop, fire_on_top]
	var src := Rules.neighbor(room, room.p, d)
	var dst := Rules.neighbor(room, src, d)
	# Face the light across the line of travel so the case starts unresolved.
	g.view = (d + 1) % 4
	g.has_relief = true
	room.z[room.p] = drop
	room.z[src] = drop
	room.b = dst if fire_on_top else src
	room.c[src if fire_on_top else dst] = 1
	var before := g.duplicate(true)
	var op := Rules.command_for(g, key)
	check(not op.has("error") and op.has("auto"), label)
	if not op.has("auto"):
		return
	var wave: Dictionary = op.auto.frames[0].waves[0]
	var final: Dictionary = op.state.worlds[0]
	check(g == before, "mutated input " + label)
	check(op.moves.size() == 1 and op.moves[0].to == dst, "displaced bottom block " + label)
	check(op.state.steps == 1 and op.state.pushes == 1 and final.p == src, "cost " + label)
	check(wave.stack and wave.to == dst and wave.fire_on_water == fire_on_top, "cause " + label)
	check(op.arrived.worlds[0].get("fire_on_water", false) == fire_on_top, "layer order " + label)
	check(final.b == dst and final.c[dst] == -1 and final.dye[dst], "landing " + label)
	check(not final.has("fire_on_water") and Rules.remaining(op.state) == 0, "settled " + label)


func check_rows() -> void:
	var row := Rules.replay({"map": ["@11."]}, "R")
	check(not row.has("error") and row.state.worlds[0].c == [0, 0, 1, 1], "level row")
	var uneven := Rules.replay({"map": ["@11."], "relief": ["1100"]}, "R")
	check(String(uneven.get("error", "")).contains("前后的方块"), "uneven row feedback")
	var uphill := Rules.replay({"map": ["@1."], "relief": ["001"]}, "R")
	check(uphill.has("error"), "pushed a fire uphill")
	var row_drop := Rules.replay({"map": ["@11B"], "relief": ["1110"]}, "R")
	check(not row_drop.has("error") and row_drop.state.worlds[0].b == 3 and row_drop.state.chain == 1
		and row_drop.state.worlds[0].c[2] == 1, "cascade crossed the height boundary")
	var cascade := Rules.replay({"map": ["@B111"], "relief": ["11000"]}, "R")
	check(not cascade.has("error") and cascade.state.chain == 3 and Rules.remaining(cascade.state) == 0, "cascade on landing")
	for line in ["@1IB", "@BI1"]:
		var slide := Rules.command_for(Rules.initial({"map": [line], "relief": ["2220"]}), "R")
		check(slide.has("auto") and slide.moves[0].get("glide", 0) == 1
			and slide.state.worlds[0].b == 3 and Rules.remaining(slide.state) == 0, "ice drop " + line)
	var ice := Rules.replay({"map": ["@1B."], "relief": ["1100"], "ice": [2]}, "R")
	check(not ice.has("error") and ice.state.worlds[0].b == 2
		and Rules.remaining(ice.state) == 0, "continued sliding through a crystal")


func check_portals() -> void:
	for piece in ["B", "1", "!", "G"]:
		for blocked in [false, true]:
			var level := {"map": ["@" + piece + "O." + ("1" if blocked else ".")], "rings": [2, 4]}
			if piece == "G":
				level.merge({"inside": ["...", ".B.", "..."], "door": "U"})
			var op := Rules.command_for(Rules.initial(level), "R")
			check(not op.has("error") and op.has("warp") != blocked, "portal with " + piece)
			if op.has("error"):
				continue
			var m: Dictionary = op.state.worlds[0]
			var dst := 2 if blocked else 4
			var found: bool = m.c[dst] > 0 if piece == "1" else m[{"B": "b", "!": "bomb", "G": "gold"}[piece]] == dst
			check(found and m.p == 1 and (not blocked or m.c[4] == 1), "lost cargo " + piece)
	var seq := Rules.replay({"map": ["@BO.1"], "rings": [2, 4]}, "RR")
	check(not seq.has("error") and seq.state.worlds[0].p == 2 and seq.state.worlds[0].b == 3
		and Rules.remaining(seq.state) == 0, "push through occupied exit")
	var actor := Rules.command_for(Rules.initial({"map": ["@B.."], "rings": [1, 2]}), "R")
	check(not actor.has("error") and not actor.has("warp") and actor.state.worlds[0].b == 2, "cat blocking exit")
	var drive := Rules.initial({"map": ["@GO.1"], "rings": [2, 4], "inside": ["...", ".B.", "..."],
		"door": "U", "drive": true})
	drive.layer = 1
	drive.worlds[0].p = -1
	drive.worlds[1].p = 5
	var moved := Rules.command_for(drive, "R")
	check(not moved.has("error") and not moved.has("warp") and moved.state.worlds[0].gold == 2, "drive onto dormant portal")
	var glide := Rules.command_for(Rules.initial({"map": ["@BII.1"], "rings": [3, 5]}), "R")
	check(not glide.has("error") and not glide.has("warp") and glide.state.worlds[0].b == 3, "glide onto dormant portal")
	for entrance in [1, 2]:
		var landing := Rules.command_for(Rules.initial({"map": ["@1B.."], "relief": ["11000"], "rings": [entrance, 4]}), "R")
		check(landing.has("auto") and landing.has("warp") == (entrance == 1) and landing.state.worlds[0].b == 2
			and landing.auto.frames[0].waves[0].fire_on_water, "landing and portal order")


func check_courtyard_walls() -> void:
	var level := {"map": [".....", "..@..", "..G..", ".....", "....."],
		"inside": [".....", ".....", "..B..", ".....", "....."], "door": "URDL"}
	var g: Dictionary = Rules.replay(level, "D").state
	var room: Dictionary = g.worlds[1]
	var outer: Dictionary = g.worlds[0]
	for d in 4:
		var key := Rules.DIRS.substr(d, 1)
		var target := Rules.neighbor(outer, outer.gold, d)
		room.p = g.gates[d]
		var exit_op := Rules.command_for(g, key)
		check(not Rules.is_solid_wall(g, room.p, d) and exit_op.get("type") == "leave"
			and exit_op.state.worlds[0].p == target, "exit via actual gate " + key)
		check(Rules.drive_target(g, d).get("to") == target, "wall preview beside gate " + key)
		# Try both the segment next to the door and a corner, in every view.
		for cell in [[1, 9, 23, 15][d], [0, 4, 24, 20][d]]:
			room.p = cell
			for view in 4:
				g.view = view
				var before := g.duplicate(true)
				var op := Rules.command_for(g, Rules.screen_to_world_key(g, Rules.as_screen(g, d)))
				check(op.get("type") == "drive" and op.d == d and op.state.worlds[0].gold == target
					and op.state.layer == 1 and op.state.worlds[1].p == cell and op.state.view == view
					and op.state.steps == g.steps + 1 and op.state.pushes == g.pushes + 1 and g == before,
					"drive and undo snapshot %s at %d view %d" % [key, cell, view])
	g.view = 0
	room.p = 1
	room.c[6] = -2
	check(not Rules.is_solid_wall(g, 6, 0) and Rules.command_for(g, "D").has("error"), "interior hole drove courtyard")
	for obstacle in [-2, 1]:
		outer.c[7] = obstacle
		check(Rules.command_for(g, "U").has("error"), "drove into outside hole or fire")
	outer.c[7] = 0
	outer.z[7] = 1
	check(Rules.command_for(g, "U").has("error"), "drove uphill")
	outer.z[7] = 0
	outer.ice.resize(outer.c.size())
	outer.ice.fill(false)
	outer.ice[7] = true
	var ice := Rules.command_for(g, "U")
	check(ice.get("type") == "drive" and ice.state.worlds[0].gold == 7, "gold slid on ice")
	outer.portals.assign([7, 21])
	var warp := Rules.command_for(g, "U")
	check(warp.has("warp") and warp.warp.kind == "gold" and warp.warp.transit.worlds[0].gold == 7
		and warp.state.worlds[0].gold == 21 and warp.state.worlds[1].p == 1, "courtyard portal transit")


func check_courtyard_threshold() -> void:
	# L20's east gate is one step below the cat. A terrace step is legal
	# on open ground, but the gate and its landing must be exactly level.
	for landing in 3:
		var outside := Rules.initial({"map": [".G@."], "relief": ["01%d1" % landing],
			"inside": ["...", ".B.", "..."], "door": "R"})
		var inside := Rules.copy_state(outside)
		inside.layer = 1
		inside.worlds[0].p = -1
		inside.worlds[1].p = inside.gates[1]
		check(Rules.command_for(outside, "R").get("type") == "walk", "ordinary terrace step")
		for view in 4:
			var label := "landing %d gate 1 view %d" % [landing, view]
			var before_out := outside.duplicate(true)
			var before_in := inside.duplicate(true)
			var enter := Rules.command_for(outside, Rules.screen_to_world_key(outside, "LDRU".substr(view, 1)))
			var leave := Rules.command_for(inside, Rules.screen_to_world_key(inside, "RULD".substr(view, 1)))
			if landing == 1:
				check(enter.get("type") == "enter" and enter.state.layer == 1
					and enter.state.worlds[1].p == inside.gates[1], "level entrance " + label)
				check(leave.get("type") == "leave" and leave.state.layer == 0
					and leave.state.worlds[0].p == 2, "level exit " + label)
			else:
				check(enter.has("error") and not enter.has("state"), "uneven entrance " + label)
				check(leave.has("error") and not leave.has("state"), "uneven exit " + label)
			check(outside == before_out and inside == before_in, "gate mutated input " + label)
			outside = Rules.command_for(outside, "E").state
			inside = Rules.command_for(inside, "E").state


func check_chasing_light() -> void:
	# Regression from the original Chasing Light. The cat and fire are both
	# two levels up, the crystal is one level down from the fire.
	var level := {"map": ["#..11###", "...111.#", "..B..1..", "......@.", "#......#", "##..#..#"],
		"relief": ["00022000", "00022200", "00122222", "00012222", "00001110", "00000000"]}
	var result := Rules.replay(level, "ULLL")
	var board: Dictionary = result.state.worlds[0]
	check(not result.has("error") and board.p == 19 and board.b == 18 and board.dye[18]
		and Rules.remaining(result.state) == 5, "Chasing Light left push")
