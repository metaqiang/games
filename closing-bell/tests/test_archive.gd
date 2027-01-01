extends SceneTree
## Exercise the desk and its real replay save, using an isolated profile.
const Archive := preload("res://archive.gd")
const Market := preload("res://market.gd")
const Languages := preload("res://localization.gd")

class Probe:
	extends "res://desk.gd"
	var labels: Array[String] = []

	func _text(s: String, x: float, y: float, sz: int, color: Color=PAPER, font: Font=null, width: float=0, align: int=0) -> void:
		labels.append(tr_text(s))
		super._text(s, x, y, sz, color, font, width, align)


var failures := 0
var checks := 0
var profile := "/tmp/closing-bell-archive-%d-%d.json" % [OS.get_process_id(),Time.get_ticks_usec()]
var d: Probe


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("Archive failure: ", what)


func _open() -> void:
	if is_instance_valid(d): d.free()
	d = Probe.new()
	d.profile_path = profile
	d.score.playback_enabled = false
	root.add_child(d)
	d.set_process(false)
	d.calm = true
	d.locale = "zh_CN"


func _key(key: Key) -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = key
	d._input(e)


func _frame() -> void:
	d.labels.clear()
	d.queue_redraw()
	await process_frame
	await process_frame


func _catalog() -> void:
	for bad: Variant in [42, null, {}, "card:flip"]:
		_check(Archive.sanitize(bad).is_empty(), "reject non-array")
	var raw := ["card:flip", "card:flip", "relic:flip", "relic:watch", "card:watch", "relic:old", 0, {}, null]
	_check(Archive.sanitize(raw) == ["card:flip", "relic:watch"], "filter by type and remove repeats")
	var full: Array[String] = []
	for item: Array in Market.CARDS: full.append("card:" + item[0])
	for item: Array in Market.RELICS: full.append("relic:" + item[0])
	_check(Archive.sanitize(full) == full, "all item IDs")
	var words: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/lang_archive.json"))
	for i in range(1, Languages.CODES.size()):
		d.locale = Languages.CODES[i]
		for word: String in words:
			_check(d.tr_text(word) == words[word][i - 1], d.locale + " " + word)
	d.locale = "zh_CN"
	for locale in ["zh_CN","zh_TW"]:
		d.locale=locale
		_check(d.tr_text("押涨")=="做多" and d.tr_text("押跌")=="沽空",locale+" desk directions")
	d.locale="zh_CN"


func _browse() -> void:
	d._action("menu")
	await _frame()
	_check(d.zones.has("archive") and d.zones.has("language") and not d.zones.has("seed_copy"), "home settings")
	d._action("archive")
	await _frame()
	_check(d.overlay == "archive" and d.zones.has("arc_close") and not d.zones.has("quit"), "modal")
	_check(d.labels.has("未收录") and not d.labels.has(Market.CARDS[0][1]), "hidden card")
	_key(KEY_LEFT)
	_check(d.archive.index == Market.CARDS.size()-1, "wrap to last")
	_key(KEY_DOWN)
	_check(d.archive.index == (Market.CARDS.size()-1)%Archive.COLS, "wrap down")
	_key(KEY_UP)
	_check(d.archive.index == Market.CARDS.size()-1, "wrap up")
	d._action("arc_tab_1")
	await _frame()
	_check(d.zones.has("arc_entry_11") and not d.zones.has("arc_entry_12"), "relic slots")
	d._action("arc_entry_7")
	d._action("arc_entry_99")
	d._action("arc_tab_-1")
	_check(d.archive.page == 1 and d.archive.index == 7, "ignore invalid hits")
	_key(KEY_E)
	await _frame()
	_check(d.archive.page == 2 and d.labels.has(Archive.STAR_HINT.stillness), "hidden star hint")
	_key(KEY_ESCAPE)
	_check(d.overlay == "menu", "return to settings")
	d._action("help")
	await _frame()
	d._save()
	_check(d.archive_ids.is_empty(), "practice never unlocks")
	d._action("close")
	d._action("close")


func _ownership() -> void:
	d.palette_chosen = true
	d.seed_text = "1"
	d.seed_version=5 # Legacy fixture has a known night-two relic.
	d._start(false)
	var owned: Array[String] = []
	for card: Dictionary in d.game.hand: owned.append("card:" + card.id)
	_check(d.archive_ids == owned, "only actual opening hand")
	d._action("menu")
	await _frame()
	_check(d.zones.has("deck") and d.zones.has("archive") and d.zones.has("seed_copy"), "run settings")
	d._action("close")
	for pick in [0, 2]:
		d._action("settle")
		_check(d.archive_ids == owned, "offered items stay hidden")
		var chosen: Dictionary = d.game.rewards[pick]
		owned.append(chosen.kind + ":" + chosen.id)
		d._action("pick%d" % pick)
		_check(d.archive_ids == owned, "only the chosen reward")
	_check(Archive._count(d, 0) == 4 and Archive._count(d, 1) == 1, "cards and relics counted separately")
	var run := d.game.serialize()
	_open()
	_check(d.archive_ids == owned and d.game.serialize() == run, "replay and collection round trip")
	d._action("archive")
	_key(KEY_2)
	await _frame()
	_check(d.labels.has(d.game.relics[0].name) and d.labels.has(d.tr_text(d.game.relics[0].desc).split("\n")[0]), "owned relic details")
	d._action("arc_close")
	_check(d.overlay.is_empty() and d.game.serialize() == run, "view is read-only")
	d._start(false)
	for id: String in owned: _check(d.archive_ids.has(id), "persistent across runs " + id)


func _run() -> void:
	_open()
	_catalog()
	await _browse()
	await _ownership()
	d.free()
	for suffix in ["", ".bak", ".new"]:
		if FileAccess.file_exists(profile + suffix): DirAccess.remove_absolute(profile + suffix)
	print("Archive: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
