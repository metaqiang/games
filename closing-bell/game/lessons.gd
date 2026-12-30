extends RefCounted

const BELL_HINT := "凑到 +15"

## The opening route was checked for the default order. Let players preview
## other cards or wagers without pointing at an unrelated candle.
static func _first_card(d: Node2D, q: Dictionary) -> Array:
	var hint: Vector2i = d.game.opening_hint
	if d.side==1 and d.stake==1:
		if d.selected<0:
			return ["点「%s」"%d.game.hand[hint.x].name,"card%d"%hint.x]
		if d.selected==hint.x:
			var place := "拖到这里" if d.dragging else "点这里"
			return [place+"　合计 +%d"%q.bell_goal,"bar%d"%hint.y]
	if d.selected>=0: return ["选一根看牌效",""]
	if q.liquidated: return _risk(d,q)
	return ["选一张牌看牌效",""]

## Check the actual wager and remaining plays. A legal first move may put
## the bonus out of reach, or leave a different route than the usual one.
static func _second_card(d: Node2D, q: Dictionary) -> Array:
	var g = d.game
	var move: Vector2i = g.bell_follow_up(d.side,d.stake,d.selected)
	if move.x>=0:
		if d.thinking<5.0: return [BELL_HINT,""]
		if d.selected>=0:
			return ["拖到这里" if d.dragging else "点这里","bar%d"%move.y]
		var label := "试试"+str(g.hand[move.x].name)
		return [label,"card%d"%move.x]
	if q.liquidated: return _risk(d,q)
	if d.thinking<5.0 or d.selected>=0: return ["",""]
	if d.side==1 and (d.stake==1 or g.opening_hint.x<0):
		return ["撤回可再试金铃","undo"]
	return ["还能出一张",""]

## Lessons describe the live order. They never select, replay, or spend a card.
## Return a short cue and an optional existing hit zone to draw attention to.
static func next(d: Node2D, q: Dictionary, ghost: bool) -> Array:
	var g = d.game
	if not d.coaching() or d.reel>=0: return ["",""]
	if ghost: return ["",""]
	if g.day==1:
		if g.used.is_empty() and g.opening_hint.x>=0:
			return _first_card(d,q)
		if g.bells and g.used.size()==1:
			return _second_card(d,q)
		# Only classic saves have the scripted five-candle opening.
		if d.selected>=0 and g.opening_hint.x<0:
			var key: String = g.hand[d.selected].id
			var place := "拖到这里" if d.dragging else "点这里"
			if key=="flip":
				if d.side==1 and g.deltas[0]==-4: return [place+"　−4 → +4","bar0"]
				if d.side<0 and g.deltas[4]==4 and q.exit==4: return [place+"　+4 → −4","bar4"]
				return ["把跌翻成涨" if d.side==1 else "把涨翻成跌",""]
			if key=="double" and d.side==1 and g.deltas[4]==4 and q.exit==4:
				return [place+"　+4 → +8","bar4"]
			if key=="echo" and (g.deltas[4]-g.deltas[0])*d.side>0:
				return ["把这根复制到开头","bar4"]
			return ["选一根看牌效",""]
		if q.liquidated:
			return _risk(d,q)
		if g.used.is_empty():
			return ["点「翻面」","card0"]
		if g.used.size()==1:
			if g.used[0]==0 and g.deltas[0]==4 and d.side==1:
				return ["试试加码","card1"]
			if g.deltas[4]==8 and d.side==1:
				return ["试试复写","card2"]
			return ["还能出一张",""]
		if d.stake==1 and q.bell_bonus>0 and not g.preview(d.side,2).liquidated:
			return ["双倍每点 $2","two"]
		return ["敲钟收盘","settle"]
	if d.selected>=0:
		return ["选一根看牌效",""]
	if q.liquidated:
		return _risk(d,q)
	if g.day==2 and not g.contract.is_empty():
		if g.signed_contract:
			if g.used.is_empty(): return ["用一张牌履约",""]
			if q.contract_met:
				return ["已履约　奖金 $%d"%g.contract.reward,"settle"]
			return ["未履约　撤回再试","undo"]
		if g.used.is_empty(): return ["少出一张，争取奖金","contract"]
		return ["撤回全部可签约",""]
	if g.day==4:
		return ["留意本夜查账目标",""]
	if g.day==2:
		if d.expanded: return ["押涨赚涨幅" if d.side==1 else "押跌赚跌幅",""]
		return ["换个方向比一比","short" if d.side==1 else "long"]
	if d.stake==2:
		return ["手续费 $%d　亏 %d 点停手"%[q.fee,q.stop],""]
	var bet := g.preview(d.side,2) as Dictionary
	if d.expanded:
		return ["亏 %d 点停手，双倍 %d 点"%[q.stop,bet.stop],""]
	if bet.liquidated:
		return ["双倍会在第 %d 根停手"%(bet.exit+1),"two"]
	if g.streak>0: return ["单倍可重置手续费",""]
	return ["双倍每点 $2","two"]

static func _risk(d: Node2D,q: Dictionary) -> Array:
	var safer := d.game.preview(d.side,1) as Dictionary
	var other := d.game.preview(-d.side,d.stake) as Dictionary
	if d.stake==2 and not safer.liquidated:
		return ["换单倍能避开红线","one"]
	if not other.liquidated:
		return ["换方向能避开红线","short" if d.side==1 else "long"]
	return ["第 %d 根会停手"%(q.exit+1),""]
