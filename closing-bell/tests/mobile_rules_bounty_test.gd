extends SceneTree
## Third night of seed zero. The same edit pays at 1x but stops out at 2x.
const Market = preload("res://market.gd")
const OFFER := {"version": 4, "seed": "0", "difficulty": 1, "candles": 5, "moves": [52, 41, 21, 32, 15, 52, 22]}
var checked := 0
var failed := 0


class NoOfferMarket extends "res://market.gd":
	var skip_deal := false
	func _make_contract(previous: String) -> Dictionary:
		return {} if skip_deal else super._make_contract(previous)


func _check(ok: bool, label: String) -> void:
	checked += 1
	if not ok:
		printerr("FAIL ", label)
		failed += 1


func _initialize() -> void:
	var g := Market.new()
	var copy := Market.new()
	var baseline := Market.new()
	_check(g.restore(OFFER) and g.can_bounty() and g.win_chain == 2, "eligible after two wins")
	_check(baseline.restore(OFFER) and baseline.pick(2), "plain deal")
	_check(g.bounty() and g.bounty_active and g.win_chain == 0, "pay once")
	_check(not g.bounty() and not g.reroll(), "exclusive spends")
	_check(copy.restore(g.serialize()) and copy.bounty_active and copy.rewards == g.rewards, "purchased draft replays")
	_check(g.pick(2) and g.bounty_active and not g.can_bounty(), "expires after next trade only")
	_check(g.deltas == baseline.deltas and g.hand == baseline.hand and g.contract == baseline.contract, "unmodified deal")
	_check(g.play(0, 3) and g.preview(-1, 1).contract_met and g.preview(-1, 1).bounty_bonus == 0, "unsigned gets no bounty")
	_check(copy.restore(g.serialize()) and copy.settle(-1, 1).bounty_bonus == 0 and not copy.bounty_active and copy.win_chain == 1, "no refund for skipping")
	_check(g.undo() and g.toggle_contract(), "undo then sign")
	_check(g.preview(-1, 1).bounty_bonus == 0 and g.play(0, 3), "unmet contract")
	var good: Dictionary = g.preview(-1, 1)
	_check(good.bounty_bonus == Market.BOUNTY_PRIZE and good.details.has({"name": "追赏", "value": Market.BOUNTY_PRIZE}), "separate payout line")
	_check(baseline.toggle_contract() and baseline.play(0, 3), "plain signed order")
	_check(good.pnl == baseline.preview(-1, 1).pnl + Market.BOUNTY_PRIZE and good.contract_bonus == g.contract.reward, "exact increment")
	_check(copy.restore(g.serialize()) and copy.bounty_active and copy.preview(-1, 1) == good, "pending order replays")
	var stopped: Dictionary = copy.settle(-1, 2)
	_check(stopped.liquidated and stopped.contract_bonus < 0 and stopped.bounty_bonus == 0 and not copy.bounty_active, "forced exit voids bounty")
	_check(g.settle(-1, 1) == good and not g.bounty_active and g.win_chain == 1, "award settles once")
	_check(copy.restore(g.serialize()) and copy.last == good and not copy.bounty_active, "settled replay")
	_check(g.pick(0) and g.preview(1, 1).bounty_bonus == 0, "no carryover")
	_check(g.restore(OFFER) and g.reroll() and not g.bounty(), "reroll blocks bounty")
	g.win_chain = 4
	_check(not g.bounty(), "even with spare points")
	_check(g.restore(OFFER) and g.bounty(), "buy again in test fixture")
	g.win_chain = 4
	_check(not g.reroll() and not g.bounty(), "active blocks both spends even with spare points")
	g.restart()
	_check(not g.bounty_active and not g.bounty(), "restart clears bounty")
	var no_offer := NoOfferMarket.new()
	_check(no_offer.restore(OFFER) and no_offer.bounty(), "buy before unexpected missing contract")
	no_offer.skip_deal = true
	_check(no_offer.pick(2) and no_offer.contract.is_empty() and no_offer.win_chain == 2 and not no_offer.bounty_active, "refund only when no contract offered")
	for version in [1, 2, 3]:
		var old := {"version": version, "seed": "1", "moves": [20, 30, 20]}
		_check(g.restore(old) and not g.bounty(), "older versions unchanged")
		var forged := old.duplicate(true)
		forged.moves.append(Market.BOUNTY_MOVE)
		_check(not g.restore(forged) and g.serialize() == old, "reject injected legacy command")
	for tail: Array in [[17, 17], [17, 16], [16, 17], [32, 17]]:
		var bad := OFFER.duplicate(true)
		bad.moves.append_array(tail)
		_check(not g.restore(bad), "reject invalid spend order")
	print("Bounty: ", checked, " checks, ", failed, " failures")
	quit(int(failed > 0))
