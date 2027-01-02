extends SceneTree
## Drives the actual CanvasItem at multiple sizes. Positions come from the
## drawn controls and are submitted in viewport space, including the margins.
const Desk = preload("res://desk.gd")
var desk: Desk
var view: SubViewport
var clicks := 0
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, name: String) -> void:
	if not ok:
		printerr("FAIL day ",desk.game.day," / ", name)
		errors += 1

func _draw_frame() -> void:
	desk.queue_redraw()
	await process_frame
	await process_frame
	if desk.overlay!="" or desk.reel>=0 or not desk.coaching():
		_check(desk.cue_target=="","no cue outside active lesson")
	elif desk.cue_target!="":
		_check(desk.zones.has(desk.cue_target),"cue has a live target: "+desk.cue_target)
	for id: String in desk.zones:
		var r: Rect2 = desk.zones[id]
		r.position += desk.position
		_check(Rect2(Vector2.ZERO,Vector2(view.size)).encloses(r),id+" outside")

func _target(id: String) -> Vector2:
	if not desk.zones.has(id):
		_check(false,"missing "+id)
		return Vector2(-1,-1)
	var r: Rect2 = desk.zones[id]
	return r.get_center()+desk.position

func _motion(where: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = where
	desk._input(e)

func _mouse(where: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = where
	e.pressed = down
	desk._input(e)

func _click_at(v: Vector2) -> void:
	_motion(v)
	_mouse(v,true)
	_mouse(v,false)
	clicks += 1
	await _draw_frame()

func _click(id: String) -> void:
	await _click_at(_target(id))

func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	desk._input(e)
	e.pressed = false
	desk._input(e)
	await _draw_frame()

func _music_transition() -> void:
	var title := desk.score.title_voice
	var table := desk.score.voice
	desk._process(0.25)
	_check(title.playing and table.playing and title.volume_linear>0 and table.volume_linear>0,"crossfade into play")
	desk._process(0.5)
	_check(not title.has_stream_playback() and table.playing,"desk music alone")
	desk._action("title")
	desk._process(0.6)
	_check(title.playing and not table.has_stream_playback(),"return to title theme")
	desk._action("music")
	_check(title.stream_paused and not desk.muted,"pause title independently")
	desk._action("music")
	_check(title.playing and not table.playing,"resume title alone")
	desk._action("mute")
	desk._action("resume")
	desk._process(0.6)
	_check(not title.playing and not table.playing,"stay silent while resuming run")
	desk._action("mute")
	_check(table.playing and not title.has_stream_playback(),"unmute only visible scene")

func _opening_cues() -> void:
	_check(desk.cue_target=="card0","idle cue on flip")
	_motion(_target("card0"))
	await _draw_frame()
	_check(desk.hover=="card0" and desk.cue_target=="card0","hover keeps flip cue")
	await _click("menu")
	_check(not desk.zones.has("card1") and desk.cue_target=="","menu traps pointer and hides cue")
	await _click("music")
	_check(not desk.music_on and desk.score.voice.stream_paused,"music can pause independently")
	_check(not desk.muted and not JSON.parse_string(FileAccess.get_file_as_string(desk.profile_path)).music,"music setting persisted")
	await _click("music")
	_check(desk.music_on and desk.score.voice.playing and not desk.score.voice.stream_paused,"resume music")
	var up_before := desk.green_up
	var order := desk.game.serialize()
	await _click("palette_toggle")
	_check(desk.overlay=="menu" and desk.green_up!=up_before,"menu changes palette")
	_check(desk.game.serialize()==order,"colour switch preserves live game")
	await _click("close")
	_check(desk.cue_target=="card0","cue returns after menu")
	await _click("card0")
	_check(desk.cue_target=="bar0","selection points to first candle")
	# The first preview's long hint used to catch the neighbouring column.
	_motion(_target("bar0"))
	await _draw_frame()
	_check(desk.aim==0,"preview first candle")
	_motion(desk.position+Vector2(282,122))
	await _draw_frame()
	_check(desk.aim==1 and desk.cue_target=="bar1","hint leaves next candle accessible")
	_motion(_target("bar3"))
	await _draw_frame()
	_check(desk.aim==3 and desk.cue_target=="bar3","cue follows hover preview")
	await _key(KEY_G)
	_check(not desk.teaching and desk.cue_target=="","G hides preview cue")
	await _key(KEY_G)
	_check(desk.teaching and desk.cue_target=="bar3","G restores preview cue")
	_check(desk.game.used.is_empty() and desk.game.deltas==desk.game.original,"hover is reversible")
	await _click("card0")
	_check(desk.selected<0 and desk.cue_target=="card0","deselect returns to flip")
	await _drag("card0","")
	_check(desk.game.used.is_empty() and desk.cue_target=="card0","outside cancels")
	await _drag("card0","bar0",true)
	_check(desk.game.used==[0] and desk.game.deltas[0]==4 and desk.cue_target=="","release plays once after hotkeys")
	desk._process(5.1)
	await _draw_frame()
	_check(desk.cue_target=="card1","idle hint on double")
	await _click("undo")
	_check(desk.game.deltas[0]==-4 and desk.cue_target=="card0","undo restores opening cue")

	# A quick alternative first play should still leave Undo exposed.
	var hand := _target("card1")
	var last := _target("bar4")
	_mouse(hand,true)
	_mouse(last,false)
	await _draw_frame()
	_check(desk.game.deltas[4]==8 and desk.cue_target=="","same-frame drag")
	desk._process(5.1)
	await _draw_frame()
	# Doubling +4 makes +7. A flip on the first candle reaches +15.
	# Echoing +8 into the first candle would instead overshoot to +19.
	_check(desk.cue_target=="card0","alternative exact-close hint")
	_check(not desk.cue_area.intersects(desk.zones.undo),"alternative cue clears undo")
	await _click("undo")
	for id in ["card0","bar0"]:
		var hint := desk.cue_area.get_center()+desk.position
		_mouse(hint,true)
		_mouse(hint,false)
		await _draw_frame()
	_check(desk.game.deltas[0]==4,"clicking the printed cue plays the suggestion")
	await _click("undo")

func _drag(id: String, dest: String, keys_during_drag := false) -> void:
	var before := desk.game.serialize()
	var deltas := desk.game.deltas.duplicate()
	var target := _target(dest) if dest!="" else desk.position+Vector2(60,14)
	var origin := _target(id)
	_motion(origin)
	_mouse(origin,true)
	await _draw_frame()
	_motion(target)
	await _draw_frame()
	_check(desk.dragging and desk.selected==id.to_int(),"picked up card")
	_check(desk.game.serialize()==before and desk.game.deltas==deltas,"drag has not committed")
	if dest!="":
		_check(desk.aim==dest.to_int(),"correct preview")
		if desk.coaching(): _check(desk.cue_target==dest,"drag cue follows preview")
	if keys_during_drag:
		await _key(KEY_SHIFT)
		_check(desk.dragging,"modifier keeps drag")
		await _key(KEY_M)
		_check(desk.dragging and desk.muted,"mute keeps drag across redraw")
		await _key(KEY_M)
		_check(desk.dragging and not desk.muted and desk.aim==dest.to_int(),"unmute preserves target")
	_mouse(target,false)
	await _draw_frame()
	_check(not desk.dragging and desk.selected<0,"released card")

func _open(profile: String) -> void:
	desk = Desk.new()
	desk.score.playback_enabled = true
	desk.profile_path = profile
	view.add_child(desk)
	desk.set_process(false)
	desk.elapsed = 1
	await _draw_frame()

func _skip_count(by_mouse: bool) -> void:
	var point := _target("settle")
	var entries := desk.ledger.size()
	var quote := desk.game.preview(desk.side,desk.stake)
	await _click_at(point)
	var committed := desk.game.serialize()
	_check(desk.counting() and desk.tally_amount()==0 and desk.zones.is_empty(),"count starts locked")
	_check(desk.game.capital==quote.capital and desk.ledger.size()==entries+1,"commit on first tap")
	# The second press of a double click must not skip or repeat the transaction.
	desk._process(0.15)
	await _click_at(point)
	_check(desk.counting() and desk.tick==0 and desk.tally_amount()==quote.path[0]*desk.stake,"first candle survives double click")
	desk._process(0.13)
	await _key(KEY_1)
	_check(desk.counting() and desk.zones.is_empty(),"no early reward selection")
	if by_mouse: await _click_at(point)
	else: await _key(KEY_SPACE)
	_check(desk.screen=="reward" and desk.reel<0 and desk.zones.has("pick0"),"skip opens draft")
	_check(desk.game.serialize()==committed and desk.ledger.size()==entries+1 and desk.game.capital==quote.capital,"skip preserves single settlement")

func _cancel_button(id: String, other: String) -> void:
	var before := desk.game.serialize()
	var at := _target(id)
	var outside := _target(other)
	_motion(at)
	_mouse(at, true)
	await _draw_frame()
	_check(desk.holding_key and desk.press_key == id, id+" pressed")
	_check(desk.game.serialize() == before and desk.reel < 0, id+" waits for release")
	_motion(outside)
	_mouse(outside, false)
	await _draw_frame()
	_check(not desk.holding_key and desk.game.serialize() == before and desk.reel < 0, id+" release outside cancels")
	_mouse(at, true)
	desk._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_mouse(at, false)
	await _draw_frame()
	_check(not desk.holding_key and desk.game.serialize() == before and desk.reel < 0, id+" focus loss cancels")

func _reward_controls() -> void:
	# Replay the same seed, this time taking a card after two single-stake wins.
	await _click("repeat")
	_check(desk.zones.has("choices") and not desk.zones.has("two"),"opening order collapsed")
	await _click("choices")
	await _click("short")
	await _click("two")
	_check(desk.side==-1 and desk.stake==2,"short double order")
	await _key(KEY_V)
	_check(desk.overlay=="" and not desk.zones.has("check_order") and not desk.zones.has("details"),"no early breakdown")
	await _click("pile")
	_check(desk.overlay=="deck" and not desk.zones.has("settle"),"pile opens deck directly")
	await _click("close")
	_check(desk.overlay=="" and desk.side==-1 and desk.stake==2,"pile returns to unchanged order")
	await _click("long")
	await _click("one")
	_check(desk.side==1 and desk.stake==1,"long single order")
	_check(not desk.zones.has("details"),"a different wager stays sealed")
	await _cancel_button("settle", "two")
	_check(desk.stake == 1, "release cannot press a different key")
	await _skip_count(true)
	await _click("details")
	_check(desk.overlay=="details" and not desk.zones.has("pick0"),"settled order opens a modal breakdown")
	await _click("close")
	await _key(KEY_R)
	_check(desk.game.win_chain==1 and not desk.game.rerolled and not desk.zones.has("reroll"),"one win cannot reroll")
	await _click("pick0")
	_check(desk.game.day==2 and desk.game.capital==117,"first draft pays card cash")
	_check(not desk.zones.has("details") and not desk.zones.has("check_order"),"next night starts without a quote")
	await _skip_count(false)
	_check(desk.game.win_chain==2 and desk.zones.has("reroll"),"two wins enable reroll")
	if not desk.zones.has("reroll"): return
	await _cancel_button("reroll", "pick1")
	var target := _target("reroll")
	for i in 3:
		_check(not desk.zones["pick%d"%i].intersects(desk.zones.reroll),"moving rewards clear of reroll")
	var before := desk.game.rewards.duplicate(true)
	if view.size.y==810: await _key(KEY_R)
	else: await _click_at(target)
	_check(desk.game.win_chain == 2 and desk.zones.has("spend") and not desk.zones.has("pick0"), "spend waits for confirmation")
	if view.size.y==810: await _key(KEY_R)
	else: await _click("spend")
	var offer := desk.game.rewards.duplicate(true)
	_check(offer.size()==3 and offer!=before and desk.game.rerolled and desk.game.win_chain==0,"spend two points on new offer")
	_check(not desk.zones.has("reroll") and desk.game.capital==124 and not desk.save_error,"no cash cost or second button")
	await _click_at(target)
	await _key(KEY_R)
	_check(desk.game.rewards==offer and desk.game.serialize().moves==[20,30,20,16],"no duplicate spend or accidental pick")
	var profile := desk.profile_path
	desk.free()
	await _open(profile)
	await _click("resume")
	_check(desk.screen=="reward" and desk.game.rewards==offer and desk.game.rerolled,"restore exact draft from disk")
	_check(desk.ledger==[103,124] and desk.game.win_chain==0 and not desk.zones.has("reroll"),"ledger and spent points persist")
	await _click("pick0")
	_check(desk.game.day==3 and desk.game.hand[0]==offer[0] and desk.game.capital==138,"restored reward enters next hand once")

func _quiet_table() -> void:
	var path := desk.profile_path + ".studies"
	await _click("menu")
	await _click("study")
	_check(desk.overlay=="study" and desk.studies.page==0, "quiet table")
	_check(not desk.zones.has("gong"), "no hidden shortcut over study target")
	await _click("ring")
	_check(desk.studies.solved and desk.studies.progress==1, "no move is a move")
	await _click("advance")
	await _click("play0")
	await _click("short")
	_check(desk.studies.selected == 0 and desk.studies.side == -1, "changing side preserves the selected card")
	await _click("ring")
	_check(desk.studies.selected == -1 and not desk.studies.tried, "cancel a selected card before testing")
	await _click("long")
	var lane := desk.Stage.lane(2, desk.studies.market.candles).get_center() + desk.position
	# No intervening draw between the press and release.
	_mouse(_target("play0"), true)
	_motion(lane)
	_mouse(lane, false)
	await _draw_frame()
	_check(desk.studies.market.deltas==[3,-2,-4], "fast drag onto the last candle")
	await _click("short")
	await _click("ring")
	_check(desk.studies.solved and desk.studies.progress==3, "same board, new goal")
	await _click("undo")
	_check(not desk.studies.solved and desk.studies.market.deltas==[3,-2,4], "undo in study")
	await _click("back")
	_check(desk.overlay=="" and not desk._running() and not FileAccess.file_exists(desk.profile_path), "study kept profile untouched")
	await _click("menu")
	await _click("study")
	_check(desk.studies.page==2 and desk.studies.progress==3, "resume on next unsolved study")
	await _key(KEY_ESCAPE)
	DirAccess.remove_absolute(path)

func _run() -> void:
	view = SubViewport.new()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var sizes := [Vector2i(1440,900),Vector2i(1890,810),Vector2i(1440,1080),Vector2i(1440,810)]
	for size: Vector2i in sizes:
		view.size = size
		await _open("user://pointer-%d-%d.json"%[OS.get_process_id(),Time.get_ticks_usec()])
		_check(desk.position==(Vector2(size)-Vector2(1440,810))/2,"center")
		await _quiet_table()
		await _click("ring")
		_check(desk.title_ring==0 and desk.screen=="title","title bell")
		desk._process(1.1)
		await _draw_frame()
		_check(desk.overlay=="palette" and desk.pending_entry=="new", "ring enters game after strike")
		await _click("close")
		_check(desk.score.title_voice.playing and not desk.score.voice.playing,"title theme alone at launch")
		_check(desk.score.title_voice.stream.loop and is_equal_approx(desk.score.title_voice.stream.get_length(),48.0),"looping title track")
		_check(not desk.zones.has("daily") and not desk.zones.has("study"),"side activities off title")
		await _click("menu")
		await _click("daily")
		_check(desk.overlay=="palette" and desk.pending_entry=="daily","daily accessible from terminal")
		await _click("close")
		_check(desk.screen=="title" and desk.pending_entry=="" and not desk._running(),"cancel daily before palette choice")
		await _click("new")
		_check(desk.overlay=="palette" and not desk._running(),"no game before colour choice")
		_check(not desk.zones.has("new") and not desk.zones.has("card0"),"colour choice traps pointer")
		await _click("close")
		_check(not desk.palette_chosen and not FileAccess.file_exists(desk.profile_path),"cancel without write")
		await _click("new")
		var green := size.y==810
		await _click("green_up" if green else "red_up")
		_check(desk.overlay=="setup" and not desk._running() and not desk.zones.has("new"),"setup traps pointer")
		var n := 8 if size.y==810 else 3
		await _click("candles%d"%n)
		await _click("difficulty0")
		await _click("begin_run")
		_check(desk.screen=="trade" and desk.overlay=="" and desk.palette_chosen and desk.green_up==green,"first palette")
		_check(desk.game.difficulty==0 and desk.game.candles==n and not desk.zones.has("bar%d"%n),"custom trade")
		var last := "bar%d"%(n-1)
		var edit := desk.game.inspect_card(2,n-1)
		var next_drawn: Dictionary = desk.game.draw_pile[0]
		await _drag("card2",last)
		_check(desk.game.deltas==edit and desk.game.plays()==1 and desk.game.hand[2]==next_drawn,"drop on last column draws replacement")
		await _key(KEY_Z)
		_check(desk.selected<0 and desk.game.plays()==1,"v9 commits play without undo")
		_music_transition()
		desk.game.start_classic(1)
		desk._process(1)
		await _draw_frame()
		await _opening_cues()
		for day in 12:
			if day==1:
				await _click("relic0")
				_check(desk.overlay=="deck","inspect collected relic")
				await _click("close")
				_check(desk.overlay=="","return directly from relic")
				await _click("contract")
				_check(desk.game.signed_contract,"sign by mouse")
				await _click("contract")
			if day==5:
				_check(not desk.zones.has("deck") and desk.zones.has("help"),"practice available after introduction")
				var before_help := desk.game.serialize()
				await _click("help")
				await _click("guide_try")
				await _click("close")
				_check(desk.overlay == "" and before_help == desk.game.serialize(),"practice returns to the identical live board")
				await _click("menu")
				await _click("deck")
				_check(desk.overlay=="deck","collection from settings")
				await _click("close")
				_check(desk.overlay=="menu","collection back to settings")
				await _click("controls")
				_check(desk.overlay=="help" and desk.guidebook.keys,"control reference")
				await _click("close")
				await _click("help")
				_check(desk.overlay=="help" and not desk.guidebook.keys,"practice from menu")
				await _click("close")
				await _click("close")
			# Recorded winning route for seed 1. Alternate dragging and clicking.
			var moves := [[9,14,21,32],[2,6,23,31],[7,1,20,31],[8,13,21,31],
				[11,1,23,30],[5,13,22,31],[0,6,21,32],[5,13,21,31],
				[0,6,21,32],[6,12,21,30],[0,12,22,30],[2,7,21,0]][day] as Array
			await _drag("card%d" % floori(moves[0]/5.0),"bar%d" % (moves[0]%5))
			await _click("card%d" % floori(moves[1]/5.0))
			await _click("bar%d" % (moves[1]%5))
			_check(desk.game.used.size()==2,"both plays")
			await _click("long" if moves[2]<22 else "short")
			await _click("one" if moves[2]%2==0 else "two")
			_check(not desk.zones.has("details"),"no settlement details while trading")
			_check(not desk.zones.has("gong"), "no duplicate strike control")
			_check(desk._zone_at(Vector2(1194,151)) == "", "balance cannot settle a trade")
			await _click("settle")
			_check(desk.zones.is_empty(),"settlement input lock")
			for t in 20:
				desk._process(0.18)
				await _draw_frame()
			if desk.screen!="reward": break
			await _click("pick%d"%(moves[3]%10))
			_check(desk.best>=desk.game.capital,"new-card cash counts")
			desk._process(0.7)
			await _draw_frame()
		_check(desk.screen=="won" and desk.game.capital==691,"night 12 win")
		await _click("details")
		_check(desk.overlay=="details","last order available on the victory screen")
		await _click("close")
		await _reward_controls()
		DirAccess.remove_absolute(desk.profile_path)
		if FileAccess.file_exists(desk.profile_path + ".bak"): DirAccess.remove_absolute(desk.profile_path + ".bak")
		desk.score.silence()
		desk.free()
		print(size, " completed")
	view.free()
	# Drain the dummy driver thread as the production exit path does.
	var deadline := Time.get_ticks_msec() + 220
	while Time.get_ticks_msec() < deadline:
		OS.delay_msec(5)
		await process_frame
	print("POINTER ",clicks," clicks, ",errors," failures")
	quit(int(errors>0))
