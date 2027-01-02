extends SceneTree
## Desktop oracle for mobile_rules.cjs. Uses a temporary output file.
const Market = preload("res://market.gd")
const Advice = preload("res://advice.gd")
var out: FileAccess


func _data() -> Dictionary:
	var rows: Dictionary = Market.new().get_script().get_script_constant_map()
	# H5 0.10 still speaks CB5. Exercise the production legacy replay path.
	for key in ["Route", "SERVICE_VERSION", "PILE_VERSION", "FOUR_MOVE", "ROUTE_VERSION", "ROUTE_MOVE", "HAND_SIZE", "SWAP_MOVE", "DISTRICT_RESERVE", "LEGACY_RESERVE"]:
		rows.erase(key)
	rows.TARGETS = rows.CLASSIC_TARGETS
	rows.erase("CLASSIC_TARGETS")
	rows.VERSION = 5
	rows.RESERVE_SEED = Market.LEGACY_RESERVE
	rows.DIFFICULTIES = Market.DIFFICULTIES
	rows.BOUNTY_COST = Market.BOUNTY_COST
	rows.BOUNTY_PRIZE = Market.BOUNTY_PRIZE
	rows._balance = Market._balance.duplicate(true)
	rows._balance.erase("districts")
	rows._balance.erase("piles")
	rows.ADVICE = {"BASICS": Advice.BASICS, "AUDITS": Advice.AUDITS, "BOUNTY": Advice.BOUNTY, "PAIRS": Advice.PAIRS}
	return rows


func _snapshot(g: RefCounted) -> Dictionary:
	var snapshot := {}
	for field in ["_patterns", "_relic_nights", "deck", "phase", "day", "act", "capital", "target", "boss", "rule", "deltas", "original", "hand", "used", "contract", "signed_contract", "win_chain", "streak", "rerolled", "bounty_active", "rewards", "last", "relics"]:
		snapshot[field] = g.get(field)
	snapshot.deal = str(g._deal_seed)
	snapshot.hint = {"x": g.opening_hint.x, "y": g.opening_hint.y}
	snapshot.save = g.serialize()
	if g.phase == "trade":
		snapshot.quotes = [g.preview(1, 1), g.preview(1, 2), g.preview(-1, 1), g.preview(-1, 2)]
	return snapshot


func _run(run_seed: int, level: int, width: int, exchange: bool) -> bool:
	var g := Market.new()
	if not g._start_version(run_seed, level, width, 5): return false
	out.store_line(JSON.stringify({"run": g.serialize(), "exchange": exchange}))
	while g.phase == "trade":
		out.store_line(JSON.stringify(_snapshot(g)))
		if not Market.Route._trade(g): return false
		out.store_line(JSON.stringify(_snapshot(g)))
		if g.phase != "reward": break
		if exchange and g.can_reroll():
			if not (g.bounty() if g.day % 4 == 2 else g.reroll()): return false
			out.store_line(JSON.stringify(_snapshot(g)))
		if not g.pick(2 if g.day <= g.MAX_RELICS and g.rewards[2].kind == "relic" else 0): return false
	return exchange or g.phase == "won"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("Run with node tests/mobile_rules.cjs")
		quit(1)
		return
	out = FileAccess.open(args[0], FileAccess.WRITE)
	out.store_line(JSON.stringify(_data()))
	for width in range(Market.MIN_CANDLES, Market.MAX_CANDLES + 1):
		for level in Market.DIFFICULTIES.size():
			for run_seed in [20270101, 2026, 9223372036854775807, -9223372036854775807]:
				if not _run(run_seed, level, width, run_seed == 2026):
					quit(1)
					return
	out.close()
	quit()
