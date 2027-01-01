extends SceneTree
## Enumerate every order, target and side, including ringing immediately.
const Market = preload("res://market.gd")
const EXPECTED := [
	[1, []], [-1, ["flip3"]],
	[1, ["echo3"]], [-1, ["echo4"]],
	[1, ["flip3"]], [-1, ["flip3"]],
	[-1, ["flip4", "echo4"]], [1, ["echo4", "flip4"]]
]
var checked := 0
var failed := 0


func _check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		failed += 1


func _search(g: RefCounted, goal: int, logbook: Dictionary, plays: Array) -> void:
	for side: int in [1, -1]:
		var q: Dictionary = g.preview(side, 1)
		checked += 1
		if q.liquidated:
			if q.path[-1] == goal and q.path[q.exit] == -8:
				logbook.traps.append([side, plays])
		elif q.pnl == goal:
			var key := str([g.deltas, side])
			logbook.solutions[key] = [side, plays]
			logbook.paths += 1
	var before: Array = g.deltas.duplicate()
	for card in g.hand.size():
		if card in g.used: continue
		for slot in g.candles:
			if not g.play(card, slot):
				_check(false, "legal card rejected")
				continue
			_search(g, goal, logbook, plays + [str(g.hand[card].id, slot + 1)])
			_check(g.undo() and g.deltas == before, "search state restored")


func _verify(study: Dictionary, index: int) -> void:
	var g := Market.new()
	g.start_classic(1)
	g.bells = false
	g.deltas.assign(study.tape)
	g.original = g.deltas.duplicate()
	g.candles = g.deltas.size()
	g.hand.clear()
	var name: String = study.name
	_check(name.length() == 2 and not study.insight.is_empty(), name + " title and insight")
	_check(g.candles >= 3 and g.candles <= 6, name + " length")
	for value: int in g.deltas:
		_check(value != 0 and absi(value) <= 9, name + " valid candle")
	for id: String in study.cards:
		_check(study.cards.count(id) == 1, name + " distinct cards")
		for row: Array in Market.CARDS:
			if row[0] == id:
				g.hand.append(g._item(row, "card"))
	_check(g.hand.size() == study.cards.size() and g.hand.size() in [1, 2], name + " valid hand")
	var book := {"solutions": {}, "paths": 0, "traps": []}
	var before := checked
	_search(g, int(study.goal), book, [])
	var one := g.candles * g.hand.size()
	var two := 2 * g.candles * g.candles if g.hand.size() == 2 else 0
	_check(checked - before == 2 * (1 + one + two), name + " exhaustive")
	_check(book.solutions.size() == 1 and book.paths == 1, name + " unique ending and order")
	_check(book.solutions.values().has(EXPECTED[index]), name + " intended discovery")
	if index in [4, 5]:
		_check(book.traps.has([-EXPECTED[index][0], ["flip3"]]), name + " wrong side hits stop at exactly -8")
	if index == 7:
		_check(book.traps.has([1, ["echo4", "flip1"]]), name + " matching total with wrong path")


func _initialize() -> void:
	var studies: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/studies.json"))
	_check(studies.size() == EXPECTED.size(), "eight studies")
	for i in mini(studies.size(), EXPECTED.size()):
		_verify(studies[i], i)
	print("Studies: ", checked, " plays and sides across ", studies.size(), " studies, ", failed, " failures")
	quit(int(failed > 0))
