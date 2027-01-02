extends Node2D
## Letterpress counter inside the lip of a paper tray.
var desk:Node2D
var slot:int
var count := -1
var language := ""
var lit := false
var pulse_step := -1
var pulse_dir := 0

func refresh(n:int, over:bool, beat:float = 0.0, dir:int = 0) -> void:
	var step := roundi(clampf(beat, 0.0, 1.0) * 12.0)
	if count==n and language==desk.locale and lit==over and pulse_step==step and pulse_dir==dir: return
	count=n
	language=desk.locale
	lit=over
	pulse_step=step
	pulse_dir=dir
	get_viewport().render_target_update_mode=SubViewport.UPDATE_ONCE
	queue_redraw()

func _draw() -> void:
	var pulse := clampf(float(maxi(pulse_step, 0)) / 12.0, 0.0, 1.0)
	var bump := sin(PI * pulse)
	var bg := Color("382515") if lit else Color("140f09")
	if bump > 0.01:
		bg = bg.lerp(Color("452b16") if pulse_dir >= 0 else Color("2a2318"), 0.55 * bump)
	draw_rect(Rect2(0,0,440,96),bg)
	var paper:=Color("ffda91") if lit else Color("d9b276")
	draw_rect(Rect2(8,7,424,82),Color(paper,.43 + .38 * bump),false,3.)
	for x in [30,408]:
		draw_circle(Vector2(x,48),6.,paper)
	var label:String=desk.tr_text("抽牌堆" if slot==0 else "弃牌堆")
	var size:=62
	while size>24 and desk.bold.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x>241: size-=2
	draw_string(desk.bold,Vector2(48,48+roundf(.35*size)),label,HORIZONTAL_ALIGNMENT_CENTER,241,size,paper)
	draw_line(Vector2(296,21),Vector2(296,75),Color(paper,.4),3.)
	var num_col := Color("ffebbc") if count > 0 else paper
	if bump > 0.01:
		num_col = num_col.lerp(Color("fff6d2") if pulse_dir >= 0 else Color("ffae6e"), bump)
	var num_scale := 1.0 + 0.30 * bump
	draw_set_transform(Vector2(350., 48.), 0.0, Vector2.ONE * num_scale)
	draw_string(desk.mono,Vector2(-46., 22.),str(maxi(count,0)),HORIZONTAL_ALIGNMENT_CENTER,92,65,num_col)
	draw_set_transform_matrix(Transform2D.IDENTITY)
