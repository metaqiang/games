extends SceneTree

## Read what the real desk prints, independently of the visibility rules.
class Probe:
	extends "res://desk.gd"
	var labels: Array[String] = []
	var priced_button := false

	func _text(s: String, x: float, y: float, _sz: int, _color: Color=PAPER, _font: Font=null, _width: float=0, _align: int=0) -> void:
		labels.append(s)
		# The four order buttons use ticket-local coordinates.
		if x>=0 and x<OrderTicket.WIDTH and y>=67 and y<=174 and (s.contains("+$") or s.contains("−$")):
			priced_button = true

var desk: Probe
var failures := 0
var path := "/tmp/closing-bell-quotes-%d-%d.json"%[OS.get_process_id(),Time.get_ticks_usec()]

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ",desk.game.setup_label()," / night ",desk.game.day," / ",label)

func _open() -> void:
	if is_instance_valid(desk): desk.free()
	desk = Probe.new()
	desk.profile_path = path
	desk.score.playback_enabled = false
	root.add_child(desk)
	desk.set_process(false)
	desk.palette_chosen = true

func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	desk._input(event)

func _frame() -> void:
	desk.labels.clear()
	desk.priced_button = false
	desk.queue_redraw()
	await process_frame
	await process_frame
	_check("资金" in desk.labels and not desk.priced_button,"rendered desk without alternative payouts")

func _ticket(shown: bool, available: bool, label: String) -> void:
	await _frame()
	_check(("净收益" in desk.labels)==shown and ("收盘后" in desk.labels)==shown,label)
	_check(desk.zones.has("check_order")==available,label+" / check button")
	var q := desk.game.preview(desk.side,desk.stake)
	if shown:
		_check(desk._money(q.pnl) in desk.labels and "$%d"%q.capital in desk.labels,label+" / amounts")
	else:
		_check(not desk.zones.has("details"),label+" / no details")
		desk._action("details")
		_check(desk.overlay=="",label+" / details cannot bypass limit")
		if desk.game.day==1:
			_check(desk._money(q.pnl) not in desk.labels,label+" / no raw profit")

func _hover(level: int) -> void:
	var hint := desk.game.opening_hint
	desk._action("card%d"%hint.x)
	_key(KEY_V)
	desk.aim = hint.y
	await _frame()
	_check(not desk.zones.has("check_order"),"cannot inspect a selected card")
	var hover := desk.game.preview_deltas(desk.game.inspect_card(hint.x,hint.y),1,1)
	_check(desk._money(hover.pnl) not in desk.labels and "$%d"%hover.capital not in desk.labels,"no hypothetical payout or capital")
	if level==0:
		_check(desk._money(desk.game.preview(1,1).pnl) in desk.labels,"easy shows only committed order")
	var all_text := " ".join(desk.labels)+" "+str(desk.lesson[0])
	for leak in ["收益增加","收益减少","收益不变","多赚","少赚","多亏","少亏","扭亏","转亏","会亏","亏 $"]:
		_check(not all_text.contains(leak),"hover comparison "+leak)
	_key(KEY_ESCAPE)
	await _ticket(level==0,level==1,"cancel selection")

func _standard() -> void:
	desk._action("two")
	_key(KEY_V)
	await _ticket(true,false,"checked via V")
	_check(desk.zones.has("details"),"checked order includes fee details")
	desk._action("details")
	await _frame()
	_check("收盘明细" in desk.labels and "手续费" in desk.labels,"fee on checked order")
	desk._action("close")
	desk._action("short")
	_key(KEY_G)
	_key(KEY_V)
	await _ticket(false,false,"direction change and guide toggle")
	_open()
	desk._go_trade()
	_check(desk.side==-1 and desk.stake==2 and not desk.teaching,"restore edited order")
	_key(KEY_V)
	await _ticket(false,false,"reload does not refill")
	desk._action("long")
	await _ticket(true,false,"restore checked wager")
	desk._action("one")
	await _ticket(false,false,"stake change")
	desk._action("two")
	var hint := desk.game.opening_hint
	desk._action("card%d"%hint.x)
	desk._action("bar%d"%hint.y)
	await _ticket(false,false,"edit")
	desk._action("undo")
	await _ticket(true,false,"undo restores checked order")
	desk._action("settle")
	desk._process(desk.STRIKE+desk.BEAT*0.5)
	await _frame()
	_check(desk.counting() and desk._money(desk.tally_amount()) in desk.labels,"running tally")
	_check("收盘后" not in desk.labels and "净收益" not in desk.labels,"defer result")
	desk._process((desk.game.last.exit+1)*desk.BEAT)
	await _frame()
	_check("收盘后" in desk.labels and desk._money(desk.game.last.pnl) in desk.labels,"settled result")
	desk._process(1.0)
	desk._action("pick0")
	await _ticket(false,true,"next night")
	desk._action("check_order")
	await _ticket(true,false,"check button")
	desk._action("contract")
	await _ticket(false,false,"sign contract")
	desk._action("contract")
	await _ticket(true,false,"cancel contract")

func _run() -> void:
	for level in 3:
		_open()
		_check(desk.game.start(2026,level,5),"generate")
		desk._go_trade()
		await _ticket(level==0,level==1,"opening")
		await _hover(level)
		if level==1:
			await _standard()
		else:
			for id: String in ["long","two","short","one"]:
				desk._action(id)
				_key(KEY_V)
				await _ticket(level==0,false,id)
		desk.free()
		DirAccess.remove_absolute(path)
	print("Ticket visibility: ",failures," failures")
	quit(int(failures>0))
