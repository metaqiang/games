extends SceneTree
## Render real screens in an isolated profile and verify both dynamic labels
## and every field in the rules catalog. No connection or font service needed.
const Market = preload("res://market.gd")
const Hand = preload("res://hand.gd")
const Languages = preload("res://localization.gd")
const Advice = preload("res://advice.gd")

class Probe:
	extends "res://desk.gd"
	var labels := {}

	func _text(s: String, x: float, y: float, sz: int, color: Color=PAPER, font: Font=null, width: float=0, align: int=0) -> void:
		labels[s] = tr_text(s)
		super._text(s, x, y, sz, color, font, width, align)


var d: Probe
var errors := 0
var count := 0
var path := "/tmp/bell-language-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var han := RegEx.create_from_string("[一-鿿]")
var slots := RegEx.create_from_string("\\{[0-9]+\\}")


func _check(ok: bool, what: String) -> void:
	count += 1
	if not ok:
		errors += 1
		if errors <= 60: printerr("FAIL ", what)


func _open() -> void:
	if is_instance_valid(d): d.free()
	d = Probe.new()
	d.profile_path = path
	d.score.playback_enabled = false
	root.add_child(d)
	d.set_process(false)
	d.elapsed = 1


func _key(key: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = key
	e.pressed = true
	d._input(e)


func _frame() -> void:
	d.queue_redraw()
	await process_frame
	await process_frame


func _profile() -> void:
	_check(Languages.initial_locale("zh-Hant-US") == "zh_TW", "Hant")
	_check(Languages.initial_locale("zh_Hans_HK") == "zh_CN", "Hans overrides region")
	_check(Languages.initial_locale("pt_PT") == "pt_BR", "Portuguese")
	_check(Languages.initial_locale("it_IT.UTF-8") == "it", "Italian")
	_check(Languages.initial_locale("sv_SE") == "en", "unsupported locale")
	d.locale = "zh_CN"
	_key(KEY_L)
	await _frame()
	_check(d.overlay == "language" and not d.zones.has("new"), "modal language selector")
	for code: String in Languages.CODES:
		_check(d.zones.has("lang_" + code), code + " displayed")
	_key(KEY_RIGHT)
	_key(KEY_RIGHT)
	_key(KEY_ENTER)
	_check(d.locale == "en" and d.overlay == "", "keyboard selection")
	_open()
	_check(d.locale == "en" and not d.palette_chosen, "saved independently of first run")
	_check(d.game.start(2026), "seeded run")
	d.palette_chosen = true
	d._go_trade()
	var first := d.game.serialize()
	d._action("menu")
	_key(KEY_L)
	_key(KEY_ESCAPE)
	_check(d.overlay == "menu" and d.locale == "en", "cancel to settings")
	d._action("language")
	d._action("lang_ja")
	_check(d.overlay == "menu" and d.locale == "ja", "choose language in settings")
	_open()
	_check(d.locale == "ja" and d.game.serialize() == first, "switch preserves saved run")
	d._action("lang_ru")
	_check(d.locale == "ja", "selection outside modal ignored")


func _clean(code: String, source: String, output: String) -> void:
	_check(not output.is_empty() and not slots.search(output), code + " placeholder in " + source)
	if code not in ["ja", "zh_CN", "zh_TW"] and source not in Languages.NAMES:
		_check(not han.search(output), code + ": " + source + " -> " + output)


func _fonts(rows: Dictionary) -> void:
	# Check text against the exact fonts and fallbacks configured by Desk.
	# Relying on installed system fonts would hide missing glyphs on a build PC.
	var chars := {}
	var strings := Languages.NAMES.duplicate()
	strings.append_array(["做多","沽空"])
	for key: String in rows:
		strings.append(key)
		strings.append_array(rows[key])
	for s: String in strings:
		for i in s.length():
			var ch := s.unicode_at(i)
			if ch > 32: chars[ch] = true
	for ch: int in chars:
		var covered: bool = d.bold.base_font.has_char(ch)
		for fallback: Font in d.bold.fallbacks:
			if covered: break
			covered = fallback.has_char(ch)
		_check(covered, "missing UI glyph " + String.chr(ch))
	var digits := "0123456789+$−-"
	var terminal: Font = d.terminal
	for i in digits.length():
		_check(terminal.has_char(digits.unicode_at(i)), "missing monitor glyph " + digits[i])
		_check(d.prize.has_char(digits.replace("−","-").unicode_at(i)), "missing settlement glyph " + digits[i])


func _dictionary() -> void:
	var rows := {}
	for file: String in Languages.FILES:
		var name := "res://data/%s.json" % file
		_check(FileAccess.file_exists(name), "missing " + name)
		if not FileAccess.file_exists(name): continue
		var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(name))
		for source: String in table:
			var values: Array = table[source]
			_check(values.size() == Languages.CODES.size() - 1, "row length " + source)
			for i in values.size():
				var value: String = values[i]
				_check(not value.strip_edges().is_empty(), "empty row " + source)
				for hit: RegExMatch in slots.search_all(source):
					_check(value.contains(hit.get_string()), "lost placeholder in " + source + " → " + value)
				for hit: RegExMatch in slots.search_all(value):
					_check(source.contains(hit.get_string()), "extra placeholder in " + source)
			rows[source] = values
	_fonts(rows)
	var required: Array = ["收盘之前", "种子或局码", "复制局码","印务局","升级","手牌","抽牌堆","弃牌堆",
			"杠杆","四倍","升级一张牌","选一张牌升级","押双倍或四倍少交 $5 手续费"]
	for template: String in ["手续费 ${0}", "${0}/点"]:
		_check(rows.has(template), "missing terminal template " + template)
	for pool: Array in [Market.CARDS, Market.RELICS, Market.CONTRACTS]:
		for row: Array in pool: required.append_array([row[1], row[2]])
	for strings: Array in [Hand.RULES.values(), Market.DIFFICULTIES, Market.BOSS_NAMES, Market.BOSS_RULES,
			Advice.BASICS.values(), Advice.BOUNTY.values(), Advice.LEVERAGE.values()]:
		required.append_array(strings)
	for group: Dictionary in [Advice.AUDITS, Advice.PAIRS]:
		for table: Dictionary in group.values(): required.append_array(table.values())
	for study: Dictionary in d.studies.book: required.append_array([study.name, study.insight])
	for key: String in required: _check(rows.has(key), "missing rule " + key)
	for code: String in Languages.CODES:
		d.locale = code
		for key: String in required:
			_clean(code, key, d.tr_text(key))
		for key: String in ["把第 4 根变成 +7", "轻松 · 3 根 K 线", "牌库  14", "可出 2 张", "手续费 $8", "$2/点",
				"每次打出，结算 +$5","×2 / ×4 手续费 −$5","四倍每点 $4，手续费 $56，亏 2 点停手",
				"停手线  ×1 −8  /  ×2 −3  /  ×4 −2","出牌不变，改选押跌四倍，还能剩 $35。"]:
			_clean(code, key, d.tr_text(key))
		if code in ["zh_CN","zh_TW"]:
			_check(d.tr_text("押涨")=="做多" and d.tr_text("押跌")=="沽空","Chinese position names")
			for label: String in ["押涨时，想办法把合计变大","押跌时，想办法把合计变小","押涨或押跌"]:
				_check(not d.tr_text(label).contains("押"),"Chinese positions inside lessons")
		if code == "en":
			_check(d.tr_text("手续费 $8") == "Fee $8" and d.tr_text("$2/点") == "$2/pt", "office stake and fees")
			_check(d.tr_text("把第 4 根变成 +7") == "Set candle 4 to +7", "numbered template")
			_check(d.tr_text("牌库  14").contains("14"), "number retained")
			_check(d.tr_text("02   /   翻面").contains("Flip"), "translated fragment")
			_check(d.tr_text("第 12 夜    /    破晓    ·    标准 · 5 根 K 线").contains("Night 12"), "night in compound label")
	d.locale = "zh_CN"
	_check(d.tr_text("翻面") == "翻面", "source language after cache changes")


func _screens(code: String) -> void:
	d.labels.clear()
	d.locale = code
	d._change()
	d.stars.clear()
	_check(d.game.start(2026), code + " seeded run")
	d.screen = "title"
	for menu: String in ["", "palette", "menu", "language", "setup"]:
		d.overlay = menu
		await _frame()
	d.overlay = "study"
	for page in d.studies.book.size():
		d.studies.go(page)
		await _frame()
		d.studies.solved = true
		await _frame()
	d._go_trade()
	d.guidebook.open(d)
	d.overlay = "help"
	for page in d.guidebook.SUBJECTS.size():
		d.guidebook._reset(page)
		await _frame()
		d.guidebook.act("guide_try", d)
		await _frame()
		if page==2 or page==4:
			d.guidebook.act("guide_try", d)
			await _frame()
		if page==4:
			d.guidebook.act("guide_try", d)
			await _frame()
	d.guidebook.keys = true
	await _frame()
	d.overlay = ""
	for night in Market.LAST_DAY:
		d._go_trade()
		await _frame()
		d._action("card0")
		d.aim = 1
		await _frame()
		_key(KEY_ESCAPE)
		if night == 1:
			d._action("contract")
			await _frame()
			d._action("contract")
		d._action("deck")
		await _frame()
		d._action("close")
		_check(Market.Route._trade(d.game), "trade")
		d._go_trade()
		await _frame()
		d._action("details")
		await _frame()
		d._action("close")
		if d.game.phase != "reward": break
		if d.game.needs_route():
			d._action("route2" if night==0 else "route1")
			await _frame()
		d.hover = "pick0"
		await _frame()
		if d.game.can_bounty():
			for id in ["reroll", "bounty"]:
				d.hover = id
				await _frame()
				d._action(id)
				await _frame()
				d._action("keep")
		_check(d.game.pick(2 if d.game.day <= Market.MAX_RELICS else 0), "draft")
	d.game.restart()
	while d.game.phase == "trade":
		var side := 1 if d.game.preview(1, 1).pnl < d.game.preview(-1, 1).pnl else -1
		d.game.settle(side, 1)
		if d.game.needs_route(): d.game.choose_route(1)
		if d.game.phase == "reward": d.game.pick(0)
	d._go_trade()
	await _frame()
	d.stars.assign(d.Epiphany.ORDER)
	d._action("stars")
	await _frame()
	for key: String in d.labels:
		if not key.is_empty(): _clean(code, key, d.labels[key])
	print(code, " rendered ", d.labels.size(), " distinct labels")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_open()
	await _profile()
	_dictionary()
	for code: String in Languages.CODES:
		await _screens(code)
	d.free()
	if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	if FileAccess.file_exists(path + ".bak"): DirAccess.remove_absolute(path + ".bak")
	print("Languages: ", count, " checks, ", errors, " failures")
	quit(int(errors > 0))
