class_name KeepMenus
extends Control

const UI = preload("res://scripts/ui/keep_ui.gd")
const PHASE := GameState.Phase
var title: KeepTitle
var page: String = ""
var cursor: int = 0
var buttons: Array[Button] = []
var _body: Control
var _shade: ColorRect
var _entry: LineEdit
var _seed: Label
var _stick_wait: float = 0.0
var _vertical: bool = false
var _draft: bool = false
var _portrait: TextureRect
var _frames: Array[Texture2D] = []
var _elapsed: float = 0.0


func _ready() -> void:
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	title = KeepTitle.new()
	title.name = "SkyKeep"
	for i in range(6):
		_frames.append(load(UI.UI + "knight_%d.png" % i) as Texture2D)
	add_child(title)
	GameState.seed_changed.connect(_show_seed)
	GameState.draft_opened.connect(_show_cards)
	GameState.phase_changed.connect(_phase)
	GameState.input_device_changed.connect(_input_device)
	Loc.language_changed.connect(_language)
	_phase(GameState.phase)


func _input_device(_pad: bool) -> void:
	if page == "help" or _draft:
		_rebuild()


func _language(_lang: String) -> void:
	title.refresh()
	var old: String = _entry.text if is_instance_valid(_entry) else ""
	_rebuild()
	if is_instance_valid(_entry):
		_entry.text = old


func _phase(_state: int) -> void:
	cursor = 0
	page = ""
	_rebuild()


func _show_seed(value: String) -> void:
	if is_instance_valid(_seed):
		_seed.text = Loc.t("seed_label") + "   " + value
	if is_instance_valid(_entry):
		_entry.text = value


func fit_background() -> void:
	title.queue_redraw()
	if is_instance_valid(_shade):
		_shade.position = -((get_viewport_rect().size - size) * 0.5).floor()
		_shade.size = get_viewport_rect().size


func _rebuild() -> void:
	_shade = null
	if is_instance_valid(_body):
		remove_child(_body)
		_body.queue_free()
		_body = null
	_portrait = null
	_entry = null
	_seed = null
	buttons.clear()
	_vertical = false
	_draft = GameState.phase == PHASE.BLESSING_DRAFT
	visible = GameState.phase != PHASE.PLAYING
	title.visible = GameState.phase == PHASE.TITLE
	if not visible:
		return
	_body = Control.new()
	_body.size = size
	_body.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_body)
	if not title.visible or page != "":
		_shade = ColorRect.new()
		_shade.color = Color("#030a1b99") if GameState.phase != PHASE.VICTORY else Color("#050c243b")
		_body.add_child(_shade)
		fit_background()
	if page == "seed":
		_seed_page()
	elif page == "help":
		_help()
	elif title.visible:
		_home()
	elif _draft:
		_cards()
	elif GameState.phase == PHASE.PAUSED:
		_pause()
	elif GameState.tutorial:
		_graduation()
	else:
		_result(GameState.phase == PHASE.VICTORY)
	_select(cursor)


func _add(parent: Node, box: Rect2, key: String, action: Callable) -> Button:
	var b := UI.button(parent, box, Loc.t(key), action)
	if key != "":
		b.name = key.to_pascal_case()
	b.gui_input.connect(_hover.bind(buttons.size()))
	buttons.append(b)
	return b


func _hover(event: InputEvent, index: int) -> void:
	# Opening a menu under a stationary pointer must not change the default
	# keyboard or controller selection.
	if event is InputEventMouseMotion and not GameState.auto_test_mode and cursor != index and (event as InputEventMouseMotion).relative.length_squared() > 0.0:
		_select(index)


func _select(index: int) -> void:
	if buttons.is_empty():
		return
	cursor = posmod(index, buttons.size())
	if title.visible and page == "":
		title.select(cursor)
		for i in range(buttons.size()):
			var focus: bool = i == cursor
			var style := UI.frame("selection")
			if not focus:
				style.modulate_color = Color.TRANSPARENT
			for state in ["normal", "pressed", "hover"]:
				buttons[i].add_theme_stylebox_override(state, style)
			for field in ["font_color", "font_hover_color", "font_pressed_color"]:
				buttons[i].add_theme_color_override(field, Color("#ffe298") if focus else Color("#f2ccbb"))
		return
	for i in range(buttons.size()):
		UI.highlight(buttons[i], i == cursor, _draft)


func _home() -> void:
	_vertical = true
	var keys: Array[String] = ["btn_tutorial", "btn_start", "seed_label", "help", "quit"]
	var actions: Array[Callable] = [GameState.begin_run.bind(true), _start, _open.bind("seed"), _open.bind("help"), _exit]
	for i in range(keys.size()):
		var b := _add(_body, Rect2(98, 262 + i * 53, 356, 52), keys[i], actions[i])
		b.add_theme_font_size_override("font_size", 36 if Loc.current_lang == "zh" else 28)
	_seed = UI.text(_body, Rect2(67, 557, 418, 46), "", 18, Color("#f1bc87"))
	_show_seed(GameState.run_seed_text)
	# A release arriving when macOS switches to full screen is not a click.
	# Require a press and release on the castle, just like a menu button.
	var gate := Button.new()
	gate.name = "EnterKeep"
	gate.position = Vector2(600, 122)
	gate.size = Vector2(550, 476)
	gate.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	gate.focus_mode = Control.FOCUS_NONE
	gate.self_modulate = Color.TRANSPARENT
	gate.pressed.connect(_start)
	_body.add_child(gate)


func _open(kind: String) -> void:
	cursor = 0
	page = kind
	_rebuild()


func _close() -> void:
	cursor = 2 if page == "seed" or not title.visible else 3
	page = ""
	_rebuild()


func _seed_page() -> void:
	var p := UI.panel(_body, Rect2(344, 200, 592, 320), "dialog")
	UI.text(p, Rect2(0, 27, 592, 53), Loc.t("seed_label"), 36)
	UI.text(p, Rect2(0, 85, 592, 35), Loc.t("seed_note"), 18, UI.MUTED)
	_entry = LineEdit.new()
	_entry.name = "SeedInput"
	_entry.position = Vector2(40, 134)
	_entry.size = Vector2(512, 52)
	_entry.text = GameState.run_seed_text
	_entry.max_length = 16
	_entry.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_entry.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_entry.add_theme_font_override("font", UI.FONT)
	_entry.add_theme_font_size_override("font_size", 24)
	_entry.add_theme_color_override("font_color", UI.GOLD)
	_entry.add_theme_stylebox_override("normal", UI.frame("slate", 10, 4))
	_entry.add_theme_stylebox_override("focus", UI.frame("focus", 10, 4))
	_entry.text_submitted.connect(_save_seed)
	p.add_child(_entry)
	_add(p, Rect2(40, 224, 160, 56), "apply", _apply)
	_add(p, Rect2(216, 224, 160, 56), "btn_roll_seed", _random_preview)
	_add(p, Rect2(392, 224, 160, 56), "back", _close)


func _apply() -> void:
	_save_seed(_entry.text)


func _save_seed(s: String) -> void:
	GameState.set_run_seed(s)
	cursor = 1
	page = ""
	_rebuild()


func _random_preview() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_entry.text = "KEEP-%04d" % rng.randi_range(1000, 9999)
	_entry.release_focus()
	_select(0)


func _help() -> void:
	var p := UI.panel(_body, Rect2(320, 32, 640, 656), "dialog")
	_portrait = UI.image(p, Rect2(39, 11, 96, 80), "knight_0")
	UI.text(p, Rect2(0, 24, 640, 60), Loc.t("help"), 36)
	UI.text(p, Rect2(0, 86, 640, 90), Loc.t("quest", [GameState.relics_required]), 18, UI.GOLD)
	var keys: Array[String] = ["rewind_ctl", "gate_ctl", "walk", "jump", "dash_label", "slash", "pause_key", "retry", "language"]
	var binds: Array[String] = ["Q", "E", "WASD", "Space", "Shift / K", Loc.t("atk_key"), "Esc", "R", "L"]
	if GameState.using_gamepad:
		binds = ["LT", "RT", "Stick / D-pad", "A", "B / LB", "X / RB", "Start", "Select", "Y"]
	for i in range(keys.size()):
		var y: int = 181 + 38 * i
		UI.text(p, Rect2(54, y, 280, 36), Loc.t(keys[i]), 24, UI.PAPER, HORIZONTAL_ALIGNMENT_LEFT)
		UI.text(p, Rect2(335, y, 248, 36), binds[i], 24, UI.JADE, HORIZONTAL_ALIGNMENT_RIGHT)
	_add(p, Rect2(54, 570, 530, 56), "back", _close)


func _pause() -> void:
	_vertical = true
	if GameState.tutorial:
		var dialog := UI.panel(_body, Rect2(390, 93, 500, 534), "dialog")
		UI.text(dialog, Rect2(0, 25, 500, 54), Loc.t("btn_tutorial"), 36)
		UI.text(dialog, Rect2(0, 80, 500, 36), Loc.t("lesson_%d" % GameState.current_floor), 20, UI.JADE)
		var items: Array[String] = ["continue_lesson", "retry_lesson", "help", "skip_lesson", "home"]
		var choices: Array[Callable] = [GameState.toggle_pause, GameState.request_restart, _open.bind("help"), _start, _return_home]
		for i in range(items.size()):
			_add(dialog, Rect2(40, 136 + i * 66, 420, 54), items[i], choices[i])
		UI.text(dialog, Rect2(0, 466, 500, 40), Loc.t("safe_practice"), 18, UI.MUTED)
		return
	var p := UI.panel(_body, Rect2(390, 130, 500, 460), "dialog")
	UI.text(p, Rect2(0, 28, 500, 52), Loc.t("paused_title"), 36)
	UI.text(p, Rect2(0, 84, 500, 32), Loc.t("floor_%d_name" % GameState.current_floor), 18, UI.JADE)
	var keys: Array[String] = ["resume", "retry", "help", "home"]
	var actions: Array[Callable] = [GameState.toggle_pause, _start, _open.bind("help"), _return_home]
	for i in range(4):
		_add(p, Rect2(40, 139 + i * 65, 420, 52), keys[i], actions[i])
	UI.text(p, Rect2(0, 401, 500, 32), GameState.run_seed_text, 18, UI.MUTED)


func _graduation() -> void:
	var p := UI.panel(_body, Rect2(239, 190, 802, 340), "dialog")
	UI.text(p, Rect2(0, 32, 802, 54), Loc.t("trained"), 36, UI.GOLD)
	UI.text(p, Rect2(20, 107, 762, 94), Loc.t("mission"), 24)
	_add(p, Rect2(40, 244, 230, 56), "btn_start", _start)
	_add(p, Rect2(286, 244, 230, 56), "btn_tutorial", GameState.begin_run.bind(true))
	_add(p, Rect2(532, 244, 230, 56), "home", _return_home)


func _result(won: bool) -> void:
	var p := UI.panel(_body, Rect2(251, 328 if won else 188, 778, 352), "dialog" if won else "ember")
	UI.text(p, Rect2(0, 20, 778, 61), Loc.t("victory_title" if won else "gameover_title"), 42, UI.PAPER)
	var rank: String = BalanceDB.compute_rank(GameState.score)
	var ribbon: String = Loc.t("rank_" + rank) if won else Loc.t("floor_%d_name" % GameState.current_floor)
	UI.text(p, Rect2(0, 82, 778, 38), "◆   " + ribbon + "   ◆", 24, UI.GOLD)
	var stats: Array[String] = ["score", "combo", "kills", "rewind_stat", "cross_stat", "time"]
	var values: Array[String] = [str(GameState.score), "x%d" % GameState.max_combo_reached, str(GameState.slimes_defeated),
		str(GameState.rewinds), str(GameState.crossings), "%.1fs" % GameState.elapsed_time]
	for i in range(6):
		UI.text(p, Rect2(41 + i * 116, 136, 116, 32), Loc.t(stats[i]), 18, UI.MUTED)
		UI.text(p, Rect2(41 + i * 116, 171, 116, 39), values[i], 24, UI.JADE)
	UI.text(p, Rect2(0, 216, 778, 32), Loc.t("seed_label") + "   " + GameState.run_seed_text, 18, UI.MUTED)
	_add(p, Rect2(48, 269, 216, 54), "retry", _start)
	_add(p, Rect2(281, 269, 216, 54), "new_run", GameState.request_restart.bind(true))
	_add(p, Rect2(514, 269, 216, 54), "home", _return_home)


func _show_cards(_choices: Array[String]) -> void:
	# The phase signal follows creation of the offer. Also accept direct offer updates.
	if _draft and buttons.size() != GameState.offered_blessings.size():
		_rebuild()


func _cards() -> void:
	var p := UI.panel(_body, Rect2(110, 78, 1060, 564), "dialog")
	UI.text(p, Rect2(0, 28, 1060, 54), Loc.t("draft_title", [GameState.current_floor]), 36)
	for i in range(GameState.offered_blessings.size()):
		var id: String = GameState.offered_blessings[i]
		var card := _add(p, Rect2(38 + 334 * i, 102, 316, 370), "", GameState.choose_blessing.bind(i))
		UI.text(card, Rect2(0, 21, 316, 28), "0%d" % (i + 1), 18, UI.JADE)
		var icon_key: String = str(BalanceDB.get_blessing(id)["icon"])
		UI.image(card, Rect2(92, 25, 132, 132), "halo").modulate = Color(0.15, 0.73, 0.81, 0.34)
		UI.image(card, Rect2(118, 54, 80, 80), icon_key)
		UI.text(card, Rect2(0, 148, 316, 42), Loc.t("bls_%s_name" % id), 24, UI.GOLD)
		var desc := UI.text(card, Rect2(14, 196, 288, 92), Loc.t("bls_%s_desc" % id), 18)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var route: String = GameState.offered_routes[i]
		var cfg: Dictionary = BalanceDB.data.routes[route] as Dictionary
		var args: Array = []
		var tint := UI.JADE
		match route:
			"spring":
				args = [int(cfg.rewind_heal)]
			"bridge":
				args = [int(cfg.echo_bonus)]
				tint = Color("#84cdff")
			"forge":
				args = [int(cfg.extra_traps), roundi((float(cfg.score_mult) - 1.0) * 100.0)]
				tint = Color("#ffad7e")
		UI.text(card, Rect2(8, 274, 300, 35), "◆  " + Loc.t("route_" + route) + "  ◆", 18, tint)
		var effect := UI.text(card, Rect2(15, 308, 286, 49), Loc.t("perk_" + route, args), 18, UI.PAPER)
		effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var hint: String = Loc.t("draft_hint_pad" if GameState.using_gamepad else "draft_hint_kb")
	if GameState.tutorial:
		hint = Loc.t("lesson_cards") + "    " + hint
	UI.text(p, Rect2(0, 492, 1060, 40), hint, 18, UI.MUTED).name = "DraftHint"


func _start() -> void:
	GameState.begin_run(false)


func _return_home() -> void:
	GameState.set_phase(PHASE.TITLE)


func _exit() -> void:
	get_tree().quit()


func _process(delta: float) -> void:
	_stick_wait = maxf(0, _stick_wait - delta)
	if is_instance_valid(_portrait):
		_elapsed += delta
		_portrait.texture = _frames[int(_elapsed * 5) % 6]


func confirm() -> void:
	if cursor < buttons.size() and is_visible_in_tree():
		buttons[cursor].pressed.emit()


func move(by: int) -> void:
	if _draft:
		_select(cursor + by)


func handle(event: InputEvent) -> bool:
	if not visible:
		return false
	if page != "" and (event.is_action_pressed("pause") or event.is_action_pressed("dash")):
		if is_instance_valid(_entry) and _entry.has_focus() and not event.is_action_pressed("pause"):
			return false
		_close()
		return true
	if is_instance_valid(_entry) and _entry.has_focus():
		return false
	var kc: Key = (event as InputEventKey).physical_keycode if event is InputEventKey and event.is_pressed() else KEY_NONE
	if _draft and kc in [KEY_1, KEY_2, KEY_3]:
		GameState.choose_blessing(kc - KEY_1)
		return true
	if event.is_action_pressed("confirm"):
		confirm()
		return true
	if page == "" and title.visible and (event.is_action_pressed("new_seed") or (event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index in [9, 10] and event.is_pressed())):
		GameState.roll_random_seed()
		return true
	if page == "" and GameState.phase in [PHASE.GAME_OVER, PHASE.VICTORY] and (event.is_action_pressed("restart") or event.is_action_pressed("new_seed")):
		if GameState.tutorial:
			GameState.begin_run(not event.is_action_pressed("new_seed"))
		else:
			GameState.request_restart(event.is_action_pressed("new_seed"))
		return true
	var prev: bool = event.is_action_pressed("move_left") or (_vertical and event.is_action_pressed("move_up"))
	var next: bool = event.is_action_pressed("move_right") or (_vertical and event.is_action_pressed("move_down"))
	if prev or next:
		if not event is InputEventJoypadMotion or _stick_wait <= 0.0:
			_select(cursor + (-1 if prev else 1))
			_stick_wait = 0.21
		return true
	return page != ""
