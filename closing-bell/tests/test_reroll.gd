extends SceneTree
## godot --headless --path closing-bell/game --script "$PWD/closing-bell/tests/test_reroll.gd"
const Market = preload("res://market.gd")
# Two full legal replays. The first leaves just two unseen cards on night 11.
# The second fills all relic slots, so the last drafts must be three cards.
const CARDS := [
	9,14,21,30, 7,11,23,30, 3,10,22,16,30, 1,9,23,16,30,
	2,11,23,30, 3,7,21,30, 5,12,20,16,30, 3,9,21,30,
	2,10,21,30, 7,10,21,16,30, 5,4,22,16,30, 0,11,21
]
const RELICS := [
	9,14,21,32, 2,6,23,32, 0,5,20,16,32, 3,10,21,16,32,
	13,9,21,32, 1,8,21,32, 7,10,22,16,32, 2,5,23,32,
	12,0,21,32, 3,6,21,16,32, 6,1,20,16,32, 1,5,21
]
var checks := 0
var failed := 0

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ",label)

func _save(moves: Array, version := 3) -> Dictionary:
	return {"version":version,"seed":"1","moves":moves}

func _rules() -> void:
	var m := Market.new()
	for version in [1,2]:
		var old := _save([20,30,20],version)
		_check(m.restore(old) and m.win_chain==0 and not m.reroll(),"legacy disabled")
		_check(not m.restore(_save([20,30,20,16],version)) and m.serialize()==old,"legacy rejects spend")
	m.start_classic(1)
	_check(not m.can_reroll() and not m.reroll(),"cannot reroll in trade")
	m.settle(1,1)
	_check(m.win_chain==1 and not m.reroll(),"one win is insufficient")
	m.pick(0)
	_check(m.win_chain==1 and m.capital==117,"draft cash does not count as a win")
	m.settle(1,1)
	_check(m.can_reroll() and m.win_chain==2 and m.capital==124,"second win")
	var old := m.serialize()
	for bad in [[16],[20,16],[20,30,16],[20,30,20,16,16],[20,30,20,30,16]]:
		_check(not m.restore(_save(bad)) and m.serialize()==old,"illegal order is atomic")
	var normal := Market.new()
	_check(normal.restore(old) and normal.rewards==m.rewards,"unchanged draft before spending")
	_check(m.reroll() and m.win_chain==0 and m.capital==124,"no cash cost")
	_check(m.pick(0) and normal.pick(0) and m.deltas==normal.deltas,"next price tape unaffected")
	_check(m.hand[0]==m.deck.back() and m.capital==138 and not m.rerolled,"new card still guaranteed")
	_check(m.restore(_save(CARDS.slice(0,11)+[30,1,9,23])) and m.win_chain==4,"can save four wins")
	_check(m.reroll() and m.win_chain==2 and not m.reroll(),"one exchange per night")
	for tape in [[1,1,1,1,-4],[-8,9,9,9,9]]:
		m.start_classic(1)
		m.settle(1,1)
		m.pick(0)
		m.deltas.assign(tape)
		var quote := m.settle(1,1)
		_check(quote.pnl==0 or quote.liquidated,"flat or forced exit")
		_check(m.win_chain==0 and not m.reroll(),"non-positive resets")
	m.start_classic(1)
	m._acquire(m._item(Market.RELICS[2],"relic"))
	m.deltas.assign([-8,1,1,1,1])
	var q := m.settle(1,1)
	_check(q.liquidated and q.pnl==2 and m.win_chain==1,"only net profit counts")
	m.start_classic(1)
	m.capital=1
	m.settle(1,2)
	_check(m.phase=="lost" and not m.reroll(),"loss is terminal")

func _replay(route: Array) -> void:
	var m := Market.new()
	var copy := Market.new()
	for i in route.size():
		if route[i]!=16: continue
		_check(m.restore(_save(route.slice(0,i))) and m.can_reroll(),"restore before exchange")
		var before := m.rewards.duplicate()
		var left := m.win_chain-2
		_check(m.reroll() and m.rerolled and not m.can_reroll(),"one exchange")
		var repeats := 0
		for item in m.rewards:
			if item in before: repeats+=1
			_check(m.rewards.count(item)==1 and not m._owned.has(item.id),"no duplicates or owned items")
		var capped := m.relics.size()==Market.MAX_RELICS
		_check(m.rewards.size()==3 and (m.rewards[2].kind=="card")==capped,"respect relic cap")
		_check(repeats==(maxi(0,m.day-9) if route==CARDS else 0),"minimum possible repeats")
		var encoded: Dictionary = JSON.parse_string(JSON.stringify(m.serialize()))
		_check(copy.restore(encoded) and copy.serialize()==_save(route.slice(0,i+1)),"JSON replay")
		_check(copy.rewards==m.rewards and copy.win_chain==left and copy.rerolled and not copy.reroll(),"same draft after reload")
	_check(m.restore(_save(route)) and m.phase=="won" and not m.reroll(),"52 legal moves")
	_check(m.capital==(683 if route==CARDS else 761),"stable final payout")
	_check(not m.restore(_save(route+[16])) and m.serialize()==_save(route),"too many moves")

func _initialize() -> void:
	_rules()
	_replay(CARDS)
	_replay(RELICS)
	print("REROLL ",checks," checks, ",failed," failures")
	quit(int(failed>0))
