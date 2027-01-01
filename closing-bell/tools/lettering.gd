extends SceneTree
## Rasterize the same original letter outlines for native and web renderers.
func _initialize() -> void:
	var page := FileAccess.get_file_as_string("res://../art/exchange-type.svg")
	var sheet := Image.new()
	if page.is_empty() or sheet.load_svg_from_string(page, 2.0) != OK:
		quit(1)
		return
	quit(sheet.save_png("res://wordmark.png"))
