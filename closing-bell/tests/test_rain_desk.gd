extends SceneTree
## godot --path game --script ../tests/test_rain_desk.gd [--headless]
## Run the production camera and projected desk under both real and dummy GL.
## SubViewport events include the margins around the 1440 × 810 design area.
const Desk := preload("res://desk.gd")
const SIZES := [Vector2i(1440, 810), Vector2i(1440, 1080), Vector2i(1890, 810)]

var view: SubViewport
var d: Desk
var checks := 0
var failures := 0
var gpu := DisplayServer.get_name() != "headless"


func _initialize() -> void:
	if gpu: root.mode = Window.MODE_MINIMIZED
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", view.size if view else Vector2i.ZERO, " ", message)


func _frame(dt := 0.016) -> void:
	d._process(dt)
	await process_frame
	await process_frame
	if gpu: RenderingServer.force_draw(false)


func _target(id: String) -> Vector2:
	if not d.zones.has(id):
		_check(false, "missing " + id)
		return Vector2(-10, -10)
	var box: Rect2 = d.zones[id]
	var where := d.to_global(box.get_center())
	_check(Rect2(Vector2.ZERO, Vector2(view.size)).has_point(where), id + " centre in viewport")
	_check(d._zone_at(box.get_center()) == id, "unobstructed " + id)
	return where


func _move(where: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = where
	view.push_input(e, true)


func _button(where: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = where
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	view.push_input(e, true)


func _click(id: String) -> void:
	if d.office.transition.shielded(): await _frame(.16)
	var where := _target(id)
	_move(where)
	_button(where, true)
	_button(where, false)
	await _frame()


func _projected(id: String, node: Node3D, local := Vector3.ZERO) -> void:
	var where := d.office.camera.unproject_position(node.to_global(local))
	_check(d._zone_at(d.to_local(where * Vector2(view.size) / Vector2(d.office.view.size))) == id, "world projection of " + id)


func _scene() -> void:
	_check(d.office.view.size == Desk.Office.render_extent(view.size) and d.office.backdrop.size == Vector2(view.size) and d.office.backdrop.position == -d.position, "full bleed")
	_check(d.office.camera.is_current(), "live scene camera")
	_check(d.office.view.msaa_3d == (Viewport.MSAA_4X if d.office._forward else Viewport.MSAA_DISABLED), "MSAA matches renderer tier")
	_check(d.office.warm.shadow_enabled and d.office.warm.spot_angle<=58., "banker lamp casts shadows")
	var start := d.office.camera.position
	var rain := d.clock
	await _frame(0.5)
	_check(d.office.city._glass.get_shader_parameter("seconds") > rain, "rain clock")
	# Sample the first flash at its peak and just past the 150 ms envelope.
	var base:=d.office.window.light_energy
	await _frame(30.035-d.clock)
	_check(d.office.city._city.get_shader_parameter("lightning")>.99 and d.office.window.light_energy>base,"sky and window flash together")
	d.calm=true
	await _frame(0.)
	_check(d.office.city._city.get_shader_parameter("lightning")==0. and d.office.window.light_energy==base,"calm cuts an active flash")
	d.calm=false
	await _frame(.12)
	_check(d.office.city._city.get_shader_parameter("lightning")==0. and d.office.window.light_energy==base,"window returns to night")
	if gpu:
		var image := d.office.view.get_texture().get_image()
		_check(image != null and image.get_size() == d.office.view.size, "3D render target")
		if image != null:
			var low := 1.0
			var high := 0.0
			for y in range(20, image.get_height(), 40):
				for x in range(20, image.get_width(), 40):
					var l := image.get_pixel(x, y).get_luminance()
					low = minf(low, l)
					high = maxf(high, l)
			_check(high-low > 0.18, "lit scene")
	_check(not d.zones.has("daily") and not d.zones.has("study"), "title remains focused")
	await _click("archive")
	if gpu:
		var fade := d.office.transition
		_check(fade.shielded() and fade.self_modulate.a>.75 and fade.texture!=null,"departing page held")
		var close := _target("arc_close")
		_button(close,true)
		_button(close,false)
		await _frame(.085)
		_check(d.overlay=="archive" and fade.self_modulate.a<.65 and fade.self_modulate.a>.2,"crossfade absorbs stray click")
		await _frame(.15)
		_check(not fade.visible and fade.texture==null,"release old frame")
	_check(d.overlay == "archive" and d.archive_ids.is_empty(), "empty collection")
	await _click("arc_close")
	await _click("deal")
	_check(d.screen == "trade" and d.office.moving(d), "begin camera move")
	await _frame(0.6)
	var midway := d.office.camera.position
	_check(midway.x < start.x and not d.zones.has("settle"), "move left before controls activate")
	await _frame(1.0)
	_check(not d.office.moving(d) and d.office.camera.position.x < midway.x, "arrive at desk")
	_check(d.game.hand.size() == 5 and d.archive_ids.size() == 7 and d.game.draw_pile.size()==2, "deal five from seven")
	if d.game.hand.size() != 5: return
	if view.size==SIZES[0]: _check(is_equal_approx(d.office.camera.fov,44.),"seated field of view")
	_check(d.office.printheads[0].show_lesson and d.cue_area.has_area(), "lesson on the tube")
	_check(d._zone_at(d.cue_area.get_center())==d.cue_target,"printed lesson is clickable")
	for pixel in [Vector2(43,50),Vector2(799,313),Vector2(770,436)]:
		var point:=d.office._tube_point(pixel)
		_check(d.office.tube_pixel(point).distance_to(pixel)<.05,"glass input round trip")
	_check(not d.zones.has("sheet") and not d.zones.has("deck"),"no floating folio tabs")
	_projected("map",d.office.chart)
	for sx in [-1.,1.]:
		for sy in [-1.,1.]:
			var edge:=d.office.CHART*.49
			_projected("map",d.office.chart,Vector3(edge.x*sx,edge.y*sy,.003))
	var corner:=d.office.map_corner.basis
	_move(_target("map"))
	await _frame(.18)
	_check(d.office.map_lift>.8 and d.office.map_corner.basis!=corner,"fold lifts on hover")
	var before:=d.game.serialize()
	await _click("map")
	await _frame(.42)
	_check(d.overlay=="itinerary" and d.office.camera.position.x<-.8,"map preview swings camera directly to left dossier")
	await _click("place_press")
	_check(d.overlay=="itinerary" and d.game.serialize()==before,"preview is read-only")
	_button(Vector2(18,16),true)
	_button(Vector2(18,16),false)
	await _frame(.45)
	_check(d.overlay=="","empty map space closes the preview")
	for code in [KEY_R,KEY_ESCAPE]:
		var key:=InputEventKey.new()
		key.keycode=code
		key.pressed=true
		view.push_input(key,true)
		await _frame(.45)
		_check(d.overlay==("itinerary" if code==KEY_R else ""),"R opens the chart and Esc closes it")
	await _click("map")
	await _click("close")
	await _frame(.45)
	for pile in d.office.TRAY_KEYS:
		await _click(pile)
		await _frame(.42)
		_check(d.overlay=="deck" and d.office.push==1.,"tray brings the CRT inventory forward")
		var glass:=d.to_global(d.office._tube_point(Vector2(420,210)))
		_button(glass,true)
		_button(glass,false)
		await _frame()
		_check(d.overlay=="deck","glass does not dismiss the inventory")
		if pile=="draw_stack":
			await _click("close")
		else:
			_button(Vector2(18,16),true)
			_button(Vector2(18,16),false)
		await _frame(.45)
		_check(d.overlay=="" and d.office.push==0. and d.game.serialize()==before,"return to unchanged trade")
	for i in 5:
		_projected("card%d" % i, d.office.tickets[i])
	for i in d.office.KEYS.size():
		_projected(d.office.KEYS[i], d.office.caps[i], Vector3(0, 0, 0.049))
	_projected("settle", d.office.props.bell, Vector3(0, 0.26, 0))
	await _click("short")
	await _click("two")
	await _frame(.24)
	_check(d.side == -1 and d.stake == 2, "short 2×")
	for i in 5:
		var active:=i in [1,3]
		_check((d.office.caps[i].position.z<.085)==active,"latched depth %d"%i)
		_check((d.office.pilots[i].emission_energy_multiplier>1.)==active,"pilot %d"%i)
	_check(d.office.tension>0. and d.office.warm.light_energy<Desk.Office.LAMP_POWER,"double tightens the light")
	await _click("four")
	_check(d.stake==4 and d.game.preview(d.side,d.stake).stop==2,"fourfold key and stop")
	await _click("long")
	await _click("one")
	_check(d.side == 1 and d.stake == 1, "long 1×")
	var shortcut:=InputEventKey.new()
	shortcut.pressed=true
	shortcut.keycode=KEY_Q
	view.push_input(shortcut,true)
	_check(d.stake==4,"Q selects fourfold")
	await _frame(.1)
	await _click("one")
	await _turn()


func _turn() -> void:
	var opening := d.game.opening_hint
	_check(opening.x >= 0 and opening.y >= 0, "playable opening")
	if opening.x < 0 or opening.y < 0: return
	var card := "card%d" % opening.x
	var bar := "bar%d" % opening.y
	var expected := d.game.inspect_card(opening.x, opening.y)
	var next_drawn: Dictionary = d.game.draw_pile[0]
	var slip := d.office.tickets[opening.x]
	var rest := slip.position.y
	var motion=d.office.printheads[0].tape
	var before:PackedFloat32Array=motion.prices.duplicate()
	await _click(card)
	await _frame(0.15)
	_check(d.selected == opening.x and slip.position.y > rest, "selected card rises")
	for i in d.game.candles:
		var u := (80.0 + 730.0 * (i + 0.5) / d.game.candles) / 840.0
		_projected("bar%d" % i, d.office.panel, Vector3((u-0.5)*d.office.GLASS.x, 0, 0))
	_move(_target(bar))
	await _frame(.12)
	_check(motion.prices==before,"aim leaves the candles in place")
	await _click(bar)
	_check(motion.prices==before and motion.moving,"interpolation starts from glass")
	_check(d.game.deltas == expected and d.game.plays() == 1 and d.game.hand[opening.x] == next_drawn, "click card then candle draws replacement")
	_check(not d.zones.has("undo"), "no undo hitbox on Balatro v9")
	await _frame(.12)
	_check(d.office.spent_fly.visible and Engine.time_scale==1., "spent card flies toward discard tray")
	await _frame(.08)
	var span_vals:=Array(motion.prices)
	_check(motion.view_low<=float(span_vals.min())+.001 and motion.view_high>=float(span_vals.max())-.001 and motion.prices!=before,"smooth dynamic scale contains bars mid-flight")
	await _frame(.30)
	_check(not d.office.spent_fly.visible and slip.visible and d.zones.has(card), "drawn card settles into vacated slot cleanly")
	var undo_key := InputEventKey.new()
	undo_key.pressed = true
	undo_key.keycode = KEY_Z
	view.push_input(undo_key, true)
	await _frame(.05)
	_check(d.game.deltas == expected and d.game.plays() == 1, "Z does not undo committed play")
	var second_slot := (opening.x + 1) % d.game.hand.size()
	var card2 := "card%d" % second_slot
	var bar2 := "bar%d" % ((opening.y + 1) % d.game.candles)
	var expected2 := d.game.inspect_card(second_slot, (opening.y + 1) % d.game.candles)
	var here := _target(card2)
	_move(here)
	_button(here, true)
	var drop := _target(bar2)
	_move(drop)
	await _frame()
	_check(d.dragging and d.aim == (opening.y + 1) % d.game.candles and d.game.plays() == 1, "drag preview")
	_button(drop, false)
	await _frame(.30)
	_check(d.game.deltas == expected2 and d.game.plays() == 2 and second_slot in d.game.used, "drop second play")
	_check(not d.office.tickets[second_slot].visible and not d.office.spent_fly.visible, "final spent card hides inside discard tray without clipping")
	var quote := d.game.preview(d.side, d.stake)
	await _click("settle")
	_check(d.reel >= 0 and d.game.capital == quote.capital, "bell commits")
	var tube:ShaderMaterial=d.office.printheads[0].glass
	await _frame(d.STRIKE)
	_check(tube.get_shader_parameter("discharge").y>0.,"bell trips the horizontal sync")
	await _frame(3.6)
	_check(tube.get_shader_parameter("discharge")==Vector2.ZERO,"tube recovers after settlement")
	_check(d.game.needs_route(), "first fork")
	var branch:=d.game.serialize()
	await _click("route2")
	await _frame(.45)
	_check(d.game.upgrading() and d.zones.has("pick0"),"press opens without a second click")
	var balance := d.game.capital
	await _click("pick0")
	await _frame(.7)
	_check(d.game.hand[d.game.fresh_slot].get("upgraded",false) and d.new_prize=="upgrade" and d.game.capital==balance,"upgraded card dealt, no cash")
	_check(d.game.restore(branch),"replay fork")
	d._go_trade()
	await _frame(.5)
	await _click("route1")
	await _frame(.45)
	_check(d.game.exchanging() and not d.zones.has("route_accept"), "direct exchange")
	await _click("replace4")
	_check(d.game.replace_slot==4, "replace fifth ticket")
	_check(d.screen == "reward" and d.game.rewards.size() == 3, "draft")
	if d.game.rewards.size() != 3: return
	var chosen := d.game.rewards[0]
	var id: String = chosen.kind + ":" + chosen.id
	_check(not d.archive_ids.has(id), "preview stays locked")
	await _click("pick0")
	await _frame(0.75)
	_check(d.screen == "trade" and d.game.day == 2 and d.archive_ids.has(id) and d.first_copy, "reward acquired")
	_check(not d.office.printheads[0]._credit,"an exchange does not also pay a cash bonus")
	var snapshot := d.game.serialize()
	await _click("menu")
	await _click("archive")
	await _click("arc_tab_1")
	await _click("arc_entry_5")
	_check(d.archive.page == 1 and d.archive.index == 5, "browse relics")
	await _click("arc_close")
	_check(d.overlay == "menu", "collection back to menu")
	await _click("close")
	_check(d.overlay.is_empty() and d.game.serialize() == snapshot, "unchanged trade on return")


func _contract_and_risk() -> void:
	var office:=d.office
	_check(d.game.restore({"version":4,"seed":"1","difficulty":1,"candles":5,"moves":[20]}),"replay first receipt")
	d._go_trade()
	await _frame(1.6)
	_check(not d.zones.has("four") and not office.trays[0].visible,"legacy stake and piles")
	var balance:=d.game.capital
	await _click("pick0")
	await _frame(.125)
	_check(d.game.capital==balance+d.Market.CARD_CASH and office.printheads[0]._credit,"cash reaches the tube")
	await _frame(1.7)
	_check(not office.printheads[0]._credit,"credit is transient")
	_projected("contract",office.contract_page)
	_move(_target("contract"))
	await _frame(.13)
	_check(office.contract_page.position.z>0.,"carbon copy lifts")
	await _click("contract")
	_check(d.game.signed_contract and office.seal.visible and office.seal.scale.x<1.,"seal lands on signing")
	await _frame(.3)
	_check(office.seal.scale.is_equal_approx(Vector3.ONE),"seal settles")
	await _click("contract")
	_check(not d.game.signed_contract and not office.seal.visible,"revocation lifts the seal")
	await _click("two")
	await _frame(.7)
	_check(d.game.preview(d.side,d.stake).liquidated and office.tension>.95,"stop line carries highest tension")
	var tube:ShaderMaterial=office.printheads[0].glass
	office.sync_wait=.004
	await _frame(1./120.)
	_check(tube.get_shader_parameter("pressure")>.95 and tube.get_shader_parameter("line_slip"),"risk trips a row of the raster")
	await _frame(1./120.)
	_check(not tube.get_shader_parameter("line_slip"),"raster locks again on the next frame")
	d.calm=true
	await _frame()
	var eye:=office.camera.transform
	var power:=office.warm.light_energy
	_move(_target("one"))
	await _frame(.86)
	_check(office.camera.transform==eye and office.lean==Vector2.ZERO,"calm disables parallax and breathing")
	_check(not office.dust.visible and office.props.handset.position==Vector3.ZERO,"calm air and receiver")
	_check(office.warm.light_energy==power and office.effect.get_shader_parameter("seconds")==0.,"no flicker or moving grain")
	_check(office.air.get_shader_parameter("seconds")==0. and office.city._city.get_shader_parameter("lightning")==0.,"calm smoke and sky")
	_check(tube.get_shader_parameter("seconds")==0. and tube.get_shader_parameter("pressure")==0. and not tube.get_shader_parameter("line_slip"),"calm raster under pressure")
	d.calm=false
	await _click("settle")
	await _frame(d.STRIKE+d.game.last.exit*d.BEAT)
	_check(office.printheads[0].glass.get_shader_parameter("discharge").y==1.,"stop jolts the glass")
	await _frame(3.6)


func _run() -> void:
	_check(Desk.Office.render_extent(Vector2i(3840,2160))==Vector2i(3840,2160),"native UHD")
	_check(Desk.Office.render_extent(Vector2i(2940,1846))==Vector2i(2940,1846),"native Retina")
	_check(Desk.Office.render_extent(Vector2i(5120,2880))==Vector2i(3840,2160),"5K budget")
	_check(Desk.Office.render_extent(Vector2i(1920,1080))==Vector2i(1920,1080),"native 1080p")
	for size: Vector2i in SIZES:
		view = SubViewport.new()
		view.size = size
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(view)
		d = Desk.new()
		var path := "/tmp/closing-bell-rain-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
		d.profile_path = path
		d.score.playback_enabled = false
		view.add_child(d)
		d.set_process(false)
		d.foley.set_quiet(true)
		if not gpu:
			d.office = Desk.Office.new()
			d.office.install(d)
		await _frame()
		await _scene()
		await _contract_and_risk()
		view.free()
		for suffix in ["", ".bak", ".new"]:
			if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(path+suffix)
	print("Rain desk (%s): %d checks, %d failures" % [DisplayServer.get_name(), checks, failures])
	quit(int(failures > 0))
