extends SceneTree
## End-to-end regression for CB8. Only the oracle calls the rules directly.
## The desk receives native viewport input, including down/up and drag events.
## godot --headless --path closing-bell/game --fixed-fps 60 --script "$PWD/closing-bell/tests/test_run_inputs.gd"
const Desk := preload("res://desk.gd")
const Market := preload("res://market.gd")
const SEED := 2026
const CODE := "CB9-1-5-2026"
var desk: Desk
var view: SubViewport
var profile: String
var pointer_mode: bool
var checks := 0
var failures := 0
var step := 0
var command := -1
var plays := 0

func _initialize() -> void:
	if DisplayServer.get_name() != "headless": root.mode = Window.MODE_MINIMIZED
	_run.call_deferred()

func _check(ok: bool, what: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL %s step %d command %d night %d %s/%s: %s" % [
			"pointer" if pointer_mode else "keyboard", step, command, desk.game.day,
			desk.screen, desk.overlay, what])
	return ok

func _frame(delta := 0.18) -> void:
	desk._process(delta)
	await process_frame
	await process_frame

func _open() -> void:
	view = SubViewport.new()
	view.size = Vector2i(1440,810)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	desk = Desk.new()
	desk.profile_path = profile
	desk.score.playback_enabled = false
	view.add_child(desk)
	desk.set_process(false)
	desk.foley.set_quiet(true)
	if DisplayServer.get_name() == "headless":
		desk.office = Desk.Office.new()
		desk.office.install(desk)
	await _frame(0.9)
	_check(desk.screen == "title" and desk.office.camera.is_current(), "production camera at title")

func _key(code: int) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		view.push_input(event,true)

func _point(id: String) -> Vector2:
	if not _check(desk.zones.has(id), "missing control " + id):
		return Vector2(-1,-1)
	var center: Vector2 = desk.zones[id].get_center()
	var target := desk.to_global(center)
	_check(Rect2(Vector2.ZERO,Vector2(view.size)).has_point(target), id + " visible")
	_check(desk._zone_at(center) == id, "%s covered by %s" % [id,desk._zone_at(center)])
	return target

func _move(point: Vector2, held := false) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	if held: event.button_mask = MOUSE_BUTTON_MASK_LEFT
	view.push_input(event,true)

func _button(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.pressed = down
	event.button_index = MOUSE_BUTTON_LEFT
	if down: event.button_mask = MOUSE_BUTTON_MASK_LEFT
	view.push_input(event,true)

func _press(id: String, key: int) -> void:
	if pointer_mode:
		var point := _point(id)
		_move(point)
		_button(point,true)
		_button(point,false)
	else:
		_key(key)
	await _frame()

func _begin() -> void:
	if not pointer_mode: _key(KEY_DOWN)
	await _press("new",KEY_ENTER)
	if not _check(desk.overlay == "palette","first-run palette"): return
	await _press("green_up",KEY_2)
	if not _check(desk.overlay == "setup","new run settings"): return
	await _press("seed_field",KEY_TAB)
	# The seed field is a text input even on the pointer path.
	for digit in str(SEED): _key(digit.unicode_at(0))
	if not _check(desk.seed_text == str(SEED),"seed entry"): return
	await _press("begin_run",KEY_ENTER)
	await _frame(1.7)
	_check(desk.screen == "trade" and desk.RunSetup.share(desk) == CODE, "opened " + CODE)
	_check(desk.zones.has("settle") and desk.game.hand.size() == 5,"arrived at five-card table")

func _play(card: int, column: int) -> void:
	var before_plays := desk.game.plays()
	var ticket := "card%d" % card
	var target := "bar%d" % column
	if pointer_mode and plays % 2 == 0:
		var start := _point(ticket)
		_move(start)
		_button(start,true)
		await _frame()
		var drop := _point(target)
		_move(drop,true)
		await _frame()
		_check(desk.dragging and desk.aim == column and desk.selected == card,"drag preview")
		_button(drop,false)
		await _frame()
	else:
		await _press(ticket,KEY_1 + card)
		if not _check(desk.selected == card,"ticket selected"): return
		if not pointer_mode:
			# First right arrow selects column zero.
			for i in column + 1: _key(KEY_RIGHT)
			_check(desk.aim == column,"keyboard target")
		await _press(target,KEY_ENTER)
	plays += 1
	_check(desk.selected < 0 and not desk.dragging and desk.game.plays() == before_plays + 1,"single committed play")

func _dispatch(code: int) -> void:
	if code >= Market.PLAY_BASE and code < Market.PLAY_BASE + desk.game.hand.size() * desk.game.candles:
		var action := code - Market.PLAY_BASE
		await _play(floori(float(action) / desk.game.candles),action % desk.game.candles)
	elif code == 15:
		await _press("contract",KEY_C)
	elif code in [20,21,22,23,Market.FOUR_MOVE,Market.FOUR_MOVE+1]:
		var long := code in [20,21,Market.FOUR_MOVE]
		await _press("long" if long else "short",KEY_LEFT if long else KEY_RIGHT)
		if code>=Market.FOUR_MOVE: await _press("four",KEY_Q)
		else: await _press("one" if code % 2 == 0 else "two",KEY_UP if code % 2 == 0 else KEY_DOWN)
		await _press("settle",KEY_ENTER)
		if not _check(desk.reel >= 0,"bell starts count"): return
		await _frame(2.0)
		await _frame(2.0)
		_check(desk.reel < 0 and desk.screen == desk.game.phase,"count reaches result")
	elif code in [Market.ROUTE_MOVE,Market.ROUTE_MOVE+1,Market.ROUTE_MOVE+2]:
		var slot := code - Market.ROUTE_MOVE
		await _press("route%d" % slot,KEY_1+slot)
		_check(not desk.game.needs_route(),"one command chooses a stop")
	elif code >= 30 and code <= 32:
		await _press("pick%d" % (code-30),KEY_1+code-30)
	else:
		_check(false,"unknown pilot command")
	await _frame(0.55)

func _state(expected: Market) -> bool:
	if not _check(desk.game.serialize() == expected.serialize(),
			"input log %s expected %s" % [desk.game.serialize().moves, expected.serialize().moves]): return false
	return _check(not desk.save_error and desk.screen == expected.phase and desk.game.day == expected.day
		and desk.game.hand == expected.hand and desk.game.used == expected.used
		and desk.game.draw_pile == expected.draw_pile and desk.game.discard_pile == expected.discard_pile
		and desk.game.capital == expected.capital and desk.game.deltas == expected.deltas
		and desk.game.rewards == expected.rewards and desk.game.route_log == expected.route_log
		and desk.game.signed_contract == expected.signed_contract and desk.game.last == expected.last,
		"desk matches reference market")

func _resume(expected: Market) -> bool:
	var history := desk.ledger.duplicate()
	var archive := desk.archive_ids.duplicate()
	view.free()
	await _open()
	if not _check(desk.game.serialize() == expected.serialize() and not desk.save_error,"profile restored at title"): return false
	await _press("resume",KEY_ENTER)
	await _frame(1.7)
	return _check(desk.ledger == history and desk.archive_ids == archive, "ledger and collection survive reload") and _state(expected)

func _exercise(witness: Market) -> void:
	var expected := Market.new()
	if not _check(expected.start(SEED), "reference deal"): return
	await _begin()
	if not _state(expected): return
	var reloads := 0
	for code: int in witness.serialize().moves:
		step += 1
		command = code
		if not _check(expected._replay([code]),"legal reference step"): return
		await _dispatch(code)
		if not _state(expected): return
		if (reloads == 0 and expected.day == 6 and expected.needs_route()) or (
				reloads == 1 and expected.day == 9 and expected.phase == "trade" and expected.plays() == 1):
			if not await _resume(expected): return
			reloads += 1
	_check(reloads == 2,"reload at a fork and mid-hand")
	_check(desk.screen == "won" and desk.victories == 1 and desk.ledger.size() == Market.LAST_DAY
		and desk.run_nights_settled == Market.LAST_DAY and desk.run_total_cards == plays,
		"all twelve closes counted exactly once")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(profile))
	var replay := Market.new()
	_check(replay.restore(data.run) and replay.serialize() == witness.serialize()
		and replay.capital == witness.capital and replay.phase == "won" and replay.last == witness.last,
		"final profile replays the winning route")
	print("%s: %d commands, %d plays, %d reloads, %s $%d" % [
		"pointer" if pointer_mode else "keyboard",step,plays,reloads,desk.screen,desk.game.capital])

func _run() -> void:
	var witness := Market.new()
	if not witness.start(SEED) or not Market.Route.try_clear(witness):
		printerr("No legal witness for " + CODE)
		quit(1)
		return
	for mouse in [true,false]:
		pointer_mode = mouse
		step = 0
		command = -1
		plays = 0
		profile = OS.get_temp_dir().path_join("cb-input-%d-%d.json" % [OS.get_process_id(),Time.get_ticks_usec()])
		await _open()
		await _exercise(witness)
		view.free()
		for suffix in ["",".new",".bak",".studies"]:
			if FileAccess.file_exists(profile+suffix): DirAccess.remove_absolute(profile+suffix)
	print("Run input: %d checks, %d failures" % [checks,failures])
	quit(int(failures > 0))
