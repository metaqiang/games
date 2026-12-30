extends RefCounted
## Offline Blender plate with bleed beyond the standard screen on all sides.
const DESK = preload("res://night_desk.png")
const PLATE := Rect2(-240,-135,1920,1080)
const BELL := Vector2(1180,142)
const PLUNGER := [preload("res://bell_press_1.png"),preload("res://bell_press_2.png"),
		preload("res://bell_press_3.png"),preload("res://bell_press_4.png")]

static func paint(d: Node2D, r: Rect2) -> void:
	# On screens wider than 21:9 or taller than 4:3, keep the brass bell
	# and its hit region registered and carry the wood out to the edges.
	d.draw_rect(r,Color("170d09"))
	if not PLATE.encloses(r):
		d.draw_texture_rect(DESK,r,false,Color("635247"))
	d.draw_texture_rect(DESK,PLATE,false)
	var focus: bool = d.hover=="gong" and d.reel<0 and d.selected<0 and d.overlay==""
	var t: float = d.reel-d.STRIKE if d.reel>=0 else d.clock-d.apparatus.chime_at
	if not d.calm and t>=-0.10 and t<0.17:
		var depth := smoothstep(-0.1,0.0,t)*(1.0-smoothstep(0.045,0.17,t))
		var step := roundi(depth*PLUNGER.size())
		if step>0: d.draw_texture_rect(PLUNGER[step-1],Rect2(1120,15,120,120),false)
	if focus:
		for i in 9: d.draw_circle(BELL,100+i*3,Color("ffb84906"),true,-1,true)
		d.draw_circle(BELL+Vector2(0,-78),24,Color("ffe3a6aa"),false,1.3,true)
		d._mid("敲钟收盘",1080,251,200,16,d.IVORY,d.bold)
	if d.calm or t<0 or t>0.8: return
	for i in 2:
		var u := clampf((t-i*0.11)/0.64,0,1)
		if u<=0 or u>=1: continue
		for side in [0.0,PI]:
			d.draw_arc(BELL,95+48*sqrt(u),side-0.52,side+0.52,35,Color(d.GOLD,1-u),2.6*(1-u)+0.5,true)
