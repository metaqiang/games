class_name ModalManager
extends Control

## Single modal stack. Settings and help remember the control used to open them.
signal action_triggered(action_id: String)
signal slot_requested(slot: int, fresh: bool)

var current_modal: String = ""
var _help_page: int = 0
var _language_from_settings := false
var _parent_modal := ""
var _level_idx: int = 0
var _chosen_slot: int = -1

var bg_dim: ColorRect
var center_box: CenterContainer
var card: PanelContainer
var content_vb: VBoxContainer
var _focus_buttons: Array[Control] = []
var _language_column := 1


const PAGE_SIZE := Vector2(752, 624)
const SLOT_SIZE := Vector2(680, 438)
const AWARDS_PER_PAGE := 6
var _page_title: Label
var _page_body: VBoxContainer
var _page_number: Label
var _arrival: Tween


func _ease_in() -> void:
	if _arrival and _arrival.is_valid():
		_arrival.kill()
	pivot_offset = size * 0.5
	scale = Vector2.ONE
	modulate.a = 1.0
	if GameData.prefs["reduced"]:
		return
	scale = Vector2.ONE * 0.954
	modulate.a = 0.24
	_arrival = create_tween().set_parallel()
	_arrival.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_arrival.tween_property(self, "scale", Vector2.ONE, 0.22)
	_arrival.tween_property(self, "modulate:a", 1.0, 0.15)


func _ready() -> void:
	theme = UITheme.build_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false

	bg_dim = ColorRect.new()
	bg_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_dim.color = Color(0.015, 0.024, 0.084, 0.74)
	add_child(bg_dim)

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

	GameData.language_changed.connect(func(_lang: String) -> void:
		if is_open() and current_modal != "language":
			_rebuild("language" if current_modal == "settings" else _focused_name())
	)
	InputGlyphs.device_changed.connect(func(_gp: bool, _style: String) -> void:
		if current_modal == "help" and _help_page == 0:
			_refresh_page()
	)


func is_open() -> bool:
	return not current_modal.is_empty()


func close_modal() -> void:
	current_modal = ""
	_parent_modal = ""
	visible = false
	_focus_buttons.clear()


func go_back() -> void:
	if current_modal == "language" and _language_from_settings:
		current_modal = "settings"
		_language_from_settings = false
		_rebuild("language")
		return
	if _parent_modal.is_empty():
		close_modal()
		return
	var from := "hint_strategy" if current_modal == "strategy" else current_modal
	if current_modal in ["overwrite", "slot_error"]:
		from = "slot_%d" % _chosen_slot
	current_modal = _parent_modal
	_parent_modal = ""
	_rebuild(from)


func open_modal(modal_id: String, level_idx: int) -> void:
	if modal_id in ["overwrite", "slot_error"] or (GameData.developer_mode and modal_id in ["new_game", "load_game"]):
		return
	_language_from_settings = modal_id == "language" and current_modal == "settings"
	var nested := (current_modal == "pause" and modal_id in ["help", "settings", "achievements"]) \
			or (current_modal == "hint" and modal_id == "strategy")
	if not _language_from_settings:
		_parent_modal = current_modal if nested else ""
	current_modal = modal_id
	_help_page = 0
	_level_idx = level_idx
	visible = true
	_rebuild()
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


func adjust_focused_slider(dir_sign: int) -> bool:
	var slider := get_viewport().gui_get_focus_owner() as HSlider
	if slider == null or slider not in _focus_buttons:
		return false
	slider.value += dir_sign * slider.step
	return true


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
	content_vb.add_theme_constant_override("separation", 8 if current_modal == "settings" else 12)
	match current_modal:
		"pause": _build_pause()
		"new_game", "load_game":
			var preferred: String = _build_slots(current_modal == "new_game")
			if restore.is_empty():
				restore = preferred
		"overwrite": _build_overwrite()
		"slot_error": _build_slot_error()
		"settings": _build_settings()
		"language":
			_build_languages()
			restore = "lang_" + String(GameData.prefs.lang)
		"hint": _build_hint()
		"strategy": _build_strategy()
		"help", "achievements": _build_pager()
	if _focus_buttons.is_empty():
		return
	var target := _focus_buttons[1 if current_modal in ["help", "achievements"] else 0]
	for i in _focus_buttons.size():
		var item := _focus_buttons[i]
		item.focus_previous = item.get_path_to(_focus_buttons[i - 1])
		item.focus_next = item.get_path_to(_focus_buttons[(i + 1) % _focus_buttons.size()])
		if String(item.name) == restore:
			target = item
	target.grab_focus()


func _label(value: String, px: int, ink: Color = Color("#f1f7ff"), wrap: bool = false, parent: Container = null) -> Label:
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


func _title(value: String, width: int, show_stage: bool = false) -> void:
	card.custom_minimum_size = Vector2(width, 0)
	_label(value, 30)
	if show_stage:
		_label("%02d   %s" % [_level_idx + 1, GameData.level_name(_level_idx)], 18, UITheme.MINT)


func _row(parent: Container = null) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	(parent if parent != null else content_vb).add_child(row)
	return row


func _button(text: String, id: String, primary: bool = false, row: HBoxContainer = null, handler: Callable = Callable()) -> Button:
	var button := Button.new()
	button.name = id
	button.text = text
	button.custom_minimum_size.y = 48 if current_modal != "settings" else 40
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


func _build_pause() -> void:
	_title(GameData.loc("暂停", "Paused"), 400, true)
	_button(GameData.loc("继续", "Resume"), "close", true)
	_button(GameData.loc("重玩", "Restart"), "reset")
	_button(GameData.loc("选关", "Levels"), "levels")
	_button(GameData.loc("成就", "Achievements"), "achievements")
	_button(GameData.loc("玩法与操作", "How to play"), "help")
	_button(GameData.loc("设置", "Settings"), "settings")
	_button(GameData.loc("返回首页", "Title screen"), "title")


func _build_slots(fresh: bool) -> String:
	card.custom_minimum_size = SLOT_SIZE
	var slots: Array[Dictionary] = GameData.slot_summaries()
	var preferred: String = "back"
	for i in slots.size():
		if (fresh and not slots[i].used) or (not fresh and slots[i].used and not slots[i].active):
			preferred = "slot_%d" % i
			break
	_label(GameData.loc("新游戏", "New game") if fresh else GameData.loc("切换存档", "Load game"), 30)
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
		stage = "%02d  %s" % [int(info.level) + 1, GameData.level_name(info.level)]
		lamps = "%d / %d" % [info.lanterns, GameData.levels.size()]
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
	row.add_theme_constant_override("separation", 10)
	_label(title, 22, Color("#eaf2ff"), false, row).custom_minimum_size.x = 86
	_label(marker, 18, UITheme.MINT, false, row).custom_minimum_size.x = 78
	var stage_label := _label(stage, 22, Color("#fff4d6") if used else Color("#9db6d1"), false, row)
	stage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	stage_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if used:
		var icon := Control.new()
		icon.custom_minimum_size.x = 24
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
		icon.draw.connect(func() -> void: IslandMapCanvas.draw_badge(icon, icon.size * 0.5, 2, false))
		_label(lamps, 22, Color("#ffdc87"), false, row).custom_minimum_size.x = 92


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
		_parent_modal = "new_game"
		current_modal = "overwrite"
		_rebuild("back")
		_ease_in()


func _build_overwrite() -> void:
	# Keep the footer below the original save rows so a double-click can
	# never turn a slot selection into an overwrite.
	card.custom_minimum_size = SLOT_SIZE
	var info: Dictionary = GameData.slot_summaries()[_chosen_slot]
	_label(GameData.loc("覆盖存档 %d？", "Replace save %d?") % (_chosen_slot + 1), 30)
	var details := GameData.loc("%02d  %s    ·    海灯 %d / %d", "%02d  %s    ·    Lanterns %d / %d")
	_label(details % [int(info.level) + 1, GameData.level_name(info.level), info.lanterns, GameData.levels.size()], 20, UITheme.MINT)
	var warning := _label(GameData.loc("你将从晴潮岛重新出发。\n这个存档的关卡进度和海灯将永久清除。",
			"You will return to the first island.\nThis save’s progress and lanterns will be lost forever."), 22, Color("#ffdaae"), true)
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
	_parent_modal = "load_game" if current_modal == "load_game" else "new_game"
	current_modal = "slot_error"
	_rebuild()


func _build_slot_error() -> void:
	_title(GameData.loc("无法保存", "Could not save"), 580)
	_label(GameData.loc("原有进度已保留。请检查存储空间和写入权限。",
			"Your progress is intact. Check free space and write permissions."), 20, Color("#ffdaae"), true).custom_minimum_size.y = 110
	_button(GameData.loc("返回", "Back"), "back", true)


func _build_hint() -> void:
	_build_clue(false)


func _build_strategy() -> void:
	_build_clue(true)


func _build_clue(deeper: bool) -> void:
	_title(GameData.loc("再想一步", "A closer look") if deeper else GameData.loc("线索", "A clue"), 612, true)
	var text := GameData.level_hint(_level_idx) if deeper else GameData.level_nudge(_level_idx)
	var body := _label(text, 22, Color("#e2ecff"), true)
	body.custom_minimum_size.y = 136
	var row := _row()
	_button(GameData.loc("继续游戏", "Resume"), "resume_hint", true, row, close_modal)
	if deeper:
		_button(GameData.loc("上一条线索", "First clue"), "back", false, row)
	else:
		_button(GameData.loc("再提示一点", "Another clue"), "hint_strategy", false, row)
	if GameData.developer_mode:
		_button(GameData.loc("观看演示", "Watch replay"), "hint_demo")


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


func _build_settings() -> void:
	_title(GameData.loc("设置", "Settings"), 542)
	_slider(GameData.loc("主音量", "Master volume"), "master_vol")
	_slider(GameData.loc("音乐", "Music"), "bgm_vol")
	_slider(GameData.loc("音效", "Sound effects"), "sfx_vol")
	_option("language", GameData.loc("语言", "Language"), GameData.language_name(), open_modal.bind("language", _level_idx))
	_option("anim_speed", GameData.loc("动画速度", "Animation speed"),
			"1.45×" if float(GameData.prefs["anim_speed"]) > 1.2 else "1×", func() -> void:
				GameData.prefs["anim_speed"] = 1.0 if float(GameData.prefs["anim_speed"]) > 1.2 else 1.45
				GameData.notify_settings_changed()
				_rebuild("anim_speed")
	)
	_toggle("graphics_high", GameData.loc("高清画面", "High resolution"))
	_toggle("ambient", GameData.loc("环境光效", "Ambient effects"))
	_toggle("vibration", GameData.loc("手柄震动", "Controller vibration"))
	_toggle("reduced", GameData.loc("减少动态效果", "Reduce motion"))
	var fullscreen := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	_option("fullscreen", GameData.loc("全屏", "Fullscreen"), _on_off(fullscreen), func() -> void:
		action_triggered.emit("fullscreen")
	)
	if GameData.developer_available():
		var status := _on_off(false)
		if GameData.developer_mode:
			status = GameData.loc("开 · %s 看演示 · 不保存进度", "On · %s Replay · No saves") % InputGlyphs.glyph("hint")
		_option("developer_mode", GameData.loc("开发者模式", "Developer mode"), status, func() -> void:
			if not GameData.developer_mode:
				action_triggered.emit("developer_enabling")
			GameData.developer_mode = not GameData.developer_mode
			action_triggered.emit("developer_changed")
			_rebuild("developer_mode")
		)
	_button(GameData.loc("完成", "Done"), "back", true)


func refresh_fullscreen() -> void:
	if current_modal == "settings":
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
	var normal := UITheme.make_panel_style("subtle", 14, 6)
	var focused := UITheme.make_panel_style("brass", 14, 6)
	panel.add_theme_stylebox_override("panel", normal)
	content_vb.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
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
	_button(GameData.loc("上一页", "Previous"), "previous", false, nav, _page.bind(-1))
	_button(GameData.loc("下一页", "Next"), "next_page", true, nav, _page.bind(1))
	_button(GameData.loc("返回", "Back"), "back", false, nav)
	_refresh_page()


func _page_count() -> int:
	return ceili(float(GameData.Awards.BOOK.size()) / AWARDS_PER_PAGE) if current_modal == "achievements" else 4


func _refresh_page() -> void:
	for child in _page_body.get_children():
		_page_body.remove_child(child)
		child.queue_free()
	if current_modal == "achievements":
		_build_achievements()
	else:
		_build_help()
	_page_number.text = "%d / %d" % [_help_page + 1, _page_count()]


func _tip(title: String, body: String) -> void:
	var section := VBoxContainer.new()
	section.add_theme_constant_override("separation", 5)
	section.size_flags_vertical = Control.SIZE_EXPAND_FILL
	section.alignment = BoxContainer.ALIGNMENT_CENTER
	_page_body.add_child(section)
	_label(title, 20, UITheme.MINT, false, section).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_label(body, 18, Color("#e3ecff"), true, section).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


func _build_help() -> void:
	var turn_name := GameData.loc("旋转棋盘", "Rotate board")
	var headings := [
		GameData.loc("操作", "Controls"), GameData.loc("水与影子", "Water and shadows"),
		GameData.loc("门、镜像与回声", "Portals, mirrors and echoes"), GameData.loc("炸弹与冰面", "Bombs and ice")
	]
	_page_title.text = headings[_help_page]
	match _help_page:
		0:
			var controls := {
				"move": GameData.loc("移动", "Move"), "turn": turn_name,
				"peek": GameData.loc("自由观察", "Look around"),
				"view_turn": GameData.loc("只转视角", "Turn camera") + " 90°",
				"view_reset": GameData.loc("视角复位", "Reset camera"),
				"zoom": GameData.loc("缩放", "Zoom"),
				"undo": GameData.loc("撤销", "Undo"), "reset": GameData.loc("重玩", "Restart"),
				"hint": GameData.loc("提示", "Hints"), "levels": GameData.loc("选关", "Levels"),
				"menu": GameData.loc("暂停", "Pause")
			}
			for key: String in controls:
				if InputGlyphs.using_touch and GameData.touch_label(key).is_empty() and key != "turn":
					continue
				var row := _row(_page_body)
				row.size_flags_vertical = Control.SIZE_EXPAND_FILL
				var label := _label(controls[key], 20, Color("#f1f7ff"), false, row)
				label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
				label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var key_name := InputGlyphs.glyph(key)
				if InputGlyphs.using_touch:
					key_name = "↶  /  ↷" if key == "turn" else GameData.touch_label(key)
				elif key == "move" and not InputGlyphs.using_gamepad:
					key_name = GameData.loc("WASD  /  方向键  /  左键点击", "WASD  /  Arrows  /  Left click")
				var binding := _label(key_name, 20, UITheme.MINT, false, row)
				# Keep the pager fixed even with a long translated gesture.
				for px: int in [18, 16, 14]:
					if row.get_minimum_size().x <= PAGE_SIZE.x - 48.0:
						break
					binding.add_theme_font_size_override("font_size", px)
		1:
			_tip(GameData.loc("灭火", "Put out the fire"), GameData.loc(
				"同层相邻的火会接连熄灭。高处的火块可以推落到水晶上，反过来也行。", "Water clears connected flames on its level. Drop a fire onto the crystal, or the crystal onto a fire."))
			_tip(GameData.loc("影子", "Shadows"), GameData.loc(
				"沿光束数，每低一层走一格。水影优先落在地面，落空时能落在近处的台阶上。让水影碰到火块或红色火影。",
				"Count one tile per level down along the beam. The water shadow lands on the ground first. If it misses, a closer step can catch it. Aim for fire or its red shadow."))
			_tip(turn_name, GameData.loc(
				"月光固定，转动棋盘，让火转到水影落点。每转 90° 算一步，撤销能还原棋盘和火块。",
				"Moonlight stays still. Turn the board to bring a flame into the shadow. Each quarter turn costs one move. Undo restores the board and flames."))
			_tip(GameData.loc("只转视角", "Turn camera"), GameData.loc(
				"换个角度看高台背后。转视角和缩放不影响影子，也不计步。", "Peek behind a ledge. Turning the camera and zooming leave shadows in place and cost no moves."))
		2:
			_tip(GameData.loc("传送门", "Portals"), GameData.loc(
				"走进紫环，或把方块推入紫环。出口被挡时，门口仍可通行。影子也能穿过空门。", "Walk or push a block into a ring to teleport. A blocked exit leaves the entrance walkable. Shadows can travel through open portals too."))
			_tip(GameData.loc("金色小院", "Golden courtyard"), GameData.loc(
				"从金墙的缺口进出，内外地面要同高。红边表示外面紧挨着火块。在院内向外推实墙，能把小院移到同高或更低的空地。", "Cross gaps in the gold wall on level ground. A red edge means fire just outside. Push a wall from inside to move the courtyard to an empty tile at the same height or lower."))
			_tip(GameData.loc("镜像", "Mirrors"), GameData.loc(
				"虚影也能灭火。把水晶推向镜子，另一边的虚影也会靠近镜子。",
				"The reflection can put out fires too. Push the crystal toward the mirror and its reflection moves closer from the other side."))
			_tip(GameData.loc("回声水滴", "Echo drop"), GameData.loc(
				"水滴慢你一步，能穿过方块。撞墙停一拍，转动时等待。把它引到火块上。", "The drop trails you by one move and passes through blocks. It pauses at walls and waits when you turn. Guide it onto fire."))
		3:
			_tip(GameData.loc("炸弹", "Bombs"), GameData.loc(
				"炸弹撞到台阶或同层火块就会引爆。周围八格中，只有同层的火块和石块会被炸掉。上方的方块落下一层。", "A bomb stops at a ledge or a flame at its height. It breaks stone and fire in the eight surrounding tiles on its level. Blocks above fall one level."))
			_tip(GameData.loc("冰面", "Ice"), GameData.loc(
				"白猫照常走，方块会滑到冰面尽头或障碍前。棋盘每转 90°，月冰就切换一次明暗。亮时滑，暗时停。",
				"Walk as usual. Blocks slide until they leave the ice or hit an obstacle. Each quarter turn of the board switches moon ice. Bright slides, dark stops."))


func _build_achievements() -> void:
	var ids: Array = GameData.Awards.BOOK.keys()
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
		pair.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(pair)
		var name_label: Label = _label(GameData.loc(entry[0], entry[1]), 22, UITheme.MINT if done else Color("#c3cde0"), false, pair)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var description: Label = _label(GameData.loc(entry[2], entry[3]), 18, Color("#b1c6dc"), false, pair)
		description.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


func _page(delta: int) -> void:
	_help_page = posmod(_help_page + delta, _page_count())
	_refresh_page()
	_focus_buttons[1 if delta > 0 else 0].grab_focus()
