extends SceneTree
## Exercise the real desk input handler and on-disk profile, never the player's save.
## godot --headless --path closing-bell/game --script "$PWD/closing-bell/tests/desk_test.gd"

const Desk = preload("res://desk.gd")
# Version 1 save from an eleven-night run, immediately before the last opening.
const LAST_OPEN := {
	"version": 1, "seed": "1",
	"moves": [
		9, 14, 21, 32, 2, 6, 23, 31, 7, 1, 20, 31, 8, 13, 21, 31,
		11, 1, 23, 30, 5, 13, 22, 31, 0, 6, 21, 32, 5, 13, 21, 31,
		0, 6, 21, 32, 6, 12, 21, 30, 0, 12, 22, 30
	]
}

var desk: Desk
var profile := "/tmp/closing-bell-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func _open() -> void:
	if is_instance_valid(desk):
		desk.free()
	desk = Desk.new()
	desk.profile_path = profile
	root.add_child(desk)
	desk.set_process(false)
	_check(desk.screen == "title" and not desk.save_error, "launch to title")


func _keys(keys: Array) -> void:
	for key: int in keys:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = true
		desk._input(event)


func _first_daily() -> void:
	_open()
	desk._action("daily")
	_check(desk.overlay == "palette" and not desk._running(), "daily waits for colours")
	_keys([KEY_1])
	_check(desk.screen == "trade" and desk.daily and desk.palette_chosen, "first daily opens after choice")
	_check(not desk.green_up and desk.up_color == Desk.HOT and desk.down_color == Desk.COOL, "red up")
	_open()
	_keys([KEY_ENTER])
	_check(desk.screen == "trade" and desk.daily and desk.palette_chosen and not desk.green_up, "red up persists")
	desk.free()
	_check(DirAccess.remove_absolute(profile) == OK, "daily profile cleanup")
	if FileAccess.file_exists(profile + ".bak"): DirAccess.remove_absolute(profile + ".bak")


func _trade_and_undo() -> void:
	_open()
	_check(not desk._running(), "new profile has no run")
	_keys([KEY_M, KEY_ENTER])
	_check(desk.overlay == "palette" and not desk._running(), "mute alone does not choose colours")
	_keys([KEY_2])
	_check(desk.overlay=="setup" and not desk._running(), "settings wait for confirmation")
	_keys([KEY_DOWN, KEY_RIGHT, KEY_RIGHT, KEY_RIGHT, KEY_RIGHT, KEY_ENTER])
	_check(desk.game.difficulty==2 and desk.game.candles==8, "keyboard setup and upper limit")
	_check(desk.green_up and desk.up_color == Desk.COOL and desk.down_color == Desk.HOT, "green up")
	_check(desk.selected == -1, "choice did not select a card")
	_check(desk.screen == "trade" and desk.game.day == 1, "start first night")
	_keys([KEY_H, KEY_1, KEY_S])
	_check(desk.overlay == "help" and desk.selected == -1 and desk.stake == 1, "help captures input")
	_keys([KEY_ESCAPE, KEY_TAB])
	_check(desk.overlay == "deck", "inspect deck")
	_keys([KEY_ENTER, KEY_1, KEY_LEFT])
	_check(desk.aim == 7 and desk.game.used.is_empty(), "preview last candle")
	var edited := desk.game.inspect_card(0,0)
	var next_drawn: Dictionary = desk.game.draw_pile[0]
	_keys([KEY_RIGHT, KEY_ENTER])
	_check(desk.game.plays() == 1 and desk.game.hand[0] == next_drawn and desk.game.deltas == edited, "wrap right, play, and draw replacement")
	_keys([KEY_2, KEY_ESCAPE])
	_check(desk.selected == -1 and desk.overlay.is_empty(), "escape cancels selection first")
	_keys([KEY_2, KEY_RIGHT, KEY_SPACE, KEY_3])
	_check(desk.selected == -1 and desk.game.plays() == 2 and desk.game.used == [1], "no third play")
	_keys([KEY_D, KEY_S, KEY_ESCAPE])
	_check(desk.overlay == "menu" and not desk.save_error, "open menu")
	var saved := desk.game.serialize()
	desk._action("title")
	desk._action("new")
	_check(desk.next_difficulty==2 and desk.next_candles==8, "remember previous setup")
	_keys([KEY_UP,KEY_LEFT,KEY_ENTER])
	_check(desk.overlay=="confirm" and desk.game.serialize()==saved, "confirm before replacing a run")
	_keys([KEY_ESCAPE])
	_check(desk.overlay=="" and desk.game.serialize()==saved,"cancel preserves live run")
	desk._action("daily")
	_keys([KEY_ENTER])
	_check(desk.overlay == "confirm", "Enter cannot discard an existing run")
	_keys([KEY_ESCAPE])
	_open()
	_keys([KEY_ENTER])
	_check(desk.screen == "trade" and desk.green_up and desk.palette_chosen, "green up persists")
	_check(desk.muted and desk.side == -1 and desk.stake == 2, "remember settings and ticket")
	_check(desk.game.serialize() == saved, "restore exact hand and actions")
	_keys([KEY_ESCAPE])
	desk._action("palette_toggle")
	_check(desk.overlay == "menu" and not desk.green_up and desk.up_color == Desk.HOT, "change colours in settings")
	_open()
	_keys([KEY_ENTER])
	_check(desk.screen == "trade" and desk.palette_chosen and not desk.green_up, "changed colours persist")
	_check(desk.game.serialize() == saved and desk.side == -1 and desk.stake == 2, "colour setting preserves order")
	_keys([KEY_Z])
	_check(desk.game.plays() == 2 and desk.game.serialize() == saved, "Z does not undo committed v9 plays")


func _settle_and_resume() -> void:
	_keys([KEY_A, KEY_W])
	var expected: int = desk.game.preview(1, 1).capital
	_keys([KEY_ENTER, KEY_ENTER, KEY_1, KEY_ESCAPE])
	_check(desk.reel >= 0 and desk.game.phase == "reward", "lock keys during replay")
	_check(desk.ledger == [expected] and desk.best == expected, "settle exactly once")
	var offers := desk.game.rewards.duplicate(true)
	# Interrupt the animation. The save must already contain the reward phase.
	_open()
	_keys([KEY_SPACE])
	_check(desk.screen == "reward" and desk.game.rewards == offers, "resume same offers")
	_check(desk.ledger == [expected], "no double credit after restart")
	_check(desk.game.needs_route(), "reload before choosing route")
	_keys([KEY_2, KEY_ENTER])
	offers = desk.game.rewards.duplicate(true)
	_check(offers.size()==3 and desk.game.exchanging(), "exchange after explicit choice")
	_keys([KEY_3])
	_check(desk.screen == "trade" and desk.game.day == 2, "advance by one night")
	_check(desk.game.relics.is_empty() and desk.game.fresh_slot >= 0 and desk.game.hand[desk.game.fresh_slot] == offers[2] and desk.game.capital == expected, "exchange guarantees the third card without cash")
	_keys([KEY_ENTER])
	desk._process(4.0)
	_check(desk.screen == "reward" and desk.reel < 0, "finish normal animation")


func _contract_and_resume() -> void:
	# Seed 1 lets the same edit either fulfil the deal or breach it at 2x.
	desk.game.start_classic(1)
	desk._start(false, true)
	_keys([KEY_C])
	_check(desk.game.contract.is_empty() and not desk.game.signed_contract, "night one has no deal")
	_keys([KEY_2, KEY_LEFT, KEY_ENTER, KEY_3, KEY_LEFT, KEY_ENTER, KEY_S, KEY_ENTER])
	desk._process(4.0)
	_keys([KEY_1])
	_check(desk.game.day == 2 and desk.game.capital == 144, "opening profit plus card cash")
	_check(desk.game.contract.get("id") == "rise", "night two offers a rising deal")
	var unsigned := desk.game.serialize()
	_keys([KEY_H, KEY_C, KEY_ESCAPE])
	_check(desk.game.serialize() == unsigned, "help blocks the contract shortcut")
	_keys([KEY_3, KEY_RIGHT, KEY_C])
	_check(desk.game.signed_contract and desk.game.play_limit() == 1, "sign for one play")
	_check(desk.selected == 2 and desk.aim == -1 and desk.game.used.is_empty(), "signing keeps the card in hand without playing its pending preview")
	_open()
	_keys([KEY_ENTER])
	_check(desk.game.signed_contract and desk.game.used.is_empty(), "resume before first edit")
	_keys([KEY_C])
	_check(desk.game.serialize() == unsigned and desk.game.play_limit() == 2, "cancel before editing")
	_keys([KEY_1, KEY_RIGHT, KEY_ENTER, KEY_C])
	_check(not desk.game.signed_contract, "no signing after a regular play")
	_keys([KEY_Z, KEY_C, KEY_3, KEY_RIGHT, KEY_RIGHT, KEY_RIGHT, KEY_ENTER])
	var signed_play := desk.game.serialize()
	_check(desk.game.deltas == [-1, -5, 8, 4, 5], "double third candle")
	_keys([KEY_C, KEY_1, KEY_2])
	_check(desk.game.signed_contract and desk.selected == -1, "no cancellation or second card")
	_open()
	_keys([KEY_ENTER])
	_check(desk.game.serialize() == signed_play and desk.game.used == [2], "resume signed edit")
	_keys([KEY_Z])
	_check(desk.game.signed_contract and desk.game.used.is_empty(), "undo preserves signature")
	_keys([KEY_C])
	_check(desk.game.serialize() == unsigned, "undo unlocks cancellation")
	_keys([KEY_C, KEY_3, KEY_RIGHT, KEY_RIGHT, KEY_RIGHT, KEY_ENTER, KEY_S])
	var risky := desk.game.preview(desk.side, desk.stake)
	_check(risky.liquidated and risky.contract_bonus == -6 and risky.pnl == -36, "2x breaches deal on candle two")
	_keys([KEY_W, KEY_ENTER, KEY_C, KEY_ENTER])
	_check(desk.game.last.contract_met and desk.game.last.contract_bonus == 15, "1x earns the deal bonus")
	_check(desk.game.last.pnl == 26 and desk.ledger == [130, 170], "signed profit credited once")
	_open()
	_keys([KEY_ENTER])
	_check(desk.screen == "reward" and desk.game.capital == 170, "resume after signed settlement")
	_keys([KEY_2])
	_check(desk.game.day == 3 and not desk.game.signed_contract, "next deal starts unsigned")


func _lose_and_repeat() -> void:
	desk._action("title")
	desk._action("daily")
	desk._action("confirm")
	var daily_seed := desk.game.run_seed
	_check(desk.daily and desk.ledger.is_empty(), "replace with daily only after confirmation")
	_check(desk.game.difficulty==1 and desk.game.candles==5, "daily uses standard settings")
	var opening := desk.game.deltas.duplicate()
	var hand := desk.game.hand.duplicate()
	_keys([KEY_ESCAPE])
	desk._action("calm")
	_keys([KEY_ESCAPE])
	# Take the worse side with no cards. The first funding target will not be met.
	for night in 4:
		if desk.game.preview(1, 1).pnl > desk.game.preview(-1, 1).pnl:
			_keys([KEY_D])
		_keys([KEY_SPACE])
		if desk.screen == "lost":
			break
		if desk.game.needs_route(): _keys([KEY_2,KEY_ENTER])
		_keys([KEY_1])
	_check(desk.screen == "lost" and not desk._running(), "lose at the first checkpoint")
	_keys([KEY_ENTER])
	_check(desk.screen == "trade" and desk.game.day == 1, "restart from loss")
	_check(desk.game.run_seed == daily_seed and desk.daily and desk.ledger.is_empty(), "same daily seed")
	_check(not desk.game.legacy and desk.game.target == 175, "replay retains current rules")
	_check(desk.game.deltas==opening and desk.game.hand==hand, "daily retry retains opening")
	desk._action("title")
	desk._action("new")
	_check(desk.next_difficulty==2 and desk.next_candles==8, "daily does not overwrite preferences")
	_keys([KEY_ESCAPE])


func _win() -> void:
	_check(desk.game.restore(LAST_OPEN), "valid final night fixture")
	desk.daily = false
	desk._save()
	# A profile written before the palette existed must prompt on resume,
	# preserving the exact v1 run across cancellation and migration.
	var old := JSON.stringify({"run":LAST_OPEN, "calm":true, "best":desk.best})
	var file := FileAccess.open(profile, FileAccess.WRITE)
	file.store_string(old)
	file.close()
	_open()
	_keys([KEY_ENTER])
	_check(desk.overlay == "palette" and desk.game.day == 12, "old profile asks before resume")
	_keys([KEY_ESCAPE])
	_check(desk.screen == "title" and FileAccess.get_file_as_string(profile) == old, "cancel preserves legacy profile")
	_keys([KEY_ENTER, KEY_2])
	_check(desk.screen == "trade" and desk.green_up and desk.game.serialize() == LAST_OPEN, "migrate without replacing run")
	_open()
	_keys([KEY_ENTER])
	_check(desk.screen == "trade" and desk.green_up and desk.game.serialize() == LAST_OPEN, "migrated profile remembers choice")
	_check(desk.game.day == 12 and desk.calm, "resume final night with reduced motion")
	_keys([KEY_C])
	_check(desk.game.legacy and desk.game.goals == [200, 370, 600], "keep original funding goals")
	_check(desk.game.contract.is_empty() and not desk.game.signed_contract, "no deals in version one")
	_keys([KEY_1, KEY_RIGHT, KEY_RIGHT, KEY_RIGHT, KEY_ENTER])
	_keys([KEY_2, KEY_RIGHT, KEY_RIGHT, KEY_RIGHT, KEY_ENTER])
	_keys([KEY_A, KEY_S, KEY_SPACE])
	_check(desk.screen == "won" and desk.victories == 1, "win on the final night")
	var best := desk.best
	_open()
	_check(desk.victories == 1 and desk.best == best and not desk._running(), "persist win only once")
	_keys([KEY_ENTER,KEY_ENTER])
	_check(desk.game.day == 1 and desk.victories == 1, "new run after victory")
	_check(not desk.game.legacy and desk.game.target == 175, "fresh run uses current rules")


func _legacy_repeat() -> void:
	_check(desk.game.restore(LAST_OPEN), "reopen old game")
	_keys([KEY_SPACE])
	_check(desk.screen in ["won", "lost"], "legacy game reaches an ending")
	_keys([KEY_ENTER])
	_check(desk.game.run_seed == 1 and desk.game.target == 200 and desk.game.legacy, "legacy replay keeps seed and rules")
	_check(not desk.game.bells, "original run has no opening challenge")
	var v2 := {"version": 2, "seed": "1", "moves": [0, 9, 21]}
	_check(desk.game.restore(v2) and desk.game.capital == 122, "v2 settles without a retroactive bonus")
	desk._action("repeat")
	_check(desk.game.serialize().version == 2 and not desk.game.bells and not desk.game.legacy, "v2 replay retains contracts and payouts")
	desk._start(false)
	_check(desk.game.serialize().version == Desk.Market.VERSION and desk.game.bells, "new run after v2 enables bells")
	# V4 offered a relic on the first close. Preserve both sides of that
	# transition when an existing reward save is reopened by the v5 desk.
	var v4 := {"version":4,"seed":"0","difficulty":1,"candles":5,"moves":[52,41,21]}
	_check(desk.game.restore(v4), "reopen v4 first reward")
	desk._action("resume")
	var relic: Dictionary = desk.game.rewards[2]
	_keys([KEY_3])
	_check(relic.kind=="relic" and desk.game.relics==[relic], "claim v4 relic")
	_open()
	_keys([KEY_SPACE])
	_check(desk.game.relics==[relic] and desk.game.serialize().version==4, "saved v4 relic survives migration")


func _run() -> void:
	_first_daily()
	_trade_and_undo()
	_settle_and_resume()
	_contract_and_resume()
	_lose_and_repeat()
	_win()
	_legacy_repeat()
	desk.free()
	_check(DirAccess.remove_absolute(profile) == OK, "profile cleanup")
	if FileAccess.file_exists(profile + ".bak"): DirAccess.remove_absolute(profile + ".bak")
	_check(not FileAccess.file_exists(profile + ".new"), "no unfinished writes")
	if failures == 0:
		print("DESK_OK palette, keyboard, undo, save/resume, contracts, rewards, daily, legacy, loss and victory")
	quit(1 if failures else 0)
