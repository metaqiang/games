extends SceneTree
## godot --headless --path game --script "$PWD/tests/test_profile_recovery.gd"
## Reopen the real desk at each file boundary without ever touching night.json.
const Desk = preload("res://desk.gd")
const OFFER := {"version":4, "seed":"0", "difficulty":1, "candles":5, "moves":[52,41,21,32,15,52,22]}
var path := "user://profile-recovery-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var d: Desk
var checks := 0
var failed := 0


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL ", message)
		failed += 1


func _open() -> void:
	if is_instance_valid(d): d.free()
	d = Desk.new()
	d.profile_path = path
	d.score.playback_enabled = false
	root.add_child(d)
	d.set_process(false)
	if d._running(): d._action("resume")


func _write(name: String, content: String) -> void:
	var f := FileAccess.open(name, FileAccess.WRITE)
	_check(f != null and f.store_string(content), "write test fixture")
	if f: f.close()


func _cleanup() -> void:
	for suffix: String in ["", ".new", ".bak"]:
		if FileAccess.file_exists(path + suffix):
			_check(DirAccess.remove_absolute(path + suffix) == OK, "remove temporary profile " + suffix)


func _boundaries() -> bool:
	# A crash after flushing the first save, or during a platform's replace.
	var record := JSON.stringify({"run":OFFER, "green_up":true, "wins":7})
	_write(path + ".new", record)
	_open()
	_check(d.screen == "reward" and d.green_up and d.victories == 7, "resume complete staged save")
	_check(FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".new"),
		"promote recovered data before another write")
	_write(path, record)
	_write(path + ".new", "{")
	_open()
	_check(d.screen == "reward" and not d.save_error, "incomplete write leaves committed file untouched")
	var offers := d.game.rewards.duplicate(true)
	d._action("pick0")
	var paid := d.game.serialize()
	var balance := d.game.capital
	_check(d.game.day == 3 and d.game.hand[0] == offers[0], "claim the new card")
	_write(path + ".new", record)
	_open()
	_check(d.game.serialize() == paid and d.game.capital == balance, "stale pending file cannot undo a claim")
	# Corruption can be a cut-off write, or valid JSON with an impossible replay.
	# The last confirmed backup also beats any uncommitted, older draft.
	var invalid := OFFER.duplicate(true)
	invalid.moves.append_array([30, 30])
	for bad: String in ["{", JSON.stringify({"run":invalid, "wins":42})]:
		_write(path, bad)
		_open()
		_check(not d.save_error and d.game.serialize() == paid and d.victories == 7,
			"reject entire damaged record, including its unrelated counters")
		d._action("pick0")
		_check(d.game.capital == balance and d.game.serialize() == paid, "never pay the card twice")
		_open()
		_check(d.game.serialize() == paid, "repair survives another restart")
	# Removing the main file, or saving preferences without a run, is a reset.
	DirAccess.remove_absolute(path)
	_open()
	_check(not d._running() and d.victories == 0 and not d.save_error, "backup alone cannot revive a deleted profile")
	_write(path, JSON.stringify({"mute":true}))
	_open()
	_check(not d._running() and d.muted and not d.save_error, "settings-only profile takes priority")
	_cleanup()
	_write(path, JSON.stringify({"run":invalid, "wins":42}))
	var damaged := FileAccess.get_file_as_string(path)
	_open()
	d._action("mute")
	_check(d.save_error and FileAccess.get_file_as_string(path) == damaged,
		"changing settings cannot erase the only copy of an unreadable profile")
	_cleanup()
	return true


func _rewards() -> bool:
	_write(path, JSON.stringify({"run":OFFER, "green_up":false}))
	_open()
	d._action("bounty")
	_open()
	_check(d.pending_spend == "" and d.game.can_bounty(), "unconfirmed spend is transient")
	d._action("bounty")
	d._action("spend")
	_open()
	_check(d.game.bounty_active and d.game.win_chain == 0, "resume paid bounty before picking")
	d._action("reroll")
	d._action("bounty")
	d._action("pick2")
	_open()
	_check(d.game.day == 3 and d.game.bounty_active and d.game.relics.size() == 2, "resume after claiming relic")
	for action: String in ["contract", "card0", "bar3", "short", "settle", "settle"]:
		d._action(action)
	var balance := d.game.capital
	var run := d.game.serialize()
	_check(d.reel >= 0 and d.game.last.bounty_bonus == Desk.Market.BOUNTY_PRIZE, "payment precedes the animation")
	_open()
	_check(d.screen == "reward" and d.game.serialize() == run and d.game.capital == balance
		and not d.game.bounty_active and d.ledger == [balance], "one payout even when interrupted during the count")
	# A directory at the staging path reliably fails a write without changing permissions.
	_check(DirAccess.make_dir_absolute(path + ".new") == OK, "simulate an inaccessible staging file")
	d._action("pick0")
	_check(d.save_error, "report the failed save")
	_check(DirAccess.remove_absolute(path + ".new") == OK, "restore staging path")
	_open()
	_check(d.game.serialize() == run and d.game.capital == balance, "failed write preserves the last committed reward")
	d._action("pick0")
	_open()
	_check(not d.save_error and d.game.day == 4 and d.game.capital == balance + Desk.Market.CARD_CASH,
		"successful retry pays for exactly one card")
	_cleanup()
	return true


func _piles() -> void:
	_open()
	d.palette_chosen=true
	d.seed_text="2026"
	d._start(false)
	d._action("four")
	_open()
	_check(d.game.has_piles() and d.stake==4, "restore the selected leverage")
	d._action("one")
	d._action("settle")
	d._process(4.0)
	d._action("route2")
	_open()
	_check(d.game.upgrading(),"resume at print shop")
	d._action("pick1")
	var state:=d.game.serialize()
	var hand:=d.game.hand.duplicate(true)
	var slot:=d.game.fresh_slot
	_open()
	_check(d.game.serialize()==state and d.game.hand==hand and d.game.hand[slot].get("upgraded",false), "restore random hand and stamp")
	_cleanup()

func _run() -> void:
	_check(_boundaries(), "completed crash-boundary checks")
	_cleanup()
	_check(_rewards(), "completed reward checks")
	_piles()
	if is_instance_valid(d): d.free()
	_cleanup()
	print("Profile recovery: ", checks, " checks, ", failed, " failures")
	quit(int(failed > 0))


func _initialize() -> void:
	_run.call_deferred()
