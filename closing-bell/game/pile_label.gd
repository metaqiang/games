extends Node2D
## Letterpress counter inside the lip of a paper tray.
var desk:Node2D
var slot:int
var count := -1
var language := ""
var lit := false

func refresh(n:int, over:bool) -> void:
	if count==n and language==desk.locale and lit==over: return
	count=n
	language=desk.locale
	lit=over
	get_viewport().render_target_update_mode=SubViewport.UPDATE_ONCE
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(0,0,440,96),Color("382515") if lit else Color("140f09"))
	var paper:=Color("ffda91") if lit else Color("d9b276")
	draw_rect(Rect2(8,7,424,82),Color(paper,.43),false,3.)
	for x in [30,408]:
		draw_circle(Vector2(x,48),6.,paper)
	var label:String=desk.tr_text("抽牌堆" if slot==0 else "弃牌堆")
	var size:=62
	while size>24 and desk.bold.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x>241: size-=2
	draw_string(desk.bold,Vector2(48,48+roundf(.35*size)),label,HORIZONTAL_ALIGNMENT_CENTER,241,size,paper)
	draw_line(Vector2(296,21),Vector2(296,75),Color(paper,.4),3.)
	draw_string(desk.mono,Vector2(304,70),str(maxi(count,0)),HORIZONTAL_ALIGNMENT_CENTER,91,65,Color("ffebbc") if count>0 else paper)
