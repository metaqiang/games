extends SceneTree
## Inventory, upgrade, settlement and replay invariants.
const Market = preload("res://market.gd")
var checks := 0
var failures := 0


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures < 12: printerr("FAIL ", label)


func _partition(g: Market) -> bool:
	var all := g.hand + g.draw_pile + g.discard_pile
	if all.size() != g.deck.size() or g.hand.size() != 5: return false
	var ids := {}
	for card in all:
		if card.id in ids or card not in g.deck or not g._owned.has(card.id): return false
		ids[card.id] = true
	return true


func _round_trip(g: Market) -> bool:
	var copy := Market.new()
	if not copy.restore(JSON.parse_string(JSON.stringify(g.serialize()))): return false
	for field in ["hand", "draw_pile", "discard_pile", "fresh_slot", "deck", "used",
			"rewards", "route_log", "relics", "deltas", "streak", "capital", "last", "phase"]:
		if g.get(field) != copy.get(field): return false
	return copy.serialize() == g.serialize()


func _draws() -> bool:
	var first_slots := {}
	var fresh_slots := {}
	var missing := {}
	for run_seed in 50:
		var g := Market.new()
		if not g.start(run_seed): return false
		_check(g.has_piles() and g.deck.size() == 7 and _partition(g), "seven unique starters")
		_check(g.fresh_slot == -1 and g.draw_pile.size() == 2 and g.discard_pile.is_empty(), "opening piles")
		for id: String in Market.DISTRICTS.open_pool:
			if not g._owned.has(id): missing[id] = true
		for i in g.hand.size():
			if g.hand[i].id == "flip": first_slots[i] = true
		_check(g._owned.has("flip") and g.hand.any(func(c: Dictionary) -> bool: return c.id == "flip"), "flip lesson")
		var waiting := g.draw_pile.duplicate()
		var first := g.opening_hint
		if not g.play(first.x,first.y) or not g.undo() or not g.play(first.x,first.y): return false
		_check(waiting[0] in g.hand and g.discard_pile.size() == 1 and g.draw_pile.size() == 1, "first play draws immediately from draw pile")
		var second := g.bell_follow_up(1,1)
		if not g.play(second.x,second.y) or g.settle(1,1).bell_bonus != Market.BELL_PRIZE: return false
		var branch := run_seed % 3
		if not g.choose_route(branch): return false
		if branch == 0:
			_check(g.fresh_slot == -1, "vault awards no card")
		else:
			var old := g.hand[0]
			var selected := g.rewards[1]
			var cash := g.capital
			if not g.pick(1): return false
			_check(g.fresh_slot >= 0 and g.hand[g.fresh_slot] == selected and g.capital == cash, "exchange or upgrade guarantee")
			if branch == 1: _check(old not in g.deck and not g._owned.has(old.id), "exchange removes outgoing card")
			else: _check(selected.upgraded and g.upgraded_last_night(), "upgrade survives shuffle")
		_check(_partition(g) and g.deck.size() == 7, "no duplicates after first fork")
		_check(waiting[1] in g.hand, "draw remaining cards before recycling")
		if not Market.Route._trade(g) or not g.choose_route(0): return false
		var chosen := g.rewards[0]
		var cash := g.capital
		if not g.pick(0): return false
		_check(g.fresh_slot >= 0 and g.hand[g.fresh_slot] == chosen, "draft goes to hand")
		_check(_partition(g) and g.deck.size() == 8 and g.capital == cash+Market.CARD_CASH, "draft pays once")
		fresh_slots[g.fresh_slot] = true
	_check(missing.size() == 7 and not missing.has("flip"), "starter subset varies")
	_check(first_slots.size() == 5 and fresh_slots.size() == 5, "all five slots reached")
	return true


func _upgrades() -> bool:
	var g := Market.new()
	if not g.start(Market.RESERVE_SEED, Market.EASY): return false
	var printed := {}
	for night in range(1,13):
		if g.day != night or not _partition(g): return false
		for card in g.deck:
			if card.id in printed: _check(card.upgraded, "upgrades outlast a reshuffle")
		if not Market.Route._trade(g): return false
		if g.phase == "won": break
		if g.phase != "reward": return false
		match night % 4:
			1:
				_check(g.route_lanes() == [0,1,2] and not g.choose_route(3), "three first branches")
				if not g.choose_route(2) or not g.upgrading() or not _round_trip(g): return false
				if g.can_reroll() and not g.reroll(): return false
				_check(g.rewards.size() == 3, "three candidates")
				for card in g.rewards:
					_check(card in g.deck and g.rewards.count(card) == 1 and not printed.has(card.id), "only unprinted owned cards")
				var id: String = g.rewards[0].id
				printed[id] = true
				var cash := g.capital
				if not g.pick(0) or not _round_trip(g): return false
				var slot := g.fresh_slot
				_check(g.capital == cash and slot >= 0 and g.hand[slot].id == id, "upgrade pays no draft cash")
				var before := g.serialize()
				var ghost := g.preview_deltas(g.inspect_card(slot,0),1,1,slot)
				if not g.play(slot,0): return false
				var q := g.preview(1,1)
				_check(q == ghost and q.upgrade_bonus == 5 and {"name":"升级","value":5} in q.details, "preview and upgrade credit")
				_check(g.undo() and g.preview(1,1).upgrade_bonus == 0 and g.serialize() == before, "undo reverses upgrade credit")
			2:
				_check(g.route_lanes() == [2,3] and not g.choose_route(2), "press reaches clearing and auction")
				var choice := g.act % 2
				if not g.choose_route(choice) or g.route_log[-1] != choice + 2: return false
				if not g.pick(0): return false
			_:
				if night == 11 and g.deck.size()+g.rewards.size() == Market.CARDS.size():
					_check(not g.can_reroll() and not g.reroll(), "no paid reshuffle of the same final choices")
				if not g.pick(0): return false
	return printed.size() == 3 and g.phase == "won" and _round_trip(g)


func _leverage() -> bool:
	var g := Market.new()
	if not g.start(49): return false
	_check(g.stakes() == [1,2,4] and g.settle(1,3).is_empty(), "allowed stakes")
	g.hand[0].upgraded = true
	g.hand[1].upgraded = true
	_check(g.play(0,0) and g.play(1,0), "two printed cards")
	_check(g.preview(1,4).upgrade_bonus == 2*Market.UPGRADE_BONUS, "printed cards stack without leverage")
	g.restart()
	var q := g.preview_deltas([-2,4,3,1,4],1,4)
	var base := int(Market._balance.piles.fourfold.fee)
	var increase := int(Market._balance.piles.fourfold.streak_fee)
	_check(q.stop == 2 and q.fee == base and q.exit == 0 and q.liquidated and q.pnl == -8-base, "fourfold boundary")
	for side: int in [1,-1]:
		g.restart()
		var expected := g.preview(side,4)
		if expected != g.settle(side,4) or not _round_trip(g): return false
		_check(g.serialize().moves == [Market.FOUR_MOVE+int(side < 0)], "independent replay code")
	g.restart()
	if g.settle(1,2).is_empty() or not g.choose_route(0): return false
	_check(g.preview(1,4).fee == base+increase, "consecutive leveraged nights")
	g._acquire(g._item(Market.RELICS[1],"relic"))
	_check(g.preview(1,4).fee == base+increase-5, "rebate")
	g._acquire(g._item(Market.RELICS[0],"relic"))
	_check(g.preview(1,4).stop == 4, "buffer")
	g.capital = 1000
	if g.settle(1,4).is_empty() or not g.choose_route(0) or not g.pick(0): return false
	_check(g.preview(1,2).fee == 8+2*10-5, "fourfold increases next double fee")
	_check(g.preview(1,4).stop == 4+int(Market.DISTRICTS.insurance_buffer), "insurance")
	g.districts[0][0] = "clearing"
	_check(g.preview(1,4).fee == base+2*increase-5-int(Market.DISTRICTS.fee_discount), "clearing")
	if g.settle(1,1).is_empty() or not g.pick(0): return false
	_check(g.streak == 0 and g.preview(1,4).fee == base-5, "single resets both streaks")
	return true


func _services() -> bool:
	var g := Market.new()
	if not g.start(2026): return false
	for district in g.districts:
		_check(district == ["insurance","wire","clearing","auction"], "four distinct service stops")
	for origin in 3:
		for choice in 2:
			g.restart()
			if not Market.Route._trade(g) or not g.choose_route(origin): return false
			if origin != 0 and not g.pick(0): return false
			if not Market.Route._trade(g): return false
			_check(g.route_lanes() == [origin,origin+1], "adjacent services from %d" % origin)
			if not g.choose_route(choice): return false
			var column := origin+choice
			_check(g.route_log == [origin,column] and g.bidding() == (column == 3), "service column and offer")
			_check((g.rewards[2].kind == "relic") == g.bidding(), "only auctions offer a relic")
			if not g.pick(0) or g.service() != g.districts[0][column] or not _round_trip(g): return false
	# Both press branches must reconstruct the old three-service offer and draw.
	if not g._start_version(2026,1,5,7): return false
	for choice in 2:
		g.restart()
		if not Market.Route._trade(g) or not g.choose_route(2) or not g.pick(0): return false
		if not Market.Route._trade(g) or not g.choose_route(choice): return false
		_check(g.districts[0].size()==3 and g.route_log==[2,2*choice] and _round_trip(g), "CB7 press replay")
	return true


func _old_codes() -> bool:
	var g := Market.new()
	for version in range(1,7):
		if version < 4: g.start_classic(1,version == 1,version == 3)
		elif not g._start_version(49,1,5,version): return false
		var original := g.serialize()
		_check(g.stakes() == [1,2] and g.preview(1,4).is_empty() and g.settle(-1,4).is_empty(), "legacy stake gates")
		for moves: Array in [[27],[28],[20,26]]:
			var bad := original.duplicate(true)
			bad.moves = moves
			_check(not g.restore(bad) and g.serialize() == original, "reject CB7 command in old save")
	return true


func _initialize() -> void:
	for method: String in ["_draws", "_upgrades", "_leverage", "_services", "_old_codes"]:
		_check(call(method) == true, method + " completed")
	print("CB8 piles and wagers: ", checks, " checks, ", failures, " failures")
	quit(int(failures > 0))
