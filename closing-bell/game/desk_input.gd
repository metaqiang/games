extends RefCounted
## Digital pad controls. Never synthesize mouse positions or commit a wager
## from the confirm button. The bell has its own deliberate action.
var pad := false
var cursor := 0
var focus := ""
var stick := Vector2i.ZERO
const ARROWS := {JOY_BUTTON_DPAD_UP:KEY_UP, JOY_BUTTON_DPAD_DOWN:KEY_DOWN,
	JOY_BUTTON_DPAD_LEFT:KEY_LEFT, JOY_BUTTON_DPAD_RIGHT:KEY_RIGHT}

func clear() -> void:
	cursor = 0
	focus = ""

func _trigger(d: Node2D, id: String) -> void:
	focus = ""
	d.hover = ""
	d._action(id)
	d.queue_redraw()

func _cycle(d: Node2D, entries: Array, step: int) -> void:
	if entries.is_empty(): return
	cursor = posmod(cursor + step, entries.size())
	focus = entries[cursor]
	d.hover = focus
	d.hover_at = d.clock
	d.foley.cue("hover")

func _key(d: Node2D, key: Key) -> void:
	if key == KEY_NONE: return
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = key
	d._input(e)
	pad = true

func _trade(d: Node2D, b: int, step: int) -> void:
	if b==JOY_BUTTON_X: _trigger(d,"undo")
	elif b==JOY_BUTTON_Y and d.selected<0: _trigger(d,"settle")
	elif b==JOY_BUTTON_LEFT_SHOULDER: _trigger(d,"short" if d.side==1 else "long")
	elif b==JOY_BUTTON_RIGHT_SHOULDER:
		var choices: Array[int] = d.game.stakes()
		var next := choices[(choices.find(d.stake)+1)%choices.size()]
		_trigger(d,{1:"one",2:"two",4:"four"}[next])
	elif b==JOY_BUTTON_DPAD_UP and not d.game.contract.is_empty(): _trigger(d,"contract")
	elif b==JOY_BUTTON_DPAD_DOWN and d.game.has_routes(): _trigger(d,"map")
	elif d.selected>=0:
		if b==JOY_BUTTON_A and d.aim>=0: _trigger(d,"bar%d"%d.aim)
		elif step!=0:
			d.key_aim=true
			d.aim=posmod(maxi(0,d.aim)+step,d.game.candles)
			d.foley.cue("sweep")
	elif d.game.used.size()<d.game.play_limit():
		var cards := []
		for i in d.game.hand.size():
			if not i in d.game.used: cards.append("card%d"%i)
		if step!=0: _cycle(d,cards,step)
		elif b==JOY_BUTTON_A and not cards.is_empty():
			_trigger(d,cards[posmod(cursor,cards.size())])
			d.key_aim=true
			var hint:Vector2i=d.game.opening_hint
			d.aim=hint.y if d.game.day==1 and not d.game.has_played() and d.selected==hint.x else 0

func input(d: Node2D, event: InputEvent) -> bool:
	# Require the stick to return through the dead zone between taps. A held
	# axis cannot carry a selection through to a new deal.
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y]:
		var axis:int=event.axis
		var value:float=event.axis_value
		if absf(value)<.32:
			stick[axis]=0
		elif absf(value)>.68 and stick[axis]!=signi(roundi(value)):
			stick[axis]=signi(roundi(value))
			var press:=InputEventJoypadButton.new()
			press.button_index=(JOY_BUTTON_DPAD_RIGHT if value>0 else JOY_BUTTON_DPAD_LEFT) if axis==0 else (JOY_BUTTON_DPAD_DOWN if value>0 else JOY_BUTTON_DPAD_UP)
			press.pressed=true
			d._input(press)
		return true
	if event is InputEventMouse or event is InputEventKey:
		if event is InputEventMouse:
			focus=""
		pad=false
	if event is InputEventKey and event.pressed and not event.echo:
		if d.overlay=="confirm" or (d.overlay=="" and d.screen in ["won","lost"]):
			var entries:=["cancel_confirm","confirm"] if d.overlay=="confirm" else ["repeat","new","title","details","seed_copy"]
			if event.keycode in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]:
				if d.hover not in entries: cursor=0
				else: cursor=entries.find(d.hover)
				_cycle(d,entries.filter(func(x:String): return x in d.zones),1 if event.keycode in [KEY_RIGHT,KEY_DOWN] else -1)
				return true
			if event.keycode in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE] and d.hover==focus and focus in entries and focus in d.zones:
				_trigger(d,d.hover)
				return true
	if not event is InputEventJoypadButton or not event.pressed: return false
	if d.overlay in ["menu","palette","setup","language"]: return false
	pad=true
	var b:int=event.button_index
	var key:Key=ARROWS.get(b,KEY_NONE)
	var step:=1 if key==KEY_RIGHT else (-1 if key==KEY_LEFT else 0)
	if b==JOY_BUTTON_A: key=KEY_ENTER
	if b in [JOY_BUTTON_B,JOY_BUTTON_START]: key=KEY_ESCAPE
	d._clear_drag()
	if d.reel>=0 or (d.office and d.office.moving(d)):
		if b in [JOY_BUTTON_A,JOY_BUTTON_START]: _key(d,KEY_ENTER)
		return true
	if d.overlay=="study":
		if b in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]: key=KEY_1 if b==JOY_BUTTON_LEFT_SHOULDER else KEY_2
		if b==JOY_BUTTON_X: key=KEY_Z
		_key(d,key)
	elif key==KEY_ESCAPE:
		focus=""
		d._escape()
	elif d.overlay in ["itinerary","deck"]:
		if b==JOY_BUTTON_A: d._action("close")
		elif b in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER] or step!=0:
			_key(d,KEY_LEFT if b==JOY_BUTTON_LEFT_SHOULDER or step<0 else KEY_RIGHT)
	elif d.overlay=="archive":
		if b==JOY_BUTTON_LEFT_SHOULDER: key=KEY_Q
		if b==JOY_BUTTON_RIGHT_SHOULDER: key=KEY_E
		_key(d,key)
	elif d.overlay=="help":
		if b==JOY_BUTTON_A: key=KEY_SPACE
		if b==JOY_BUTTON_X: key=KEY_TAB
		_key(d,key)
	elif d.overlay!="" or (d.screen!="trade" and d.screen!="reward"):
		if d.overlay=="" and d.screen=="title" and b==JOY_BUTTON_X: key=KEY_L
		_key(d,key)
	elif b==JOY_BUTTON_BACK: _trigger(d,"deck")
	elif d.screen=="trade": _trade(d,b,step)
	elif d.game.needs_route():
		d.Itinerary.key_input(d,key)
	elif d.pending_spend!="":
		if b==JOY_BUTTON_A: _trigger(d,"spend")
	elif d.game.exchanging() and b in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
		_key(d,KEY_LEFT if b==JOY_BUTTON_LEFT_SHOULDER else KEY_RIGHT)
	elif b==JOY_BUTTON_X: _trigger(d,"reroll")
	elif b==JOY_BUTTON_Y: _trigger(d,"bounty")
	elif step!=0: _cycle(d,["pick0","pick1","pick2"],step)
	elif b==JOY_BUTTON_A: _trigger(d,"pick%d"%posmod(cursor,3))
	d.queue_redraw()
	return true

func paint(d: Node2D) -> void:
	if not pad or d.overlay!="" or d.reel>=0: return
	var id:=""
	if d.screen=="trade" and d.selected<0 and d.game.used.size()<d.game.play_limit():
		var slots: Array=[]
		for i in d.game.hand.size():
			if i not in d.game.used: slots.append("card%d"%i)
		if not slots.is_empty(): id=slots[posmod(cursor,slots.size())]
	elif d.screen=="reward" and not d.game.needs_route() and d.pending_spend=="": id="pick%d"%posmod(cursor,3)
	if id in d.zones:
		var r:Rect2=d.zones[id]
		d.Pix.rounded(d,r.grow(2),Color.TRANSPARENT,6,d.GOLD,3)
		d.Pix.diamond(d,r.get_center().x,r.end.y+2,6,d.GOLD)
