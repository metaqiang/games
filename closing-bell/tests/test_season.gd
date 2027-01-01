extends SceneTree
## Verify the visible board, not just the generator's calendar.
const Market = preload("res://market.gd")
var failures := 0
var card_only: Array[int] = []
var featured := {}
var calendars := {}


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		if failures <= 10: printerr("FAIL ", label)


func _shape(g: Market) -> bool:
	var tape := g.original
	var pattern := g._patterns[g.day - 1]
	if g.day <= 4 or g.day % 4 == 0:
		return pattern == "free"
	if pattern == "free": return true
	if g.day < 8 and pattern not in ["pairs", "runs"]: return false
	if g.day > 8 and pattern not in ["alternating", "mirror"]: return false
	var first := signi(tape[0])
	for i in tape.size():
		match pattern:
			"pairs":
				if i % 2 and tape[i] != -tape[i - 1]: return false
			"runs":
				if signi(tape[i]) != (first if i * 2 < tape.size() else -first): return false
			"alternating":
				if signi(tape[i]) != (first if i % 2 == 0 else -first): return false
			"mirror":
				if i < tape.size() >> 1 and tape[i] != -tape[-i - 1]: return false
	return true


func _draft(g: Market) -> bool:
	if g.rewards.size() != 3: return false
	for item in g.rewards:
		if g.rewards.count(item) != 1 or item in g.deck or item in g.relics: return false
	return g.rewards[0].kind == "card" and g.rewards[1].kind == "card" and (
		g.rewards[2].kind == ("relic" if g.day in g._relic_nights else "card"))


func _legacy_run(run_seed: int, width: int) -> bool:
	var g := Market.new()
	if not g._start_version(run_seed, Market.STANDARD, width, 5): return false
	if g.deck != g.hand or g.deck.size() != 3 or g.opening_hint.x < 0: return false
	var days: Array[int] = []
	var boards := []
	while g.phase == "trade":
		if not _shape(g): return false
		boards.append(g.original.duplicate())
		if not Market.Route._trade(g): return false
		if g.phase != "reward": break
		if not _draft(g): return false
		var found: bool = g.rewards[2].kind == "relic"
		if found: days.append(g.day)
		if not g.pick(2 if found and g.day <= g.MAX_RELICS else 0): return false
	if g.phase != "won" or g.day != 12 or days != g._relic_nights: return false
	if days.is_empty():
		card_only.append(run_seed)
		if g.deck.size() != 14: return false
	else:
		if days.size() != 3 or days[0] not in [2,3] or days[1] not in [5,6] or days[2] not in [8,9]:
			return false
		featured[str(days)] = true
	calendars[str(g._patterns)] = true
	# Rerolls and alternate deck choices may change the hand, never the
	# market or the number of relic offers. Isolate them from the win check.
	g.restart()
	g.capital = 10000
	while g.phase == "trade":
		if boards[g.day - 1] != g.original or not Market.Route._trade(g): return false
		if g.phase != "reward": break
		var before := g.rewards.duplicate()
		g.win_chain = Market.REROLL_COST
		if not g.reroll() or not _draft(g): return false
		if g.rewards.all(func(item: Dictionary) -> bool: return item in before): return false
		if not g.pick(1): return false
	return g.phase == "won" and g.relics.is_empty() and g._relic_nights == days


func _routes(run_seed: int, width: int, seen: Dictionary) -> bool:
	var g := Market.new()
	if not g._start_version(run_seed, Market.STANDARD, width, 6): return false
	if not g.has_routes() or not g.route_log.is_empty() or g.deck != g.hand: return false
	var tape := g.original.duplicate()
	var lanes := g.districts.duplicate(true)
	if lanes.size() != 3 or g.hand.size() != 5 or g.opening_hint.x < 0: return false
	for i in g.hand.size():
		if g.hand.count(g.hand[i]) != 1: return false
		if g.inspect_card(i,g.candles - 1).is_empty(): return false
	if not g.play(4,g.candles - 1) or not g.play(3,0) or g.play(2,0): return false
	var copy := Market.new()
	if not copy.restore(g.serialize()) or copy.used != [4,3] or copy.deltas != g.deltas: return false
	if not g.undo() or not g.undo() or g.deltas != tape: return false
	if not Market.Route.try_clear(g): return false
	# Different choices can remove a card, insure the next trade or bid on a
	# limited item. Prices alone are independent of all those decisions.
	var boards := []
	for path in 4:
		g.restart()
		if g.districts != lanes or g.original != tape: return false
		g.capital = 10000
		while g.phase == "trade":
			var before := g.day
			if not _shape(g) or g.hand.size() != 5: return false
			if path == 0: boards.append(g.original.duplicate())
			elif boards[before - 1] != g.original: return false
			if not Market.Route._trade(g): return false
			if g.phase != "reward": break
			var cash := g.capital
			if before % 4 == 1:
				if not g.needs_route() or g.pick(0) or g.reroll() or g.bounty(): return false
				if g.choose_route(2) or g.choose_route(-1): return false
				if not g.choose_route(path >> 1) or g.choose_route(0): return false
				if path < 2:
					if g.day != before+1 or g.capital != cash + int(g.DISTRICTS.vault_cash): return false
				else:
					if not g.exchanging() or g.rewards.size() != 3: return false
					var replacement := g.rewards[1]
					g.replace_slot = run_seed % 5
					var old := g.hand[g.replace_slot]
					var count := g.deck.size()
					if not g.pick(1) or not g.exchanged_last_night(): return false
					if g.capital != cash or old in g.deck or g.deck.size() != count or g.hand[0] != replacement: return false
			elif before % 4 == 2:
				if not g.needs_route() or not g.choose_route(path % 2): return false
				if g.route_log[-1] != (path >> 1) + (path % 2): return false
				var expected: String = lanes[g.act-1][g.route_log[-1]]
				seen[expected] = true
				var auction := expected == "auction"
				if auction != g.bidding() or g.rewards.size()!=3: return false
				if (g.rewards[2].kind == "relic") != auction: return false
				g.win_chain = 2
				if not g.reroll() or g.reroll() or (g.rewards[2].kind == "relic") != auction: return false
				if not g.pick(2) or g.service()!=expected: return false
				if auction and g.capital != cash - int(g.DISTRICTS.auction_price): return false
				if expected == "insurance" and g.preview(1,1).stop < 8 + int(g.DISTRICTS.insurance_buffer): return false
				if expected == "clearing" and g.margin_fee(0) != 8 - int(g.DISTRICTS.fee_discount): return false
				if expected == "wire":
					var offer := g._make_contract("")
					if not g.contract.is_empty():
						var base := 10 + 3*g.act
						for row: Array in Market.CONTRACTS:
							if row[0] == g.contract.id: base = row[3] + 3*(g.act-1)
						if offer.is_empty() or g.contract.reward != base + int(g.DISTRICTS.wire_bonus): return false
			else:
				if g.needs_route() or g.choose_route(1) or not g.pick(2) or g.service()!="": return false
		if g.phase!="won" or g.route_log.size() != 6: return false
	return true


func _legal_route_replay() -> void:
	var g := Market.new()
	var target := Market.new()
	_check(g._start_version(2026,1,8,6), "wide fork")
	for branch in 2:
		g.restart()
		_check(Market.Route._trade(g) and g.needs_route(), "fork before draft")
		for illegal: int in [16,17,26,30,32,39,80,94,95]:
			var save := g.serialize()
			save.moves.append(illegal)
			_check(not target.restore(save), "no skipped fork %d" % illegal)
		_check(target.restore(g.serialize()) and target.needs_route(), "resume pending route")
		_check(g.choose_route(branch), "enter branch")
		if branch==1:
			_check(target.restore(g.serialize()) and target.exchanging(), "resume exchange")
			g.replace_slot = 4
			_check(g.pick(2), "swap fifth card")
		_check(Market.Route._trade(g) and g.choose_route(1), "second node")
		_check(target.restore(g.serialize()) and target.rewards == g.rewards, "resume service")
		_check(g.pick(2), "service pick")
		_check(target.restore(JSON.parse_string(JSON.stringify(g.serialize()))), "JSON replay")
		for field in ["hand", "deck", "capital", "route_log", "districts", "contract", "relics", "deltas"]:
			_check(g.get(field)==target.get(field), "branch " + field)
		_check(g.preview(1,2) == target.preview(1,2), "service replay")


func _initialize() -> void:
	var old := Market.new()
	_check(old.restore({"version":4,"seed":"0","difficulty":1,"candles":5,"moves":[52,41,21]}), "v4 restore")
	_check(old.deck.size() == 5 and old.rewards.size() == 3 and old.rewards[2].kind == "relic", "v4 first relic")
	for i in 120:
		_check(_legacy_run(i, 5), "seed %d" % i)
	print("Standard · 5 candles: ", card_only.size(), "/120 all-card games. First seeds: ", card_only.slice(0,5))
	_check(card_only.size() >= 12 and card_only.size() <= 48, "card-only frequency")
	_check(featured.size() == 8 and calendars.size() >= 24, "varied calendars")
	for width in range(Market.MIN_CANDLES, Market.MAX_CANDLES + 1):
		_check(_legacy_run(1, width), "width %d" % width)
	_legal_route_replay()
	var visited := {}
	for seed_value in 18:
		_check(_routes(seed_value, 3 + seed_value % 6, visited), "v6 fork %d" % seed_value)
	_check(visited.size()==4, "insurance, wire, auction, clearing reached")
	print("V6 services: ", visited.keys())
	print("Calendars: ", calendars.size(), " · reward timings: ", featured.size(), " · failures: ", failures)
	quit(int(failures > 0))
