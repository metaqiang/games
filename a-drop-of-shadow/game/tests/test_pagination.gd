extends Node

## Exercise the real modal containers, glyph shaping and keyboard/pad focus.
## Run via tools/studio/native_check.py with an isolated user directory.
const WINDOWS := [Vector2i(1024, 576), Vector2i(1280, 720), Vector2i(1280, 800),
		Vector2i(2520, 1080), Vector2i(3840, 2160)]
const FOOTER := ["previous", "next_page", "back"]
var menus: ModalManager
var reference := {}
var context := ""
var failures := 0
var layouts := 0
var labels := 0


func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		if failures <= 12:
			printerr("FAIL: ", context, " ", detail)


func _ready() -> void:
	if DisplayServer.get_name() != "headless" or not OS.get_user_data_dir().get_file().begins_with("qa-"):
		printerr("Run with tools/studio/native_check.py in an isolated save directory.")
		get_tree().quit(1)
		return
	var prefs := GameData.prefs.duplicate(true)
	var pad := InputGlyphs.using_gamepad
	var style := InputGlyphs.pad_style
	GameData.prefs["sfx_enabled"] = false
	var game: Node = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_level(0)
	menus = game.modals
	var board: Dictionary = game.state.duplicate(true)
	_check_hud(game.hud)
	game.start_level(0)
	for window: Vector2i in WINDOWS:
		get_window().size = window
		reference.clear()
		for language: String in GameData.Store.LANGUAGE_NAMES:
			if language not in ["zh", "en"] and window != WINDOWS[0]:
				continue
			GameData.prefs.lang = language
			GameData.prefs.reduced = window.x != 1280
			GameData.prefs.achievements = {}
			if language == "en":
				for id in GameData.Awards.BOOK:
					GameData.prefs.achievements[id] = true
			await _turn_pages("help", 4)
			await _turn_pages("achievements", ceili(float(GameData.Awards.BOOK.size()) / ModalManager.AWARDS_PER_PAGE))
			_check(game.state == board and game.history.is_empty(), "pager input leaked into the puzzle")
	game.queue_free()
	await get_tree().process_frame
	InputGlyphs.using_gamepad = pad
	InputGlyphs.pad_style = style
	GameData.prefs = prefs
	GameData.save_progress()
	print("Pagination layouts %d, labels %d, failures %d" % [layouts, labels, failures])
	if failures == 0:
		print("PAGINATION CHECK PASSED")
	get_tree().quit(0 if not failures else 1)


func _check_hud(hud: HudOverlay) -> void:
	var language_before: String = GameData.prefs.lang
	var controller := InputGlyphs.using_gamepad
	var touch := InputGlyphs.using_touch
	for language: String in GameData.Store.LANGUAGE_NAMES:
		GameData.prefs.lang = language
		for idx in GameData.levels.size():
			context = "%s HUD %d" % [language, idx + 1]
			var state := PuzzleEngine.initial(GameData.get_level(idx))
			hud.begin_level(idx, [])
			hud.update_hud(idx, state, 0.0, false)
			_check_captions(hud)
			if idx == 0:
				for device: String in ["pad", "touch", "keyboard"]:
					InputGlyphs.using_gamepad = device == "pad"
					InputGlyphs.using_touch = device == "touch"
					for heading in 4:
						hud.camera_offset = heading
						hud.update_hud(idx, state, 0.0, false)
						_check_captions(hud)
				hud.camera_offset = 0
			elif hud.lbl_subtitle.visible:
				for heading in 4:
					state.view = heading
					hud.update_hud(idx, state, heading, false)
					_check_captions(hud)
				var room: Dictionary = state.worlds[0]
				room.z[room.b] = 0
				hud.update_hud(idx, state, 0.0, false)
				_check_captions(hud)
		for msg: String in GameData.MESSAGES_EN:
			hud.show_notice(GameData.translate_msg(msg))
			_check_captions(hud)
		hud.clear_notice()
		hud.update_hud(99, PuzzleEngine.initial(GameData.get_level(99)), 0.0, true)
		_check_captions(hud)
	GameData.prefs.lang = language_before
	InputGlyphs.using_gamepad = controller
	InputGlyphs.using_touch = touch


func _check_captions(hud: HudOverlay) -> void:
	for label: Label in [hud.lbl_banner, hud.lbl_subtitle]:
		if not label.visible:
			continue
		_check_label(label)
		if hud.lbl_subtitle.visible:
			_check(label.get_line_count() == 1, "stacked captions wrapped: " + label.text)
		for button in [hud.flank_left_btn, hud.flank_right_btn]:
			_check(not button.visible or not button.get_rect().intersects(label.get_rect()), "turn prompt overlap: " + label.text)


func _press(event: InputEvent) -> void:
	for down: bool in [true, false]:
		event.pressed = down
		get_viewport().push_input(event, true)


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	_press(event)


func _pad(code: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = code
	_press(event)


func _turn_pages(kind: String, pages: int) -> void:
	InputGlyphs.using_gamepad = false
	menus.open_modal("pause", 0)
	menus.open_modal(kind, 0)
	if not GameData.prefs.reduced:
		for frame in 16:
			await get_tree().process_frame
	await _layout(kind, 0, pages, "next_page")
	if kind == "help":
		for style: String in ["xbox", "ps", "nintendo", "keyboard"]:
			InputGlyphs.using_gamepad = style != "keyboard"
			InputGlyphs.pad_style = "xbox" if style == "keyboard" else style
			InputGlyphs.device_changed.emit(InputGlyphs.using_gamepad, InputGlyphs.pad_style)
			await _layout(kind, 0, pages, "next_page")
	# No manual refocus between confirmations, including wrapping in either direction.
	for direction: int in [1, -1]:
		if direction < 0:
			menus.cycle_focus(-1)
		for step in range(1, pages + 1):
			_key(KEY_KP_ENTER if step == 2 else KEY_SPACE if step == 3 else KEY_ENTER)
			await _layout(kind, posmod(step * direction, pages), pages,
					"next_page" if direction > 0 else "previous")
	for code: Key in [KEY_PAGEDOWN, KEY_PAGEUP, KEY_E, KEY_Q]:
		_key(code)
		var forward := code in [KEY_PAGEDOWN, KEY_E]
		await _layout(kind, int(forward), pages, "next_page" if forward else "previous")
	_pad(JOY_BUTTON_RIGHT_SHOULDER)
	await _layout(kind, 1, pages, "next_page")
	_pad(JOY_BUTTON_LEFT_SHOULDER)
	await _layout(kind, 0, pages, "previous")
	_pad(JOY_BUTTON_A)
	await _layout(kind, pages - 1, pages, "previous")
	# Click Next twice at the exact same coordinate through the wrap to page one.
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = reference["next_page"].get_center()
	for page in 2:
		_press(mouse)
		await _layout(kind, page, pages, "next_page")
	_key(KEY_Q)
	await _layout(kind, 0, pages, "previous")
	menus.cycle_focus(-1)
	_check(menus._focused_name() == "back", "cannot focus Back")
	_key(KEY_ENTER)
	_check(menus.current_modal == "pause" and menus._focused_name() == kind, "lost parent focus")
	menus.close_modal()


func _fixed(key: String, rect: Rect2) -> void:
	if not reference.has(key):
		reference[key] = rect
	_check(rect.is_equal_approx(reference[key]), "%s moved from %s to %s" % [key, reference[key], rect])


func _layout(kind: String, page: int, pages: int, focus: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	layouts += 1
	context = "%s %s %s %d/%d" % [get_window().size, GameData.prefs.lang, kind, page + 1, pages]
	_check(menus.current_modal == kind and menus._help_page == page, "wrong page")
	_check(menus._focused_name() == focus, "focus moved to " + menus._focused_name())
	var viewport := get_viewport().get_visible_rect()
	var card := menus.card.get_global_rect()
	_check(viewport.encloses(card) and card.get_center().distance_to(viewport.get_center()) < 1.5,
			"card clipped or off-centre: %s" % card)
	_fixed("card", card)
	_fixed("heading", menus._page_title.get_global_rect())
	_fixed("body", menus._page_body.get_global_rect())
	_check(not menus._page_title.text.is_empty() and menus._page_body.get_child_count() > 0, "empty page")
	var seen := {}
	var occupied: Array[Rect2] = []
	for child: Control in menus.card.find_children("*", "Control", true, false):
		if not child.is_visible_in_tree() or not (child is Label or child is Button):
			continue
		var rect := child.get_global_rect()
		_check(card.encloses(rect), "outside card: " + child.text)
		for other in occupied:
			_check(not rect.intersects(other), "overlap: " + child.text)
		occupied.append(rect)
		if child is Button:
			_fixed(String(child.name), rect)
			seen[String(child.name)] = true
			var minimum := child.get_minimum_size()
			_check(not child.disabled and child.size.x >= minimum.x and child.size.y >= minimum.y,
					"button clipped or disabled: " + child.text)
		else:
			_check_label(child)
			if child.text == "%d / %d" % [page + 1, pages]:
				_fixed("counter", rect)
				seen["counter"] = true
	for key: String in FOOTER + ["counter"]:
		_check(seen.has(key), "missing " + key)


func _check_label(label: Label) -> void:
	labels += 1
	# Force reshaping after same-frame caption changes before reading visible lines.
	var count := label.get_line_count()
	_check(label.get_visible_line_count() == count, "hidden lines: " + label.text)
	# Godot returns shaped glyph bounds in local coordinates, including
	# wrapping and fallback fonts. Allow one pixel for snapped centring.
	var box := Rect2(Vector2.ZERO, label.size).grow(1.0)
	for i in label.text.length():
		if label.text[i].strip_edges().is_empty():
			continue
		var glyph := label.get_character_bounds(i)
		if not glyph.has_area() or not box.encloses(glyph):
			_check(false, "clipped glyph %d (%s in %s): %s" % [i, glyph, box, label.text])
			break
