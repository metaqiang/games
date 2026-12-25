class_name StageTransition
extends Control

## One clock drives the cover and both scene hand-offs. The board is only
## rebuilt behind opaque black. There are no deferred timers to outlive a retry.
enum Phase { IDLE, INTRO, CLEAR }
enum Event { NONE, LOAD_BOARD, OPEN_MAP, FINISHED }

const PAPER := Color("#fff7de")
const INK := Color("#081021")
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
	caption = GameData.loc("第 %02d 关", "LEVEL %02d") % (level + 1)
	_title_size = 72
	while _title_size > 36 and _width(heading, _title_size, _tracking()) > 880:
		_title_size -= 12
	accessibility_name = caption + "  " + heading
	handoff = 0.12 if _still else 0.26
	duration = 1.02 if _still else 1.62


func celebrate(level: int, homecoming: bool, new_light: bool = false) -> void:
	_begin(Phase.CLEAR, level)
	heading = GameData.loc("通过", "CLEAR")
	caption = ""
	if homecoming:
		var resident := GameData.island_resident(GameData.island_for(level))
		caption = GameData.loc("%s回来了", "%s has returned") % resident
		if GameData.cleared_count() == GameData.levels.size():
			heading = GameData.loc("全部通过", "ALL CLEAR")
	var opened := false
	if new_light:
		var total := GameData.cleared_count()
		var lit := GameData.loc("点亮第 %d 盏海灯", "Lantern %d lit") % total
		var shores := PackedStringArray()
		for island in GameData.islands.size():
			if island >= GameData.prefs.passage and GameData.lights_required(island) == total:
				shores.append(GameData.island_name(island))
		opened = not shores.is_empty() or GameData.just_opened_finale(level)
		if not shores.is_empty():
			var suffix := GameData.loc("   ·   %s已开放", "   ·   %s is open" if shores.size() == 1 else "   ·   %s are open")
			lit += suffix % GameData.loc("和", " & ").join(shores)
		elif opened:
			lit += GameData.loc("   ·   第 %d 关已开放", "   ·   Level %d is open") % GameData.levels.size()
		elif not caption.is_empty():
			lit += "   ·   " + caption
		caption = lit
	accessibility_name = heading + "  " + caption
	handoff = 1.95 if opened else (1.68 if homecoming else 1.36)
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


func _drop(at: Vector2, a: float) -> void:
	var palette := [Color.TRANSPARENT, _light, _light.lerp(Color("#239ca6"), 0.65), Color.WHITE]
	for row in DROP.size():
		for col in DROP[row].length():
			var value := int(DROP[row][col])
			if value:
				_dash(at + Vector2(col - 4, row - 5) * 3.0, 3, 3, Color(palette[value], a))


# A falling bead settles just above the water. The two ends of the same
# ripple reappear under the solved message on the board.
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


func _clear(centre: Vector2) -> void:
	# The first two dance steps are unobscured even when the cat is dead centre.
	var rise := 1.0 if _still else smoothstep(0.38, 0.59, elapsed)
	var a := smoothstep(0.0 if _still else 0.38, 0.15 if _still else 0.56, elapsed) * (1.0 - smoothstep(handoff - 0.18, handoff, elapsed))
	var at := centre + Vector2(0, roundf((1.0 - rise) * 8.0))
	var span := maxf(158, _width(caption, 24, 1) * 0.5 + 12)
	for band in 10:
		_dash(at + Vector2(0, 10), span * 2 + band * 22, 104 + band * 8, Color(INK, 0.085 * a))
	var track := 10 if GameData.wide_glyphs() else 4
	var half := _width(heading, 60, track) * 0.5
	for side: int in [-1, 1]:
		var p := at + Vector2(side * (half + 34), 0)
		_dash(p, 18, 4, Color(_light, a))
		_dash(p, 4, 18, Color(_light, a))
		_dash(p + Vector2(side * 16, -9), 4, 4, Color(PAPER, a))
	_line(heading, at + Vector2(0, 6), 60, track, Color(INK, a))
	_line(heading, at + Vector2(0, 3), 60, track, Color(_light.darkened(0.54), a))
	_line(heading, at, 60, track, Color(PAPER, a))
	var wave := 1.0 if _still else smoothstep(0.03, 0.76, elapsed)
	if caption.is_empty():
		_ripples(at + Vector2(0, 44), wave, a)
	else:
		_line(caption, at + Vector2(0, 58), 24, 1, Color(INK, a))
		_line(caption, at + Vector2(0, 55), 24, 1, Color(_light, a))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(Color.BLACK if phase == Phase.INTRO else INK, cover()))
	if phase == Phase.INTRO:
		_intro((size * 0.5).round())
	elif phase == Phase.CLEAR:
		_clear((size * 0.5).round())
