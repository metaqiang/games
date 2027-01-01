extends SceneTree

## godot --headless --path closing-bell/game --script "$PWD/closing-bell/tests/balance.gd"
## Optional: append -- 500 to change the number of seeds per policy (minimum 100).
## All policies see identical tapes and choose the same random reward slot per day.
## No bot peeks at tomorrow's deal or tries to optimize its inventory.
const Market := preload("res://market.gd")
const SAMPLED := 0
const GREEDY := 1
const EXHAUSTIVE := 2
const BROKER := 3
const POLICIES := ["sampled", "greedy", "two-step", "greedy+deals"]
const BOUNDS := [[0.30, 0.75], [0.70, 0.98], [0.90, 1.00], [0.75, 1.00]]
var m := Market.new()
var draft_rng := RandomNumberGenerator.new()
var sample_rng := RandomNumberGenerator.new()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var count := maxi(100, args[0].to_int()) if not args.is_empty() else 100
	var failed := false
	for policy in POLICIES.size():
		if not simulate(policy, count):
			failed = true
	quit(1 if failed else 0)


func simulate(policy: int, count: int) -> bool:
	var wins := 0
	var singles := 0
	var fours := 0
	var longs := 0
	var trades := 0
	var deals := 0
	var offers := 0
	var audits: Array[int] = [0, 0, 0]
	for i in count:
		if not m.start(i + 1): return false
		draft_rng.seed = 7123 + i * 11907
		sample_rng.seed = 2026 + i * 231
		for day in range(1, Market.LAST_DAY + 1):
			if m.day != day or m.phase != "trade" or m.hand.size() != Market.HAND_SIZE:
				return false
			var unsigned_moves: Array = []
			if policy == EXHAUSTIVE:
				edit(true, false)
			else:
				unsigned_moves = edit(false, policy == SAMPLED)
				unsigned_moves.append_array(edit(false, policy == SAMPLED))
			if policy == BROKER and not m.contract.is_empty():
				offers += 1
				var baseline := best_order()
				while m.undo(): pass
				m.toggle_contract()
				edit(false, false)
				if best_order().pnl > baseline.pnl:
					deals += 1
				else:
					m.undo()
					m.toggle_contract()
					for move: Array in unsigned_moves:
						m.play(move[0], move[1])
			var best := best_order()
			if m.settle(best.side, best.stake) != best:
				return false
			trades += 1
			if best.side == 1: longs += 1
			if best.stake == 1: singles += 1
			if best.stake == 4: fours += 1
			if m.phase == "lost":
				break
			if day % 4 == 0:
				audits[m.act - 1] += 1
			if m.phase == "won":
				wins += 1
				break
			if m.needs_route():
				if not m.choose_route(draft_rng.randi_range(0, m.route_lanes().size()-1)): return false
				if m.phase == "trade": continue
				if m.exchanging(): m.replace_slot = draft_rng.randi_range(0, m.hand.size() - 1)
			if m.rewards.size() != 3 or not m.pick(draft_rng.randi_range(0, 2)):
				return false

	var rate := float(wins) / count
	var single_rate := float(singles) / trades
	var four_rate := float(fours) / trades
	var double_rate := 1.0 - single_rate - four_rate
	var long_rate := float(longs) / trades
	print("%s: %d/%d cleared, audit passes %s, single %.1f%%, double %.1f%%, fourfold %.1f%%, long %.1f%%" % [
		POLICIES[policy], wins, count, audits, 100 * single_rate, 100 * double_rate, 100 * four_rate, 100 * long_rate])
	if policy == BROKER:
		print("Signed %d/%d offers (%.1f%%)" % [deals, offers, 100.0 * deals / maxi(offers, 1)])
		if deals < offers * 0.2 or deals > offers * 0.8: return false
	var bound: Array = BOUNDS[policy]
	if not (rate >= bound[0] and rate <= bound[1] and single_rate > 0.20 and single_rate < 0.65
			and double_rate > 0.15 and four_rate > 0.05
			and long_rate > 0.35 and long_rate < 0.65):
		printerr("Check thresholds or dominant strategies for ", POLICIES[policy])
		return false
	return true


func best_order() -> Dictionary:
	var best: Dictionary = {}
	for side: int in [1, -1]:
		for stake in m.stakes():
			var result := m.preview(side, stake)
			if best.is_empty() or result.pnl > best.pnl:
				best = result
	return best


func edit(two_steps: bool, sampled: bool) -> Array:
	# A player can decline a poor edit. The sampled policy sees 55% of targets
	# on average. Greedy compares each edit; exhaustive also tests every pair.
	var high := best_order()
	var inputs: Array = []
	for card in m.hand.size():
		for candle in m.candles:
			if sampled and sample_rng.randf() < 0.45:
				continue
			if not m.play(card, candle):
				continue
			var now := best_order()
			if now.pnl > high.pnl:
				high = now
				inputs = [[card, candle]]
			if two_steps:
				for second in m.hand.size():
					for target in m.candles:
						if not m.play(second, target):
							continue
						var future := best_order()
						if future.pnl > high.pnl:
							high = future
							inputs = [[card, candle], [second, target]]
						m.undo()
			m.undo()
	for move: Array in inputs:
		m.play(move[0], move[1])
	return inputs
