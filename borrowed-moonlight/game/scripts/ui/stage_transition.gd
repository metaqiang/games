class_name StageTransition
extends Control

## One clock drives the cover and both scene hand-offs. The board is only
## rebuilt behind opaque black. There are no deferred timers to outlive a retry.
enum Phase { IDLE, INTRO, CLEAR }
enum Event { NONE, LOAD_BOARD, OPEN_MAP, FINISHED }

const PAPER := Color("#fff7de")
const INK := Color("#081021")
const GOLD := Color("#ffcf78")
const LAMP_PITCH := 44
const DROP := [
	"    1    ",
	"    1    ",
	"   121   ",
	"  12221  ",
	"  13221  ",
	" 1332221 ",
	" 1322221 ",
	" 1222221 ",
	"  12221  ",
	"   111   ",
]
var phase := Phase.IDLE
var index := 0
var heading := ""
var caption := ""
var elapsed := 0.0
var handoff := 0.0
var duration := 0.0
var changed := false
var _fast := false
var _still := false
var _light := UITheme.MINT
var _title_size := 72
var _font: Font
var _lamps: Array[bool] = []
var _new_light: bool = false
var _notice: String = ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = TEXTURE_FILTER_NEAREST
	mouse_filter = MOUSE_FILTER_STOP
	_font = UITheme.get_font()
	hide()


func _begin(kind: Phase, level: int) -> void:
	index = level
	phase = kind
	elapsed = 0.0
	changed = false
	_fast = false
	_still = GameData.prefs.reduced
	_light = Color(String(GameData.get_island(GameData.island_for(level)).highlight))
	show()
	queue_redraw()


func introduce(level: int) -> void:
	_begin(Phase.INTRO, level)
	heading = GameData.level_name(level)
	caption = GameData.loc("第 %02d 关", "LEVEL %02d") % GameData.level_number(level)
	if GameData.is_bonus(level):
		caption = GameData.demo_copy("future") + "   ·   " + GameData.puzzle_label(level)
	_title_size = 72
	while _title_size > 36 and _width(heading, _title_size, _tracking()) > 880:
		_title_size -= 12
	accessibility_name = caption + "  " + heading
	handoff = 0.12 if _still else 0.26
	duration = 1.02 if _still else 1.62


func celebrate(level: int, homecoming: bool, new_light: bool = false) -> void:
	_begin(Phase.CLEAR, level)
	# The chart branches. Capture the actual stops on this shore after
	# record_win, before the map can take over or a profile changes.
	var shore: int = GameData.island_for(level)
	_lamps.clear()
	for stop: int in GameData.PER_ISLAND:
		_lamps.append(GameData.is_cleared(shore * GameData.PER_ISLAND + stop))
	_new_light = new_light and _lamps[level % GameData.PER_ISLAND]
	heading = GameData.island_name(shore)
	caption = GameData.level_name(level) + "   ·   " + GameData.loc("通过", "CLEAR")
	_notice = ""
	var lights := GameData.cleared_count()
	var total := GameData.edition_level_count()
	# The last lamp on the second shore can precede a skipped side path.
	# Celebrate each milestone once, including when both happen together.
	var demo_end := _new_light and GameData.is_public_demo() and (GameData.level_number(level) == total or lights == total)
	if homecoming:
		_notice = GameData.loc("%s回来了", "%s has returned") % GameData.island_resident(shore)
		if lights == total and not GameData.is_public_demo():
			heading = GameData.loc("全部通过", "ALL CLEAR")
	var opened: bool = false
	if demo_end:
		heading = GameData.demo_complete_text()
		caption = GameData.loc("海灯 %d/%d", "Lanterns %d/%d") % [lights, total]
		if lights == total:
			caption = GameData.loc("全部通过", "ALL CLEAR") + "   ·   " + caption
	elif _new_light:
		caption = GameData.loc("点亮第 %d 盏海灯", "Lantern %d lit") % lights
		var shores: PackedStringArray = PackedStringArray()
		for island: int in GameData.islands.size():
			if GameData.is_in_edition(island * GameData.PER_ISLAND) and GameData.just_opened_island(island, level):
				shores.append(GameData.island_name(island))
		opened = not shores.is_empty() or (not GameData.is_public_demo() and GameData.just_opened_finale(level))
		if not shores.is_empty():
			var suffix: String = GameData.loc("   ·   %s已开放", "   ·   %s is open" if shores.size() == 1 else "   ·   %s are open")
			caption += suffix % GameData.loc("和", " & ").join(shores)
		elif opened:
			caption += GameData.loc("   ·   第 %d 关已开放", "   ·   Level %d is open") % total
	if GameData.is_bonus(level):
		heading = GameData.demo_copy("future")
		_lamps.clear()
		for i in GameData.bonus_levels.size():
			_lamps.append(GameData.bonus_cleared(i))
	elif _new_light and GameData.is_public_demo() and lights == GameData.BONUS_UNLOCK:
		var key := InputGlyphs.glyph("hint") if InputGlyphs.using_gamepad else "T"
		_notice = key + "   ·   " + GameData.demo_copy("future")
		opened = true
	if not demo_end and not opened and not _notice.is_empty():
		caption += "   ·   " + _notice
		_notice = ""
	_title_size = 48 if _width(heading, 48, _tracking()) < 640 else 36
	accessibility_name = (heading + "  " + caption + "  " + _notice).strip_edges()
	handoff = 2.35 if demo_end else (1.95 if opened else (1.68 if homecoming else 1.36))
	duration = handoff + (0.12 if _still else 0.26)


func cancel() -> void:
	phase = Phase.IDLE
	hide()


func hurry() -> void:
	_fast = true


func advance(delta: float) -> Event:
	if phase == Phase.IDLE:
		return Event.NONE
	elapsed += minf(0.09, delta * (5.0 if _fast else 1.0))
	queue_redraw()
	if not changed and elapsed >= handoff:
		changed = true
		return Event.LOAD_BOARD if phase == Phase.INTRO else Event.OPEN_MAP
	if elapsed >= duration:
		cancel()
		return Event.FINISHED
	return Event.NONE


func cover() -> float:
	if phase == Phase.CLEAR:
		return 0.26 * smoothstep(0.0, 0.18, elapsed) * (1.0 - smoothstep(handoff, duration, elapsed))
	if phase == Phase.INTRO:
		var out_time := 0.14 if _still else 0.36
		return smoothstep(0.0, handoff, elapsed) * (1.0 - smoothstep(duration - out_time, duration, elapsed))
	return 0.0


func _tracking() -> int:
	return 8 if GameData.wide_glyphs() else 2


func _width(word: String, px: int, gap: int) -> float:
	var width := -float(gap)
	for ch in word:
		width += _font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + gap
	return width


func _line(word: String, centre: Vector2, px: int, gap: int, ink: Color) -> void:
	var pos := (centre + Vector2(-0.5 * _width(word, px, gap), 0.5 * (_font.get_ascent(px) - _font.get_descent(px)))).round()
	for ch in word:
		draw_string(_font, pos.round(), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)
		pos.x += _font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + gap


func _dash(at: Vector2, length: float, thick: float, color: Color) -> void:
	draw_rect(Rect2((at - Vector2(length, thick) * 0.5).round(), Vector2(length, thick)), color)


func _drop(at: Vector2, a: float, pixel: float = 3.0) -> void:
	var palette := [Color.TRANSPARENT, _light, _light.lerp(Color("#239ca6"), 0.65), Color.WHITE]
	for row in DROP.size():
		for col in DROP[row].length():
			var value := int(DROP[row][col])
			if value:
				_dash(at + Vector2(col - 4, row - 5) * pixel, pixel, pixel, Color(palette[value], a))


# The falling bead on entry returns to light a lamp at the end of the level.
func _ripples(origin: Vector2, progress: float, a: float) -> void:
	var spread := 1.0 - pow(1.0 - progress, 3.0)
	var w := roundf(20.0 + 48.0 * spread)
	for side: int in [-1, 1]:
		var end := origin + Vector2(side * w, 0)
		_dash(end, 24, 2, Color(_light, 0.68 * a))
		_dash(end + Vector2(-9 * side, 3), 14, 2, Color(_light, 0.46 * a))
		_dash(end + Vector2(23 * side, -3), 8, 2, Color(_light, 0.50 * a))
		_dash(origin + Vector2(side * (w - 24), 7), 19, 2, Color(_light, 0.35 * a))
	_dash(origin, 28, 3, Color(_light, a))
	_dash(origin + Vector2(0, 5), 14, 2, Color(_light, a * 0.6))
	_dash(origin + Vector2(0, 10), 6, 2, Color(_light, a * 0.3))


func _intro(centre: Vector2) -> void:
	var t := elapsed - handoff
	var a := smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(duration - 0.48, duration - 0.26, elapsed))
	if a <= 0:
		return
	var heading_at := centre + Vector2(0, 3)
	var row := centre - Vector2(0, 70)
	var gap := 3
	var wing := roundf(_width(caption, 24, gap) * 0.5) + 33
	_line(caption, row, 24, gap, Color(_light, a))
	for side: int in [-1, 1]:
		_dash(row + Vector2(wing * side, 0), 30, 2, Color(_light, a * 0.55))
		_dash(row + Vector2((wing + 23) * side, 0), 4, 4, Color(_light, a))
	var rise := 1.0 if _still else smoothstep(0.015, 0.26, t)
	heading_at.y += roundf((1.0 - rise) * 8.0)
	_line(heading, heading_at + Vector2(0, 4), _title_size, _tracking(), Color(_light.darkened(0.66), a * rise))
	_line(heading, heading_at, _title_size, _tracking(), Color(PAPER, a * rise))
	var shore := centre + Vector2(0, 96)
	var fall := 1.0 if _still else smoothstep(0.12, 0.46, t)
	var wave := 1.0 if _still else smoothstep(0.39, 0.96, t)
	_drop(shore - Vector2(0, 17 + roundf((1.0 - fall) * 20)), a * fall)
	_ripples(shore, wave, a * fall)


func _lamp_strength(stop: int) -> float:
	if not _lamps[stop]:
		return 0.0
	if _still or not _new_light or stop != index % GameData.PER_ISLAND:
		return 1.0
	return smoothstep(0.48, 0.65, elapsed)


func _sea_lamp(at: Vector2, stop: int, a: float) -> void:
	var current: bool = stop == index % GameData.PER_ISLAND
	var strength: float = _lamp_strength(stop)
	var glow: float = strength * a
	var rim: Color = Color("#6688a5").lerp(GOLD, strength)
	var glass: Color = Color("#162d49").lerp(Color("#ffad4a"), strength)
	var face: Vector2 = at - Vector2(0, 12 if current else 9)
	var w: float = 24.0 if current else 16.0
	var h: float = 18.0 if current else 12.0
	if glow > 0:
		for band: int in 4:
			_dash(face, w + 10 + band * 6, h + 8 + band * 6, Color(GOLD, 0.10 * glow))
	# Brass roof, glass and hull. The solved stop is a taller beacon.
	_dash(face, w, h, Color(rim, a))
	_dash(face, w - 4, h - 4, Color(glass, a))
	_dash(face - Vector2(0, h * 0.5 + 1), w + 4, 2, Color(rim, a))
	_dash(face - Vector2(0, h * 0.5 + 3), w - 6, 2, Color(rim, a))
	_dash(at - Vector2(0, 1), w + 6, 4, Color(rim, a))
	_dash(face, w - 10, h - 6, Color(PAPER, glow))
	# Broken bands on the water share the same pixel grid as the lamps.
	_dash(at + Vector2(0, 4), LAMP_PITCH - 2, 2, Color(_light, 0.46 * a))
	var clock: float = 0.0 if _still else elapsed
	for band: int in 4:
		var drift: float = roundf(3.0 * sin(clock * 8.0 + stop + band * 2.0))
		_dash(at + Vector2(drift, 8 + band * 5), w - band * 4, 3, Color(rim, (0.75 - band * 0.17) * a))
	if not current:
		return
	if _new_light and not _still and strength < 1.0:
		var fall: float = smoothstep(0.21, 0.54, elapsed)
		_drop(face - Vector2(0, 29 * (1.0 - fall)), (1.0 - strength) * a, 2)
	var flare: float = 1.0 if _still else smoothstep(0.50, 0.79, elapsed)
	var star: Vector2 = face - Vector2(0, 14 + roundf(10 * flare))
	_dash(star, 4, 14, Color(PAPER, a * flare))
	_dash(star, 12, 4, Color(PAPER, a * flare))
	_dash(star + Vector2(10, -6), 3, 3, Color(GOLD, a * flare))


func _clear(centre: Vector2) -> void:
	# Keep the cat's dance visible below the harbour. The island, the lamps
	# and the unlock message all fade before the chart takes over.
	var a: float = smoothstep(0.0 if _still else 0.15, 0.15 if _still else 0.36, elapsed) * (1.0 - smoothstep(handoff - 0.18, handoff, elapsed))
	if a <= 0.0:
		return
	var at: Vector2 = Vector2(centre.x, roundf(size.y * 0.255))
	var title_at: Vector2 = at - Vector2(0, 65)
	var half: float = _width(heading, _title_size, _tracking()) * 0.5
	var span: float = maxf(214, maxf(half + 60, _width(caption, 24, 1) * 0.5 + 16))
	var extra: int = 0 if _notice.is_empty() else 32
	for band: int in 12:
		_dash(at + Vector2(0, extra / 2.0), span * 2 + band * 28, 204 + extra + band * 8, Color(INK, 0.135 * a))
	for side: int in [-1, 1]:
		var wing: Vector2 = title_at + Vector2(side * (half + 36), 0)
		_dash(wing, 30, 2, Color(_light, 0.65 * a))
		_dash(wing + Vector2(side * 24, 0), 4, 4, Color(_light, a))
	_line(heading, title_at + Vector2(0, 4), _title_size, _tracking(), Color(_light.darkened(0.62), a))
	_line(heading, title_at, _title_size, _tracking(), Color(PAPER, a))
	for stop: int in _lamps.size():
		var x: float = (stop - (_lamps.size() - 1) * 0.5) * LAMP_PITCH
		_sea_lamp(at + Vector2(x, 16), stop, a)
	var reveal: float = a if _still or not _new_light else a * smoothstep(0.45, 0.60, elapsed)
	_line(caption, at + Vector2(0, 74), 24, 1, Color(INK, reveal))
	_line(caption, at + Vector2(0, 71), 24, 1, Color(_light, reveal))
	if not _notice.is_empty():
		_line(_notice, at + Vector2(0, 103), 24, 1, Color(GOLD, reveal))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(Color.BLACK if phase == Phase.INTRO else INK, cover()))
	if phase == Phase.INTRO:
		_intro((size * 0.5).round())
	elif phase == Phase.CLEAR:
		_clear((size * 0.5).round())
