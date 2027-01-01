extends RefCounted
## One sentence in the chart’s reserved header. All targets remain optional.
const Pix = preload("res://pixel_ui.gd")
const GOLD := Color("ffda8a")
const DARK := Color("101d33")


static func _arrow(d: Node2D, x: float, y: float) -> void:
	var tip_y := Pix.snap(y + (3.0 if sin(d._now() * 5.0) > 0.0 and not d.calm else 0.0))
	var cx := Pix.snap(x)
	d.draw_rect(Rect2(cx - 9, tip_y, 18, 3), GOLD)
	d.draw_rect(Rect2(cx - 6, tip_y + 3, 12, 3), GOLD)
	d.draw_rect(Rect2(cx - 3, tip_y + 6, 6, 3), GOLD)


static func _tag(d: Node2D, r: Rect2, label: String) -> void:
	var center := r.get_center().x
	var x := Pix.snap(center - 95)
	var y := Pix.snap(r.position.y - 49)
	d.cue_area = Rect2(x, y, 190, 34)
	Pix.rounded(d, d.cue_area, DARK, 8, GOLD)
	d._mid(label, x + 6, y + 24, 178, 19, GOLD, d.bold)
	_arrow(d, center, y + 35)


static func prompt(d: Node2D) -> void:
	if d.reel >= 0 or d.overlay != "" or not d.coaching(): return
	var id: String = d.cue_target
	var label: String = d.lesson[0]
	var reason: String = d.lesson[2] if d.lesson.size() > 2 else ""
	var target: bool = id != "" and d.zones.has(id)
	var card := target and id.begins_with("card")
	var text := reason if card else label
	# Aiming an unsigned bounty is still allowed, but never pair a reminder
	# to sign first with an instruction to commit the card immediately.
	if id.begins_with("bar") and d.game.bounty_active and not d.game.signed_contract:
		text = reason
	elif not card and reason != "":
		text = d.tr_text(reason) + "   /   " + d.tr_text(label)
	if text != "":
		d._mid(text, 109, 133, 834, 22, GOLD, d.bold)
	if not target: return
	var r: Rect2 = d.zones[id]
	if card:
		_tag(d, r, label)
	elif id.begins_with("bar"):
		# Hit only the intended column, even if the translation spans the chart.
		d.cue_area = Rect2(r.get_center().x - 30, 111, 60, 40)
		_arrow(d, r.get_center().x, 139)
	elif id in ["one", "two", "four", "short", "long"]:
		var side := 1.0 if id in ["one", "long"] else -1.0
		var tip_x := Pix.snap((r.position.x if side > 0 else r.end.x) + (3.0 * side if sin(d._now() * 4.5) > 0 and not d.calm else 0.0))
		var tip_y := Pix.snap(r.get_center().y)
		d.draw_rect(Rect2(tip_x - (12.0 if side > 0 else 0.0), tip_y - 6, 6, 12), GOLD)
		d.draw_rect(Rect2(tip_x - (6.0 if side > 0 else -6.0), tip_y - 3, 6, 6), d.IVORY)
