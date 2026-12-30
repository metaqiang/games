extends SceneTree

const Market := preload("res://market.gd")
var m := Market.new()
var checked := 0
var failed := 0


func _initialize() -> void:
	for n in range(Market.MIN_CANDLES, Market.MAX_CANDLES + 1):
		check(test_width(n), "finished width %d" % n)
	print("Variable candles: ", checked, " checks, ", failed, " failures")
	quit(1 if failed else 0)


func check(ok: bool, label: String) -> void:
	checked += 1
	if not ok:
		failed += 1
		printerr("FAIL: ", label, " (", m.candles, " candles)")


func meets(id: String, tape: Array[int]) -> bool:
	m.contract = {"id": id}
	return m.preview_deltas(tape, 1, 1).contract_met


func test_width(n: int) -> bool:
	if not m.start(2026, 1, n): return false
	check(m.deltas.size() == n and not m.play(0, n), "last legal target")
	check(m.preview_deltas(m.deltas.slice(1), 1, 1).is_empty(), "reject short quote")
	var tape: Array[int] = []
	for i in n: tape.append(1 if i % 2 == 0 else -1)
	m.day = 2
	m.deltas = tape.duplicate()
	m.deltas[-1] = -4
	m.hand.assign([{"id": "echo"}, {"id": "spread"}, {"id": "ends"}])
	check(m.play(0, n-1) and m.deltas[0] == -4 and m.undo(), "copy last to first")
	check(m.play(1, 0) and m.deltas[-1] == 1 and m.deltas[1] == 1 and m.undo(), "wrap left")
	check(m.play(2, 1) and m.deltas[0] == -1 and m.deltas[-1] == -1 and m.undo(), "both ends")

	check(meets("saw", tape) and not meets("twins", tape), "alternating")
	tape[-1] = tape[-2]
	check(not meets("saw", tape) and meets("twins", tape), "only last pair equal")
	tape.fill(1)
	check(meets("run", tape) and meets("equal", tape), "unbroken run")
	tape[-1] = -1
	check(not meets("run", tape) and meets("opposite", tape), "last reverses")
	check(not meets("finish", tape) and meets("rush", tape) == (n > 3), "first and last three")
	tape[-3] = 3
	tape[-2] = 2
	check(meets("fade", tape), "absolute magnitudes at tail")
	tape[-1] = 1
	check(meets("finish", tape), "positive tail")
	tape[-2] = -2
	check(meets("turn", tape) and not meets("run", tape), "two turns near end")
	m.contract = {}

	m.relics.assign([{"id": "bookend", "name": "回环"}, {"id": "wave", "name": "潮头"},
		{"id": "rebound", "name": "回潮"}])
	tape.fill(1)
	check(m.preview_deltas(tape, 1, 1).extra == 20, "bookends and wave")
	tape[0] = -1
	check(m.preview_deltas(tape, 1, 1).extra == 10, "rebound at last candle")
	tape.fill(-1)
	tape[-2] = n - 10 # The penultimate close touches -8.
	tape[-1] = 9
	var q := m.preview_deltas(tape, 1, 1)
	check(q.liquidated and q.exit == n-2 and q.pnl == -8 and q.path[-1] == 1, "no payouts past stop")
	m.relics.clear()

	m.day = 4
	tape.fill(-1)
	tape[-1] = n - 9
	q = m.preview_deltas(tape, 1, 1)
	check(q.liquidated and q.exit == n-1 and q.pnl == -8 - 5*n, "stop exactly at final candle")
	m.day = 8
	tape.fill(6)
	tape[-1] = 7
	check(m.preview_deltas(tape, 1, 1).extra == -9, "only last candle exceeds six")
	m.day = 12
	m.target = m.goals[-1]
	for i in n: m.deltas[i] = 1 if i % 2 == 0 else -1
	var gain := 8*(n-1) + n%2
	m.capital = m.target - gain
	q = m.settle(1, 1)
	check(q.pnl == gain and m.capital == m.target and m.phase == "won", "all adjacent pairs scored")
	return true
