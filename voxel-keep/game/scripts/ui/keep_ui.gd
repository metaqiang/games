class_name KeepUI
extends RefCounted

const FONT: FontFile = preload("res://assets/fonts/ark_pixel_12px_zh_cn.ttf")
const PAPER := Color("#edf6ff")
const GOLD := Color("#ffe09a")
const JADE := Color("#87f6dc")
const MUTED := Color("#a7c4da")
const INK := Color("#071732")
const UI := "res://assets/ui/"

static func frame(style: String, x: int = 0, y: int = 0) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = load(UI + "frame_" + style + ".png") as Texture2D
	s.set_texture_margin_all(6)
	s.content_margin_left = x
	s.content_margin_right = x
	s.content_margin_top = y
	s.content_margin_bottom = y
	return s


static func panel(parent: Node, box: Rect2, style: String = "slate") -> Panel:
	var p := Panel.new()
	p.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	p.position = box.position
	p.size = box.size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", frame(style))
	parent.add_child(p)
	return p


static func text(parent: Node, box: Rect2, content: String, px: int = 24, color: Color = PAPER, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	l.add_theme_font_override("font", FONT)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("line_spacing", 5)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = box.position
	l.size = box.size
	l.text = content
	parent.add_child(l)
	return l


static func image(parent: Node, box: Rect2, key: String) -> TextureRect:
	var tr := TextureRect.new()
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture = load(UI + key + ".png") as Texture2D
	tr.position = box.position
	tr.size = box.size
	parent.add_child(tr)
	return tr


static func button(parent: Node, box: Rect2, content: String, action: Callable, px: int = 24) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.text = content
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	b.add_theme_font_override("font", FONT)
	b.add_theme_font_size_override("font_size", px)
	b.position = box.position
	b.size = box.size
	b.pressed.connect(action)
	highlight(b, false)
	parent.add_child(b)
	return b


static func highlight(b: Button, active: bool, card: bool = false) -> void:
	var selected: String = "chosen" if card else "primary"
	var normal: String = "card" if card else "button"
	b.add_theme_stylebox_override("normal", frame(selected if active else normal))
	b.add_theme_stylebox_override("hover", frame(selected))
	b.add_theme_stylebox_override("pressed", frame("chosen" if card else "focus"))
	b.add_theme_color_override("font_color", INK if active else PAPER)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_pressed_color", PAPER)


# A 12 px bitmap fallback for the six missing ideographs. Keep these glyphs
# on the same baseline even on machines without a system CJK font.
static func extra_letters() -> FontFile:
	var bits: Dictionary = {
		"苔": [0x088,0x7ff,0x088,0x040,0x084,0x3fe,0x001,0x1fc,0x104,0x104,0x1fc],
		"即": [0x7df,0x451,0x7d1,0x451,0x7d1,0x411,0x491,0x451,0x596,0x650,0x010],
		"奖": [0x110,0x51e,0x122,0x159,0x306,0x538,0x020,0x7ff,0x050,0x188,0x607],
		"旋": [0x210,0x110,0x7bf,0x240,0x23f,0x38a,0x2a8,0x2ae,0x2a8,0x2b0,0x5cf],
		"瞬": [0x70f,0x570,0x552,0x724,0x57f,0x551,0x737,0x552,0x537,0x722,0x042],
		"概": [0x2ef,0x2a4,0x7ec,0x2ac,0x6ef,0x6a4,0x2a6,0x2d6,0x2aa,0x2c2,0x213]
	}
	var cell := Vector2i(12, 0)
	var face := FontFile.new()
	face.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	face.fixed_size = 12
	face.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_ENABLED
	face.set_cache_ascent(0, 12, 10.0)
	face.set_cache_descent(0, 12, 2.0)
	var atlas := Image.create(12 * bits.size(), 12, false, Image.FORMAT_RGBA8)
	var x: int = 0
	for key: String in bits:
		var id: int = key.unicode_at(0)
		for y in range(11):
			for col in range(11):
				if int(bits[key][y]) & (1024 >> col):
					atlas.set_pixel(x + col, y, Color.WHITE)
		face.set_glyph_texture_idx(0, cell, id, 0)
		face.set_glyph_uv_rect(0, cell, id, Rect2(x, 0, 12, 12))
		face.set_glyph_size(0, cell, id, Vector2(12, 12))
		face.set_glyph_offset(0, cell, id, Vector2(0, -10))
		face.set_glyph_advance(0, 12, id, Vector2(12, 0))
		x += 12
	face.set_texture_image(0, cell, 0, atlas)
	return face
