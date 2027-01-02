extends RefCounted

## Construct one legal witness on a disposable market. No forecast is credited
## to the account. Only play, sign, settle and pick can advance this run.
static func _consider(g: RefCounted, tape: Array, move: Vector2i, best: Dictionary) -> void:
	for side: int in [1, -1]:
		for stake: int in g.stakes():
			var q: Dictionary = g.preview_deltas(tape, side, stake, move.x)
			if best.is_empty() or q.pnl > best.pnl:
				best.pnl = q.pnl
				best.side = side
				best.stake = stake
				best.move = move


static func _best_edit(g: RefCounted) -> Dictionary:
	var best := {}
	_consider(g, g.deltas, Vector2i(-1, -1), best)
	for card in g.hand.size():
		if card in g.used: continue
		for slot in g.candles:
			var tape: Array = g.inspect_card(card, slot)
			if not tape.is_empty():
				_consider(g, tape, Vector2i(card, slot), best)
	return best


static func _trade(g: RefCounted) -> bool:
	# Follow the first-night tutorial, so taking its suggestions leaves a win.
	if g.day == 1:
		var first: Vector2i = g.opening_hint
		if not g.play(first.x, first.y): return false
		var second: Vector2i = g.bell_follow_up(1, 1)
		if not g.play(second.x, second.y): return false
		var stake := 2 if g.preview(1, 2).pnl > g.preview(1, 1).pnl else 1
		return g.settle(1, stake).bell_bonus == g.BELL_PRIZE
	# Compare two successive improvements against signing a one-card deal.
	var moves: Array[Vector2i] = []
	var order := {}
	for step in g.play_limit():
		order = _best_edit(g)
		var move: Vector2i = order.move
		if move.x < 0: break
		if not g.play(move.x, move.y): return false
		moves.append(move)
	if not g.contract.is_empty():
		for move in moves:
			if not g.undo(): return false
		if not g.toggle_contract(): return false
		var deal := _best_edit(g)
		if deal.pnl > order.pnl:
			order = deal
			moves.clear()
			if deal.move.x >= 0: moves.append(deal.move)
		elif not g.toggle_contract():
			return false
		for move in moves:
			if not g.play(move.x, move.y): return false
	var result: Dictionary = g.settle(order.side, order.stake)
	return not result.is_empty() and result.pnl == order.pnl


static func try_clear(g: RefCounted) -> bool:
	# Prefer recurring bonuses early and guaranteed cash later. This heuristic
	# may reject a winnable seed. A successful run is a complete proof.
	while g.phase == "trade":
		if not _trade(g): return false
		if g.phase != "reward": break
		if g.needs_route():
			# Bank the guaranteed $8 and prefer a stronger deal when reachable.
			var choice := 0
			if g.day % 4 == 2:
				var wire: int = g.districts[g.act - 1].find("wire")
				choice = maxi(0, g.route_lanes().find(wire))
			if not g.choose_route(choice): return false
			if g.phase == "trade": continue
		var slot := 0
		if g.day <= g.MAX_RELICS and g.rewards[2].kind == "relic":
			slot = 2
		if not g.pick(slot): return false
	return g.phase == "won" and g.day == g.LAST_DAY
