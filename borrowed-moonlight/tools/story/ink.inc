
var film_rects: Array = []
var film_words: Array = []
var film_matrix: Transform2D = Transform2D.IDENTITY
var film_controls: bool = false

func film_set_transform(at: Vector2, a: float=0.0, z: Vector2=Vector2.ONE) -> void:
	film_matrix = Transform2D(a,z,0.0,at)

func film_rect(r: Rect2, c: Color, fill: bool=true, wd: float=-1.0, _aa: bool=false) -> void:
	if film_controls or c.a <= 0.0:
		return
	var b: Rect2 = film_matrix * r
	if not b.intersects(Rect2(Vector2.ZERO,size)):
		return
	assert(is_zero_approx(film_matrix.get_rotation()))
	var p: Vector2i = Vector2i(b.position.round())
	var e: Vector2i = Vector2i(b.end.round())
	film_rects.append([p.x,p.y,e.x-p.x,e.y-p.y,c.to_html(),0 if fill else maxi(1,roundi(wd))])

func film_string(_font1: Font, pos: Vector2, line: String, _align: int, width: float, px: int, ink: Color) -> void:
	if film_controls and pos.y > size.y * 0.5:
		return
	film_words.append([pos.x+width*0.5,pos.y,line,px,ink.to_html()])
