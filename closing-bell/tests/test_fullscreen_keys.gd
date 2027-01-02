extends SceneTree
## Exercise real viewport input and Window.mode in the headless driver.
## Native screen coverage is tested separately by display_probe.gd.
const Boot = preload("res://boot.tscn")
const Desk = preload("res://desk.gd")
const Preferences = preload("res://preferences.gd")
var view := SubViewport.new()
var desk: Desk
var checks := 0
var errors := 0

func _initialize() -> void:
	if DisplayServer.get_name() != "headless":
		printerr("Use --headless for the shortcut test")
		quit(2)
		return
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		printerr("FAIL ", label)

func _key(code: Key, alt := false, down := true, repeated := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.alt_pressed = alt
	event.pressed = down
	event.echo = repeated
	view.push_input(event, true)

func _mouse(id: String, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = desk.to_global(desk.zones[id].get_center())
	event.pressed = down
	view.push_input(event, true)

func _frame() -> void:
	desk.queue_redraw()
	await process_frame
	await process_frame

func _shortcuts(label: String) -> void:
	var host := view.get_window()
	var overlay := desk.overlay if desk else ""
	var screen := desk.screen if desk else ""
	var before := desk.game.serialize() if desk else {}
	for code: Key in [KEY_F, KEY_F11, KEY_ENTER, KEY_KP_ENTER]:
		var alt := code in [KEY_ENTER, KEY_KP_ENTER]
		var expected := Window.MODE_FULLSCREEN if host.mode == Window.MODE_WINDOWED else Window.MODE_WINDOWED
		_key(code, alt)
		_check(host.mode == expected, label + " switches exactly once on press " + str(code))
		_key(code, alt, true, true)
		_key(code, alt, false)
		_check(host.mode == expected, label + " ignores auto-repeat and release")
		if desk:
			_check(desk.screen == screen and desk.overlay == overlay, label + " remains open")
			_check(desk.game.serialize() == before, label + " leaves the order untouched")

func _run() -> void:
	for mode in [Window.MODE_WINDOWED, Window.MODE_MAXIMIZED, Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]:
		var window := Window.new()
		window.mode = mode
		Preferences.toggle_fullscreen(window)
		var full: bool = mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]
		_check(window.mode == (Window.MODE_WINDOWED if full else Window.MODE_FULLSCREEN), "toggle from mode " + str(mode))
		window.free()

	var profile := "/tmp/bell-keys-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	view.size = Vector2i(1440, 810)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# The dummy display reports the native root as permanently minimized.
	# An embedded window actually retains mode changes without a display.
	root.gui_embed_subwindows = true
	var host := Window.new()
	host.visible = false
	root.add_child(host)
	host.add_child(view)
	var boot := Boot.instantiate()
	var mark := boot.get_node("Studio/Finbone")
	mark.profile_path = profile
	view.add_child(boot)
	mark.set_process(false)
	await process_frame
	_shortcuts("studio")
	_check(not mark._skip, "Alt+Enter never skips the splash")
	_key(KEY_ENTER)
	_check(mark._skip, "plain Enter still skips the splash")
	var deadline := Time.get_ticks_msec()+15000
	while not boot.has_node("Desk") and Time.get_ticks_msec()<deadline:
		mark._process(0.05)
		if mark._stage == mark.Stage.LOADING: OS.delay_msec(1)
		await process_frame
	if not boot.has_node("Desk"):
		printerr("FAIL threaded launch timed out")
		quit(1)
		return
	desk = boot.get_node("Desk")
	desk.score.playback_enabled = false
	desk.set_process(false)
	_shortcuts("splash fade")
	while boot.has_node("Studio") and Time.get_ticks_msec()<deadline:
		mark._process(0.05)
		await process_frame
	await _frame()
	_shortcuts("title")
	_check(not desk._running() and not FileAccess.file_exists(profile), "no accidental launch")
	desk._action("menu")
	_shortcuts("settings")
	desk._action("close")
	desk._action("study")
	await _frame()
	_mouse("play0", true)
	_shortcuts("study")
	_check(not desk.studies.tried and desk.studies.origin == Vector2.ZERO, "no study submit or pending drop")
	await _frame()
	_mouse("lane0", false)
	_check(desk.studies.market.used.is_empty(), "old drop ignored after a toggle")
	desk.studies.act(desk, "back")
	desk.palette_chosen = true
	desk._action("new")
	_shortcuts("setup")
	_check(not desk._running(), "Alt+Enter cannot submit setup")
	desk._action("close")
	desk.game.start_classic(1)
	desk._go_trade()
	await _frame()
	_mouse("card0", true)
	_shortcuts("held card")
	await _frame()
	_mouse("bar0", false)
	_check(desk.selected == 0 and desk.game.used.is_empty(), "old release cannot play a held card")
	_key(KEY_ESCAPE)
	_shortcuts("trade")
	_check(desk.reel < 0 and desk.game.phase == "trade", "Alt+Enter cannot settle")
	for interruption in ["focus", "resize", "toggle"]:
		await _frame()
		_mouse("settle", true)
		_check(desk.holding_key, "settle held before " + interruption)
		if interruption == "focus": desk._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
		elif interruption == "resize": view.size = Vector2i(1890, 810)
		else: _key(KEY_ENTER, true)
		await _frame()
		_mouse("settle", false)
		_check(not desk.holding_key and desk.reel < 0, "release cancelled on " + interruption)
	_check(desk.position == Vector2(225, 0), "expanded viewport stays centered")
	_key(KEY_ENTER)
	_check(desk.reel >= 0, "plain Enter still settles")
	desk._process(0.29)
	_shortcuts("tally")
	_check(desk.reel > 0.20, "Alt+Enter cannot skip the count")
	desk._process(4.0)
	_check(desk.screen == "reward", "tally finishes normally")
	_shortcuts("reward")
	host.free()
	if FileAccess.file_exists(profile): DirAccess.remove_absolute(profile)
	if FileAccess.file_exists(profile + ".bak"): DirAccess.remove_absolute(profile + ".bak")
	print("Fullscreen shortcuts: ", checks, " checks, ", errors, " failures")
	quit(int(errors > 0))
