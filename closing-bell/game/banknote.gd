extends RefCounted
## Source rectangles refer to complete engravings in the printer's plate.
const PLATE := preload("res://banknotes.png")
const STOCK := Color("fbe2b5")
const STAMPS := {
 "flip":Rect2(37,4,225,264), "double":Rect2(312,11,225,266),
 "echo":Rect2(577,13,239,264), "follow":Rect2(849,7,243,263),
 "pivot":Rect2(1132,12,265,268), "mirror":Rect2(46,283,197,289),
 "limit":Rect2(311,289,197,280), "rally":Rect2(523,294,304,267),
 "absorb":Rect2(833,333,287,216), "invert":Rect2(1120,290,280,279),
 "front":Rect2(3,604,297,210), "spread":Rect2(300,582,255,255),
 "pair":Rect2(554,602,244,228), "damp":Rect2(839,573,217,267),
 "ends":Rect2(1063,625,337,180), "twins":Rect2(10,866,258,249),
 "fix":Rect2(285,855,252,252), "bell":Rect2(541,873,243,236)
}
static func icon(d:CanvasItem,id:String,r:Rect2,tint:=Color.WHITE)->void:
	var src:Rect2=STAMPS.get(id,STAMPS.bell)
	var size:=src.size*minf(r.size.x/src.size.x,r.size.y/src.size.y)
	var dest:=Rect2(r.get_center()-size*.5,size)
	d.draw_rect(r,STOCK*tint)
	d.draw_texture_rect_region(PLATE,dest,src,STOCK*tint)

static func ornament(d:CanvasItem,pos:Vector2,basis:Vector2,ink:Color)->void:
	var p:=pos+basis*9
	d.draw_circle(p,6,ink,false,2,true)
	d.draw_circle(p,2,ink,true,-1,true)
	for axis in [Vector2(basis.x,0), Vector2(0,basis.y)]:
		# Below the illustration, keep the side bearing clear for long
		# translated second lines. Only the foot of the frame gets a flourish.
		if axis.y < 0: continue
		var center:Vector2=p+axis*15
		d.draw_line(center,center+axis*31,ink,1.6,true)
		for i in 3:
			var petal:Vector2=center+axis*(i*9)
			d.draw_colored_polygon(PackedVector2Array([petal,petal+axis*7+(basis-axis)*5,petal+axis*4+(basis-axis)*6]),ink)
