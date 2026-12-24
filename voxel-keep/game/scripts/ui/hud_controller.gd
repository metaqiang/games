class_name HudController
extends CanvasLayer

const PIXEL_FONT_PATH := "res://assets/fonts/ark_pixel_12px_zh_cn.ttf"
const UI_DIR := "res://assets/ui/"

var world_camera: Camera3D

var _pixel_font: Font
var _hearts_box: HBoxContainer
var _tex_heart_full: Texture2D
var _tex_heart_empty: Texture2D
var _relic_label: Label
var _score_label: Label
var _floor_seed_label: Label
var _timer_label: Label
var _combo_panel: PanelContainer
var _combo_label: Label
var _combo_bar: ColorRect
var _dash_title_label: Label
var _dash_fill: ColorRect
var _blessings_strip: HBoxContainer
var _lang_btn: Button
var _controls_label: Label

var _boss_panel: PanelContainer
var _boss_name_label: Label
var _boss_hp_fill: ColorRect
var _boss_hp_text: Label

var _banner_panel: PanelContainer
var _banner_label: Label
var _banner_timer: float = 0.0
var _last_banner_key: String = ""
var _last_banner_args: Array = []
var _last_banner_color: Color = Color.WHITE

var _overlay_panel: PanelContainer
var _overlay_title: Label
var _overlay_rank: Label
var _overlay_subtitle: Label
var _seed_row: HBoxContainer
var _seed_lbl: Label
var _seed_input: LineEdit
var _roll_seed_btn: Button
var _start_btn: Button
var _overlay_hint: Label

# Roguelike 3-Pick-1 Blessing Draft UI
var _draft_panel: PanelContainer
var _draft_title: Label
var _draft_hint: Label
var _draft_cards: Array[Button] = []
var _draft_icons: Array[TextureRect] = []
var _draft_names: Array[Label] = []
var _draft_descs: Array[Label] = []
var _draft_selected_idx: int = 0

var _floating_layer: Control
var _floaters: Array[Dictionary] = []


func _ready() -> void:
	layer = 10
	_load_pixel_font_and_icons()
	_floating_layer = Control.new()
	_floating_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_floating_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_floating_layer)

	_build_hud()
	_build_boss_bar()
	_build_overlay()
	_build_draft_overlay()
	_connect_signals()
	_refresh_all()


func _load_pixel_font_and_icons() -> void:
	if ResourceLoader.exists(PIXEL_FONT_PATH):
		var res: Resource = load(PIXEL_FONT_PATH)
		if res is FontFile:
			var ff := res as FontFile
			ff.antialiasing = TextServer.FONT_ANTIALIASING_NONE
			ff.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
			ff.hinting = TextServer.HINTING_NONE
			_pixel_font = ff
	if _pixel_font == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["PingFang SC", "Hiragino Sans GB", "sans-serif"])
		sf.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		_pixel_font = sf

	_tex_heart_full = _load_tex("icon_heart_full.png")
	_tex_heart_empty = _load_tex("icon_heart_empty.png")


func _load_tex(fname: String) -> Texture2D:
	var path: String = UI_DIR + fname
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is Texture2D:
			return res as Texture2D
	return null


func _pixel_panel_style(tex_name: String, fallback_bg: Color, fallback_border: Color, pad_x: int = 12, pad_y: int = 8) -> StyleBox:
	var tex: Texture2D = _load_tex(tex_name)
	if tex != null:
		var st := StyleBoxTexture.new()
		st.texture = tex
		st.texture_margin_left = 6
		st.texture_margin_right = 6
		st.texture_margin_top = 6
		st.texture_margin_bottom = 6
		st.content_margin_left = pad_x
		st.content_margin_right = pad_x
		st.content_margin_top = pad_y
		st.content_margin_bottom = pad_y
		st.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		st.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		return st
	var sb := StyleBoxFlat.new()
	sb.bg_color = fallback_bg
	sb.border_color = fallback_border
	sb.border_width_left = 3
	sb.border_width_right = 3
	sb.border_width_top = 3
	sb.border_width_bottom = 3
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


func _build_hud() -> void:
	var top_bar := HBoxContainer.new()
	top_bar.name = "TopHudBar"
	top_bar.position = Vector2(16.0, 12.0)
	top_bar.size = Vector2(1248.0, 52.0)
	top_bar.add_theme_constant_override("separation", 10)
	add_child(top_bar)

	# 1. Pixel Hearts Chip
	var hp_panel := PanelContainer.new()
	hp_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hp_panel.add_theme_stylebox_override("panel", _pixel_panel_style("ui_panel_dark.png", Color(0.08, 0.10, 0.18, 0.9), Color(0.36, 0.42, 0.58), 10, 6))
	top_bar.add_child(hp_panel)
	_hearts_box = HBoxContainer.new()
	_hearts_box.add_theme_constant_override("separation", 4)
	hp_panel.add_child(_hearts_box)

	# 2. Pixel Relics Chip
	var relic_panel := PanelContainer.new()
	relic_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	relic_panel.add_theme_stylebox_override("panel", _pixel_panel_style("ui_panel_dark.png", Color(0.08, 0.10, 0.18, 0.9), Color(0.36, 0.42, 0.58), 10, 6))
	top_bar.add_child(relic_panel)
	var relic_row := HBoxContainer.new()
	relic_row.add_theme_constant_override("separation", 6)
	relic_panel.add_child(relic_row)
	_add_pixel_icon(relic_row, "icon_relic.png", 24)
	_relic_label = _make_pixel_label("0/3", 18, Color(1.0, 0.85, 0.34))
	relic_row.add_child(_relic_label)

	# 3. Floor & Seed Chip
	var fs_panel := PanelContainer.new()
	fs_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	fs_panel.add_theme_stylebox_override("panel", _pixel_panel_style("ui_panel_dark.png", Color(0.08, 0.10, 0.18, 0.9), Color(0.36, 0.42, 0.58), 10, 6))
	top_bar.add_child(fs_panel)
	var fs_row := HBoxContainer.new()
	fs_row.add_theme_constant_override("separation", 6)
	fs_panel.add_child(fs_row)
	_add_pixel_icon(fs_row, "icon_seed.png", 22)
	_floor_seed_label = _make_pixel_label("", 16, Color(0.75, 0.90, 1.0))
	fs_row.add_child(_floor_seed_label)

	# 4. Score & Time Chip
	var sc_panel := PanelContainer.new()
	sc_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sc_panel.add_theme_stylebox_override("panel", _pixel_panel_style("ui_panel_dark.png", Color(0.08, 0.10, 0.18, 0.9), Color(0.36, 0.42, 0.58), 10, 6))
	top_bar.add_child(sc_panel)
	var sc_row := HBoxContainer.new()
	sc_row.add_theme_constant_override("separation", 12)
	sc_panel.add_child(sc_row)
	_score_label = _make_pixel_label("", 16, Color(1.0, 0.90, 0.45))
	_timer_label = _make_pixel_label("00:00", 16, Color(0.86, 0.90, 0.98))
	sc_row.add_child(_score_label)
	sc_row.add_child(_timer_label)

	# 5. Pixel Dash Gauge
	var dash_box := PanelContainer.new()
	dash_box.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	dash_box.add_theme_stylebox_override("panel", _pixel_panel_style("ui_panel_dark.png", Color(0.08, 0.10, 0.18, 0.9), Color(0.35, 0.72, 0.95), 10, 5))
	top_bar.add_child(dash_box)
	var dash_row := HBoxContainer.new()
	dash_row.add_theme_constant_override("separation", 6)
	dash_box.add_child(dash_row)
	_add_pixel_icon(dash_row, "icon_dash.png", 22)
	var dash_vbox := VBoxContainer.new()
	dash_vbox.add_theme_constant_override("separation", 3)
	dash_row.add_child(dash_vbox)
	_dash_title_label = _make_pixel_label("冲刺", 12, Color(0.55, 0.92, 1.0))
	dash_vbox.add_child(_dash_title_label)
	var bar_bg := ColorRect.new()
	bar_bg.custom_minimum_size = Vector2(78.0, 10.0)
	bar_bg.color = Color(0.12, 0.16, 0.26)
	dash_vbox.add_child(bar_bg)
	_dash_fill = ColorRect.new()
	_dash_fill.position = Vector2.ZERO
	_dash_fill.size = Vector2(78.0, 10.0)
	_dash_fill.color = Color(0.28, 0.92, 1.0)
	bar_bg.add_child(_dash_fill)

	# 6. Dynamic Combo Multiplier Badge
	_combo_panel = PanelContainer.new()
	_combo_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_combo_panel.visible = false
	_combo_panel.add_theme_stylebox_override("panel", _pixel_panel_style("ui_panel_gold.png", Color(0.16, 0.10, 0.18, 0.92), Color(1.0, 0.72, 0.20), 10, 4))
	top_bar.add_child(_combo_panel)
	var cvbox := VBoxContainer.new()
	cvbox.add_theme_constant_override("separation", 2)
	_combo_panel.add_child(cvbox)
	_combo_label = _make_pixel_label("连击 x2", 16, Color(1.0, 0.88, 0.25))
	cvbox.add_child(_combo_label)
	var cbg := ColorRect.new()
	cbg.custom_minimum_size = Vector2(72.0, 6.0)
	cbg.color = Color(0.18, 0.14, 0.22)
	cvbox.add_child(cbg)
	_combo_bar = ColorRect.new()
	_combo_bar.size = Vector2(72.0, 6.0)
	_combo_bar.color = Color(1.0, 0.65, 0.18)
	cbg.add_child(_combo_bar)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(spacer)

	# 7. Interactive Pixel Language Button (ZH default <-> EN)
	_lang_btn = Button.new()
	_lang_btn.name = "LanguageToggleButton"
	_lang_btn.focus_mode = Control.FOCUS_NONE
	_lang_btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_lang_btn.add_theme_font_override("font", _pixel_font)
	_lang_btn.add_theme_font_size_override("font_size", 16)
	_lang_btn.add_theme_color_override("font_color", Color(1.0, 0.94, 0.62))
	_lang_btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 0.92))
	_lang_btn.add_theme_stylebox_override("normal", _pixel_panel_style("ui_btn_normal.png", Color(0.14, 0.17, 0.28, 0.94), Color(0.95, 0.76, 0.30), 12, 6))
	_lang_btn.add_theme_stylebox_override("hover", _pixel_panel_style("ui_btn_hover.png", Color(0.22, 0.26, 0.40, 0.96), Color(1.0, 0.88, 0.45), 12, 6))
	_lang_btn.add_theme_stylebox_override("pressed", _pixel_panel_style("ui_panel_dark.png", Color(0.08, 0.11, 0.20, 0.96), Color(0.45, 0.95, 0.85), 12, 6))
	_lang_btn.pressed.connect(_on_lang_btn_pressed)
	top_bar.add_child(_lang_btn)

	# Active Roguelike Blessings Strip (below top-left HP bar)
	_blessings_strip = HBoxContainer.new()
	_blessings_strip.position = Vector2(18.0, 72.0)
	_blessings_strip.add_theme_constant_override("separation", 8)
	add_child(_blessings_strip)

	# Bottom Pixel Controls Bar (dynamically reflects Keyboard OR Gamepad!)
	var bottom_panel := PanelContainer.new()
	bottom_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	bottom_panel.position = Vector2(16.0, 672.0)
	bottom_panel.add_theme_stylebox_override("panel", _pixel_panel_style("ui_panel_dark.png", Color(0.06, 0.08, 0.14, 0.86), Color(0.32, 0.38, 0.54), 12, 5))
	add_child(bottom_panel)
	_controls_label = _make_pixel_label("", 14, Color(0.86, 0.90, 0.98))
	bottom_panel.add_child(_controls_label)

	# Event Toast Banner (bottom-center above controls — zero Shrine sightline obstruction!)
	_banner_panel = PanelContainer.new()
	_banner_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_banner_panel.position = Vector2(230.0, 610.0)
	_banner_panel.size = Vector2(820.0, 46.0)
	_banner_panel.visible = false
	_banner_panel.add_theme_stylebox_override("panel", _pixel_panel_style("ui_panel_gold.png", Color(0.07, 0.09, 0.16, 0.92), Color(1.0, 0.78, 0.30), 14, 8))
	add_child(_banner_panel)
	_banner_label = _make_pixel_label("", 18, Color(1.0, 0.88, 0.40))
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner_panel.add_child(_banner_label)


func _build_boss_bar() -> void:
	_boss_panel = PanelContainer.new()
	_boss_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_boss_panel.position = Vector2(310.0, 74.0)
	_boss_panel.size = Vector2(660.0, 56.0)
	_boss_panel.visible = false
	_boss_panel.add_theme_stylebox_override("panel", _pixel_panel_style("ui_panel_gold.png", Color(0.14, 0.06, 0.10, 0.94), Color(1.0, 0.35, 0.24), 14, 6))
	add_child(_boss_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	_boss_panel.add_child(vbox)

	var head := HBoxContainer.new()
	vbox.add_child(head)
	_boss_name_label = _make_pixel_label("", 15, Color(1.0, 0.84, 0.36))
	_boss_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_boss_name_label)
	_boss_hp_text = _make_pixel_label("18 / 18", 15, Color(1.0, 0.45, 0.45))
	head.add_child(_boss_hp_text)

	var bg := ColorRect.new()
	bg.custom_minimum_size = Vector2(628.0, 14.0)
	bg.color = Color(0.16, 0.08, 0.12)
	vbox.add_child(bg)

	_boss_hp_fill = ColorRect.new()
	_boss_hp_fill.size = Vector2(628.0, 14.0)
	_boss_hp_fill.color = Color(0.95, 0.22, 0.26)
	bg.add_child(_boss_hp_fill)


func _build_overlay() -> void:
	_overlay_panel = PanelContainer.new()
	_overlay_panel.name = "PhaseOverlay"
	_overlay_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_overlay_panel.position = Vector2(215.0, 185.0)
	_overlay_panel.size = Vector2(850.0, 390.0)
	_overlay_panel.add_theme_stylebox_override("panel", _pixel_panel_style("ui_panel_gold.png", Color(0.07, 0.09, 0.17, 0.94), Color(1.0, 0.78, 0.30), 24, 18))
	add_child(_overlay_panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 14)
	_overlay_panel.add_child(vbox)

	_overlay_title = _make_pixel_label("", 36, Color(1.0, 0.86, 0.34))
	_overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_overlay_title)

	_overlay_rank = _make_pixel_label("", 24, Color(0.42, 1.0, 0.88))
	_overlay_rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_rank.visible = false
	vbox.add_child(_overlay_rank)

	_overlay_subtitle = _make_pixel_label("", 18, Color(0.90, 0.94, 1.0))
	_overlay_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_overlay_subtitle)

	# Title Screen Deterministic Seed Bar + Start Button
	_seed_row = HBoxContainer.new()
	_seed_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_seed_row.add_theme_constant_override("separation", 10)
	vbox.add_child(_seed_row)

	_seed_lbl = _make_pixel_label("地牢种子", 18, Color(0.75, 0.92, 1.0))
	_seed_row.add_child(_seed_lbl)

	_seed_input = LineEdit.new()
	_seed_input.text = GameState.run_seed_text
	_seed_input.max_length = 16
	_seed_input.custom_minimum_size = Vector2(170.0, 38.0)
	_seed_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_seed_input.add_theme_font_override("font", _pixel_font)
	_seed_input.add_theme_font_size_override("font_size", 18)
	_seed_input.add_theme_color_override("font_color", Color(1.0, 0.90, 0.42))
	_seed_input.add_theme_stylebox_override("normal", _pixel_panel_style("ui_panel_dark.png", Color(0.05, 0.07, 0.14, 0.96), Color(0.45, 0.65, 0.92), 8, 4))
	_seed_input.text_changed.connect(_on_seed_text_changed)
	_seed_row.add_child(_seed_input)

	_roll_seed_btn = _make_pixel_button("", 16)
	_roll_seed_btn.pressed.connect(_on_roll_seed_pressed)
	_seed_row.add_child(_roll_seed_btn)

	_start_btn = _make_pixel_button("", 18)
	_start_btn.pressed.connect(_on_start_btn_pressed)
	_seed_row.add_child(_start_btn)

	_overlay_hint = _make_pixel_label("", 16, Color(0.46, 0.98, 0.84))
	_overlay_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_overlay_hint)


func _build_draft_overlay() -> void:
	_draft_panel = PanelContainer.new()
	_draft_panel.name = "BlessingDraftOverlay"
	_draft_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_draft_panel.position = Vector2(140.0, 130.0)
	_draft_panel.size = Vector2(1000.0, 455.0)
	_draft_panel.visible = false
	_draft_panel.add_theme_stylebox_override("panel", _pixel_panel_style("ui_panel_gold.png", Color(0.06, 0.08, 0.16, 0.95), Color(1.0, 0.78, 0.30), 22, 18))
	add_child(_draft_panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 18)
	_draft_panel.add_child(vbox)

	_draft_title = _make_pixel_label("", 28, Color(1.0, 0.86, 0.34))
	_draft_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_draft_title)

	var cards_row := HBoxContainer.new()
	cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cards_row.add_theme_constant_override("separation", 20)
	vbox.add_child(cards_row)

	for i in range(3):
		var card := Button.new()
		card.focus_mode = Control.FOCUS_NONE
		card.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		card.custom_minimum_size = Vector2(290.0, 275.0)
		card.pressed.connect(_on_draft_card_clicked.bind(i))
		cards_row.add_child(card)
		_draft_cards.append(card)

		var cv := VBoxContainer.new()
		cv.set_anchors_preset(Control.PRESET_FULL_RECT)
		cv.alignment = BoxContainer.ALIGNMENT_CENTER
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_theme_constant_override("separation", 12)
		card.add_child(cv)

		var badge := _make_pixel_label("[%d]" % (i + 1), 16, Color(0.55, 0.92, 1.0))
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(badge)

		var icon_center := CenterContainer.new()
		icon_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(icon_center)
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(72.0, 72.0)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_center.add_child(icon)
		_draft_icons.append(icon)

		var nm := _make_pixel_label("", 22, Color(1.0, 0.90, 0.42))
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(nm)
		_draft_names.append(nm)

		var desc := _make_pixel_label("", 15, Color(0.88, 0.92, 1.0))
		desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size = Vector2(250.0, 60.0)
		cv.add_child(desc)
		_draft_descs.append(desc)

	_draft_hint = _make_pixel_label("", 16, Color(0.46, 0.98, 0.84))
	_draft_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_draft_hint)


func move_draft_cursor(delta_idx: int) -> void:
	if GameState.phase != GameState.Phase.BLESSING_DRAFT or GameState.offered_blessings.is_empty():
		return
	_draft_selected_idx = posmod(_draft_selected_idx + delta_idx, GameState.offered_blessings.size())
	_refresh_draft_card_styles()


func confirm_draft_cursor() -> void:
	if GameState.phase == GameState.Phase.BLESSING_DRAFT:
		GameState.choose_blessing(_draft_selected_idx)


func _refresh_draft_card_styles() -> void:
	var st_norm := _pixel_panel_style("ui_panel_card.png", Color(0.09, 0.12, 0.22, 0.95), Color(0.45, 0.54, 0.74), 14, 14)
	var st_sel := _pixel_panel_style("ui_panel_card_hover.png", Color(0.16, 0.20, 0.34, 0.98), Color(1.0, 0.85, 0.32), 14, 14)
	for i in range(_draft_cards.size()):
		var is_sel: bool = (i == _draft_selected_idx)
		_draft_cards[i].add_theme_stylebox_override("normal", st_sel if is_sel else st_norm)
		_draft_cards[i].add_theme_stylebox_override("hover", st_sel)
		_draft_cards[i].add_theme_stylebox_override("pressed", st_sel)


func _on_draft_card_clicked(idx: int) -> void:
	_draft_selected_idx = idx
	GameState.choose_blessing(idx)


func _connect_signals() -> void:
	GameState.phase_changed.connect(_on_phase_changed)
	GameState.hp_changed.connect(_on_hp_changed)
	GameState.relics_changed.connect(_on_relics_changed)
	GameState.score_changed.connect(_on_score_changed)
	GameState.dash_cooldown_changed.connect(_on_dash_changed)
	GameState.combo_changed.connect(_on_combo_changed)
	GameState.floor_changed.connect(_on_floor_or_seed_changed)
	GameState.seed_changed.connect(_on_seed_changed)
	GameState.blessings_changed.connect(_on_blessings_changed)
	GameState.draft_opened.connect(_on_draft_opened)
	GameState.boss_hp_changed.connect(_on_boss_hp_changed)
	GameState.banner_message.connect(_on_banner_message)
	GameState.floating_text_requested.connect(_on_floating_text)
	GameState.input_device_changed.connect(_on_input_device_changed)
	Loc.language_changed.connect(_on_language_changed)


func _refresh_all() -> void:
	_dash_title_label.text = Loc.t("dash_label")
	_lang_btn.text = Loc.t("lang_btn")
	_seed_lbl.text = Loc.t("seed_label")
	_roll_seed_btn.text = Loc.t("btn_roll_seed")
	_start_btn.text = Loc.t("btn_start")
	_boss_name_label.text = Loc.t("boss_name")
	_controls_label.text = Loc.t("controls_pad" if GameState.using_gamepad else "controls_kb")
	_on_hp_changed(GameState.hp, GameState.max_hp)
	_on_relics_changed(GameState.relics_collected, GameState.relics_required)
	_on_score_changed(GameState.score)
	_on_floor_or_seed_changed(GameState.current_floor, GameState.total_floors)
	_on_blessings_changed(GameState.active_blessings)
	_on_boss_hp_changed(GameState.boss_active, GameState.boss_hp, GameState.boss_max_hp)
	_update_timer_label()
	_on_dash_changed(1.0)
	_on_phase_changed(GameState.phase)
	if GameState.phase == GameState.Phase.BLESSING_DRAFT:
		_on_draft_opened(GameState.offered_blessings)
	if _banner_panel.visible and not _last_banner_key.is_empty():
		_banner_label.text = Loc.t(_last_banner_key, _last_banner_args)
		_banner_label.add_theme_color_override("font_color", _last_banner_color)


func _on_lang_btn_pressed() -> void:
	Loc.toggle_language()
	GameState.banner_message.emit("banner_lang_switched", [], Color(0.55, 0.92, 1.0))


func _on_seed_text_changed(new_text: String) -> void:
	GameState.set_run_seed(new_text)


func _on_roll_seed_pressed() -> void:
	var s: String = GameState.roll_random_seed()
	_seed_input.text = s
	GameState.banner_message.emit("banner_seed_rolled", [s], Color(0.55, 0.94, 1.0))


func _on_start_btn_pressed() -> void:
	GameState.set_run_seed(_seed_input.text)
	GameState.request_restart(false)


func _on_language_changed(_lang: String) -> void:
	_refresh_all()


func _on_input_device_changed(_pad: bool) -> void:
	_controls_label.text = Loc.t("controls_pad" if GameState.using_gamepad else "controls_kb")
	_on_phase_changed(GameState.phase)
	if GameState.phase == GameState.Phase.BLESSING_DRAFT:
		_draft_hint.text = Loc.t("draft_hint_pad" if GameState.using_gamepad else "draft_hint_kb")


func _process(delta: float) -> void:
	_update_timer_label()
	if _banner_timer > 0.0:
		_banner_timer = maxf(0.0, _banner_timer - delta)
		if _banner_timer <= 0.0:
			_banner_panel.visible = false
	_update_floaters(delta)


func _update_timer_label() -> void:
	var mins: int = int(GameState.elapsed_time) / 60
	var secs: int = int(GameState.elapsed_time) % 60
	_timer_label.text = Loc.t("time_fmt", [mins, secs])


func _on_hp_changed(hp: int, max_hp: int) -> void:
	for child in _hearts_box.get_children():
		child.queue_free()
	for i in range(max_hp):
		if _tex_heart_full != null and _tex_heart_empty != null:
			var tr := TextureRect.new()
			tr.texture = _tex_heart_full if i < hp else _tex_heart_empty
			tr.custom_minimum_size = Vector2(22.0, 22.0)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_hearts_box.add_child(tr)
		else:
			var lbl := _make_pixel_label("♥" if i < hp else "♡", 20, Color(1.0, 0.35, 0.42) if i < hp else Color(0.35, 0.38, 0.48))
			_hearts_box.add_child(lbl)


func _on_relics_changed(collected: int, total: int) -> void:
	_relic_label.text = Loc.t("relics_fmt", [collected, total])
	_relic_label.add_theme_color_override("font_color", Color(0.42, 1.0, 0.85) if collected >= total else Color(1.0, 0.85, 0.34))


func _on_score_changed(score: int) -> void:
	_score_label.text = Loc.t("score_fmt", [score])


func _on_floor_or_seed_changed(_f: int, _tf: int) -> void:
	var fl_str: String = Loc.t("floor_fmt", [GameState.current_floor, GameState.total_floors])
	_floor_seed_label.text = "%s · %s" % [fl_str, GameState.run_seed_text]


func _on_seed_changed(seed_text: String) -> void:
	if _seed_input != null and _seed_input.text != seed_text:
		_seed_input.text = seed_text
	_on_floor_or_seed_changed(GameState.current_floor, GameState.total_floors)


func _on_dash_changed(ratio: float) -> void:
	_dash_fill.size.x = 78.0 * clampf(ratio, 0.0, 1.0)
	_dash_fill.color = Color(0.30, 0.94, 1.0) if ratio >= 0.99 else Color(0.35, 0.52, 0.72)


func _on_combo_changed(mult: int, ratio: float) -> void:
	if mult > 1 and ratio > 0.0:
		_combo_panel.visible = true
		_combo_label.text = Loc.t("combo_fmt", [mult])
		_combo_bar.size.x = 72.0 * clampf(ratio, 0.0, 1.0)
	else:
		_combo_panel.visible = false


func _on_blessings_changed(active_list: Array[String]) -> void:
	for c in _blessings_strip.get_children():
		c.queue_free()
	for bid in active_list:
		var bcfg: Dictionary = BalanceDB.get_blessing(bid)
		var icon_key: String = str(bcfg.get("icon", "icon_relic"))
		var chip := PanelContainer.new()
		chip.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		chip.add_theme_stylebox_override("panel", _pixel_panel_style("ui_panel_dark.png", Color(0.08, 0.11, 0.20, 0.90), Color(0.92, 0.72, 0.28), 6, 4))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		chip.add_child(row)
		_add_pixel_icon(row, icon_key + ".png", 24)
		row.add_child(_make_pixel_label(Loc.t("bls_%s_name" % bid), 13, Color(1.0, 0.90, 0.45)))
		_blessings_strip.add_child(chip)


func _on_boss_hp_changed(active: bool, hp: int, max_hp: int) -> void:
	_boss_panel.visible = active and GameState.phase == GameState.Phase.PLAYING
	if active:
		_boss_hp_text.text = "%d / %d" % [hp, max_hp]
		var ratio: float = clampf(float(hp) / float(maxi(1, max_hp)), 0.0, 1.0)
		_boss_hp_fill.size.x = 628.0 * ratio


func _on_draft_opened(choices: Array[String]) -> void:
	_draft_selected_idx = 0
	_draft_title.text = Loc.t("draft_title", [GameState.current_floor])
	_draft_hint.text = Loc.t("draft_hint_pad" if GameState.using_gamepad else "draft_hint_kb")
	for i in range(3):
		if i < choices.size():
			var bid: String = choices[i]
			var bcfg: Dictionary = BalanceDB.get_blessing(bid)
			var icon_name: String = str(bcfg.get("icon", "icon_relic")) + ".png"
			_draft_cards[i].visible = true
			_draft_icons[i].texture = _load_tex(icon_name)
			_draft_names[i].text = Loc.t("bls_%s_name" % bid)
			_draft_descs[i].text = Loc.t("bls_%s_desc" % bid)
		else:
			_draft_cards[i].visible = false
	_refresh_draft_card_styles()


func _on_banner_message(key: String, args: Array, color: Color) -> void:
	_last_banner_key = key
	_last_banner_args = args
	_last_banner_color = color
	_banner_label.text = Loc.t(key, args)
	_banner_label.add_theme_color_override("font_color", color)
	_banner_panel.visible = true
	_banner_timer = 3.2


func _on_floating_text(world_pos: Vector3, text: String, color: Color, big: bool) -> void:
	if not is_instance_valid(world_camera):
		return
	var cam_vp: Viewport = world_camera.get_viewport()
	if cam_vp == null:
		return
	var vp_pos: Vector2 = world_camera.unproject_position(world_pos)
	var vp_sz: Vector2 = Vector2(cam_vp.size)
	if vp_sz.x <= 1.0 or vp_sz.y <= 1.0:
		return
	var screen_pos := Vector2((vp_pos.x / vp_sz.x) * 1280.0, (vp_pos.y / vp_sz.y) * 720.0)
	var lbl := _make_pixel_label(text, 22 if big else 16, color)
	lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.05, 0.10))
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.position = screen_pos - Vector2(45.0, 12.0)
	_floating_layer.add_child(lbl)
	_floaters.append({"node": lbl, "life": 0.72, "max_life": 0.72})


func _update_floaters(delta: float) -> void:
	for i in range(_floaters.size() - 1, -1, -1):
		var f: Dictionary = _floaters[i]
		var lbl := f["node"] as Label
		var life: float = float(f["life"]) - delta
		f["life"] = life
		if life <= 0.0 or not is_instance_valid(lbl):
			if is_instance_valid(lbl):
				lbl.queue_free()
			_floaters.remove_at(i)
		else:
			lbl.position.y -= 52.0 * delta
			lbl.modulate.a = clampf(life / 0.35, 0.0, 1.0)


func _on_phase_changed(new_phase: int) -> void:
	_draft_panel.visible = (new_phase == GameState.Phase.BLESSING_DRAFT)
	_boss_panel.visible = (new_phase == GameState.Phase.PLAYING and GameState.boss_active)
	_overlay_rank.visible = false
	_seed_row.visible = false

	match new_phase:
		GameState.Phase.TITLE:
			_overlay_panel.visible = true
			_overlay_panel.position = Vector2(215.0, 175.0)
			_overlay_title.text = Loc.t("game_title")
			_overlay_subtitle.text = Loc.t("title_subtitle")
			_seed_row.visible = true
			_overlay_hint.text = Loc.t("title_hint_pad" if GameState.using_gamepad else "title_hint_kb")
		GameState.Phase.PLAYING, GameState.Phase.BLESSING_DRAFT:
			_overlay_panel.visible = false
		GameState.Phase.PAUSED:
			_overlay_panel.visible = true
			_overlay_panel.position = Vector2(215.0, 195.0)
			_overlay_title.text = Loc.t("paused_title")
			_overlay_subtitle.text = Loc.t("paused_subtitle", [GameState.current_floor, GameState.total_floors, GameState.run_seed_text, GameState.score])
			_overlay_hint.text = Loc.t("paused_hint")
		GameState.Phase.VICTORY:
			_overlay_panel.visible = true
			# Compact & lower so the glowing North Shrine Portal archway shines visibly above!
			_overlay_panel.size = Vector2(850.0, 310.0)
			_overlay_panel.position = Vector2(215.0, 325.0)
			_overlay_title.text = Loc.t("victory_title")
			var rank: String = BalanceDB.compute_rank(GameState.score)
			_overlay_rank.visible = true
			_overlay_rank.text = "★ " + Loc.t("rank_%s" % rank) + " ★"
			_overlay_subtitle.text = Loc.t("victory_subtitle", [
				GameState.run_seed_text, GameState.score, GameState.max_combo_reached,
				GameState.slimes_defeated, GameState.parries_landed, GameState.crates_smashed, GameState.elapsed_time
			])
			_overlay_hint.text = Loc.t("victory_hint")
		GameState.Phase.GAME_OVER:
			_overlay_panel.visible = true
			_overlay_panel.position = Vector2(215.0, 195.0)
			_overlay_title.text = Loc.t("gameover_title")
			_overlay_subtitle.text = Loc.t("gameover_subtitle", [
				GameState.current_floor, GameState.total_floors, GameState.run_seed_text,
				GameState.score, GameState.slimes_defeated, GameState.parries_landed, GameState.max_combo_reached
			])
			_overlay_hint.text = Loc.t("gameover_hint")


func _make_pixel_label(txt: String, sz: int, col: Color) -> Label:
	var lbl := Label.new()
	lbl.text = txt
	lbl.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	lbl.add_theme_font_override("font", _pixel_font)
	lbl.add_theme_font_size_override("font_size", sz)
	lbl.add_theme_color_override("font_color", col)
	return lbl


func _make_pixel_button(txt: String, sz: int) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	b.add_theme_font_override("font", _pixel_font)
	b.add_theme_font_size_override("font_size", sz)
	b.add_theme_color_override("font_color", Color(1.0, 0.94, 0.68))
	b.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 0.95))
	b.add_theme_stylebox_override("normal", _pixel_panel_style("ui_btn_normal.png", Color(0.14, 0.17, 0.28, 0.95), Color(0.95, 0.76, 0.30), 14, 8))
	b.add_theme_stylebox_override("hover", _pixel_panel_style("ui_btn_hover.png", Color(0.22, 0.26, 0.40, 0.98), Color(1.0, 0.88, 0.45), 14, 8))
	b.add_theme_stylebox_override("pressed", _pixel_panel_style("ui_panel_dark.png", Color(0.08, 0.11, 0.20, 0.96), Color(0.45, 0.95, 0.85), 14, 8))
	return b


func _add_pixel_icon(parent: Control, fname: String, size_px: int) -> void:
	var tex: Texture2D = _load_tex(fname)
	if tex == null:
		return
	var tr := TextureRect.new()
	tr.texture = tex
	tr.custom_minimum_size = Vector2(float(size_px), float(size_px))
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	parent.add_child(tr)
