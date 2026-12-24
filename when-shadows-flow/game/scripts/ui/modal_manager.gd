class_name ModalManager
extends Control

## Manages all PC modal overlays:
## - "pause": Pause Menu
## - "settings": Full PC Settings (ZH/EN, Master/BGM/SFX Sliders, Speed, Reduced Motion, Ambient, High Graphics, Vibration, Fullscreen)
## - "hint": Smart 3-Tier Hint Suite (Optimal Next Step via routes.json, Strategy Tip, Live 3D Auto-Solution Demo)
## - "strategy": Strategy Nudge + Full Hint Text
## - "help": 3-Page Illustrated Mechanics & Complete PC/Gamepad Controls Reference
## - "victory": 3-Star Celebration Panel with Homecoming Resident Badge

signal action_triggered(action_id: String)

var current_modal: String = ""
var _help_page: int = 0
var _win_data: Dictionary = {}
var _level_idx: int = 0

var bg_dim: ColorRect
var center_box: CenterContainer
var card: PanelContainer
var content_vb: VBoxContainer
var _focus_buttons: Array[Control] = []


func _ready() -> void:
	theme = UITheme.build_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false

	bg_dim = ColorRect.new()
	bg_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_dim.color = Color(0.02, 0.04, 0.11, 0.78)
	add_child(bg_dim)

	center_box = CenterContainer.new()
	center_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center_box)

	card = PanelContainer.new()
	card.custom_minimum_size = Vector2(480, 0)
	card.add_theme_stylebox_override("panel", UITheme.make_panel_style("modal", 22.0, 20.0))
	center_box.add_child(card)

	content_vb = VBoxContainer.new()
	content_vb.add_theme_constant_override("separation", 12)
	card.add_child(content_vb)

	GameData.language_changed.connect(func(_l: String) -> void:
		if not current_modal.is_empty():
			open_modal(current_modal, _level_idx, _win_data)
	)


func is_open() -> bool:
	return not current_modal.is_empty()


func close_modal() -> void:
	current_modal = ""
	visible = false
	_focus_buttons.clear()


func open_modal(modal_id: String, level_idx: int, extra: Dictionary = {}) -> void:
	current_modal = modal_id
	_level_idx = level_idx
	if not extra.is_empty():
		_win_data = extra
	visible = true
	_rebuild()


func cycle_focus(delta: int) -> void:
	if _focus_buttons.is_empty():
		return
	var cur: Control = get_viewport().gui_get_focus_owner()
	var idx: int = _focus_buttons.find(cur)
	if idx < 0:
		idx = 0
	else:
		idx = (idx + delta + _focus_buttons.size()) % _focus_buttons.size()
	_focus_buttons[idx].grab_focus()


func adjust_focused_slider(dir_sign: int) -> bool:
	var cur: Control = get_viewport().gui_get_focus_owner()
	if cur is HSlider:
		var sl: HSlider = cur as HSlider
		sl.value = clampf(sl.value + float(dir_sign) * sl.step, sl.min_value, sl.max_value)
		AudioManager.play_sfx("step")
		return true
	return false


func confirm_focused() -> void:
	var cur: Control = get_viewport().gui_get_focus_owner()
	if cur is Button:
		(cur as Button).pressed.emit()
	elif not _focus_buttons.is_empty() and _focus_buttons[0] is Button:
		(_focus_buttons[0] as Button).pressed.emit()


func _rebuild() -> void:
	for ch in content_vb.get_children():
		ch.queue_free()
	_focus_buttons.clear()

	match current_modal:
		"pause": _build_pause()
		"settings": _build_settings()
		"hint": _build_hint()
		"strategy": _build_strategy()
		"help": _build_help()
		"victory": _build_victory()

	if not _focus_buttons.is_empty():
		_focus_buttons[0].call_deferred("grab_focus")


func _add_title(main_text: String, sub_text: String = "") -> void:
	var t: Label = Label.new()
	t.text = main_text
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 24)
	content_vb.add_child(t)
	if not sub_text.is_empty():
		var s: Label = Label.new()
		s.text = sub_text
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		s.add_theme_font_size_override("font_size", 12)
		s.add_theme_color_override("font_color", Color("#94f2de"))
		content_vb.add_child(s)


func _add_btn(txt: String, action_id: String, primary: bool = false) -> Button:
	var b: Button = Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(0, 38)
	b.add_theme_font_size_override("font_size", 12)
	if primary:
		UITheme.style_primary_button(b)
	b.pressed.connect(func() -> void:
		AudioManager.play_sfx("menu")
		action_triggered.emit(action_id)
	)
	content_vb.add_child(b)
	_focus_buttons.append(b)
	return b


func _build_pause() -> void:
	card.custom_minimum_size = Vector2(460, 0)
	_add_title(GameData.loc("影子会流", "When Shadows Flow"), "%02d · %s" % [_level_idx + 1, GameData.level_name(_level_idx)])
	_add_btn(GameData.loc("继续解谜", "Resume"), "close", true)
	_add_btn(GameData.loc("重新开始本关", "Restart Level"), "reset")
	_add_btn(GameData.loc("群岛选关（80 关）", "Archipelago Atlas (80 Levels)"), "levels")
	_add_btn(GameData.loc("玩法与操作说明", "How to Play & Controls"), "help")
	_add_btn(GameData.loc("画面、音频与设置", "Settings & Audio"), "settings")
	_add_btn(GameData.loc("切换语言：中文 → English", "Language: English → 中文"), "toggle_lang")


func _build_hint() -> void:
	card.custom_minimum_size = Vector2(500, 0)
	_add_title(GameData.loc("灵感提示", "Puzzle Hints"), "%02d · %s" % [_level_idx + 1, GameData.level_name(_level_idx)])
	var desc: Label = Label.new()
	desc.text = GameData.loc("内置 80 关精确最优解路径表：即使走偏，也能为你指明返回正轨的最少撤销步数。", "Powered by the exact 80-stage optimal route graph — even from a dead-end, it calculates the exact undo recovery.")
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 14)
	desc.add_theme_color_override("font_color", Color("#b8cbe6"))
	content_vb.add_child(desc)

	_add_btn(GameData.loc("✦ 告诉我下一步最优操作", "✦ Show Optimal Next Move"), "hint_one", true)
	_add_btn(GameData.loc("查看本关解题思路", "Read Strategy Tip"), "hint_strategy")
	_add_btn(GameData.loc("▶ 观看完整 3D 解法演示", "▶ Watch Live 3D Solution Demo"), "hint_demo")
	_add_btn(GameData.loc("返回解谜", "Back to Puzzle"), "close")


func _build_strategy() -> void:
	card.custom_minimum_size = Vector2(560, 0)
	_add_title(GameData.loc("解题思路", "Strategy Guide"), "%02d · %s" % [_level_idx + 1, GameData.level_name(_level_idx)])

	var nudge_box: PanelContainer = PanelContainer.new()
	nudge_box.add_theme_stylebox_override("panel", UITheme.make_panel_style("dark", 12.0, 10.0))
	content_vb.add_child(nudge_box)
	var l1: Label = Label.new()
	l1.text = GameData.loc("【核心机制】\n", "[Core Idea]\n") + GameData.level_nudge(_level_idx)
	l1.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l1.add_theme_font_size_override("font_size", 12)
	nudge_box.add_child(l1)

	var hint_box: PanelContainer = PanelContainer.new()
	hint_box.add_theme_stylebox_override("panel", UITheme.make_panel_style("brass", 12.0, 10.0))
	content_vb.add_child(hint_box)
	var l2: Label = Label.new()
	l2.text = GameData.loc("【通关要点】\n", "[Step Guide]\n") + GameData.level_hint(_level_idx)
	l2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l2.add_theme_font_size_override("font_size", 12)
	l2.add_theme_color_override("font_color", Color("#ffeec4"))
	hint_box.add_child(l2)

	_add_btn(GameData.loc("▶ 观看完整 3D 演示", "▶ Watch Full 3D Demo"), "hint_demo", true)
	_add_btn(GameData.loc("返回解谜", "Back"), "close")


func _build_settings() -> void:
	card.custom_minimum_size = Vector2(560, 0)
	_add_title(GameData.loc("PC 设置", "PC Settings"))

	_add_slider_row(GameData.loc("主音量", "Master Volume"), "master_vol")
	_add_slider_row(GameData.loc("背景音乐音量", "Music Volume"), "bgm_vol")
	_add_slider_row(GameData.loc("音效音量", "SFX Volume"), "sfx_vol")

	_add_toggle_btn(GameData.loc("语言 / Language", "Language / 语言"), GameData.loc("简体中文", "English"), func() -> void: GameData.toggle_language())
	_add_toggle_btn(GameData.loc("动画节奏", "Animation Pace"), GameData.loc("爽快 (1.4x)", "Snappy (1.4x)") if float(GameData.prefs["anim_speed"]) > 1.2 else GameData.loc("标准 (1.0x)", "Standard (1.0x)"), func() -> void:
		GameData.prefs["anim_speed"] = 1.0 if float(GameData.prefs["anim_speed"]) > 1.2 else 1.45
		GameData.notify_settings_changed()
		_rebuild()
	)
	_add_toggle_btn(GameData.loc("高画质光晕与柔影", "High Graphics & Bloom"), _on_off(bool(GameData.prefs["graphics_high"])), func() -> void:
		GameData.prefs["graphics_high"] = not bool(GameData.prefs["graphics_high"])
		GameData.notify_settings_changed()
		_rebuild()
	)
	_add_toggle_btn(GameData.loc("远景群岛与光尘氛围", "Ambient Scenery & Motes"), _on_off(bool(GameData.prefs["ambient"])), func() -> void:
		GameData.prefs["ambient"] = not bool(GameData.prefs["ambient"])
		GameData.notify_settings_changed()
		_rebuild()
	)
	_add_toggle_btn(GameData.loc("手柄震动反馈", "Gamepad Vibration"), _on_off(bool(GameData.prefs["vibration"])), func() -> void:
		GameData.prefs["vibration"] = not bool(GameData.prefs["vibration"])
		GameData.notify_settings_changed()
		_rebuild()
	)
	_add_toggle_btn(GameData.loc("减少动态效果", "Reduced Motion"), _on_off(bool(GameData.prefs["reduced"])), func() -> void:
		GameData.prefs["reduced"] = not bool(GameData.prefs["reduced"])
		GameData.notify_settings_changed()
		_rebuild()
	)
	var is_fs: bool = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	_add_toggle_btn(GameData.loc("全屏显示 (F)", "Fullscreen (F)"), _on_off(is_fs), func() -> void:
		action_triggered.emit("fullscreen")
		call_deferred("_rebuild")
	)

	var tip: Label = Label.new()
	tip.text = GameData.loc("提示：方向键 / 手柄十字键与左摇杆可直接上下选择并左右微调音量滑块", "Tip: Use Arrows or Gamepad Stick/D-Pad to navigate & adjust sliders directly")
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.add_theme_font_size_override("font_size", 12)
	tip.add_theme_color_override("font_color", Color("#8ea5c7"))
	content_vb.add_child(tip)

	_add_btn(GameData.loc("完成并返回", "Done"), "close", true)


func _on_off(v: bool) -> String:
	return GameData.loc("开启", "ON") if v else GameData.loc("关闭", "OFF")


func _add_slider_row(label_text: String, pref_key: String) -> void:
	var row_panel: PanelContainer = PanelContainer.new()
	var norm_st: StyleBoxTexture = UITheme.make_panel_style("subtle", 10.0, 6.0)
	var foc_st: StyleBoxTexture = UITheme.make_panel_style("brass", 10.0, 6.0)
	row_panel.add_theme_stylebox_override("panel", norm_st)
	content_vb.add_child(row_panel)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	row_panel.add_child(hb)

	var l: Label = Label.new()
	l.text = label_text
	l.custom_minimum_size = Vector2(130, 0)
	l.add_theme_font_size_override("font_size", 12)
	hb.add_child(l)

	var sl: HSlider = HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = float(GameData.prefs[pref_key])
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.focus_mode = Control.FOCUS_ALL
	sl.focus_entered.connect(func() -> void: row_panel.add_theme_stylebox_override("panel", foc_st))
	sl.focus_exited.connect(func() -> void: row_panel.add_theme_stylebox_override("panel", norm_st))
	hb.add_child(sl)
	_focus_buttons.append(sl)

	var val_l: Label = Label.new()
	val_l.text = "%d%%" % int(round(sl.value * 100.0))
	val_l.custom_minimum_size = Vector2(48, 0)
	val_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hb.add_child(val_l)

	sl.value_changed.connect(func(v: float) -> void:
		GameData.prefs[pref_key] = v
		val_l.text = "%d%%" % int(round(v * 100.0))
		GameData.notify_settings_changed()
	)


func _add_toggle_btn(label_text: String, state_text: String, cb: Callable) -> void:
	var b: Button = Button.new()
	b.text = "%s:   %s" % [label_text, state_text]
	b.custom_minimum_size = Vector2(0, 34)
	b.add_theme_font_size_override("font_size", 12)
	b.pressed.connect(func() -> void:
		AudioManager.play_sfx("menu")
		cb.call()
	)
	content_vb.add_child(b)
	_focus_buttons.append(b)


func _build_help() -> void:
	card.custom_minimum_size = Vector2(640, 0)
	var pages_zh: Array[Array] = [
		[
			"第 1/3 页 · 水火相生与月光投影",
			"• 蓝水晶接触同高度的红火块会瞬间浇灭它，并沿相邻同高火块连续扩散。\n" +
			"• 站在高台（1 层或 2 层）上的水晶或火块会顺着月光投下对应格数的影子。\n" +
			"• 只要影子落在火块/水晶上，或两者的影子在地面空位重合，水流就能顺着影子奔流过去！\n" +
			"• 按 Q/E（手柄 LB/RB）可转动月光方向：有高低台的关卡计 1 步，纯平地关卡可免费自由旋转！\n" +
			"• 鼠标右键拖拽或手柄右摇杆可随时 0 步数自由观察 3D 岛屿！"
		],
		[
			"第 2/3 页 · 紫环传送、金色小院与镜花",
			"• 紫色传送环：成对出现，走入或推入即可瞬移至另一端；若出口被占则暂时休眠。月光影子也能穿过空紫环继续前行 1 格！\n" +
			"• 金色小院：既是棋盘上的一个方块，也能从金色开口走入内部。在「流云港」中，站到实墙中段的金色箭头处向外推，可从内部驱动整座小院移动！左下角实时 3D 画中画会同步展示外部小岛。\n" +
			"• 镜花菱晶：蓝水晶关于菱晶中心对称的位置会出现虚影水晶，虚影碰到火块同样能浇灭火焰！"
		],
		[
			"第 3/3 页 · 炸弹裂岩、冰面滑行与键鼠/手柄操作",
			"• 炸弹与裂岩：将炸弹推向裂岩可炸碎 3×3 范围内所有裂岩，且不伤主角与火块。\n" +
			"• 冰面滑行：主角在冰面正常行走；方块被推上冰面后会沿直线持续滑行直到离冰或撞停，整段滑行只算 1 步。\n\n" +
			"【键盘鼠标】WASD/方向键 移动 · Q/E 转月 · 右键拖拽 自由观察 · 滚轮 缩放 · Z 撤销 · R 重开 · H 提示 · L 群岛\n" +
			"【全手柄支持】左摇杆/十字键 移动 · LB/RB 转月 · 右摇杆 自由观察 · LT/RT 缩放 · B 撤销 · X 重开 · Y 提示 · View 群岛"
		]
	]
	var pages_en: Array[Array] = [
		[
			"Page 1/3 · Water Cascades & Moonlight Shadows",
			"• Touching a fire cube with the Water Crystal extinguishes it and chains across adjacent level fires.\n" +
			"• Raised crystals or fire cubes (height 1 or 2) cast moonlight shadows 1 or 2 tiles away onto low ground.\n" +
			"• Water conducts through shadows — whether a shadow hits a target directly, or two shadows meet on the same ground tile!\n" +
			"• Press Q/E (LB/RB) to turn the moon: costs 1 move on elevated puzzles, and is 100% FREE on flat islands!\n" +
			"• Hold Right-Mouse Drag or tilt Right Stick anytime for 0-cost 3D Free Look."
		],
		[
			"Page 2/3 · Portals, Golden Courtyards & Mirrors",
			"• Purple Portals: Paired rings teleport you or pushed blocks. Blocked exits put the ring dormant. Moonlight shadows also relay through open rings!\n" +
			"• Golden Courtyards: Recursive rooms inside a block! Enter through golden gates, push crates across doors, or stand at brass wall arrows (Cloudhaven) to drive the whole courtyard from inside — watch the live 3D PiP!\n" +
			"• Mirror Lozenge: Projects a symmetric reflection of the Water Crystal that extinguishes fires on contact."
		],
		[
			"Page 3/3 · Bombs, Ice Slides & PC / Gamepad Controls",
			"• Bombs & Cracked Rocks: Push a bomb into cracked basalt to shatter all cracked rocks in a 3×3 blast.\n" +
			"• Ice Tiles: You walk normally, while pushed blocks glide straight across ice until hitting an obstacle or leaving ice (1 move total).\n\n" +
			"[KB + Mouse] WASD/Arrows Move · Q/E Turn Moon · RMB Drag Free Look · Wheel Zoom · Z Undo · R Reset · H Hint · L Atlas\n" +
			"[Gamepad] L-Stick/D-Pad Move · LB/RB Turn Moon · R-Stick Free Look · LT/RT Zoom · B Undo · X Reset · Y Hint · View Atlas"
		]
	]

	var pages: Array[Array] = pages_en if GameData.is_en() else pages_zh
	var cur_p: Array = pages[_help_page % 3]
	_add_title(GameData.loc("玩法与操作指南", "Guide & Controls"), String(cur_p[0]))

	var box: PanelContainer = PanelContainer.new()
	box.add_theme_stylebox_override("panel", UITheme.make_panel_style("dark", 14.0, 12.0))
	content_vb.add_child(box)

	var body: Label = Label.new()
	body.text = String(cur_p[1])
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 12)
	box.add_child(body)

	var nav_hb: HBoxContainer = HBoxContainer.new()
	nav_hb.add_theme_constant_override("separation", 12)
	content_vb.add_child(nav_hb)

	var b_next: Button = Button.new()
	b_next.text = GameData.loc("下一页 (%d/3)" % [(_help_page + 1) % 3 + 1], "Next Page (%d/3)" % [(_help_page + 1) % 3 + 1])
	b_next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_next.custom_minimum_size = Vector2(0, 44)
	UITheme.style_primary_button(b_next)
	b_next.pressed.connect(func() -> void:
		AudioManager.play_sfx("menu")
		_help_page = (_help_page + 1) % 3
		_rebuild()
	)
	nav_hb.add_child(b_next)
	_focus_buttons.append(b_next)

	var b_close: Button = Button.new()
	b_close.text = GameData.loc("返回解谜", "Close")
	b_close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_close.custom_minimum_size = Vector2(0, 44)
	b_close.pressed.connect(func() -> void:
		AudioManager.play_sfx("menu")
		action_triggered.emit("close")
	)
	nav_hb.add_child(b_close)
	_focus_buttons.append(b_close)


func _build_victory() -> void:
	card.custom_minimum_size = Vector2(490, 0)
	var is_last: bool = (_level_idx >= GameData.levels.size() - 1)
	var stars: int = int(_win_data.get("stars", 3))
	var steps: int = int(_win_data.get("steps", 0))
	var best: int = int(_win_data.get("best", steps))
	var improved: bool = bool(_win_data.get("improved", false))
	var homecoming: bool = bool(_win_data.get("homecoming", false))

	var title_txt: String = GameData.loc("全部通关！", "All 80 Stages Clear!") if is_last else GameData.loc("关卡完成！", "Stage Clear!")
	_add_title(title_txt, "%02d · %s" % [_level_idx + 1, GameData.level_name(_level_idx)])

	var star_lbl: Label = Label.new()
	star_lbl.text = "★ ★ ★" if stars == 3 else ("★ ★ ☆" if stars == 2 else "★ ☆ ☆")
	star_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	star_lbl.add_theme_font_size_override("font_size", 36)
	star_lbl.add_theme_color_override("font_color", Color("#ffd866"))
	content_vb.add_child(star_lbl)

	var par: Vector2i = GameData.par_thresholds(_level_idx)
	var rec_txt: String = GameData.loc("新纪录！", "New Best!") if improved else (GameData.loc("最佳 %d 步" % best, "Best %d" % best))
	var stat_lbl: Label = Label.new()
	stat_lbl.text = GameData.loc("本次 %d 步  ·  %s  ·  三星标准 ≤ %d 步" % [steps, rec_txt, par.x], "%d Moves  ·  %s  ·  3★ Par ≤ %d" % [steps, rec_txt, par.x])
	stat_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stat_lbl.add_theme_font_size_override("font_size", 12)
	stat_lbl.add_theme_color_override("font_color", Color("#d8e6ff"))
	content_vb.add_child(stat_lbl)

	if homecoming:
		var isl_i: int = int(_level_idx / 8)
		var hc_lbl: Label = Label.new()
		hc_lbl.text = GameData.loc("✦ %s 全部净化！守护灵「%s」归来 ✦" % [GameData.island_name(isl_i), GameData.island_resident(isl_i)], "✦ %s Restored! Guardian \"%s\" Returned ✦" % [GameData.island_name(isl_i), GameData.island_resident(isl_i)])
		hc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hc_lbl.add_theme_font_override("font", UITheme.get_font(true))
		hc_lbl.add_theme_font_size_override("font_size", 15)
		hc_lbl.add_theme_color_override("font_color", Color("#8ffce3"))
		content_vb.add_child(hc_lbl)

	if not is_last:
		_add_btn(GameData.loc("下一关  [%s]" % InputGlyphs.glyph("confirm"), "Next Stage  [%s]" % InputGlyphs.glyph("confirm")), "next", true)
	else:
		_add_btn(GameData.loc("回到群岛航海图", "Return to Archipelago"), "levels", true)

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	content_vb.add_child(row)

	for pair in [
		[GameData.loc("重玩优化步数", "Retry"), "reset"],
		[GameData.loc("撤销最后一步", "Undo"), "undo"],
		[GameData.loc("群岛选关", "Atlas"), "levels"]
	]:
		var b: Button = Button.new()
		b.text = String(pair[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 40)
		var act: String = String(pair[1])
		b.pressed.connect(func() -> void:
			AudioManager.play_sfx("menu")
			action_triggered.emit(act)
		)
		row.add_child(b)
		_focus_buttons.append(b)
