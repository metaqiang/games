extends SceneTree
## Run with a real renderer and a small window. Output resolution is independent.
## godot --path closing-bell/game --windowed --resolution 640x360 --audio-driver Dummy \
##   --script "$PWD/closing-bell/tests/visual_states.gd" -- /private/tmp/bell 1440 900 title trade
## Omit state names to capture every case. Use a separate directory for each size.
const Desk = preload("res://desk.gd")
const Scene = preload("res://desk.tscn")
const STATES := ["title", "four", "upgrade", "upgraded", "terminal", "figures", "pad_help", "binder", "fork", "exchange", "map", "map_hover", "fold", "calm_deck", "swing", "archive", "language", "menu", "desk_menu", "help", "leverage", "deck", "legacy_deck", "stars", "controls", "confirm", "receipt", "refund", "stopped", "alternate", "press", "spend", "payout", "teach", "learn", "lesson_two", "lesson_three", "study", "study_order", "bounty", "bonus", "won", "lost", "resume", "palette", "setup", "short_tape", "long_tape", "first", "preview", "bell", "trade",
		"stable", "aim_left", "aim_right", "easy",
		"second", "contract", "audit", "late", "extreme", "settlement", "reward", "streak", "reroll"]
# Opening moves from the winning seed 1 run in pointer_test.gd.
const ROUTE := [
	9,14,21,32, 2,6,23,31, 7,1,20,31, 8,13,21,31,
	11,1,23,30, 5,13,22,31, 0,6,21,32, 5,13,21,31,
	0,6,21,32, 6,12,21,30, 0,12,22,30,
]

func _initialize() -> void:
	if DisplayServer.get_name() != "headless": root.mode = Window.MODE_MINIMIZED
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
	if state=="pad_help":
		d.controls.pad=true
		d._action("help")
		d._action("guide_keys")
		return d.overlay=="help"
	if state in ["four","upgrade","upgraded","terminal"]:
		d.palette_chosen=true
		if not d.game.start(2026): return false
		d._action("resume")
		if state=="terminal": d._action("menu")
		elif state=="four": d._action("four")
		else:
			d._action("settle")
			d._process(4.0)
			d._action("route2")
			if not d.game.upgrading(): return false
			if state=="upgraded": d._action("pick0")
		return true
	if state=="figures":
		if not d.game.start(2026,2,8): return false
		d.palette_chosen=true
		d.game.capital=1234
		d._go_trade()
		return true
	if state in ["archive","menu", "help", "leverage", "controls", "stars"]:
		if state=="stars": d.stars.assign(["eclipse"])
		if state=="controls": d._action("menu")
		d._action("help" if state=="leverage" else state)
		if state=="leverage":
			d._action("guide_page2")
			d._action("guide_try")
		return d.overlay!=""
	if state in ["desk_menu", "legacy_deck", "confirm", "stopped", "alternate"]:
		d.palette_chosen = true
		var moves := [40,54] if state == "alternate" else [20,30]
		if not d.game.restore({"version":4, "seed":"1", "difficulty":1, "candles":5, "moves":moves}): return false
		d._action("resume")
		match state:
			"desk_menu": d._action("menu")
			"legacy_deck": d._action("deck")
			"confirm": d._action("daily")
			"stopped": d._action("two")
		return true
	if state == "language":
		d._action("language")
		return d.overlay == "language"
	if state.begins_with("study"):
		d._action("study")
		d.studies.go(4 if state == "study" else 7)
		if state == "study_order":
			d.studies.act(d, "play1")
			d.studies.act(d, "lane3")
		return d.overlay == "study"
	if state in ["fork","exchange","map","map_hover","fold","calm_deck","swing","binder","deck"]:
		d.palette_chosen=true
		if not d.game.start(2026): return false
		d._action("resume")
		if state in ["map","map_hover"]:
			d._action("map")
			if state=="map_hover": d.hover="place_press"
		elif state=="fold": d.hover="map"
		elif state in ["binder","deck","calm_deck"]:
			d.calm=state=="calm_deck"
			d._action("deck")
		elif state!="swing":
			d._action("settle")
			d._process(4.0)
			if state=="exchange": d._action("route1")
			else: d.Itinerary.key_input(d,KEY_RIGHT)
		return true
	if state in ["teach", "learn", "lesson_two", "lesson_three"]:
		d.palette_chosen = true
		if not d.game.start(2026): return false
		var nights := 2 if state == "lesson_three" else (1 if state == "lesson_two" else 0)
		for i in nights:
			if not d.Market.Route._trade(d.game): return false
			if d.game.needs_route(): d.game.choose_route(1)
			if not d.game.pick(0): return false
		d._action("resume")
		if state == "learn":
			var move := d.game.opening_hint
			d._action("card%d" % move.x)
			d._action("bar%d" % move.y)
		return d.screen == "trade"
	if state in ["bounty", "bonus", "spend", "payout", "receipt", "refund"]:
		if not d.game.restore({"version":4, "seed":"0", "difficulty":1, "candles":5, "moves":[52,41,21,32,15,52,22]}): return false
		d.palette_chosen = true
		d._action("resume")
		if state == "bonus":
			d._action("bounty")
			d._action("spend")
			d._action("pick2")
			return d.game.bounty_active
		if state == "spend": d.hover = "reroll"
		elif state == "receipt": d._action("details")
		elif state == "refund": d._action("bounty")
		elif state == "payout": d.hover = "details"
		else: d.hover = "pick0"
		return d.game.can_bounty()
	if state in ["won", "lost"]:
		# Both are legal runs. Seed 13 misses by $6 at 2x but survives at 1x.
		var win := state == "won"
		var save := {"version":3, "seed":"1", "moves":ROUTE + [2, 7]} if win else {
			"version":4, "difficulty":1, "candles":5, "seed":"13", "moves":[44,48,21,30,20,30,20,30]}
		if not d.game.restore(save): return false
		d.palette_chosen = true
		d._action("resume")
		d.ledger = [130,168,214,250,324,373,437,473,533,591,631] if win else [128,149,169]
		d.run_nights_settled = d.ledger.size()
		d.run_total_cards = 22 if win else 2
		d._action("two")
		d._action("settle")
		d._process(4.0)
		return d.screen == state
	if state in ["stable", "aim_left", "aim_right", "easy"]:
		d.palette_chosen = true
		if not d.game.start(2026, 0 if state == "easy" else 1, 5): return false
		d._action("resume")
		d._action("choices")
		if state.begins_with("aim"):
			d._action("card0")
			d.aim = 0 if state=="aim_left" else 4
		return true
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
		"trade", "press", "resume": moves = [20,30]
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
		"trade", "press":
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
	var locale := state.get_slice(".", 1) if "." in state else ""
	if not locale.is_empty() and not locale in d.Languages.CODES:
		d.free()
		return false
	d.locale = locale if not locale.is_empty() else "zh_CN"
	state = state.get_slice(".", 0)
	d.green_up=true
	var ok := _prepare(d,state)
	if ok:
		d._process(0.75 if state == "swing" else (0.57 if state == "settlement" else 1.6))
		if state == "reward": d._process(2.4)
		# Capture even if the window is occluded during a batch of previews.
		for frame in 3:
			if state in ["preview","aim_left"]: d.aim=0
			if state=="aim_right": d.aim=4
			if state == "press" and frame == 1:
				var down := InputEventMouseButton.new()
				down.button_index = MOUSE_BUTTON_LEFT
				down.pressed = true
				down.position = d.position + d.zones["settle"].get_center()
				d._input(down)
				ok = d.holding_key and d.reel < 0
			d.queue_redraw()
			await process_frame
			RenderingServer.force_draw(false)
		var image := view.get_texture().get_image()
		print("Scene ",d.office.view.size," output ",view.size," CRT ",d.office.printheads[0].get_viewport().size)
		ok = ok and d.office.view.size == Desk.Office.render_extent(view.size)
		ok = ok and image != null and image.get_size() == view.size and image.save_png(path) == OK
	if FileAccess.file_exists(d.profile_path):
		DirAccess.remove_absolute(d.profile_path)
		if FileAccess.file_exists(d.profile_path + ".bak"): DirAccess.remove_absolute(d.profile_path + ".bak")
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
		if not state.get_slice(".", 0) in STATES or not await _capture(view,state,path):
			printerr("Failed visual state: ", state)
			view.free()
			quit(1)
			return
		print("Saved ", path)
	view.free()
	quit()
