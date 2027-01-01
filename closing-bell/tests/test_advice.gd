extends SceneTree
## godot --headless --path closing-bell/game --script "$PWD/closing-bell/tests/test_advice.gd"
const Market := preload("res://market.gd")
const Advice := preload("res://advice.gd")

var checked := 0
var failed := 0


func _check(ok: bool, label: String) -> void:
	checked += 1
	if not ok:
		failed += 1
		printerr("FAIL ", label)


func _tip(text: String, label: String) -> void:
	_check(text.length() >= 16 and text.length() <= 26 and not text.contains("\n"),
		"single line for " + label)
	_check("顺风" not in text and "逆风" not in text and "逆势" not in text,
		"explain in terms of rises, falls, or selected candles: " + label)


func _draft() -> void:
	var game := Market.new()
	game.start_classic(1)
	game.settle(1, 1)
	var rng_state := game._rng.state
	var original := game.serialize()
	var choices := game.rewards.duplicate(true)
	for row: Array in Market.CARDS + Market.RELICS:
		var item := game._item(row, "card" if row in Market.CARDS else "relic")
		for day: int in [1, 3, 7, 11]:
			game.day = day
			for active in [true, false]:
				game.bounty_active = active
				var text := Advice.pick_tip(game, item)
				_tip(text, "%s on night %d" % [item.id, day])
				if day == 1 and active:
					_check(text.contains("追赏"), "conditional bounty tip for " + item.id)
				if day > 1 and item.kind == "card":
					_check(text.contains(Market.BOSS_NAMES[(day + 1) / 4 - 1]), "next audit " + item.id)
		game.day = 1
	_check(game.serialize() == original and game.rewards == choices and game._rng.state == rng_state,
		"draft advice does not spend, draw, or alter a choice")
	_check(Advice.pick_tip(game, {}).is_empty(), "missing reward")
	for row: Array in Market.RELICS:
		if not Advice.PAIRS.has(row[0]): continue
		game.start_classic(1)
		game._acquire(game._item(row, "relic"))
		for id: String in Advice.PAIRS[row[0]]:
			var text := Advice.pick_tip(game, {"id": id})
			_tip(text, "%s with %s" % [id, row[0]])
			_check(row[1] in text, "draft mentions the held relic " + row[0])
	game.start_classic(1, true)
	game.settle(1, 1)
	_tip(Advice.pick_tip(game, {"id":"watch"}), "legacy watch")
	_check("密约" not in Advice.pick_tip(game, {"id":"watch"}), "no contracts in legacy saves")


func _examples() -> void:
	var game := Market.new()
	game.start_classic(1)
	for id: String in ["fix", "echo"]:
		game.hand[0] = {"id": id}
		var hint := Advice.pick_tip(game, game.hand[0])
		_check("最后一根" in hint and "右边就是第一根" in hint, id + " explains wraparound")
		for value: int in [2, -2]:
			game.deltas.assign([-3, -1, 4, -1, value])
			var after := game.inspect_card(0, 4)
			var expected := 6 * signi(value) if id == "fix" else value
			_check(after == [expected, -1, 4, -1, expected], id + " affects both ends")
	game.day = 11
	game.hand[0] = {"id": "fix"}
	_check("首尾不算相邻" in Advice.pick_tip(game, game.hand[0]), "audit ignores the seam")
	game.day = 12
	game.deltas.assign([-3, -1, 4, -1, 2])
	game._acquire(game._item(Market.RELICS[9], "relic"))
	game.play(0, 4)
	_check(game.preview(1, 1).extra == 4 * 8, "four turns, no match or same-direction penalty across ends")
	game.deltas.assign([3, -3, 4, -1, 2])
	_check(game.preview(1, 1).extra == 4 * 8 + 4, "opposite signs qualify for the equal-size pair")


# Use actual settlement, including possible forced exits, to independently
# check whether changing only the order would have saved this hand.
func _position(day: int, cash: int, stake_streak: int, signed: bool) -> RefCounted:
	var game := Market.new()
	game.start_classic(1)
	game.day = day
	game._open_day()
	game.capital = cash
	game.streak = stake_streak
	game.deltas.assign([-4, 6, -6, 6, 5] if signed else [-4, 7, -3, 7, 7])
	game.original.assign(game.deltas)
	for slot: int in [0, 1, 5, 9, 11]:
		game._acquire(game._item(Market.RELICS[slot], "relic"))
	if signed:
		game.contract = {"id": "twins", "reward": 12, "penalty": 6}
		game.toggle_contract()
		game.bounty_active = true
		game.hand[0] = game._item(Market.CARDS[0], "card")
		game.play(0, 2)
	return game


func _compare(day: int, cash: int, streak: int, signed: bool) -> void:
	var game := _position(day, cash, streak, signed)
	var before: Dictionary = game.serialize()
	var rng: int = game._rng.state
	var orders := {}
	var best := -1
	for stake: int in [1, 2]:
		for side: int in [1, -1]:
			var trial := _position(day, cash, streak, signed)
			trial.settle(side, stake)
			var survived: bool = trial.phase != "lost"
			orders[Vector2i(side, stake)] = trial.capital if survived else -1
			if survived:
				best = maxi(best, trial.capital)
	for order: Vector2i in orders:
		var text := Advice.alternative(game, order.x, order.y)
		if orders[order] >= 0 or best < 0:
			_check(text.is_empty(), "no early reveal on survival or impossible rescue")
		else:
			var suggested := Vector2i(1 if "押涨" in text else -1, 1 if "单倍" in text else 2)
			_check(orders[suggested] == best and ("$%d" % best) in text,
				"same cards and contract, actual final balance: " + text)
	_check(game.serialize() == before and game.capital == cash and game.streak == streak
		and game._rng.state == rng and game.phase == "trade", "comparison leaves account untouched")


func _thresholds() -> void:
	var game := Market.new()
	game.start_classic(1)
	game.capital = 16
	_check(Advice.alternative(game, 1, 2) == "出牌不变，改选押涨单倍，还能剩 $19。",
		"explain how to survive at zero cash")
	_check(Advice.alternative(game, 0, 2).is_empty(), "invalid direction")
	game.settle(1, 2)
	_check(Advice.alternative(game, 1, 2).is_empty(), "do not calculate with post-close streak")
	game.start_classic(1)
	game.day = 4
	game._open_day()
	game.deltas.assign([-3, -3, -3, -3, -3])
	game.capital = game.target - int(game.preview(-1, 2).pnl)
	var message := Advice.alternative(game, 1, 2)
	_check(message == "出牌不变，改选押跌双倍，能以 $%d 通过查账。" % game.target,
		"exact audit threshold")
	_check(Advice.alternative(game, -1, 2).is_empty(), "no hint for a winning order")
	game.capital -= 1
	_check(Advice.alternative(game, 1, 2).is_empty(), "even the best alternative misses by one")


func _initialize() -> void:
	_draft()
	_examples()
	_thresholds()
	for day: int in [3, 4, 8, 12]:
		var threshold: int = 1 if day == 3 else Market.CLASSIC_TARGETS[day / 4 - 1]
		for difference: int in [-90, -45, -15, 0, 16, 60]:
			for signed in [true, false]:
				for streak: int in [0, 3]:
					_compare(day, maxi(1, threshold + difference), streak, signed)
	print("Draft and close advice: ", checked, " checks, ", failed, " failures")
	quit(int(failed > 0))
