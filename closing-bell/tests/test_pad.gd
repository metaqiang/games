extends SceneTree
## Use Godot button events on the ordinary desk, never write the player's profile.
const Desk = preload("res://desk.gd")
const M = preload("res://market.gd")
var d:Desk
var checks := 0
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok:bool,label:String) -> void:
	checks+=1
	if not ok:
		errors+=1
		if errors<5: printerr("FAIL ",label," night=",d.game.day," ui=",d.screen,"/",d.overlay)

func _button(code:int) -> void:
	var e:=InputEventJoypadButton.new()
	e.pressed=true
	e.button_index=code
	d._input(e)
	e.pressed=false
	d._input(e)

func _frame() -> void:
	d._process(.65)
	await process_frame
	await process_frame

func _run() -> void:
	var oracle:=M.new()
	d=Desk.new()
	var path:="user://pad-%d-%d.json"%[OS.get_process_id(),Time.get_ticks_usec()]
	d.profile_path=path
	d.score.playback_enabled=false
	root.add_child(d)
	d.foley.set_quiet(true)
	d.calm=true
	d.set_process(false)
	if not d.office:
		d.office=Desk.Office.new()
		d.office.install(d)
	_check(oracle.start(2026) and M.Route.try_clear(oracle),"legal reference")
	d.palette_chosen=true
	d.seed_text="2026"
	d._start(false)
	await _frame()
	_button(JOY_BUTTON_DPAD_DOWN)
	_check(d.overlay=="itinerary","route preview")
	_button(JOY_BUTTON_DPAD_RIGHT)
	_check(d.overlay=="deck","page flip")
	_button(JOY_BUTTON_B)
	_check(d.overlay=="","back")
	_button(JOY_BUTTON_A)
	_check(d.selected==0 and d.aim>=0,"focus candle")
	_button(JOY_BUTTON_X)
	_check(d.selected<0 and not d.game.has_played(),"X cancels selection")
	_button(JOY_BUTTON_A)
	_button(JOY_BUTTON_B)
	_check(d.selected<0 and not d.game.has_played(),"B cancels selection")
	_button(JOY_BUTTON_START)
	_check(d.overlay=="menu","pause")
	_button(JOY_BUTTON_B)
	var history:Array=[]
	for move:int in oracle.serialize().moves:
		if errors: break
		if move>=M.PLAY_BASE:
			var slot:=floori(float(move-M.PLAY_BASE)/d.game.candles)
			var dest: int=(move-M.PLAY_BASE)%d.game.candles
			var slots:Array=[]
			for i in d.game.hand.size():
				if not i in d.game.used: slots.append(i)
			for n in posmod(slots.find(slot)-d.controls.cursor,slots.size()): _button(JOY_BUTTON_DPAD_RIGHT)
			_button(JOY_BUTTON_A)
			_check(d.selected==slot,"select card %d"%slot)
			for n in posmod(dest-d.aim,d.game.candles): _button(JOY_BUTTON_DPAD_RIGHT)
			_button(JOY_BUTTON_A)
		elif move==15: _button(JOY_BUTTON_DPAD_UP)
		elif move in [20,21,22,23,M.FOUR_MOVE,M.FOUR_MOVE+1]:
			if (move in [22,23,M.FOUR_MOVE+1])!=(d.side<0): _button(JOY_BUTTON_LEFT_SHOULDER)
			var target := M.FOUR if move>=M.FOUR_MOVE else 1+move%2
			var choices := d.game.stakes()
			for i in posmod(choices.find(target)-choices.find(d.stake),choices.size()):
				_button(JOY_BUTTON_RIGHT_SHOULDER)
			_check(d.stake==target,"set leverage %d"%target)
			_button(JOY_BUTTON_Y)
		elif move in [M.ROUTE_MOVE,M.ROUTE_MOVE+1,M.ROUTE_MOVE+2]:
			var index := move - M.ROUTE_MOVE
			if index==0:
				_button(JOY_BUTTON_DPAD_RIGHT)
				_button(JOY_BUTTON_DPAD_LEFT)
			else:
				for i in index: _button(JOY_BUTTON_DPAD_RIGHT)
			_check(d.game.needs_route() and d.game.route_cursor==index,"inspect route %d"%index)
			_button(JOY_BUTTON_A)
		else:
			for i in move-30: _button(JOY_BUTTON_DPAD_RIGHT)
			_button(JOY_BUTTON_A)
		history.append(move)
		_check(d.game.serialize().moves==history,"command %d"%move)
		await _frame()
	_check(d.screen=="won" and d.game.capital==oracle.capital,"12 nights and final balance")
	d.free()
	for suffix in ["",".bak",".new"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(path+suffix)
	print("Pad input: ",checks," checks, ",errors," failures")
	quit(int(errors>0))
