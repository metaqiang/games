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
	await _check_veil()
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
			await _check_controls()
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
			hud.begin_lesson(idx)
			hud.update_hud(idx, state, 0.0, false)
			_check(not hud.btn_hint.visible and hud.btn_hint.disabled, "Developer replay in normal HUD")
			_check_captions(hud)
			var teaches: bool = GameData.lesson_for(idx) >= 0
			_check(hud.lbl_banner.visible == teaches, "Wrong teaching flag")
			if teaches:
				var headline := hud.lbl_banner.get_theme_font_size("font_size")
				_check(headline >= 26 and headline <= 30, "Introductory cue size")
				_check(hud.lbl_banner.get_theme_color("font_color") == HudOverlay.MOONLIGHT
						and hud.lbl_banner.get_theme_constant("outline_size") > 0, "Missing moonlit label contrast")
				_check(hud.lbl_banner.text == GameData.level_cue(GameData.lesson_for(idx)), "Missing rule")
			for device: String in ["pad", "touch", "keyboard"]:
				InputGlyphs.using_gamepad = device == "pad"
				InputGlyphs.using_touch = device == "touch"
				hud.update_hud(idx, state, 0.0, false)
				_check(hud.lbl_subtitle.visible == (idx in [0, 2]), "Missing or unexpected control subtitle on " + device)
				if idx in [0, 2]:
					_check(hud.lbl_banner.text == GameData.level_cue(GameData.lesson_for(idx)), "Device replaced rule on " + device)
					_check(hud.lbl_subtitle.position.y >= hud.lbl_banner.get_rect().end.y, "Controls above rule")
				_check_captions(hud)
			if language == "zh" or idx % GameData.PER_ISLAND == 0 or teaches:
				_check_lesson_route(hud, idx)
		hud.begin_lesson(0)
		hud.update_hud(0, PuzzleEngine.initial(GameData.get_level(0)), 0.0, false)
		for msg: String in GameData.MESSAGES_EN:
			var original := hud._caption_rect
			hud.show_notice(GameData.translate_msg(msg))
			_check_label(hud.lbl_notice)
			_check(hud._caption_rect == original and not hud._notice_rect.intersects(original), "Notice disturbed caption")
			_check(Rect2(Vector2.ZERO, hud.size).encloses(hud._notice_rect), "Notice clipped")
			_check_captions(hud)
		hud.clear_notice()
		var last := GameData.levels.size() - 1
		hud.update_hud(last, PuzzleEngine.initial(GameData.get_level(last)), 0.0, true)
		_check_captions(hud)
	GameData.prefs.lang = language_before
	InputGlyphs.using_gamepad = controller
	InputGlyphs.using_touch = touch


# Exercise the same HUD updates as a real push, including in the courtyard
# and after the light changes. A first-step-only check misses the follow-ups.
func _check_lesson_route(hud: HudOverlay, idx: int) -> void:
	var level := GameData.get_level(idx)
	var state := PuzzleEngine.initial(level)
	hud.setup_pip_level(state, GameData.island_for(idx))
	var text := hud.lbl_banner.text
	var extra := hud.lbl_subtitle.text
	var first := hud._caption_rect
	for key in String(level.solution):
		state = PuzzleEngine.command_for(state, key).state
		hud.update_hud(idx, state, float(state.view), false)
		_check(hud.lbl_banner.text == text and hud.lbl_banner.visible == (not text.is_empty()), "Lesson changed during play")
		_check(hud.lbl_subtitle.text == extra and hud.lbl_subtitle.visible == (not extra.is_empty()), "Controls changed during play")
		_check(hud._caption_rect == first, "Caption moved at step %d" % state.steps)
		_check_captions(hud)


func _check_captions(hud: HudOverlay) -> void:
	for label: Label in [hud.lbl_banner, hud.lbl_subtitle]:
		if not label.visible:
			continue
		_check_label(label)
		var strip := hud._caption_rect
		_check(Rect2(Vector2.ZERO, hud.size).encloses(strip) and strip.encloses(label.get_rect()),
				"Outside caption strip: " + label.text)
		var minimum := 26 if label == hud.lbl_banner else 22
		var in_place: bool = strip.position.y >= hud.size.y * 0.65
		for arrow: Control in [hud.flank_left_btn, hud.flank_right_btn]:
			_check(not arrow.visible or not arrow.get_rect().intersects(strip), "Touch button covers the cue")
		if hud._is_demo:
			minimum = 26
			in_place = strip.position.y >= hud.size.y * 0.8
		_check(in_place and label.get_theme_font_size("font_size") >= minimum,
				"Small or misplaced caption: " + label.text)
		if hud.lbl_subtitle.visible:
			_check(not hud.lbl_banner.get_rect().intersects(hud.lbl_subtitle.get_rect()), "Overlapping captions")
			_check(label.get_line_count() == 1, "stacked captions wrapped: " + label.text)
		for other: Control in [hud.flank_left_btn, hud.flank_right_btn, hud.btn_levels, hud.btn_undo,
				hud.btn_menu, hud.btn_hint, hud.lbl_steps, hud.pip_frame]:
			_check(not other.visible or not other.get_rect().intersects(strip), "Caption overlaps %s: %s" % [other.name, label.text])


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


func _check_veil() -> void:
	context = "pause backdrop"
	GameData.prefs.reduced = false
	GameData.prefs.graphics_high = true
	_key(KEY_ESCAPE)
	_check(menus.is_open() and menus._focused_name() == "close", "focus unavailable during fade")
	_check(menus.bg_dim.material is ShaderMaterial and not menus.center_box.material, "veil must affect only the scene")
	_check(menus.bg_dim.modulate.a == 0.0, "backdrop started opaque")
	# Step the real tween independent of tester frame rate.
	menus._arrival.pause()
	menus._arrival.custom_step(0.12)
	var alpha := menus.bg_dim.modulate.a
	_check(alpha > 0.0 and alpha < 1.0 and menus.center_box.modulate.a > 0.0, "missing progressive dimming")
	menus.content_vb.find_child("graphics", true, false).grab_focus()
	_key(KEY_ENTER)
	_check(menus.current_modal == "graphics" and menus.bg_dim.modulate.a == alpha, "submenu restarted fade")
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	_check(not menus.visible and not menus.is_open() and not menus._arrival.is_valid(), "closed menu still animating")
	GameData.prefs.reduced = true
	GameData.prefs.graphics_high = false
	_key(KEY_ESCAPE)
	await get_tree().process_frame
	_check(menus.bg_dim.modulate.a == 1.0 and menus.center_box.modulate.a == 1.0, "reduced motion still fading")
	_check(menus.bg_dim.material is ShaderMaterial and not menus._veil.get_shader_parameter("high_quality"), "low quality pixel backdrop missing")
	_check(menus.bg_dim.get_global_rect().is_equal_approx(menus.get_global_rect()), "uncovered screen edge")
	GameData.prefs.graphics_high = true
	GameData.settings_changed.emit()
	_check(menus._veil.get_shader_parameter("high_quality") == true, "live quality change ignored")
	_key(KEY_ESCAPE)


func _check_pause_badge(button: Button, cap: Label) -> void:
	var expected := InputGlyphs.pause_shortcut(button.name)
	_check((cap != null and cap.is_visible_in_tree()) == (not expected.is_empty()),
			"wrong shortcut visibility: " + button.text)
	if not cap or not cap.is_visible_in_tree():
		return
	_check(cap.text == expected and button.get_global_rect().encloses(cap.get_global_rect()),
			"wrong or clipped shortcut: " + button.text)
	# Measure shaped symbols, including wide pad marks and multi-letter keys.
	var inside := Rect2(Vector2(8, 2), cap.size - Vector2(16, 4))
	for i in cap.text.length():
		var glyph := cap.get_character_bounds(i)
		_check(glyph.has_area() and inside.encloses(glyph), "tight keycap: " + cap.text)


func _check_pause_layout() -> void:
	for style: String in ["ps", "nintendo", "xbox", "keyboard"]:
		context = "%s %s %s pause %s" % [get_window().size, GameData.prefs.lang, menus.context, style]
		InputGlyphs.using_gamepad = style != "keyboard"
		InputGlyphs.pad_style = "xbox" if style == "keyboard" else style
		InputGlyphs.device_changed.emit(InputGlyphs.using_gamepad, InputGlyphs.pad_style)
		await get_tree().process_frame
		await get_tree().process_frame
		var card := menus.card.get_global_rect()
		_check(get_viewport().get_visible_rect().encloses(card), "pause menu clipped")
		var title := menus.card.find_child("PauseTitle", true, false) as VBoxContainer
		var shortcuts := menus.card.find_child("Shortcuts", true, false) as HBoxContainer
		var credit := menus.card.find_child("StudioCredit", true, false) as HBoxContainer
		if not title or not shortcuts or not credit or title.get_child_count() == 0:
			_check(false, "missing pause title, shortcuts or credit")
			continue
		# Measure from the last image, including the subtitle on the Chinese logo.
		var mark := title.get_child(-1) as TextureRect
		var first := menus._focus_buttons[0].get_global_rect()
		var chinese: bool = GameData.prefs.lang in ["zh", "zh_TW"]
		_check(mark and mark.is_visible_in_tree() and mark.get_global_rect().has_area()
				and card.encloses(mark.get_global_rect())
				and first.position.y - mark.get_global_rect().end.y >= (32 if chinese else 46),
				"pause title clipped or too close to first action")
		for part: Control in [title, shortcuts, credit]:
			_check(card.encloses(part.get_global_rect()), "outside pause area: " + part.name)
		var footer := shortcuts.get_global_rect()
		_check(not footer.intersects(credit.get_global_rect()), "footer overlaps studio credit")
		var previous_end := footer.position.x - 34.0
		for item in menus._secondary:
			var rect := item.get_global_rect()
			_check(footer.encloses(rect) and rect.position.x - previous_end >= 34, "footer shortcuts clipped or crowded")
			previous_end = rect.end.x
			var key := item.get_node_or_null("Shortcut") as Label
			_check_pause_badge(item, key)
			var text_start := item.get_theme_stylebox("normal").get_margin(SIDE_LEFT)
			_check(key and text_start - key.get_rect().end.x >= 14, "footer key too close to " + item.text)
		var stack: Control = menus._focus_buttons[0].get_parent().get_parent()
		_check(card.get_center().distance_to(stack.get_global_rect().get_center()) <= 1.5, "pause column off-centre")
		for item in menus._focus_buttons:
			var button := item as Button
			_check(card.encloses(button.get_global_rect()), "button outside pause area")
			_check(not credit.get_global_rect().intersects(button.get_global_rect()), "button overlaps studio credit")
			_check(not footer.intersects(button.get_global_rect()), "button overlaps footer shortcuts")
			_check(button.size.x >= button.get_minimum_size().x + 64, "selected text too wide: " + button.text)
			var cap := button.get_node_or_null("Shortcut") as Label
			_check_pause_badge(button, cap)
			if not cap or not cap.visible:
				continue
			var font := button.get_theme_font("font")
			var width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x
			_check(cap.position.x >= (button.size.x + width) * 0.5 + 32, "Key overlaps " + button.text)
			_check(is_equal_approx(cap.get_rect().end.x, button.size.x - 14)
					and cap.size.x >= cap.get_minimum_size().x, "Clipped key " + cap.text)


func _check_controls() -> void:
	for scene: String in ["quay", "map", "level"]:
		menus.context = scene
		menus.can_resume = scene == "map"
		menus.open_modal("pause", 0)
		await _check_pause_layout()
		var actions := menus._focus_buttons.map(func(item: Control) -> String: return item.name)
		var shortcuts := menus._secondary.map(func(item: Control) -> String: return item.name)
		_check(shortcuts.has("reset") == (scene == "level") and actions.has("levels") == (scene == "level"), "wrong stage actions")
		_check(actions.has("resume_level") == (scene == "map"), "wrong map actions")
		_check(actions.has("clue") == (scene == "level"), "Clue outside a puzzle")
		if scene == "level":
			# Check a long clue and an opening observation in the live menu.
			for idx: int in [0, 3, 20, 21, 23, 30, 38, 50, 80]:
				menus.rescue_steps = 0 if idx == 0 else GameData.Store.MAX_MOVES
				menus.open_modal("clue", idx)
				await get_tree().process_frame
				await get_tree().process_frame
				var body := menus.card.find_child("ClueText", true, false) as Label
				_check(body != null and body.text == GameData.level_nudge(idx), "Wrong nudge for this puzzle")
				var reminder := menus.card.find_child("RuleReminder", true, false) as Label
				_check((reminder == null) == GameData.missed_lesson(idx).is_empty(), "Wrong reminder")
				if reminder:
					_check_label(reminder)
					_check(reminder.get_global_rect().end.y + 8 <= body.global_position.y, "Rule crowds clue")
				if body:
					_check_label(body)
					_check(menus.card.get_global_rect().encloses(body.get_global_rect()), "Clue clipped")
				_check(get_viewport().get_visible_rect().encloses(menus.card.get_global_rect()), "Clue panel clipped")
				_check(menus._focused_name() == "back", "Opening a clue should never select rewind")
				_check((menus.card.find_child("rescue", true, false) != null) == (idx != 0), "Conditional rewind missing")
				if idx == 3:
					var deeper := menus.card.find_child("deeper", true, false) as Button
					_check(deeper != null, "L4 second clue missing")
					if deeper:
						deeper.pressed.emit()
						await get_tree().process_frame
						await get_tree().process_frame
						body = menus.card.find_child("ClueText", true, false) as Label
						_check(body.text == GameData.level_hint(3) and body.text != GameData.level_nudge(3), "L4 repeated first clue")
						_check_label(body)
						_check(get_viewport().get_visible_rect().encloses(menus.card.get_global_rect()), "L4 detailed clue clipped")
						_check(menus._focused_name() == "back", "L4 clue selected rewind")
				menus.go_back()
				_check(menus._focused_name() == "clue", "Clue lost focus")
			menus.rescue_steps = 0
		_check(not actions.has("developer"), "wrong developer row")
		_check(actions.size() <= 11 and shortcuts.has("achievements"), "pause list or shortcut mismatch")
		for category: String in ["graphics", "sound", "keyboard", "gamepad", "language", "quit"]:
			_check(category in actions, "missing pause category " + category)
		_check(actions.has("new_game"), "wrong save visibility")
		var used := GameData.slot_summaries().any(func(slot: Dictionary) -> bool: return slot.used)
		_check(actions.has("load_game") == used, "wrong load visibility")
		_check(not actions.has("developer"), "wrong developer visibility")
		for id: String in ["title", "help", "settings", "controls", "vibration", "developer_mode", "saves", "world"]:
			_check(id not in actions, "unexpected pause entry " + id)
		_check(menus.card.find_children("*", "TextureRect", true, false).size() > 0, "missing game logo")
	for page: String in ["keyboard", "gamepad"]:
		for style: String in ["ps", "nintendo", "xbox"]:
			context = "%s %s / %s" % [GameData.prefs.lang, page, style]
			InputGlyphs.using_gamepad = page == "keyboard"
			InputGlyphs.pad_style = style
			menus.open_modal(page, 0)
			await get_tree().process_frame
			await get_tree().process_frame
			layouts += 1
			_check(menus.current_modal == page and menus._focused_name() == "back", "bindings not focused")
			_check(menus._focus_buttons.size() == 1, "unexpected controls pagination")
			var bounds := menus.card.get_global_rect()
			_check(get_viewport().get_visible_rect().encloses(bounds), "clipped controls page")
			var bindings := menus.card.find_child("Bindings", true, false)
			if not bindings:
				_check(false, "missing key list")
				return
			var displayed := {}
			var occupied: Array[Rect2] = []
			for child: Label in menus.card.find_children("*", "Label", true, false):
				_check_label(child)
				var rect := child.get_global_rect()
				_check(bounds.encloses(rect), "label outside page: " + child.text)
				for other in occupied:
					_check(not rect.intersects(other), "label overlap: " + child.text)
				occupied.append(rect)
			for row: HBoxContainer in bindings.get_children():
				displayed[String(row.name)] = row.get_child(1).text
			var keyboard := page == "keyboard"
			_check(displayed.move.contains("WASD") == keyboard and displayed.confirm.contains("Enter") == keyboard, "device mismatch")
			_check(displayed.world.contains("Backspace") == keyboard, "world binding mismatch")
			var can_peek: bool = not keyboard and not GameData.prefs.reduced
			_check(displayed.has("peek") == can_peek, "free look does not match motion setting")
			if can_peek:
				_check(displayed.peek == InputGlyphs.glyph_for("peek", true), "wrong free look binding")
			_check(not displayed.has("hint"), "wrong replay visibility")
			for key: String in ["turn", "undo", "reset", "levels", "menu", "view_turn", "view_reset", "zoom"]:
				_check(displayed.get(key) == InputGlyphs.glyph_for(key, not keyboard), "bad binding: " + key)
			menus.go_back()
			_check(menus.current_modal == "pause" and menus._focused_name() == page, "lost binding focus when returning")
	menus.close_modal()


func _turn_pages(kind: String, pages: int) -> void:
	InputGlyphs.using_gamepad = false
	menus.open_modal("pause", 0)
	menus.open_modal(kind, 0)
	if not GameData.prefs.reduced:
		for frame in 16:
			await get_tree().process_frame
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
	# A stray mouse click cannot change page, focus or controller prompts.
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = reference["next_page"].get_center()
	_press(mouse)
	_check(InputGlyphs.using_gamepad, "Mouse changed controller prompts")
	await _layout(kind, pages - 1, pages, "previous")
	for page in 2:
		_key(KEY_PAGEDOWN)
		await _layout(kind, page, pages, "next_page")
	_key(KEY_Q)
	await _layout(kind, 0, pages, "previous")
	menus.cycle_focus(-1)
	_check(menus._focused_name() == "back", "cannot focus Back")
	_key(KEY_ENTER)
	_check(menus.current_modal == "pause" and menus._focused_name() == "close", "lost parent focus")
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
