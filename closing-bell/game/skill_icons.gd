extends RefCounted

## Engraved in a 128-unit square. Translate vertices, never the canvas:
## the hand, the reward draft and the turning card each own their transform.
const INK := Color("06191e")
const TEAL := Color("113f42")
const BRONZE := Color("99622e")
const GOLD := Color("f3bc62")
const IVORY := Color("fff0bb")
const ETCH := Color("ffd89470")


class Plate:
	var page: Node2D
	var origin: Vector2
	var k: float
	var ink: Color

	func _init(d: Node2D, area: Rect2, tint: Color) -> void:
		page = d
		k = minf(area.size.x, area.size.y) / 128.0
		origin = area.get_center() - Vector2(64, 64)*k
		ink = tint

	func line(a: Vector2, b: Vector2, c: Color, width := 1.0) -> void:
		page.draw_line(origin+a*k, origin+b*k, c*ink, width*k, true)

	func shape(points: PackedVector2Array, c: Color, low := Color.TRANSPARENT) -> void:
		var colors := PackedColorArray([c*ink])
		if low.a > 0:
			colors.append_array(PackedColorArray([c*ink, low*ink, low*ink]))
		for i in points.size():
			points[i] = origin+points[i]*k
		page.draw_polygon(points, colors)

	func panel(x: float, y: float, w: float, h: float, c: Color, low := Color.TRANSPARENT) -> void:
		shape([Vector2(x,y), Vector2(x+w,y), Vector2(x+w,y+h), Vector2(x,y+h)], c, low)

	func star(x: float, y: float, r: float) -> void:
		var p := Vector2(x,y)
		var pts := PackedVector2Array()
		for i in 8:
			pts.append(p+Vector2.from_angle(i*PI/4)*r*Vector2(0.72,1)*(1.0 if i%2 == 0 else 0.27))
		shape(pts, IVORY)

	func ground() -> void:
		panel(0,0,128,128,TEAL,INK)
		var center := Vector2(64,64)
		# A ring of alternating long and short rays, faint enough to recede at deck size.
		if k >= 0.6:
			for i in 32:
				var v := Vector2.from_angle(i*TAU/32)
				var reach := 57.0 if i%2 == 0 else 50.0
				line(center+v*23,center+v*reach,Color("9fcfaa32"),2.3 if i%2 == 0 else 0.9)
			page.draw_arc(origin+center*k,51*k,0,TAU,64,Color("edd48c46")*ink,k,true)
		for sx in [-1,1]:
			for sy in [-1,1]:
				var p := center+Vector2(sx,sy)*59
				for i in 3:
					var length := 9+i*5
					line(p-Vector2(length*sx,0),p-Vector2(0,length*sy),ETCH)
				line(p,p-Vector2(30*sx,0),GOLD,1.4)
				line(p,p-Vector2(0,30*sy),GOLD,1.4)

	# The two halves of the spearhead have different facets. The spine follows
	# a quadratic arc so the tip always points along the curve's final tangent.
	func arrow(x: float, y: float, cx: float, cy: float, tx: float, ty: float, width := 6.0) -> void:
		var a := Vector2(x,y)
		var c := Vector2(cx,cy)
		var tip := Vector2(tx,ty)
		var dir := c.direction_to(tip)
		var base := tip-dir*width*1.9
		var normal := Vector2(-dir.y,dir.x)*width*1.46
		var points := PackedVector2Array()
		for i in 15:
			var t := i/14.0
			points.append(origin+a.lerp(c,t).lerp(c.lerp(base,t),t)*k)
		page.draw_polyline(points, INK*ink, (width+2.5)*k, true)
		page.draw_polyline(points, GOLD*ink, width*k, true)
		page.draw_polyline(points, IVORY*ink, width*0.38*k, true)
		var tail := base-dir*width*0.66
		shape([tip,tail+normal,base],GOLD)
		shape([tip,tail-normal,base],IVORY)
		line(tail+normal,tip,BRONZE,1.1)

	func number(label: String, x: float, y: float, size: int, color := IVORY) -> void:
		var font: Font = page.mono
		var pixels := maxi(6,roundi(size*k))
		var w := font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x
		var p := origin+Vector2(x,y+size*0.36)*k-Vector2(w/2,0)
		if color != INK:
			page.draw_string_outline(font,p,label,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels,maxi(1,roundi(4*k)),INK*ink)
			page.draw_string(font,p+Vector2(0,2*k),label,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels,BRONZE*ink)
		page.draw_string(font,p,label,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels,color*ink)

	# Direction is encoded three ways: palette, carved chevron and down hatching.
	# An uncoloured outline is an unaffected neighbour or the prior magnitude.
	func candle(x: float, top: float, bottom: float, width: float, direction: int, label := "") -> void:
		var left := x-width/2
		var right := x+width/2
		var h := bottom-top
		var mid := (top+bottom)/2
		var wick := clampf(width*0.46,5,11)
		if direction == 0:
			line(Vector2(x,top-wick),Vector2(x,bottom+wick),ETCH,2)
			panel(left,top,width,h,Color("617871"),Color("26464a"))
			page.draw_rect(Rect2(origin+Vector2(left,top)*k,Vector2(width,h)*k),ETCH*ink,false,k,true)
			return
		var color: Color = page.up_color if direction > 0 else page.down_color
		var edge := color.lerp(IVORY,0.74)
		line(Vector2(x,top-wick),Vector2(x,bottom+wick),INK,5)
		line(Vector2(x,top-wick),Vector2(x,bottom+wick),edge,2.6)
		panel(left-1.5,top-1.5,width+3,h+4,INK)
		panel(left,top,width,h,edge,color.darkened(0.28))
		panel(left+1.6,top+1.6,width-3.2,h-3.2,color.lightened(0.13),color.darkened(0.12))
		line(Vector2(right-2.5,top+2),Vector2(right-2.5,bottom-1),Color("071e2259"),2.8)
		line(Vector2(left+3,top+3),Vector2(left+3,bottom-3),Color("fff1bc6e"),1.5)
		if direction < 0 and label == "" and k >= 0.6:
			for i in range(5,int(h)-2,4):
				line(Vector2(left+2,top+i),Vector2(right-2,top+i),Color("07181c40"))
		if label != "":
			number(label,x,mid,roundi(minf(width*1.12,h*0.79)),INK)
		elif width >= 14 and h >= 16:
			var r := minf(width*0.29,h*0.31)
			var a := Vector2(x,mid-direction*r*0.64)
			var b := Vector2(x,mid+direction*r*0.08)
			shape([a,b+Vector2(r,direction*r*0.61),b,b+Vector2(-r,direction*r*0.61)],INK)

	func flip() -> void:
		candle(41,43,85,26,-1)
		candle(87,43,85,26,1)
		line(Vector2(59,84),Vector2(69,44),ETCH,2)
		arrow(21,46,51,-5,106,40,7)
		arrow(107,82,77,133,22,88,7)

	func double_up() -> void:
		candle(29,72,102,18,1)
		candle(95,42,102,24,1)
		arrow(19,56,34,9,98,27,7)
		number("×2",52,55,34)
		star(62,91,7)

	func copy(reverse: bool) -> void:
		var direction := -1 if reverse else 1
		candle(30,44,88,22,direction)
		candle(98,44,88,22,direction)
		arrow(47,66,64,66,82,66,6)
		if reverse:
			arrow(14,41,34,2,68,39)
			arrow(68,92,36,126,14,93)
		else:
			for y in [39,93]:
				for i in 3:
					line(Vector2(47+i*6,y+i*4-4),Vector2(78,y+i*4-4),GOLD if i == 1 else ETCH,1.6)
			star(98,23,7)
			star(30,108,6)

	func follow() -> void:
		candle(24,66,94,17,1)
		candle(64,38,94,25,1)
		candle(104,51,94,17,1)
		arrow(57,25,25,19,23,52)
		arrow(71,25,91,10,105,38)
		line(Vector2(24,107),Vector2(104,107),GOLD,2)
		star(64,108,6)

	func pivot() -> void:
		candle(20,46,79,12,0)
		line(Vector2(36,23),Vector2(36,105),GOLD,2)
		star(36,22,7)
		star(36,106,7)
		candle(55,44,71,15,-1)
		candle(81,52,91,16,1)
		candle(105,43,69,15,-1)
		arrow(47,30,80,7,115,32,5.5)
		arrow(115,89,95,121,47,96,5.5)

	func mirror() -> void:
		candle(64,25,103,22,1)
		candle(29,52,80,16,-1)
		candle(99,48,76,16,1)
		arrow(47,38,15,22,16,58,5)
		arrow(16,75,18,103,47,91,5)
		arrow(81,38,113,22,112,53,5)
		arrow(112,70,110,103,81,91,5)

	func limit() -> void:
		candle(37,33,100,34,1,"9")
		line(Vector2(15,21),Vector2(61,21),GOLD,4)
		line(Vector2(21,15),Vector2(55,15),IVORY,1.3)
		candle(91,50,82,20,-1)
		arrow(68,47,86,10,112,43,5.5)
		arrow(112,87,91,120,68,85,5.5)

	func rally() -> void:
		candle(26,69,101,18,1)
		candle(62,75,98,14,0)
		candle(98,46,101,20,1)
		arrow(17,52,64,72,110,17,6)
		number("+2",48,32,33)
		star(78,70,5)

	func absorb() -> void:
		candle(34,32,99,30,1,"+")
		candle(96,81,99,23,-1,"1")
		arrow(102,66,95,14,56,46,7)
		for i in 3:
			line(Vector2(69+i*4,56+i*5),Vector2(84+i*2,56+i*5),ETCH,1.5)
		star(64,85,7)

	func front() -> void:
		candle(30,42,100,24,1)
		for x in [61,83,105]: candle(x,73,100,13,0)
		arrow(110,55,98,5,28,27,7)
		number("+4",72,48,31)

	func spread() -> void:
		for x in [21,64,107]: candle(x,43,85,18,-1)
		for s in [-1,1]:
			arrow(52 if s < 0 else 76,64,64+s*21,64,64+s*32,64,4.8)
			line(Vector2(21,64+s*35),Vector2(107,64+s*35),ETCH,1.5)
		star(64,29,7)
		star(64,99,7)

	func pair() -> void:
		candle(42,28,69,23,1)
		candle(86,41,69,23,-1)
		arrow(18,83,18,64,18,42,5)
		arrow(110,31,110,56,110,79,5)
		number("×2",64,98,39)

	func damp() -> void:
		candle(64,33,100,23,1)
		for x in [25,103]:
			candle(x,81,100,22,-1,"1")
			arrow(x,37,x,52,x,69,5.5)
		# The protective chevron spans both shortened neighbours.
		line(Vector2(18,31),Vector2(64,14),GOLD,3)
		line(Vector2(64,14),Vector2(110,31),GOLD,3)

	func ends() -> void:
		for x in [43,85]: candle(x,60,83,11,0)
		for x in [21,64,107]: candle(x,48,96,15,1)
		arrow(60,36,41,9,18,35,5.5)
		arrow(68,36,87,9,110,35,5.5)
		for x in [21,107]:
			line(Vector2(x-9,109),Vector2(x+9,109),GOLD,3.5)

	func twins() -> void:
		candle(27,46,82,20,1)
		candle(101,46,82,20,-1)
		arrow(18,35,56,1,109,35)
		arrow(110,93,72,127,19,93)
		number("+3",64,64,30)

	func fix() -> void:
		for x in [36,92]:
			candle(x,38,90,28,1,"6")
		for y in [59,69]:
			line(Vector2(55,y),Vector2(73,y),IVORY,4)
		for y in [24,104]:
			line(Vector2(22,y),Vector2(106,y),GOLD,2)
			star(64,y,8)


static func paint(d: Node2D, id: String, rect: Rect2, tint: Color = Color.WHITE) -> void:
	var p := Plate.new(d,rect,tint)
	p.ground()
	match id:
		"flip": p.flip()
		"double": p.double_up()
		"echo": p.copy(false)
		"follow": p.follow()
		"pivot": p.pivot()
		"mirror": p.mirror()
		"limit": p.limit()
		"rally": p.rally()
		"absorb": p.absorb()
		"invert": p.copy(true)
		"front": p.front()
		"spread": p.spread()
		"pair": p.pair()
		"damp": p.damp()
		"ends": p.ends()
		"twins": p.twins()
		"fix": p.fix()
