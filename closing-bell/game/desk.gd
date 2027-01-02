extends Node2D

## A desk is drawn in one design space. Hit boxes use the same canvas transform.
const Itinerary = preload("res://itinerary.gd")
const Office = preload("res://rain_office.gd")
const Market = preload("res://market.gd")
const Archive = preload("res://archive.gd")
var controls := preload("res://desk_input.gd").new()
var office: Office
var archive := Archive.new()
var archive_ids: Array[String] = []
var seed_text := ""
var seed_version := Market.VERSION
var seed_focus := false
const Foley = preload("res://foley.gd")
const Marquee = preload("res://marquee.gd")
const Hand = preload("res://hand.gd")
const OrderTicket = preload("res://order_ticket.gd")
const Engraving = preload("res://engraving.gd")
const Preferences = preload("res://preferences.gd")
const RunSetup = preload("res://run_setup.gd")
const Cues = preload("res://table_cues.gd")
const Lessons = preload("res://lessons.gd")
const RED := Color("ae273d")
const JADE := Color("0e6e58")
const Reward = preload("res://reward.gd")
const Pix = preload("res://pixel_ui.gd")
const Advice = preload("res://advice.gd")
const Epiphany = preload("res://epiphany.gd")
const Languages = preload("res://localization.gd")
const STRIKE := 0.115
const BEAT := 0.155
const IVORY := Color("fff4da")
const CABINET := preload("res://cabinet.png")
const PAPER := Color("f1e3c6")
const HOT := Color("d93b30")
const COOL := Color("4fd98b")
const GOLD := Color("e8a849")
const DIM := Pix.SOFT
const INK := Pix.INK
const FRAME := Color("96794f")
const ALL := Rect2(0,0,1440,810)
const SAVE := "user://night.json"
const SkillIcons = preload("res://skill_icons.gd")
const TREASURES := preload("res://relics.png")

const Stage = preload("res://exchange.gd")
var apparatus := Stage.new()
var review := ""
var dial := 0.0
var coins_at := -20.0
var game := Market.new()
var preparing: Thread
var candidate: Market
var candidate_daily := false
var studies := preload("res://studies.gd").new()
var guidebook := preload("res://fieldguide.gd").new()
var languages := Languages.new()
var locale: String:
	get: return languages.locale
	set(value): languages.set_language(value)
# One player preference shared by every run, never part of a market seed.
var palette_chosen := false
var green_up := false
var pending_entry := ""
var up_color: Color:
	get: return COOL if green_up else HOT
var down_color: Color:
	get: return HOT if green_up else COOL
var up_ink: Color:
	get: return JADE if green_up else RED
var down_ink: Color:
	get: return RED if green_up else JADE

func _amount_color(value: int, on_paper: bool=false) -> Color:
	if value==0: return INK if on_paper else IVORY
	if on_paper: return up_ink if value>0 else down_ink
	return up_color if value>0 else down_color

var teaching := true
var expanded := false
var new_prize := ""
var first_copy := false
var lesson := ["",""]
var cue_target := ""
var cue_area := Rect2()
var turned_card := -1
var turning_at := -10.0
var drawn_slot := -1
var drawn_at := -10.0
var played_reshuffled := false
var vfx_card := ""
var vfx_origin := -1
var vfx_before: Array[int] = []
var vfx_after: Array[int] = []
var vfx_targets: Array[int] = []
var vfx_at := -10.0
var rewound_card := -1
var hover_at := -10.0
var key_aim := false
var played_at := -10.0
var impact_at := -10.0
var rewound_at := -10.0
var opened_from_menu := false
var title_index := 0
var stars: Array[String] = []
var night_rewound := false
var night_saw_risk := false
var legacy_checked_night := false
var run_used_check := false
var run_total_cards := 0
var run_nights_settled := 0
var moon_link := -1.0
var eclipse_at := -10.0
var star_bloom_at := -10.0

func coaching() -> bool:
	return teaching and game.day>=1 and (game.day<=4 or game.bounty_active) and screen=="trade"

func _simple_ticket() -> bool:
	return coaching() and not expanded and game.day==1 and game.plays()<2 and reel<0 and side==1 and stake==1 and not game.preview(side,stake).liquidated

var foley := Foley.new()
var score := preload("res://score.gd").new()
var music_on := true
var thinking := 0.0
var ui: Font
var face: Font
var mono: Font
var terminal: Font = preload("res://fonts/terminal.ttf")
var prize: Font
var tube: Font
var bold: Font
var zones: Dictionary = {}
var hover := ""
var screen := "title"
var overlay := ""
var clock := 0.0
var elapsed := 0.0
var side := 1
var stake := 1
var selected := -1
var aim := -1
var lift := 0.0
var previous: Array[int] = []
var title_ring := -1.0
var ring_entry := false
var thud := false
var pending_spend := ""
var press_key := ""
var key_at := -1.0
var key_caps: Dictionary = {}
var holding_key := false
var press_index := -1
var pressed_card := -1
var press_point := Vector2.ZERO
var pointer := Vector2.ZERO
var dragging := false
var _offset := 0.0

func viewport_size() -> Vector2:
	return get_viewport_rect().size

func _resize() -> void:
	_cancel_window_gestures()
	position = (viewport_size()-ALL.size)*0.5
	if office: office.resize(self)
	queue_redraw()

func _bounds() -> Rect2:
	return Rect2(-position,viewport_size()).grow(1.0)

func _now() -> float:
	return 0.0 if calm else clock

var muted := false
var calm := false
var best := 0
var victories := 0
var ledger: Array = []
var daily := false
var next_daily := false
var next_difficulty := Market.STANDARD
var next_candles := Market.DEFAULT_CANDLES
var preferred_setup := Vector2i(Market.STANDARD,Market.DEFAULT_CANDLES)
var save_error := false
var _unreadable_profile := false
var leaving := false
var profile_path := SAVE
var reel := -1.0
var tick := -1
var reel_streak := 0
var reel_detail := -1
var reel_verdict := false
var tick_at := -10.0
var verdict_at := -10.0
var verdict_pnl := 0
var alert := ""
var alert_time := 0.0

# Engraved print faces: Playfair Display (variable wght, lining figures) paired
# with LXGW WenKai (CJK) and Gowun Batang (Korean). Keep CRT bitmap faces private.
func _cut(base: Font, weight: int, embolden: float = 0.0, lining: bool = false) -> FontVariation:
	var cut := FontVariation.new()
	cut.base_font = base
	if weight > 0: cut.variation_opentype = {0x77676874: float(weight)} # OpenType wght
	if embolden > 0.0: cut.variation_embolden = embolden
	if lining: cut.opentype_features = {0x6C6E756D: 1} # OpenType lnum (lining numerals)
	return cut

func _type(weight: int, tracking: int = 0) -> FontVariation:
	var heavy := weight >= 620
	var embolden := 0.14 if weight >= 740 else 0.0
	var ink := _cut(preload("res://fonts/press_latin.ttf"), weight, 0.0, true)
	var cjk: Font = preload("res://fonts/press_serif_bold.ttf") if heavy else preload("res://fonts/press_serif.ttf")
	var kr: Font = preload("res://fonts/press_serifkr_bold.ttf") if heavy else preload("res://fonts/press_serifkr.ttf")
	ink.fallbacks = [_cut(cjk, 0, embolden), _cut(kr, 0, embolden)]
	ink.spacing_glyph = tracking
	return ink

func engrave(s: String, x: float, y: float, width: float, sz: int, ink: Color, font: Font) -> void:
	# A polished lower edge catches the lamp just below the dark cut.
	_mid(s, x+.35, y+1.05, width, sz, Color("fff1a8",ink.a*.53), font)
	_mid(s, x, y-.45, width, sz, Color("210f03",ink.a*.64), font)
	_mid(s, x, y, width, sz, ink, font)

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	ui = _type(530)
	bold = _type(660)
	face = _type(760, 1)
	mono = _type(650)
	prize = _type(790)
	var hangul := preload("res://fonts/hangul.gd").build()
	var symbols := preload("res://fonts/pixel_fallback.gd").build()
	hangul.allow_system_fallback = false
	symbols.allow_system_fallback = false
	var dots := FontVariation.new()
	dots.base_font = preload("res://fonts/moonquay_text.ttf")
	dots.fallbacks = [preload("res://fonts/crt_pixel_16.ttf"), preload("res://fonts/ark_pixel_12px_zh_cn.ttf"), hangul, symbols]
	tube = dots
	terminal.fallbacks = dots.fallbacks
	if DisplayServer.get_name() != "headless":
		office = Office.new()
		office.install(self)
	_resize()
	get_viewport().size_changed.connect(_resize)
	_load_profile()
	if office and not palette_chosen: green_up = true
	foley.set_quiet(muted or DisplayServer.get_name() == "headless")
	add_child(foley)
	add_child(score)
	get_tree().auto_accept_quit = false
	get_window().close_requested.connect(_leave)

func _leave() -> void:
	if leaving:
		return
	leaving = true
	foley.set_quiet(true)
	score.silence()
	set_process_input(false)
	# Let the mixer consume the final stop command before tearing down the streams.
	await get_tree().create_timer(0.16).timeout
	get_tree().quit()


# Validate the whole checkpoint before accepting its preferences or counters.
# Market.restore rejects an illegal replay without changing the live game.
func _read_profile(path: String) -> Variant:
	if not FileAccess.file_exists(path): return null
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK or not parser.data is Dictionary:
		return null
	var record: Dictionary = parser.data
	if record.has("run") and (not record.run is Dictionary or not game.restore(record.run)):
		return null
	return record


func _load_profile() -> void:
	var primary := FileAccess.file_exists(profile_path)
	var pending := profile_path + ".new"
	var backup := profile_path + ".bak"
	# A deleted profile is a fresh start. A backup alone must never resurrect it.
	if not primary and not FileAccess.file_exists(pending): return
	var parsed: Variant = _read_profile(profile_path)
	if parsed == null and primary:
		# Prefer the committed mirror to a possibly stale, uncommitted draft.
		parsed = _read_profile(backup)
		if parsed != null:
			# Keep the backup intact until the repaired file is in place.
			save_error = DirAccess.copy_absolute(backup, pending) != OK \
				or DirAccess.rename_absolute(pending, profile_path) != OK
	if parsed == null:
		parsed = _read_profile(pending)
		if parsed == null:
			_unreadable_profile = true
			save_error = true
			return
		_commit_profile()
	var record: Dictionary = parsed
	if record.get("locale") is String: locale = record.locale
	palette_chosen = record.get("green_up") is bool
	green_up = is_same(record.get("green_up"),true)
	teaching = not is_same(record.get("teaching"),false)
	muted = is_same(record.get("mute"),true)
	music_on = not is_same(record.get("music"),false)
	calm = is_same(record.get("calm"),true)
	best = maxi(0, int(str(record.get("best",0))))
	victories = maxi(0, int(str(record.get("wins",0))))
	stars = Epiphany.sanitize(record.get("stars", []))
	archive_ids = Archive.sanitize(record.get("archive", []))
	_remember()
	if Market.valid_setup(record.get("difficulty"),record.get("candles")):
		preferred_setup = Vector2i(int(record.difficulty),int(record.candles))
	if record.has("run"):
		daily = is_same(record.get("daily"),true)
		night_rewound = is_same(record.get("rewound"), true)
		night_saw_risk = is_same(record.get("saw_risk"), true)
		# Older profiles can carry a checked order. Keep only its history for
		# constellation eligibility, never the order or its projected payout.
		var legacy_order: Variant = record.get("checked_order")
		legacy_checked_night = game.phase == "trade" and (is_same(record.get("legacy_checked_night"), true) \
			or (legacy_order is String and not legacy_order.is_empty()))
		run_used_check = legacy_checked_night or is_same(record.get("used_check", game.day > 1), true)
		run_nights_settled = game.day - int(game.phase == "trade")
		var total_cards: Variant = record.get("cards_played")
		if Market._in_range(total_cards, 0, run_nights_settled * Market.MAX_PLAYS):
			run_total_cards = int(total_cards)
		else:
			run_total_cards = run_nights_settled * Market.MAX_PLAYS
		side = -1 if str(record.get("side")).to_float() == -1 else 1
		var saved_stake := str(record.get("stake")).to_float()
		stake = int(saved_stake) if saved_stake in game.stakes() else 1
		if record.get("ledger") is Array:
			for v: Variant in record.ledger.slice(0,12):
				if v is float or v is int:
					ledger.append(int(v))

func _remember() -> void:
	for pool: Array in [game.deck,game.relics]:
		for item: Dictionary in pool:
			var id := str(item.kind) + ":" + str(item.id)
			if not archive_ids.has(id): archive_ids.append(id)

func _save() -> void:
	# An unrelated preference change must not replace a damaged run. Only
	# starting a new game may supersede it if all recovery paths have failed.
	if _unreadable_profile and game.phase == "": return
	var data := {"music":music_on,"teaching":teaching,"mute":muted,"calm":calm,"best":best,"wins":victories,"ledger":ledger,
		"locale":locale,
		"daily":daily,"side":side,"stake":stake,
		"difficulty":preferred_setup.x,"candles":preferred_setup.y}
	_remember()
	if not archive_ids.is_empty(): data.archive = archive_ids.duplicate()
	if not stars.is_empty(): data.stars = stars.duplicate()
	if palette_chosen: data.green_up = green_up
	if game.phase != "":
		data.run = game.serialize()
		data.used_check = run_used_check
		data.cards_played = run_total_cards
		data.saw_risk = night_saw_risk
		data.rewound = night_rewound
		if legacy_checked_night: data.legacy_checked_night = true
	var file := FileAccess.open(profile_path + ".new",FileAccess.WRITE)
	save_error = true
	if file == null:
		return
	var text := JSON.stringify(data)
	var written := file.store_string(text)
	file.flush()
	var error := file.get_error()
	file.close()
	if written and error == OK and FileAccess.get_file_as_string(profile_path + ".new") == text:
		_commit_profile()


func _commit_profile() -> void:
	save_error = DirAccess.rename_absolute(profile_path + ".new", profile_path) != OK
	if not save_error:
		_unreadable_profile = false
		# Mirror the committed replay, not the previous hand. Falling back to
		# the pre-claim state would put a paid reward back on the table.
		DirAccess.copy_absolute(profile_path, profile_path + ".bak")

func _awaken_stars(new_ids: Array[String], allow_save := true) -> void:
	var added := false
	for id: String in new_ids:
		if Epiphany.CATALOG.has(id) and not stars.has(id):
			stars.append(id)
			added = true
	if not added:
		return
	star_bloom_at = clock
	foley.cue("epiphany")
	if allow_save and (office or palette_chosen or FileAccess.file_exists(profile_path)):
		_save()

func counting() -> bool:
	return reel>=0 and reel<STRIKE+(game.last.exit+1)*BEAT

func tally_amount() -> int:
	if not counting(): return game.last.pnl
	return 0 if tick<0 else game.last.path[tick]*game.last.stake

func _exit_tree() -> void:
	if preparing:
		preparing.wait_to_finish()
		preparing = null

func _process(dt: float) -> void:
	if preparing and not preparing.is_alive():
		var ready_to_play:bool = preparing.wait_to_finish()
		preparing = null
		if ready_to_play and not leaving:
			game = candidate
			if not candidate_daily: preferred_setup = Vector2i(game.difficulty,game.candles)
			_seat(candidate_daily)
		elif not leaving:
			_msg("未找到可通关的行情，请重新开局")
		candidate = null
	clock += dt
	elapsed += dt
	if moon_link >= 0.0:
		moon_link += dt
		if moon_link >= 6.5:
			moon_link = -1.0
	score.mix_desk(self,dt)
	if screen=="trade" and overlay=="" and reel<0 and game.day==1 and game.plays()==1:
		if aim>=0 and selected>=0: thinking=0.0
		else: thinking+=dt
	lift = maxf(0, lift - dt*3.2)
	alert_time -= dt
	if title_ring >= 0.0:
		if title_ring < STRIKE and title_ring+dt >= STRIKE:
			foley.cue("bell")
		title_ring += dt
		if ring_entry and title_ring >= 0.28:
			ring_entry = false
			if screen == "title" and overlay == "": _action("deal")
		if title_ring >= 1.0: title_ring = -1
	if reel >= 0:
		reel += dt
		var candles_end: float = STRIKE + (game.last.exit + 1) * BEAT
		var detail_count: int = game.last.details.size()
		var detail_step: float = minf(0.22, 0.56 / maxf(1.0, float(detail_count)))
		var details_end: float = candles_end + detail_count * detail_step
		var duration: float = details_end + 1.65
		if not thud and reel >= STRIKE:
			foley.cue("bell")
			thud = true
		var candle := floori((reel - STRIKE) / BEAT)
		if candle > tick and tick < game.last.exit:
			tick = mini(candle, game.last.exit)
			tick_at = clock
			var step_val: int = game.deltas[tick] * side * stake
			if game.last.liquidated and tick == game.last.exit:
				reel_streak = 0
				foley.cue("breaker")
			else:
				reel_streak = reel_streak + 1 if step_val > 0 else 0
				foley.tally(tick, step_val, game.candles, reel_streak)
		if detail_count > 0 and reel >= candles_end and reel < details_end:
			var next_detail := mini(detail_count - 1, floori((reel - candles_end) / detail_step))
			if next_detail > reel_detail:
				reel_detail = next_detail
				var val: int = game.last.details[reel_detail].value
				foley.cue("cash" if val > 0 else "ticker")
		if not reel_verdict and reel >= details_end:
			reel_verdict = true
			verdict_at = clock
			verdict_pnl = game.last.pnl
			_verdict_cue()
		if reel >= duration: _finish()
	if office: office.advance(self, dt)
	queue_redraw()

func _verdict_cue() -> void:
	if game.phase == "lost" or game.last.pnl < 0:
		foley.cue("loss")
	elif game.phase == "won" or game.day % 4 == 0 or game.last.pnl >= 24:
		foley.cue("jackpot")
	else:
		foley.cue("cash" if game.last.pnl > 0 else "stamp")

func _finish() -> void:
	var already_sounded := reel_verdict
	reel = -1
	reel_streak = 0
	reel_detail = -1
	reel_verdict = false
	screen = game.phase
	if not already_sounded:
		_verdict_cue()
	_change()

func _change() -> void:
	controls.clear()
	pending_spend = ""
	new_prize = ""
	first_copy = false
	title_index=0
	impact_at=-10.0
	_clear_drag()
	opened_from_menu = false
	expanded = false
	thinking = 0.0
	key_aim = false
	played_at = -10.0
	rewound_at = -10.0
	moon_link = -1.0
	eclipse_at = -10.0
	coins_at = -20.0
	apparatus.chime_at = -20.0
	turned_card = -1
	drawn_slot = -1
	drawn_at = -10.0
	played_reshuffled = false
	vfx_card = ""
	vfx_origin = -1
	vfx_before.clear()
	vfx_after.clear()
	vfx_targets.clear()
	vfx_at = -10.0
	rewound_card = -1
	hover_at = -10.0
	elapsed = 0.0
	title_ring = -1.0
	ring_entry = false
	previous.clear()
	zones.clear()
	hover = ""
	selected = -1
	aim = -1
	overlay = ""
	lift = 0.0
	alert_time = 0
	queue_redraw()

func _running() -> bool:
	return game.phase == "trade" or game.phase == "reward"

func _start(is_daily: bool, replay: bool = false) -> void:
	if preparing: return
	if replay:
		game.restart()
	else:
		var run_seed := int(Time.get_date_string_from_system().replace("-","")) if is_daily else (randi() if seed_text.is_empty() else seed_text.to_int())
		var level := Market.STANDARD if is_daily else next_difficulty
		var count := Market.DEFAULT_CANDLES if is_daily else next_candles
		var version := Market.VERSION if is_daily or seed_text.is_empty() else seed_version
		# Search on a private market while the camera leaves the window.
		# Tools which step the desk manually have no live process loop.
		if office and is_processing():
			candidate = Market.new()
			candidate_daily = is_daily
			preparing = Thread.new()
			if preparing.start(candidate._start_version.bind(run_seed,level,count,version)) == OK:
				if not calm:
					if overlay not in Preferences.PAGES: _change()
					foley.cue("click")
				return
			preparing = null
			candidate = null
		if not game._start_version(run_seed,level,count,version):
			_msg("未找到可通关的行情，请重新开局")
			return
		if not is_daily: preferred_setup = Vector2i(level,count)
	_seat(is_daily)

func _seat(is_daily: bool) -> void:
	daily = is_daily
	legacy_checked_night = false
	night_rewound = false
	night_saw_risk = false
	run_used_check = false
	run_total_cards = 0
	run_nights_settled = 0
	ledger.clear()
	side = 1
	stake = 1
	screen = "trade"
	_change()
	_save()
	foley.cue("paper")

func _ask_new(is_daily: bool) -> void:
	if _running():
		next_daily = is_daily
		overlay = "confirm"
	else:
		_start(is_daily)

func _go_trade() -> void:
	screen = game.phase
	if screen == "trade" and not game.deltas.is_empty() and game.preview(side, stake).liquidated:
		night_saw_risk = true
	_change()
	foley.cue("paper")

func _msg(message: String) -> void:
	alert = message
	alert_time = 2.2

func _offer_in_room() -> bool:
	return office != null and screen == "reward" and not game.needs_route() and overlay == ""

func _map_in_room() -> bool:
	return office != null and game.has_routes() and (overlay == "itinerary" or (screen == "reward" and game.needs_route() and overlay == ""))

func _zone_at(p: Vector2) -> String:
	if office and overlay in Preferences.PAGES:
		return office.terminal_at(self,p)
	if _map_in_room():
		var map_id: String = office.map_at(self, p)
		if not map_id.is_empty():
			return map_id
		for id: String in ["help", "menu"]:
			if zones.has(id) and zones[id].has_point(p):
				return id
		return ""
	if _offer_in_room():
		var crt_id: String = office.terminal_at(self, p)
		if not crt_id.is_empty():
			return crt_id
		var pick_id: String = office.card_at(self, p)
		if not pick_id.is_empty():
			return pick_id
	if office and overlay=="" and selected>=0 and zones.has("bar0"):
		var pixel:=office.tube_pixel(p)
		if Rect2(80,58,730,300).has_point(pixel):
			return "bar%d"%floori((pixel.x-80.)*game.candles/730.)
	if office and overlay=="" and screen=="trade":
		var hand_id: String = office.card_at(self, p)
		if not hand_id.is_empty():
			return hand_id
	# A direct click on the instruction is the same as clicking its subject.
	if not cue_target.begins_with("bar") and cue_target in zones and cue_area.has_point(p) and overlay=="":
		return cue_target
	for id: String in zones:
		if id.begins_with("bar") and (selected<0 or (office and overlay=="")): continue
		if zones[id].has_point(p):
			return id
	if cue_target.begins_with("bar") and cue_target in zones and cue_area.has_point(p) and overlay=="":
		return cue_target
	return ""

func _clear_drag() -> void:
	holding_key = false
	dragging = false
	press_index = -1

func _outside_page(point: Vector2) -> bool:
	if overlay in Preferences.PAGES:
		if office:
			return not Rect2(Vector2.ZERO,Preferences.RASTER).has_point(office.tube_pixel(point))
		var size:=Preferences.RASTER*(ALL.size.y/Preferences.RASTER.y)
		return not Rect2((ALL.size-size)*.5,size).has_point(point)
	match overlay:
		"itinerary": return _zone_at(point).is_empty()
		"help": return not guidebook.BOUNDS.has_point(point)
		"archive": return not Archive.BOUNDS.has_point(point)
		"stars": return not Epiphany.CODEX_BOUNDS.has_point(point)
		"details": return not _receipt_bounds().has_point(point)
	return false

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_cancel_window_gestures()

# The release may arrive in a different coordinate space. Preserve the
# selected card but discard pending drops, hover and button presses.
func _cancel_window_gestures() -> void:
	controls.stick = Vector2i.ZERO
	controls.focus = ""
	pending_spend = ""
	_clear_drag()
	press_key = ""
	key_at = -1.0
	hover = ""
	aim = -1
	if overlay == "study":
		studies.origin = Vector2.ZERO
		studies.pressed = -1
		studies.aim = -1

# Only solid buttons wait for a matching release. Cards keep their immediate
# drag gesture. A focus change, a resize or a keyboard command cancels a hold.
func _cap_input(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		holding_key = false
	if not event is InputEventMouseButton: return false
	if event.button_index != MOUSE_BUTTON_LEFT:
		if event.button_index == MOUSE_BUTTON_RIGHT: holding_key = false
		return false
	if not holding_key and not event.pressed: return false
	var pos := to_local(event.position)
	var id := _zone_at(pos)
	if event.pressed:
		if reel >= 0 or not key_caps.has(id): return false
		holding_key = true
		press_key = id
		key_at = clock
		pointer = pos
		hover = id
		return true
	holding_key = false
	if id == press_key and key_caps.has(id):
		if overlay == "study": studies.act(self, id)
		else: _action(id)
	else:
		key_at = -1.0
		hover = id
	return true

func _entries() -> Array[String]:
	return office.entries(_running()) if office else Marquee.actions(_running())

func _input(event: InputEvent) -> void:
	if Preferences.fullscreen_key(event):
		get_viewport().set_input_as_handled()
		_action("full")
		return
	if preparing: return
	if office and office.transition.shielded() and (event is InputEventMouseButton or event is InputEventScreenTouch):
		_clear_drag()
		return
	if controls.input(self,event): return
	if overlay=="setup" and RunSetup.input(self,event): return
	if office and office.moving(self) and overlay=="" and reel<0:
		if (event is InputEventMouseButton or event is InputEventKey) and event.pressed:
			office.skip()
			queue_redraw()
		return
	if overlay in ["menu","language","palette"] and Preferences.menu_input(self, event): return
	if overlay!="" and event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
		if _outside_page(to_local(event.position)):
			# Dismiss the whole stack without passing this press to the desk.
			_clear_drag()
			opened_from_menu=false
			_action("close")
			return
	if _cap_input(event): return
	if overlay == "study":
		studies.input(self, event)
		return
	if reel >= 0:
		# Settle is already committed. A later tap can only finish the count.
		var key_down: bool=event is InputEventKey and event.pressed and not event.echo
		var tapped: bool=event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT
		if key_down and event.keycode==KEY_M: _action("mute")
		elif reel>=0.20 and (tapped or (key_down and event.keycode in [KEY_SPACE,KEY_ENTER,KEY_KP_ENTER])):
			_finish()
		return
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		key_aim = false
		pointer = to_local(event.position)
		var id := _zone_at(pointer)
		if hover!=id: hover_at = clock
		if id in ["deal","ring","knob","ring_logo"]: title_index = 0
		if screen=="title" and overlay=="" and id in _entries():
			title_index=_entries().find(id)
		if hover != id and id != "":
			if selected>=0 and id.begins_with("bar"): foley.cue("sweep")
			elif office and overlay=="" and (id in ["map","contract","draw_stack","discard_stack","undo"] or id.begins_with("card") or id.begins_with("pick")):
				foley.cue("leaf")
			else: foley.cue("hover")
		hover = id
		if press_index>=0 and press_point.distance_squared_to(pointer)>144:
			dragging = true
		if selected >= 0 and overlay.is_empty():
			aim = id.to_int() if id.begins_with("bar") else -1
		if event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
				_clear_drag()
				_escape()
			elif event.button_index == MOUSE_BUTTON_LEFT:
				if event.pressed:
					if id.begins_with("card"):
						pressed_card = selected
						press_point = pointer
						press_index = id.to_int()
						if selected!=press_index: _action(id)
					elif id!="": _action(id)
				elif press_index >= 0:
					if dragging:
						if aim >= 0: _action("bar%d"%aim)
						else:
							selected = -1
							aim = -1
					elif pressed_card == press_index:
						selected = -1
						aim = -1
					_clear_drag()
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key: int = event.keycode
	if key>=KEY_KP_1 and key<=KEY_KP_5: key=KEY_1+(key-KEY_KP_1)
	if key==KEY_KP_ENTER: key=KEY_ENTER
	if press_index>=0:
		# Only interrupt the gesture when switching input method or leaving the table.
		if key in [KEY_ESCAPE,KEY_TAB,KEY_R,KEY_H,KEY_Z,KEY_C,KEY_1,KEY_2,KEY_3,KEY_4,KEY_5]: _clear_drag()
		elif key not in [KEY_M,KEY_G]: return
	if key == KEY_ESCAPE:
		_escape()
	elif key == KEY_M:
		_action("mute")
	elif key == KEY_G and overlay in ["","menu"] and (overlay=="menu" or screen in ["trade","reward"]):
		_action("teaching")
	elif overlay=="archive":
		archive.key_input(self,key)
	elif overlay == "language":
		hover = ""
		languages.key_input(self, key)
	elif key == KEY_L and (overlay == "menu" or (screen == "title" and overlay == "")):
		_action("language")
	elif overlay=="setup":
		if key in [KEY_UP, KEY_W, KEY_DOWN, KEY_S]:
			var step := 1 if key in [KEY_DOWN,KEY_S] else -1
			_action("difficulty%d"%posmod(next_difficulty+step,Market.DIFFICULTIES.size()))
		elif key in [KEY_LEFT, KEY_A, KEY_RIGHT, KEY_D]:
			var step := 1 if key in [KEY_RIGHT,KEY_D] else -1
			_action("candles%d"%clampi(next_candles+step,Market.MIN_CANDLES,Market.MAX_CANDLES))
		elif key in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
			_action("begin_run")
	elif overlay=="palette":
		if key in [KEY_1,KEY_KP_1]: _action("red_up")
		elif key in [KEY_2,KEY_KP_2]: _action("green_up")
		elif key in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
			_action("green_up" if hover=="green_up" else "red_up")
	elif overlay != "":
		if overlay=="deck" and key==KEY_TAB:
			_action("close")
		elif overlay in ["deck","itinerary"] and screen=="trade" and game.has_routes() and key in [KEY_R,KEY_TAB,KEY_LEFT,KEY_RIGHT]:
			var page := "map" if key in [KEY_R,KEY_LEFT] else "deck"
			if (page=="map") != (overlay=="itinerary"): _action(page)
			elif key in [KEY_R,KEY_TAB]: _action("close")
		elif overlay=="help" and key in [KEY_LEFT,KEY_RIGHT,KEY_SPACE,KEY_TAB]:
			var actions := {KEY_LEFT:"guide_prev",KEY_RIGHT:"guide_next",KEY_SPACE:"guide_try",KEY_TAB:"guide_keys"}
			_action(actions[key])
		elif overlay=="menu" and key==KEY_H:
			_action("help")
		elif overlay=="menu" and key==KEY_TAB and screen!="title":
			_action("deck")
		elif overlay=="stars" and key==KEY_E:
			_action("close")
		elif (key==KEY_ENTER and overlay!="confirm") or (key==KEY_H and overlay=="help"):
			_action("close")
	elif key == KEY_E and screen in ["title","won","lost"] and not stars.is_empty():
		_action("stars")
	elif key == KEY_H:
		_action("help")
	elif key == KEY_TAB and screen != "title":
		_action("deck")
	elif screen == "title":
		var entries := _entries()
		if key in [KEY_UP,KEY_DOWN,KEY_W,KEY_S,KEY_LEFT,KEY_RIGHT,KEY_A,KEY_D]:
			hover=""
			title_index=posmod(title_index+(1 if key in [KEY_DOWN,KEY_S,KEY_RIGHT,KEY_D] else -1),entries.size())
			foley.cue("hover")
		elif key in [KEY_ENTER,KEY_SPACE,KEY_KP_ENTER]:
			_action(entries[title_index])
	elif screen == "trade":
		match key:
			KEY_1,KEY_2,KEY_3,KEY_4,KEY_5:
				key_aim = true
				_action("card%d" % (key-KEY_1))
			KEY_A,KEY_LEFT,KEY_D,KEY_RIGHT:
				if selected >= 0:
					key_aim = true
					foley.cue("sweep")
					aim = (aim+1)%game.candles if key in [KEY_D,KEY_RIGHT] else posmod(maxi(aim,0)-1,game.candles)
				else:
					_action("long" if key in [KEY_A,KEY_LEFT] else "short")
			KEY_W,KEY_UP: _action("one")
			KEY_S,KEY_DOWN: _action("two")
			KEY_Q: _action("four")
			KEY_Z: _action("undo")
			KEY_C: _action("contract")
			KEY_R: _action("map")
			KEY_SPACE,KEY_ENTER:
				if selected < 0: _action("settle")
				elif aim >= 0: _action("bar%d" % aim)
				else:
					key_aim = true
					aim = 0
	elif screen == "reward" and game.needs_route():
		Itinerary.key_input(self,key)
	elif screen == "reward" and game.exchanging() and key in [KEY_LEFT,KEY_A,KEY_RIGHT,KEY_D]:
		_action("replace%d" % posmod(game.replace_slot + (1 if key in [KEY_RIGHT,KEY_D] else -1),game.hand.size()))
	elif screen == "reward" and pending_spend != "" and key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		_action("spend")
	elif screen == "reward" and key in [KEY_R, KEY_B]:
		_action("reroll" if key == KEY_R else "bounty")
	elif screen == "reward" and key >= KEY_1 and key <= KEY_3:
		_action("pick%d" % (key-KEY_1))
	elif screen in ["won","lost"] and key == KEY_ENTER:
		_action("repeat")

func _escape() -> void:
	if pending_spend != "":
		_action("keep")
	elif overlay != "":
		_action("close")
	elif selected >= 0:
		selected = -1
		aim = -1
	else:
		_action("menu")

func _action(id: String) -> void:
	if RunSetup.act(self,id): return
	if overlay=="archive" and id.begins_with("arc_"):
		archive.act(self,id)
		return
	if not holding_key and key_caps.has(id):
		press_key = id
		key_at = clock
	if id=="ring_logo": id="deal"
	if id in ["pile","draw_stack","discard_stack"]: id="deck"
	if id=="four" and not game.has_piles(): return
	if id=="study" and screen=="title" and overlay=="menu":
		overlay=""
		hover=""
		opened_from_menu=false
	if reel >= 0 and id not in ["mute", "full"]:
		return
	if id.begins_with("place_"): return
	if screen=="trade" and game.has_routes() and ((overlay=="deck" and id=="map") or (overlay=="itinerary" and id=="deck")):
		overlay="itinerary" if id=="map" else "deck"
		hover=""
		aim=-1
		zones.clear()
		foley.cue("paper")
		return
	if Itinerary.act(self,id): return
	# Confirm only the irreversible point spend. Looking at a new panel,
	# cancelling or changing scenes can never commit a pending choice.
	if screen == "reward" and overlay == "":
		if id in ["reroll", "bounty"]:
			if not (game.can_reroll() if id == "reroll" else game.can_bounty()): return
			if id != pending_spend:
				pending_spend = id
				hover = ""
				zones.clear()
				foley.cue("click")
				return
			id = "spend"
		if pending_spend != "":
			if id.begins_with("pick"): return
			if id == "spend": id = pending_spend
			if id not in ["mute", "teaching"]: pending_spend = ""
		if id == "keep":
			hover = ""
			zones.clear()
			foley.cue("click")
			return
	if id == "details" and (screen not in ["reward", "won", "lost"] or screen != game.phase or game.last.is_empty() or overlay != ""):
		return
	if id == "language":
		if overlay != "menu" and (screen != "title" or overlay != ""): return
		opened_from_menu = overlay == "menu"
		languages.cursor = Languages.CODES.find(locale)
		overlay = "language"
		hover = ""
		zones.clear()
		foley.cue("click")
		return
	if id.begins_with("lang_"):
		var code := id.trim_prefix("lang_")
		if overlay != "language" or code not in Languages.CODES: return
		locale = code
		_save()
		_action("close")
		queue_redraw()
		return
	if not palette_chosen and id in ["resume","daily","new"]:
		pending_entry = id
		overlay = "palette"
		hover = ""
		zones.clear()
		foley.cue("paper")
		return
	if overlay=="setup" and (id.begins_with("difficulty") or id.begins_with("candles")):
		if id.begins_with("difficulty"): next_difficulty = id.to_int()
		else: next_candles = id.to_int()
		foley.cue("click")
		return
	if id in ["green_up","red_up","palette_toggle"]:
		var first := overlay=="palette" and id!="palette_toggle"
		if not first and not (overlay=="menu" and id=="palette_toggle"): return
		green_up = id=="green_up" if first else not green_up
		palette_chosen = true
		_save()
		foley.cue("stamp")
		if first:
			var entry := pending_entry
			pending_entry = ""
			overlay = ""
			hover = ""
			_action(entry)
		return
	if id in ["undo","contract","one","two","four","long","short","teaching","menu","help","deck","details","choices"] or id.begins_with("card"):
		played_at = -10.0
	if id.begins_with("relic") and overlay=="":
		_action("deck")
		return
	if id=="controls" and overlay=="menu":
		_action("help")
		guidebook.keys = true
		return
	if id.begins_with("guide_"):
		if overlay=="help": guidebook.act(id,self)
		return
	if id in ["music","mute","menu","deck","full","help","close","cancel_confirm","calm","long","short","one","two","four","quit","title","teaching","choices"]:
		foley.cue("click")
	# A quick drag may complete within a single rendered frame.
	if not id.begins_with("card") and id not in ["mute","teaching"]: zones.clear()
	match id:
		"full":
			_cancel_window_gestures()
			Preferences.toggle_fullscreen(get_window())
		"music":
			music_on = not music_on
			score.mix_desk(self,0.016)
			_save()
		"mute":
			muted = not muted
			score.mix_desk(self,0.016)
			foley.set_quiet(muted or DisplayServer.get_name() == "headless")
			_save()
		"calm":
			calm = not calm
			_save()
		"teaching":
			teaching = not teaching
			_save()
		"choices":
			expanded = true
		"menu","help","deck","details","stars","archive":
			if id=="menu": set_meta(&"terminal_focus","")
			if id=="stars" and (stars.is_empty() or screen not in ["title","won","lost"]):
				return
			opened_from_menu = overlay=="menu" and id in ["help","deck","archive"]
			if id=="archive": archive.open(self)
			if id=="stars":
				archive.open(self, 2)
				foley.cue("paper")
				overlay = "archive"
				hover = ""
				aim = -1
				return
			if id=="help":
				guidebook.open(self)
			overlay = id
			hover = ""
			aim = -1
		"close","cancel_confirm":
			pending_entry = ""
			overlay = "menu" if opened_from_menu and overlay in ["help","deck","itinerary","language","archive"] else ""
			opened_from_menu = false
			hover = ""
		"title":
			screen = "title"
			_change()
		"quit": _leave()
		"new":
			seed_focus = false
			seed_version = Market.VERSION
			seed_text = ""
			next_difficulty = preferred_setup.x
			next_candles = preferred_setup.y
			overlay = "setup"
			hover = ""
			foley.cue("paper")
		"begin_run":
			if overlay=="setup" and RunSetup.valid(self): _ask_new(false)
		"daily": _ask_new(true)
		"confirm":
			if overlay=="confirm": _start(next_daily)
		"repeat": _start(daily,true)
		"resume": _go_trade()
		"long","short","one","two","four":
			expanded = true
			if id in ["long","short"]: side = 1 if id == "long" else -1
			else: stake = {"one":1,"two":2,"four":4}[id]
			if game.phase == "trade" and game.preview(side, stake).liquidated:
				night_saw_risk = true
			impact_at = clock
			_save()
		"study":
			if screen == "title" and overlay == "":
				studies.open(self)
				overlay = "study"
				foley.cue("paper")
		"deal":
			if screen == "title" and overlay == "":
				if office and not _running():
					if not palette_chosen:
						green_up = true
						palette_chosen = true
					seed_text = ""
					next_difficulty = preferred_setup.x
					next_candles = preferred_setup.y
					_start(false)
				else: _action("resume" if _running() else "new")
		"moon":
			if screen == "title" and overlay == "":
				moon_link = 0.0
				foley.cue("moon_hum")
		"ring", "knob":
			var aligned := moon_link >= 0.45 or (calm and moon_link >= 0.0)
			ring_entry = not aligned
			if calm and ring_entry:
				foley.cue("bell")
				ring_entry = false
				_action("deal")
				return
			if title_ring < 0:
				if calm: foley.cue("bell")
				else:
					title_ring = 0.0
					foley.cue("wing")
			if aligned:
				moon_link = -1.0
				eclipse_at = clock
				if not stars.has("eclipse"):
					_awaken_stars(["eclipse"], true)
				else:
					foley.cue("epiphany")
		"bounty":
			if screen == "reward" and game.bounty():
				hover = ""
				foley.cue("stamp")
				_save()
		"reroll":
			if screen=="reward" and game.reroll():
				hover=""
				elapsed=0
				foley.cue("shuffle")
				_save()
		"contract":
			if game.toggle_contract():
				aim = -1
				foley.cue("stamp" if game.signed_contract else "undo")
				_save()
			elif not game.contract.is_empty(): _msg("先撤回，再改签" if game.allows_undo() else "出牌前才能签约")
		"undo":
			if selected >= 0:
				selected = -1
				aim = -1
				foley.cue("paper")
				return
			if not game.allows_undo():
				return
			thinking = 0.0
			coins_at = -20.0
			apparatus.chime_at = -20.0
			if game.phase == "trade" and game.has_played() and game.preview(side, stake).liquidated:
				night_saw_risk = true
			previous = game.deltas.duplicate()
			var undone_slot: int = game.used.back() if not game.used.is_empty() else -1
			if game.undo():
				rewound_card = undone_slot
				rewound_at = clock
				night_rewound = true
				impact_at = -10.0
				played_at = -10.0
				turned_card = -1
				drawn_slot = -1
				lift = 1
				foley.cue("undo")
				foley.cue("rewind_echo")
				selected = -1
				aim = -1
				_save()
		"settle":
			if selected >= 0:
				selected = -1
				aim = -1
				_msg("已取消选牌")
				return
			var used_before := game.plays()
			review = Advice.alternative(game, side, stake)
			if game.settle(side,stake).is_empty(): return
			run_total_cards += used_before
			run_nights_settled += 1
			var awakened := Epiphany.evaluate_settle(
				stars, game.deltas, game.original, used_before, side,
				game.difficulty, game.day, game.phase, game.signed_contract,
				legacy_checked_night, night_rewound, night_saw_risk, game.last
			)
			legacy_checked_night = false
			if not awakened.is_empty():
				_awaken_stars(awakened, false)
			ledger.append(game.capital)
			best = maxi(best,game.capital)
			if game.phase == "won": victories += 1
			_save()
			reel = 0
			thud = false
			reel_streak = 0
			reel_detail = -1
			reel_verdict = false
			tick_at = -10.0
			verdict_at = -10.0
			verdict_pnl = 0
			if not calm: foley.cue("wing")
			tick = -1
			if calm: _finish()
		_:
			var i := id.to_int()
			if id.begins_with("card") and i >= 0 and i < game.hand.size() and not i in game.used and game.plays() < game.play_limit():
				selected = i if i != selected else -1
				aim = -1
				foley.cue("paper")
			elif id.begins_with("bar"):
				previous = game.deltas.duplicate()
				var prev_draw := game.draw_pile.size()
				var played_id: String = game.hand[selected].id if selected >= 0 and selected < game.hand.size() else ""
				var target_bars: Array[int] = game.affected_candles(selected, i)
				if game.play(selected,i):
					var refilled := game.draws_on_play() and not (selected in game.used)
					thinking = 0.0
					turned_card = selected
					turning_at = clock
					drawn_slot = selected if refilled else -1
					drawn_at = clock if refilled else -10.0
					played_reshuffled = refilled and prev_draw == 0
					vfx_card = played_id
					vfx_origin = i
					vfx_before = previous.duplicate()
					vfx_after = game.deltas.duplicate()
					vfx_targets = target_bars
					vfx_at = clock
					rewound_card = -1
					played_at = clock
					impact_at = clock
					var now := game.preview(side,stake)
					if now.liquidated:
						night_saw_risk = true
					if (now.bell_step==1 and game.plays()==1) or now.bell_step==2:
						apparatus.chime_at=clock+0.19
						if now.bell_step==2: coins_at=clock
						foley.cue("chime" if now.bell_step==1 else "jackpot")
					lift = 1
					selected = -1
					aim = -1
					foley.cue("paper")
					foley.cue("stamp")
					foley.impression(_changed_count(previous,game.deltas))
					_save()
				else: _msg("先选一张牌")
			elif id.begins_with("pick") and game.phase == "reward":
				var pending_bounty := game.bounty_active
				if i < 0 or i >= game.rewards.size(): return
				var kind: String = "upgrade" if game.upgrading() else game.rewards[i].kind
				var discovered := not archive_ids.has(kind + ":" + str(game.rewards[i].id))
				if not game.pick(i): return
				night_rewound = false
				night_saw_risk = false
				foley.cue("shuffle")
				best = maxi(best,game.capital)
				side = 1
				stake = 1
				_go_trade()
				new_prize = kind
				first_copy = discovered and kind != "upgrade"
				if pending_bounty and not game.bounty_active: _msg("本夜无密约，追赏点数已退还")
				_save()

func tr_text(source: String) -> String:
	return languages.text(source)

func _text(s: String, x: float, y: float, sz: int, color: Color=PAPER, font: Font=null, width: float=0, align: int=0) -> void:
	s = tr_text(s).replace("\n", " ")
	if font == null: font = ui
	if width > 0:
		var length := font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
		if length > width:
			sz = maxi(9, floori(sz * width / length))
			while sz > 9 and font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > width:
				sz -= 1
	var at := Vector2(x,y).round()
	var span := width if width>0 else -1.0
	if (font == mono or font == face) and sz >= 22 and color.get_luminance() > 0.53:
		var depth := 1.0
		draw_string(font, at + Vector2(0, depth), s, align, span, sz, Color("061718bc"))
	draw_string(font, at, s, align, span, sz, color)

func _mid(s: String, x: float, y: float, width: float, sz: int, color: Color=PAPER, font: Font=null) -> void:
	_text(s,x,y,sz,color,font,width,HORIZONTAL_ALIGNMENT_CENTER)

func _right(s: String, x: float, y: float, width: float, sz: int, color: Color=PAPER, font: Font=null) -> void:
	_text(s,x-width,y,sz,color,font,width,HORIZONTAL_ALIGNMENT_RIGHT)

func _line(x: float,y: float,u: float,v: float,c: Color=FRAME,w: float=1) -> void:
	draw_line(Vector2(x,y),Vector2(u,v),c,maxf(1.5,w),false)

func _box(x: float,y: float,w: float,h: float,c: Color) -> void:
	draw_rect(Rect2(x,y,w,h),c)

func _tile(index: int, x: float, y: float, size: float, tint: Color=Color.WHITE) -> void:
	if index >= 16:
		var step := TREASURES.get_size()*0.25
		var xy := Vector2(index%4,(index-16)>>2)*step
		draw_texture_rect_region(TREASURES,Rect2(x,y,size,size),Rect2(xy,step),tint)
		return
	var step := CABINET.get_size()*0.25
	var xy := Vector2(index%4,index>>2)*step
	draw_texture_rect_region(CABINET,Rect2(x,y,size,size),Rect2(xy,step),tint)

func _item_tile(item: Dictionary, x: float, y: float, size: float, tint: Color=Color.WHITE) -> void:
	if item.kind=="card":
		preload("res://banknote.gd").icon(self,item.id,Rect2(x,y,size,size),tint)
	elif item.kind=="relic":
		preload("res://treasury.gd").icon(self,item.id,Rect2(x,y,size,size),tint)

func _money(n: int) -> String:
	if n == 0: return "$0"
	return ("+" if n > 0 else "−") + "$%d" % absi(n)

func _pm(n: int) -> String:
	return ("+" if n > 0 else "")+str(n)

func _step(start: float, span: float) -> float:
	if calm: return 1.0
	return 1.0-pow(1.0-clampf((elapsed-start)/span,0,1),3)

func _wash(rect: Rect2, color: Color, skew: float=1.0) -> void:
	var cut := 3.0 if skew >= 1.4 and minf(rect.size.x, rect.size.y) >= 18.0 else 0.0
	Pix.rounded(self, rect, color, cut)

func _paper(r: Rect2, c: Color) -> void:
	Pix.rounded(self, r, c, clampf(r.size.y * .12, 6, 18), Color("a68c5e") if c.get_luminance() < 0.25 else Color("bfa477"), 1, 6)

func _button(id: String, s: String, x: float, y: float, w: float, h: float, style: String="", sz: int=20) -> void:
	Pix.button(self, id, s, Rect2(x, y, w, h), style, sz)

func _night() -> void:
	var r := _bounds()
	if office:
		office.stamp(self)
		if overlay in Preferences.PAGES or (office.push>0. and overlay==""): return
		if screen=="reward" and not _offer_in_room() and not _map_in_room():
			draw_rect(r,Color("060c087f") if overlay!="" else Color("060f0ab9"))
		return
	if overlay in Preferences.PAGES:
		draw_rect(r, Color("08162e54"))
		return
	match screen:
		"trade": Engraving.paint(self)
		"reward": draw_rect(r, Color("08153425"))
		"won", "lost":
			Marquee.ending(self, r, screen == "won")
			draw_rect(r, Color("1515343c") if screen == "lost" else Color("1411252f"))

func _draw() -> void:
	zones.clear()
	key_caps.clear()
	cue_target = ""
	cue_area = Rect2()
	_offset = 0.0 if screen == "trade" else minf(88, position.y * 0.70)
	if overlay == "study":
		if office: draw_rect(_bounds(),Color("07140eed"))
		studies.paint(self)
	else:
		_night()
	if preparing and not calm and overlay.is_empty(): return
	if office and office.push>0. and overlay=="" and screen!="reward": return
	if overlay in Preferences.PAGES:
		if office: office.terminal(self)
		else: Preferences.paint(self)
	elif overlay != "study":
		match screen:
			"title":
				if office: office.title(self)
				else: Marquee.paint(self)
			"trade": _trade()
			"reward":
				if _offer_in_room(): office.offer(self)
				elif _map_in_room(): office.map_view(self, false)
				else: Reward.paint(self)
			"lost", "won": _end()
		Epiphany.paint_bloom(self)
		if overlay != "":
			zones.clear()
			key_caps.clear()
			if overlay == "itinerary" and office:
				office.map_view(self, true)
			else:
				draw_rect(_bounds(), Color("040a06e3"))
				if overlay == "details": _details()
				elif overlay == "itinerary": Itinerary.paint(self,true)
				elif overlay == "help": guidebook.paint(self)
				elif overlay == "stars": Epiphany.paint_codex(self)
				elif overlay == "archive": archive.paint(self)
	controls.paint(self)
	var on_tube: bool = overlay in Preferences.PAGES or (office and screen=="trade" and overlay=="" and reel<0)
	if not on_tube and (alert_time > 0 or save_error):
		_paper(Rect2(408, 21, 624, 48), INK)
		_mid("存档写入失败，请检查磁盘空间" if save_error else alert, 426, 53, 588, 18, GOLD, bold)
	if not office and elapsed < 0.15 and not calm:
		draw_rect(_bounds(), Color(0.03, 0.015, 0.06, 0.48 * (1.0 - elapsed / 0.15)))
	if DisplayServer.get_name() != "headless":
		var hand := _zone_at(get_local_mouse_position()) != ""
		var cursor := Input.CURSOR_POINTING_HAND if hand else Input.CURSOR_ARROW
		if Input.get_current_cursor_shape() != cursor:
			Input.set_default_cursor_shape(cursor)

func _changed_count(before: Array[int], after: Array[int]) -> int:
	var total := 0
	for i in before.size():
		if before[i]!=after[i]: total+=1
	return total

func _trade() -> void:
	var projected := game.inspect_card(selected,aim)
	var ghost := not projected.is_empty()
	var values := projected if ghost else game.deltas
	# Only the chart sees a proposed edit. Everything else reads the live order.
	var quote := game.preview(side,stake) if reel < 0 else game.last
	lesson = Lessons.next(self,quote,ghost)
	if coaching() and overlay=="" and reel<0:
		cue_target = ("bar%d"%aim) if ghost else lesson[1]
		if ghost:
			var how := "A  "+tr_text("出牌") if controls.pad else ("松手落牌" if dragging else ("回车落牌" if key_aim else "点击落牌"))
			lesson[0] = tr_text(how)
		elif game.bounty_active and not game.has_played() and not game.signed_contract and selected < 0:
			cue_target = "contract"
			lesson[0] = "先签约，完成后额外赚 $%d" % Market.BOUNTY_PRIZE
		elif controls.pad and cue_target.begins_with("card"):
			lesson[0]="← →   "+tr_text(game.hand[cue_target.to_int()].name)+"    A"
		elif key_aim and cue_target.begins_with("bar"):
			lesson[0] = "方向键选一根"
	if office:
		office.trade(self)
		return
	_heading(quote)
	apparatus.present(self,values,quote,ghost)
	_mission(quote)
	Hand.paint(self)
	OrderTicket.paint(self,quote)
	Cues.prompt(self)
	_prize_cue()
	_gold_rush()
	_table_menu()
	if dragging and selected>=0 and overlay=="":
		var point := Vector2(clampf(pointer.x+18,20,1258),clampf(pointer.y+17,10,743))
		if not calm:
			var start: Vector2=zones["card%d"%selected].get_center()-Vector2(0,113)
			var path := PackedVector2Array()
			for i in 23:
				var u:=i/22.0
				path.append(start.lerp(pointer,u)+Vector2(-25,-48)*sin(u*PI))
			draw_polyline(path,Color("20161899"),4.4,true)
			draw_polyline(path,Color("ffe0a5d9"),1.65,true)
			draw_circle(pointer,5,GOLD,true,-1,true)
		if ghost:
			draw_circle(pointer,10,Color("151711bd"),false,3,true)
			draw_circle(pointer,10,GOLD,false,1.5,true)
		else:
			_paper(Rect2(point,Vector2(156,56)),PAPER)
			_item_tile(game.hand[selected],point.x+6,point.y+6,44)
			_mid(game.hand[selected].name,point.x+55,point.y+36,91,22,INK,face)
	if reel >= 0: zones.clear()

# The reward has already entered the deck. Show where it landed, then
# yield as soon as the player starts the next decision.
func _prize_cue() -> void:
	if not teaching or overlay != "" or reel >= 0 or elapsed > 3.0 or selected >= 0 or game.has_played() or game.signed_contract: return
	var slot := "card%d" % game.fresh_slot
	if new_prize == "card" and zones.has(slot):
		var card: Rect2 = zones[slot]
		var point := Vector2(card.position.x + 24, card.position.y + 23)
		Pix.star(self, point.x, point.y, 7, 10, GOLD)
		if cue_target.begins_with("card"): return
		_mid("新牌到手，立得 $%d" % Market.CARD_CASH, card.position.x - 30, 516, 246, 17, GOLD, bold)
	elif new_prize == "relic" and not game.relics.is_empty() and hover == "":
		var pos := _relic_at(game.relics.size()-1)
		Pix.star(self, pos.x + 34, pos.y - 1, 7, 10, GOLD)

func _relic_at(i: int) -> Vector2:
	if office: return Vector2(40 + i*50, 38)
	return Vector2(801 - (game.relics.size() - i - 1)*50, 38)

func _heading(q: Dictionary) -> void:
	var night := tr_text("第 %02d 夜" % game.day)
	var w := minf(178., face.get_string_size(night, HORIZONTAL_ALIGNMENT_LEFT, -1, 31).x)
	_text(night, 54, 69, 31, IVORY, face, w+1)
	_text("/ 12", 65+w, 67, 22, Color("c3d4e6"), mono, 64)
	# Shows only the actual chart, never a projected bet. A stopped trade
	# excludes the faded portion of the chart. The first-night meter has its own sum.
	if (q.bell_goal <= 0 or q.liquidated) and reel < 0:
		var total: int = q.path[q.exit] * side
		var label := tr_text("计入合计" if q.liquidated else "行情合计")
		var width := minf(133., bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x)
		draw_line(Vector2(322, 41), Vector2(322, 74), Color("c4e6cd70"), 1.5)
		_text(label, 350, 65, 20, Color("cedff1"), bold, width+1)
		_text(_pm(total), 365 + width, 68, 30, IVORY, mono, 80)

func _bell_meter(q: Dictionary, total: int) -> void:
	var y := 441.0
	var amount := _pm(total)
	_text("全盘" if q.liquidated else "合计", 71, y + 7, 19, Pix.PEARL, bold, 71)
	_text(amount, 150, y + 9, 24, IVORY, mono, 67)
	var goal := float(Market.BELL_FINAL)
	var span := 376.0
	var value := clampf(total / goal, 0, 1)
	if calm or lift == 0 or previous.size() != game.candles:
		dial = value
	else:
		var start := clampf(game._close(previous) / goal, 0, 1)
		dial = lerpf(start, value, 1 - pow(lift, 3))
	draw_rect(Rect2(222, y - 3, span, 9), Pix.HOLLOW)
	draw_rect(Rect2(222, y, Pix.snap(dial * span), 3), GOLD if total <= goal else HOT)
	for i in Market.BELL_FINAL + 1:
		var x := Pix.snap(222.0 + i * span / goal)
		draw_rect(Rect2(x, y - 6, 3, 15), IVORY if i / goal <= dial else Color("92794e"))
	Pix.diamond(self, 222.0 + dial * span, y + 1.5, 6.0, IVORY)
	# Bind the exact total and the number of plays to one prize. +11 is
	# an example in the lesson, never an extra condition on this dial.
	var hit: bool = q.bell_bonus > 0
	var missed := not hit and game.plays() == Market.MAX_PLAYS
	var ink := INK if hit else IVORY
	Pix.rounded(self, Rect2(617, y - 17, 214, 37), GOLD if hit else Pix.HOLLOW, 9, GOLD if hit else Color("d4ab68"))
	var rule := tr_text("金铃") if hit else tr_text("出 2 张") + " · " + tr_text("合计")
	_right(rule, 768, y + 7, 142, 18, ink, bold)
	_mid("+%d" % Market.BELL_FINAL, 771, y + 8, 56, 20, ink, mono)
	var bump := 1.0 + 0.16 * sin(clampf((clock - apparatus.chime_at + 0.13) * 4, 0, 1) * PI) if not calm else 1.0
	draw_set_transform(Vector2(863, y), 0, Vector2.ONE * bump)
	Pix.disc(self, 0, 0, 18.0, Color("9c561a"))
	Pix.disc(self, 0, -2, 15.0, GOLD)
	Pix.disc(self, 0, -2, 12.0, Color("ffe28a"))
	_mid("$", -12, 5, 24, 16, INK, mono)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	if missed: _text("错过", 889, y + 7, 18, DIM, bold, 91)
	else: _text("+$%d" % Market.BELL_PRIZE, 889, y + 9, 23, GOLD if hit else IVORY, mono, 91)

func _gold_rush() -> void:
	var elapsed_hit := clock - coins_at
	if calm or elapsed_hit < 0 or elapsed_hit > 1.28 or overlay != "":
		return
	for i in 12:
		var t := clampf((elapsed_hit - i * 0.02) / 0.90, 0, 1)
		if t <= 0 or t >= 1:
			continue
		var a := Vector2(863, 441)
		var b := OrderTicket.STRIKE_KEY.get_center()
		var p := a.lerp(b, t * t) + Vector2(180 * sin(i * 2.331), -165 - 105 * cos(i * 1.985)) * sin(t * PI)
		var sz := 9.0 * sin(t * PI)
		if sz >= 3.0:
			Pix.star(self, p.x, p.y, sz, sz, GOLD if i % 2 == 0 else IVORY)

func _mission(q: Dictionary) -> void:
	if q.bell_goal > 0 and reel < 0:
		return
	var y := 444.0 if game.boss == "" else 463.0
	if game.boss != "" and reel < 0:
		Pix.rounded(self, Rect2(78, 401, 882, 28), Color("5a2029ed"), 8)
		_mid(game.boss + "    /    " + game.rule, 84, 421, 870, 17, IVORY, bold)
	if reel >= 0:
		if counting():
			for i: int in q.exit + 1:
				var x := Stage.lane(i, game.candles).get_center().x
				var color := _amount_color(game.deltas[i] * side)
				if i <= tick:
					_mid(_money(game.deltas[i] * side * stake), x - 74, y + 10, 148, 24 if i == tick else 18, color, mono)
				else:
					draw_rect(Rect2(Pix.snap(x - 9), Pix.snap(y), 18, 3), FRAME)
			return
		_text("成交", 85, 458, 22, GOLD, face, 79)
		_text(_breakdown(q), 172, 457, 19, IVORY, ui, 773)
		return
	if game.contract.is_empty() or (not game.signed_contract and game.has_played()):
		var status := ""
		if game.bounty_active and not game.signed_contract:
			status = "撤回后可签约" if game.allows_undo() else "出牌前才能签约"
		elif game.boss != "":
			var gap := game.target - game.capital
			status = "本夜需净赚 $%d" % gap if gap > 0 else "守住 $%d 即可过关" % game.target
		elif game.bells:
			status = "连胜点   %d" % game.win_chain
		else:
			return
		_mid(status, 79, y + 7, 878, 18, PAPER, bold)
		return
	var c := game.contract
	var signed_deal := game.signed_contract
	var ink := GOLD
	var can_sign := not game.has_played()
	var panel := Rect2(78, y - 30, 882, 60)
	Pix.rounded(self, panel, Color("10233dec"), 13, Color("bfcca250"))
	_text("追赏" if game.bounty_active else "密约", 99, y + 8, 22, ink, face, 86)
	draw_rect(Rect2(194, y - 14, 1.5, 28), Color("debe8588"))
	_text(c.rule, 212, y + 7, 19, IVORY, bold, 263)
	_mid("出 1 张", 478, y + 6, 94, 17, OrderTicket.SOFT, bold)
	var prize: int = c.reward + (Market.BOUNTY_PRIZE if game.bounty_active else 0)
	_mid(tr_text("履约") + " +$%d" % prize, 580, y + 7, 111, 18, GOLD, bold)
	_mid(tr_text("违约") + " −$%d" % c.penalty, 695, y + 7, 106, 18, HOT, bold)
	if can_sign:
		var lit := hover == "contract" or cue_target == "contract"
		var r := Rect2(810, y - 22, 138, 42)
		zones["contract"] = r
		var shift := Pix.key(self, "contract", r, OrderTicket.BRASS if lit else OrderTicket.CAP, 8)
		_mid("撤约" if signed_deal else "签约", 814, y + 6 + shift, 130, 18, INK if lit else IVORY, face)
	else:
		_right("已履约" if q.contract_met else "未履约", 936, y + 7, 138, 17, COOL if q.contract_met else HOT, bold)

func _table_menu() -> void:
	var outer := _bounds()
	var center := Vector2(960, 57) if screen == "trade" and not office else Vector2(outer.end.x - 48, outer.position.y + 48)
	var sc := Pix.snap_vec(center)
	zones["menu"] = Rect2(sc - Vector2(27, 27), Vector2(54, 54))
	var book := sc - Vector2(57, 0)
	if screen in ["trade", "reward"]:
		zones["help"] = Rect2(book - Vector2(25,25), Vector2(50,50))
		var rest_ink := Color("8b765066") if office else Color("bba3729a")
		Preferences._icon(self, "teaching", book+Vector2.DOWN, Color("05030188"))
		Preferences._icon(self, "teaching", book, GOLD if hover == "help" else rest_ink)
		if hover == "help" and not office:
			var tag := Rect2(book.x-144, book.y+27, 181, 36)
			Pix.rounded(self, tag, INK, 6)
			_mid("玩法练习   H", tag.position.x+5, tag.position.y+24, 171, 17, IVORY, bold)
	var lit := hover == "menu"
	var gear_rest := Color("8b765066") if office else Color("bba3729a")
	Pix.gear(self, sc+Vector2.DOWN, Color("05030188"))
	Pix.gear(self, sc, GOLD if lit else gear_rest)
	if screen == "trade" and not game.relics.is_empty() and overlay == "" and reel < 0:
		for i in game.relics.size():
			var id := "relic%d" % i
			var top := _relic_at(i)
			var rect := Rect2(top - Vector2(3, 3), Vector2(39, 39))
			zones[id] = rect
			if not office: Pix.rounded(self, rect, Pix.HOLLOW, 6, GOLD if hover == id else Color("c6aa72"))
			_item_tile(game.relics[i], top.x, top.y, 33, Color("ba9d72") if office and hover!=id else Color.WHITE)
			if hover == id and not dragging:
				var item := game.relics[i]
				var tag := Rect2(maxf(outer.position.x+10, top.x - 156), 88, 312, 75)
				_paper(tag, PAPER)
				_text(item.name, tag.position.x + 15, tag.position.y + 28, 22, INK, face)
				_text(tr_text(item.desc).replace("\n", " "), tag.position.x + 15, tag.position.y + 58, 17, INK, bold, 282)

func _receipt_bounds() -> Rect2:
	var height:float=292.+(1+game.last.details.size())*43.
	return Rect2(376,(810.-height)*.5,688,height)

func _details() -> void:
	var q := game.last
	var total: int = q.path[q.exit] * q.side
	var entries := [{"name": tr_text("押涨" if q.side == 1 else "押跌") + " ×%d" % q.stake, "value": q.path[q.exit] * q.stake}]
	entries.append_array(q.details)
	var paper:=_receipt_bounds()
	var top:=paper.position.y
	var bottom:=paper.end.y
	Pix.enamel(self,paper)
	_text("收盘明细", 422, top + 64, 32, IVORY, face, 396)
	var x_at := Vector2(paper.end.x - 46, top + 48)
	zones["close"] = Rect2(x_at - Vector2(24, 24), Vector2(48, 48))
	key_caps["close"] = true
	for s in [-1, 1]:
		var arm := Vector2(s * 9, 9)
		draw_line(x_at - arm, x_at + arm, IVORY if hover == "close" else GOLD, 2.6, true)
	var caption := tr_text("行情合计")
	if q.liquidated: caption = tr_text("第 %d 根停手" % (q.exit+1)) + "  ·  " + tr_text("计入合计")
	elif q.get("took_profit", false): caption = tr_text("第 %d 根落袋" % (q.exit+1)) + "  ·  " + tr_text("计入合计")
	Pix.rounded(self, Rect2(405, top + 88, 630, 56), Pix.HOLLOW, 10)
	_text(caption, 422, top + 124, 20, IVORY, bold, 408)
	_right(_pm(total), 1018, top + 125, 170, 24, _amount_color(total), mono)
	for i in entries.size():
		var row := top + 183 + i * 43
		_text(entries[i].name, 422, row, 21, PAPER, bold, 396)
		_right(_money(entries[i].value), 1018, row, 190, 22, _amount_color(entries[i].value), mono)
	Pix.hdash(self, 422, 1018, bottom - 119, Color("a5c2ae84"), 8, 5, 2)
	_text("净收益", 422, bottom - 69, 24, IVORY, face, 325)
	_right(_money(q.pnl), 1018, bottom - 67, 250, 24, _amount_color(q.pnl), prize)
	_text("资金", 422, bottom - 27, 20, DIM, bold, 207)
	_right("$%d → $%d" % [q.capital - q.pnl, q.capital], 1018, bottom - 28, 360, 21, GOLD, mono)

func _trade_line(q: Dictionary) -> String:
	var total: int = q.path[q.exit] * q.side
	var market := "计入合计" if (q.liquidated or q.get("took_profit", false)) else "行情合计"
	var direction := "押涨" if q.side == 1 else "押跌"
	var stop := tr_text("第 %d 根停手" % (q.exit+1)) + "  ·  " if q.liquidated else (tr_text("第 %d 根落袋" % (q.exit+1)) + "  ·  " if q.get("took_profit", false) else "")
	return stop + tr_text(market) + " " + _pm(total) + "  ·  " + tr_text(direction) + " ×%d" % q.stake

func _breakdown(q: Dictionary) -> String:
	var parts := PackedStringArray()
	parts.append(_trade_line(q) + "  " + _money(q.path[q.exit] * q.stake))
	for d: Dictionary in q.details:
		parts.append(d.name + " " + _money(d.value))
	return "    ·    ".join(parts)

func _end() -> void:
	var won := screen == "won"
	var c := GOLD if won else down_color
	_text("第 %02d 夜    /    %s    ·    %s" % [game.day, ("破晓" if won else "退场"), game.setup_label()], 81, 102 - _offset, 22, c, bold, 675)
	_text(Epiphany.ending_heading(won, stars), 80, 215 - _offset * 0.68, 72, Color("07040dc8"), face, 685)
	_text(Epiphany.ending_heading(won, stars), 78, 213 - _offset * 0.68, 72, IVORY, face, 685)
	var cause := Epiphany.ending_reflection(won, game, stars, run_used_check, run_total_cards, run_nights_settled)
	var split_at := cause.find("。")
	if split_at > 0 and split_at < cause.length() - 1:
		var line1 := cause.substr(0, split_at + 1)
		var line2 := cause.substr(split_at + 1)
		_text(line1, 83, 266 - _offset * 0.54, 19, Color("07040de0"), ui, 540)
		_text(line1, 81, 264 - _offset * 0.54, 19, PAPER, ui, 540)
		_text(line2, 83, 296 - _offset * 0.54, 19, Color("07040de0"), ui, 540)
		_text(line2, 81, 294 - _offset * 0.54, 19, PAPER, ui, 540)
	else:
		_text(cause, 83, 284 - _offset * 0.54, 19, Color("07040de0"), ui, 540)
		_text(cause, 81, 282 - _offset * 0.54, 19, PAPER, ui, 540)
	var y := 324.0 - _offset * 0.36
	Pix.enamel(self, Rect2(81, y, 654, 258))
	Pix.rounded(self, Rect2(101, y + 77, 614, 123), Pix.HOLLOW, 12)
	_text("最终资金", 111, y + 51, 21, PAPER, face, 114)
	_text("$%d" % game.capital, 244, y + 54, 26, c, prize, 205)
	_right("本夜 " + _money(game.last.pnl), 702, y + 52, 235, 20, PAPER, bold)
	var points := [Market.INITIAL] + ledger
	var low: int = points.min()
	var high: int = maxi(low + 10, points.max())
	var prev := Vector2.ZERO
	for i in points.size():
		var p := Vector2(117 + i * 577.0 / maxi(1, ledger.size()), y + 183 - 90.0 * (int(points[i]) - low) / (high - low))
		if i:
			var u := _step(0.15 + 0.06 * (i - 1), 0.12)
			if u == 0:
				break
			draw_line(prev, prev.lerp(p, u), up_color if p.y <= prev.y else down_color, 3.0, false)
			if u < 1:
				break
		draw_rect(Rect2(Pix.snap(p.x), Pix.snap(p.y + 6), 3.0, maxf(3.0, y + 195 - p.y - 6)), Color("ecc57b28"))
		Pix.diamond(self, p.x, p.y, 6.0 if i == game.day else 3.0, IVORY)
		prev = p
	_button("details", "收盘明细", 288, y + 201, 240, 48, "bare", 18)
	if not won and not review.is_empty():
		_mid(review, 81, y + 289, 654, 18, GOLD, bold)
	var by := 630.0 + _offset * 0.6
	_button("repeat", "原局重试", 81, by, 213, 66, "action", 22)
	_button("new", "随机新局", 312, by, 201, 66, "", 20)
	_button("title", "返回首页", 531, by, 204, 66, "", 20)
	_table_menu()
	RunSetup.share_button(self,Rect2(81,by+81,654,62))
	Epiphany.paint_seal(self, _bounds())
