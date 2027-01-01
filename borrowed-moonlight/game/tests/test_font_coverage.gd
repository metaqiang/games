extends SceneTree

## Run in the studio runner's disposable copy with --script res://tests/test_font_coverage.gd.
## An installed desktop font can mask a missing glyph even in a headless build.
const Dialogue := preload("res://scripts/ui/island_dialogue.gd")
const RUSSIAN := "АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯабвгдеёжзийклмнопрстуфхцчшщъыьэюя"
const LATIN := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
var game: Node
var ts := TextServerManager.get_primary_interface()
var failures := 0


func _init() -> void:
	if DisplayServer.get_name() != "headless" or not OS.get_user_data_dir().get_file().begins_with("qa-"):
		printerr("Use the isolated studio runner.")
		quit(1)
		return
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		if failures <= 20:
			printerr("Font coverage: ", why)


func _add(chars: Dictionary, text: String) -> void:
	for ch: String in text:
		if ch.unicode_at(0) >= 32:
			chars[ch] = true


# English and simplified Chinese use literal strings, including keycap symbols.
func _interface() -> Dictionary:
	var chars := {}
	var literal := RegEx.create_from_string('"([^"\\n]+)"')
	for folder: String in ["res://scripts/", "res://scripts/core/", "res://scripts/ui/"]:
		for file: String in DirAccess.get_files_at(folder):
			if not file.ends_with(".gd") or file in ["pixel_fallback.gd", "hangul.gd"]:
				continue
			for hit: RegExMatch in literal.search_all(FileAccess.get_file_as_string(folder + file)):
				_add(chars, hit.get_string(1))
	return chars


func _language(lang: String) -> Dictionary:
	var chars := {}
	game.prefs.lang = lang
	_add(chars, game.language_name())
	_add(chars, game.demo_import_notice())
	if lang not in ["zh", "en"]:
		var catalogue: Dictionary = game._catalogue(lang)
		_check(not catalogue.is_empty(), "missing catalogue " + lang)
		for line: String in catalogue.get("ui", {}).values():
			_add(chars, line)
	for index: int in game.islands.size():
		_add(chars, game.island_name(index) + game.island_motif(index) + game.island_resident(index))
		for line: String in Dialogue.LINES[lang][index]:
			_add(chars, line)
	for index: int in game.levels.size():
		_add(chars, game.level_name(index) + game.level_cue(index) + game.level_nudge(index) + game.level_hint(index))
	for index in range(game.islands.size(), game.CHART_ORDER.size()):
		_add(chars, game.island_name(index))
	for index in range(game.levels.size(), game.trail_stops.size()):
		_add(chars, game.level_name(index))
	for puzzle: Dictionary in game.moonrise.values():
		_add(chars, puzzle.get("nudge_" + lang, ""))
	return chars


func _shape(font: Font, lang: String, chars: Dictionary, label: String) -> void:
	var rids := font.get_rids()
	var text := "".join(chars.keys())
	for size: int in [12, 24]:
		var run := ts.create_shaped_text()
		_check(ts.shaped_text_add_string(run, text, rids, size, {}, lang), "cannot shape " + label)
		var glyphs := ts.shaped_text_get_glyphs(run)
		_check(not glyphs.is_empty(), "empty glyph run " + label)
		for glyph: Dictionary in glyphs:
			var code := text.unicode_at(glyph.start)
			if glyph.font_rid not in rids or glyph.index == 0:
				_check(false, "%s %dpx missing or system glyph U+%04X %s" % [label, size, code, String.chr(code)])
			elif (code >= 0x00c0 and code <= 0x017f) or (code >= 0x0400 and code <= 0x04ff):
				_check(glyph.font_rid == rids[0], "%s fallback letter U+%04X %s" % [label, code, String.chr(code)])
		ts.free_rid(run)


# Distinct character IDs can still rasterize as the same letter at small sizes.
# Compare cropped ink, ignoring side bearings and the atlas position.
func _check_russian(rid: RID, label: String) -> void:
	var size := Vector2i(12, 0)
	ts.font_render_range(rid, size, 0x401, 0x451)
	var pages: Dictionary[int, Image] = {}
	var forms := {}
	for ch: String in RUSSIAN:
		var index := ts.font_get_glyph_index(rid, size.x, ch.unicode_at(0), 0)
		var page := ts.font_get_glyph_texture_idx(rid, size, index)
		var rect := Rect2i(ts.font_get_glyph_uv_rect(rid, size, index))
		if page < 0 or not rect.has_area():
			_check(false, label + " missing bitmap for " + ch)
			continue
		if not pages.has(page):
			pages[page] = ts.font_get_texture_image(rid, size, page)
		if not pages[page]:
			_check(false, label + " missing texture for " + ch)
			continue
		var glyph := pages[page].get_region(rect)
		var bounds := glyph.get_used_rect()
		if not bounds.has_area():
			_check(false, label + " blank glyph for " + ch)
			continue
		var ink := glyph.get_region(bounds).get_data()
		_check(not forms.has(ink), "%s identical 12px letters %s and %s" % [label, forms.get(ink, ""), ch])
		forms[ink] = ch


func _face(font: Font, label: String, languages: Dictionary) -> void:
	var rids := font.get_rids()
	_check(font != ThemeDB.fallback_font and not rids.is_empty(), "missing " + label)
	if rids.is_empty():
		return
	for rid: RID in rids:
		_check(not ts.font_is_allow_system_fallback(rid), "system fallback enabled on " + label + " " + ts.font_get_name(rid))
	# Test the entire alphabet, even letters absent from the current translation.
	for ch: String in LATIN + RUSSIAN:
		var code := ch.unicode_at(0)
		var index := ts.font_get_glyph_index(rids[0], 24, code, 0)
		_check(index > 0 and ts.font_get_glyph_advance(rids[0], 24, index).x > 0, label + " missing primary glyph " + ch)
	_check_russian(rids[0], label)
	for lang: String in languages:
		_shape(font, lang, languages[lang], label + " " + (lang if lang else "UI"))
	print(label, " ", ts.font_get_name(rids[0]), ", bundled faces ", rids.size())


func _run() -> void:
	game = root.get_node("GameData")
	var ui: Script = load("res://scripts/ui/ui_theme.gd")
	var previous: String = game.prefs.lang
	var languages := {}
	_check(game.Store.LANGUAGE_NAMES.size() == 12 and game.levels.size() == 81 and game.islands.size() == 9, "incomplete campaign")
	for lang: String in game.Store.LANGUAGE_NAMES:
		languages[lang] = _language(lang)
	game.prefs.lang = previous
	languages[""] = _interface()
	_add(languages[""], LATIN + RUSSIAN)
	var regular: Font = ui.get_font(false)
	var bold: Font = ui.get_font(true)
	_check(regular != bold, "regular and bold resolve to the same face")
	_face(regular, "regular", languages)
	_face(bold, "bold", languages)
	var distinct := {}
	for lang: String in languages:
		distinct.merge(languages[lang])
	print("Font coverage ", game.Store.LANGUAGE_NAMES.size(), " languages, ", distinct.size(), " characters, failures ", failures)
	if failures == 0:
		print("FONT COVERAGE CHECK PASSED")
	quit(1 if failures else 0)
