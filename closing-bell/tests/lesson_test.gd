extends SceneTree
## Verify that each suggested click still exists and the numbers come from
## the live first two nights. This uses a private profile, never the player's.
const Desk = preload("res://desk.gd")
var d: Desk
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
	d._action(id)

# Follow the same visible cues a first-time player would use on each board.
func _random_openings() -> void:
	for count in range(Desk.Market.MIN_CANDLES,Desk.Market.MAX_CANDLES+1):
		d.game.start(2026+count,count%3,count)
		d._go_trade()
		var hint := d.game.opening_hint
		_check(hint.x>=0 and hint.x<3 and hint.y>=0 and hint.y<count,"opening route")
		if hint.x<0 or hint.x>=3: continue
		d.selected=(hint.x+1)%3
		_check(Desk.Lessons.next(d,d.game.preview(1,1),false)[1]=="","different card")
		d.selected=hint.x
		d.side=-1
		_check(Desk.Lessons.next(d,d.game.preview(-1,1),false)[1]=="","different direction")
		d.side=1
		d.stake=2
		_check(Desk.Lessons.next(d,d.game.preview(1,2),false)[1]=="","different stake")
		d.stake=1
		d.selected=-1
		await _step("card%d"%hint.x)
		_check(d.lesson[0].contains(d.game.hand[hint.x].name),"live card label")
		await _step("bar%d"%hint.y)
		_check(d.game.preview(1,1).bell_step==1,"generated first bell")
		await _frame()
		_check(d.lesson[0]==Desk.Lessons.BELL_HINT,"generated second objective")
		d._process(5.0)
		for kind: String in ["card","bar"]:
			await _frame()
			_check(d.cue_target.begins_with(kind) and d.zones.has(d.cue_target),"generated "+kind)
			d._action(d.cue_target)
		_check(d.game.preview(1,1).bell_bonus==Desk.Market.BELL_PRIZE,"generated second bell")

# Verify all 15 opening moves with both directions and stakes. Every idle
# card suggestion must lead to a real prize on the suggested lane.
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
						_check(cue[1].begins_with("bar"),"reachable idle lane")
						var tape := d.game.inspect_card(d.selected,cue[1].to_int())
						_check(d.game.preview_deltas(tape,side,stake).bell_bonus==6,"winning hint")
	print("Second move: 60 opening positions")

func _run() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1440,900)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	d = Desk.new()
	d.profile_path = "user://lesson-%d-%d.json"%[OS.get_process_id(),Time.get_ticks_usec()]
	view.add_child(d)
	d.set_process(false)
	await _random_openings()
	d.game.start_classic(1)
	d._start(false,true)
	_check_second_card()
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
	await _step("card0")
	await _step("bar0")
	await _frame()
	_check(d.cue_target=="" and d.lesson[0].contains("+15"),"the player gets a target first")
	d._process(5.0)
	await _step("card1")
	_check(not d.lesson[0].contains("$"),"hint does not price the action")
	_check(d.game.preview(1,1).bell_step==1,"first bell rings after flip")
	await _step("bar4")
	_check(d.game.preview(1,1).bell_bonus==6,"second bell earns the exact-close bonus")
	await _step("two")
	await _step("settle")
	d._process(1.5)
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
	d._action("card0")
	d._action("bar2")
	d._action("short")
	await _step("settle")
	d._process(1.5)
	_check(d.game.capital==167,"contract payout")
	d._action("pick0")
	await _frame()
	_check(d.lesson[1]=="two" and d.zones.has("two"),"leverage")
	d._action("two")
	await _frame()
	_check(d.lesson[1]!="two","no repeat prompt")
	d._action("one")
	d._action("settle")
	d._process(1.5)
	d._action("pick0")
	await _frame()
	_check(d.game.day==4 and d.coaching(),"first audit")
	_check(not d.lesson[0].contains("$"),"no audit forecast in the hint")
	if d.game.preview(d.side,d.stake).capital>=d.game.target:
		d._action("settle")
		d._process(1.5)
		d._action("pick0")
		await _frame()
		_check(d.game.day==5 and not d.coaching() and d.lesson==["",""],"independent from night five")
	DirAccess.remove_absolute(d.profile_path)
	view.free()
	print("LESSONS completed, failures ",errors)
	quit(int(errors>0))
