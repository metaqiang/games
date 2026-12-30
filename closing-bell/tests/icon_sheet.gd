extends SceneTree

## Use a graphical renderer with -- OUTPUT.png [128|196] [green].
## Headless mode exercises the draw calls without writing an image.
const Icons = preload("res://skill_icons.gd")
const Market = preload("res://market.gd")
const ROW := 6


class Sheet extends Node2D:
	var edge := 128
	var count := 0
	var up_color := Color("ff7c63")
	var down_color := Color("65dfbb")
	var mono := SystemFont.new()
	var label := SystemFont.new()

	func _ready() -> void:
		mono.font_names = ["Menlo", "Consolas", "DejaVu Sans Mono"]
		mono.font_weight = 700
		label.font_names = ["Songti SC", "SimSun", "Noto Serif CJK SC"]
		label.fallbacks = [preload("res://fallback.ttf")]

	func _draw() -> void:
		count = 0
		draw_rect(get_viewport_rect(), Color("f6e5bf"))
		for i in Market.CARDS.size():
			var row: Array = Market.CARDS[i]
			var x := 10 + (i%ROW)*(edge+20)
			var y := 10 + (i/ROW)*(edge+46)
			Icons.paint(self, row[0], Rect2(x,y,edge,edge))
			draw_string(label,Vector2(x,y+edge+25),row[1],HORIZONTAL_ALIGNMENT_CENTER,edge,22,Color("0b2028"))
			count += 1


func _initialize() -> void:
	_capture.call_deferred()


func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	var sheet := Sheet.new()
	if args.size() >= 2: sheet.edge = clampi(args[1].to_int(),40,256)
	if "green" in args:
		sheet.up_color = Color("65dfbb")
		sheet.down_color = Color("ff7c63")
	var view := SubViewport.new()
	view.size = Vector2i(ROW*(sheet.edge+20), 3*(sheet.edge+46))
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	view.add_child(sheet)
	for i in 3:
		sheet.queue_redraw()
		await process_frame
		RenderingServer.force_draw(false)
	var ok := sheet.count == Market.CARDS.size()
	print("Painted ", sheet.count, " skill icons")
	if ok and not args.is_empty():
		var image := view.get_texture().get_image()
		ok = image != null and image.save_png(args[0]) == OK
	view.free()
	quit(0 if ok else 1)
