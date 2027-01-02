extends RefCounted
## An isolated table. Neither entering nor solving a study touches the live
## dealer, date seed or night.json.
const Market = preload("res://market.gd")
const Chart = preload("res://exchange.gd")
const Hand = preload("res://hand.gd")
const Pix = preload("res://pixel_ui.gd")
const FELT = preload("res://engraving.gd")
static var book: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/studies.json"))

var market := Market.new()
var motion := preload("res://tape_motion.gd").new()
var page := 0
var progress := 0
var side := 1
var selected := -1
var aim := -1
var solved := false
var tried := false
var pressed := -1
var origin := Vector2.ZERO
var path := ""

func open(d: Node2D) -> void:
	path = d.profile_path + ".studies"
	progress = 0
	if FileAccess.file_exists(path):
		progress = FileAccess.get_file_as_string(path).to_int() & ((1 << book.size()) - 1)
	var start := 0
	while start < book.size() and progress & (1 << start):
		start += 1
	go(start)

func go(index: int) -> void:
	motion.reset()
	origin = Vector2.ZERO
	page = posmod(index, book.size())
	var study: Dictionary = book[page]
	market.start_classic(1, false, false)
	market.deltas.assign(study.tape)
	market.original = market.deltas.duplicate()
	market.candles = market.deltas.size()
	market.hand.clear()
	for id: String in study.cards:
		for row: Array in Market.CARDS:
			if row[0] == id:
				market.hand.append(market._item(row, "card"))
	side = 1
	solved = false
	tried = false
	selected = -1
	pressed = -1
	aim = -1

func _ring(d: Node2D) -> void:
	selected = -1
	aim = -1
	var q := market.preview(side, 1)
	solved = not q.liquidated and q.pnl == int(book[page].goal)
	tried = true
	d.foley.cue("chime" if solved else "stamp")
	if solved:
		progress |= 1 << page
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file:
			file.store_string(str(progress))
			file.close()
		else:
			d._msg("残局进度保存失败")

func act(d: Node2D, id: String) -> void:
	if id.is_empty(): return
	d.zones.clear()
	d.hover = ""
	if id == "back" or (id == "advance" and page == book.size() - 1):
		d.overlay = ""
		d.title_index = maxi(0, d._entries().find("study"))
		d.foley.cue("paper")
		return
	if id.begins_with("page") or id in ["advance","reset","prev","next"]:
		if id == "advance" and not solved: return
		var index := id.to_int() if id.begins_with("page") else page + int(id in ["advance","next"]) - int(id == "prev")
		go(index)
		d.foley.cue("paper")
		return
	if selected >= 0 and id in ["ring", "undo"]:
		cancel(d)
		d.foley.cue("paper")
		return
	if id == "ring":
		if not solved: _ring(d)
		return
	var i := id.to_int()
	if id == "undo":
		if not market.undo(): return
		d.foley.cue("undo")
	elif id in ["long","short"]:
		side = 1 if id == "long" else -1
		tried = false
		solved = false
		d.foley.cue("click")
		return
	elif id.begins_with("play") and i >= 0 and i < market.hand.size() and not i in market.used:
		selected = i if selected != i else -1
		solved = false
		tried = false
		for lane in market.candles:
			d.zones["lane%d" % lane] = Chart.lane(lane, market.candles)
		aim = -1
		d.foley.cue("paper")
		return
	elif id.begins_with("lane"):
		if not market.play(selected, i): return
		d.foley.cue("stamp")
	else: return
	tried = false
	solved = false
	selected = -1
	aim = -1

func input(d: Node2D, event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		d.hover = ""
		origin = Vector2.ZERO
		match event.keycode:
			KEY_ESCAPE: cancel(d)
			KEY_1, KEY_2: act(d, "play%d" % (event.keycode - KEY_1))
			KEY_Z: act(d, "undo")
			KEY_R: act(d, "reset")
			KEY_M: d._action("mute")
			KEY_UP, KEY_W: act(d, "prev")
			KEY_DOWN, KEY_S: act(d, "next")
			KEY_LEFT, KEY_RIGHT, KEY_A, KEY_D:
				var right: bool = event.keycode in [KEY_RIGHT, KEY_D]
				if selected < 0: act(d, "short" if right else "long")
				else: aim = posmod(aim + 1 if right else maxi(aim, 0) - 1, market.candles)
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				if selected < 0: act(d, "advance" if solved else "ring")
				elif aim < 0: aim = 0
				else: act(d, "lane%d" % aim)
		return
	if not (event is InputEventMouseMotion or event is InputEventMouseButton): return
	var pos: Vector2 = d.to_local(event.position)
	var id: String = d._zone_at(pos)
	d.hover = id
	aim = id.to_int() if id.begins_with("lane") and selected >= 0 else -1
	if not event is InputEventMouseButton: return
	if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		cancel(d)
	elif event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if id.begins_with("play"):
				pressed = selected
				origin = pos
				if pressed != id.to_int(): act(d, id)
			else:
				origin = Vector2.ZERO
				act(d, id)
		elif origin != Vector2.ZERO:
			if pos.distance_squared_to(origin) > 144:
				if id.begins_with("lane"): act(d, id)
				elif selected >= 0: cancel(d)
			elif id.begins_with("play") and pressed == selected:
				selected = -1
			origin = Vector2.ZERO

func cancel(d: Node2D) -> void:
	origin = Vector2.ZERO
	if selected < 0: act(d, "back")
	else:
		selected = -1
		aim = -1

func _tape(d: Node2D, q: Dictionary) -> void:
	# A changed column is previewed
	# numerically, without moving the tape or evaluating a hypothetical payout.
	var stop: int = -q.stop * side
	motion.sync(market,d.clock,d.calm)
	var top := maxi(8,motion.high)
	var bottom := mini(-8,motion.low)
	var step := (Chart.BOTTOM-Chart.TOP-20)/(top-bottom)
	var zero := Chart.TOP+10+top*step
	var ghost := market.inspect_card(selected, aim)
	var ys:=PackedFloat32Array()
	for v in motion.prices: ys.append(zero-v*step)
	Pix.rounded(d, Rect2(49, 104, 939, 312), Pix.HOLLOW, 8, Color(Pix.RIM, 0.75))
	for value: int in [0, stop]:
		var y: float = zero - value * step
		var tint: Color = d.GOLD if value == 0 else d.HOT
		d._right(d._pm(value), 100, y + 6, 48, 17, tint, d.mono)
		if value == 0: d._line(114, y, 937, y, Color(tint, 0.54))
		else:
			d._line(114, y, 937, y, Color(tint, 0.8), 2)
			d._mid("停", 939, y + 6, 36, 16, tint, d.bold)
	for i in market.candles:
		var r := Chart.lane(i, market.candles)
		var x := r.get_center().x
		var v := market.deltas[i]
		var col: Color = d.down_color.lerp(d.up_color,smoothstep(-.7,.7,motion.prices[i+1]-motion.prices[i]))
		if i > q.exit: col = Color(col, 0.57)
		if selected >= 0:
			d.zones["lane%d" % i] = r
			if aim == i:
				d.draw_rect(r.grow(-4), Color(d.GOLD, 0.1))
				d.draw_rect(r.grow(-4), d.GOLD, false, 1.5, true)
		var y := minf(ys[i], ys[i + 1])
		var h := absf(ys[i] - ys[i + 1])
		d._line(x, y - 10, x, y + h + 10, col, 3)
		Pix.candle(d, Rect2(x - 27, y, 54, h), col, v < 0, i > q.exit)
		if q.liquidated and i == q.exit:
			Pix.diamond(d, x, ys[i + 1], 9, d.HOT)
			Pix.diamond(d, x, ys[i + 1], 3, d.IVORY)
		var label: String = d._pm(v)
		var changed := not ghost.is_empty() and ghost[i] != v
		if changed: label += " → " + d._pm(ghost[i])
		d._mid(label, r.position.x + 4, 383, r.size.x - 8, 23, d.IVORY if changed else col, d.mono)

func _hand(d: Node2D) -> void:
	for i in market.hand.size():
		var x := 520.0 + (i - (market.hand.size() - 1) * 0.5) * 224
		var p := Vector2(x, 614)
		var id := "play%d" % i
		var focus: bool = selected == i or d.hover == id
		var used := i in market.used
		if not used:
			d.zones[id] = Rect2(p + Hand.CARD.position, Hand.CARD.size)
			if focus and not d.calm: p.y -= 8
		d.draw_set_transform(p)
		Hand._shadow(d, 0)
		if used: Hand._back(d, false)
		else:
			if focus: Pix.rounded(d, Hand.CARD.grow(4), d.GOLD, 17.0)
			Hand._front(d, i, focus, false, selected >= 0 and selected != i, market.hand[i])
		d.draw_set_transform_matrix(Transform2D.IDENTITY)

func paint(d: Node2D) -> void:
	var study: Dictionary = book[page]
	var q := market.preview(side, 1)
	d.draw_rect(d._bounds(),Color("050d0a"))
	Pix.enamel(d,Rect2(28,35,981,740))
	FELT.table(d)
	d._text("静桌残局", 70, 84, 30, d.IVORY, d.face, 178)
	d._text("%02d   /   %s" % [page + 1, study.name], 265, 79, 22, d.GOLD, d.face, 201)
	for i in book.size():
		var x := 501 + i * 55 + (i >> 1) * 14
		var id := "page%d" % i
		d.zones[id] = Rect2(x - 24, 51, 48, 44)
		if i == page or d.hover == id: d.draw_rect(Rect2(x - 16, 88, 32, 2), d.GOLD)
		var ink: Color = d.IVORY if i == page else (d.GOLD if progress & (1 << i) else d.DIM)
		d._mid("%02d" % (i + 1), x - 22, 79, 44, 18, ink, d.mono)
		if progress & (1 << i): Pix.diamond(d, x, 57, 3, d.GOLD)
	d._button("back", "返回  Esc", 1224, 58, 148, 50, "", 19)
	_tape(d, q)
	_hand(d)
	var note := "选牌后点击一根 K 线   ·   也可以直接敲钟"
	if solved: note = study.insight
	elif tried:
		note = "第 %d 根触及停手线" % (q.exit + 1) if q.liquidated else "本单 %s，目标 %s。可以继续改牌。" % [d._money(q.pnl), d._money(int(study.goal))]
	elif selected >= 0: note = Hand.description(market.hand[selected])
	d._mid(note, 65, 461, 922, 21, d.GOLD if solved else d.IVORY, d.bold)
	d._button("prev", "上一题", 99, 586, 143, 53, "bare", 19)
	d._button("next", "下一题", 802, 586, 143, 53, "bare", 19)
	Pix.rounded(d, Rect2(1039, 132, 333, 187), Pix.HOLLOW, 8, Color(Pix.RIM, 0.75))
	d._mid("净收益恰好达到", 1045, 187, 322, 20, d.PAPER, d.bold)
	d._mid(d._money(int(study.goal)), 1045, 274, 322, 64, d.GOLD, d.mono)
	d._mid("单倍  ·  全程不能触及停手线", 1045, 368, 322, 17, d.DIM)
	for i in 2:
		d.OrderTicket.choice(d, i, (side == 1) == (i == 0), 389)
	d._text("当前净收益", 1055, 536, 19, d.DIM, d.ui, 145)
	d._right(d._money(q.pnl), 1361, 538, 158, 29, d._amount_color(q.pnl), d.mono)
	if q.liquidated: d._mid("第 %d 根停手" % (q.exit + 1), 1045, 572, 328, 16, d.HOT)
	if selected >= 0 or not market.used.is_empty(): d._button("undo", ("取消" if selected >= 0 else "撤回") + "  Z", 1039, 588, 160, 48, "", 18)
	d._button("reset", "重置  R", 1212, 588, 160, 48, "", 18)
	var label := "下一题" if page < book.size() - 1 else "返回首页"
	if solved: d._button("advance", label, 1039, 661, 333, 87, "action", 28)
	else: d.OrderTicket.strike(d, "ring", "取消选牌" if selected >= 0 else "敲钟验算", selected >= 0)
