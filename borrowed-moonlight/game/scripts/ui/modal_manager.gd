class_name ModalManager
extends Control

## The same pause menu overlays the quay, the islands, and a live puzzle.
signal action_triggered(action_id: String)
signal slot_requested(slot: int, fresh: bool)

var current_modal: String = ""
var _help_page: int = 0
var context := "level"
var can_resume := false
var _award_origin := "close"
var _secondary: Array[Control] = []
var _parents: Array[String] = []
var _level_idx: int = 0
var _chosen_slot: int = -1

var bg_dim: ColorRect
var center_box: CenterContainer
var card: PanelContainer
var content_vb: VBoxContainer
var _focus_buttons: Array[Control] = []
var _language_column := 1
var _switching_profile := false
const REHEARSAL_KEYS := [KEY_M, KEY_O, KEY_O, KEY_N]
const REHEARSAL_PAD := [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER,
		JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_SHOULDER]
var _code_step := 0
var _code_device := -1
var _code_deadline := 0


const GOLD := Color("#ffdf9a")
const PALE := Color("#c4d9ed")
const PAGE_SIZE := Vector2(752, 624)
const SLOT_SIZE := Vector2(680, 438)
const AWARDS_PER_PAGE := 6
var _page_title: Label
var _page_body: VBoxContainer
var _page_number: Label
var _arrival: Tween
var _veil := ShaderMaterial.new()


# Keep the dimmer full-bleed. Page changes must never flash the scene or
# move focus while the player is already navigating with the D-pad.
func _ease_in() -> void:
	_finish_arrival()
	if GameData.prefs.reduced:
		return
	bg_dim.modulate.a = 0.0
	center_box.modulate.a = 0.0
	_arrival = create_tween().set_parallel()
	_arrival.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_arrival.tween_property(bg_dim, "modulate:a", 1.0, 0.28)
	_arrival.tween_property(center_box, "modulate:a", 1.0, 0.18).set_delay(0.04)


func _finish_arrival() -> void:
	if _arrival and _arrival.is_valid():
		_arrival.kill()
	bg_dim.modulate.a = 1.0
	center_box.modulate.a = 1.0


func _refresh_veil() -> void:
	# Keep the original scene visible even if a platform cannot read the
	# backbuffer. The child gradient is independent of the sampled layer.
	_veil.set_shader_parameter("high_quality", GameData.prefs.graphics_high)
	bg_dim.material = _veil
	if GameData.prefs.reduced:
		_finish_arrival()


func _ready() -> void:
	theme = UITheme.build_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false

	bg_dim = ColorRect.new()
	bg_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_veil.shader = preload("res://shaders/pause_veil.gdshader")
	bg_dim.color = Color("#04122b")
	add_child(bg_dim)
	# A symmetrical pool of ink keeps the lettering legible over the board,
	# with a lighter view of the city on both sides.
	var night := GradientTexture1D.new()
	night.gradient = Gradient.new()
	night.gradient.offsets = PackedFloat32Array([0.0, 0.19, 0.35, 0.5, 0.65, 0.81, 1.0])
	night.gradient.colors = PackedColorArray([
		Color("#04122b80"), Color("#05143188"), Color("#030e25c4"), Color("#030d23df"),
		Color("#030e25c4"), Color("#05143188"), Color("#04122b80")])
	var shade := TextureRect.new()
	shade.name = "Nightfall"
	shade.texture = night
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_dim.add_child(shade)
	resized.connect(_fit_pause)

	center_box = CenterContainer.new()
	center_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center_box)

	card = PanelContainer.new()
	card.custom_minimum_size = Vector2(480, 0)
	card.add_theme_stylebox_override("panel", UITheme.make_panel_style("modal", 24.0, 24.0))
	center_box.add_child(card)

	content_vb = VBoxContainer.new()
	content_vb.add_theme_constant_override("separation", 12)
	card.add_child(content_vb)

	GameData.settings_changed.connect(_refresh_veil)
	GameData.language_changed.connect(func(_lang: String) -> void:
		if is_open() and current_modal != "language":
			_rebuild(_focused_name())
	)
	InputGlyphs.device_changed.connect(func(_gp: bool, _style: String) -> void:
		if current_modal == "gamepad":
			_rebuild("back")
		elif current_modal == "pause":
			_refresh_pause_shortcuts()
	)


func is_open() -> bool:
	return not current_modal.is_empty()


func secret_input(event: InputEvent) -> bool:
	if current_modal != "pause" or not event.is_pressed() or event.is_echo():
		return false
	var device := -1
	var token: int
	if event is InputEventKey:
		if event.alt_pressed or event.ctrl_pressed or event.meta_pressed:
			_code_step = 0
			return false
		token = event.keycode if event.keycode != KEY_NONE else event.physical_keycode
	elif event is InputEventJoypadButton:
		device = event.device
		token = event.button_index
	else:
		if event is InputEventMouseButton:
			_code_step = 0
		return false
	var code := REHEARSAL_KEYS if device == -1 else REHEARSAL_PAD
	var now := Time.get_ticks_msec()
	if device != _code_device or now > _code_deadline or token != code[_code_step]:
		_code_step = 0
	if token != code[_code_step]:
		return false
	_code_step += 1
	_code_device = device
	_code_deadline = now + 2000
	if _code_step == code.size():
		_code_step = 0
		_toggle_developer()
	return true


func close_modal() -> void:
	_code_step = 0
	_finish_arrival()
	current_modal = ""
	_parents.clear()
	visible = false
	_focus_buttons.clear()
	_secondary.clear()


func go_back() -> void:
	_code_step = 0
	if _parents.is_empty():
		close_modal()
		return
	var from := current_modal
	if current_modal in ["overwrite", "slot_error"]:
		from = "slot_%d" % _chosen_slot
	current_modal = _parents.pop_back()
	if current_modal == "pause" and from == "achievements":
		from = _award_origin
	_rebuild(from)


func open_modal(modal_id: String, level_idx: int) -> void:
	_code_step = 0
	if modal_id == "clue" and (context != "level" or current_modal != "pause"):
		return
	if modal_id not in ["pause", "graphics", "sound", "keyboard", "gamepad", "language",
			"achievements", "new_game", "load_game", "clue", "future", "demo_end"]:
		return
	if modal_id in ["future", "demo_end"] and (context != "map" or not GameData.bonus_available()):
		return
	if GameData.developer_mode and modal_id in ["new_game", "load_game"]:
		if current_modal != "pause":
			return
		_toggle_developer()
		if current_modal != "pause" or GameData.developer_mode:
			return
	if current_modal == "pause" and modal_id == "achievements":
		_award_origin = _focused_name()
	if current_modal == "pause" and modal_id != "pause":
		_parents.append(current_modal)
	elif modal_id != current_modal:
		_parents.clear()
	var opening := not is_open()
	current_modal = modal_id
	_help_page = 0
	_level_idx = level_idx
	visible = true
	_refresh_veil()
	# Switching profiles may reopen this overlay over a different scene.
	# Redraw it once, after the switch, without replaying the fade.
	if _switching_profile and modal_id == "pause":
		return
	_rebuild()
	if opening:
		_ease_in()


func _focused_name() -> String:
	var owner_control := get_viewport().gui_get_focus_owner()
	return String(owner_control.name) if owner_control in _focus_buttons else ""


func navigate_vertical(direction: int) -> void:
	if current_modal != "language" or _focus_buttons.is_empty():
		cycle_focus(direction)
		return
	var idx := _focus_buttons.find(get_viewport().gui_get_focus_owner())
	var back := _focus_buttons.size() - 1
	# Back spans three columns. Return to the column that brought us here.
	var next := idx + 3 * direction
	if idx == back:
		next = _language_column + (back - 3 if direction < 0 else 0)
	elif idx < 0:
		next = 0
	else:
		_language_column = idx % 3
		if next < 0 or next >= back:
			next = back
	_focus_buttons[next].grab_focus()


func cycle_focus(delta: int) -> void:
	if _focus_buttons.is_empty():
		return
	var idx := _focus_buttons.find(get_viewport().gui_get_focus_owner())
	_focus_buttons[posmod(idx + delta, _focus_buttons.size()) if idx >= 0 else 0].grab_focus()


func navigate_horizontal(direction: int) -> void:
	# Left/right only edits the inline language selector on the pause page.
	# A stray stick tilt elsewhere should never move the cursor onto Quit.
	if current_modal == "pause":
		if _focused_name() == "language":
			var codes: Array = GameData.Store.LANGUAGE_NAMES.keys()
			GameData.set_language(codes[posmod(codes.find(GameData.prefs.lang) + direction, codes.size())])
		return
	var slider := get_viewport().gui_get_focus_owner() as HSlider
	if slider != null and slider in _focus_buttons:
		slider.value += direction * slider.step
	else:
		cycle_focus(direction)


func confirm_focused() -> void:
	var current := get_viewport().gui_get_focus_owner()
	if current in _focus_buttons and current is Button:
		current.pressed.emit()
	elif current == null and not _focus_buttons.is_empty():
		_focus_buttons[0].grab_focus()


func _rebuild(restore: String = "") -> void:
	for child in content_vb.get_children():
		content_vb.remove_child(child)
		child.queue_free()
	_focus_buttons.clear()
	_secondary.clear()
	card.add_theme_stylebox_override("panel", StyleBoxEmpty.new() if current_modal == "pause" else UITheme.make_panel_style("modal", 24, 24))
	match current_modal:
		"pause": _build_pause()
		"future":
			_build_future()
			if restore.is_empty():
				for i in GameData.bonus_levels.size():
					if not GameData.bonus_cleared(i):
						restore = "bonus_%d" % i
						break
		"demo_end": _build_demo_end()
		"clue": _build_clue()
		"new_game", "load_game":
			var preferred: String = _build_slots(current_modal == "new_game")
			if restore.is_empty():
				restore = preferred
		"overwrite": _build_overwrite()
		"slot_error": _build_slot_error()
		"graphics": _build_graphics()
		"sound": _build_sound()
		"language":
			_build_languages()
			restore = "lang_" + String(GameData.prefs.lang)
		"keyboard", "gamepad": _build_bindings(current_modal == "gamepad")
		"achievements": _build_pager()
	# A rapid back/reopen can return to the same minimum size within
	# one frame, before the parent has seen the intervening full-screen page.
	center_box.queue_sort()
	if _focus_buttons.is_empty():
		return
	var target := _focus_buttons[1 if current_modal == "achievements" and _page_count() > 1 else 0]
	for i in _focus_buttons.size():
		var item := _focus_buttons[i]
		item.focus_previous = item.get_path_to(_focus_buttons[i - 1])
		item.focus_next = item.get_path_to(_focus_buttons[(i + 1) % _focus_buttons.size()])
		if String(item.name) == restore:
			target = item
	target.grab_focus()


func _label(value: String, px: int, ink: Color = Color("#f1f7ff"), wrap: bool = false, parent: Control = null) -> Label:
	var label := Label.new()
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", ink)
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_constant_override("line_spacing", 4)
	(parent if parent != null else content_vb).add_child(label)
	return label


func _title(value: String, width: int) -> void:
	card.custom_minimum_size = Vector2(width, 0)
	_label(value, 30)


func _row(parent: Container = null) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	(parent if parent != null else content_vb).add_child(row)
	return row


func _button(text: String, id: String, primary: bool = false, row: Container = null, handler: Callable = Callable()) -> Button:
	var button := Button.new()
	button.name = id
	button.text = text
	button.custom_minimum_size.y = 48
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 24 if primary else 18)
	if primary:
		UITheme.style_primary_button(button)
	button.pressed.connect(func() -> void:
		AudioManager.play_sfx("menu")
		if handler.is_valid():
			handler.call()
		elif id == "back":
			go_back()
		else:
			action_triggered.emit(id)
	)
	if row != null:
		row.add_child(button)
	else:
		content_vb.add_child(button)
	_focus_buttons.append(button)
	return button


func _fit_pause() -> void:
	if current_modal == "pause":
		card.custom_minimum_size = size.floor()


func _build_pause() -> void:
	_fit_pause()
	var sheet := Control.new()
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_vb.add_child(sheet)
	var column := CenterContainer.new()
	sheet.add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.x = 432
	stack.add_theme_constant_override("separation", 18)
	column.add_child(stack)
	var crest := VBoxContainer.new()
	crest.name = "PauseTitle"
	crest.add_theme_constant_override("separation", 10)
	var chinese: bool = GameData.prefs.lang in ["zh", "zh_TW"]
	# The two-line English wordmark ends flush against its last pixel.
	# Keep the title gap independent of the gaps between action groups.
	var title_margin := MarginContainer.new()
	title_margin.add_theme_constant_override("margin_bottom", 14 if chinese else 28)
	stack.add_child(title_margin)
	title_margin.add_child(crest)
	var logo := _mark(crest, TitleScreen.LOGO_ZH if chinese else TitleScreen.LOGO_EN, 1.0 / 3.0)
	logo.accessibility_name = "借月" if chinese else "Borrowed Moonlight"
	if chinese:
		logo.draw.connect(func() -> void:
			logo.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * (2.0 / 3.0))
			TitleScreen.draw_crescent(logo, Vector2(294, 125), 1.0)
		)
		_mark(crest, TitleScreen.CAPTION, 0.25).modulate = PALE
	var edition := (GameData.demo_label() + "   " if GameData.is_public_demo() else "") + "v" + str(ProjectSettings.get_setting("application/config/version"))
	var credit := HBoxContainer.new()
	credit.name = "StudioCredit"
	sheet.add_child(credit)
	credit.add_theme_constant_override("separation", 10)
	var fish := TextureRect.new()
	fish.name = "StudioFish"
	fish.self_modulate = Color("#ffd584") if GameData.developer_mode else Color.WHITE
	fish.texture = ImageTexture.create_from_image(preload("res://scripts/ui/finbone.gd").fish())
	fish.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	fish.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fish.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	credit.add_child(fish)
	_label("Finbone   ·   " + edition, 16, Color("#9db4ce"), false, credit)
	credit.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 24)
	# Keep the primary list short. Commands with dedicated keys stay visible
	# in the lower left, outside the vertical cursor path.
	var shortcuts := HBoxContainer.new()
	shortcuts.name = "Shortcuts"
	sheet.add_child(shortcuts)
	shortcuts.add_theme_constant_override("separation", 34)
	shortcuts.grow_horizontal = Control.GROW_DIRECTION_END
	shortcuts.grow_vertical = Control.GROW_DIRECTION_BEGIN
	shortcuts.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 32)
	if context == "level":
		_footer_item(shortcuts, GameData.loc("重玩", "Restart"), "reset")
	_footer_item(shortcuts, GameData.loc("成就", "Achievements"), "achievements")
	var actions := _action_group(stack)
	var resume := GameData.loc("继续探索", "Keep exploring") if context == "map" else GameData.loc("继续", "Resume")
	_pause_item(actions, resume, "close")
	if context == "level":
		_pause_item(actions, GameData.loc("选关", "Levels"), "levels")
		_pause_item(actions, GameData.loc("本关线索", "Puzzle clue"), "clue")
	elif context == "map" and can_resume:
		_pause_item(actions, GameData.loc("返回关卡", "Resume puzzle"), "resume_level")
	if context == "map" and GameData.bonus_available():
		_pause_item(actions, GameData.demo_copy("future"), "future")
	if context != "level" and not GameData.store_url().is_empty():
		_pause_item(actions, GameData.store_label(), "store")
	actions = _action_group(stack)
	_pause_item(actions, GameData.language_name(), "language")
	_pause_item(actions, GameData.loc("图形", "Graphics"), "graphics")
	_pause_item(actions, GameData.loc("声音", "Sound"), "sound")
	_pause_item(actions, GameData.loc("键盘操作", "Keyboard controls"), "keyboard")
	_pause_item(actions, GameData.loc("手柄操作", "Gamepad controls"), "gamepad")
	actions = _action_group(stack)
	if GameData.slot_summaries().any(func(slot: Dictionary) -> bool: return slot.used):
		_pause_item(actions, GameData.loc("加载游戏", "Load game"), "load_game")
	_pause_item(actions, GameData.loc("新游戏", "New game"), "new_game")
	_pause_item(actions, GameData.loc("退出游戏", "Quit game"), "quit")
	_refresh_pause_shortcuts()


func _build_future() -> void:
	_title(GameData.demo_copy("future") + "    %d / 3" % GameData.bonus_count(), 710)
	_label(GameData.demo_copy("choose"), 19, UITheme.MINT, true)
	_rule(content_vb, 320)
	for i in GameData.bonus_levels.size():
		var idx := GameData.BONUS_BASE + i
		var title := "%s    %s    ·    %s" % [GameData.puzzle_label(idx), GameData.level_name(idx),
				GameData.preview_title(GameData.island_for(idx))]
		var row := _button(title, "bonus_%d" % i)
		row.custom_minimum_size.y = 64
		row.add_theme_font_size_override("font_size", 22)
		if GameData.bonus_cleared(i):
			row.text = title + "    ·    " + GameData.loc("通过", "CLEAR")
			row.add_theme_color_override("font_color", GOLD)
	_rule(content_vb, 320)
	_button(GameData.loc("返回", "Back"), "back")


func _build_demo_end() -> void:
	card.custom_minimum_size = Vector2(696, 0)
	_label(GameData.demo_complete_text(), 19, GOLD)
	_label(GameData.demo_copy("ending"), 32)
	_rule(content_vb, 320)
	_label(GameData.demo_copy("more"), 22, UITheme.MINT, true)
	if not GameData.save_failed and not GameData.steam.offline_notice:
		_label(GameData.demo_copy("carry"), 18, PALE, true)
	var linked := not GameData.store_url().is_empty()
	if linked:
		_button(GameData.store_label(), "store", true)
	_button(GameData.demo_copy("preview"), "preview_full", not linked)
	_button(GameData.demo_copy("future") + "    %d / 3" % GameData.bonus_count(), "future")
	_button(GameData.demo_copy("continue"), "back")


func show_store_url(url: String) -> void:
	for button in _focus_buttons:
		if button.name == &"store":
			button.text = url
			button.add_theme_font_size_override("font_size", 17)


# One observation from the starting position, never the walkthrough or a
# replay. The paused board, including a pending animation, stays untouched.
func _build_clue() -> void:
	card.custom_minimum_size = Vector2(696, 336)
	var heading := "%s   %s" % [GameData.puzzle_label(_level_idx), GameData.level_name(_level_idx)]
	_label(heading, 26, GOLD, true)
	_rule(content_vb, 300)
	var reminder := GameData.missed_lesson(_level_idx)
	if not reminder.is_empty():
		_label(reminder, 23, Color("#9be9dd"), true).name = "RuleReminder"
	var clue := _label(GameData.level_nudge(_level_idx), 26, Color("#f1f7ff"), true)
	clue.name = "ClueText"
	clue.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_label(GameData.loc("以开局时的方向为准", "Directions refer to the starting view."), 18, PALE)
	_button(GameData.loc("返回", "Back"), "back")


func _action_group(stack: VBoxContainer) -> VBoxContainer:
	var group := VBoxContainer.new()
	group.add_theme_constant_override("separation", 2)
	stack.add_child(group)
	return group


func _mark(parent: Container, texture: Texture2D, ratio: float) -> TextureRect:
	var mark := TextureRect.new()
	mark.texture = texture
	mark.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.custom_minimum_size = texture.get_size() * ratio
	mark.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(mark)
	return mark


# Short divider below the keyboard and controller reference headings.
func _rule(parent: Container, width: int) -> void:
	var line := Control.new()
	line.custom_minimum_size = Vector2(width, 13)
	line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)
	line.draw.connect(func() -> void:
		var mid := floorf(line.size.x * 0.5)
		for start: float in [0.0, mid + 10.0]:
			line.draw_rect(Rect2(start, 6, mid - 10, 1), Color("#84c2ea70"))
		line.draw_rect(Rect2(mid - 2, 5, 4, 4), GOLD)
	)


func _pause_item(parent: Container, caption: String, id: String, handler: Callable = Callable()) -> Button:
	var button := _button(caption, id, false, parent, handler)
	button.custom_minimum_size.y = 36 if context != "level" and not GameData.store_url().is_empty() else 40
	button.add_theme_font_size_override("font_size", 24)
	button.add_theme_color_override("font_color", PALE)
	button.add_theme_color_override("font_focus_color", Color("#fff3d6"))
	var blank := StyleBoxEmpty.new()
	for state: String in ["normal", "hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(state, blank)
	button.draw.connect(func() -> void:
		if not button.has_focus() and id != "language":
			return
		var mid := roundf(button.size.y * 0.5)
		# A glint either side of the selected text, leaving the shortcut column clear.
		var font := button.get_theme_font("font")
		var width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_CENTER, -1, button.get_theme_font_size("font_size")).x
		for side: int in [-1, 1]:
			var x := roundf(0.5 * button.size.x + side * (0.5 * width + 24))
			if id == "language":
				var ink := GOLD if button.has_focus() else Color("#83a4c6")
				for step in 4:
					button.draw_rect(Rect2(x - side * step * 2, mid - 2 * step - 1, 3, 3), ink)
					button.draw_rect(Rect2(x - side * step * 2, mid + 2 * step - 1, 3, 3), ink)
				continue
			button.draw_rect(Rect2(x - 1, mid - 8, 2, 16), GOLD)
			button.draw_rect(Rect2(x - 7, mid - 1, 14, 2), GOLD)
			button.draw_rect(Rect2(x - 3, mid - 3, 6, 6), GOLD)
	)
	return button


func _footer_item(parent: HBoxContainer, caption: String, id: String) -> void:
	var button := _button(caption, id, false, parent)
	_focus_buttons.erase(button)
	_secondary.append(button)
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 32
	button.add_theme_color_override("font_color", Color("#cfdef0"))
	button.add_theme_color_override("font_outline_color", Color("#05142b"))
	button.add_theme_constant_override("outline_size", 4)
	var style := StyleBoxEmpty.new()
	style.content_margin_left = 48
	for state: String in ["normal", "hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(state, style)


# Keep the button text centred and focus intact when the input device changes.
func _refresh_pause_shortcuts() -> void:
	for button in _focus_buttons + _secondary:
		var shortcut := InputGlyphs.pause_shortcut(button.name)
		var cap := button.get_node_or_null("Shortcut") as Label
		if shortcut.is_empty():
			if cap:
				cap.hide()
			continue
		if not cap:
			cap = Label.new()
			cap.name = "Shortcut"
			cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			cap.add_theme_stylebox_override("normal", UITheme.make_9slice(UITheme.TEX_BTN_NORM, 5, 8, 2))
			cap.add_theme_color_override("font_color", Color("#d7e5f5"))
			button.add_child(cap)
		cap.text = shortcut
		cap.add_theme_font_size_override("font_size", 16 if shortcut.length() > 2 else 18)
		cap.show()
		if button in _secondary:
			cap.set_anchors_preset(Control.PRESET_CENTER_LEFT)
			cap.offset_left = 0
			cap.offset_right = 30
			cap.offset_top = -13
			cap.offset_bottom = 13
		else:
			_align_badge(cap)


func _align_badge(cap: Label) -> void:
	cap.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	var width := maxf(30, ceilf(cap.get_minimum_size().x))
	cap.offset_left = -14 - width
	cap.offset_right = -14
	cap.offset_top = -13
	cap.offset_bottom = 13


func _build_slots(fresh: bool) -> String:
	card.custom_minimum_size = SLOT_SIZE
	var slots: Array[Dictionary] = GameData.slot_summaries()
	var preferred: String = "back"
	for i in slots.size():
		if (fresh and not slots[i].used) or (not fresh and slots[i].used and not slots[i].active):
			preferred = "slot_%d" % i
			break
	if not fresh and preferred == "back":
		for i in slots.size():
			if slots[i].used:
				preferred = "slot_%d" % i
				break
	_label(GameData.loc("新游戏", "New game") if fresh else GameData.loc("加载游戏", "Load game"), 30)
	var hint := GameData.loc("选择要继续的存档", "Choose a save to continue")
	if fresh:
		hint = GameData.loc("选择空位，保留已有进度", "Use an empty slot to keep your existing saves")
		if preferred == "back":
			hint = GameData.loc("存档已满，选择要覆盖的存档", "All slots are full. Choose a save to replace.")
	_label(hint, 18, UITheme.MINT)
	for i in slots.size():
		_slot_button(i, slots[i], fresh)
	_button(GameData.loc("返回", "Back"), "back")
	return preferred


func _slot_button(index: int, info: Dictionary, fresh: bool) -> void:
	var used: bool = info.used
	var title: String = GameData.loc("存档 %d", "Save %d") % (index + 1)
	var marker: String = GameData.loc("当前", "Active") if used and info.active else ""
	var stage: String = GameData.loc("空位", "Empty")
	var lamps: String = ""
	if used:
		stage = "%02d  %s" % [GameData.level_number(info.level), GameData.level_name(info.level)]
		lamps = "%d / %d" % [info.lanterns, GameData.edition_level_count()]
	var button: Button = _button("", "slot_%d" % index, false, null, _choose_slot.bind(index))
	button.custom_minimum_size.y = 68
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.accessibility_name = "  ".join([title, marker, stage, GameData.loc("海灯 ", "Lanterns ") + lamps if used else ""])
	if not fresh and not used:
		button.disabled = true
		button.focus_mode = Control.FOCUS_NONE
		button.modulate.a = 0.48
		_focus_buttons.erase(button)
	var row := HBoxContainer.new()
	button.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 22
	row.offset_right = -22
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 16)
	var slot := VBoxContainer.new()
	slot.alignment = BoxContainer.ALIGNMENT_CENTER
	slot.custom_minimum_size.x = 112
	row.add_child(slot)
	_label(title, 20, PALE, false, slot)
	if not marker.is_empty():
		_label(marker, 16, UITheme.MINT, false, slot)
	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(1, 32)
	divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	divider.color = Color("#7facc376")
	row.add_child(divider)
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 6)
	details.alignment = BoxContainer.ALIGNMENT_CENTER
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(details)
	if used:
		var place := GameData.island_name(GameData.island_for(info.level))
		_label(place, 16, PALE, false, details).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var stage_label := _label(stage, 22, Color("#fff4d6") if used else Color("#9db6d1"), false, details)
	stage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	if used:
		var icon := Control.new()
		icon.custom_minimum_size.x = 24
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
		icon.draw.connect(func() -> void: IslandMapCanvas.draw_badge(icon, icon.size * 0.5, 2, false))
		_label(lamps, 22, GOLD, false, row).custom_minimum_size.x = 92
	# Gaps next to the lantern count stay clear even for longer translated puzzle names.
	for font_size: int in [20, 18, 16]:
		if row.get_minimum_size().x <= SLOT_SIZE.x - 92:
			break
		stage_label.add_theme_font_size_override("font_size", font_size)


func _choose_slot(index: int) -> void:
	if GameData.developer_mode or current_modal not in ["new_game", "load_game"]:
		return
	_chosen_slot = index
	var info: Dictionary = GameData.slot_summaries()[index]
	if current_modal == "load_game":
		if info.used:
			slot_requested.emit(index, false)
	elif not info.used:
		slot_requested.emit(index, true)
	else:
		_parents.append("new_game")
		current_modal = "overwrite"
		_rebuild("back")


func _build_overwrite() -> void:
	# Keep the footer below the original save rows so a double-click can
	# never turn a slot selection into an overwrite.
	card.custom_minimum_size = SLOT_SIZE
	var info: Dictionary = GameData.slot_summaries()[_chosen_slot]
	_label(GameData.loc("覆盖存档 %d？", "Replace save %d?") % (_chosen_slot + 1), 30)
	var details := GameData.loc("%02d  %s    ·    海灯 %d / %d", "%02d  %s    ·    Lanterns %d / %d")
	_label(details % [GameData.level_number(info.level), GameData.level_name(info.level), info.lanterns, GameData.edition_level_count()], 20, UITheme.MINT)
	var warning := _label(GameData.loc("你将从序章重新出发。\n这个存档的关卡进度和海灯将永久清除。",
			"You will return to the prologue.\nThis save’s progress and lanterns will be lost forever."), 22, Color("#ffdaae"), true)
	warning.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_label(GameData.loc("其他存档、成就和设置都会保留", "Other saves, achievements and settings are kept."), 18, Color("#c2d4ec"))
	var footer := _row()
	_button(GameData.loc("取消", "Cancel"), "back", true, footer)
	_button(GameData.loc("覆盖并开始", "Replace and start"), "overwrite", false, footer, func() -> void:
		if current_modal == "overwrite" and not GameData.developer_mode:
			slot_requested.emit(_chosen_slot, true)
	)


func slot_failed() -> void:
	if current_modal not in ["new_game", "load_game", "overwrite"]:
		return
	if current_modal != "overwrite":
		_parents.append(current_modal)
	current_modal = "slot_error"
	_rebuild()


func _build_slot_error() -> void:
	_title(GameData.loc("无法保存", "Could not save"), 580)
	_label(GameData.loc("原有进度已保留。请检查存储空间和写入权限。",
			"Your progress is intact. Check free space and write permissions."), 20, Color("#ffdaae"), true).custom_minimum_size.y = 110
	_button(GameData.loc("返回", "Back"), "back", true)


func _build_languages() -> void:
	_title(GameData.loc("语言", "Language"), 800)
	var row: HBoxContainer
	for code: String in GameData.Store.LANGUAGE_NAMES:
		if _focus_buttons.size() % 3 == 0:
			row = _row()
		var label: String = GameData.Store.LANGUAGE_NAMES[code]
		var current: bool = code == GameData.prefs.lang
		var choice := _button(label, "lang_" + code, false, row, _choose_language.bind(code))
		choice.custom_minimum_size = Vector2(230, 56)
		choice.add_theme_font_size_override("font_size", 22)
		if current:
			choice.add_theme_color_override("font_color", UITheme.MINT)
			choice.text = "·  " + label + "  ·"
	_button(GameData.loc("返回", "Back"), "back")


func _choose_language(code: String) -> void:
	GameData.set_language(code)
	go_back()


func _build_sound() -> void:
	_title(GameData.loc("声音", "Sound"), 542)
	_slider(GameData.loc("主音量", "Master volume"), "master_vol")
	_slider(GameData.loc("音乐", "Music"), "bgm_vol")
	_slider(GameData.loc("音效", "Sound effects"), "sfx_vol")
	_button(GameData.loc("完成", "Done"), "back", true)


func _build_graphics() -> void:
	_title(GameData.loc("图形", "Graphics"), 542)
	_option("anim_speed", GameData.loc("动画速度", "Animation speed"),
			"1.45×" if float(GameData.prefs["anim_speed"]) > 1.2 else "1×", func() -> void:
				GameData.prefs["anim_speed"] = 1.0 if float(GameData.prefs["anim_speed"]) > 1.2 else 1.45
				GameData.notify_settings_changed()
				_rebuild("anim_speed")
	)
	_toggle("graphics_high", GameData.loc("高清画面", "High resolution"))
	_toggle("ambient", GameData.loc("环境光效", "Ambient effects"))
	_toggle("reduced", GameData.loc("减少动态效果", "Reduce motion"))
	var fullscreen := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	_option("fullscreen", GameData.loc("全屏", "Fullscreen"), _on_off(fullscreen), func() -> void:
		action_triggered.emit("fullscreen")
	)
	_button(GameData.loc("完成", "Done"), "back", true)


func _toggle_developer() -> void:
	if current_modal != "pause" or _switching_profile or not GameData.developer_available():
		return
	var previous := _focused_name()
	var scene := context
	var resume := can_resume
	_switching_profile = true
	if not GameData.developer_mode:
		action_triggered.emit("developer_enabling")
	GameData.developer_mode = not GameData.developer_mode
	action_triggered.emit("developer_changed")
	_switching_profile = false
	if current_modal == "pause":
		var fish := content_vb.find_child("StudioFish", true, false) as TextureRect
		if scene == context and resume == can_resume and fish and not _focus_buttons.is_empty():
			fish.self_modulate = Color("#ffd584") if GameData.developer_mode else Color.WHITE
		else:
			_rebuild(previous)


func refresh_fullscreen() -> void:
	if current_modal == "graphics":
		_rebuild(_focused_name())


func _on_off(enabled: bool) -> String:
	return GameData.loc("开", "On") if enabled else GameData.loc("关", "Off")


func _toggle(id: String, caption: String) -> void:
	_option(id, caption, _on_off(bool(GameData.prefs[id])), func() -> void:
		GameData.prefs[id] = not bool(GameData.prefs[id])
		GameData.notify_settings_changed()
		_rebuild(id)
	)


func _option(id: String, caption: String, value: String, handler: Callable) -> Button:
	var option := _button(caption, id, false, null, handler)
	option.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var status := _label(value, 18, UITheme.MINT)
	status.reparent(option)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	status.offset_right = -16
	return option


func _slider(caption: String, id: String) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.y = 48
	var normal := UITheme.make_panel_style("subtle", 14, 6)
	var focused := UITheme.make_panel_style("brass", 14, 6)
	panel.add_theme_stylebox_override("panel", normal)
	content_vb.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	panel.add_child(row)
	var label := _label(caption, 18)
	label.reparent(row)
	label.custom_minimum_size.x = 140
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var slider := HSlider.new()
	slider.name = id
	slider.step = 0.05
	slider.max_value = 1.0
	slider.value = float(GameData.prefs[id])
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.focus_entered.connect(func() -> void: panel.add_theme_stylebox_override("panel", focused))
	slider.focus_exited.connect(func() -> void: panel.add_theme_stylebox_override("panel", normal))
	row.add_child(slider)
	_focus_buttons.append(slider)
	var value := _label("%d%%" % roundi(slider.value * 100.0), 18, UITheme.MINT)
	value.reparent(row)
	value.custom_minimum_size.x = 48
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider.value_changed.connect(func(v: float) -> void:
		GameData.prefs[id] = v
		value.text = "%d%%" % roundi(v * 100.0)
		GameData.notify_settings_changed()
	)


# Keep the frame, footer and focus owners alive across page changes.
# A shorter last page must not move a button out from under the pointer.
func _build_pager() -> void:
	card.custom_minimum_size = PAGE_SIZE
	_page_title = _label("", 30)
	_page_title.custom_minimum_size.y = 44
	_page_body = VBoxContainer.new()
	_page_body.name = "PageBody"
	_page_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_body.add_theme_constant_override("separation", 8)
	content_vb.add_child(_page_body)
	_page_number = _label("", 16, Color("#bacde7"))
	var nav := _row()
	_page_number.visible = _page_count() > 1
	if _page_number.visible:
		_button(GameData.loc("上一页", "Previous"), "previous", false, nav, _page.bind(-1))
		_button(GameData.loc("下一页", "Next"), "next_page", true, nav, _page.bind(1))
	_button(GameData.loc("返回", "Back"), "back", false, nav)
	_refresh_page()


func _page_count() -> int:
	return ceili(float(GameData.achievement_ids().size()) / AWARDS_PER_PAGE)


func _refresh_page() -> void:
	for child in _page_body.get_children():
		_page_body.remove_child(child)
		child.queue_free()
	_build_achievements()
	_page_number.text = "%d / %d" % [_help_page + 1, _page_count()]


func _build_bindings(gamepad: bool) -> void:
	card.custom_minimum_size = PAGE_SIZE
	var heading := GameData.loc("手柄操作", "Gamepad controls") if gamepad else GameData.loc("键盘操作", "Keyboard controls")
	_label(heading, 30)
	_rule(content_vb, 340)
	var bindings := VBoxContainer.new()
	bindings.name = "Bindings"
	bindings.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bindings.add_theme_constant_override("separation", 4)
	content_vb.add_child(bindings)
	var controls := {
		"move": GameData.loc("移动（关卡与岛屿）", "Move in puzzles and on islands"),
		"confirm": GameData.loc("确认 / 进入关卡", "Confirm / Enter puzzle"),
		"world": GameData.loc("岛屿 / 群岛", "Island / Map"),
		"turn": GameData.loc("旋转棋盘", "Rotate board"),
		"undo": GameData.loc("撤销", "Undo"),
		"reset": GameData.loc("重玩", "Restart"),
		"levels": GameData.loc("返回选关", "Return to level select"),
		"menu": GameData.loc("暂停", "Pause"),
		"peek": GameData.loc("自由观察", "Look around"),
		"view_turn": GameData.loc("只转视角", "Turn camera") + " 90°",
		"view_reset": GameData.loc("视角复位", "Reset camera"),
		"zoom": GameData.loc("缩放", "Zoom"),
	}
	if not gamepad:
		controls.erase("peek")
		controls["language"] = GameData.loc("语言", "Language")
		controls["fullscreen"] = GameData.loc("全屏", "Fullscreen")
	elif GameData.prefs.reduced:
		controls.erase("peek")
	for key: String in controls:
		var row := _row(bindings)
		row.add_theme_constant_override("separation", 32)
		row.name = key
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var label := _label(controls[key], 20, Color("#f1f7ff"), false, row)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var shortcut := InputGlyphs.glyph_for(key, gamepad)
		if key == "world":
			shortcut = InputGlyphs.glyph_for("levels", true) + " / " + InputGlyphs.glyph_for("undo", true) if gamepad else "L / Esc / Backspace"
		elif not gamepad:
			match key:
				"move": shortcut = GameData.loc("WASD  /  方向键", "WASD  /  Arrows")
				"confirm": shortcut = GameData.loc("空格", "Space") + " / Enter"
				"language": shortcut = "Tab"
				"fullscreen": shortcut = "F"
		var binding := _label(shortcut, 20, UITheme.MINT, false, row)
		for px: int in [18, 16, 14]:
			if row.get_minimum_size().x <= PAGE_SIZE.x - 48:
				break
			binding.add_theme_font_size_override("font_size", px)
	_button(GameData.loc("返回", "Back"), "back")


func _build_achievements() -> void:
	var ids: Array = GameData.achievement_ids()
	var unlocked: Dictionary = GameData.prefs["achievements"]
	var earned: int = 0
	for id: String in ids:
		earned += int(unlocked.has(id))
	_page_title.text = GameData.loc("成就", "Achievements") + "   %d / %d" % [earned, ids.size()]
	var start := _help_page * AWARDS_PER_PAGE
	for i: int in range(start, mini(start + AWARDS_PER_PAGE, ids.size())):
		var entry: Array = GameData.Awards.BOOK[ids[i]]
		var done: bool = unlocked.has(ids[i])
		var row: HBoxContainer = _row(_page_body)
		row.custom_minimum_size.y = 62
		var mark := Control.new()
		mark.custom_minimum_size.x = 32
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(mark)
		if done:
			mark.draw.connect(func() -> void: IslandMapCanvas.draw_check(mark, mark.size * 0.5, 2))
		else:
			mark.draw.connect(func() -> void:
				mark.draw_rect(Rect2((mark.size * 0.5).round() - Vector2(2, 2), Vector2(4, 4)), Color("#8194af")))
		var pair: VBoxContainer = VBoxContainer.new()
		pair.add_theme_constant_override("separation", 6)
		pair.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(pair)
		var name_label: Label = _label(GameData.loc(entry[0], entry[1]), 22, UITheme.MINT if done else Color("#c3cde0"), false, pair)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var description: Label = _label(GameData.loc(entry[2], entry[3]), 18, Color("#b1c6dc"), false, pair)
		description.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


func _page(delta: int) -> void:
	if _page_count() <= 1:
		return
	_help_page = posmod(_help_page + delta, _page_count())
	_refresh_page()
	_focus_buttons[1 if delta > 0 else 0].grab_focus()
