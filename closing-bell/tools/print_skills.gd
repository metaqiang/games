extends SceneTree
## Same 32-pixel plates as the game, in Market.CARDS order, one row per palette.
const Skills = preload("res://skill_icons.gd")
const Market = preload("res://market.gd")

class Swatch extends Node2D:
	var up_color: Color
	var down_color: Color

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3 or not args[0].is_absolute_path():
		quit(2)
		return
	var board := Swatch.new()
	var atlas := Image.create(32 * Market.CARDS.size(), 64, false, Image.FORMAT_RGBA8)
	var plate := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var ids := {}
	for row in 2:
		board.up_color = Color(args[1 + row])
		board.down_color = Color(args[2 - row])
		for index in Market.CARDS.size():
			var card: String = Market.CARDS[index][0]
			Skills.paint(board, card, Rect2(0, 0, 32, 32), Color.WHITE, plate)
			var signature := hash(plate.get_data())
			if ids.has(signature):
				push_error("Duplicate skill plate " + card)
				board.free()
				quit(1)
				return
			ids[signature] = card
			atlas.blit_rect(plate, Rect2i(0, 0, 32, 32), Vector2i(index * 32, row * 32))
	board.free()
	quit(int(atlas.save_png(args[0]) != OK))
