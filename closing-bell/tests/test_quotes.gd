extends SceneTree

## Probe the actual desk text and input zones on every difficulty.
class Probe:
	extends "res://desk.gd"
	var labels: Array[String] = []

	func _text(s: String, _x: float, _y: float, _sz: int, _color: Color=PAPER, _font: Font=null, _width: float=0, _align: int=0) -> void:
		labels.append(s)


var desk: Probe
var failures := 0
var checks := 0
var path := "/tmp/closing-bell-quotes-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", desk.game.setup_label(), " / night ", desk.game.day, " / ", label)


func _open() -> void:
	if is_instance_valid(desk): desk.free()
	desk = Probe.new()
	desk.profile_path = path
	desk.score.playback_enabled = false
	root.add_child(desk)
	desk.set_process(false)
	desk.palette_chosen = true
	desk.locale = "zh_CN"


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	desk._input(event)


func _frame() -> void:
	desk.labels.clear()
	desk.queue_redraw()
	await process_frame
	await process_frame
	_check(not desk.labels.is_empty(), "rendered labels")


func _sealed(label: String) -> void:
	var before := desk.game.serialize()
	_key(KEY_V)
	await _frame()
	var all_text := " ".join(desk.labels)
	_check(desk.screen == "trade" and desk.overlay == "" and desk.game.serialize() == before, label + " / V ignored")
	_check(not desk.zones.has("check_order") and not desk.zones.has("details"), label + " / no early buttons")
	for leak in ["试算", "净收益", "收盘后", "收盘明细"]:
		_check(not all_text.contains(leak), label + " / no " + leak)
	if desk.game.day == 1:
		var q := desk.game.preview(desk.side, desk.stake)
		_check(desk._money(q.pnl) not in desk.labels, label + " / no raw profit")
		if q.capital != desk.game.capital:
			_check("$%d" % q.capital not in desk.labels, label + " / no projected capital")
	desk._action("details")
	_check(desk.overlay == "", label + " / cannot force a preview")


func _edit() -> void:
	var hint := desk.game.opening_hint
	desk._action("card%d" % hint.x)
	desk.aim = hint.y
	await _sealed("hover")
	var hover := desk.game.preview_deltas(desk.game.inspect_card(hint.x, hint.y), 1, 1)
	_check(desk._money(hover.pnl) not in desk.labels and "$%d" % hover.capital not in desk.labels, "no hypothetical amounts")
	var all_text := " ".join(desk.labels) + " " + str(desk.lesson[0])
	for leak in ["收益增加", "收益减少", "收益不变", "多赚", "少赚", "多亏", "少亏", "扭亏", "转亏", "会亏", "亏 $"]:
		_check(not all_text.contains(leak), "hover comparison " + leak)
	desk._action("bar%d" % hint.y)
	await _sealed("edit")
	desk._action("undo")
	await _sealed("undo")


func _details(phase: String) -> void:
	desk._process(1.0)
	await _frame()
	_check(desk.screen == phase and desk.reel < 0 and desk.zones.has("details"), phase + " / details available")
	var q := desk.game.last
	var before := desk.game.serialize()
	# A result must use the settled terms even if UI selections differ.
	desk.side = -q.side
	desk.stake = 2 if q.stake==1 else 1
	desk._action("details")
	await _frame()
	_check(desk.overlay == "details" and "收盘明细" in desk.labels, phase + " / breakdown opens")
	var caption := "第 %d 根停手  ·  计入合计" % (q.exit+1) if q.liquidated else "行情合计"
	_check(caption in desk.labels and desk._pm(q.path[q.exit] * q.side) in desk.labels, phase + " / market sign and stop")
	var tape := ("做多" if q.side > 0 else "做空") + " ×%d" % q.stake
	_check(desk._money(q.path[q.exit] * q.stake) in desk.labels, phase + " / sized gain")
	_check(("$%d → $%d" % [q.capital - q.pnl, q.capital]) in desk.labels, phase + " / reconciled cash")
	_check(tape in desk.labels and desk._money(q.pnl) in desk.labels, phase + " / settled stake and payout")
	for row: Dictionary in q.details:
		_check(row.name in desk.labels and desk._money(row.value) in desk.labels, phase + " / " + row.name)
	_key(KEY_ESCAPE)
	_check(desk.overlay == "" and desk.game.serialize() == before, phase + " / close without changing run")


func _settle() -> void:
	desk._action("settle")
	desk._process(desk.STRIKE + desk.BEAT * 0.5)
	await _frame()
	_check(desk.counting() and not desk.zones.has("details"), "locked during tally")
	desk._action("details")
	_check(desk.overlay == "", "no early details during tally")
	desk._process(4.0)
	await _details("reward")
	_open()
	desk._go_trade()
	await _details("reward")
	if desk.game.needs_route():
		desk._action("route1")
	desk._action("pick0")
	await _sealed("new night")
	desk._action("contract")
	await _sealed("signed")
	desk._action("contract")
	await _sealed("unsigned")


func _legacy() -> void:
	# The former checked-order field is only a history flag, even after reload.
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	data.checked_order = str([desk.game.run_seed, desk.game.day, desk.game.deltas, desk.game.used, desk.game.signed_contract, desk.side, desk.stake])
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	_open()
	desk._go_trade()
	await _sealed("legacy checked order")
	desk._save()
	data = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(not data.has("checked_order") and desk.legacy_checked_night, "migrate history only")
	_open()
	desk._go_trade()
	_check(desk.legacy_checked_night, "legacy eligibility survives reload")
	desk._action("settle")
	_check(not desk.legacy_checked_night, "legacy flag expires on settlement")
	desk._process(4.0)


func _ends() -> void:
	desk.game.restart()
	_check(desk.Market.Route.try_clear(desk.game), "complete run")
	desk._go_trade()
	await _details("won")
	desk.game.restart()
	while desk.game.phase == "trade":
		var direction := 1 if desk.game.preview(1, 1).pnl < desk.game.preview(-1, 1).pnl else -1
		desk.game.settle(direction, 1)
		if desk.game.needs_route(): desk.game.choose_route(1)
		if desk.game.phase == "reward": desk.game.pick(0)
	desk._go_trade()
	await _details("lost")
	desk._action("title")
	desk._action("details")
	_check(desk.overlay == "", "no stale details on title")


func _witnesses() -> void:
	# Seed 1 exercises real, signed v4 histories. The two totals below have
	# opposite signs, so a full-tape or short-side sign error cannot hide.
	_open()
	var save := {"version":4, "seed":"1", "difficulty":1, "candles":5, "moves":[40,54]}
	_check(desk.game.restore(save), "alternative bell route")
	desk._go_trade()
	await _frame()
	_check(desk.game.preview(1,1).bell_bonus == 6 and "+11" not in desk.labels and "+$6" in desk.labels, "second close alone earns bell")
	save.moves = [20,30]
	_check(desk.game.restore(save), "long stop")
	desk._go_trade()
	desk._action("two")
	await _frame()
	_check("计入合计" in desk.labels and desk._pm(-6) in desk.labels and "+7" not in desk.labels, "stop at candle 2 discards the remaining rise")
	desk._action("settle")
	desk._process(4.0)
	_check(desk.game.last.pnl == -20, "loss and fee")
	await _details("reward")
	save.moves = [20,30,15,52]
	_check(desk.game.restore(save), "short stop on final candle")
	desk._go_trade()
	desk._action("one")
	desk._action("short")
	await _frame()
	_check("计入合计" in desk.labels and "+11" in desk.labels and "未履约" in desk.labels, "last candle breaks deal")
	desk._action("settle")
	desk._process(4.0)
	_check(desk.game.last.pnl == -17 and desk.game.last.contract_bonus == -6, "short payout and breach")
	await _details("reward")
	desk.free()
	DirAccess.remove_absolute(path)
	if FileAccess.file_exists(path + ".bak"): DirAccess.remove_absolute(path + ".bak")


func _run() -> void:
	await _witnesses()
	for level in 3:
		_open()
		_check(desk.game.start(2026, level, 5), "generate")
		desk._go_trade()
		await _sealed("opening")
		await _edit()
		for id: String in ["two", "short", "one", "two"]:
			desk._action(id)
			await _sealed(id)
		await _settle()
		if level == 1: await _legacy()
		await _ends()
		desk.free()
		DirAccess.remove_absolute(path)
		if FileAccess.file_exists(path + ".bak"): DirAccess.remove_absolute(path + ".bak")
	print("Settlement visibility: ", checks, " checks, ", failures, " failures")
	quit(int(failures > 0))
