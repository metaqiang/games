extends RefCounted
## One short, clickable line per lesson. Keep the candles and cash numbers clear.
const GOLD := Color("ffcf82")
const DARK := Color("101d20")

static func _tag(d: Node2D, center: Vector2, s: String, width: float) -> void:
	var p := center-Vector2(width*0.5,17)
	var r := Rect2(p,Vector2(width,34))
	d.cue_area=r
	d.draw_rect(r.grow(1),Color("ac824b"))
	d.draw_rect(r,DARK)
	d._mid(s,p.x+7,center.y+6,width-14,17,GOLD,d.bold)
	var tip := Vector2(center.x,center.y+24+1.8*sin(d._now()*5))
	d.draw_colored_polygon(PackedVector2Array([tip,tip-Vector2(6,6),tip+Vector2(6,-6)]),GOLD)

static func prompt(d: Node2D) -> void:
	var id: String = d.cue_target
	if d.reel>=0 or d.overlay!="" or not d.coaching(): return
	var label: String=d.lesson[0]
	if id=="" or not d.zones.has(id):
		if label!="" and label!=d.Lessons.BELL_HINT and d.game.boss=="":
			d._mid(label,206,509,632,18,GOLD,d.bold)
		return
	var r: Rect2 = d.zones[id]
	if id.begins_with("card"):
		label=label.get_slice("　",1) if label.contains("　") else label
		_tag(d,Vector2(r.get_center().x,r.position.y-28),label,135)
	elif id.begins_with("bar"):
		var span := clampf(d.bold.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+32,130,334)
		_tag(d,Vector2(clampf(r.get_center().x,77+span/2,958-span/2),122),label,span)
	elif id in ["one","two","short","long"]:
		var side := 1.0 if id in ["one","long"] else -1.0
		var tip := Vector2(r.position.x if side>0 else r.end.x,r.get_center().y)
		tip.x+=sin(d._now()*4.5)*2*side
		d.draw_colored_polygon(PackedVector2Array([tip,tip-Vector2(11*side,8),tip-Vector2(11*side,-8)]),GOLD)
	elif id=="undo":
		_tag(d,Vector2(r.get_center().x,559),label,154)
	elif id=="settle":
		d._mid(label,206,517 if d.game.boss!="" else 505,632,18,GOLD,d.bold)
