extends RefCounted
## The order rail is a single piece of dark enamel. Keep the chart translucent
## so the cloth can run underneath it without competing with the candles.
const Pix = preload("res://pixel_ui.gd")
const RAIL := Rect2(1019, 35, 373, 740)
const PLOT := Rect2(48, 101, 941, 296)

static func table(d: Node2D) -> void:
	Pix.enamel(d, RAIL)

static func plot(d: Node2D, r: Rect2 = PLOT) -> void:
	Pix.rounded(d, Rect2(r.position + Vector2.DOWN * 1.5, r.size), Color("afdcff2b"), 18)
	Pix.rounded(d, r, Color("071934b8"), 18, Color("081633a8"))

static func paint(d: Node2D) -> void:
	table(d)
	plot(d)
