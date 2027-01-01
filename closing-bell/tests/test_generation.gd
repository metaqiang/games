extends SceneTree
## Optional argument: -- 100 tests 100 distinct seeds per configuration.
const Market = preload("res://market.gd")
var failures := 0
var games := 0
var replaced := 0


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		if failures < 10: printerr("FAIL ", label)


func _exercise(level: int, width: int, count: int) -> bool:
	var game := Market.new()
	var copy := Market.new()
	var tapes := {}
	var hands := {}
	for i in count:
		var run_seed := Market.RESERVE_SEED if i == 0 else 2026 + i
		if not game.start(run_seed, level, width): return false
		if i == 0 and game._deal_seed != Market.RESERVE_SEED: return false
		if game._deal_seed != run_seed: replaced += 1
		var start := game.serialize()
		var tape := game.original.duplicate()
		var hand := game.hand.duplicate()
		tapes[str(tape)] = true
		hands[str(hand)] = true
		if start.version != Market.VERSION or not start.moves.is_empty() or game.used.size() != 0: return false
		if game.phase != "trade" or game.capital != Market.INITIAL or tape.size() != width: return false
		if game.goals != Market.targets_for(level, width) or game.opening_hint.x < 0: return false
		# Replay the pilot's entire action log through the ordinary save loader.
		# A successful forecast alone cannot satisfy this check.
		if not Market.Route.try_clear(game): return false
		var save := game.serialize()
		if not copy.restore(JSON.parse_string(JSON.stringify(save))): return false
		if copy.phase != "won" or copy.day != Market.LAST_DAY or copy.capital < copy.target: return false
		if copy.serialize() != save or copy.capital != game.capital or copy.last != game.last: return false
		copy.restart()
		if copy.serialize() != start or copy.deltas != tape or copy.hand != hand: return false
		games += 1
	return tapes.size() > 1 and hands.size() > 1


func _round_trip() -> bool:
	var game := Market.new()
	var copy := Market.new()
	if not game.start(2026, 2, 8): return false
	if not game.play(2, 7) or not game.play(1, 7): return false
	var save := game.serialize()
	if not copy.restore(save) or copy.used != [2, 1] or copy.deltas != game.deltas: return false
	if not copy.undo() or not copy.undo() or copy.deltas != game.original: return false
	for field: String in ["difficulty", "candles", "version"]:
		var bad := save.duplicate(true)
		bad.erase(field)
		if game.restore(bad): return false
		for value: Variant in [null, true, "1", -1, 1.5, 99, NAN]:
			bad[field] = value
			if game.restore(bad): return false
	for commands: Array in [[0], [39], [80], [40, 40], [15], [16], [20, 30, 15, 63, 55]]:
		var bad := save.duplicate(true)
		bad.moves = commands
		if game.restore(bad): return false
	if game.start(1, 3, 5) or game.start(1, 0, 2) or game.start(1, 1, 9): return false
	if game.serialize() != save: return false
	# A live run can deviate, reroll its draft, or lose. The trial cannot
	# supply extra capital or override a player's actual choices.
	game.restart()
	for night in 2:
		if not Market.Route._trade(game): return false
		if not game.choose_route(1): return false
		if night == 0 and not game.pick(2): return false
	if not game.reroll() or not copy.restore(game.serialize()): return false
	if copy.rewards != game.rewards or not copy.rerolled or copy.win_chain != game.win_chain: return false
	game.restart()
	while game.phase == "trade":
		game.settle(1 if game.preview(1, 1).pnl <= game.preview(-1, 1).pnl else -1, 1)
		if game.needs_route() and not game.choose_route(0): return false
		if game.phase == "reward" and not game.pick(0): return false
	return game.phase == "lost" and copy.restore(game.serialize()) and copy.phase == "lost"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var count := maxi(5, args[0].to_int()) if not args.is_empty() else 10
	_check(_round_trip(), "commands, rejected saves, reroll and loss")
	_check(Market.targets_for(1, 5) == Market.TARGETS, "standard audit targets")
	for width in range(Market.MIN_CANDLES, Market.MAX_CANDLES + 1):
		for level in Market.DIFFICULTIES.size():
			if level > 0:
				for act in 3:
					_check(Market.targets_for(level, width)[act] > Market.targets_for(level - 1, width)[act], "increasing difficulty")
			_check(_exercise(level, width, count), "level %d / candles %d" % [level, width])
		print("Through width ", width, ": ", games, " cleared and replayed, ", replaced, " replaced")
	print("Verified runs: ", games, ", failures: ", failures)
	quit(int(failures > 0))
