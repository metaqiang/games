class_name KeepTitle
extends Control

const UI = preload("res://scripts/ui/keep_ui.gd")
const ART: Texture2D = preload("res://assets/ui/evening.png")
const STANDARD: Texture2D = preload("res://assets/ui/royal_standard.png")
var _diorama: SubViewport
var _keep: SkyKeep
var _words: Control
var _cursor: TextureRect
var _clock: float = 0


func _ready() -> void:
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_diorama = SubViewport.new()
	_diorama.name = "KeepPreview"
	_diorama.size = Vector2i(480, 270)
	_diorama.own_world_3d = true
	_diorama.transparent_bg = true
	_diorama.msaa_3d = Viewport.MSAA_DISABLED
	_diorama.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	add_child(_diorama)
	_keep = SkyKeep.new()
	_diorama.add_child(_keep)
	var scene := TextureRect.new()
	scene.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	scene.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scene.size = size
	scene.position = Vector2(233, 0)
	scene.texture = _diorama.get_texture()
	add_child(scene)
	UI.image(self, Rect2(44, 0, 464, 720), "royal_standard")
	_words = Control.new()
	_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_words)
	_cursor = UI.image(self, Rect2(116, 293, 57, 27), "sword_cursor")
	visibility_changed.connect(_toggle)
	GameState.seed_changed.connect(_new_map)
	refresh()


func _toggle() -> void:
	var on: bool = is_visible_in_tree()
	_diorama.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	_keep.set_process(on)
	if on:
		_keep.generate()


func _new_map(_code: String) -> void:
	if is_visible_in_tree():
		_keep.generate()


func refresh() -> void:
	for old in _words.get_children():
		_words.remove_child(old)
		old.queue_free()
	var zh: bool = Loc.current_lang == "zh"
	var heading: String = "像素古堡" if zh else "VOXEL KEEP"
	for i in range(3):
		var off: Vector2 = [Vector2(4, 9), Vector2(0, 5), Vector2.ZERO][i]
		var tint: Color = [Color("#300e2a"), Color("#ca7743"), Color("#fff1c8")][i]
		UI.text(_words, Rect2(Vector2(62, 77) + off, Vector2(428, 91)), heading, 84 if zh else 64, tint)
	var sub := UI.text(_words, Rect2(58, 177, 436, 46), "余 烬 圣 物" if zh else "E M B E R   R E L I C", 36 if zh else 24, UI.GOLD)
	sub.add_theme_constant_override("shadow_offset_y", 3)
	sub.add_theme_color_override("font_shadow_color", Color("#3e1532"))


func select(index: int) -> void:
	_keep.focus_option(maxi(0, index - 1))
	_cursor.position.y = 275 + index * 53


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var last: int = int(_clock*18)
	_clock += delta
	if last != int(_clock*18):
		_cursor.position.x = 110 + roundf(5*sin(_clock*3))
		queue_redraw()


func _draw() -> void:
	# Keep the crest, lettering and castle at their authored scale. Only
	# the sky extends past the safe area, with the flag hung from the top.
	var view: Vector2 = get_viewport_rect().size
	var extra: Vector2 = ((view - size) * 0.5).floor()
	var cover: float = maxf(view.x / ART.get_width(), view.y / ART.get_height())
	var backdrop: Vector2 = (ART.get_size() * cover).ceil()
	draw_texture_rect(ART, Rect2(((view - backdrop) * 0.5).floor() - extra, backdrop), false)
	if extra.y > 0:
		draw_texture_rect_region(STANDARD, Rect2(44, -extra.y, 464, extra.y), Rect2(0, 0, 174, 1))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE*(8.0/3.0))
	for i in range(70):
		var x: float = 190 + fposmod(i * 93.5 + _clock * 3.0, 290.0)
		var y: float = 268.0 - fposmod(i * 47.0 + _clock * (3.0 + i % 5), 247.0)
		var a: float = 0.60 + 0.35 * sin(i + _clock * 2.1)
		draw_rect(Rect2(roundf(x), roundf(y), 1, 1), Color(1.0, 0.80, 0.42, a))
	for i in range(5):
		var x: float = roundf(490.0 - fposmod(_clock * 8.0 + 33.0 + i*6, 334))
		var y: float = roundf(97 + absi(2-i)*3 + sin(i+_clock))
		var dy: int = -1 if sin(4*_clock+i) > 0 else 0
		draw_rect(Rect2(x,y,1,1),UI.INK)
		for dx in [-1,1]:
			draw_rect(Rect2(x+dx,y+dy,1,1),UI.INK)
