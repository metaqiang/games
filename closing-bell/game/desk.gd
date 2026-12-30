extends Node2D

## A desk is drawn in one design space. Hit boxes use the same canvas transform.
const Market = preload("res://market.gd")
const Foley = preload("res://foley.gd")
const ART := preload("res://skyline.png")
const HALL := preload("res://hall.png")
const DAWN := preload("res://dawn.png")
const Broker = preload("res://broker.gd")
const Marquee = preload("res://marquee.gd")
const Hand = preload("res://hand.gd")
const OrderTicket = preload("res://order_ticket.gd")
const Engraving = preload("res://engraving.gd")
const Preferences = preload("res://preferences.gd")
const RunSetup = preload("res://run_setup.gd")
const Cues = preload("res://table_cues.gd")
const Lessons = preload("res://lessons.gd")
const Handbook = preload("res://handbook.gd")
const RED := Color("ae3625")
const JADE := Color("09645d")
const Reward = preload("res://reward.gd")
const STRIKE := 0.105
const BEAT := 0.115
const IVORY := Color("fff2ce")
const CABINET := preload("res://cabinet.png")
const PAPER := Color("ffe6b5")
const HOT := Color("ff7c63")
const COOL := Color("65dfbb")
const GOLD := Color("efbf73")
const DIM := Color("aec5be")
const INK := Color("0b2028")
const FRAME := Color("42615e")
const ALL := Rect2(0,0,1440,810)
const SAVE := "user://night.json"
const SkillIcons = preload("res://skill_icons.gd")
const TREASURES := preload("res://relics.png")

const Stage = preload("res://exchange.gd")
var apparatus := Stage.new()
var dial := 0.0
var coins_at := -20.0
var game := Market.new()
var guidebook := preload("res://fieldguide.gd").new()
# One player preference shared by every run, never part of a market seed.
var palette_chosen := false
var green_up := false
var pending_entry := ""
var up_color: Color:
	get: return COOL if green_up else HOT
var down_color: Color:
	get: return HOT if green_up else COOL
var up_ink: Color:
	get: return JADE if green_up else RED
var down_ink: Color:
	get: return RED if green_up else JADE

func _amount_color(value: int, on_paper: bool=false) -> Color:
	if value==0: return INK if on_paper else IVORY
	if on_paper: return up_ink if value>0 else down_ink
	return up_color if value>0 else down_color

var teaching := true
var expanded := false
var menu_opened := -1.0
var last_switch := ""
var switched_at := -1.0
var lesson := ["",""]
var cue_target := ""
var cue_area := Rect2()
var turned_card := -1
var turning_at := -10.0
var hover_at := -10.0
var key_aim := false
var checked_order := ""
var played_at := -10.0
var impact_at := -10.0
var opened_from_menu := false
var title_index := 0

func coaching() -> bool:
	return teaching and game.day>=1 and game.day<=4 and screen=="trade"

# A check belongs to the exact, committed order. Hovering cannot change it.
# Store the terms, never a trusted payout. Undoing back to those terms is free.
func _order_key() -> String:
	return str([game.run_seed,game.day,game.deltas,game.used,game.signed_contract,side,stake])

func quote_known() -> bool:
	return game.difficulty==Market.EASY or (game.difficulty==Market.STANDARD and not checked_order.is_empty() and checked_order==_order_key())

func can_check_order() -> bool:
	return screen=="trade" and game.phase=="trade" and selected<0 and overlay=="" and reel<0 \
		and game.difficulty==Market.STANDARD and checked_order.is_empty()

func _simple_ticket() -> bool:
	return coaching() and not expanded and game.day==1 and game.used.size()<2 and reel<0 and side==1 and stake==1 and not game.preview(side,stake).liquidated

var foley := Foley.new()
var score := preload("res://score.gd").new()
var music_on := true
var thinking := 0.0
var ui: Font
var face: Font
var mono: Font
var bold: Font
var zones: Dictionary = {}
var hover := ""
var screen := "title"
var overlay := ""
var clock := 0.0
var elapsed := 0.0
var side := 1
var stake := 1
var selected := -1
var aim := -1
var lift := 0.0
var previous: Array[int] = []
var title_ring := -1.0
var signature := 0.0
var thud := false
var grain: Texture2D
var press_index := -1
var pressed_card := -1
var press_point := Vector2.ZERO
var pointer := Vector2.ZERO
var dragging := false
var _offset := 0.0

func viewport_size() -> Vector2:
	return get_viewport_rect().size

func _resize() -> void:
	_clear_drag()
	position = (viewport_size()-ALL.size)*0.5
	queue_redraw()

func _bounds() -> Rect2:
	return Rect2(-position,viewport_size()).grow(1.0)

func _now() -> float:
	return 0.0 if calm else clock

# Fine, stationary pigment broken by longer flecks of dry ink.
func _grain() -> Texture2D:
	var img := Image.create(384,384,false,Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 707
	for y in 384:
		for x in 384:
			var a := rng.randf()
			var c := Color(1,0.92,0.73,a*a*0.052) if rng.randf() < 0.47 else Color(0,0.03,0.06,a*a*0.098)
			img.set_pixel(x,y,c)
	for i in 1280:
		var x := rng.randi_range(8,375)
		var y := rng.randi_range(8,375)
		var c := Color(1,0.89,0.7,rng.randf_range(0.05,0.19)) if i%2 else Color(0,0,0.03,rng.randf_range(0.04,0.14))
		for n in rng.randi_range(1,5):
			img.set_pixel(x+n,y-n/2,c)
	return ImageTexture.create_from_image(img)

var muted := false
var calm := false
var best := 0
var victories := 0
var ledger: Array = []
var daily := false
var next_daily := false
var next_difficulty := Market.STANDARD
var next_candles := Market.DEFAULT_CANDLES
var preferred_setup := Vector2i(Market.STANDARD,Market.DEFAULT_CANDLES)
var save_error := false
var leaving := false
var profile_path := SAVE
var reel := -1.0
var tick := -1
var alert := ""
var alert_time := 0.0

# Use the operating system's own fonts. Direct collection loading avoids
# CoreText's virtual faces on recent macOS. No system font is redistributed.
func _typeface(path: String, index: int, names: PackedStringArray, weight: int) -> Font:
	var fallback: Font = preload("res://fallback.ttf")
	if OS.get_name() == "macOS":
		var file := FontFile.new()
		if FileAccess.file_exists(path) and file.load_dynamic_font(path) == OK and index < file.get_face_count():
			var result := FontVariation.new()
			result.base_font = file
			result.variation_face_index = index
			result.fallbacks = [fallback]
			return result
		return fallback
	var system := SystemFont.new()
	system.font_names = names
	system.font_weight = weight
	system.fallbacks = [fallback]
	return system

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var sans := "/System/Library/Fonts/Hiragino Sans GB.ttc"
	var names := PackedStringArray(["Microsoft YaHei UI","Noto Sans CJK SC","Arial"])
	ui = _typeface(sans,0,names,400)
	bold = _typeface(sans,2,names,700)
	face = _typeface("/System/Library/Fonts/Supplemental/Songti.ttc",0,["SimSun","Noto Serif CJK SC","Georgia"],800)
	mono = _typeface("/System/Library/Fonts/Menlo.ttc",1,["Consolas","DejaVu Sans Mono"],650)
	_resize()
	get_viewport().size_changed.connect(_resize)
	grain = _grain()
	_load_profile()
	foley.set_quiet(muted or DisplayServer.get_name() == "headless")
	add_child(foley)
	add_child(score)
	get_tree().auto_accept_quit = false
	get_window().close_requested.connect(_leave)

func _leave() -> void:
	if leaving:
		return
	leaving = true
	foley.set_quiet(true)
	score.silence()
	set_process_input(false)
	# Let the mixer consume the final stop command before tearing down the streams.
	await get_tree().create_timer(0.16).timeout
	get_tree().quit()


func _load_profile() -> void:
	if not FileAccess.file_exists(profile_path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(profile_path))
	if typeof(parsed) != TYPE_DICTIONARY:
		save_error = true
		return
	var record: Dictionary = parsed
	palette_chosen = record.get("green_up") is bool
	green_up = is_same(record.get("green_up"),true)
	teaching = not is_same(record.get("teaching"),false)
	muted = is_same(record.get("mute"),true)
	music_on = not is_same(record.get("music"),false)
	calm = is_same(record.get("calm"),true)
	best = maxi(0, int(str(record.get("best",0))))
	victories = maxi(0, int(str(record.get("wins",0))))
	if Market.valid_setup(record.get("difficulty"),record.get("candles")):
		preferred_setup = Vector2i(int(record.difficulty),int(record.candles))
	if record.get("run") is Dictionary and game.restore(record.run):
		daily = is_same(record.get("daily"),true)
		if record.get("checked_order") is String: checked_order = record.checked_order
		side = -1 if str(record.get("side")).to_float() == -1 else 1
		stake = 2 if str(record.get("stake")).to_float() == 2 else 1
		if record.get("ledger") is Array:
			for v: Variant in record.ledger.slice(0,12):
				if v is float or v is int:
					ledger.append(int(v))

func _save() -> void:
	var data := {"music":music_on,"teaching":teaching,"mute":muted,"calm":calm,"best":best,"wins":victories,"ledger":ledger,
		"daily":daily,"side":side,"stake":stake,
		"difficulty":preferred_setup.x,"candles":preferred_setup.y}
	if palette_chosen: data.green_up = green_up
	if game.phase != "":
		data.run = game.serialize()
		if not checked_order.is_empty(): data.checked_order = checked_order
	var file := FileAccess.open(profile_path + ".new",FileAccess.WRITE)
	save_error = true
	if file == null:
		return
	file.store_string(JSON.stringify(data))
	file.flush()
	var error := file.get_error()
	file.close()
	if error == OK:
		save_error = DirAccess.rename_absolute(profile_path + ".new",profile_path) != OK

func counting() -> bool:
	return reel>=0 and reel<STRIKE+(game.last.exit+1)*BEAT

func tally_amount() -> int:
	if not counting(): return game.last.pnl
	return 0 if tick<0 else game.last.path[tick]*game.last.stake

func _process(dt: float) -> void:
	clock += dt
	elapsed += dt
	score.mix_desk(self,dt)
	if screen=="trade" and overlay=="" and reel<0 and game.day==1 and game.used.size()==1:
		if aim>=0 and selected>=0: thinking=0.0
		else: thinking+=dt
	lift = maxf(0, lift - dt*3.2)
	alert_time -= dt
	signature = maxf(0,signature-dt*2.7)
	if title_ring >= 0.0:
		if title_ring < STRIKE and title_ring+dt >= STRIKE:
			foley.cue("bell")
		title_ring += dt
		if title_ring >= 1.0: title_ring = -1
	if reel >= 0:
		reel += dt
		var duration: float = STRIKE + (game.last.exit + 1)*BEAT + 0.24
		if not thud and reel >= STRIKE:
			foley.cue("bell")
			thud = true
		var candle := floori((reel-STRIKE)/BEAT)
		if candle > tick and tick < game.last.exit:
			tick = mini(candle,game.last.exit)
			foley.tally(tick,game.deltas[tick]*side*stake,game.candles)
		if reel >= duration: _finish()
	queue_redraw()

func _finish() -> void:
	reel = -1
	screen = game.phase
	if screen=="lost" or game.last.pnl<0:
		foley.cue("loss")
	elif screen=="won" or game.day%4==0:
		foley.cue("jackpot")
	else:
		foley.cue("cash" if game.last.pnl>0 else "stamp")
	_change()

func _change() -> void:
	title_index=0
	impact_at=-10.0
	_clear_drag()
	opened_from_menu = false
	expanded = false
	thinking = 0.0
	key_aim = false
	played_at = -10.0
	coins_at = -20.0
	apparatus.chime_at = -20.0
	turned_card = -1
	hover_at = -10.0
	elapsed = 0.0
	signature = 0.0
	title_ring = -1.0
	previous.clear()
	zones.clear()
	hover = ""
	selected = -1
	aim = -1
	overlay = ""
	lift = 0.0
	alert_time = 0
	queue_redraw()

func _running() -> bool:
	return game.phase == "trade" or game.phase == "reward"

func _start(is_daily: bool, replay: bool = false) -> void:
	if replay:
		game.restart()
	else:
		var run_seed := int(Time.get_date_string_from_system().replace("-","")) if is_daily else randi()
		var level := Market.STANDARD if is_daily else next_difficulty
		var count := Market.DEFAULT_CANDLES if is_daily else next_candles
		if not game.start(run_seed,level,count):
			_msg("未找到可通关的行情，请重新开局")
			return
		if not is_daily: preferred_setup = Vector2i(level,count)
	daily = is_daily
	checked_order = ""
	ledger.clear()
	side = 1
	stake = 1
	screen = "trade"
	_change()
	_save()
	foley.cue("paper")

func _ask_new(is_daily: bool) -> void:
	if _running():
		next_daily = is_daily
		overlay = "confirm"
	else:
		_start(is_daily)

func _go_trade() -> void:
	screen = game.phase
	_change()
	foley.cue("paper")

func _msg(message: String) -> void:
	alert = message
	alert_time = 2.2

func _zone_at(p: Vector2) -> String:
	# A direct click on the instruction is the same as clicking its subject.
	if not cue_target.begins_with("bar") and cue_target in zones and cue_area.has_point(p) and overlay=="":
		return cue_target
	for id: String in zones:
		if zones[id].has_point(p):
			return id
	if cue_target.begins_with("bar") and cue_target in zones and cue_area.has_point(p) and overlay=="":
		return cue_target
	return ""

func _clear_drag() -> void:
	dragging = false
	press_index = -1

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		_clear_drag()
		hover = ""
		aim = -1

func _input(event: InputEvent) -> void:
	if reel >= 0:
		# Settle is already committed. A later tap can only finish the count.
		var key_down: bool=event is InputEventKey and event.pressed and not event.echo
		var tapped: bool=event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT
		if key_down and event.keycode==KEY_M: _action("mute")
		elif reel>=0.20 and (tapped or (key_down and event.keycode in [KEY_SPACE,KEY_ENTER,KEY_KP_ENTER])):
			_finish()
		return
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		key_aim = false
		pointer = to_local(event.position)
		var id := _zone_at(pointer)
		if hover!=id: hover_at = clock
		if screen=="title" and overlay=="" and id in ["resume","new","daily"]:
			title_index=Marquee.actions(_running()).find(id)
		if hover != id and id != "":
			if selected>=0 and id.begins_with("bar"): foley.cue("sweep")
			else: foley.cue("hover")
		hover = id
		if press_index>=0 and press_point.distance_squared_to(pointer)>144:
			dragging = true
		if selected >= 0 and overlay.is_empty():
			aim = id.to_int() if id.begins_with("bar") else -1
		if event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
				_clear_drag()
				_escape()
			elif event.button_index == MOUSE_BUTTON_LEFT:
				if event.pressed:
					if id.begins_with("card"):
						pressed_card = selected
						press_point = pointer
						press_index = id.to_int()
						if selected!=press_index: _action(id)
					elif id!="": _action(id)
				elif press_index >= 0:
					if dragging:
						if aim >= 0: _action("bar%d"%aim)
						else:
							selected = -1
							aim = -1
					elif pressed_card == press_index:
						selected = -1
						aim = -1
					_clear_drag()
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key: int = event.keycode
	if press_index>=0:
		# Only interrupt the gesture when switching input method or leaving the table.
		if key in [KEY_ESCAPE,KEY_TAB,KEY_H,KEY_F,KEY_Z,KEY_C,KEY_1,KEY_2,KEY_3]: _clear_drag()
		elif key not in [KEY_M,KEY_G]: return
	if key == KEY_ESCAPE:
		_escape()
	elif key == KEY_F:
		_action("full")
	elif key == KEY_M:
		_action("mute")
	elif key == KEY_G and overlay in ["","menu"] and (overlay=="menu" or screen=="trade"):
		_action("teaching")
	elif overlay=="setup":
		if key in [KEY_UP, KEY_W, KEY_DOWN, KEY_S]:
			var step := 1 if key in [KEY_DOWN,KEY_S] else -1
			_action("difficulty%d"%posmod(next_difficulty+step,Market.DIFFICULTIES.size()))
		elif key in [KEY_LEFT, KEY_A, KEY_RIGHT, KEY_D]:
			var step := 1 if key in [KEY_RIGHT,KEY_D] else -1
			_action("candles%d"%clampi(next_candles+step,Market.MIN_CANDLES,Market.MAX_CANDLES))
		elif key in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
			_action("begin_run")
	elif overlay=="palette":
		if key in [KEY_1,KEY_KP_1]: _action("red_up")
		elif key in [KEY_2,KEY_KP_2]: _action("green_up")
		elif key in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
			_action("green_up" if hover=="green_up" else "red_up")
	elif overlay != "":
		if overlay=="help" and key in [KEY_LEFT,KEY_RIGHT,KEY_SPACE,KEY_TAB]:
			var actions := {KEY_LEFT:"guide_prev",KEY_RIGHT:"guide_next",KEY_SPACE:"guide_try",KEY_TAB:"guide_keys"}
			_action(actions[key])
		elif overlay=="menu" and key==KEY_H:
			_action("help")
		elif overlay=="menu" and key==KEY_TAB and screen!="title":
			_action("deck")
		elif (key==KEY_ENTER and overlay!="confirm") or (key==KEY_H and overlay=="help"):
			_action("close")
	elif key == KEY_H:
		_action("help")
	elif key == KEY_TAB and screen != "title":
		_action("deck")
	elif screen == "title":
		var entries := Marquee.actions(_running())
		if key in [KEY_UP,KEY_DOWN,KEY_W,KEY_S]:
			hover=""
			title_index=posmod(title_index+(1 if key in [KEY_DOWN,KEY_S] else -1),entries.size())
			foley.cue("hover")
		elif key in [KEY_ENTER,KEY_SPACE,KEY_KP_ENTER]:
			_action(entries[title_index])
	elif screen == "trade":
		match key:
			KEY_1,KEY_2,KEY_3:
				key_aim = true
				_action("card%d" % (key-KEY_1))
			KEY_A,KEY_LEFT,KEY_D,KEY_RIGHT:
				if selected >= 0:
					key_aim = true
					foley.cue("sweep")
					aim = (aim+1)%game.candles if key in [KEY_D,KEY_RIGHT] else posmod(maxi(aim,0)-1,game.candles)
				else:
					_action("long" if key in [KEY_A,KEY_LEFT] else "short")
			KEY_W,KEY_UP: _action("one")
			KEY_S,KEY_DOWN: _action("two")
			KEY_Z: _action("undo")
			KEY_C: _action("contract")
			KEY_V: _action("check_order")
			KEY_SPACE,KEY_ENTER:
				if selected < 0: _action("settle")
				elif aim >= 0: _action("bar%d" % aim)
				else:
					key_aim = true
					aim = 0
	elif screen == "reward" and key==KEY_R:
		_action("reroll")
	elif screen == "reward" and key >= KEY_1 and key <= KEY_3:
		_action("pick%d" % (key-KEY_1))
	elif screen in ["won","lost"] and key == KEY_ENTER:
		_action("repeat")

func _escape() -> void:
	if overlay != "":
		_action("close")
	elif selected >= 0:
		selected = -1
		aim = -1
	else:
		_action("menu")

func _action(id: String) -> void:
	if id=="pile": id="deck"
	if id=="details" and (screen!="trade" or selected>=0 or not quote_known()): return
	if id=="check_order":
		if can_check_order():
			checked_order = _order_key()
			impact_at = clock
			zones.clear()
			foley.cue("stamp")
			_save()
		return
	if reel >= 0 and id!="mute":
		return
	if not palette_chosen and id in ["resume","daily","new"]:
		pending_entry = id
		overlay = "palette"
		hover = ""
		menu_opened = clock
		zones.clear()
		foley.cue("paper")
		return
	if overlay=="setup" and (id.begins_with("difficulty") or id.begins_with("candles")):
		if id.begins_with("difficulty"): next_difficulty = id.to_int()
		else: next_candles = id.to_int()
		foley.cue("click")
		return
	if id in ["green_up","red_up","palette_toggle"]:
		var first := overlay=="palette" and id!="palette_toggle"
		if not first and not (overlay=="menu" and id=="palette_toggle"): return
		green_up = id=="green_up" if first else not green_up
		palette_chosen = true
		_save()
		foley.cue("stamp")
		if first:
			var entry := pending_entry
			pending_entry = ""
			overlay = ""
			hover = ""
			_action(entry)
		return
	if id in ["undo","contract","one","two","long","short","teaching","menu","help","deck","details","choices"] or id.begins_with("card"):
		played_at = -10.0
	if id=="gong" and screen=="trade" and overlay=="" and selected<0:
		_action("settle")
		return
	if id.begins_with("relic") and overlay=="":
		_action("deck")
		return
	if id=="controls" and overlay=="menu":
		_action("help")
		guidebook.keys = true
		return
	if id.begins_with("guide_"):
		if overlay=="help": guidebook.act(id,self)
		return
	if id in ["music","mute","full","calm","teaching"]:
		last_switch = id
		switched_at = clock
	if id in ["music","mute","menu","deck","full","help","close","cancel_confirm","calm","long","short","one","two","quit","title","teaching","choices"]:
		foley.cue("click")
	# A quick drag may complete within a single rendered frame.
	if not id.begins_with("card") and id not in ["mute","teaching"]: zones.clear()
	match id:
		"full":
			var windowed := DisplayServer.window_get_mode() not in [DisplayServer.WINDOW_MODE_FULLSCREEN,DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if windowed else DisplayServer.WINDOW_MODE_WINDOWED)
		"music":
			music_on = not music_on
			score.mix_desk(self,0.016)
			_save()
		"mute":
			muted = not muted
			score.mix_desk(self,0.016)
			foley.set_quiet(muted or DisplayServer.get_name() == "headless")
			_save()
		"calm":
			calm = not calm
			_save()
		"teaching":
			teaching = not teaching
			_save()
		"choices":
			expanded = true
		"menu","help","deck","details":
			if id=="menu":
				menu_opened = clock
				last_switch = ""
			opened_from_menu = overlay=="menu" and id in ["help","deck"]
			if id=="help":
				guidebook.open(self)
			overlay = id
			hover = ""
			aim = -1
		"close","cancel_confirm":
			pending_entry = ""
			overlay = "menu" if opened_from_menu and overlay in ["help","deck"] else ""
			opened_from_menu = false
			hover = ""
		"title":
			screen = "title"
			_change()
		"quit": _leave()
		"new":
			next_difficulty = preferred_setup.x
			next_candles = preferred_setup.y
			overlay = "setup"
			hover = ""
			menu_opened = clock
			foley.cue("paper")
		"begin_run":
			if overlay=="setup": _ask_new(false)
		"daily": _ask_new(true)
		"confirm":
			if overlay=="confirm": _start(next_daily)
		"repeat": _start(daily,true)
		"resume": _go_trade()
		"long","short","one","two":
			expanded = true
			if id in ["long","short"]: side = 1 if id == "long" else -1
			else: stake = 1 if id == "one" else 2
			impact_at = clock
			_save()
		"ring":
			if title_ring < 0:
				if calm: foley.cue("bell")
				else:
					title_ring = 0.0
					foley.cue("wing")
		"reroll":
			if screen=="reward" and game.reroll():
				hover=""
				elapsed=0
				foley.cue("shuffle")
				_save()
		"contract":
			if game.toggle_contract():
				selected = -1
				aim = -1
				signature = 1.0
				foley.cue("stamp" if game.signed_contract else "undo")
				_save()
			elif not game.contract.is_empty(): _msg("先撤回，再改签")
		"undo":
			thinking = 0.0
			coins_at = -20.0
			apparatus.chime_at = -20.0
			previous = game.deltas.duplicate()
			if game.undo():
				impact_at = -10.0
				played_at = -10.0
				turned_card = -1
				lift = 1
				foley.cue("undo")
				selected = -1
				aim = -1
				_save()
		"settle":
			if selected >= 0:
				selected = -1
				aim = -1
				_msg("已取消选牌")
				return
			if game.settle(side,stake).is_empty(): return
			ledger.append(game.capital)
			best = maxi(best,game.capital)
			if game.phase == "won": victories += 1
			_save()
			reel = 0
			thud = false
			if not calm: foley.cue("wing")
			tick = -1
			if calm: _finish()
		_:
			var i := id.to_int()
			if id.begins_with("card") and i >= 0 and i < game.hand.size() and not i in game.used and game.used.size() < game.play_limit():
				selected = i if i != selected else -1
				aim = -1
				foley.cue("paper")
			elif id.begins_with("bar"):
				previous = game.deltas.duplicate()
				if game.play(selected,i):
					thinking = 0.0
					turned_card = selected
					turning_at = clock
					played_at = clock
					impact_at = clock
					var now := game.preview(side,stake)
					if (now.bell_step==1 and game.used.size()==1) or now.bell_step==2:
						apparatus.chime_at=clock+0.19
						if now.bell_step==2: coins_at=clock
						foley.cue("chime" if now.bell_step==1 else "jackpot")
					lift = 1
					selected = -1
					aim = -1
					foley.cue("stamp")
					foley.impression(_changed_count(previous,game.deltas))
					_save()
				else: _msg("先选一张牌")
			elif id.begins_with("pick") and game.pick(i):
				checked_order = ""
				foley.cue("shuffle")
				best = maxi(best,game.capital)
				side = 1
				stake = 1
				_go_trade()
				_save()

func _text(s: String, x: float, y: float, sz: int, color: Color=PAPER, font: Font=null, width: float=0, align: int=0) -> void:
	if font == null: font = ui
	if width > 0:
		var length := font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
		if length > width: sz = maxi(11,floori(sz*width/length))
	draw_string(font,Vector2(x,y),s,align,width if width>0 else -1.0,sz,color)

func _mid(s: String, x: float, y: float, width: float, sz: int, color: Color=PAPER, font: Font=null) -> void:
	_text(s,x,y,sz,color,font,width,HORIZONTAL_ALIGNMENT_CENTER)

func _right(s: String, x: float, y: float, width: float, sz: int, color: Color=PAPER, font: Font=null) -> void:
	_text(s,x-width,y,sz,color,font,width,HORIZONTAL_ALIGNMENT_RIGHT)

func _line(x: float,y: float,u: float,v: float,c: Color=FRAME,w: float=1) -> void:
	draw_line(Vector2(x,y),Vector2(u,v),c,w,true)

func _box(x: float,y: float,w: float,h: float,c: Color) -> void:
	draw_rect(Rect2(x,y,w,h),c)

func _tile(index: int, x: float, y: float, size: float, tint: Color=Color.WHITE) -> void:
	if index >= 16:
		var step := TREASURES.get_size()*0.25
		var xy := Vector2(index%4,(index-16)>>2)*step
		draw_texture_rect_region(TREASURES,Rect2(x,y,size,size),Rect2(xy,step),tint)
		return
	var src := Rect2((index%4)*313.5, [0,319,628,915][index>>2],313.5,[318,306,282,310][index>>2])
	draw_texture_rect_region(CABINET,Rect2(x,y,size,size),src,tint)

func _item_tile(item: Dictionary, x: float, y: float, size: float, tint: Color=Color.WHITE) -> void:
	if item.kind=="card":
		SkillIcons.paint(self,item.id,Rect2(x,y,size,size),tint)
	elif item.kind=="relic":
		for i in Market.RELICS.size():
			if Market.RELICS[i][0]==item.id:
				_tile(16+i,x,y,size,tint)
				return

func _money(n: int) -> String:
	if n == 0: return "$0"
	return ("+" if n > 0 else "−") + "$%d" % absi(n)

func _pm(n: int) -> String:
	return ("+" if n > 0 else "")+str(n)

func _step(start: float, span: float) -> float:
	if calm: return 1.0
	return 1.0-pow(1.0-clampf((elapsed-start)/span,0,1),3)

func _wash(rect: Rect2, color: Color, skew: float=1.0) -> void:
	var a := rect.position
	var w := rect.size.x
	var h := rect.size.y
	var t := minf(h*0.06,skew)
	draw_colored_polygon(PackedVector2Array([
		a+Vector2(t*0.5,t),a+Vector2(w*0.42,0),a+Vector2(w-t,-t*0.3),
		a+Vector2(w,h*0.7),a+Vector2(w-t,h),a+Vector2(w*0.34,h-t*0.5),
		a+Vector2(0,h+t*0.4),a+Vector2(t*0.25,h*0.5)
	]),color)

func _paper(r: Rect2,c: Color) -> void:
	_wash(Rect2(r.position+Vector2(4,7),r.size),Color("020910ae"),3)
	_wash(r,c,3.4)
	var a := r.position
	var b := r.end
	_line(a.x+4,a.y+4,b.x-8,a.y+1,Color("fff2be88"),1.3)
	_line(b.x-3,b.y-3,b.x-4,a.y+7,Color("99755059"),1.7)
	for i in 9:
		var dx := fposmod(139.3*i,r.size.x-26)
		_line(a.x+dx+1,b.y-3,a.x+dx+21,b.y-5,Color("7c5c353b"))

func _button(id: String,s: String,x: float,y: float,w: float,h: float,style: String="",sz: int=20) -> void:
	var lit := hover == id
	zones[id] = Rect2(x,y,w,h)
	if lit and not calm: y -= 2
	var bg := Color("102c32") if not lit else Color("264447")
	var fg := PAPER if not lit else IVORY
	var border := GOLD if lit else Color("65827c")
	match style:
		"action","active":
			bg = IVORY if lit else (GOLD if style=="action" else COOL)
			border = bg
			fg = INK
		"paper":
			bg = IVORY if lit else Color("e8d4ab")
			border = Color("997b54")
			fg = INK
		"chosen":
			bg = Color("21483e") if lit else INK
			border = bg
		"bare": fg = GOLD if lit else PAPER
	if style != "bare":
		var r := Rect2(x,y,w,h)
		_wash(Rect2(x+2,y+4,w,h),Color("020d1390"),1.6)
		_wash(r,border,1.5)
		_wash(r.grow(-1.4),bg,1.4)
		_line(x+5,y+1,x+w*0.7,y,Color("fffaea5e"))
	elif lit:
		_line(x+14,y+h-4,x+w-14,y+h-6,GOLD,2)
	_mid(s,x+6,y+h/2+sz*0.35,w-12,sz,fg,bold)

func _night() -> void:
	var r := _bounds()
	var t := _now()
	if screen=="title" or overlay in ["palette","menu","setup"]:
		Marquee.background(self,r)
		if overlay in ["palette","menu","setup"]: draw_rect(r,Color("03090b42"))
		return
	if screen=="trade":
		Engraving.paint(self,r)
		return
	if screen in ["reward","lost"]:
		var scale_hall := maxf(r.size.x/HALL.get_width(),r.size.y/HALL.get_height())
		var full := HALL.get_size()*scale_hall
		draw_texture_rect(HALL,Rect2(r.get_center()-full*0.5,full),false)
		draw_rect(r, Color("130f1bc6" if screen=="lost" else "120d19a9"))
		if not calm:
			for i in 37:
				var dust := Vector2(r.position.x+fposmod(235.43*i+9*cos(t*0.69+i),r.size.x), r.end.y-fposmod(71.2*i+(4+i%5)*t,r.size.y))
				draw_circle(dust,1.35+0.74*cos(1.1*t+i),Color("ffcc716e"))
		return
	var k := maxf(r.size.x/ART.get_width(),r.size.y/ART.get_height())
	var extent := ART.get_size()*k*1.022
	var xy := r.get_center()-extent*0.5+Vector2(4.5*sin(t*0.31),3.0*cos(t*0.25))
	var daybreak := 0.0
	if screen=="won":
		daybreak = _step(0,1.75)
	if daybreak<1.0: draw_texture_rect(ART,Rect2(xy,extent),false)
	if daybreak>0:
		draw_texture_rect(DAWN,Rect2(xy,extent),false,Color(1,1,1,daybreak))
	if screen=="won":
		draw_rect(r,Color("0e18133d"))
	if calm: return
	for i in roundi(129*(1-daybreak)):
		var dx := 2.0+fposmod(i*13.74,9)
		var rate := 15+dx*4.9
		var x := fposmod(i*273.51-t*rate*2.1,r.size.x+32)+r.position.x
		var y := fposmod(i*151.47+t*rate*4,r.size.y+64)-36+r.position.y
		_line(x,y,x-dx,y+dx*1.95,Color(0.87,0.96,1.0,0.04+0.007*dx),0.85)
	for i in 13:
		var u := fposmod(i*0.37+t*(0.031+i*0.002),1)
		var x := r.end.x+55-u*(r.size.x+120)
		var y := r.position.y+lerpf(0.08,0.97,fposmod(i*0.67+u*0.57,1.0))*r.size.y+34*sin(t*1.51+i)
		if x < 555 and y<685: continue
		var z := (0.55+fposmod(i*0.74,0.88))*(1.7 if i==4 else 1.0)
		var h := z*(0.6+5.4*absf(sin(i+t*3.1)))
		draw_set_transform(Vector2(x,y),0.55*sin(i*3.0+t*1.47)-0.41)
		draw_colored_polygon(PackedVector2Array([Vector2(-9*z,0),Vector2(z,-3*z),Vector2(10*z,-z),Vector2(12*z,h),Vector2(z,h-z),Vector2(-8*z,h+z)]),Color("ffdf94ad") if i%3 else Color("ffeccfe3"))
	draw_set_transform_matrix(Transform2D.IDENTITY)

func _draw() -> void:
	zones.clear()
	cue_target = ""
	cue_area = Rect2()
	_offset = 0.0 if screen=="trade" else minf(88,position.y*0.70)
	_night()
	if overlay in ["palette","menu","setup"]:
		if overlay=="palette": Preferences.palette(self)
		elif overlay=="setup": RunSetup.paint(self)
		else: Preferences.paint(self)
	else:
		match screen:
			"title": Marquee.paint(self)
			"trade": _trade()
			"reward": Reward.paint(self)
			"lost","won": _end()
		if overlay != "":
			zones.clear()
			draw_rect(_bounds(),Color("010910d5"))
			if overlay=="details": _details()
			elif overlay=="help": guidebook.paint(self)
			else: Handbook.paint(self)
	if alert_time > 0 or save_error:
		_paper(Rect2(408,21,624,48),INK)
		_mid("存档写入失败，请检查磁盘空间" if save_error else alert,426,53,588,19,GOLD,bold)
	draw_texture_rect(grain,_bounds(),true,Color(1,1,1,0.42 if screen in ["trade","title"] else 0.80))
	if elapsed < 0.15 and not calm:
		draw_rect(_bounds(),Color(0.02,0.04,0.07,0.48*(1.0-elapsed/0.15)))
	if DisplayServer.get_name() != "headless":
		var hand := _zone_at(get_local_mouse_position()) != ""
		var cursor := Input.CURSOR_POINTING_HAND if hand else Input.CURSOR_ARROW
		if Input.get_current_cursor_shape() != cursor:
			Input.set_default_cursor_shape(cursor)

func _changed_count(before: Array[int], after: Array[int]) -> int:
	var total := 0
	for i in before.size():
		if before[i]!=after[i]: total+=1
	return total

func _trade() -> void:
	var projected := game.inspect_card(selected,aim)
	var ghost := not projected.is_empty()
	var values := projected if ghost else game.deltas
	# Only the chart sees a proposed edit. Everything else reads the live order.
	var quote := game.preview(side,stake) if reel < 0 else game.last
	lesson = Lessons.next(self,quote,ghost)
	if coaching() and overlay=="" and reel<0:
		cue_target = ("bar%d"%aim) if ghost else lesson[1]
		if ghost:
			var how := "松手落牌" if dragging else ("回车落牌" if key_aim else "点击落牌")
			var changes := _changed_count(game.deltas,values)
			lesson[0] = how+"  ·  "+("改动 %d 根"%changes if changes else "行情不变")
		elif key_aim and cue_target.begins_with("bar"):
			lesson[0] = "方向键选一根"
	_heading()
	apparatus.present(self,values,quote,ghost)
	_mission(quote)
	Hand.paint(self)
	OrderTicket.paint(self,quote)
	Cues.prompt(self)
	_gold_rush()
	_table_menu()
	if dragging and selected>=0 and overlay=="":
		var point := Vector2(clampf(pointer.x+18,20,1258),clampf(pointer.y+17,10,743))
		if not calm:
			var start: Vector2=zones["card%d"%selected].get_center()-Vector2(0,113)
			var path := PackedVector2Array()
			for i in 23:
				var u:=i/22.0
				path.append(start.lerp(pointer,u)+Vector2(-25,-48)*sin(u*PI))
			draw_polyline(path,Color("20161899"),4.4,true)
			draw_polyline(path,Color("ffe0a5d9"),1.65,true)
			draw_circle(pointer,5,GOLD,true,-1,true)
		if ghost:
			draw_circle(pointer,10,Color("151711bd"),false,3,true)
			draw_circle(pointer,10,GOLD,false,1.5,true)
		else:
			_paper(Rect2(point,Vector2(156,56)),PAPER)
			_item_tile(game.hand[selected],point.x+6,point.y+6,44)
			_mid(game.hand[selected].name,point.x+55,point.y+36,91,22,INK,face)
	if reel >= 0: zones.clear()

func _heading() -> void:
	var cash: int = game.capital if reel<0 else game.capital-game.last.pnl+tally_amount()
	var brass := Color("d7ad6d")
	var etched := Color("d7ad6d70")
	# The crescent and twelve positions form a single day counter.
	draw_circle(Vector2(93,66),15,brass,true,-1,true)
	draw_circle(Vector2(99,61),14,Color("142627"),true,-1,true)
	_text("第 %02d 夜"%game.day,122,76,32,IVORY,face)
	for i in 12:
		var x := 268.0+i*16+(i>>2)*10
		var r := 6.5 if i==game.day-1 else 4.0
		var c := IVORY if i==game.day-1 else (brass if i<game.day else Color("556562"))
		draw_colored_polygon(PackedVector2Array([Vector2(x-r*0.77,65),Vector2(x,65-r),Vector2(x+r*0.77,65),Vector2(x,65+r)]),c)
		if i==game.day-1: _line(x-5,79,x+5,79,brass,1.8)
	_text("资金",548,73,17,DIM,bold)
	_text("$%d"%cash,600,77,31,IVORY,mono,117)
	_line(724,49,724,82,etched,1.35)
	_text("第 %d 夜目标"%(game.act*4),750,73,17,DIM,bold)
	_right("$%d"%game.target,957,76,96,29,GOLD,mono)
	_line(76,99,960,99,etched)
	_line(548,99,548+409*clampf(float(cash)/game.target,0,1),99,brass,2)

func _bell_meter(q: Dictionary,total: int) -> void:
	var y := 440.0
	var amount := _pm(total)
	_text("合计",82,y+7,19,DIM,bold)
	_text(amount,139,y+9,25,IVORY,mono,69)
	_line(222,y,730,y,Color("070e10"),6)
	var value := clampf(total/15.0,0,1)
	if calm or lift==0 or previous.size()!=game.candles: dial=value
	else: dial=lerpf(clampf(float(previous.reduce(func(a,b): return a+b,0))/15,0,1),value,1-pow(lift,3))
	_line(222,y,222+dial*508,y,GOLD if total<=15 else HOT,3)
	for i in 16:
		var x := 222.0+i*508.0/15
		_line(x,y-4,x,y+4,IVORY if i/15.0<=dial else Color("947c54"),1.5)
	draw_circle(Vector2(222+dial*508,y),6,IVORY,true,-1,true)
	for flag: int in [Market.BELL_FIRST,Market.BELL_FINAL]:
		var x := 222+508*flag/15.0
		var hit: bool = q.bell_step>=(1 if flag==11 else 2)
		var box := Rect2(x-30,y-16,60,32)
		draw_rect(box,GOLD if hit else Color("0b191d"))
		draw_rect(box,GOLD if hit else Color("bc995d"),false,1.4)
		_mid("+%d"%flag,x-28,y+7,56,19,INK if hit else IVORY,mono)
	var bump := 1.0+0.16*sin(clampf((clock-apparatus.chime_at+0.13)*4,0,1)*PI) if not calm else 1.0
	draw_set_transform(Vector2(823,y),0,Vector2.ONE*bump)
	draw_circle(Vector2.ZERO,17,Color("c98c41"),true,-1,true)
	draw_circle(Vector2(0,-1),15,GOLD,true,-1,true)
	draw_circle(Vector2(0,-1),12,Color("895125"),false,1.2,true)
	_mid("$",-13,5,26,17,INK,mono)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	_text("+$6" if q.bell_step==2 else ("错过" if game.used.size()==2 else "金铃 $6"),852,y+7,21,GOLD if q.bell_step==2 else PAPER,bold,109)
	if lesson[0]==Lessons.BELL_HINT and overlay=="":
		_mid(Lessons.BELL_HINT,650,490,160,20,GOLD,bold)

func _gold_rush() -> void:
	var elapsed_hit := clock-coins_at
	if calm or elapsed_hit<0 or elapsed_hit>1.28 or overlay!="":return
	for i in 18:
		var t := clampf((elapsed_hit-i*0.014)/0.96,0,1)
		if t<=0 or t>=1:continue
		var a := Vector2(729,446-_offset*0.25)
		var b := Vector2(1209,563)
		var p := a.lerp(b,t*t)+Vector2(212*sin(i*2.331),-188-124*cos(i*1.985))*sin(t*PI)
		var k := (0.75+0.29*sin(i))*sin(t*PI)
		draw_set_transform(p,4*t+i,Vector2(k*(0.18+0.82*absf(cos(t*15+i))),k))
		draw_circle(Vector2(2,3),17,Color("a96025"))
		draw_circle(Vector2.ZERO,17,GOLD,true,-1,true)
		draw_circle(Vector2.ZERO,14,IVORY,false,2,true)
		_mid("$",-13,6,26,18,Color("86451b"),mono)
	draw_set_transform_matrix(Transform2D.IDENTITY)

func _mission(q: Dictionary) -> void:
	if q.bell_goal>0 and reel<0: return
	var y := 444.0 if game.boss=="" else 463.0
	if game.boss!="" and reel<0:
		_mid(game.boss+"    /    "+game.rule,81,421,877,18,GOLD,bold)
	if reel>=0:
		if counting():
			for i: int in q.exit+1:
				var x := Stage.lane(i,game.candles).get_center().x
				var color := _amount_color(game.deltas[i]*side)
				if i<=tick:
					_mid(_money(game.deltas[i]*side*stake),x-74,y+10,148,24 if i==tick else 19,color,mono)
				else:
					_line(x-8,y,x+8,y,FRAME,2)
			return
		_text("成交",85,458,24,GOLD,face)
		_text(_breakdown(q),172,457,21,IVORY,ui,773)
		return
	if game.contract.is_empty() or (not game.signed_contract and not game.used.is_empty()):
		var status := ""
		if game.boss!="":
			var gap := game.target-game.capital
			status = "本夜需净赚 $%d"%gap if gap>0 else "守住 $%d 即可过关"%game.target
		elif game.bells:
			status = "连胜点  %d    ·    盈利 +1，持平或亏损清零"%game.win_chain
		else:
			status = "每点 $%d    ·    累计亏 %d 点停手"%[stake,q.stop]
		_mid(status,79,y+7,878,20,PAPER,bold)
		return
	var c := game.contract
	var signed_deal := game.signed_contract
	var ink := GOLD
	var can_sign := game.used.is_empty()
	# A small wax seal, one line of terms and a metal signature tab.
	var panel := Rect2(78,y-29,882,58)
	draw_rect(panel,Color("071718b0"))
	_line(78,y-29,960,y-29,Color("dfb4806b"))
	_line(78,y+29,960,y+29,Color("dfb4806b"))
	var seal := Vector2(115,y)
	draw_circle(seal+Vector2(1,2),24,Color("09080890"),true,-1,true)
	for i in 20:
		var p := seal+Vector2.from_angle(TAU*i/20)*18
		draw_circle(p,5.0+0.9*sin(i*2.1),Color("8c2a1b"),true,-1,true)
	draw_circle(seal,20,Color("a5371e"),true,-1,true)
	draw_circle(seal,17,Color("e49556"),false,1.3,true)
	_mid("契",96,y+7,38,21,IVORY,face)
	_text("密约",153,y+8,23,ink,face)
	_line(222,y-15,222,y+15,Color("dfb48077"))
	_text(c.rule,244,y+7,19,IVORY,bold,306)
	_text("出 1 张",560,y+6,17,DIM,ui,75)
	_text("+$%d"%c.reward,650,y+7,19,GOLD,mono,70)
	_text("−$%d"%c.penalty,722,y+7,19,HOT,mono,70)
	if can_sign:
		var lit := hover=="contract" or cue_target=="contract"
		var shift := 4*sin(PI*signature) if not calm else 0.0
		var r := Rect2(811,y-20+shift,136,40)
		zones["contract"]=r
		draw_rect(r,Color("f5d28e") if lit else Color("293430"))
		draw_rect(r.grow(-3),Color("996935") if lit else ink,false,1.15)
		_mid("撤约" if signed_deal else "签约",811,y+7+shift,136,20,INK if lit else ink,face)
	else:
		_right("已履约" if q.contract_met else "未履约",934,y+7,137,18,IVORY if q.contract_met else HOT,bold)

func _table_menu() -> void:
	var outer := _bounds()
	var center := Vector2(1393,45) if screen=="trade" else Vector2(outer.end.x-49,outer.position.y+49)
	zones["menu"] = Rect2(center-Vector2(30,30),Vector2(60,60))
	var lit := hover=="menu"
	draw_circle(center,24,Color("07161ce6"),true,-1,true)
	draw_set_transform(center,0.28 if lit and not calm else 0.0)
	var edge := IVORY if lit else Color("dec38b")
	for i in 8:
		var v := Vector2.from_angle(TAU*i/8)
		draw_line(v*10,v*15,edge,5,true)
	draw_circle(Vector2.ZERO,9.5,edge,false,4.5,true)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	if screen=="trade" and not game.relics.is_empty() and overlay=="" and reel<0:
		for i in game.relics.size():
			var id := "relic%d"%i
			var top := center+Vector2(-15,33+i*35)
			var rect := Rect2(top-Vector2(2,2),Vector2(34,34))
			zones[id] = rect
			_wash(rect,GOLD if hover==id else INK)
			_item_tile(game.relics[i],top.x,top.y,30)
			if hover==id and not dragging:
				var item := game.relics[i]
				var tag := Rect2(top.x-321,159-_offset*0.22,305,72)
				_paper(tag,PAPER)
				_text(item.name,tag.position.x+15,tag.position.y+27,23,INK,face)
				_text(item.desc.replace("\n",""),tag.position.x+15,tag.position.y+56,19,INK,bold,276)

func _details() -> void:
	var q := game.preview(side,stake)
	var entries := [{"name":"行情  %s 点 × %d"%[_pm(q.path[q.exit]),stake],"value":q.path[q.exit]*stake}]
	entries.append_array(q.details)
	var height := 249.0+entries.size()*46
	var top := (810.0-height)/2.0
	var bottom := top+height
	var r := Rect2(399,top,642,height)
	_paper(r,PAPER)
	_line(420,top+7,420,bottom-7,Color("bd5d41b5"),1.4)
	_line(424,top+7,424,bottom-7,Color("bd5d4175"),1)
	_text("收盘明细",449,top+69,36,INK,face)
	_button("close","返回  Esc",848,top+30,145,52,"paper",18)
	_line(447,top+100,993,top+100,INK,1.5)
	for i in entries.size():
		var row := top+142+i*46
		if i>0: _line(449,row-30,992,row-30,Color("89684a58"))
		_text(entries[i].name,451,row,22,INK)
		_right(_money(entries[i].value),990,row,189,22,_amount_color(entries[i].value,true),mono)
	draw_dashed_line(Vector2(410,bottom-100),Vector2(1030,bottom-101),Color("89684a"),1.5,7)
	for x in [399,1041]: draw_circle(Vector2(x,bottom-100),9,INK)
	_text("净收益",449,bottom-40,27,INK,face)
	_right(_money(q.pnl),989,bottom-37,280,41,_amount_color(q.pnl,true),mono)

func _breakdown(q: Dictionary) -> String:
	var parts := PackedStringArray()
	if q.liquidated: parts.append("第 %d 根停手" % (q.exit+1))
	parts.append("行情 "+_money(q.path[q.exit]*q.stake))
	for d: Dictionary in q.details: parts.append(d.name+" "+_money(d.value))
	return "    ·    ".join(parts)

func _end() -> void:
	var won := screen=="won"
	var c := GOLD if won else down_color
	var k := 628+_offset*0.58
	var r := Rect2(782-_offset*0.38,94-_offset*0.22,k,k)
	Broker.paint(self,r,_now(),"win" if won else "lose",1 if calm else elapsed)
	_text("第 %02d 夜    /    %s    ·    %s" % [game.day,("破晓" if won else "退场"),game.setup_label()],80,103-_offset,24,c,bold)
	_text("天亮了。" if won else "钟声已落。",76,216-_offset*0.68,84,IVORY,face)
	var cause := "十二夜过去，你成了这座交易所的新主人。"
	if not won:
		cause = "资金用尽。" if game.capital<=0 else "离本夜的 $%d 目标还差 $%d。" % [game.target,game.target-game.capital]
	_text(cause,83,282-_offset*0.54,23,PAPER,ui,613)
	var y := 325.0-_offset*0.36
	_paper(Rect2(82,y,651,257),Color("0a2026f0"))
	_text("最终资金",111,y+52,22,PAPER,face)
	_text("$%d" % game.capital,235,y+55,34,c,mono)
	_right("本夜 "+_money(game.last.pnl),700,y+53,235,22,PAPER,bold)
	var points := [Market.INITIAL]+ledger
	var low: int = points.min()
	var high: int = maxi(low+10,points.max())
	var prev := Vector2.ZERO
	for i in points.size():
		var p := Vector2(117+i*577.0/maxi(1,ledger.size()),y+184-91.0*(int(points[i])-low)/(high-low))
		if i:
			var u := _step(0.15+0.06*(i-1),0.12)
			if u==0: break
			draw_line(prev,prev.lerp(p,u),up_color if p.y<=prev.y else down_color,3,true)
			if u<1: break
		_line(p.x,p.y+7,p.x,y+196,Color("edd18e26"))
		draw_circle(p,5 if i==game.day else 3.0,IVORY)
		prev=p
	_text(_breakdown(game.last),110,y+231,18,IVORY,ui,593)
	var by := 630.0+_offset*0.6
	_button("repeat","原局重试",83,by,211,66,"action",23)
	_button("new","随机新局",311,by,201,66,"",21)
	_button("title","返回首页",528,by,203,66,"",21)
	_table_menu()
