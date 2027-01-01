extends SceneTree

## godot --headless --path closing-bell/game --script "$PWD/closing-bell/tests/test_market.gd"
const Market := preload("res://market.gd")
const CARD_ROUTE := [
	9, 14, 21, 30, 7, 11, 23, 30, 3, 10, 22, 30, 0, 7, 23, 30,
	10, 1, 23, 30, 3, 7, 21, 30, 12, 9, 20, 30, 2, 8, 23, 30,
	1, 7, 23, 30, 0, 8, 21, 30, 0, 6, 20, 30, 0, 11, 21
]
const RELIC_ROUTE := [
	9, 14, 21, 32, 2, 6, 23, 32, 0, 5, 20, 32, 3, 10, 21, 32,
	13, 9, 21, 32, 1, 8, 20, 32, 13, 8, 21, 32, 11, 1, 23, 32,
	10, 6, 21, 32, 8, 10, 20, 32, 4, 5, 23, 32, 2, 22
]

var failed := 0
var checked := 0


func _initialize() -> void:
	for test_name: String in ["opening", "bell_challenge", "actions", "passives", "bosses", "save", "runs"]:
		if call(test_name) != true:
			failed += 1
			printerr("Test did not finish: ", test_name)
	print("Market rules: ", checked, " checks, ", failed, " failures")
	quit(1 if failed else 0)


func check(condition: bool, label: String) -> void:
	checked += 1
	if not condition:
		failed += 1
		printerr("FAIL: ", label)


func opening() -> bool:
	var m := Market.new()
	m.start_classic(1)
	var clean := m.serialize()
	check(m.deck.size() == 5 and m.relics.is_empty(), "starter inventory")
	check(m.capital == 100 and m.phase == "trade" and m.day == 1 and m.target == Market.CLASSIC_TARGETS[0], "start")
	check(m.original == Market.OPENING and m.deltas == m.original, "fixed tutorial")
	check(not m.play(-1, 0) and not m.play(0, 5) and not m.pick(0), "out-of-turn inputs")
	check(m.settle(0, 1).is_empty() and m.settle(1, 3).is_empty(), "invalid wagers")
	check(not m.undo() and m.serialize() == clean, "empty undo")
	var plain := m.preview(1, 1)
	check(plain.pnl == 3 and plain.stop == 8 and not plain.liquidated, "single long")
	var risky := m.preview(1, 2)
	check(risky.liquidated and risky.exit == 0 and risky.path == [-4, -1, 1, -1, 3], "ordered path")
	check(risky.stop == 3 and risky.pnl == -16 and risky.capital == 84, "forced exit at first close")
	var short := m.preview(-1, 2)
	check(short.liquidated and short.exit == 4 and short.pnl == -14, "touch exactly at last close")
	check(m.serialize() == clean, "pure previews")
	check(m.play(0, 0) and not m.play(0, 3) and m.play(1, 4), "no duplicate hand index")
	check(not m.play(2, 4) and m.preview(1, 2).pnl == 28, "two-card limit and tutorial")
	check(m.undo() and m.deltas == [4, 3, 2, -2, 4] and m.used == [0], "first undo")
	check(m.undo() and m.serialize() == clean and m.deltas == m.original, "second undo")
	check(m.play(1, 4) and m.play(2, 4) and m.deltas == [8, 3, 2, -2, 8], "wrap-around combo")
	var seen := m.preview(1, 2)
	check(m.settle(1, 2) == seen and m.last == seen and m.capital == 130, "preview equals payout")
	check(not m.play(0, 1) and not m.undo() and m.settle(1, 1).is_empty(), "settlement lock")
	check(m.rewards.size() == 3 and m.rewards[2].kind == "relic", "draft")
	var new_card := m.rewards[1]
	check(not m.pick(3) and m.pick(1) and m.hand[0] == new_card, "draft guarantee")
	check(m.capital == 144 and m.preview(1, 2).fee == 18, "cash and overnight fee")
	m.settle(1, 2)
	m.pick(0)
	check(m.preview(1, 2).fee == 28, "streak accumulation")
	m.settle(1, 1)
	m.pick(0)
	check(m.preview(1, 2).fee == 8 and m.streak == 0, "single resets fees")
	return true


func bell_challenge() -> bool:
	var m := Market.new()
	m.start_classic(1)
	var empty := m.serialize()
	var plain := m.preview(1, 1)
	check(empty.version == 3 and m.bells and plain.bell_goal == 11, "classic v3 starts at first bell")
	check(plain.bell_step == 0 and plain.bell_bonus == 0, "opening earns nothing automatically")
	var hits := 0
	var shortcuts := 0
	var best := 0
	# Every opening play and every legal follow-up. Try both bet directions
	# and stakes so changing the ticket cannot accidentally multiply a prize.
	for first in 15:
		var card := floori(first / 5.0)
		var before := m.preview_deltas(m.inspect_card(card, first % 5), 1, 1)
		check(m.play(card, first % 5) and m.preview(1, 1) == before, "first chime hover")
		var rung: bool = first in [0, 14]
		check(before.bell_goal == 15 and before.bell_step == int(rung) and before.bell_bonus == 0, "first chime is a cue")
		for second in 15:
			var next := floori(second / 5.0)
			if next == card: continue
			var tape := m.inspect_card(next, second % 5)
			var seen := m.preview_deltas(tape, 1, 2)
			check(m.play(next, second % 5) and m.preview(1, 2) == seen, "follow-up hover")
			var total := 0
			for value in tape: total += value
			if total == 15:
				hits += 1
				if not rung: shortcuts += 1
			for side: int in [1, -1]:
				for stake: int in [1, 2]:
					var q := m.preview(side, stake)
					var hit: bool = total == 15 and not q.liquidated
					var prize := 6 if hit else 0
					var step := 2 if hit else int(rung and not q.liquidated)
					check(q.bell_step == step and q.bell_bonus == prize and q.extra == prize, "optional exact close")
					check(q.pnl == q.path[q.exit] * stake - q.fee + prize, "no leverage on prize")
					best = maxi(best, q.pnl)
			check(m.undo() and m.preview(1, 1) == before, "undo restores first chime")
		check(m.undo() and m.serialize() == empty and m.preview(1, 1) == plain, "reset both bells")
	check(hits == 10 and shortcuts == 4, "multiple opening lines, including skipped first chime")
	check(best == 30, "an alternative to the bell can still earn more")
	var copy := Market.new()
	for version in [1, 2, 3]:
		var saved := {"version":version, "seed":"1", "moves":[0, 9]}
		check(copy.restore(saved) and copy.serialize() == saved, "pre-settlement restore")
		var active: bool = version == 3
		var q := copy.preview(1, 2)
		check(q.bell_goal == (15 if active else 0) and q.bell_step == (2 if active else 0), "versioned bell state")
		check(q.pnl == (28 if active else 22), "historical payouts are stable")
		check(copy.undo() and copy.preview(1, 1).bell_step == int(active), "undo from reload")
		check(copy.play(1, 4) and copy.settle(1, 2) == q, "one payout on close")
		check(copy.restore(copy.serialize()) and copy.last == q and copy.capital == q.capital, "reward reload")
		check(copy.pick(2) and copy.preview(1, 1).bell_goal == 0, "challenge expires before contracts")
		check(copy.contract.is_empty() == (version == 1), "contracts unchanged across versions")
	return true


func actions() -> bool:
	var expected := {
		"flip": [4, [-4, 3, 2, -2, -4]], "double": [4, [-4, 3, 2, -2, 8]],
		"echo": [4, [4, 3, 2, -2, 4]], "follow": [4, [4, 3, 2, 2, 4]],
		"pivot": [1, [-4, -3, -2, 2, -4]], "mirror": [4, [-4, -3, -2, 2, 4]],
		"limit": [4, [4, 3, 2, -2, 9]], "rally": [4, [-4, 5, 4, -2, 6]],
		"absorb": [4, [-1, 3, 2, -2, 8]], "invert": [1, [-4, -3, -3, -2, 4]],
		"front": [4, [8, -4, 3, 2, -2]], "spread": [4, [4, 3, 2, 4, 4]],
		"pair": [4, [-8, 3, 2, -2, 8]], "damp": [4, [-1, 3, 2, -1, 4]],
		"ends": [1, [3, 3, 2, -2, 3]], "twins": [4, [-4, 3, 2, 5, -7]],
		"fix": [4, [6, 3, 2, -2, 6]]
	}
	var m := Market.new()
	m.start_classic(17)
	check(expected.size() == Market.CARDS.size(), "all cards covered")
	for row: Array in Market.CARDS:
		m.hand[0] = m._item(row, "card")
		var id: String = row[0]
		var test: Array = expected[id]
		check(m.inspect_card(0, test[0]) == test[1] and m.deltas == m.original, id)
		for i in 5:
			var hypothetical := m.inspect_card(0, i)
			var payout := m.preview_deltas(hypothetical, -1, 2)
			check(m.play(0, i) and m.deltas == hypothetical and payout == m.preview(-1, 2), id + " hover")
			check(m.undo() and m.original == m.deltas, id + " undo")
	m.deltas.assign([8, -8, 1, 9, -9])
	check(m.inspect_card(1, 0)[0] == 9 and m.inspect_card(1, 1)[1] == -9, "saturation")
	return true


func passives() -> bool:
	var m := Market.new()
	for row: Array in Market.RELICS:
		m.start_classic(1)
		m._acquire(m._item(row, "relic"))
		var long := m.preview(1, 1)
		match row[0]:
			"buffer":
				check(m.preview(1, 2).stop == 5 and not m.preview(1, 2).liquidated, "airbag")
			"rebate": check(m.preview(-1, 2).fee == 3, "rebate")
			"dividend": check(long.extra == 10 and m.preview(1, 2).extra == 0, "dividend")
			"bull": check(long.extra == 6 and m.preview(-1, 1).extra == 0, "bull")
			"bear": check(long.extra == 0 and m.preview(-1, 1).extra == 6, "bear")
			"swing": check(long.extra == 9 and m.preview(1, 2).extra == 0, "executed turns")
			"bookend": check(long.extra == 0 and m.play(0, 0) and m.preview(1, 1).extra == 10, "ends")
			"ceiling": check(m.preview_deltas([9, -9, 3, 9, 2], 1, 1).extra == 12, "peaks")
			"wave": check(m.preview_deltas([-5, -2, -1, -2, -2], -1, 1).extra == 10, "wave")
			"match": check(long.extra == 4, "pairs")
			"rebound": check(long.extra == 10 and m.preview(1, 2).extra == 0, "rebound")
			"watch":
				var after := m.preview_deltas(m.inspect_card(0, 0), 1, 1)
				check(long.extra == 0 and after.extra == 7, "watch on first card")
				check(m.play(0, 0) and m.preview(1, 1) == after, "watch effect applied")
				check(m.preview_deltas(m.inspect_card(1, 1), 1, 1).extra == 0, "watch on second card")
			_: check(false, "untested relic " + row[0])
	return true


func bosses() -> bool:
	var m := Market.new()
	m.start_classic(5)
	for level in 3:
		m.day = (level + 1) * 4
		m._open_day()
		check(m.act == level + 1 and not m.boss.is_empty() and not m.rule.is_empty(), "boss telegraph")
		var report := m.preview_deltas([3, -2, 3, 5, -8], 1, 1)
		check(report.extra == [-10, -9, 16][level], m.boss)
		check(report.details[0].value == report.extra and report.pnl == report.extra + 1, "boss detail")
	m.day = 4
	m._open_day()
	check(m.preview_deltas([-3, -9, -9, 8, 8], 1, 2).extra == -5, "no post-exit penalties")
	m.capital = m.target - int(m.preview(1, 1).pnl)
	m.settle(1, 1)
	check(m.phase == "reward" and m.capital == m.target, "at target survives")
	m.start_classic(5)
	m.day = 4
	m._open_day()
	m.capital = m.target - int(m.preview(1, 1).pnl) - 1
	m.settle(1, 1)
	check(m.phase == "lost" and m.rewards.is_empty(), "one short at audit")
	m.start_classic(5)
	m.capital = 16
	m.settle(1, 2)
	check(m.capital == 0 and m.phase == "lost", "insolvency before audit")
	return true


func save() -> bool:
	var m := Market.new()
	m.start_classic(777)
	m.play(2, 4)
	var clean := m.serialize()
	var invalid: Array = [
		{}, {"version": "1", "seed": "1", "moves": []}, {"version": 4, "seed": "1", "moves": []},
		{"version": 1, "seed": "9999999999999999999", "moves": []}, {"version": 1, "seed": 2, "moves": []}
	]
	for moves: Array in [[-1], [33], [1.2], ["0"], [20, 21], [0, 1], [30], [20, 30, 3, 3], [NAN]]:
		invalid.append({"version": 1, "seed": "42", "moves": moves})
	for data: Dictionary in invalid:
		check(not m.restore(data) and m.serialize() == clean, "load failure preserves current run")
	var copy := m.serialize()
	copy.moves.clear()
	check(m.serialize() == clean, "snapshot independent")
	for seed_value: int in [0, -1, 9223372036854775807, -9223372036854775807]:
		m.start_classic(seed_value)
		m.play(2, 4)
		m.play(1, 0)
		var before := m.deltas.duplicate()
		check(m.restore(JSON.parse_string(JSON.stringify(m.serialize()))), "JSON replay")
		check(m.run_seed == seed_value and m.deltas == before and m.undo() and m.undo(), "seed and undo")
	return true


func runs() -> bool:
	var m := Market.new()
	var restored := Market.new()
	for route: Array in [CARD_ROUTE, RELIC_ROUTE]:
		m.start_classic(1)
		for code: int in route:
			if code < 15:
				check(m.play(floori(code / 5.0), code % 5), "route play")
			elif code < 30:
				var result := m.settle(1 if code < 22 else -1, 1 + code % 2)
				check(not result.is_empty(), "route settle")
			else:
				check(m.pick(code - 30), "route pick")
			var encoded: Dictionary = JSON.parse_string(JSON.stringify(m.serialize()))
			check(restored.restore(encoded), "prefix reload")
			for field: String in ["hand", "used", "original", "deltas", "rewards", "relics", "deck",
					"last", "day", "act", "capital", "streak", "phase", "boss", "target", "legacy", "bells", "goals", "contract", "signed_contract"]:
				check(restored.get(field) == m.get(field), "replay " + field)
		check(restored.restore({"version": 1, "seed": "1", "moves": route}), "restore full v1 route")
		check(restored.legacy and restored.phase == "won" and restored.capital == m.capital, "legacy route intact")
		check(m.phase == "won" and m.day == 12 and m.rewards.is_empty(), "win")
		check(m.capital == (698 if route == CARD_ROUTE else 719), "stable replay")
		check(m.relics.size() == (0 if route == CARD_ROUTE else 5), "inventory cap")
		check(not m.undo() and not m.pick(0) and m.settle(-1, 1).is_empty(), "terminal state")
	m.start_classic(4)
	while m.phase == "trade":
		m.settle(1, 2)
		if m.phase == "reward": m.pick(0)
	check(m.phase == "lost" and m.day <= 4, "bad trading loses")
	check(restored.restore(m.serialize()) and restored.phase == "lost", "loss replay")
	return true
