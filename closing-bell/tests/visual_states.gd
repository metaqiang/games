extends SceneTree
## Run with a real renderer and a small window. Output resolution is independent.
## godot --path closing-bell/game --windowed --resolution 640x360 --audio-driver Dummy \
##   --script "$PWD/closing-bell/tests/visual_states.gd" -- /private/tmp/bell 1440 900 title trade
## Omit state names to capture every case. Use a separate directory for each size.
const Desk = preload("res://desk.gd")
const Scene = preload("res://desk.tscn")
const STATES := ["title", "resume", "palette", "setup", "short_tape", "long_tape", "first", "preview", "bell", "trade",
		"stable", "aim_left", "aim_right", "checked", "spent", "easy",
		"second", "contract", "audit", "late", "extreme", "settlement", "reward", "streak", "reroll"]
# Opening moves from the winning seed 1 run in pointer_test.gd.
const ROUTE := [
	9,14,21,32, 2,6,23,31, 7,1,20,31, 8,13,21,31,
	11,1,23,30, 5,13,22,31, 0,6,21,32, 5,13,21,31,
	0,6,21,32, 6,12,21,30, 0,12,22,30,
]

func _initialize() -> void:
	_run.call_deferred()

# Reproduce the reference screenshot, whose random seed isn't known.
# Only this case substitutes a recorded tape, hand and offer for the random draw.
func _reference(d: Desk) -> void:
	var g := d.game
	g.deltas.assign([5,-1,2,-2,6])
	g.original = g.deltas.duplicate()
	for i in 3:
		g.hand[i] = g._item(g.CARDS[[12,2,1][i]], "card")
	var deal: Array = g.CONTRACTS[7]
	g.contract = {"id":deal[0], "name":deal[1], "rule":deal[2], "reward":deal[3], "penalty":6}

func _prepare(d: Desk, state: String) -> bool:
	if state in ["stable", "aim_left", "aim_right", "checked", "spent", "easy"]:
		d.palette_chosen = true
		if not d.game.start(2026, 0 if state == "easy" else 1, 5): return false
		d._action("resume")
		d._action("choices")
		if state.begins_with("aim"):
			d._action("card0")
			d.aim = 0 if state=="aim_left" else 4
		if state in ["checked","spent"]:
			d._action("two")
			d._action("check_order")
			if state=="spent": d._action("one")
			return d.quote_known() == (state=="checked")
		return d.quote_known() == (state=="easy")
	if state in ["setup", "short_tape", "long_tape"]:
		d.palette_chosen = true
		d._action("new")
		d._action("difficulty2")
		d._action("candles3" if state == "short_tape" else "candles8")
		if state == "setup": return d.overlay == "setup"
		if not d.game.start(2026, d.next_difficulty, d.next_candles): return false
		d._action("resume")
		return d.game.deltas.size() == d.next_candles
	if state in ["title", "palette"]:
		if state == "palette": d._action("new")
		return true
	var moves: Array = []
	match state:
		"trade", "resume": moves = [20,30]
		"second", "contract": moves = [20,32]
		"streak": moves = [20,30,20]
		"reroll": moves = [20,30,20,16]
		"audit": moves = ROUTE.slice(0,12)
		"late", "extreme": moves = ROUTE
	if not d.game.restore({"version":3, "seed":"1", "moves":moves}): return false
	d.palette_chosen = true
	d._action("resume")
	match state:
		"resume":
			d.best = d.game.capital
			d._action("title")
			return d._running()
		"trade":
			_reference(d)
			return d.game.capital == 117 and d.game.preview(1,1).pnl == 10
		"preview":
			d._action("card0")
			d.aim = 0
		"contract":
			d._action("contract")
			return d.game.signed_contract
		"extreme":
			for action in ["card0","bar2","card1","bar2","short","two"]:
				d._action(action)
			return d.game.used.size() == 2
		"bell", "settlement", "reward":
			for action in ["card0","bar0","card1","bar4","two"]:
				d._action(action)
			if d.game.preview(1,2).bell_bonus != 6: return false
			d._process(1.6)
			if state != "bell": d._action("settle")
	return true

func _capture(view: SubViewport, state: String, path: String) -> bool:
	var d: Desk = Scene.instantiate()
	d.profile_path = "user://visual-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	d.score.playback_enabled = false
	view.add_child(d)
	d.foley.set_quiet(true)
	d.set_process_input(false)
	d.set_process(false)
	var ok := _prepare(d,state)
	if ok:
		d._process(0.57 if state == "settlement" else 1.6)
		if state == "reward": d._process(1.0)
		# Capture even if the window is occluded during a batch of previews.
		for frame in 3:
			if state in ["preview","aim_left"]: d.aim=0
			if state=="aim_right": d.aim=4
			d.queue_redraw()
			await process_frame
			RenderingServer.force_draw(false)
		var image := view.get_texture().get_image()
		ok = image != null and image.get_size() == view.size and image.save_png(path) == OK
	if FileAccess.file_exists(d.profile_path):
		DirAccess.remove_absolute(d.profile_path)
	d.free()
	return ok

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3 or DisplayServer.get_name() == "headless":
		printerr("Use a graphical display and pass -- OUTPUT_DIR WIDTH HEIGHT [", " ".join(STATES), "]")
		quit(2)
		return
	var size := Vector2i(args[1].to_int(),args[2].to_int())
	var states := args.slice(3) if args.size() > 3 else PackedStringArray(STATES)
	if size.x < 1 or size.y < 1 or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		printerr("Invalid size or output directory")
		quit(2)
		return
	var view := SubViewport.new()
	view.size = size
	# Match the game's canvas_items + expand policy at Retina resolutions.
	var scale := minf(size.x/Desk.ALL.size.x, size.y/Desk.ALL.size.y)
	view.size_2d_override = Vector2i((Vector2(size)/scale).round())
	view.size_2d_override_stretch = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	for state in states:
		var path := args[0].path_join(state+".png")
		if not state in STATES or not await _capture(view,state,path):
			printerr("Failed visual state: ", state)
			view.free()
			quit(1)
			return
		print("Saved ", path)
	view.free()
	quit()
