class_name UITheme
extends RefCounted

## A pair of original Latin and Cyrillic faces on the same grid as Ark
## Pixel. Every language uses the same shipped faces on both platforms.

const MINT := Color("#8df6db")

const FONT_PATH: String = "res://assets/fonts/ark_pixel_12px_zh_cn.ttf"
const TEXT := "res://assets/fonts/moonquay_text.ttf"
const DISPLAY := "res://assets/fonts/moonquay_display.ttf"

const TEX_PANEL_DARK: Texture2D = preload("res://assets/ui/panel_dark.png")
const TEX_PANEL_MODAL: Texture2D = preload("res://assets/ui/panel_modal.png")
const TEX_PANEL_BRASS: Texture2D = preload("res://assets/ui/panel_brass.png")
const TEX_PANEL_SUBTLE: Texture2D = preload("res://assets/ui/panel_subtle.png")

const TEX_BTN_NORM: Texture2D = preload("res://assets/ui/btn_norm.png")
const TEX_BTN_HOVER: Texture2D = preload("res://assets/ui/btn_hover.png")
const TEX_BTN_FOCUS: Texture2D = preload("res://assets/ui/btn_focus.png")
const TEX_BTN_PRESS: Texture2D = preload("res://assets/ui/btn_press.png")
const TEX_BTN_PRI: Texture2D = preload("res://assets/ui/btn_primary.png")
const TEX_BTN_PRI_HOV: Texture2D = preload("res://assets/ui/btn_primary_hover.png")
const TEX_BTN_PRI_FOC: Texture2D = preload("res://assets/ui/btn_primary_focus.png")

const TEX_SLIDER_GRAB: Texture2D = preload("res://assets/ui/slider_grab.png")
const TEX_SLIDER_GRAB_HI: Texture2D = preload("res://assets/ui/slider_grab_hi.png")


static func _pixel_font(path: String) -> FontFile:
	var font := load(path) as FontFile
	font.allow_system_fallback = false
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	font.hinting = TextServer.HINTING_NONE
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	font.generate_mipmaps = false
	return font


static func get_font(bold: bool = false) -> Font:
	var face := _pixel_font(DISPLAY if bold else TEXT)
	if face.fallbacks.is_empty():
		if bold:
			face.fallbacks = get_font().fallbacks
		else:
			var hangul := preload("res://scripts/ui/hangul.gd").build()
			var symbols := preload("res://scripts/ui/pixel_fallback.gd").build()
			hangul.allow_system_fallback = false
			symbols.allow_system_fallback = false
			face.fallbacks = [_pixel_font(FONT_PATH), hangul, symbols]
	return face


static func make_9slice(tex: Texture2D, margin: float = 6.0, pad_x: float = 12.0, pad_y: float = 8.0) -> StyleBoxTexture:
	var sb: StyleBoxTexture = StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = margin
	sb.texture_margin_right = margin
	sb.texture_margin_top = margin
	sb.texture_margin_bottom = margin
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	return sb


static func make_panel_style(kind: String = "dark", pad_x: float = 12.0, pad_y: float = 10.0) -> StyleBoxTexture:
	match kind:
		"modal": return make_9slice(TEX_PANEL_MODAL, 6.0, pad_x, pad_y)
		"brass": return make_9slice(TEX_PANEL_BRASS, 6.0, pad_x, pad_y)
		"subtle": return make_9slice(TEX_PANEL_SUBTLE, 6.0, pad_x, pad_y)
		_: return make_9slice(TEX_PANEL_DARK, 6.0, pad_x, pad_y)


static func make_button_style(kind: String = "norm") -> StyleBoxTexture:
	match kind:
		"hover": return make_9slice(TEX_BTN_HOVER, 5.0, 12.0, 6.0)
		"focus": return make_9slice(TEX_BTN_FOCUS, 5.0, 12.0, 6.0)
		"press": return make_9slice(TEX_BTN_PRESS, 5.0, 12.0, 6.0)
		"primary": return make_9slice(TEX_BTN_PRI, 5.0, 14.0, 8.0)
		"primary_hover": return make_9slice(TEX_BTN_PRI_HOV, 5.0, 14.0, 8.0)
		"primary_focus": return make_9slice(TEX_BTN_PRI_FOC, 5.0, 14.0, 8.0)
		_: return make_9slice(TEX_BTN_NORM, 5.0, 12.0, 6.0)


static func build_theme() -> Theme:
	var t: Theme = Theme.new()
	var px_font: Font = get_font()
	t.default_font = px_font
	t.default_font_size = 12

	t.set_color("font_color", "Label", Color("#f4f8ff"))
	t.set_color("font_shadow_color", "Label", Color("#0b1228"))
	t.set_constant("shadow_offset_x", "Label", 2)
	t.set_constant("shadow_offset_y", "Label", 2)

	t.set_stylebox("normal", "Button", make_button_style("norm"))
	t.set_stylebox("hover", "Button", make_button_style("hover"))
	t.set_stylebox("focus", "Button", make_button_style("focus"))
	t.set_stylebox("pressed", "Button", make_button_style("press"))
	t.set_color("font_color", "Button", Color("#f2f7ff"))
	t.set_color("font_hover_color", "Button", Color("#ffffff"))
	t.set_color("font_focus_color", "Button", Color("#fff6cc"))
	t.set_color("font_pressed_color", "Button", Color("#ffffff"))
	t.set_font("font", "Button", px_font)

	t.set_stylebox("panel", "PanelContainer", make_panel_style("dark"))

	# Crisp pixel slider track & grabber
	var sl_bg: StyleBoxFlat = StyleBoxFlat.new()
	sl_bg.bg_color = Color("#0c142a")
	sl_bg.border_color = Color("#4a668c")
	sl_bg.set_border_width_all(2)
	sl_bg.content_margin_top = 4
	sl_bg.content_margin_bottom = 4
	var sl_fill: StyleBoxFlat = StyleBoxFlat.new()
	sl_fill.bg_color = Color("#54e0c8")
	sl_fill.content_margin_top = 4
	sl_fill.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", sl_bg)
	t.set_stylebox("grabber_area", "HSlider", sl_fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", sl_fill)
	t.set_icon("grabber", "HSlider", TEX_SLIDER_GRAB)
	t.set_icon("grabber_highlight", "HSlider", TEX_SLIDER_GRAB_HI)
	return t


static func style_primary_button(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", make_button_style("primary"))
	btn.add_theme_stylebox_override("hover", make_button_style("primary_hover"))
	btn.add_theme_stylebox_override("focus", make_button_style("primary_focus"))
	btn.add_theme_stylebox_override("pressed", make_button_style("press"))
	btn.add_theme_color_override("font_color", Color("#0c1a2e"))
	btn.add_theme_color_override("font_hover_color", Color("#081324"))
	btn.add_theme_color_override("font_focus_color", Color("#081324"))
	btn.add_theme_color_override("font_pressed_color", Color("#ffffff"))
