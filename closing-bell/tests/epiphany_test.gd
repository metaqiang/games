extends SceneTree
## Verify the Six Silent Constellations, Title Moon environmental alignment,
## Braid-style rewind tracking, and quiet Codex UI without touching player saves.
const Desk = preload("res://desk.gd")
const Epiphany = preload("res://epiphany.gd")

var failures := 0
var checks := 0
var profile := "/tmp/closing-bell-epiphany-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL epiphany: ", msg)


func _frame(d: Desk) -> void:
	d.queue_redraw()
	await process_frame
	await process_frame


func _key(d: Desk, code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	d._input(e)


func _run() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1440, 810)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)

	var d := Desk.new()
	d.profile_path = profile
	d.score.playback_enabled = false
	view.add_child(d)
	d.set_process(false)
	await _frame(d)

	# 1. Fresh launch has zero stars, no seal clutter, and silent Moon hitbox in bounds.
	_check(d.stars.is_empty(), "fresh launch has zero stars")
	_check(not d.zones.has("stars"), "no constellation seal before first discovery")
	_check(d.zones.has("moon"), "silent moon zone present on title")
	_key(d, KEY_E)
	_check(d.overlay == "", "E does nothing before discovering a star")

	# 2. Witness-style Title Moon -> Bell alignment unlocks 'eclipse' WITHOUT writing profile before palette.
	d._action("moon")
	_check(d.moon_link == 0.0, "moon alignment starts thread")
	d._process(0.65)
	_check(d.moon_link >= 0.45, "thread reaches bell")
	d._action("ring")
	_check(d.title_ring == 0.0 and d.stars == ["eclipse"], "aligned bell strike awakens eclipse")
	_check(not FileAccess.file_exists(profile), "title secret does not write before palette choice")
	await _frame(d)
	_check(d.zones.has("stars"), "constellation seal appears quietly after discovery")

	# 3. Open & close unified Collection -> Stars tab via E and Esc.
	_key(d, KEY_E)
	_check(d.overlay == "archive" and d.archive.page == 2, "E opens collection on stars tab")
	await _frame(d)
	_check(d.zones.has("arc_close"), "collection stars tab has close button")
	_key(d, KEY_ESCAPE)
	_check(d.overlay == "", "Esc closes collection stars tab")

	# 4. Start a Standard run -> Stillness (0 cards + profit) & Inversion (short on positive tape).
	d.palette_chosen = true
	d.next_difficulty = Desk.Market.STANDARD
	d.next_candles = 5
	d.game.start_classic(1)
	d._start(false, true)
	d.game.deltas.assign([2, 3, -1, 2, 1])
	d.game.original = d.game.deltas.duplicate()
	d._action("settle")
	_check(d.stars.has("stillness"), "0-card profit awakens stillness")
	d._process(4.0)

	# 5. Origin (net sum == 0) + Inversion (short on positive opening) + Certainty (no check on signed contract).
	d._action("pick0")
	d.game.deltas.assign([4, 2, -2, -2, -2])
	d.game.original.assign([4, 2, 1, -2, -2])  # positive sum (+3)
	d.game.signed_contract = true
	d.game.contract = {"id": "balance", "name": "窄门", "rule": "合计为 −3 到 +3（含）", "reward": 22, "penalty": 6}
	d._action("short")
	d._action("settle")
	_check(d.stars.has("origin"), "exact zero close awakens origin")
	_check(d.stars.has("inversion"), "shorting positive original to profit awakens inversion")
	_check(d.stars.has("certainty"), "unchecked signed contract awakens certainty")
	d._process(4.0)

	# 6. Comeback (enter liquidation risk, recover with a card play, then settle in profit).
	d._action("pick0")
	d.game.deltas.assign([-3, 4, 2, 2, 1])
	d.game.original = d.game.deltas.duplicate()
	d.game.hand[0] = d.game._item(d.game.CARDS[0], "card")  # flip -> [+3, 4, 2, 2, 1] recovers from 2x stop!
	d._action("two")
	_check(d.night_saw_risk, "risky stake records stop-out danger")
	d._action("card0")
	d._action("bar0")
	d._action("settle")
	_check(d.stars.has("rewind"), "recovering from stop-out risk via card play awakens comeback")
	_check(d.stars.size() == Epiphany.ORDER.size(), "all 6 constellations awakened")
	_check(Epiphany.ending_heading(true, d.stars) == "黎明之外。", "6-star true dawn heading")

	# 7. Persistence across profile reload.
	d.free()
	var d2 := Desk.new()
	d2.profile_path = profile
	d2.score.playback_enabled = false
	view.add_child(d2)
	d2.set_process(false)
	_check(d2.stars.size() == 6, "all 6 stars persist on reload")
	d2.free()
	view.free()
	if FileAccess.file_exists(profile):
		DirAccess.remove_absolute(profile)
		if FileAccess.file_exists(profile + ".bak"): DirAccess.remove_absolute(profile + ".bak")

	print("EPIPHANY ", checks, " checks, ", failures, " failures")
	quit(int(failures > 0))
