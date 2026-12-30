extends RefCounted

## The midnight exchange. No scene tree, input, persistence or rendering.
## Day, act and monetary amounts are integers. Indices are zero-based.
const Route = preload("res://route.gd")
const VERSION := 4
const MIN_CANDLES := 3 # the first/last three contracts
const MAX_CANDLES := 8 # 100 px per target on the chart
const DEFAULT_CANDLES := 5
const EASY := 0
const STANDARD := 1
const CHALLENGE := 2
const QUOTE_RULES := ["实时显示本单收益", "每夜可试算一次", "敲钟后揭晓收益"]
const PLAY_BASE := 40 # keep trade targets separate from all non-card commands
const MAX_DEALS := 8
# Verified at every width on the highest difficulty, and checked again if used.
const RESERVE_SEED := 1
const OPENING_ATTEMPTS := 96
static var _balance: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/balance_config.json"))
static var DIFFICULTIES: Array = _balance.difficulties
const INITIAL := 100
const CARD_CASH := 14
const LEGACY_TARGETS: Array[int] = [200, 370, 600]
const TARGETS: Array[int] = [175, 350, 600]
const STOP: Array[int] = [8, 3]
const MARGIN_FEE := 8
const STREAK_FEE := 10
const MAX_RELICS := 5
const MAX_PLAYS := 2
const LAST_DAY := 12
const REROLL_COST := 2
const REROLL_MOVE := 16
const MAX_MOVES := LAST_DAY * (MAX_PLAYS + 2) - 1
const MAX_REROLLS := floori(float(LAST_DAY - 1) / REROLL_COST)
const OPENING: Array[int] = [-4, 3, 2, -2, 4]
const BELL_FIRST := 11
const BELL_FINAL := 15
const BELL_PRIZE := 6
const BOSS_NAMES := ["单边市", "熔断夜", "锯齿盘"]
const BOSS_RULES := ["每押错一根扣 $5", "每根幅度超过 6 扣 $9", "相邻两根反向 +$8，同向 −$8"]

# The classic opening hand is the first three entries. All first five form the starter deck.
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
var legacy := false
var bells := true
var goals: Array[int] = TARGETS.duplicate()
var contract: Dictionary = {}
var signed_contract := false
var phase: String = ""
var streak: int
var win_chain := 0
var rerolled := false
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
var relics: Array[Dictionary] = []
var rewards: Array[Dictionary] = []
var used: Array[int] = []
var last: Dictionary = {}

var _moves: Array[int] = []
var _snapshots: Array[Array] = []
var _owned: Dictionary = {}
var _rng := RandomNumberGenerator.new()


static func targets_for(level: int, count: int) -> Array[int]:
	var targets: Array[int] = []
	for i in 3:
		var base := int(_balance.audit_targets[level][i])
		targets.append(base + (count - DEFAULT_CANDLES) * int(_balance.per_extra_candle[i]))
	return targets


# Godot decodes JSON numbers as floats. Accept only exact integers in range.
static func _in_range(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and value >= low and value <= high and value == int(value)


static func valid_setup(level: Variant, count: Variant) -> bool:
	return _in_range(level, 0, DIFFICULTIES.size() - 1) and _in_range(count, MIN_CANDLES, MAX_CANDLES)


func start(seed_value: int, level := STANDARD, count := DEFAULT_CANDLES) -> bool:
	if not valid_setup(level, count): return false
	var trial: RefCounted = get_script().new()
	# A rejected deal must never advance the live RNG or mutate an existing save.
	var seeds := RandomNumberGenerator.new()
	seeds.seed = seed_value
	for attempt in MAX_DEALS + 1:
		var deal := seed_value if attempt == 0 else seeds.randi()
		if attempt == MAX_DEALS:
			deal = RESERVE_SEED
		trial._begin(seed_value, VERSION, level, count, deal)
		if trial.opening_hint.x >= 0 and Route.try_clear(trial):
			_begin(seed_value, VERSION, level, count, deal)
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
	goals = targets_for(level, count) if version >= 4 else (LEGACY_TARGETS if legacy else TARGETS).duplicate()
	run_seed = seed_value
	_deal_seed = deal
	opening_hint = Vector2i(-1, -1)
	contract = {}
	capital = INITIAL
	streak = 0
	win_chain = 0
	day = 1
	_moves.clear()
	_owned.clear()
	deck.clear()
	relics.clear()
	last = {}
	for i in STARTER_COUNT:
		_acquire(_item(CARDS[i], "card"))
	_open_day()


func _item(row: Array, kind: String) -> Dictionary:
	return {"id": row[0], "name": row[1], "desc": row[2], "kind": kind}


func _acquire(item: Dictionary) -> void:
	_owned[item.id] = true
	if item.kind == "card":
		deck.append(item)
	else:
		relics.append(item)


func _draw(pool: Array[Dictionary]) -> Dictionary:
	return pool.pop_at(_rng.randi_range(0, pool.size() - 1))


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
	return tape


# Share the same second move between the generator, the desk hint and the
# trial account. After a different first move, search the actual remaining hand.
func bell_follow_up(side: int, stake: int, selected := -1) -> Vector2i:
	if day == 1 and bells and used.size() == 1:
		var order := [1, 2, 0] if selected < 0 else [selected]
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
		while hand.size() < 3: hand.append(_draw(pool))
		opening_hint = _find_bells()
		if opening_hint.x >= 0: return


func _open_day(next_card: Dictionary = {}) -> void:
	phase = "trade"
	rerolled = false
	act = ceili(day / 4.0)
	target = goals[act - 1]
	boss = BOSS_NAMES[act - 1] if day % 4 == 0 else ""
	rule = BOSS_RULES[act - 1] if not boss.is_empty() else ""
	used.clear()
	_snapshots.clear()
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
	else:
		deltas = _roll_tape()
		var pool := deck.duplicate()
		if not next_card.is_empty():
			hand.append(next_card)
			pool.erase(next_card)
		while hand.size() < 3:
			hand.append(_draw(pool))
	original = deltas.duplicate()
	var previous: String = contract.get("id", "")
	contract = {}
	if not legacy and day > 1:
		contract = _make_contract(previous)


func play_limit() -> int:
	return MAX_PLAYS - int(signed_contract)


func toggle_contract() -> bool:
	if phase != "trade" or not used.is_empty() or contract.is_empty():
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
	# Late in a card-only run the last two unowned cards may both be on display.
	for i in count:
		rewards.append(_draw(repeats if pool.is_empty() else pool))


func _offer(previous: Array[Dictionary] = []) -> void:
	rewards = []
	if relics.size() < MAX_RELICS:
		_draft(CARDS, "card", 2, previous)
		_draft(RELICS, "relic", 1, previous)
	else:
		_draft(CARDS, "card", 3, previous)


func can_reroll() -> bool:
	return bells and phase == "reward" and not rerolled and win_chain >= REROLL_COST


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
	if card in used or used.size() >= play_limit():
		return []
	var result := deltas.duplicate()
	var value := deltas[candle]
	var direction := signi(value)
	var left := posmod(candle - 1, candles)
	var right := (candle + 1) % candles
	match hand[card].id:
		"flip":
			result[candle] = -value
		"double":
			result[candle] = _grow(value, absi(value))
		"echo":
			result[right] = value
		"follow":
			result[left] = direction * absi(deltas[left])
			result[right] = direction * absi(deltas[right])
		"pivot":
			for i in range(candle, candles):
				result[i] = -deltas[i]
		"mirror":
			for i in candles:
				if absi(deltas[i]) < absi(value):
					result[i] = -deltas[i]
		"limit":
			result[candle] = direction * 9
			result[right] = -deltas[right]
		"rally":
			for i in candles:
				if signi(deltas[i]) == direction:
					result[i] = _grow(deltas[i], 2)
		"absorb":
			result[candle] = _grow(value, absi(deltas[right]))
			result[right] = signi(deltas[right])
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
			result[right] = _grow(deltas[right], absi(deltas[right]))
		"damp":
			for i in candles:
				if signi(deltas[i]) != direction:
					result[i] = -direction
		"ends":
			result[0] = value
			result[-1] = value
		"twins":
			result[candle] = _grow(-value, 3)
			result[left] = _grow(-deltas[left], 3)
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
	_snapshots.append(deltas)
	deltas = next
	used.append(card)
	_moves.append((PLAY_BASE if _version >= 4 else 0) + card * candles + candle)
	return true


func undo() -> bool:
	if phase != "trade" or used.is_empty():
		return false
	deltas = _snapshots.pop_back()
	used.pop_back()
	_moves.pop_back()
	return true


func margin_fee(repeats: int) -> int:
	return MARGIN_FEE + repeats * STREAK_FEE - (5 if _owned.has("rebate") else 0)


func preview(side: int, stake: int) -> Dictionary:
	return preview_deltas(deltas, side, stake)


func preview_deltas(values: Array, side: int, stake: int) -> Dictionary:
	if values.size() != candles or absi(side) != 1 or (stake != 1 and stake != 2):
		return {}
	var stop := STOP[stake - 1] + (2 if _owned.has("buffer") else 0)
	var fee := 0
	if stake == 2:
		fee = margin_fee(streak)
	# Path is the unsized cumulative move, from the chosen side's perspective.
	# The displayed chart continues past a forced exit, but the account does not.
	var path: Array[int] = []
	var cumulative := 0
	var exit := candles - 1
	var liquidated := false
	for i in candles:
		cumulative += side * int(values[i])
		path.append(cumulative)
		if not liquidated and cumulative <= -stop:
			liquidated = true
			exit = i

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

	var plays := used.size() + (0 if is_same(values, deltas) else 1)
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
			"watch": bonus = 7 if plays == 1 else 0
		if bonus != 0:
			details.append({"name": relic.name, "value": bonus})
			extra += bonus
	var met := not contract.is_empty() and not liquidated and _fits(contract.id, values)
	var contract_bonus := 0
	if signed_contract:
		contract_bonus = contract.reward if met else -contract.penalty
		details.append({"name": "密约" if met else "违约", "value": contract_bonus})
		extra += contract_bonus

	# First night only. Match the closing price, not the wager's net profit.
	# Recover the first chime from the tape so undo, hovering and reloading
	# require no extra events. A different first move can still win the prize.
	var bell_goal := 0
	var bell_step := 0
	var bell_bonus := 0
	if bells and day == 1:
		bell_goal = BELL_FIRST if plays == 0 else BELL_FINAL
		if plays > 0 and not liquidated:
			var first := values
			if plays > 1:
				first = deltas if used.size() == 1 else _snapshots[1]
			if _close(first) == BELL_FIRST:
				bell_step = 1
			if plays == 2 and _close(values) == BELL_FINAL:
				bell_step = 2
				bell_bonus = BELL_PRIZE
				details.append({"name": "金铃", "value": bell_bonus})
				extra += bell_bonus
	var pnl := path[exit] * stake + extra - fee
	return {
		"side": side, "stake": stake, "path": path, "stop": stop, "exit": exit,
		"liquidated": liquidated, "fee": fee, "extra": extra, "bonus": extra - fee,
		"contract_met": met, "contract_bonus": contract_bonus,
		"bell_goal": bell_goal, "bell_step": bell_step, "bell_bonus": bell_bonus,
		"details": details, "pnl": pnl, "capital": capital + pnl
	}


func settle(side: int, stake: int) -> Dictionary:
	if phase != "trade":
		return {}
	var result := preview(side, stake)
	if result.is_empty():
		return {}
	_moves.append(20 + (2 if side < 0 else 0) + stake - 1)
	last = result
	capital = result.capital
	streak = streak + 1 if stake == 2 else 0
	win_chain = win_chain + 1 if bells and result.pnl > 0 else 0
	if capital <= 0 or (day % 4 == 0 and capital < target):
		phase = "lost"
	elif day == LAST_DAY:
		phase = "won"
	else:
		phase = "reward"
		_offer()
	return result


func pick(index: int) -> bool:
	if phase != "reward" or index < 0 or index >= rewards.size():
		return false
	var chosen := rewards[index]
	_acquire(chosen)
	if chosen.kind == "card":
		capital += CARD_CASH
	_moves.append(30 + index)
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
	if seed_text.length() > 20 or not seed_text.is_valid_int() or moves.size() > limit:
		return false
	var saved_seed := seed_text.to_int()
	if str(saved_seed) != seed_text:
		return false
	# Invalid or truncated commands must never partially overwrite a live run.
	var candidate: RefCounted = get_script().new()
	if version == VERSION:
		if not valid_setup(data.get("difficulty"), data.get("candles")): return false
		if not candidate.start(saved_seed, int(data.difficulty), int(data.candles)): return false
	else:
		candidate.start_classic(saved_seed, version == 1, version >= 3)
	if not candidate._replay(moves): return false
	_begin(saved_seed, int(version), candidate.difficulty, candidate.candles, candidate._deal_seed)
	return _replay(moves)


func _replay(moves: Array) -> bool:
	var base := PLAY_BASE if _version >= 4 else 0
	for raw: Variant in moves:
		if not _in_range(raw, 0, PLAY_BASE + 3 * MAX_CANDLES - 1):
			return false
		var code := int(raw)
		if code >= base and code < base + 3 * candles:
			var action := code - base
			if not play(floori(float(action) / candles), action % candles): return false
		elif code == 15:
			if signed_contract or not toggle_contract(): return false
		elif code == REROLL_MOVE:
			if not reroll(): return false
		elif code >= 20 and code <= 23:
			if settle(1 if code < 22 else -1, 1 + code % 2).is_empty(): return false
		elif code >= 30 and code <= 32:
			if not pick(code - 30): return false
		else:
			return false
	return true
