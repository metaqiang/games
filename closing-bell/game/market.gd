extends RefCounted

## The midnight exchange. No scene tree, input, persistence or rendering.
## Day, act and monetary amounts are integers. Indices are zero-based.
const Route = preload("res://route.gd")
const VERSION := 9
const DRAW_VERSION := 9
const SERVICE_VERSION := 8
const PILE_VERSION := 7
const ROUTE_VERSION := 6
const HAND_SIZE := 5
const ROUTE_MOVE := 24 # 24–26 encode a local choice, never an absolute lane
const FOUR_MOVE := 27 # separate long and short codes outside the v1–6 ranges
const SWAP_MOVE := 80 # 80–94 encode a slot in the hand and the new draft card
const MIN_CANDLES := 3 # the first/last three contracts
const MAX_CANDLES := 8 # 100 px per target on the chart
const DEFAULT_CANDLES := 5
const EASY := 0
const STANDARD := 1
const CHALLENGE := 2
const PLAY_BASE := 40 # keep trade targets separate from all non-card commands
const MAX_DEALS := 8
# Verified at every width on the highest difficulty, and checked again if used.
const DISTRICT_RESERVE := 49
const DRAW_RESERVE := 32
const LEGACY_RESERVE := 1
const OPENING_ATTEMPTS := 96
static var _balance: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/balance_config.json"))
static var DISTRICTS: Dictionary = _balance.districts
static var DIFFICULTIES: Array = _balance.difficulties
static var BOUNTY_COST := int(_balance.bounty.cost)
static var BOUNTY_PRIZE := int(_balance.bounty.prize)
static var RESERVE_SEED := int(_balance.piles.reserve_seed)
static var OPENING_SIZE := int(_balance.piles.opening_size)
static var UPGRADE_BONUS := int(_balance.piles.upgrade_bonus)
static var FOUR := int(_balance.piles.fourfold.stake)
const INITIAL := 100
const CARD_CASH := 14
const LEGACY_TARGETS: Array[int] = [200, 370, 600]
const CLASSIC_TARGETS: Array[int] = [175, 350, 600]
static var TARGETS: Array[int] = targets_for(STANDARD, DEFAULT_CANDLES)
const STOP: Array[int] = [8, 3]
const MARGIN_FEE := 8
const STREAK_FEE := 10
const MAX_RELICS := 5
const MAX_PLAYS := 2
const LAST_DAY := 12
const REROLL_COST := 2
const REROLL_MOVE := 16
const BOUNTY_MOVE := 17
const MAX_MOVES := LAST_DAY * (MAX_PLAYS + 2) - 1
const MAX_REROLLS := floori(float(LAST_DAY - 1) / REROLL_COST)
const OPENING: Array[int] = [-4, 3, 2, -2, 4]
const BELL_FIRST := 11
const BELL_FINAL := 15
const BELL_PRIZE := 6
const BOSS_NAMES := ["单边市", "熔断夜", "锯齿盘"]
const BOSS_RULES := ["每押错一根扣 $5", "每根幅度超过 6 扣 $9", "相邻两根反向 +$8，同向 −$8"]

# V1–4 keep all five. V5 starts with three draws, V6 with five,
# and V7 keeps the two unshown cards in the draw pile.
const STARTER_COUNT := 5
const CARDS := [
	["flip", "翻面", "把涨变跌，把跌变涨"],
	["double", "加码", "这根涨跌幅翻倍，最多 9"],
	["echo", "复写", "把这根复制到右边一根"],
	["follow", "跟风", "让左右两根跟这根同涨同跌"],
	["pivot", "拐点", "从这根起，涨跌全部反过来"],
	["mirror", "镜像", "幅度比这根小的都反转涨跌"],
	["limit", "封板", "这根幅度变 9，右边翻面"],
	["rally", "放量", "和这根同涨或同跌的\n幅度都加 2"],
	["absorb", "并购", "这根加上右边一根的幅度\n右边那根幅度降至 1"],
	["invert", "倒签", "这根翻面后复制给右边一根"],
	["front", "抢跑", "移到最前，幅度加 4"],
	["spread", "传染", "把这根复制给左右两根"],
	["pair", "双押", "这根和右边一根都翻倍"],
	["damp", "风控", "和这根反向的幅度都变 1"],
	["ends", "包抄", "把这根复制到开头和末尾"],
	["twins", "对敲", "这根和左边一根一起翻面\n两根幅度各加 3"],
	["fix", "定盘", "这根和右边一根幅度变 6\n都跟这根同涨同跌"]
]
const RELICS := [
	["buffer", "气囊", "强平线再放宽 2 点"],
	["rebate", "回扣", "押双倍少交 $5 手续费"],
	["dividend", "股息", "押单倍多赚 $10"],
	["bull", "牛角", "押涨多赚 $6"],
	["bear", "熊爪", "押跌多赚 $6"],
	["swing", "摆锤", "每次由涨转跌或由跌转涨\n多赚 $3"],
	["bookend", "回环", "首尾涨跌和幅度都相同\n多赚 $10"],
	["ceiling", "天台", "幅度为 9 的每根赚 $4"],
	["wave", "潮头", "全部同涨或同跌赚 $10"],
	["match", "双生", "相邻幅度相同，每对赚 $4"],
	["rebound", "回潮", "押错第一根，押对最后一根\n多赚 $10"],
	["watch", "怀表", "只出一张牌多赚 $7"]
]

# An offered deal must be a change from the current tape, reachable with one
# card. Signing costs the other action. The amount rises on later nights.
const CONTRACTS := [
	["saw", "拉锯", "每根涨跌交替", 16],
	["rush", "抢先", "前三根全涨或全跌", 10],
	["finish", "尾盘", "后三根全涨或全跌", 10],
	["peak", "孤峰", "恰好一根幅度为 9", 12],
	["equal", "回声", "首尾涨跌和幅度都相同", 13],
	["opposite", "对手", "首尾幅度相同，方向相反", 17],
	["run", "一边倒", "全部同涨或同跌", 9],
	["balance", "窄门", "合计为 −3 到 +3（含）", 22],
	["turn", "回头", "涨跌方向恰好变两次", 13],
	["twice", "双响", "幅度达到 7 或以上的恰好两根", 14],
	["tiny", "针眼", "恰好一根幅度为 1", 13],
	["twins", "双影", "有相邻两根数值完全相同", 12],
	["fade", "退潮", "最后三根幅度逐根减小", 15],
	["rise", "潮汐", "前三根幅度逐根变大", 15]
]

var difficulty := STANDARD
var candles := DEFAULT_CANDLES
var opening_hint := Vector2i(-1, -1)
var _deal_seed: int
var _version := VERSION
var _relic_nights: Array[int] = []
var _patterns: Array[String] = []
# The service order is generated before the first draw. Routes are replayed,
# never read as a mutable balance, a paid flag or an inventory from the save.
var districts: Array[Array] = []
var route_log: Array[int] = []
var route_cursor := -1 # transient UI focus, neither committed nor serialized
var replace_slot := 0
var legacy := false
var bells := true
var goals: Array[int] = TARGETS.duplicate()
var contract: Dictionary = {}
var signed_contract := false
var phase: String = ""
var streak: int
var win_chain := 0
var rerolled := false
var bounty_active := false
var run_seed: int
var day: int
var act: int
var capital: int
var target: int
var boss: String
var rule: String
var deltas: Array[int] = []
var original: Array[int] = []
var deck: Array[Dictionary] = []
var hand: Array[Dictionary] = []
# The deck is the complete collection. These three disjoint piles share
# the card objects so an upgrade follows its card through every shuffle.
var draw_pile: Array[Dictionary] = []
var discard_pile: Array[Dictionary] = []
var fresh_slot := -1
var _upgraded: Dictionary = {}
var relics: Array[Dictionary] = []
var rewards: Array[Dictionary] = []
var used: Array[int] = []
var played_cards: Array[Dictionary] = []
var last: Dictionary = {}

var _moves: Array[int] = []
var _snapshots: Array[Array] = []
var _play_history: Array[Dictionary] = []
var _owned: Dictionary = {}
var _rng := RandomNumberGenerator.new()


static func targets_for(level: int, count: int, version := VERSION) -> Array[int]:
	var rules := DISTRICTS if version >= ROUTE_VERSION else _balance
	var targets: Array[int] = []
	for i in 3:
		var base := int(rules.audit_targets[level][i])
		targets.append(base + (count - DEFAULT_CANDLES) * int(rules.per_extra_candle[i]))
	return targets


# Godot decodes JSON numbers as floats. Accept only exact integers in range.
static func _in_range(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and value >= low and value <= high and value == int(value)


static func valid_setup(level: Variant, count: Variant) -> bool:
	return _in_range(level, 0, DIFFICULTIES.size() - 1) and _in_range(count, MIN_CANDLES, MAX_CANDLES)


func start(seed_value: int, level := STANDARD, count := DEFAULT_CANDLES) -> bool:
	return _start_version(seed_value, level, count, VERSION)


func _start_version(seed_value: int, level: int, count: int, version: int) -> bool:
	if not valid_setup(level, count): return false
	var trial: RefCounted = get_script().new()
	# A rejected deal must never advance the live RNG or mutate an existing save.
	var seeds := RandomNumberGenerator.new()
	seeds.seed = seed_value
	for attempt in MAX_DEALS + 1:
		var deal := seed_value if attempt == 0 else seeds.randi()
		if attempt == MAX_DEALS:
			deal = DISTRICT_RESERVE if version >= ROUTE_VERSION else LEGACY_RESERVE
			if version >= DRAW_VERSION: deal = DRAW_RESERVE
			elif version >= PILE_VERSION: deal = RESERVE_SEED
		trial._begin(seed_value, version, level, count, deal)
		if trial.opening_hint.x >= 0 and Route.try_clear(trial):
			_begin(seed_value, version, level, count, deal)
			return true
	return false


func start_classic(seed_value: int, legacy_rules := false, with_bells := true) -> void:
	_begin(seed_value, 1 if legacy_rules else (3 if with_bells else 2), STANDARD, DEFAULT_CANDLES, seed_value)


func setup_label() -> String:
	var label: String = DIFFICULTIES[difficulty] if _version >= 4 else "旧版"
	return "%s · %d 根 K 线" % [label, candles]


func restart() -> void:
	_begin(run_seed, _version, difficulty, candles, _deal_seed)


func _begin(seed_value: int, version: int, level: int, count: int, deal: int) -> void:
	_version = version
	difficulty = level
	candles = count
	legacy = version == 1
	bells = version >= 3
	goals = targets_for(level, count, version) if version >= 4 else (LEGACY_TARGETS if legacy else CLASSIC_TARGETS).duplicate()
	run_seed = seed_value
	_deal_seed = deal
	opening_hint = Vector2i(-1, -1)
	contract = {}
	capital = INITIAL
	streak = 0
	win_chain = 0
	bounty_active = false
	day = 1
	_moves.clear()
	_owned.clear()
	played_cards.clear()
	_play_history.clear()
	deck.clear()
	draw_pile.clear()
	discard_pile.clear()
	_upgraded.clear()
	relics.clear()
	last = {}
	_schedule()
	if has_routes():
		for row: Array in CARDS:
			if row[0] in DISTRICTS.open_pool: _acquire(_item(row, "card"))
		if has_piles():
			# Keep flip for the opening lesson, sample the rest without
			# replacement. The reserve and the first hand use the same deck.
			_rng.seed = _deal_seed
			while deck.size() > OPENING_SIZE:
				var excluded: Dictionary = deck.pop_at(_rng.randi_range(1, deck.size()-1))
				_owned.erase(excluded.id)
	else:
		for i in STARTER_COUNT:
			_acquire(_item(CARDS[i], "card"))
	_open_day()
	if _version >= 5 and not has_piles():
		# The visible opening hand is the starting deck. Three fork nights in
		# v6 are cash or exchange-only, so even a full card run leaves at
		# least five unowned cards available at the final draft.
		deck.clear()
		_owned.clear()
		for card in hand: _acquire(card)


func _schedule() -> void:
	_relic_nights.clear()
	_patterns.clear()
	route_log.clear()
	districts.clear()
	if _version < 5: return
	# Isolate the table calendar from price, hand and reroll RNG streams.
	var schedule := RandomNumberGenerator.new()
	schedule.seed = _deal_seed ^ 0x2d872
	var cfg: Dictionary = _balance.season
	if schedule.randi_range(0, int(cfg.card_only_interval) - 1) != 0:
		for window: Array in cfg.collectible_windows:
			_relic_nights.append(schedule.randi_range(int(window[0]), int(window[1])))
	for chapter: Array in cfg.patterns:
		var pool := chapter.duplicate()
		while not pool.is_empty():
			_patterns.append(pool.pop_at(schedule.randi_range(0, pool.size() - 1)))
		_patterns.append("free") # audit
	if has_routes():
		var has_auctions := not _relic_nights.is_empty()
		_relic_nights.clear()
		for chapter in 3:
			if _version >= SERVICE_VERSION:
				districts.append(["insurance", "wire", "clearing", "auction"])
				_relic_nights.append(chapter * 4 + 2)
				continue
			# CB6/7 saves reconstruct the exact three services from their seed.
			var lanes: Array = ["insurance", "wire", "auction" if has_auctions else "clearing"]
			if has_auctions: _relic_nights.append(chapter * 4 + 2)
			# The first district teaches the fork. Later ones vary which
			# branch has access to each service without changing price tapes.
			if chapter > 0:
				for i in [2, 1]:
					var j := schedule.randi_range(0, i)
					var tmp: String = lanes[i]
					lanes[i] = lanes[j]
					lanes[j] = tmp
			districts.append(lanes)


func _shape_tape(tape: Array[int]) -> void:
	# These are visible geometric relationships, never hidden scoring rules.
	# Set signs and symmetric values before the hand and contract are dealt.
	var first := signi(tape.front())
	match _patterns[day - 1]:
		"runs":
			for i in candles:
				tape[i] = absi(tape[i]) * (first if i * 2 < candles else -first)
		"pairs":
			for i in range(1, candles, 2):
				tape[i] = -tape[i - 1]
		"mirror":
			for i in (candles >> 1):
				tape[-i - 1] = -tape[i]
		"alternating":
			for i in candles:
				tape[i] = absi(tape[i]) * (first if i % 2 == 0 else -first)


func _item(row: Array, kind: String) -> Dictionary:
	var item := {"id": row[0], "name": row[1], "desc": row[2], "kind": kind}
	if kind == "card" and _upgraded.has(row[0]): item.upgraded = true
	if has_piles() and row[0] == "rebate": item.desc = "押双倍或四倍少交 $5 手续费"
	if draws_on_play() and kind == "card":
		if row[0] == "double":
			item.desc = "幅度翻倍再加 2，最多 9"
			item.rule_text = "幅度翻倍再加 2，最多 9"
		elif row[0] == "twins":
			item.desc = "和左边一起翻面\n幅度各加 2"
			item.rule_text = "和左边一起翻面\n幅度各加 2"
	return item


func _acquire(item: Dictionary) -> void:
	_owned[item.id] = true
	if item.kind == "card":
		deck.append(item)
	else:
		relics.append(item)


func _draw(pool: Array[Dictionary]) -> Dictionary:
	return pool.pop_at(_rng.randi_range(0, pool.size() - 1))


func _shuffle(cards: Array[Dictionary]) -> void:
	# Use this run's RNG, not the process-wide random stream of Array.shuffle.
	for i in range(cards.size()-1, 0, -1):
		var j := _rng.randi_range(0, i)
		var card := cards[i]
		cards[i] = cards[j]
		cards[j] = card


func _deal_hand(next_card: Dictionary) -> void:
	if not next_card.is_empty():
		# An upgraded card can be in either pile. A new card is in neither.
		draw_pile.erase(next_card)
		discard_pile.erase(next_card)
		hand.append(next_card)
	while hand.size() < hand_size():
		if draw_pile.is_empty():
			draw_pile.assign(discard_pile)
			discard_pile.clear()
			_shuffle(draw_pile)
		hand.append(draw_pile.pop_front())
	_shuffle(hand)
	fresh_slot = hand.find(next_card)


func _roll_tape() -> Array[int]:
	# Distribute both directions evenly, randomising the extra sign for odd
	# widths. At five this consumes precisely the v1–v3 random sequence.
	var signs: Array[int] = []
	for i in (candles >> 1): signs.append(1)
	for i in (candles >> 1): signs.append(-1)
	if candles % 2: signs.append(1 if _rng.randi_range(0, 1) else -1)
	var tape: Array[int] = []
	while not signs.is_empty():
		var direction: int = signs.pop_at(_rng.randi_range(0, signs.size() - 1))
		tape.append(direction * _rng.randi_range(act, act + 5))
	if _version >= 5: _shape_tape(tape)
	return tape


# Share the same second move between the generator, the desk hint and the
# trial account. After a different first move, search the actual remaining hand.
func bell_follow_up(side: int, stake: int, selected := -1) -> Vector2i:
	if day == 1 and bells and plays() == 1:
		var order := [1, 2, 0] if selected < 0 else [selected]
		if has_routes() and selected < 0: order = range(hand.size())
		for card: int in order:
			if card in used: continue
			for j in range(candles - 1, -1, -1):
				var tape := inspect_card(card, j)
				if _close(tape) == BELL_FINAL and preview_deltas(tape, side, stake).bell_bonus > 0:
					return Vector2i(card, j)
	return Vector2i(-1, -1)


func _find_bells() -> Vector2i:
	if _close(deltas) >= BELL_FIRST or preview(1, 1).liquidated: return Vector2i(-1, -1)
	for first in hand.size():
		for i in candles:
			var tape := inspect_card(first, i)
			if _close(tape) != BELL_FIRST or preview_deltas(tape, 1, 1).liquidated: continue
			play(first, i)
			var finish := bell_follow_up(1, 1)
			undo()
			if finish.x >= 0: return Vector2i(first, i)
	return Vector2i(-1, -1)


func _opening() -> void:
	for attempt in OPENING_ATTEMPTS:
		deltas = _roll_tape()
		var pool := deck.duplicate()
		hand.clear()
		if has_routes():
			# Always include the elementary reversal for the first lesson.
			hand.append(pool.pop_front())
		while hand.size() < hand_size(): hand.append(_draw(pool))
		if has_piles():
			_shuffle(hand)
			draw_pile.assign(pool)
			_shuffle(draw_pile)
		opening_hint = _find_bells()
		if opening_hint.x >= 0:
			return
		draw_pile.clear()


func _open_day(next_card: Dictionary = {}) -> void:
	phase = "trade"
	route_cursor = -1
	replace_slot = 0
	rerolled = false
	act = ceili(day / 4.0)
	target = goals[act - 1]
	boss = BOSS_NAMES[act - 1] if day % 4 == 0 else ""
	rule = BOSS_RULES[act - 1] if not boss.is_empty() else ""
	used.clear()
	played_cards.clear()
	_snapshots.clear()
	_play_history.clear()
	if has_piles() and day > 1:
		for card in hand:
			if _owned.has(card.id): discard_pile.append(card)
	fresh_slot = -1
	hand.clear()
	rewards.clear()
	# Re-seeding before rolling prices decouples the market from deck choices.
	_rng.seed = _deal_seed ^ (day * 0x9e3779b9)
	signed_contract = false
	if day == 1 and _version >= 4:
		_opening()
	elif day == 1:
		deltas = OPENING.duplicate()
		hand.assign(deck.slice(0, 3))
	elif has_piles():
		deltas = _roll_tape()
		_deal_hand(next_card)
	else:
		deltas = _roll_tape()
		var pool := deck.duplicate()
		if not next_card.is_empty():
			hand.append(next_card)
			fresh_slot = 0
			pool.erase(next_card)
		while hand.size() < hand_size():
			hand.append(_draw(pool))
	original = deltas.duplicate()
	var previous: String = contract.get("id", "")
	contract = {}
	if not legacy and day > 1:
		contract = _make_contract(previous)
		if not contract.is_empty() and service() == "wire":
			contract.reward += int(DISTRICTS.wire_bonus)
	if bounty_active and contract.is_empty():
		win_chain += BOUNTY_COST
		bounty_active = false


func has_routes() -> bool:
	return _version >= ROUTE_VERSION


func has_piles() -> bool:
	return _version >= PILE_VERSION


func draws_on_play() -> bool:
	return _version >= DRAW_VERSION


func allows_undo() -> bool:
	return not draws_on_play()


func plays() -> int:
	return played_cards.size()


func has_played() -> bool:
	return not played_cards.is_empty()


func stakes() -> Array[int]:
	var options: Array[int] = [1, 2]
	if has_piles(): options.append(FOUR)
	return options


func hand_size() -> int:
	return HAND_SIZE if has_routes() else 3


func needs_route() -> bool:
	return has_routes() and phase == "reward" and day % 4 in [1, 2] and route_log.size() == (act - 1) * 2 + day % 4 - 1


func exchanging() -> bool:
	return has_routes() and phase == "reward" and day % 4 == 1 and route_log.size() == act*2-1 and route_log[-1] == 1


func upgrading() -> bool:
	return has_piles() and phase == "reward" and day % 4 == 1 and route_log.size() == act*2-1 and route_log[-1] == 2


func upgraded_last_night() -> bool:
	return has_piles() and day % 4 == 2 and route_log.size() >= act * 2 - 1 and route_log[act * 2 - 2] == 2


func exchanged_last_night() -> bool:
	return has_routes() and day % 4 == 2 and route_log.size() >= act * 2 - 1 and route_log[act * 2 - 2] == 1


func service() -> String:
	# Apply the effect to the next trade only, never to another chapter.
	if not has_routes() or day % 4 != 3 or route_log.size() < act * 2: return ""
	return districts[act - 1][route_log[act * 2 - 1]]


func bidding() -> bool:
	return has_routes() and phase == "reward" and day % 4 == 2 and not needs_route() and districts[act - 1][route_log[-1]] == "auction"


func service_columns(index: int) -> Array[int]:
	if not has_routes() or index < 0 or index >= (3 if has_piles() else 2): return []
	# Old press moves were local ordinals for the two outside stations.
	if _version == PILE_VERSION and index == 2: return [0, 2]
	return [index, index + 1]


func route_lanes() -> Array[int]:
	if not needs_route(): return []
	if day % 4 == 2: return service_columns(route_log[-1])
	if has_piles(): return [0, 1, 2]
	return [0, 1]


func choose_route(index: int) -> bool:
	var choices := route_lanes()
	if index < 0 or index >= choices.size(): return false
	var first := day % 4 == 1
	var lane := choices[index]
	route_log.append(lane)
	_moves.append(ROUTE_MOVE + index)
	route_cursor = -1
	if first and lane == 0:
		capital += int(DISTRICTS.vault_cash)
		day += 1
		_open_day()
	else:
		_offer()
	return true


func play_limit() -> int:
	return MAX_PLAYS - int(signed_contract)


func toggle_contract() -> bool:
	if phase != "trade" or has_played() or contract.is_empty():
		return false
	signed_contract = not signed_contract
	if signed_contract:
		_moves.append(15)
	else:
		_moves.pop_back()
	return true


func _close(v: Array) -> int:
	var total := 0
	for value: int in v: total += value
	return total


func _fits(id: String, v: Array) -> bool:
	match id:
		"saw", "run", "turn":
			var turns := 0
			for i in range(1, v.size()):
				if v[i] * v[i - 1] < 0: turns += 1
			if id == "saw": return turns == v.size() - 1
			if id == "run": return turns == 0
			return turns == 2
		"rush": return v[0] * v[1] > 0 and v[1] * v[2] > 0
		"finish": return v[-3] * v[-2] > 0 and v[-2] * v[-1] > 0
		"peak": return v.count(9) + v.count(-9) == 1
		"equal": return v[0] == v[-1]
		"opposite": return v[0] == -v[-1]
		"balance": return absi(_close(v)) <= 3
		"twice":
			var big := 0
			for delta: int in v:
				if absi(delta) >= 7: big += 1
			return big == 2
		"tiny": return v.count(1) + v.count(-1) == 1
		"twins":
			for i in range(1, v.size()):
				if v[i] == v[i - 1]: return true
		"fade": return absi(v[-3]) > absi(v[-2]) and absi(v[-2]) > absi(v[-1])
		"rise": return absi(v[0]) < absi(v[1]) and absi(v[1]) < absi(v[2])
		"pin": return v[contract.at] == contract.value
	return false


func _make_contract(previous: String) -> Dictionary:
	# Never advance the price/draft PRNG to choose contracts.
	var random := RandomNumberGenerator.new()
	random.seed = _deal_seed ^ (day * 0x4d31a)
	var options: Array[Array] = []
	for card in hand.size():
		for i in candles:
			var tape := inspect_card(card, i)
			if tape == original:
				continue
			# Either side surviving on single stake suffices.
			if not preview_deltas(tape, 1, 1).liquidated or not preview_deltas(tape, -1, 1).liquidated:
				options.append(tape)
	if options.is_empty():
		return {}
	var candidates: Array = []
	var repeat: Array = []
	for row: Array in CONTRACTS:
		if _fits(row[0], original): continue
		for tape: Array in options:
			if _fits(row[0], tape):
				if row[0] == previous:
					repeat = row
				else:
					candidates.append(row)
				break
	if candidates.is_empty() and not repeat.is_empty():
		candidates.append(repeat)
	var penalty := 4 + 2 * act
	if not candidates.is_empty():
		var row: Array = candidates[random.randi_range(0, candidates.size() - 1)]
		return {"id": row[0], "name": row[1], "rule": row[2], "reward": row[3] + 3 * (act - 1), "penalty": penalty}
	# Unusual tapes may only admit a specific change in one card.
	var tape: Array = options[random.randi_range(0, options.size() - 1)]
	var at := 0
	while tape[at] == original[at]:
		at += 1
	return {"id": "pin", "name": "定点", "rule": "把第 %d 根变成 %+d" % [at + 1, tape[at]],
			"reward": 10 + 3 * act, "penalty": penalty, "at": at, "value": tape[at]}


func _draft(rows: Array, kind: String, count: int, previous: Array[Dictionary]) -> void:
	var pool: Array[Dictionary] = []
	var repeats: Array[Dictionary] = []
	for row: Array in rows:
		if _owned.has(row[0]): continue
		var item := _item(row, kind)
		if item in previous:
			repeats.append(item)
		else:
			pool.append(item)
	_fill_offer(pool, repeats, count)


func _fill_offer(pool: Array[Dictionary], repeats: Array[Dictionary], count: int) -> void:
	# Late drafts may have fewer unseen cards than slots. Exhaust unseen ones first.
	for i in count:
		rewards.append(_draw(repeats if pool.is_empty() else pool))


func _offer(previous: Array[Dictionary] = []) -> void:
	rewards = []
	if upgrading():
		var options: Array[Dictionary] = []
		var repeats: Array[Dictionary] = []
		for card in deck:
			if card.get("upgraded", false): continue
			if card in previous: repeats.append(card)
			else: options.append(card)
		_fill_offer(options, repeats, 3)
		return
	var offered := bidding() and capital > int(DISTRICTS.auction_price) if has_routes() else (_version < 5 or day in _relic_nights)
	if relics.size() < MAX_RELICS and offered:
		_draft(CARDS, "card", 2, previous)
		_draft(RELICS, "relic", 1, previous)
	else:
		_draft(CARDS, "card", 3, previous)


func can_reroll() -> bool:
	# On an all-card run the final three cards can be the entire remainder.
	# Don't spend win points to present exactly the same options in a new order.
	if has_piles() and not upgrading() and CARDS.size() - deck.size() <= rewards.size():
		return false
	return bells and phase == "reward" and not needs_route() and not rerolled and not bounty_active and win_chain >= REROLL_COST


func supports_bounty() -> bool:
	return _version >= 4


func can_bounty() -> bool:
	return supports_bounty() and phase == "reward" and not needs_route() and not rerolled and not bounty_active and win_chain >= BOUNTY_COST


func bounty() -> bool:
	if not can_bounty(): return false
	win_chain -= BOUNTY_COST
	bounty_active = true
	_moves.append(BOUNTY_MOVE)
	return true


func reroll() -> bool:
	if not can_reroll(): return false
	_offer(rewards)
	win_chain -= REROLL_COST
	rerolled = true
	_moves.append(REROLL_MOVE)
	return true


func _grow(value: int, amount: int) -> int:
	return signi(value) * mini(9, absi(value) + amount)


func inspect_card(card: int, candle: int) -> Array[int]:
	if phase != "trade" or card < 0 or card >= hand.size() or candle < 0 or candle >= candles:
		return []
	if card in used or plays() >= play_limit():
		return []
	return effect_on(deltas,card,candle)


# Indices of candles structurally targeted by playing `card` on `candle`.
# Used to highlight the card's scope without spoiling post-play numbers or P&L.
func affected_candles(card: int, candle: int) -> Array[int]:
	if phase != "trade" or card < 0 or card >= hand.size() or candle < 0 or candle >= candles:
		return []
	if card in used or plays() >= play_limit():
		return []
	var left := posmod(candle - 1, candles)
	var right := (candle + 1) % candles
	var value := deltas[candle]
	var direction := signi(value)
	var raw: Array[int] = [candle]
	match hand[card].id:
		"flip", "double":
			pass
		"echo", "limit", "absorb", "invert", "pair", "fix":
			raw.append(right)
		"twins":
			raw.append(left)
		"follow", "spread":
			raw.append(left)
			raw.append(right)
		"pivot":
			for i in range(candle, candles): raw.append(i)
		"front":
			for i in range(0, candle + 1): raw.append(i)
		"ends":
			raw.append(0)
			raw.append(candles - 1)
		"mirror":
			for i in candles:
				if absi(deltas[i]) < absi(value): raw.append(i)
		"rally":
			for i in candles:
				if signi(deltas[i]) == direction: raw.append(i)
		"damp":
			for i in candles:
				if signi(deltas[i]) != direction: raw.append(i)
	var unique: Array[int] = []
	for idx in raw:
		if not unique.has(idx): unique.append(idx)
	unique.sort()
	return unique


# Pure transformation shared by the legal move and the display's night envelope.
# This never consumes a play, writes a snapshot, or advances the run RNG.
func effect_on(source: Array[int], card: int, candle: int) -> Array[int]:
	var result := source.duplicate()
	var value := source[candle]
	var direction := signi(value)
	var left := posmod(candle - 1, candles)
	var right := (candle + 1) % candles
	match hand[card].id:
		"flip":
			result[candle] = -value
		"double":
			result[candle] = _grow(value, absi(value) + (2 if draws_on_play() else 0))
		"echo":
			result[right] = value
		"follow":
			result[left] = direction * absi(source[left])
			result[right] = direction * absi(source[right])
		"pivot":
			for i in range(candle, candles):
				result[i] = -source[i]
		"mirror":
			for i in candles:
				if absi(source[i]) < absi(value):
					result[i] = -source[i]
		"limit":
			result[candle] = direction * 9
			result[right] = -source[right]
		"rally":
			for i in candles:
				if signi(source[i]) == direction:
					result[i] = _grow(source[i], 2)
		"absorb":
			result[candle] = _grow(value, absi(source[right]))
			result[right] = signi(source[right])
		"invert":
			result[candle] = -value
			result[right] = -value
		"front":
			result.remove_at(candle)
			result.push_front(_grow(value, 4))
		"spread":
			result[left] = value
			result[right] = value
		"pair":
			result[candle] = _grow(value, absi(value))
			result[right] = _grow(source[right], absi(source[right]))
		"damp":
			for i in candles:
				if signi(source[i]) != direction:
					result[i] = -direction
		"ends":
			result[0] = value
			result[-1] = value
		"twins":
			var boost := 2 if draws_on_play() else 3
			result[candle] = _grow(-value, boost)
			result[left] = _grow(-source[left], boost)
		"fix":
			result[candle] = direction * 6
			result[right] = direction * 6
		_:
			return []
	return result


func play(card: int, candle: int) -> bool:
	var next := inspect_card(card, candle)
	if next.is_empty():
		return false
	var spent: Dictionary = hand[card]
	var record := {
		"slot": card, "spent": spent, "drew": false,
		"prev_draw": draw_pile.duplicate(), "prev_discard": discard_pile.duplicate(),
		"prev_fresh": fresh_slot, "rng_state": _rng.state
	}
	_snapshots.append(deltas)
	_play_history.append(record)
	deltas = next
	played_cards.append(spent)
	_moves.append((PLAY_BASE if _version >= 4 else 0) + card * candles + candle)
	if draws_on_play():
		# Balatro-style mid-night refill: if another play remains tonight,
		# discard the played card and draw a fresh card into the vacated slot.
		if played_cards.size() < play_limit():
			if draw_pile.is_empty() and not discard_pile.is_empty():
				draw_pile.assign(discard_pile)
				discard_pile.clear()
				_shuffle(draw_pile)
			if not draw_pile.is_empty():
				hand[card] = draw_pile.pop_front()
				discard_pile.append(spent)
				fresh_slot = card
				record.drew = true
			else:
				used.append(card)
		else:
			used.append(card)
	else:
		used.append(card)
	return true


func undo() -> bool:
	if phase != "trade" or not has_played():
		return false
	var record: Dictionary = _play_history.pop_back()
	deltas = _snapshots.pop_back()
	played_cards.pop_back()
	_moves.pop_back()
	if draws_on_play():
		hand[record.slot] = record.spent
		draw_pile.assign(record.prev_draw)
		discard_pile.assign(record.prev_discard)
		fresh_slot = record.prev_fresh
		_rng.state = record.rng_state
		if not record.drew:
			used.pop_back()
	else:
		used.pop_back()
	return true


func margin_fee(repeats: int, stake := 2) -> int:
	var discount := int(DISTRICTS.fee_discount) if service() == "clearing" else 0
	var base := MARGIN_FEE + repeats * STREAK_FEE
	if has_piles() and stake == FOUR:
		base = int(_balance.piles.fourfold.fee) + repeats * int(_balance.piles.fourfold.streak_fee)
	return maxi(0, base - (5 if _owned.has("rebate") else 0) - discount)


func take_profit_for(stake: int) -> int:
	if not has_piles(): return 0
	var cfg: Dictionary = _balance.piles.get("short_take_profit", {})
	if stake == FOUR: return int(cfg.get("fourfold", 7))
	if stake == 2: return int(cfg.get("double", 9))
	return int(cfg.get("single", 12))


func preview(side: int, stake: int) -> Dictionary:
	return preview_deltas(deltas, side, stake)


func preview_deltas(values: Array, side: int, stake: int, preview_card := -1) -> Dictionary:
	if values.size() != candles or absi(side) != 1: return {}
	if stake != 1 and stake != 2 and not (has_piles() and stake == FOUR): return {}
	var stop := int(_balance.piles.fourfold.stop) if stake == FOUR else STOP[stake - 1]
	if _owned.has("buffer"): stop += 2
	if service() == "insurance": stop += int(DISTRICTS.insurance_buffer)
	var fee := margin_fee(streak, stake) if stake > 1 else 0
	# Path is the unsized cumulative move, from the chosen side's perspective.
	# The displayed chart continues past a forced exit, but the account does not.
	var path: Array[int] = []
	var cumulative := 0
	var exit := candles - 1
	var liquidated := false
	var take_profit := take_profit_for(stake) if side == -1 else 0
	var tp_hit := -1
	var took_profit := false
	for i in candles:
		cumulative += side * int(values[i])
		path.append(cumulative)
		if not liquidated and cumulative <= -stop:
			liquidated = true
			exit = i
		elif not liquidated and take_profit > 0 and tp_hit < 0 and cumulative >= take_profit:
			tp_hit = i
	# Short positions lock in early at the take-profit target whenever riding
	# out the rest of the session would give back gains on a late rebound.
	if not liquidated and tp_hit >= 0 and tp_hit < exit and path[tp_hit] > path[exit]:
		exit = tp_hit
		took_profit = true

	var counter := 0
	var large := 0
	var peaks := 0
	var turns := 0
	var pairs := 0
	for i in exit + 1:
		var delta: int = values[i]
		if delta * side < 0: counter += 1
		if absi(delta) > 6: large += 1
		if absi(delta) == 9: peaks += 1
		if i > 0:
			if signi(delta) != signi(values[i - 1]): turns += 1
			if absi(delta) == absi(values[i - 1]): pairs += 1

	var details: Array[Dictionary] = []
	if fee > 0:
		details.append({"name": "手续费", "value": -fee})
	var extra := 0
	match day:
		4: extra = -5 * counter
		8: extra = -9 * large
		12: extra = 8 * (2 * turns - exit)
	if extra != 0:
		details.append({"name": boss, "value": extra})

	var play_count := plays() + (0 if is_same(values, deltas) else 1)
	var upgrade_bonus := 0
	if has_piles():
		for item in played_cards:
			if item.get("upgraded", false): upgrade_bonus += UPGRADE_BONUS
		# Identical resulting prices can come from different cards. Carry
		# the slot with the hypothetical tape instead of inferring its ID.
		if play_count > plays() and preview_card >= 0 and preview_card < hand.size():
			if not preview_card in used and hand[preview_card].get("upgraded", false):
				upgrade_bonus += UPGRADE_BONUS
		if upgrade_bonus > 0:
			details.append({"name": "升级", "value": upgrade_bonus})
			extra += upgrade_bonus
	for relic in relics:
		var bonus := 0
		match relic.id:
			"dividend": bonus = 10 if stake == 1 else 0
			"bull": bonus = 6 if side == 1 else 0
			"bear": bonus = 6 if side == -1 else 0
			"swing": bonus = 3 * turns
			"bookend": bonus = 10 if exit == candles - 1 and values[0] == values[-1] else 0
			"ceiling": bonus = 4 * peaks
			"wave": bonus = 10 if exit == candles - 1 and turns == 0 else 0
			"match": bonus = 4 * pairs
			"rebound": bonus = 10 if exit == candles - 1 and values[0] * side < 0 and values[-1] * side > 0 else 0
			"watch": bonus = 7 if play_count == 1 else 0
		if bonus != 0:
			details.append({"name": relic.name, "value": bonus})
			extra += bonus
	var met := not contract.is_empty() and not liquidated and _fits(contract.id, values)
	var contract_bonus := 0
	if signed_contract:
		contract_bonus = contract.reward if met else -contract.penalty
		details.append({"name": "密约" if met else "违约", "value": contract_bonus})
		extra += contract_bonus
	var bounty_bonus := 0
	if bounty_active and phase == "trade" and signed_contract and met:
		bounty_bonus = BOUNTY_PRIZE
		details.append({"name": "追赏", "value": bounty_bonus})
		extra += bounty_bonus

	# First night only. Match the closing price, not the wager's net profit.
	# Recover the first chime from the tape so undo, hovering and reloading
	# require no extra events. A different first move can still win the prize.
	var bell_goal := 0
	var bell_step := 0
	var bell_bonus := 0
	if bells and day == 1:
		bell_goal = BELL_FIRST if play_count == 0 else BELL_FINAL
		if play_count > 0 and not liquidated:
			var first := values
			if play_count > 1:
				first = deltas if plays() == 1 else _snapshots[1]
			if _close(first) == BELL_FIRST:
				bell_step = 1
			if play_count == 2 and _close(values) == BELL_FINAL:
				bell_step = 2
				bell_bonus = BELL_PRIZE
				details.append({"name": "金铃", "value": bell_bonus})
				extra += bell_bonus
	var pnl := path[exit] * stake + extra - fee
	var report := {
		"side": side, "stake": stake, "path": path, "stop": stop, "exit": exit,
		"liquidated": liquidated, "fee": fee, "extra": extra, "bonus": extra - fee,
		"contract_met": met, "contract_bonus": contract_bonus, "bounty_bonus": bounty_bonus,
		"bell_goal": bell_goal, "bell_step": bell_step, "bell_bonus": bell_bonus,
		"details": details, "pnl": pnl, "capital": capital + pnl
	}
	if has_piles():
		report.upgrade_bonus = upgrade_bonus
		report.take_profit = take_profit
		report.took_profit = took_profit
	return report


func settle(side: int, stake: int) -> Dictionary:
	if phase != "trade":
		return {}
	var result := preview(side, stake)
	if result.is_empty():
		return {}
	if stake == FOUR:
		_moves.append(FOUR_MOVE + int(side < 0))
	else:
		_moves.append(20 + (2 if side < 0 else 0) + stake - 1)
	bounty_active = false
	last = result
	capital = result.capital
	streak = streak + 1 if stake > 1 else 0
	win_chain = win_chain + 1 if bells and result.pnl > 0 else 0
	if capital <= 0 or (day % 4 == 0 and capital < target):
		phase = "lost"
	elif day == LAST_DAY:
		phase = "won"
	else:
		phase = "reward"
		if not needs_route(): _offer()
	return result


func pick(index: int) -> bool:
	if phase != "reward" or index < 0 or index >= rewards.size():
		return false
	var chosen := rewards[index]
	if upgrading():
		if chosen.get("upgraded", false): return false
		chosen.upgraded = true
		_upgraded[chosen.id] = true
		_moves.append(30 + index)
	elif exchanging():
		if replace_slot < 0 or replace_slot >= hand.size(): return false
		var old := hand[replace_slot]
		deck.erase(old)
		_owned.erase(old.id)
		_moves.append(SWAP_MOVE + 3 * replace_slot + index)
	else:
		if chosen.kind == "card":
			capital += CARD_CASH
		elif bidding():
			if capital <= int(DISTRICTS.auction_price): return false
			capital -= int(DISTRICTS.auction_price)
		_moves.append(30 + index)
	if not upgrading(): _acquire(chosen)
	day += 1
	_open_day(chosen if chosen.kind == "card" else {})
	return true


# Save the setup, seed and legal actions. Replay reconstructs capital, inventory,
# unspent wins and the draft. Decimal strings keep 64-bit seeds across JSON.
func serialize() -> Dictionary:
	var data := {"version": _version, "seed": str(run_seed), "moves": _moves.duplicate()}
	if _version >= 4:
		data.difficulty = difficulty
		data.candles = candles
	return data


func restore(data: Dictionary) -> bool:
	var version: Variant = data.get("version")
	if not _in_range(version, 1, VERSION):
		return false
	if not data.get("seed") is String or not data.get("moves") is Array:
		return false
	var seed_text: String = data.seed
	var moves: Array = data.moves
	var limit := MAX_MOVES + (MAX_REROLLS if version >= 3 else 0)
	# A refunded bounty leaves a command in the log. At most one spend per
	# reward screen, even when the points become available again immediately.
	if version >= 4: limit = MAX_MOVES + LAST_DAY - mini(REROLL_COST, BOUNTY_COST)
	if version >= ROUTE_VERSION: limit += 2 * TARGETS.size()
	if seed_text.length() > 20 or not seed_text.is_valid_int() or moves.size() > limit:
		return false
	var saved_seed := seed_text.to_int()
	if str(saved_seed) != seed_text:
		return false
	# Invalid or truncated commands must never partially overwrite a live run.
	var candidate: RefCounted = get_script().new()
	if version >= 4:
		if not valid_setup(data.get("difficulty"), data.get("candles")): return false
		if not candidate._start_version(saved_seed, int(data.difficulty), int(data.candles), int(version)): return false
	else:
		candidate.start_classic(saved_seed, version == 1, version >= 3)
	if not candidate._replay(moves): return false
	_begin(saved_seed, int(version), candidate.difficulty, candidate.candles, candidate._deal_seed)
	return _replay(moves)


func _replay(moves: Array) -> bool:
	var base := PLAY_BASE if _version >= 4 else 0
	for raw: Variant in moves:
		if not _in_range(raw, 0, SWAP_MOVE + HAND_SIZE * 3 - 1):
			return false
		var code := int(raw)
		if code >= base and code < base + hand_size() * candles:
			var action := code - base
			if not play(floori(float(action) / candles), action % candles): return false
		elif code == 15:
			if signed_contract or not toggle_contract(): return false
		elif code == REROLL_MOVE:
			if not reroll(): return false
		elif code == BOUNTY_MOVE:
			if not bounty(): return false
		elif code >= 20 and code <= 23:
			if settle(1 if code < 22 else -1, 1 + code % 2).is_empty(): return false
		elif code >= ROUTE_MOVE and code < ROUTE_MOVE + 3:
			if not choose_route(code - ROUTE_MOVE): return false
		elif has_piles() and (code == FOUR_MOVE or code == FOUR_MOVE + 1):
			if settle(1 if code == FOUR_MOVE else -1, FOUR).is_empty(): return false
		elif code >= SWAP_MOVE:
			if not exchanging(): return false
			replace_slot = floori(float(code - SWAP_MOVE) / 3)
			if not pick((code - SWAP_MOVE) % 3): return false
		elif code >= 30 and code <= 32:
			if exchanging() or not pick(code - 30): return false
		else:
			return false
	return true
