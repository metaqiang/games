extends SceneTree

const Setup = preload("res://run_setup.gd")
const Market = preload("res://market.gd")
const Desk = preload("res://desk.gd")

class Sample:
	extends Node2D
	var game := Market.new()
	var next_difficulty := 1
	var next_candles := 5
	var seed_text := ""
	var seed_version := Market.VERSION
	var seed_focus := false
	var overlay := "setup"
	var message := ""
	func _msg(s: String) -> void:
		message = s

var failed := 0
var checked := 0

func check(ok: bool, case: String) -> void:
	checked += 1
	if not ok:
		failed += 1
		printerr("Seed failure: ",case)

func key(d: Node2D, k: Key) -> bool:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = k
	return Setup.input(d,e)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var d := Sample.new()
	check(Setup.valid(d) and d.seed_text == "", "blank random")
	check(not key(d,KEY_1), "inactive field")
	check(key(d,KEY_TAB) and d.seed_focus, "focus")
	for k: Key in [KEY_C, KEY_B, KEY_5,KEY_MINUS,KEY_2,KEY_MINUS,KEY_8,KEY_MINUS,
			KEY_MINUS, KEY_1, KEY_2, KEY_BACKSPACE, KEY_KP_3]:
		check(key(d,k), "input %s"%k)
	check(not key(d,KEY_ENTER) and Setup.valid(d), "enter submits")
	check(d.seed_text == "-13" and d.next_difficulty == 2 and d.next_candles == 8,"typed code")
	for number: String in ["-9223372036854775808","9223372036854775807","0","-42","9007199254740993"]:
		for l in 3:
			for n in range(3,9):
				var code := "CB%d-%d-%d-%s" % [Market.VERSION,l,n,number]
				Setup.paste(d, " "+code.to_lower()+"\n")
				check(d.seed_text==number and d.next_difficulty==l and d.next_candles==n, "parse " + code)
				check(d.game.start(d.seed_text.to_int(),d.next_difficulty,d.next_candles), "start "+code)
				check(Setup.share(d)==code, "round trip "+code)
				var replay := Market.new()
				check(replay.restore(d.game.serialize()) and replay.run_seed==d.game.run_seed
					and replay.deltas==d.game.deltas and replay.hand==d.game.hand,"save "+code)
	for version in [5,6,7,8]:
		var legacy := "CB%d-1-5-42" % version
		Setup.paste(d,legacy)
		check(d.seed_version==version and d.game._start_version(42,1,5,version) and Setup.share(d)==legacy, "legacy code "+legacy)
	for bad in ["","-","4.2","- 2","12 34","ABC","CB4-1-5-42","CB10-1-5-42","CB05-1-5-42",
			"CB5-3-4-1","CB5-2-2-1","CB5-1-9-1","CB5-1-8-","CB5-2-7---12",
			"9223372036854775808","-9223372036854775809","123456789012345678901",
			"0x03","CB5-0-3--9223372036854775809"," 12\n3 ", "CB5-０-５-６"]:
		d.message = ""
		d.next_difficulty = 1
		d.next_candles = 5
		Setup.paste(d,bad)
		check(not Setup.valid(d) and d.message != "" and d.seed_focus,"reject "+bad)
		check(d.next_difficulty==1 and d.next_candles==5, "no partial update "+bad)
	Setup.act(d,"seed_clear")
	check(d.seed_text.is_empty() and Setup.valid(d),"clear")
	check(key(d,KEY_PLUS) and key(d,KEY_0) and key(d,KEY_4) and Setup.valid(d) and d.seed_text=="4","leading zeroes")
	Setup.paste(d,"CB5-1-5-42")
	check(Setup.valid(d) and d.seed_text=="42" and not d.seed_focus,"paste")
	d.game.start_classic(1)
	check(Setup.share(d)=="","legacy is not misrepresented")
	d.free()
	await _integrate()
	print("Run codes: %d checks, %d failures" % [checked,failed])
	quit(1 if failed else 0)

func _frame(d: Desk) -> void:
	d.queue_redraw()
	await process_frame
	await process_frame

func _click(d: Desk, id: String) -> void:
	check(d.zones.has(id), "button " + id)
	if not d.zones.has(id): return
	var center := d.to_global(d.zones[id].get_center())
	for down: bool in [true, false]:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.position = center
		button.pressed = down
		d._input(button)
	await _frame(d)

func _keys(d: Desk, list: Array) -> void:
	for code: Key in list:
		var event := InputEventKey.new()
		event.pressed = true
		event.keycode = code
		d._input(event)

func _integrate() -> void:
	# Exercise the real pointer, hotkey and profile paths with no clipboard writes.
	var path := "/tmp/cb-seed-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var d := Desk.new()
	d.profile_path = path
	d.score.playback_enabled = false
	root.add_child(d)
	d.set_process(false)
	d.elapsed = 1
	d.calm = true
	d.palette_chosen = true
	d._action("new")
	await _frame(d)
	check(d.overlay == "setup" and d.zones.has("seed_paste"), "seed controls on setup")
	await _click(d,"seed_field")
	check(d.seed_focus, "pointer focuses field")
	Setup.paste(d, "CB4-1-5-42")
	_keys(d, [KEY_ENTER])
	check(d.overlay == "setup" and not d._running() and d.seed_focus, "incompatible code blocks start")
	await _frame(d)
	await _click(d, "seed_clear")
	check(d.seed_text == "" and d.seed_focus, "clear keeps focus")
	_keys(d, [KEY_C,KEY_B,KEY_5,KEY_MINUS,KEY_2,KEY_MINUS,KEY_7,KEY_MINUS,KEY_MINUS,KEY_4,KEY_2,KEY_ENTER])
	check(d.screen == "trade" and d.overlay == "" and not d.daily, "start typed code with Enter")
	check(d.game.run_seed == -42 and d.game.difficulty == 2 and d.game.candles == 7, "run settings")
	var code := Setup.share(d)
	check(code == "CB5-2-7--42", "live share code")
	d._action("menu")
	await _frame(d)
	check(d.zones.has("seed_copy"), "copy available during run")
	d._action("title")
	d._action("new")
	check(d.seed_text.is_empty() and not d.seed_focus, "new run clears old seed")
	_keys(d, [KEY_TAB,KEY_0])
	await _frame(d)
	await _click(d,"begin_run")
	check(d.overlay == "confirm" and Setup.share(d) == code, "pending replacement preserves current run")
	d._action("confirm")
	check(d.game.run_seed == 0 and Setup.share(d) == "CB%d-2-7-0" % Market.VERSION, "zero is an explicit seed")
	d.free()
	for suffix in ["", ".bak", ".new"]:
		if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)
