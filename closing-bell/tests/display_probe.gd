extends SceneTree
## Run with Godot --main-pack and no mode flags to check the actual startup
## window and switching between native full screen and a decorated window.
var failures := 0

func _initialize() -> void:
	_test.call_deferred()

func _check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		printerr("FAIL ", message)

func _wait_window(fullscreen: bool) -> void:
	# macOS changes both the Space and the size asynchronously. Do not
	# request a second transition while the first is still in progress.
	var until := Time.get_ticks_msec() + 5000
	var last := root.size
	var stable := Time.get_ticks_msec()
	while Time.get_ticks_msec() < until:
		await process_frame
		var full := root.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]
		if root.size != last or full != fullscreen:
			last = root.size
			stable = Time.get_ticks_msec()
		if Time.get_ticks_msec() - stable > 600:
			return
	_check(false,"display mode transition timed out")

func _show(d: Node2D, name: String) -> void:
	for frame in 6:
		await process_frame
	RenderingServer.force_draw(false)
	var output := root.get_texture().get_image()
	var screen := DisplayServer.screen_get_size(root.current_screen)
	var viewport := root.get_visible_rect()
	var layer: Control = d.office.backdrop
	var cover := layer.get_global_rect()
	print(name, " mode=", root.mode, " screen=", screen, " window=", root.size, " frame=", output.get_size(), " view=", viewport, " background=", cover)
	_check(d.Preferences.fills_screen(root), "windowed on startup")
	_check(root.size == output.get_size(), "render surface does not fill the window")
	# macOS reserves a horizontal strip for the camera in a native full
	# screen Space. Require the entire remaining display, including corners.
	var display := Rect2i(DisplayServer.screen_get_position(root.current_screen),screen)
	var window := Rect2i(root.position,root.size)
	var safe := DisplayServer.get_display_safe_area()
	var notched := OS.has_feature("macos") and not DisplayServer.get_display_cutouts().is_empty()
	# The safe-area API describes the camera. The native Space adds one
	# logical pixel under it. The Dock can change usable_rect on focus loss.
	var safety_margin := ceili(DisplayServer.screen_get_scale(root.current_screen))
	var native := window.end == display.end and window.size.x == screen.x and absi(window.size.y-safe.size.y) <= safety_margin
	_check(window == display or (notched and native), "window %s does not cover display %s or safe area %s" % [window,display,safe])
	_check(layer.visible and cover.grow(0.5).encloses(viewport), "uncovered background")
	# The desktop scales its 3D surface up to the Retina budget, while UI
	# projections stay in the same logical units on every display.
	var surface := Vector2(d.office.view.size)
	print("3D ",surface," CRT ",d.office.printheads[0].get_viewport().size)
	_check(Vector2i(surface)==d.office.render_extent(root.size),"native window pixel budget")
	var scale := surface / viewport.size
	_check(scale.x >= .999 and scale.y >= .999 and absf(scale.x-scale.y) < .002, "3D coverage and aspect")
	if root.size.x >= 1920 and viewport.size.x <= 1500:
		_check(scale.x >= 1.25, "high DPI render resolution")
	if name=="trade":
		for i in d.game.hand.size():
			var v:Vector2=d.office.camera.unproject_position(d.office.tickets[i].global_position)
			var point:=d.to_local(v/scale)
			_check(d._zone_at(point)=="card%d"%i, "high DPI card projection")
		_check(d._zone_at(d.zones.map.get_center())=="map" and not d.zones.has("deck"), "folded map access")
		for tray in d.office.TRAY_KEYS:
			_check(not d.zones.map.intersects(d.zones[tray]), "separate map and tray")
	for id: String in d.zones:
		var rect: Rect2 = d.zones[id]
		var hit: Rect2 = d.get_global_transform() * rect
		_check(viewport.encloses(hit), "clipped control: %s %s" % [id,hit])
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		DirAccess.make_dir_recursive_absolute(args[0])
		output.save_png(args[0].path_join(name+".png"))

func _test() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("A physical display is required")
		quit(2)
		return
	var scene := load("res://boot.tscn").instantiate() as Node
	var path := "user://screen-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	scene.get_node("Studio/Finbone").profile_path = path
	root.add_child(scene)
	var deadline := Time.get_ticks_msec() + 18000
	var logo_captured := false
	var args := OS.get_cmdline_user_args()
	while scene.has_node("Studio") and Time.get_ticks_msec() < deadline:
		await process_frame
		# macOS can occlude an automated launch. Submit the two real render
		# fences even when the OS is not presenting the probe's window.
		var mark = scene.get_node_or_null("Studio/Finbone")
		if mark and mark._stage in [mark.Stage.PRESENT, mark.Stage.PREWARM]:
			RenderingServer.force_draw(false)
		if mark and mark._stage == mark.Stage.REQUEST and not logo_captured:
			_check(not scene.has_node("Desk"),"trading room loaded before logo")
			logo_captured = true
			if not args.is_empty():
				DirAccess.make_dir_recursive_absolute(args[0])
				root.get_texture().get_image().save_png(args[0].path_join("studio.png"))
	_check(logo_captured,"completed logo submitted before loading")
	var d = scene.get_node_or_null("Desk")
	if not d or scene.has_node("Studio"):
		printerr("FAIL studio reveal did not finish")
		quit(1)
		return
	d.locale = "zh_CN"
	d._process(1.6)
	await _show(d,"title")
	d.palette_chosen = true
	d.game.start(2026)
	d._action("resume")
	d._process(1.6)
	await _show(d,"trade")
	d._action("menu")
	await _show(d,"settings")
	d._action("full")
	await _wait_window(false)
	_check(not d.Preferences.fills_screen(root) and not root.borderless, "restore a decorated window")
	d._action("full")
	await _wait_window(true)
	_check(d.Preferences.fills_screen(root), "return to full panel")
	await _show(d,"restored")
	d.set_process(false)
	d.score.silence()
	d.foley.set_quiet(true)
	# Match Desk._leave so the mixer receives its final stop commands.
	await create_timer(0.2).timeout
	scene.queue_free()
	await process_frame
	await process_frame
	if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	if FileAccess.file_exists(path + ".bak"): DirAccess.remove_absolute(path + ".bak")
	print("Fullscreen checks completed, ", failures, " failures")
	quit(int(failures>0))
