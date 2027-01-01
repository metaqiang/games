extends RefCounted
## The source strings stay in the rules and save logs. Translate only at draw time.
const CODES := ["zh_CN", "zh_TW", "en", "ja", "ko", "fr", "de", "es", "it", "pt_BR", "pl", "ru"]
const NAMES := ["简体中文", "繁體中文", "English", "日本語", "한국어", "Français", "Deutsch", "Español", "Italiano", "Português (Brasil)", "Polski", "Русский"]
const FILES := ["lang_core", "lang_guide", "lang_desk", "lang_lessons", "lang_seed", "lang_archive", "lang_office", "lang_route", "lang_piles"]
const COLS := 3
var locale := ""
var cursor := 0
var _words := {}
var _templates: Array[Dictionary] = []
var _fragments := {}
var _cache := {}


static func initial_locale(raw: String) -> String:
	var parts := raw.to_lower().replace("-", "_").get_slice(".", 0).split("_")
	var code := parts[0] if not parts.is_empty() else ""
	if code == "zh":
		if "hans" in parts: return "zh_CN"
		return "zh_TW" if "hant" in parts or "tw" in parts or "hk" in parts or "mo" in parts else "zh_CN"
	if code == "pt": return "pt_BR"
	return code if code in CODES else "en"


func _init() -> void:
	set_language(initial_locale(OS.get_locale()))


func set_language(code: String) -> void:
	if code == locale or code not in CODES: return
	locale = code
	cursor = CODES.find(code)
	_words.clear()
	_templates.clear()
	_fragments.clear()
	_cache.clear()
	if cursor == 0: return
	var slots := RegEx.create_from_string("\\{([0-9]+)\\}")
	for file: String in FILES:
		var path := "res://data/%s.json" % file
		if not FileAccess.file_exists(path): continue
		var table: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not table is Dictionary:
			push_error("Missing translation table " + path)
			continue
		for key: String in table:
			var values: Variant = table[key]
			if values is Array and values.size() == CODES.size() - 1 and values[cursor - 1] is String:
				var value: String = values[cursor - 1]
				_words[key] = _positions(value) if code=="zh_TW" else value
			else:
				push_error("Malformed translation row " + key)
	var keys := _words.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
	for key: String in keys:
		if key.is_empty(): continue
		var hits := slots.search_all(key)
		if not hits.is_empty():
			var pattern := "(?s)^"
			var position := 0
			var indices: Array[int] = []
			for hit: RegExMatch in hits:
				pattern += "\\Q" + key.substr(position, hit.get_start() - position) + "\\E(.+?)"
				position = hit.get_end()
				indices.append(hit.get_string(1).to_int())
			pattern += "\\Q" + key.substr(position) + "\\E$"
			_templates.append({"match": RegEx.create_from_string(pattern), "indices": indices, "key": key})
		elif key[0].unicode_at(0) >= 0x3000:
			if not _fragments.has(key[0]): _fragments[key[0]] = []
			_fragments[key[0]].append(key)


# Keep the original catalog keys and saved descriptions readable by older
# builds. This also covers position names embedded in longer tutorial text.
static func _positions(source: String) -> String:
	return source.replace("押涨","做多").replace("押漲","做多").replace("押跌","沽空")


func text(source: String) -> String:
	if locale == "zh_CN": return _positions(source)
	if source.is_empty(): return source
	if source in NAMES: return source
	if _words.has(source): return _words[source]
	if _cache.has(source): return _cache[source]
	var value := _translate(source, 0)
	if _cache.size() >= 1024: _cache.clear()
	_cache[source] = value
	return value


func _translate(source: String, depth: int) -> String:
	if _words.has(source): return _words[source]
	var clean := source.strip_edges()
	if clean != source and not clean.is_empty():
		return source.replace(clean, _translate(clean, depth))
	var has_han := false
	for i in source.length():
		if source.unicode_at(i) >= 0x3000:
			has_han = true
			break
	if not has_han: return source
	if depth < 6:
		for row: Dictionary in _templates:
			var result: RegExMatch = row.match.search(source)
			if result == null: continue
			var values := {}
			for i in row.indices.size():
				values[str(row.indices[i])] = _translate(result.get_string(i + 1), depth + 1)
			return _words[row.key].format(values)
		for separator: String in ["\n", "    /    ", "    ·    ", " / ", " · "]:
			if source.contains(separator):
				var sections := source.split(separator)
				for i in sections.size():
					sections[i] = _translate(sections[i], depth + 1)
				return separator.join(sections)
	# Text composed from a number, a name and punctuation often has no template.
	# Scan the source once so translated fragments cannot trigger another match.
	var out := ""
	var pos := 0
	while pos < source.length():
		var found := ""
		for key: String in _fragments.get(source[pos], []):
			if source.substr(pos, key.length()) == key:
				found = key
				break
		if found.is_empty():
			out += source[pos]
			pos += 1
		else:
			out += _words[found]
			pos += found.length()
	return out


func key_input(d: Node2D, key: Key) -> void:
	# Confirm the language that is actually lit, even when changing from
	# the pointer to a keyboard or controller without moving the pointer.
	if d.hover=="close" and key in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
		key = KEY_ESCAPE
	if d.hover.begins_with("lang_"):
		var index := CODES.find(d.hover.trim_prefix("lang_"))
		if index >= 0: cursor = index
	d.hover = ""
	match key:
		KEY_LEFT, KEY_A: cursor = posmod(cursor - 1, CODES.size())
		KEY_RIGHT, KEY_D: cursor = posmod(cursor + 1, CODES.size())
		KEY_UP, KEY_W: cursor = posmod(cursor - COLS, CODES.size())
		KEY_DOWN, KEY_S: cursor = posmod(cursor + COLS, CODES.size())
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: d._action("lang_" + CODES[cursor])
		KEY_ESCAPE: d._action("close")
	d.queue_redraw()
