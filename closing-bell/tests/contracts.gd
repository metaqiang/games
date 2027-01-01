extends SceneTree

## godot --headless --path closing-bell/game --script "$PWD/closing-bell/tests/contracts.gd"
const Market := preload("res://market.gd")
var m := Market.new()
var failed := 0
var checked := 0


func _initialize() -> void:
	compatibility()
	signing()
	reachability()
	print("Contracts: ", checked, " checks, ", failed, " failures")
	quit(1 if failed else 0)


func check(ok: bool, label: String) -> void:
	checked += 1
	if not ok:
		if failed < 10: printerr("FAIL: ", label, " (seed ", m.run_seed, ", night ", m.day, ")")
		failed += 1


func compatibility() -> void:
	var old := {"version": 1, "seed": "1", "moves": [9, 14, 21, 30]}
	check(m.restore(JSON.parse_string(JSON.stringify(old))), "load legacy JSON")
	check(m.legacy and m.goals == [200, 370, 600] and m.target == 200, "old audits")
	check(m.contract.is_empty() and not m.toggle_contract() and m.serialize() == old, "old rules preserved")
	var before := m.deltas
	var cards := m.hand.duplicate()
	var new_save := old.duplicate(true)
	new_save.version = 2
	check(m.restore(new_save) and not m.legacy and m.goals == Market.CLASSIC_TARGETS, "new audits")
	check(m.deltas == before and m.hand == cards and m.capital == 144, "unchanged deal")
	for invalid: Array in [[15], [20, 30, 15, 15], [20, 30, 0, 15], [20, 30, 15, 0, 5]]:
		check(not m.restore({"version": 2, "seed": "1", "moves": invalid}), "reject invalid contract")
	check(not m.restore({"version": 1, "seed": "1", "moves": [20, 30, 15]}), "no signing in v1")
	check(m.serialize() == new_save, "bad replay preserves live game")


func signing() -> void:
	m.start(1)
	check(m.contract.is_empty() and not m.toggle_contract() and m.play_limit() == 2, "first night")
	m.settle(1, 1)
	m.choose_route(1)
	m.pick(0)
	var before := m.serialize()
	var plain := m.preview(1, 1)
	check(m.play(0, 0) and not m.toggle_contract() and m.undo(), "lock after editing")
	check(m.toggle_contract() and m.play_limit() == 1, "sign costs a play")
	check(m.preview(1, 1).pnl == plain.pnl - m.contract.penalty, "missed condition")
	check(m.toggle_contract() and m.serialize() == before, "unwind signing")
	m.toggle_contract()
	var move := solution()
	check(not move.is_empty(), "solution available")
	if move.is_empty(): return
	var expected := m.preview_deltas(m.inspect_card(move.card, move.at), move.side, 1)
	check(m.play(move.card, move.at) and not m.play((move.card + 1) % m.hand.size(), 1), "one card limit")
	check(m.preview(move.side, 1) == expected, "hover equals accepted edit")
	var copy := Market.new()
	check(copy.restore(JSON.parse_string(JSON.stringify(m.serialize()))), "reload signed hand")
	check(copy.signed_contract and copy.contract == m.contract and copy.undo() and copy.toggle_contract(), "undo after reload")
	check(copy.serialize() == before, "reload then cancel")
	var unpaid := copy.preview_deltas(m.deltas, move.side, 1)
	check(unpaid.contract_bonus == 0 and expected.pnl == unpaid.pnl + m.contract.reward, "increment over unsigned")
	check(m.settle(move.side, 1) == expected and not m.toggle_contract(), "payout and lock")
	check(copy.restore(m.serialize()) and copy.last == expected and copy.rewards == m.rewards, "settled replay")
	m.choose_route(0)
	m.pick(2)
	check(not m.signed_contract and m.play_limit() == 2, "expires overnight")
	m.toggle_contract()
	m.contract = {"id":"saw", "reward":16, "penalty":6}
	var forced := m.preview_deltas([-8, 1, -2, 1, -2], 1, 1)
	check(forced.liquidated and not forced.contract_met and forced.contract_bonus == -6, "forced out despite pattern")


func solution() -> Dictionary:
	for card in m.hand.size():
		for i in m.candles:
			var tape := m.inspect_card(card, i)
			for side: int in [1, -1]:
				if m.preview_deltas(tape, side, 1).contract_met:
					return {"card": card, "at": i, "side": side}
	return {}


func reachability() -> void:
	var seen := {}
	for seed_value in range(1, 251):
		var count := Market.MIN_CANDLES + seed_value % (Market.MAX_CANDLES - Market.MIN_CANDLES + 1)
		check(m.start(seed_value, Market.STANDARD, count), "verified start")
		m.capital = 10000 # inspect every night, even after poor trades
		for night in range(2, 13):
			m.settle(1, 1)
			if m.needs_route(): check(m.choose_route((night + seed_value) % 2), "legal fork")
			if m.phase == "reward": check(m.pick((night + seed_value) % 3), "reward chosen")
			check(not m.contract.is_empty(), "offer after opening")
			if m.contract.is_empty(): continue
			seen[m.contract.id] = true
			check(not m._fits(m.contract.id, m.original), "no free bonus")
			check(m.toggle_contract() and not solution().is_empty(), "one-card solution survives")
	check(seen.size() >= Market.CONTRACTS.size(), "varied offers")
