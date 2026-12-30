extends RefCounted

## Original 16 px Hangul. Each syllable is composed of a leading consonant,
## a vowel to its right, below or both, and an optional final consonant.
## The same stroke set fits narrow compounds and wide horizontal syllables.
const EM := 16
const FIRST := 0xac00
const LIMIT := 0xd7a4
const DOUBLE := {1: 0, 4: 3, 8: 7, 10: 9, 13: 12}
const TAIL := [[], [0], [1], [0, 9], [2], [2, 12], [2, 18], [3], [5], [5, 0], [5, 6],
	[5, 7], [5, 9], [5, 16], [5, 17], [5, 18], [6], [7], [7, 9], [9], [10], [11], [12],
	[14], [15], [16], [17], [18]]
# Only build the glyphs actually used. The short extra run covers the language
# picker, touch bindings and final-stage requirement outside the catalogue.
const EXTRA := "한국어밀기탭또는한손가락으로두드래그옆오므리거나벌번을먼저클리어하세요"
var _atlas: Image
var _base := Vector2i.ZERO


static func build() -> FontFile:
	var chars: Dictionary = {}
	var text := FileAccess.get_file_as_string("res://data/lang_ko.json") + EXTRA
	var demo := preload("res://scripts/core/demo_text.gd")
	text += "".join(demo.STRINGS.ko) + "".join(demo.COPY.ko)
	for pair: Array in preload("res://scripts/ui/island_dialogue.gd").LINES.ko:
		text += "".join(pair)
	if FileAccess.file_exists("res://data/bonus_i18n.json"):
		text += FileAccess.get_file_as_string("res://data/bonus_i18n.json")
	for index in text.length():
		var code := text.unicode_at(index)
		if code >= FIRST and code < LIMIT:
			chars[code] = true
	var font := FontFile.new()
	font.fixed_size = EM
	font.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_ENABLED
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	font.set_cache_ascent(0, EM, 13.0)
	font.set_cache_descent(0, EM, 3.0)
	var size := Vector2i(EM, 0)
	var pen := new()
	var columns := 32
	pen._atlas = Image.create(columns * EM, ceili(float(chars.size()) / columns) * EM, false, Image.FORMAT_RGBA8)
	var slot := 0
	for code: int in chars:
		var at := Vector2i(slot % columns, floori(float(slot) / columns)) * EM
		pen._base = at + Vector2i.RIGHT
		pen._syllable(code - FIRST)
		font.set_glyph_advance(0, EM, code, Vector2(EM, 0))
		font.set_glyph_offset(0, size, code, Vector2(0, -13))
		font.set_glyph_size(0, size, code, Vector2(EM, EM))
		font.set_glyph_uv_rect(0, size, code, Rect2(at, Vector2i(EM, EM)))
		font.set_glyph_texture_idx(0, size, code, 0)
		slot += 1
	font.set_texture_image(0, size, 0, pen._atlas)
	return font


func _bar(x: int, y: int, width: int) -> void:
	_atlas.fill_rect(Rect2i(_base.x + x, _base.y + y, width, 1), Color.WHITE)


func _stem(x: int, y: int, height: int) -> void:
	_atlas.fill_rect(Rect2i(_base.x + x, _base.y + y, 1, height), Color.WHITE)


func _loop(x: int, y: int, w: int, h: int) -> void:
	var inset := 2 if w > 5 and h > 4 else 1
	_bar(x + inset, y, w - inset * 2)
	_bar(x + inset, y + h - 1, w - inset * 2)
	_stem(x, y + inset, h - inset * 2)
	_stem(x + w - 1, y + inset, h - inset * 2)
	if inset == 2:
		for side: int in [x + 1, x + w - 2]:
			_bar(side, y + 1, 1)
			_bar(side, y + h - 2, 1)


func _fork(x: int, y: int, w: int, h: int) -> void:
	# Short stem and splayed legs for siot, jieut and chieut.
	var stem := maxi(0, (h - 3) >> 1)
	var mid := (w - 1) >> 1
	if stem > 0:
		_stem(x + mid, y, stem)
	var span := h - 1 - stem
	var previous := -1
	for row in span + 1:
		var d := roundi(float(mid * row) / span)
		var start := mini(d, previous + 1)
		_bar(x + mid - d, y + stem + row, d - start + 1)
		_bar(x + w - 1 - mid + start, y + stem + row, d - start + 1)
		previous = d


func _consonant(id: int, x: int, y: int, w: int, h: int) -> void:
	if DOUBLE.has(id):
		_pair(DOUBLE[id], DOUBLE[id], x, y, w, h)
		return
	var last := x + w - 1
	var bottom := y + h - 1
	var middle := (h - 1) >> 1
	match id:
		0, 15: # giyeok, kieuk
			_bar(x, y, w)
			_stem(last, y, h)
			if id == 15:
				_bar(x, y + middle, w)
		2: # nieun
			_stem(x, y, h)
			_bar(x, bottom, w)
		3, 16: # digeut, tieut
			_bar(x, y, w)
			_stem(x, y, h)
			_bar(x, bottom, w)
			if id == 16:
				_bar(x, y + middle, w)
		5: # rieul
			_bar(x, y, w)
			_stem(last, y, middle)
			_bar(x, y + middle, w)
			_stem(x, y + middle, h - middle)
			_bar(x, bottom, w)
		6, 7: # mieum, bieup
			_stem(x, y, h)
			_stem(last, y, h)
			_bar(x, y + (0 if id == 6 else middle), w)
			_bar(x, bottom, w)
		9:
			_fork(x, y, w, h)
		11:
			_loop(x, y, w, h)
		12, 14, 18:
			var roof := 0
			if id != 12:
				_bar(x + (w >> 1) - 1, y, 2)
				roof = 2 if h >= 6 else 1
			_bar(x, y + roof, w)
			var lower := roof + (2 if h >= 7 else 1)
			if id == 18:
				var pad := 1 if w >= 6 else 0
				_loop(x + pad, y + lower, w - 2 * pad, h - lower)
			else:
				_fork(x, y + roof + 1, w, h - roof - 1)
		17: # pieup
			_bar(x, y, w)
			_bar(x, bottom, w)
			var pad := 2 if w >= 7 else 1
			_stem(x + pad, y, h)
			_stem(last - pad, y, h)


func _pair(a: int, b: int, x: int, y: int, w: int, h: int) -> void:
	var each := (w - 1) >> 1
	_consonant(a, x, y, each, h)
	_consonant(b, x + w - each, y, each, h)


func _vertical(vowel: int, h: int) -> void:
	# The eight side vowels are grouped in pairs with a second stem.
	if vowel == 20:
		_stem(11, 0, h)
		return
	var double_stem := (vowel & 1) == 1
	var left := vowel >= 4
	var stem := (10 if double_stem else 12) if left else (9 if double_stem else 10)
	_stem(stem, 0, h)
	if double_stem:
		_stem(13, 0, h)
	var second := (vowel & 2) != 0
	var mid := (h - 1) >> 1
	var x := 8 if left else stem
	var length := (stem - x + 1) if left else (14 - x)
	if second:
		_bar(x, mid - 1, length)
		_bar(x, mid + 1, length)
	else:
		_bar(x, mid, length)


func _horizontal(vowel: int, w: int, bottom: int) -> void:
	if vowel == 18 or vowel == 19:
		_bar(0, bottom - 1, w)
		return
	var up := vowel < 13
	_bar(0, bottom if up else bottom - 2, w)
	if vowel == 12 or vowel == 17:
		_stem((w >> 1) - 2, bottom - 2, 3)
		_stem((w >> 1) + 2, bottom - 2, 3)
	else:
		_stem((w - 1) >> 1, bottom - 2, 3)


func _syllable(id: int) -> void:
	var initial := floori(float(id) / 588)
	var vowel := floori(float(id) / 28) % 21
	var tail: Array = TAIL[id % 28]
	var open := tail.is_empty()
	var height := 14 if open else 9
	if vowel < 8 or vowel == 20:
		var width := 9 if vowel == 20 else 7
		_consonant(initial, 0, 2 if open else 1, width, 9 if open else 7)
		_vertical(vowel, height)
	else:
		var basic := vowel in [8, 12, 13, 17, 18]
		var width := 14 if basic else 8
		_consonant(initial, 2 if basic else 0, 1 if open else 0, 10 if basic else 7, 7 if open else 5)
		_horizontal(vowel, width, 12 if open else 8)
		if not basic:
			var side: int = {9: 0, 10: 1, 11: 20, 14: 4, 15: 5, 16: 20, 19: 20}[vowel]
			_vertical(side, height)
	if tail.size() == 1:
		_consonant(tail[0], 2, 10, 10, 5)
	elif tail.size() == 2:
		_pair(tail[0], tail[1], 1, 10, 11, 5)
