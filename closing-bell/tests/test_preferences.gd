extends SceneTree
## Exercise the actual menu via Viewport events. All save writes go to a
## unique scratch profile, including backup writes during switch changes.
const Desk := preload("res://desk.gd")
const Prefs := preload("res://preferences.gd")
const SIZES := [Vector2i(1440,810),Vector2i(1440,1080),Vector2i(1920,810)]
var view := SubViewport.new()
var d: Desk
var errors := 0
var checks := 0

func _initialize() -> void:
	if DisplayServer.get_name() != "headless":
		printerr("Run this test with --headless")
		quit(2)
		return
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		if errors < 20: printerr("FAIL ", d.locale, " ", d.overlay, " ", label)

func _frame() -> void:
	d.queue_redraw()
	await process_frame
	await process_frame

func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	view.push_input(e,true)

func _joy(code: JoyButton) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = code
	e.pressed = true
	view.push_input(e,true)

func _pointer(point: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = d.to_global(point)
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	view.push_input(e,true)

func _click(id: String, pressed: bool) -> void:
	_pointer(d.zones[id].get_center(),pressed)

func _fallback_close() -> void:
	var before := d.game.serialize()
	for panel: String in Prefs.PAGES:
		for via in ["close","Escape","B","outside"]:
			d.overlay = panel
			d.opened_from_menu = panel in ["language","deck"]
			var back := "menu" if d.opened_from_menu and via!="outside" else ""
			await _frame()
			match via:
				"close":
					_click("close",true)
					_click("close",false)
				"Escape": _key(KEY_ESCAPE)
				"B": _joy(JOY_BUTTON_B)
				"outside":
					for pressed in [true,false]: _pointer(Vector2(26,48),pressed)
					_check(d.overlay==panel,"blank glass keeps "+panel+" open")
					for pressed in [true,false]: _pointer(Vector2(4,48),pressed)
			_check(d.overlay==back and d.game.serialize()==before,via+" exits "+panel+" safely")

func _layout() -> void:
	await _frame()
	var window := Rect2(Vector2.ZERO,Vector2(view.size))
	var others: Array[Rect2] = []
	for id: String in d.zones:
		var box: Rect2 = d.zones[id]
		_check(window.encloses(d.get_global_transform()*box), "clipped "+id)
		_check(d._zone_at(box.get_center()) == id, "unreachable "+id)
		_check(d.key_caps.has(id) or id == "seed_field", "press and release "+id)
		for other in others:
			_check(not box.intersects(other), "overlap "+id)
		others.append(box)
	if d.overlay == "menu":
		var expected: Array = Prefs.SWITCHES + Prefs._links_for(d) + Prefs._footer_for(d) + ["close"]
		_check(d.zones.size() == expected.size(), "stray hit target")
		for id: String in expected: _check(id in d.zones, "missing option "+id)
	if d.overlay=="deck":
		_check(d.zones.keys()==["close"], "read-only inventory without floating tabs")
	if d.overlay in Prefs.PAGES:
		var local := Prefs.terminal_zones(d)
		var safe := Rect2(Vector2.ZERO,Prefs.RASTER).grow(-32)
		_check(local.close==Prefs.CLOSE and local.close.position.x>700 and local.close.end.y<=78,"upper-right close key")
		_check(local.keys()==d.zones.keys(),"terminal and desktop controls agree")
		for id: String in local:
			_check(safe.encloses(local[id]),"clear of glass bevel "+id)

func _glass() -> void:
	d._process(0.0 if d.calm else .5)
	await _frame()
	var office := d.office
	_check(not office.defocus.visible,"settings leave the glass sharp")
	var raster := Prefs.terminal_zones(d)
	_check(d.zones.size()==raster.size(),"only visible terminal commands receive input")
	var viewport := Rect2(Vector2.ZERO,Vector2(view.size))
	for id: String in raster:
		var uv: Vector2 = raster[id].get_center()/Prefs.RASTER - Vector2(.5,.5)
		var local := Vector3(uv.x*office.GLASS.x,-uv.y*office.GLASS.y,0)
		var point := office.camera.unproject_position(office.panel.to_global(local))
		point *= Vector2(view.size)/Vector2(office.view.size)
		_check(viewport.has_point(point) and d._zone_at(d.to_local(point))==id,"projected "+id)
		_check(id in d.key_caps,"matching press and release "+id)

func _terminal() -> void:
	d.office = Desk.Office.new()
	d.office.install(d)
	var snapshot := d.game.serialize()
	for size: Vector2i in SIZES:
		view.size = size
		d.calm = size==SIZES[1]
		d._process(1.6)
		await _frame()
		var eye := d.office.camera.global_position
		_key(KEY_ESCAPE)
		await _glass()
		_check(d.overlay=="menu" and eye.distance_to(d.office.camera.global_position)>.5,"approach CRT")
		if not d.zones.has("language"): return
		_click("language",true)
		_click("language",false)
		_check(d.overlay=="language","click projected language command")
		await _glass()
		_joy(JOY_BUTTON_B)
		await _glass()
		if not d.zones.has("close"): return
		_click("close",true)
		_click("close",false)
		d._process(.5)
		await _frame()
		_check(d.overlay=="" and d.game.serialize()==snapshot,"return from glass without changing run")
		for panel in ["setup","palette","confirm","deck"]:
			d.overlay=panel
			await _glass()
		d.overlay=""
		d._process(.5)

func _run() -> void:
	var file := "/tmp/cb-menu-%s-%s.json" % [OS.get_process_id(),Time.get_ticks_usec()]
	view.size = SIZES[0]
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	d = Desk.new()
	d.profile_path = file
	d.score.playback_enabled = false
	view.add_child(d)
	d.set_process(false)
	d.foley.set_quiet(true)
	d.calm = true
	for size: Vector2i in SIZES:
		view.size = size
		for code: String in d.Languages.CODES:
			d.locale = code
			for panel in ["setup","palette","language","confirm","menu"]:
				d.overlay = panel
				await _layout()
	_check(d.screen == "title", "isolated title")
	var before := Prefs.terminal_signature(d)
	d.clock += 1.0
	_check(Prefs.terminal_signature(d)==before,"idle menu reuses phosphor texture")
	d._msg("局码已复制")
	_check(Prefs.terminal_signature(d)!=before,"terminal shows copy result")
	d.alert_time = 0
	_check(Prefs.terminal_signature(d)==before,"restore header after message")
	_click("quit",true)
	_click("close",false)
	_check(d.overlay == "menu" and not d.leaving,"moving off Quit cancels")
	_click("music",true)
	_click("music",false)
	_check(not d.music_on, "music switch")
	await _frame()
	_click("palette_toggle",true)
	_click("palette_toggle",false)
	_check(d.green_up, "palette toggle")
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	_key(KEY_DOWN)
	_check(d.hover == "mute","keyboard enters first row")
	_key(KEY_SPACE)
	_check(d.muted,"space toggles current switch")
	_key(KEY_RIGHT)
	_check(d.hover == "controls", "switch to commands")
	_key(KEY_ENTER)
	_check(d.overlay == "help" and d.guidebook.keys, "enter opens controls")
	_key(KEY_ESCAPE)
	_check(d.overlay == "menu", "back to menu")
	_joy(JOY_BUTTON_DPAD_UP)
	_check(d.hover=="close" and d.controls.pad, "D-pad up starts on the close key")
	_joy(JOY_BUTTON_DPAD_UP)
	_check(d.hover=="language", "D-pad navigates right column")
	_joy(JOY_BUTTON_A)
	_check(d.overlay=="language","D-pad opens language")
	before = Prefs.terminal_signature(d)
	_joy(JOY_BUTTON_DPAD_RIGHT)
	_check(Prefs.terminal_signature(d)!=before,"redraw CRT after language cursor moves")
	_key(KEY_ESCAPE)
	_joy(JOY_BUTTON_B)
	_check(d.overlay.is_empty(), "controller Back")
	d.palette_chosen = true
	_check(d.game.start(2026), "fresh run")
	d._go_trade()
	d._action("menu")
	await _layout()
	_check(d.zones.has("seed_copy") and d.zones.has("deck") and d.zones.has("title"),"in-run commands")
	var original := d.game.serialize()
	_key(KEY_UP)
	_key(KEY_LEFT)
	_check(d.hover == "title", "title reachable in footer")
	_joy(JOY_BUTTON_B)
	_check(d.screen == "trade" and d.overlay == "" and d.game.serialize() == original, "order intact")
	_key(KEY_TAB)
	await _layout()
	_check(d.overlay=="deck" and d.overlay in Prefs.PAGES,"Tab opens the CRT inventory")
	before=Prefs.terminal_signature(d)
	d.clock+=1.
	_check(Prefs.terminal_signature(d)==before,"idle inventory reuses phosphor texture")
	_joy(JOY_BUTTON_B)
	_check(d.overlay=="" and d.game.serialize()==original,"leaving the inventory preserves the deal")
	await _fallback_close()
	await _terminal()
	view.free()
	for path in [file,file+".bak",file+".tmp"]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	print("Preferences: %d checks, %d failures" % [checks, errors])
	quit(int(errors > 0))
