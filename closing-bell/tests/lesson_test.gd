extends SceneTree
## Follow the live tutorial, including off-route plays and returning to a deal.
const Desk = preload("res://desk.gd")
var d: Desk
var tube := preload("res://quote_surface.gd").new()
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	if not ok:
		errors += 1
		printerr("FAIL ",label," / day ", d.game.day," / ", d.lesson)

func _key(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	d._input(event)

func _frame() -> void:
	d._process(0.35)
	await process_frame
	await process_frame

func _step(id: String) -> void:
	await _frame()
	_check(d.lesson[1]==id and d.zones.has(id),"highlight "+id)
	if d.game.day==1 and d.game.used.is_empty():
		d.hover=id
		_check(tube._footer()==d.lesson[0],"hover keeps the short command")
		d.hover=""
	d._action(id)

# Follow the same visible cues a first-time player would use on each board.
func _random_openings() -> void:
	for count in range(Desk.Market.MIN_CANDLES,Desk.Market.MAX_CANDLES+1):
		d.game.start(2026+count,count%3,count)
		d._go_trade()
		var hint := d.game.opening_hint
		var size:=d.game.hand.size()
		_check(size==Desk.Market.HAND_SIZE and hint.x>=0 and hint.x<size and hint.y>=0 and hint.y<count,"opening route")
		if hint.x<0 or hint.x>=size: continue
		d.selected=(hint.x+1)%size
		_check(Desk.Lessons.next(d,d.game.preview(1,1),false)[1]=="","different card")
		d.selected=hint.x
		d.side=-1
		_check(Desk.Lessons.next(d,d.game.preview(-1,1),false)[1]=="","different direction")
		d.side=1
		d.stake=2
		_check(Desk.Lessons.next(d,d.game.preview(1,2),false)[1]=="","different stake")
		d.stake=4
		var wager:=d.game.preview(1,4)
		var leverage:=Desk.Lessons._leverage(d,wager)
		_check(leverage[0].contains("$%d"%wager.fee) and leverage[0].contains("%d 点"%wager.stop),"4× terms")
		d.stake=1
		d.selected=-1
		await _step("card%d"%hint.x)
		_check(d.lesson.size()==2 and d.lesson[0]=="点「%s」"%d.game.hand[hint.x].name,"only the opening command")
		await _step("bar%d"%hint.y)
		_check(d.lesson[0]=="点箭头下方" and d.lesson[2].contains("+11"),"short placement command with goal on the flat desk")
		_check(d.game.preview(1,1).bell_step==1,"generated first bell")
		await _frame()
		_check(d.lesson[0]==Desk.Lessons.BELL_HINT,"generated second objective")
		_check(tube._footer().is_empty(),"clear terminal after the first play")
		d._msg("先选一张牌")
		_check(tube._footer()==d.alert,"warnings still reach the terminal")
		d.alert_time=0.
		d._process(5.0)
		await _frame()
		_check(d.cue_target.begins_with("card") and d.zones.has(d.cue_target),"generated second card")
		_check(tube._footer().is_empty(),"idle arrow leaves the terminal clear")
		d._action(d.cue_target)
		await _frame()
		_check(d.cue_target=="" and d.lesson.size()>2 and d.lesson[2]==Desk.Lessons.BELL_HINT,"player finds the lane")
		var move := d.game.bell_follow_up(1,1,d.selected)
		d.aim=move.y
		await _frame()
		_check(d.cue_target=="bar%d"%move.y and d.lesson[2]==Desk.Lessons.BELL_HINT,"aim keeps the goal")
		_check(tube._footer().is_empty(),"second preview stays on the chart")
		d._action("bar%d"%move.y)
		_check(d.game.preview(1,1).bell_bonus==Desk.Market.BELL_PRIZE,"generated second bell")

# Verify all 15 opening moves with both directions and stakes. Every idle
# card suggestion must allow a real prize without choosing a lane for us.
func _check_second_card() -> void:
	for i in 3:
		for j in 5:
			d.game.start_classic(1)
			d.game.play(i,j)
			for side in [1,-1]:
				for stake in [1,2]:
					d.side=side
					d.stake=stake
					d.selected=-1
					d.thinking=0
					var q := d.game.preview(side,stake)
					var possible := false
					for k in 3:
						if k==i: continue
						for m in 5:
							var tape := d.game.inspect_card(k,m)
							if d.game.preview_deltas(tape,side,stake).bell_bonus>0:
								possible=true
					var cue := Desk.Lessons.next(d,q,false)
					_check((cue[0]==Desk.Lessons.BELL_HINT)==possible,"reachable second objective")
					d.thinking=5.1
					cue=Desk.Lessons.next(d,q,false)
					_check(cue[1].begins_with("card")==possible,"reachable idle card")
					if possible:
						d.selected=cue[1].to_int()
						cue=Desk.Lessons.next(d,q,false)
						_check(cue[1]=="" and cue.size()>2 and cue[2]==Desk.Lessons.BELL_HINT,"no lane spoiler")
						var move := d.game.bell_follow_up(side,stake,d.selected)
						var tape := d.game.inspect_card(d.selected,move.y)
						_check(d.game.preview_deltas(tape,side,stake).bell_bonus==6,"winning hint")
	print("Second move: 60 opening positions")

func _edge_cases() -> void:
	var g := d.game
	d.side = 1
	d.stake = 1
	# Seed 1: the shape is wrong AND the tape touches the line. Reversing
	# direction avoids the stop, but cannot repair the signed pattern.
	g._start_version(1,1,5,5)
	Desk.Market.Route._trade(g)
	g.pick(0)
	d._go_trade()
	g.toggle_contract()
	g.play(0,0)
	var q := g.preview(1,1)
	_check(q.liquidated and not g._fits(g.contract.id,g.deltas), "broken pattern fixture")
	_check(Desk.Lessons.next(d,q,false)[1]=="undo", "a side change cannot fix a broken pattern")
	g.contract = {"id":"rush","rule":"前三根全涨或全跌","reward":10,"penalty":6}
	g.deltas.assign([1,1,1,-5,-6])
	q = g.preview(1,1)
	_check(q.liquidated and q.exit==4 and not q.contract_met, "last candle still breaks the deal")
	var cue := Desk.Lessons.next(d,q,false)
	_check(cue[1]=="short" and cue[2]==Desk.Lessons.STOP_HINT % 5, "last candle counted")
	d.stake = 2
	cue = Desk.Lessons.next(d,g.preview(1,2),false)
	_check(cue[1]=="" and cue[0].contains("双倍 3 点"), "neither single nor reverse alone prevents the stop")
	d.stake = 1
	# Seed 7: 2× is safe but loses more and costs $28 after two doubles.
	g._start_version(7,1,5,5)
	for i in 2:
		Desk.Market.Route._trade(g)
		g.pick(0)
	d._go_trade()
	var doubled := g.preview(1,2)
	q = g.preview(1,1)
	_check(g.day==3 and not doubled.liquidated and doubled.pnl<q.pnl and doubled.fee==28, "expensive double fixture")
	cue = Desk.Lessons.next(d,q,false)
	_check(cue[1]=="" and cue[0].contains("$28"), "explain the fee without recommending the bet")
	g.day=4
	g.capital=1
	g.play(0,0)
	g.play(1,1)
	g.deltas.assign([4,-4,6,-6,-2])
	q = g.preview(1,1)
	_check(q.capital<g.target and not q.liquidated and g.used.size()==2, "failed audit fixture")
	cue = Desk.Lessons.next(d,q,false)
	_check(cue[1]=="" and cue[0].contains("3 根"), "no settle hint just because the hand is spent")
	var original_locale := d.locale
	for code: String in Desk.Languages.CODES:
		d.locale=code
		for command in ["点「翻面」","点箭头下方","拖到箭头下","目标 +11","选 K 线"]:
			var translated:=d.tr_text(command)
			_check(not translated.contains("{") and not translated.contains("\n"),code+" one-line command "+command)
			if code!="zh_CN": _check(translated!=command,code+" translated command "+command)
		var stop_text := d.tr_text(Desk.Lessons.STOP_HINT % 5)
		var deal_text := d.tr_text(Desk.Lessons.DEAL_HINT)
		_check(stop_text.contains("5") and not stop_text.contains("{"), code+" stop placeholder")
		if code!="zh_CN":
			_check(stop_text!=Desk.Lessons.STOP_HINT % 5 and deal_text!=Desk.Lessons.DEAL_HINT, code+" translated explanations")
	d.locale=original_locale

func _bounty() -> void:
	# Replay a real deal with a guaranteed second-night board, but on a
	# later audit. Only the first audit charges $5 per adverse candle.
	d.game.start_classic(1)
	d.game.settle(1, 1)
	d.game.pick(2)
	d.game.day = 8
	d.game.bounty_active = true
	d.game.boss = Desk.Market.BOSS_NAMES[1]
	d.game.rule = Desk.Market.BOSS_RULES[1]
	d.side = 1
	d.stake = 1
	d._go_trade()
	await _frame()
	_check(d.coaching() and d.cue_target == "contract" and d.lesson[0].contains("$%d" % Desk.Market.BOUNTY_PRIZE), "later bounty starts with signing")
	d._action("card0")
	d.aim=2
	await _frame()
	_check(d.lesson[2].contains("先签约"), "aiming still warns before forfeiting a bounty")
	_check(tube._footer()==d.lesson[2], "bounty warning takes precedence over the play verb")
	d._action("bar2")
	await _step("undo")
	await _frame()
	_check(d.cue_target=="contract", "undo restores the offer")
	d._action("contract")
	d._action("card0")
	d._action("bar2")
	d._action("short")
	await _frame()
	var prize: int = d.game.contract.reward + Desk.Market.BOUNTY_PRIZE
	_check(d.lesson[0].ends_with("$%d" % prize) and d.cue_target == "", "contract and bounty combined without suggesting settlement")
	_check(not d.lesson[0].contains("$5"), "no first audit charge on a later night")

func _run() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1440,900)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	d = Desk.new()
	tube.desk=d
	d.profile_path = "/tmp/lesson-%d-%d.json"%[OS.get_process_id(),Time.get_ticks_usec()]
	d.score.playback_enabled = false
	view.add_child(d)
	d.set_process(false)
	await _random_openings()
	d.game.start_classic(1)
	d._start(false,true)
	_check_second_card()
	_edge_cases()
	d.game.start_classic(1)
	d._start(false,true)
	await _frame()
	_check(d.zones.has("choices") and not d.zones.has("two"),"collapsed first ticket")
	d._action("choices")
	await _frame()
	_check(d.zones.has("two") and d.zones.has("short"),"can override the suggestion")
	_key(KEY_G)
	await _frame()
	_check(not d.coaching() and d.lesson==["",""] and d.zones.has("two"),"guide off")
	_check(JSON.parse_string(FileAccess.get_file_as_string(d.profile_path)).teaching==false,"preference saved")
	_key(KEY_G)
	d._start(false,true)
	d._action("short")
	await _frame()
	_check(d.lesson[0]=="选牌" and d.cue_target == "", "switching side leaves the opening move free")
	d._action("long")
	await _step("card0")
	d.aim = 2
	await _frame()
	_check(d.cue_target == "bar2" and d.lesson[2].contains("+11"), "aim keeps the first goal without making the play")
	_check(d.game.deltas == d.game.original and d.game.used.is_empty(), "aim has no side effects")
	d.aim = -1
	await _step("bar0")
	await _frame()
	_check(d.cue_target=="" and d.lesson[0].contains("+15"),"the player gets a target first")
	d._process(5.0)
	await _step("card1")
	_check(not d.lesson[0].contains("$"),"hint does not price the action")
	_check(d.game.preview(1,1).bell_step==1,"first bell rings after flip")
	await _frame()
	_check(d.cue_target=="" and d.lesson[2]==Desk.Lessons.BELL_HINT, "choose a candle independently")
	d._action("bar4")
	_check(d.game.preview(1,1).bell_bonus==6,"second bell earns the exact-close bonus")
	await _step("two")
	await _step("settle")
	d._process(4.0)
	_check(d.screen=="reward" and d.game.capital==128,"first payout")
	d._action("pick2")
	await _step("contract")
	var saved := FileAccess.get_file_as_string(d.profile_path)
	_key(KEY_ESCAPE)
	_key(KEY_H)
	_check(d.overlay=="help" and d.guidebook.page==3,"contextual practice")
	_key(KEY_SPACE)
	_key(KEY_ESCAPE)
	_check(d.overlay=="menu","practice returns to settings")
	_key(KEY_ESCAPE)
	_check(d.overlay=="" and d.game.signed_contract and saved==FileAccess.get_file_as_string(d.profile_path),"order intact")
	await _frame()
	_check(d.lesson[0].contains("触发停手"), "even a stop on the last candle breaks the deal")
	d._action("card0")
	d._action("bar0")
	await _step("undo")
	d._action("contract")
	d._action("card0")
	d._action("bar0")
	await _frame()
	_check(d.lesson[0].contains("先撤回") and not d.game.signed_contract, "a skipped deal can be recovered")
	d._action("undo")
	await _step("contract")
	d._action("card0")
	d._action("bar2")
	await _step("short")
	_check(d.lesson[2].contains("触线"), "stop cuts off the remaining candles")
	await _frame()
	_check(d.cue_target=="" and d.lesson[0].ends_with("$%d" % d.game.contract.reward), "live deal prize")
	d._action("settle")
	d._process(4.0)
	_check(d.game.capital==167,"contract payout")
	d._action("pick0")
	await _frame()
	var doubled := d.game.preview(1, 2)
	_check(d.zones.has("two") and doubled.liquidated and d.lesson[0].contains("第 %d 根" % (doubled.exit + 1)), "warn, do not suggest unsafe double")
	d._action("two")
	await _frame()
	_check(d.lesson[1]=="one","avoid stop by reducing stake")
	d._action("one")
	await _frame()
	_check(d.lesson[0].contains("双倍 %d 点" % doubled.stop), "switching back explains both thresholds")
	d._action("settle")
	d._process(4.0)
	d._action("pick0")
	await _frame()
	_check(d.game.day==4 and d.coaching(),"first audit")
	_check(d.lesson[0].ends_with("$%d" % d.game.target), "audit goal is the target, not projected cash")
	d._action("long")
	await _frame()
	var opposing := d.game.deltas.filter(func(v: int) -> bool: return v < 0).size()
	_check(d.lesson[0].contains("%d 根" % opposing) and d.lesson[0].contains("$5"), "current audit count and per-candle penalty")
	if d.game.preview(d.side,d.stake).capital>=d.game.target:
		d._action("settle")
		d._process(4.0)
		d._action("pick0")
		await _frame()
		_check(d.game.day==5 and not d.coaching() and d.lesson==["",""],"independent from night five")
	await _bounty()
	DirAccess.remove_absolute(d.profile_path)
	if FileAccess.file_exists(d.profile_path + ".bak"): DirAccess.remove_absolute(d.profile_path + ".bak")
	tube.free()
	view.free()
	print("LESSONS completed, failures ",errors)
	quit(int(errors>0))
