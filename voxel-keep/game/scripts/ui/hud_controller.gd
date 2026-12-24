class_name HudController
extends CanvasLayer

const UI = preload("res://scripts/ui/keep_ui.gd")
var world_camera: Camera3D
var menus: KeepMenus
var _play: Control
var _hearts: Array[TextureRect] = []
var _relics: Label
var _floor: Label
var _timer: Label
var _score: Label
var _combo: Panel
var _combo_text: Label
var _chain: Control
var _dash: Control
var _boons: Control
var _lang: Button
var _boss: Panel
var _boss_label: Label
var _boss_value: Label
var _health: Control
var _banner: Panel
var _message: Label
var _remaining: float = 0.0
var _notice_key: String = ""
var _notice_args: Array = []
var _notice_color: Color
var _floats: Control
var _guide: Panel
var _tip: Label
var _step: String = ""
var _shield: bool = false
var _lesson: LessonStrip
var _mission: Panel
var _objective: Label
var _points_panel: Panel
var _goal_time: float = 0.0


func _ready() -> void:
	layer = 10
	var pixel_font: FontFile = UI.FONT
	pixel_font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	pixel_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	pixel_font.hinting = TextServer.HINTING_NONE
	pixel_font.allow_system_fallback = false
	pixel_font.fallbacks = [UI.extra_letters()]
	_play = Control.new()
	_play.name = "Battle"
	_play.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play.size = Vector2(1280, 720)
	add_child(_play)
	_floats = Control.new()
	_floats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play.add_child(_floats)
	_build_hud()
	_lesson = LessonStrip.new()
	_play.add_child(_lesson)
	menus = KeepMenus.new()
	menus.name = "Menus"
	add_child(menus)
	_lang = UI.button(self, Rect2(1160, 22, 98, 46), "", Loc.toggle_language, 18)
	_lang.name = "LanguageToggleButton"
	get_viewport().size_changed.connect(_fit_hud)
	_fit_hud()
	_bind()
	_language(Loc.current_lang)
	_phase(GameState.phase)


func _fit_hud() -> void:
	# Keep authored menu coordinates, including button hit regions, in one
	# centered canvas. World-space popups compensate for the same origin.
	offset = ((get_viewport().get_visible_rect().size - _play.size) * 0.5).floor()
	menus.fit_background()


func _gauge(parent: Node, rect: Rect2, style: String) -> Control:
	var base := UI.panel(parent, rect, "gauge")
	var crop := Control.new()
	crop.clip_contents = true
	crop.size = rect.size
	crop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	base.add_child(crop)
	UI.panel(crop, Rect2(Vector2.ZERO, rect.size), style)
	return crop


func _build_hud() -> void:
	var life := UI.panel(_play, Rect2(22, 22, 280, 86))
	for i in range(8):
		_hearts.append(UI.image(life, Rect2(15 + 31 * i, 10, 30, 30), "icon_heart_empty"))
	UI.image(life, Rect2(16, 48, 24, 24), "icon_dash")
	_dash = _gauge(life, Rect2(48, 54, 211, 12), "stamina")
	_boost_strip()
	var stage := UI.panel(_play, Rect2(475, 22, 330, 52))
	_floor = UI.text(stage, Rect2(4, 0, 216, 50), "", 18)
	UI.image(stage, Rect2(226, 10, 30, 30), "icon_relic")
	_relics = UI.text(stage, Rect2(258, 0, 62, 49), "", 24, UI.GOLD)
	var points := UI.panel(_play, Rect2(903, 22, 244, 46))
	_points_panel = points
	_mission = UI.panel(_play, Rect2(384, 77, 512, 42))
	_objective = UI.text(_mission, Rect2(0, 0, 512, 40), "", 18, UI.GOLD)
	UI.image(points, Rect2(13, 10, 24, 24), "icon_coin")
	_score = UI.text(points, Rect2(45, -1, 108, 46), "0", 24, UI.GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	_timer = UI.text(points, Rect2(145, -1, 82, 46), "00:00", 24, UI.MUTED)
	_combo = UI.panel(_play, Rect2(1070, 81, 184, 64), "ember")
	_combo_text = UI.text(_combo, Rect2(0, 0, 184, 40), "", 24, UI.GOLD)
	_chain = _gauge(_combo, Rect2(18, 40, 148, 12), "chain")
	_combo.hide()
	_boss = UI.panel(_play, Rect2(905, 81, 353, 69), "ember")
	_boss_label = UI.text(_boss, Rect2(15, 5, 248, 32), "", 18, UI.GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	_boss_value = UI.text(_boss, Rect2(260, 5, 78, 32), "", 18, UI.PAPER, HORIZONTAL_ALIGNMENT_RIGHT)
	_health = _gauge(_boss, Rect2(15, 40, 323, 14), "life")
	_banner = UI.panel(_play, Rect2(340, 634, 600, 56))
	_message = UI.text(_banner, Rect2(0, 0, 600, 52), "", 20, UI.JADE)
	_message.clip_text = true
	_banner.hide()
	_guide = UI.panel(_play, Rect2(290, 640, 700, 52))
	_tip = UI.text(_guide, Rect2(0, 0, 700, 48), "", 20, UI.JADE)
	_tip.clip_text = true


func _guide_changed(key: String) -> void:
	_step = key
	if key.is_empty():
		return
	var rewind: String = "LT" if GameState.using_gamepad else "Q"
	var gate: String = "RT" if GameState.using_gamepad else "E"
	var args: Array = []
	match key:
		"trace_ready", "seek_1", "seek_2", "seek_3":
			args = [rewind]
		"use_gate", "return_gate", "lure", "close_garden":
			args = [gate]
		"free_trace", "teach_garden":
			args = [rewind, gate]
		"gate_again":
			args = [gate, rewind]
	var message: String = Loc.t(key, args)
	var width: float = ceilf(UI.FONT.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x) + 54
	_guide.size.x = width
	_guide.position.x = floorf(640.0 - width * 0.5)
	_tip.size.x = width
	_tip.text = message
	_tip.add_theme_color_override("font_color", UI.GOLD if key in ["trace_ready", "use_gate", "go_north"] else UI.JADE)


func _boost_strip() -> void:
	_boons = Control.new()
	_boons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boons.position = Vector2(22, 120)
	_play.add_child(_boons)


func _bind() -> void:
	GameState.trace_changed.connect(_guide_changed)
	GameState.hp_changed.connect(_hp)
	GameState.relics_changed.connect(_pickup)
	GameState.score_changed.connect(_points)
	GameState.dash_cooldown_changed.connect(_charge)
	GameState.combo_changed.connect(_chain_time)
	GameState.floor_changed.connect(_on_floor_changed)
	GameState.blessings_changed.connect(_blessings)
	GameState.boss_hp_changed.connect(_boss_hp)
	GameState.banner_message.connect(_notice)
	GameState.floating_text_requested.connect(_float_text)
	GameState.phase_changed.connect(_phase)
	GameState.input_device_changed.connect(_device)
	Loc.language_changed.connect(_language)


func _hp(hp: int, capacity: int) -> void:
	for i in range(_hearts.size()):
		_hearts[i].visible = i < capacity
		_hearts[i].texture = load(UI.UI + ("icon_heart_full.png" if i < hp else "icon_heart_empty.png")) as Texture2D
		_hearts[i].position.x = 16 + roundf(218.0 * i / maxi(capacity - 1, 1))


func _pickup(count: int, total: int) -> void:
	_relics.text = "%d/%d" % [count, total]
	_relics.add_theme_color_override("font_color", UI.JADE if count == total else UI.GOLD)


func _points(value: int) -> void:
	_score.text = str(value)


func _on_floor_changed(level: int, total: int) -> void:
	_goal_time = 6.0
	_step = ""
	_level(level, total)


func _level(level: int, _total: int) -> void:
	_floor.text = Loc.t("floor_%d_name" % level) if GameState.route_id == "" else "%02d   %s" % [level, Loc.t("route_" + GameState.route_id)]
	if GameState.tutorial:
		_floor.text = Loc.t("lesson_%d" % level)
	_objective.text = Loc.t("boss_goal" if level == GameState.total_floors else "lesson_goal")
	if GameState.boss_hp == 0:
		_shield = level == GameState.total_floors
	_boss_name()


func _boss_name() -> void:
	_boss_label.text = Loc.t("boss_name") + ("   [" + Loc.t("seal") + "]" if _shield else "")


func _charge(ratio: float) -> void:
	_dash.size.x = roundf(211.0 * ratio)


func _chain_time(count: int, ratio: float) -> void:
	_combo.visible = count > 1 and ratio > 0
	_combo_text.text = Loc.t("combo_fmt", [count])
	_chain.size.x = roundf(148 * ratio)


func _blessings(ids: Array[String]) -> void:
	for old in _boons.get_children():
		old.queue_free()
	for i in range(ids.size()):
		var p := UI.panel(_boons, Rect2(i * 54, 0, 48, 48))
		UI.image(p, Rect2(5, 4, 38, 38), str(BalanceDB.get_blessing(ids[i])["icon"]))


func _boss_hp(on: bool, hp: int, capacity: int) -> void:
	_boss.visible = on
	_combo.position.y = 161 if on else 81
	_health.size.x = roundf(323.0 * float(hp) / maxi(1, capacity))
	_boss_value.text = "%d / %d" % [hp, capacity]


func _phase(phase: int) -> void:
	_play.visible = phase == GameState.Phase.PLAYING
	_lesson.visible = GameState.tutorial
	_points_panel.visible = not GameState.tutorial
	_guide.visible = not GameState.tutorial and _step != ""
	_banner.hide()
	_remaining = 0.0
	_mission.visible = _play.visible
	if not _play.visible:
		for item in _floats.get_children():
			item.queue_free()


func _language(_lang_name: String) -> void:
	_device(GameState.using_gamepad)
	_level(GameState.current_floor, GameState.total_floors)
	_boss_name()
	if _remaining > 0:
		var time_left: float = _remaining
		_notice(_notice_key, _notice_args, _notice_color)
		_remaining = time_left


func _device(pad: bool) -> void:
	_lesson.refresh()
	_guide_changed(_step)
	_lang.text = Loc.t("lang_btn") + ("  [Y]" if pad else "  [L]")


func _notice(key: String, args: Array, color: Color) -> void:
	if key == "shattered":
		_shield = false
		_boss_name()
	if GameState.tutorial and key in ["frozen", "bloom", "banner_blessing_picked", "banner_shrine_need_boss", "banner_boss_defeated", "shattered"]:
		return
	if not _play.visible or key in ["banner_floor_start", "banner_boss_floor", "banner_shrine_unlocked", "banner_lang_switched", "banner_seed_rolled", "banner_relic_found"]:
		return
	_notice_key = key
	_notice_args = args.duplicate()
	_notice_color = color
	var msg: String = Loc.t(key, _notice_args)
	var width: int = ceili(UI.FONT.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x) + 64
	_banner.size.x = width
	_banner.position.x = floorf(640.0 - width * 0.5)
	_message.text = msg
	_message.size.x = width
	_message.add_theme_color_override("font_color", color.lerp(UI.PAPER, 0.27))
	_guide.hide()
	_remaining = 1.65
	_banner.show()


func _float_text(pos: Vector3, content: String, tint: Color, big: bool) -> void:
	if not is_instance_valid(world_camera) or not _play.visible or world_camera.is_position_behind(pos):
		return
	var uv: Vector2 = world_camera.unproject_position(pos) / Vector2(world_camera.get_viewport().size)
	var px: int = 24 if big else 18
	var width: float = ceilf(UI.FONT.get_string_size(content, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x) + 14.0
	var at: Vector2 = (uv * get_viewport().get_visible_rect().size - offset - Vector2(width * 0.5, 32)).round()
	at.x = clampf(at.x, 10, 1270 - width)
	var ceiling: float = 168.0 if _boss.visible else (122.0 if _mission.visible else 91.0)
	var bottom: float = 548.0 if GameState.tutorial else 591.0
	at.y = clampf(at.y, ceiling, bottom)
	# Popups share a moving camera. Choose a free lane when a parry, a pickup
	# and a hit all land together. Keep lines out of the boss bar and prompts.
	var origin: Vector2 = at
	for displacement: Vector2 in [Vector2.ZERO, Vector2(-124, 0), Vector2(124, 0), Vector2(0, -68), Vector2(-138, 56), Vector2(138, 56)]:
		var candidate: Vector2 = origin + displacement
		if candidate.x < 8 or candidate.x + width > 1272 or candidate.y > bottom or candidate.y < ceiling:
			continue
		var occupied: bool = false
		for old: Control in _floats.get_children():
			if not old.is_queued_for_deletion() and old.modulate.a > 0.2 and old.get_rect().grow(9).intersects(Rect2(candidate, Vector2(width, 50))):
				occupied = true
				break
		if not occupied:
			at = candidate
			break
	var label := UI.text(_floats, Rect2(at, Vector2(width, 36)), content, px, tint)
	label.add_theme_color_override("font_outline_color", UI.INK)
	label.add_theme_constant_override("outline_size", 4)
	var tween: Tween = label.create_tween()
	tween.tween_property(label, "position:y", maxf(ceiling, at.y - 50), 0.74).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.36).set_delay(0.38)
	tween.tween_callback(label.queue_free)


func _process(delta: float) -> void:
	if not _play.visible:
		return
	_guide.visible = not GameState.tutorial and _remaining <= 0.0 and _step != ""
	_goal_time = maxf(0.0, _goal_time - delta)
	_mission.visible = GameState.tutorial or _goal_time > 0.0
	var secs := int(GameState.elapsed_time)
	_timer.text = Loc.t("time_fmt", [secs / 60, secs % 60])
	if _remaining > 0.0:
		_remaining = maxf(0.0, _remaining - delta)
		_banner.modulate.a = minf(1.0, _remaining * 4)
		_banner.position.y = roundf((525 if GameState.tutorial else 633) + maxf(0.0, _remaining - 1.45) * 80)
		_banner.visible = _remaining > 0.0


func move_draft_cursor(by: int) -> void:
	menus.move(by)


func confirm_draft_cursor() -> void:
	menus.confirm()
