extends RefCounted
## Each cue uses the committed order only. A third field lets a short,
## clickable card label share a longer explanation above the chart.

const BELL_HINT := "凑到 +15"
const STOP_HINT := "第 %d 根触线，算到这一根为止"
const DEAL_HINT := "签约只出一张，触发停手就算违约"


static func _direction(d: Node2D) -> String:
	return "押涨时，想办法把合计变大" if d.side == 1 else "押跌时，想办法把合计变小"


static func _aim(d: Node2D, q: Dictionary) -> String:
	var g: RefCounted = d.game
	if g.bounty_active and not g.signed_contract:
		return "撤回全部可签约" if not g.used.is_empty() else "先签约，完成后额外赚 $%d" % g.BOUNTY_PRIZE
	if g.signed_contract: return g.contract.rule
	if g.day == 1 and g.bells:
		if g.used.is_empty() and d.side == 1 and d.stake == 1 and d.selected == maxi(0, g.opening_hint.x):
			return "用牌改数字，先把合计凑到 +%d" % q.bell_goal
		if g.used.size() == 1 and g.bell_follow_up(d.side, d.stake, d.selected).x >= 0:
			return BELL_HINT
	if q.liquidated: return STOP_HINT % (q.exit + 1)
	if g.day == 4: return "让更多柱子的涨跌和押法一致"
	return _direction(d)


static func _opening(d: Node2D, q: Dictionary) -> Array:
	var g: RefCounted = d.game
	# In classic saves the first card and column are always Flip on −4.
	var first: Vector2i = g.opening_hint if g.opening_hint.x >= 0 else Vector2i(0, 0)
	if d.side == 1 and d.stake == 1:
		if d.selected < 0:
			var intro := "从左往右加。押涨时，每涨 1 点赚 $1，每跌 1 点赔 $1"
			return ["点「%s」" % g.hand[first.x].name, "card%d" % first.x, intro]
		if d.selected == first.x:
			var place := "拖到箭头下的柱子" if d.dragging else "点箭头下的柱子"
			var why := "用牌改数字，先把合计凑到 +%d" % q.bell_goal if g.bells else "把跌翻成涨"
			return [place, "bar%d" % first.y, why]
	if d.selected >= 0: return ["选一根看牌效", "", _aim(d, q)]
	if d.stake > 1: return _leverage(d, q)
	return ["押跌时，每跌 1 点赚 $1，每涨 1 点赔 $1", ""]


static func _second_card(d: Node2D, q: Dictionary) -> Array:
	var g: RefCounted = d.game
	# The first card demonstrates how to play. After that, give a goal
	# and an optional card hint, leaving the choice of candle to the player.
	if d.selected >= 0: return ["选一根看牌效", "", _aim(d, q)]
	var move: Vector2i = g.bell_follow_up(d.side, d.stake)
	var total: String = d._pm(q.path[-1] * d.side)
	if move.x >= 0:
		var change := "合计 %s → %s" % [d._pm(g._close(g.original)), total]
		if q.liquidated:
			change = STOP_HINT % (q.exit + 1)
		if d.thinking < 5.0:
			return [BELL_HINT, "", change]
		return ["试试" + str(g.hand[move.x].name), "card%d" % move.x, "第二张牌让合计恰好到 +15，就能拿金铃"]
	if q.liquidated: return _risk(d, q)
	if g.bells and d.thinking >= 5.0 and d.side == 1 and d.stake == 1:
		return ["撤回可再试金铃", "undo"]
	return ["合计 %s，还能出一张，也可以直接敲钟" % total, ""]


static func _first_night(d: Node2D, q: Dictionary) -> Array:
	if d.game.used.size() == 1: return _second_card(d, q)
	if q.liquidated and d.selected < 0: return _risk(d, q)
	if d.game.used.is_empty(): return _opening(d, q)
	if d.stake == 1 and q.bell_bonus > 0 and not d.game.preview(d.side, 2).liquidated:
		return ["双倍让涨跌都翻倍，另收 $%d 手续费" % d.game.margin_fee(d.game.streak), "two"]
	return _close_order(d, q)


static func _close_order(d: Node2D, q: Dictionary) -> Array:
	# Explain the sign of the tape without promising a net profit. Fees,
	# penalties, and relics are accounted for separately when the bell rings.
	if q.path[-1] < 0 and not d.game.preview(-d.side, d.stake).liquidated:
		if d.side == 1: return ["合计是负数，押跌才赚这段跌幅", ""]
		return ["合计是正数，押涨才赚这段涨幅", ""]
	if d.stake > 1 and q.bell_bonus == 0:
		return ["手续费 $%d　亏 %d 点停手" % [q.fee, q.stop], ""]
	return ["敲钟后逐根结算，再计奖金和费用", "settle" if q.bell_bonus > 0 else ""]


static func _deal(d: Node2D, q: Dictionary) -> Array:
	if d.game.used.is_empty():
		return [DEAL_HINT, ""]
	# A different bet can prevent a stop, but cannot change the pattern.
	if q.liquidated and d.game._fits(d.game.contract.id, d.game.deltas):
		return _risk(d, q)
	if not q.contract_met:
		return ["未履约　撤回再试", "undo"]
	if d.game.day == 4 and not d.game.bounty_active: return _audit(d)
	return ["已履约　奖金 $%d" % (q.contract_bonus + q.bounty_bonus), ""]


static func _leverage(d: Node2D, q: Dictionary) -> Array:
	if d.stake == 4:
		return ["四倍每点 $4，手续费 $%d，亏 %d 点停手" % [q.fee, q.stop], ""]
	if d.stake == 2:
		return ["累计亏 %d 点就停手，后面的柱子不再算" % q.stop, ""]
	var bet: Dictionary = d.game.preview(d.side, 2)
	if d.expanded:
		if d.game.has_piles():
			return ["停手线  ×1 −%d  /  ×2 −%d  /  ×4 −%d" % [q.stop, bet.stop, d.game.preview(d.side, 4).stop], ""]
		return ["亏 %d 点停手，双倍 %d 点" % [q.stop, bet.stop], ""]
	if bet.liquidated:
		return ["双倍会在第 %d 根停手" % (bet.exit + 1), ""]
	return ["双倍让涨跌都翻倍，另收 $%d 手续费" % bet.fee, ""]


static func _audit(d: Node2D) -> Array:
	if d.game.used.is_empty() and not d.expanded:
		return ["今晚查账，敲钟结算后资金至少要有 $%d" % d.game.target, ""]
	var against := 0
	for delta: int in d.game.deltas:
		if delta * d.side < 0: against += 1
	# Playing the last card does not imply that the audit threshold is met.
	if against == 0:
		return ["每根方向都押对了，查账不扣钱", ""]
	return ["有 %d 根和押法相反，每根另扣 $5" % against, ""]


static func _risk(d: Node2D, q: Dictionary) -> Array:
	var reason := STOP_HINT % (q.exit + 1)
	if d.stake > 1 and not d.game.preview(d.side, 1).liquidated:
		return ["换单倍能避开停手", "one", reason]
	if not d.game.preview(-d.side, d.stake).liquidated:
		return ["换方向能避开停手", "short" if d.side == 1 else "long", reason]
	if d.stake == 4 and not d.game.preview(-d.side, 1).liquidated:
		return ["换方向并改单倍能避开停手", "", reason]
	if d.stake == 2 and not d.game.preview(-d.side, 1).liquidated:
		return ["亏 %d 点停手，双倍 %d 点" % [d.game.preview(d.side, 1).stop, q.stop], "", reason]
	return [reason, "undo" if not d.game.used.is_empty() else ""]


static func next(d: Node2D, q: Dictionary, ghost: bool) -> Array:
	var g: RefCounted = d.game
	if not d.coaching() or d.reel >= 0: return ["", ""]
	# The desk supplies the correct mouse, drag or keyboard verb for a ghost.
	if ghost: return ["", "", _aim(d, q)]
	if g.bounty_active and not g.signed_contract:
		if not g.used.is_empty(): return ["撤回全部可签约", "undo"]
		return ["先签约，完成后额外赚 $%d" % g.BOUNTY_PRIZE, "contract"]
	if g.day == 1: return _first_night(d, q)
	if d.selected >= 0: return ["选一根看牌效", "", _aim(d, q)]
	if g.signed_contract: return _deal(d, q)
	if q.liquidated: return _risk(d, q)
	if g.day == 4: return _audit(d)
	if g.day == 2 and not g.contract.is_empty() and g.used.is_empty():
		return ["出牌前可签约。少出一张，达标有奖，违约要赔", "contract"]
	if g.used.size() == g.play_limit(): return _close_order(d, q)
	if g.day == 3 and g.used.is_empty(): return _leverage(d, q)
	if not g.used.is_empty() and not g.contract.is_empty():
		return ["不签约可出两张，要签就先撤回", ""]
	return [_direction(d), ""]
