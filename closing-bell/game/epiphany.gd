extends RefCounted
## The Six Silent Constellations (六枚隐星) — unspoken truths already latent
## inside Closing Bell's deterministic rules and midnight table.
## No quests, no popups, no checklist spoilers: only quiet recognition.

const Pix = preload("res://pixel_ui.gd")
const Market = preload("res://market.gd")

const FOIL := Color("edc581")
const LIGHT := Color("fff4da")
const PAPER := Color("f1e3c6")
const DIM := Pix.SOFT
const CODEX_BOUNDS := Rect2(228,78,984,654)

const ORDER: Array[String] = [
	"stillness",
	"origin",
	"inversion",
	"certainty",
	"rewind",
	"eclipse",
]

const HINTS := {
	"stillness": "不出牌也能盈利吗？",
	"origin": "让收盘的行情正好归零。",
	"inversion": "开局上涨，试着押跌获利。",
	"certainty": "标准或挑战难度，完成密约。",
	"rewind": "在停手险境中靠出牌转亏为盈。",
	"eclipse": "首页的月亮与铜钟有关。",
}

const CATALOG := {
	"stillness": {
		"num": "Ⅰ",
		"name": "无为",
		"en": "STILLNESS",
		"note": "牌都在手里，钱已落袋。",
	},
	"origin": {
		"num": "Ⅱ",
		"name": "归零",
		"en": "ORIGIN",
		"note": "涨跌相抵，指针回到零。",
	},
	"inversion": {
		"num": "Ⅲ",
		"name": "倒悬",
		"en": "INVERSION",
		"note": "开局看涨，你却押跌赢了。",
	},
	"certainty": {
		"num": "Ⅳ",
		"name": "盲钟",
		"en": "CERTAINTY",
		"note": "钟声落下，你的判断没错。",
	},
	"rewind": {
		"num": "Ⅴ",
		"name": "逆转",
		"en": "COMEBACK",
		"note": "险些触线出局，你硬生生掰了回来。",
	},
	"eclipse": {
		"num": "Ⅵ",
		"name": "观月",
		"en": "ECLIPSE",
		"note": "月光落在铃上。你听见了。",
	},
}


static func sanitize(raw: Variant) -> Array[String]:
	var clean: Array[String] = []
	if not (raw is Array):
		return clean
	for entry: Variant in raw:
		if entry is String and CATALOG.has(entry) and not clean.has(entry):
			clean.append(entry)
	return clean


static func _sum(values: Array[int]) -> int:
	var total := 0
	for v: int in values:
		total += v
	return total


## Evaluate purely from committed settlement facts (never during hover/preview).
## Returns any newly awakened constellation IDs in canonical order.
static func evaluate_settle(
	existing: Array[String],
	deltas: Array[int],
	original: Array[int],
	used_count: int,
	side: int,
	difficulty: int,
	day: int,
	phase: String,
	signed_contract: bool,
	used_check_tonight: bool,
	night_rewound: bool,
	night_saw_risk: bool,
	result: Dictionary
) -> Array[String]:
	var found: Array[String] = []
	if result.is_empty():
		return found
	var liquidated: bool = bool(result.get("liquidated", false))
	var pnl: int = int(result.get("pnl", 0))
	var contract_met: bool = bool(result.get("contract_met", false))
	var close_sum := _sum(deltas)
	var orig_sum := _sum(original)

	if used_count == 0 and not liquidated and pnl > 0:
		_unlock(existing, found, "stillness")
	if not liquidated and close_sum == 0:
		_unlock(existing, found, "origin")
	if not liquidated and pnl > 0 and side == -1 and orig_sum > 0:
		_unlock(existing, found, "inversion")
	if difficulty >= Market.STANDARD and not used_check_tonight and not liquidated:
		if (signed_contract and contract_met) or (day % 4 == 0 and phase != "lost"):
			_unlock(existing, found, "certainty")
	if night_saw_risk and (night_rewound or used_count > 0) and not liquidated and pnl > 0:
		_unlock(existing, found, "rewind")
	return found


static func _unlock(existing: Array[String], found: Array[String], id: String) -> void:
	if not existing.has(id) and not found.has(id):
		found.append(id)


## Quiet, context-sensitive ending heading & reflection — honoring how you played.
static func ending_heading(won: bool, stars: Array[String]) -> String:
	if not won:
		return "钟声已落。"
	if stars.size() >= ORDER.size():
		return "黎明之外。"
	return "天亮了。"


static func ending_reflection(
	won: bool,
	game: RefCounted,
	stars: Array[String],
	run_used_check: bool,
	run_total_cards: int,
	run_nights_settled: int
) -> String:
	if won:
		if stars.size() >= ORDER.size():
			return "六枚隐星齐明。荷官向你欠了欠身。"
		if game.difficulty == Market.CHALLENGE or (game.difficulty == Market.STANDARD and not run_used_check):
			return "第十二声钟响。荷官摘下了单片镜。"
		if run_nights_settled > 0 and run_total_cards <= run_nights_settled:
			return "你留下的牌比打出的多。荷官收起了表。"
		return "窗上的雨痕干了。桌上留着一根黑羽。"
	if game.capital <= 0:
		return "资金用尽。荷官收走了最后一枚筹码。"
	return "目标 $%d，还差 $%d。重试时发同一手牌。" % [game.target, game.target - game.capital]


## Silent top-right constellation seal — only visible once at least 1 star is awake.
static func paint_seal(d: Node2D, r: Rect2) -> void:
	var count: int = d.stars.size()
	if count <= 0:
		return
	var badge_w := 156.0
	var badge_h := 36.0
	var right_margin := 18.0 if d.screen == "title" else 87.0
	var bx := Pix.snap(r.end.x - badge_w - right_margin)
	var by := Pix.snap(r.position.y + (18.0 if d.screen == "title" else 30.0))
	var box := Rect2(bx, by, badge_w, badge_h).intersection(r.grow(-8.0))
	if box.size.x < 60.0 or box.size.y < 24.0:
		return
	d.zones["stars"] = box
	var lit: bool = d.hover == "stars"
	if d.screen != "title":
		Pix.rounded(d, box, Color(Pix.HOLLOW, 0.92), 7, Color(Pix.RIM, 0.6))
	var start_x := box.position.x + 21.0
	var cy := box.position.y + box.size.y * 0.5
	for i in ORDER.size():
		var sx := Pix.snap(start_x + i * 22.0)
		var awake: bool = d.stars.has(ORDER[i])
		if awake:
			Pix.star(d, sx, cy, 6.0, 6.0, LIGHT if lit else FOIL)
			d.draw_rect(Rect2(sx - 1.5, cy - 1.5, 3.0, 3.0), LIGHT)
		else:
			Pix.diamond(d, sx, cy, 3.0, Color(Pix.SOFT, 0.48))
	if lit:
		d._right("观星录   E", box.end.x, box.end.y + 24.0, 168.0, 19, LIGHT, d.bold)


## Whisper-quiet ascending star bloom when a new unspoken truth awakens (no toast box!).
static func paint_bloom(d: Node2D) -> void:
	if d.calm or d.star_bloom_at < 0.0:
		return
	var elapsed: float = d.clock - d.star_bloom_at
	if elapsed < 0.0 or elapsed > 2.6:
		return
	var u := clampf(elapsed / 2.6, 0.0, 1.0)
	var alpha := smoothstep(0.0, 0.14, u) * (1.0 - smoothstep(0.68, 1.0, u))
	var r: Rect2 = d._bounds()
	var cx := Pix.snap(r.end.x - 102.0)
	var cy := Pix.snap(r.position.y + 108.0 - 48.0 * ease(u, 0.45))
	var ray := 9.0 + 9.0 * sin(u * PI)
	Pix.star(d, cx, cy, ray, ray, Color(FOIL, alpha * 0.85))
	Pix.star(d, cx, cy, ray * 0.5, ray * 0.5, Color(LIGHT, alpha))
	# Delicate concentric pixel ring expanding silently
	var ring_r := Pix.snap(12.0 + 30.0 * u)
	var rc := Color(LIGHT, alpha * 0.45)
	d.draw_rect(Rect2(cx - ring_r, cy - 1.5, 3.0, 3.0), rc)
	d.draw_rect(Rect2(cx + ring_r - 3.0, cy - 1.5, 3.0, 3.0), rc)
	d.draw_rect(Rect2(cx - 1.5, cy - ring_r, 3.0, 3.0), rc)
	d.draw_rect(Rect2(cx - 1.5, cy + ring_r - 3.0, 3.0, 3.0), rc)


## Quiet, museum-like Constellation Codex ("观星录").
## Only discovered truths are named; undiscovered stars remain veiled in night.
static func paint_codex(d: Node2D) -> void:
	var r := CODEX_BOUNDS
	Pix.enamel(d, r)
	d._text("观星录", r.position.x + 50.0, r.position.y + 78.0, 43, LIGHT, d.face, 460)
	d._right("%d / %d" % [d.stars.size(), ORDER.size()], r.end.x - 246, r.position.y + 76.0, 118.0, 26, FOIL, d.mono)
	d._button("close", "返回   Esc", r.end.x - 197.0, r.position.y + 33.0, 155.0, 59.0, "bare", 21)

	# Top celestial arc diagram mirroring the 6 sky constellations
	var arc_cx := r.get_center().x
	var arc_cy := r.position.y + 150.0
	var pts: Array[Vector2] = []
	for i in ORDER.size():
		var t := (float(i) / float(ORDER.size() - 1)) * 2.0 - 1.0
		var px := Pix.snap(arc_cx + t * 330.0)
		var py := Pix.snap(arc_cy + t * t * 24.0 - 12.0)
		pts.append(Vector2(px, py))
	for i in ORDER.size() - 1:
		var both: bool = d.stars.has(ORDER[i]) and d.stars.has(ORDER[i + 1])
		var col := Color("edc58188") if both else Color(Pix.RIM, 0.42)
		d.draw_line(pts[i], pts[i + 1], col, 3.0 if both else 1.5, false)
	for i in ORDER.size():
		var awake: bool = d.stars.has(ORDER[i])
		var p := pts[i]
		if awake:
			Pix.star(d, p.x, p.y, 9.0, 9.0, FOIL)
			Pix.diamond(d, p.x, p.y, 3.0, LIGHT)
		else:
			Pix.diamond(d, p.x, p.y, 4.5, Color(Pix.SOFT, 0.48))

	# The missing names stay hidden. The sky and the list share one order.
	for i in ORDER.size():
		var id := ORDER[i]
		var info: Dictionary = CATALOG[id]
		var awake: bool = d.stars.has(id)
		var y := r.position.y + 243.0 + i * 69.0
		var x := r.position.x + 51.0
		d._text(info.num, x, y, 22, FOIL if awake else DIM, d.face, 48)
		if awake:
			Pix.star(d, x + 66, y - 9, 9.0, 9.0, FOIL)
			d._text(info.name, x + 99, y, 29, LIGHT, d.face, 213)
			d._text(info.note, x + 321, y, 23, PAPER, d.ui, 558)
		else:
			Pix.diamond(d, x + 66, y - 9, 3.0, DIM)
			d._text("未收录", x + 99, y, 22, Color(DIM, 0.7), d.face, 204)
			d._text(HINTS[id], x + 321, y, 21, DIM, d.ui, 558)
