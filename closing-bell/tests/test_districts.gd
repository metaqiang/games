extends SceneTree

# Isolated pointer/controller test. Pass -- out_dir to save the same run as
# full-resolution images when a graphical renderer is available.
const Desk = preload("res://desk.gd")
var failures := 0
var view := SubViewport.new()
var d: Desk
var shots := ""
var profile := "/private/tmp/night-ledger-%d-%s.json" % [OS.get_process_id(), Time.get_ticks_usec()]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "headless" and not args.is_empty():
		root.mode = Window.MODE_MINIMIZED
		shots = args[0]
	_run.call_deferred()

func _check(ok: bool, name: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ",name)

func _frame(name := "") -> void:
	d._process(4.0)
	d.queue_redraw()
	for frame in 3:
		await process_frame
		if not shots.is_empty(): RenderingServer.force_draw(false)
	if not name.is_empty() and not shots.is_empty():
		_check(view.get_texture().get_image().save_png(shots.path_join(name+".png")) == OK, name)

func _click(id: String, shot := "") -> void:
	if not d.zones.has(id):
		_check(false, "missing " + id)
		return
	var box: Rect2 = d.zones[id]
	_check(d._zone_at(box.get_center()) == id,"unobstructed " + id)
	_check(Rect2(Vector2.ZERO,Vector2(view.size)).has_point(d.to_global(box.get_center())), "visible " + id)
	await _click_at(box.get_center(),shot)

func _click_at(point: Vector2, shot := "") -> void:
	for pressed in [true,false]:
		var e := InputEventMouseButton.new()
		e.pressed = pressed
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = d.to_global(point)
		d._input(e)
	await _frame(shot)

func _key(code: int) -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = code
	d._input(e)
	await _frame()

func _pad(code: JoyButton) -> void:
	var e := InputEventJoypadButton.new()
	e.pressed = true
	e.button_index = code
	d._input(e)
	await _frame()

func _labels() -> void:
	for code in Desk.Languages.CODES:
		d.locale = code
		await _frame()
		var rects: Array[Rect2] = []
		for name in Desk.Itinerary.LABELS:
			var title := d.tr_text(Desk.Itinerary.LABELS[name])
			if name == "bell": title = d.tr_text("第 12 夜")+"  "+title
			var rect: Rect2 = d.zones["place_"+name]
			var width := d.bold.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x
			_check(width<=rect.size.x,code+" readable label "+title)
			for other in rects:
				_check(not rect.intersects(other),code+" distinct map labels")
			rects.append(rect)
	d.locale = "zh_CN"
	await _frame()

func _press_office() -> void:
	d.game.restart()
	d._go_trade()
	await _frame()
	for stake in [2,4,1]:
		await _pad(JOY_BUTTON_RIGHT_SHOULDER)
		_check(d.stake==stake,"cycle stake %d"%stake)
	await _pad(JOY_BUTTON_Y)
	var cash := d.game.capital
	var count := d.game.deck.size()
	await _click("route2","press")
	_check(d.game.upgrading() and d.game.rewards.size()==3,"press offers three upgrades")
	if not d.game.upgrading(): return
	for item in d.game.rewards:
		_check(item in d.game.deck and not item.get("upgraded",false),"only owned unmarked cards")
	var chosen := d.game.rewards[1]
	await _click("pick1")
	_check(d.game.upgraded_last_night() and d.game.deck.size()==count and d.game.capital==cash,"upgrade without new-card cash")
	var slot := d.game.fresh_slot
	_check(slot>=0 and d.game.hand[slot]==chosen and chosen.get("upgraded",false),"guaranteed upgraded card")
	if slot<0: return
	var draw := d.game.draw_pile.duplicate()
	var discard := d.game.discard_pile.duplicate()
	await _key(KEY_TAB)
	await _frame("deck")
	await _key(KEY_ESCAPE)
	_check(draw==d.game.draw_pile and discard==d.game.discard_pile,"viewing the binder leaves piles intact")
	_check(draw.size()+discard.size()+d.game.hand.size()==count,"binder totals")
	d._action("card%d"%slot)
	d._action("bar0")
	d._action("settle")
	await _frame("press_services")
	_check(d.game.last.upgrade_bonus==d.game.UPGRADE_BONUS,"posted upgrade bonus")
	_check(d.game.route_lanes()==[2,3] and not d.zones.has("route2"),"press reaches the two rightmost stops")
	if not d.game.needs_route(): return
	_check(d.zones.place_wire.end.x<d.zones.route0.position.x and d.zones.route0.end.x<d.zones.route1.position.x,"service map uses absolute columns")
	var log := d.game.serialize()
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	_check(d.game.route_cursor==1 and d.game.serialize()==log,"D-pad previews only")
	await _pad(JOY_BUTTON_A)
	_check(d.game.route_log==[2,3] and d.game.bidding(),"confirm rightmost service")
	await _click("pick0")
	var restored := Desk.Market.new()
	_check(restored.restore(d.game.serialize()) and restored.hand==d.game.hand and restored.deck==d.game.deck,"replay print and service")

func _legacy() -> void:
	_check(d.game._start_version(42,Desk.Market.STANDARD,5,6),"legacy route run")
	d._go_trade()
	await _frame()
	for stake in [2,1]:
		await _pad(JOY_BUTTON_RIGHT_SHOULDER)
		_check(d.stake==stake,"legacy stake %d"%stake)
	await _pad(JOY_BUTTON_Y)
	await _key(KEY_3)
	_check(d.game.needs_route() and d.zones.has("route1") and not d.zones.has("route2"),"no press on legacy map")
	await _key(KEY_RIGHT)
	_check(d.game.route_cursor==1 and d.game.needs_route(),"preview exchange")
	await _key(KEY_ENTER)
	_check(d.game.exchanging(),"Enter visits previewed destination")
	_check(d.game._start_version(42,Desk.Market.STANDARD,5,7),"CB7 press run")
	d._go_trade()
	await _frame()
	await _pad(JOY_BUTTON_Y)
	await _click("route2")
	await _click("pick0")
	await _pad(JOY_BUTTON_Y)
	_check(d.game.route_lanes()==[0,2] and d.zones.route0.end.x<d.zones.place_wire.position.x
		and d.zones.place_wire.end.x<d.zones.route1.position.x,"CB7 press keeps original service positions")
	await _click("route0")
	_check(d.game.route_log==[2,0] and not d.game.needs_route(),"CB7 press can still visit its left stop")

func _run() -> void:
	view.size = Vector2i(1440,810)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	d = Desk.new()
	d.profile_path = profile
	d.score.playback_enabled = false
	view.add_child(d)
	d.set_process(false)
	d.foley.set_quiet(true)
	d.locale = "zh_CN"
	d.palette_chosen = true
	d.calm = true
	_check(d.game.start(42), "start")
	d._go_trade()
	await _frame()
	await _key(KEY_R)
	await _frame("view")
	_check(d.overlay == "itinerary" and not d.zones.has("route0"), "preview is read-only")
	await _labels()
	var state := d.game.serialize()
	for stop in ["insurance","wire","clearing","auction"]:
		var id: String = "place_"+stop
		await _click(id)
		_check(d.hover==id and d.overlay=="itinerary" and state==d.game.serialize(),"inspect without travel "+stop)
	await _click_at(Vector2(1200,618))
	_check(d.overlay.is_empty() and state==d.game.serialize(), "dismiss on empty parchment")
	await _key(KEY_R)
	await _key(KEY_ESCAPE)
	_check(d.overlay.is_empty(), "Esc closes preview")
	await _key(KEY_R)
	await _click("close")
	d._action("settle")
	await _frame("fork")
	_check(d.game.needs_route() and not d.zones.has("pick0"), "fork on first close")
	await _click("details")
	_check(d.overlay == "details", "view receipt")
	await _click("close")
	_check(not d.zones.has("route_accept") and not d.zones.has("lane0"),"only destinations can be activated")
	var snapshot := d.game.serialize()
	await _key(KEY_LEFT)
	_check(d.game.route_cursor==0 and d.game.serialize()==snapshot,"inspect vault")
	await _key(KEY_RIGHT)
	_check(d.game.route_cursor==1 and d.game.serialize()==snapshot,"inspect exchange without travel")
	await _key(KEY_RIGHT)
	_check(d.game.route_cursor==2 and d.game.serialize()==snapshot,"inspect press without travel")
	await _frame("press_route")
	await _click("place_auction")
	await _key(KEY_ENTER)
	_check(d.game.needs_route() and d.game.serialize()==snapshot,"inspecting a future stop cannot confirm an earlier preview")
	await _click("route1","swap")
	_check(d.game.exchanging(),"pointer activates the clicked node directly")
	for locale in ["en","de","zh_CN"]:
		d.locale = locale
		await _frame()
		for i in d.game.hand.size():
			var button: Rect2 = d.zones["replace%d" % i]
			for j in d.game.rewards.size():
				_check(not button.intersects(d.zones["pick%d" % j]), locale + " swap and draft separated")
	await _click("replace4")
	_check(d.game.replace_slot == 4, "swap slot")
	var old_id: String = d.game.hand[4].id
	var new_id: String = d.game.rewards[1].id
	var cash: int = d.game.capital
	await _click("pick1")
	_check(not d.game._owned.has(old_id) and d.game.fresh_slot>=0 and d.game.hand[d.game.fresh_slot].id==new_id and d.game.capital==cash,"one-for-one replacement without cash bonus")
	_check(d.game.day == 2 and d.game.exchanged_last_night(), "swap taken")
	d._action("settle")
	await _frame("services")
	d.locale = "en"
	await _frame("services_en")
	await _key(KEY_2)
	_check(not d.game.needs_route() and d.game.rewards.size()==3, "number directly visits second stop")
	await _frame("offer")
	await _click("pick2")
	_check(d.game.day == 3 and not d.game.service().is_empty(), "active service")
	await _key(KEY_R)
	await _frame("service_en")
	await _key(KEY_ESCAPE)
	d.game.restart()
	d._go_trade()
	d._action("settle")
	await _frame()
	var before := d.game.capital
	await _key(KEY_1)
	_check(d.game.capital == before + int(d.game.DISTRICTS.vault_cash) and d.screen=="trade", "cash route")
	var restored := Desk.Market.new()
	_check(restored.restore(d.game.serialize()) and restored.capital==d.game.capital,"cash once")
	d.locale = "zh_CN"
	await _press_office()
	await _legacy()
	view.free()
	for suffix in ["",".bak"]:
		if FileAccess.file_exists(profile+suffix): DirAccess.remove_absolute(profile+suffix)
	print("District UI failures: ",failures)
	quit(int(failures>0))
