extends SceneTree
## Boot the shipped scene against temporary profiles and send actual viewport
## input. This also checks that the release of a held skip never starts a run.
const Boot = preload("res://boot.tscn")
const Mark = preload("res://finbone.gd")
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL: ",label)
		failures += 1

func _event(key: int, down: bool) -> InputEvent:
	if key == -1:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = Vector2(285,555)
		click.pressed = down
		return click
	var press := InputEventKey.new()
	press.keycode = key
	press.pressed = down
	return press

func _case(reduced: bool, skip: int, size: Vector2i) -> void:
	var profile := "user://intro-test-%d-%d.json"%[OS.get_process_id(),Time.get_ticks_usec()]
	var before := JSON.stringify({"calm":true,"wins":7})
	if reduced:
		var file := FileAccess.open(profile,FileAccess.WRITE)
		file.store_string(before)
		file.close()
	var view := SubViewport.new()
	view.size = size
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var boot := Boot.instantiate()
	var intro: Mark = boot.get_node("Studio/Finbone")
	intro.profile_path = profile
	view.add_child(boot)
	intro.set_process(false)
	await process_frame
	_check(intro.size==Vector2(size),"logo covers viewport")
	_check(intro._reduced==reduced,"motion preference")
	_check(not boot.has_node("Desk"),"studio first")
	if skip!=0:
		view.push_input(_event(skip,true),true)
		_check(intro._skip,"skip accepted")
	var frames := 0
	var deadline := Time.get_ticks_msec() + 15000
	while intro._stage == Mark.Stage.LOGO and frames < 60:
		intro._process(0.05)
		frames += 1
		await process_frame
	var expected := 1 if skip!=0 else (18 if reduced else 38)
	_check(absi(expected-frames)<=1,"intro duration")
	_check(not boot.has_node("Desk"),"complete logo before room load")
	while not boot.has_node("Desk") and Time.get_ticks_msec() < deadline:
		intro._process(0.05)
		# A --fixed-fps pack test can outrun real background IO.
		if intro._stage == Mark.Stage.LOADING: OS.delay_msec(1)
		await process_frame
	if not boot.has_node("Desk"):
		_check(false,"threaded launch timed out")
		view.free()
		return
	var desk = boot.get_node("Desk")
	_check(not desk.can_process(),"title locked while fading")
	_check(intro.modulate.a==1.0,"fully opaque while prewarming")
	if skip:
		view.push_input(_event(KEY_ENTER,true),true)
		view.push_input(_event(KEY_ENTER,false),true)
	while boot.has_node("Studio") and Time.get_ticks_msec() < deadline:
		intro._process(0.05)
		await process_frame
	await process_frame
	_check(boot.get_child_count()==1 and not boot.has_node("Studio"),"one scene after reveal")
	_check(desk.can_process() and desk.calm==reduced,"desk ready")
	if skip!=0:
		if skip>0:
			var repeat_key := _event(skip,true) as InputEventKey
			repeat_key.echo = true
			view.push_input(repeat_key,true)
		view.push_input(_event(skip,false),true)
	_check(desk.screen=="title" and desk.overlay=="" and not desk._running(),"no skip bleed")
	_check(not FileAccess.file_exists(profile) if not reduced else FileAccess.get_file_as_string(profile)==before,"original profile intact")
	view.push_input(_event(KEY_H,true),true)
	_check(desk.overlay=="help","title responds after reveal")
	view.push_input(_event(KEY_ESCAPE,true),true)
	view.push_input(_event(KEY_ENTER,true),true)
	_check(desk.overlay=="palette" and not desk._running(),"first entry asks for colours")
	view.push_input(_event(KEY_ESCAPE,true),true)
	_check(desk.screen=="title" and desk.overlay=="" and not desk.palette_chosen,"cancel colour choice")
	_check(not FileAccess.file_exists(profile) if not reduced else FileAccess.get_file_as_string(profile)==before,"cancel leaves original profile intact")
	view.free()
	if FileAccess.file_exists(profile):
		DirAccess.remove_absolute(profile)

func _run() -> void:
	_check(not ResourceLoader.has_cached(Mark.DESK_PATH) and not ResourceLoader.has_cached("res://desk.gd"),"boot has no eager desk dependencies")
	for path: String in Mark.ASSETS:
		_check(ResourceLoader.exists(path),"missing packaged asset "+path)
		_check(not ResourceLoader.has_cached(path),"loaded before logo "+path)
	_check(Mark.fish().get_size()==Vector2i(24,24) and Mark.GLYPHS.size()==7,"Finbone signature")
	var strip := Mark._swim_strip()
	_check(strip.get_region(Rect2i(Mark.REST_POSE*24,0,24,24)).get_data()==Mark.fish().get_data(),"last pose matches the studio credit")
	await _case(false,0,Vector2i(1440,900))
	await _case(true,0,Vector2i(1890,810))
	await _case(false,KEY_ENTER,Vector2i(1440,1080))
	await _case(true,KEY_SPACE,Vector2i(1440,810))
	await _case(false,KEY_ESCAPE,Vector2i(1440,900))
	await _case(false,-1,Vector2i(1440,900))
	print("INTRO: 6 launches, ",failures," failures")
	quit(int(failures>0))
