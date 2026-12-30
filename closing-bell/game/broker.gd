extends RefCounted
## The broker and his bell. Coordinates are in an unscaled 720-unit square.
## Joint hierarchy: shoes → hips → collar → head/hat, shoulder → elbow → cuff → wing.
## Printed shapes are cached once. There is no frame-dependent random motion.

const INK := Color("0d171c")
const SHADE := Color("213337")
const NIGHT := Color("090e13")
const PAPER := Color("ffedcc")
const RIM := Color("ffd996")
const RED := Color("e84a2d")
const BRASS := Color("e79a39")
const COPPER := Color("965126")
const CHALK := Color("ffebbc84")
const GRIT := Color("ffefd339")

class Pen:
	var page: Node2D
	var base: Transform2D
	static var plates: Dictionary[String,PackedVector2Array] = {}

	func _init(canvas: Node2D, area: Rect2) -> void:
		page = canvas
		var k := minf(area.size.x,area.size.y)/720.0
		base = Transform2D(0,Vector2(k,k),0,area.get_center()-Vector2(360,330)*k)
		at()

	func at(xform: Transform2D = Transform2D.IDENTITY) -> void:
		page.draw_set_transform_matrix(base*xform)

	# Compact contours: coordinates are straight vertices, a 'c' span is a cubic.
	func trace(path: String) -> PackedVector2Array:
		if plates.has(path):
			return plates[path]
		var pts := PackedVector2Array()
		for segment in path.split("|"):
			var is_curve := segment.begins_with("c")
			var v := segment.trim_prefix("c").split_floats(" ",false)
			if is_curve:
				var start := pts[pts.size()-1]
				var h1 := Vector2(v[0],v[1])
				var h2 := Vector2(v[2],v[3])
				var end := Vector2(v[4],v[5])
				var pieces := clampi(ceili((start.distance_to(h1)+h1.distance_to(h2)+h2.distance_to(end))/13.0),5,26)
				for i in range(1,pieces+1):
					pts.append(start.bezier_interpolate(h1,h2,end,float(i)/pieces))
			else:
				for i in range(0,v.size(),2):
					pts.append(Vector2(v[i],v[i+1]))
		plates[path] = pts
		return pts

	func shape(color: Color, path: String, edge := Color.TRANSPARENT, width := 1.0) -> void:
		var pts := trace(path)
		page.draw_colored_polygon(pts,color)
		if edge.a > 0:
			page.draw_polyline(pts+PackedVector2Array([pts[0]]),edge,width,true)

	func mark(color: Color, width: float, path: String) -> void:
		page.draw_polyline(trace(path),color,width,true)

	func dot(x: float, y: float, radius: float, color: Color) -> void:
		page.draw_circle(Vector2(x,y),radius,color,true,-1,true)

	func slash(a: Vector2, b: Vector2, c: Color, width: float) -> void:
		page.draw_polyline(PackedVector2Array([a,b]),c,width,true)

	# Dry pencil hatching. The broken ends vary on paper, never from frame to frame.
	func hatch(origin: Vector2, stride: Vector2, grain: Vector2, count: int, wash: Color) -> void:
		for i in count:
			var a := origin + stride*i + grain*(0.12*cos(17.3*i))
			var d := grain*(0.52+0.24*sin(9.9*i)+0.20*cos(2.38*i))
			var m := a+d*0.58+Vector2(0.48*sin(9.9*i),-0.7)
			page.draw_polyline(PackedVector2Array([a,m,a+d]),wash,0.7+1.1*(i%5)/4.0,true)


static func _turn(pivot: Vector2, angle: float, shift := Vector2.ZERO) -> Transform2D:
	return Transform2D(angle,pivot+shift-pivot.rotated(angle))


static func _burst(t: float, start: float, peak: float, stop: float) -> float:
	return smoothstep(start,peak,t)*(1.0-smoothstep(peak,stop,t))


static func paint(canvas: Node2D, rect: Rect2, clock: float, pose: String = "idle", progress: float = 0.0) -> void:
	var p := Pen.new(canvas,rect)
	var t := clampf(progress,0.0,1.0)
	var ring := pose == "ring"
	var inhale := sin(clock*2.16)
	var idle_tap := _burst(fposmod(clock,3.2),1.2,1.49,1.84)
	var wind := _burst(t,0,0.31,0.45) if ring else 0.0
	var impact := _burst(t,0.32,0.45,0.74) if ring else 0.0
	var shake := exp(-7.0*(t-0.45))*sin(99.0*(t-0.45)) if ring and t>0.45 else 0.0
	var joy := smoothstep(0.03,0.61,t)+0.15*_burst(t,0.2,0.45,0.64) if pose=="win" else 0.0
	var loss := smoothstep(0.07,0.82,t) if pose=="lose" else 0.0
	# A trade acknowledgement is shorter and smaller than the final bow.
	if pose=="approve": joy = 0.55*_burst(t,0.0,0.26,0.93)
	if pose=="wince": loss = 0.59*_burst(t,0.0,0.3,1.0)
	var lean := 0.008*inhale + wind*0.048 - impact*0.076 + 0.096*joy - 0.095*loss
	var squat := impact*16.0 - wind*6.0 - joy*13.0 + loss*26.0 - 3.3*inhale
	var hip := Vector2(502,501)
	var torso := _turn(hip,lean,Vector2(-impact*7+joy*4,squat))
	var collar := Vector2(388,205)
	var nod := -0.018+0.031*sin(clock*1.67)+0.08*wind-0.16*impact+0.155*joy-0.21*loss
	var head := torso*_turn(collar,nod)
	var plunger := _burst(t,0.405,0.454,0.58) if ring else 0.0
	var rebound := _burst(t,0.48,0.65,0.95) if ring else 0.0
	var wrist := Vector2(232-24*wind+23*joy+109*loss,269+5.5*sin(clock*2.95)+idle_tap*11-53*wind-56*joy+46*loss-25*rebound)
	wrist = wrist.lerp(Vector2(219,318+15*plunger),impact)
	var flick := 0.067*sin(3.1*clock)+wind*0.15+joy*0.29-loss*0.56+0.13*rebound
	# The glove rotates independently of the forearm, squaring up on impact.
	var glove := Transform2D(flick*(1.0-impact),wrist)
	_stage(p,plunger,shake,ring,t,clock)
	_legs(p,torso,joy)
	_coat(p,torso)
	_face(p,head,clock,impact,joy,loss)
	_sleeve(p,torso,wrist,glove,wind,impact,joy,loss,idle_tap)
	p.page.draw_set_transform_matrix(Transform2D.IDENTITY)


static func _stage(p: Pen, down: float, shake: float, ringing: bool, t: float, clock: float) -> void:
	# Two dry brush marks ground the pedestal and shoes.
	p.shape(Color("14111dc9"),"13 678 167 672 327 677 250 680 98 682")
	p.shape(Color("14111dcc"),"293 680 422 671 706 674 673 680 414 682")
	p.mark(INK,1.6,"17 685 158 682 201 683")
	p.mark(INK,1.2,"455 684 678 683")
	# Ebonised pedestal with a dented brass trim.
	p.shape(INK,"109 542 203 542 181 561 171 627 178 646 207 660 243 667 248 677 65 677 72 666 116 657 133 639 135 580",RIM,1.8)
	p.shape(SHADE,"142 565 157 566 154 626 143 647 132 656 140 641")
	p.mark(CHALK,2.2,"137 564 143 580 140 628 133 645")
	p.mark(BRASS,2.5,"76 668 155 665 232 667")
	p.shape(INK,"22 514 300 510 294 538 263 540 253 547 54 548 41 540 25 540",PAPER,2.6)
	p.shape(COPPER,"26 522 297 517 297 523 27 530")
	p.mark(RIM,2.0,"29 522 122 521 200 519")
	p.mark(GRIT,1.6,"39 535 103 532 128 533")
	p.mark(CHALK,1.1,"204 527 270 524")
	p.mark(BRASS,4,"128 557 187 557")
	# The plunger compresses separately. Only the dome vibrates after the strike.
	p.at(Transform2D(0,Vector2(0,down*15)))
	p.shape(INK,"148 351 165 351 167 392 147 392",PAPER,1.8)
	p.mark(RIM,3,"153 355 152 382")
	p.shape(INK,"128 345|c127 337 182 335 183 344|185 353|c175 360 140 360 129 354",RIM,2.1)
	p.shape(BRASS,"130 346 132 342 155 340 179 341 181 344 171 349 143 350")
	p.mark(PAPER,3.0,"134 344 151 342 164 342")
	p.at(_turn(Vector2(156,483),shake*0.072))
	p.shape(INK,"44 482 54 472|c59 430 74 380 133 374|139 367 174 366 181 374|c236 380 254 421 262 470|272 482 271 491 42 492",PAPER,3.5)
	p.shape(BRASS,"54 480 62 465|c73 407 99 379 155 378|c215 376 245 421 255 472|260 478")
	p.shape(COPPER,"137 379|c189 397 180 467 166 478|257 478|c247 412 211 368 137 379")
	p.shape(INK,"172 384|c213 410 201 461 192 473|243 471|c237 421 209 396 172 384")
	p.shape(PAPER,"77 458|c81 417 109 392 138 388|c122 403 109 432 109 454|91 464 94 449 85 461")
	p.mark(PAPER,2.6,"118 450 123 427 129 413")
	p.mark(RIM,3.3,"196 394|c229 410 241 442 244 455")
	p.mark(PAPER,2.1,"140 371 165 370")
	p.mark(RIM,2,"68 475 180 471 197 472")
	p.mark(INK,1.6,"68 466 82 463")
	p.hatch(Vector2(197,470),Vector2(3.5,-1),Vector2(12,-19),10,Color("ffcd7965"))
	p.hatch(Vector2(157,388),Vector2(4,0.45),Vector2(20,41),7,Color("ffcc755a"))
	p.hatch(Vector2(126,462),Vector2(4,-1),Vector2(-1,-43),10,Color("ffe59552"))
	p.at()
	p.shape(INK,"41 487 271 484 283 490 289 513 28 517 30 497",RIM,2)
	p.shape(BRASS,"35 498 39 492 275 489 279 494 202 498 130 497")
	p.mark(PAPER,2,"37 496 94 494")
	p.mark(CHALK,2.0,"51 506 128 505 162 507 183 506")
	var glint := _burst(fposmod(clock+0.75,4.7),1.6,1.93,2.33)
	if glint > 0.01:
		p.at(Transform2D(0.18,Vector2.ONE*glint,0,Vector2(97,403)))
		p.shape(PAPER,"-24 0 -4 -4 0 -32 3 -4 20 -1 4 3 0 29 -3 4")
		p.at()
	if ringing and t > 0.45 and t < 0.89:
		var energy := _burst(t,0.45,0.53,0.89)
		for i in 6:
			var vector := Vector2.RIGHT.rotated(-2.92+i*0.541)
			var pos := Vector2(157,473)+vector*(111+42*(t-0.45))
			p.slash(pos,pos+vector*29*energy,PAPER,5*energy)
			p.slash(pos+Vector2(3,4),pos+Vector2(3,4)+vector*22*energy,INK,2*energy)


static func _legs(p: Pen, torso: Transform2D, joy: float) -> void:
	var foot_l := Vector2(425,656)
	var foot_r := Vector2(573,657)
	var knee_l := Vector2(397-joy*12,569)
	var knee_r := Vector2(545,573)
	# The feet stay planted while the knees flex.
	for points: Array in [[torso*Vector2(461,470),knee_l,foot_l],[torso*Vector2(566,468),knee_r,foot_r]]:
		var path := PackedVector2Array(points)
		p.page.draw_polyline(path,RIM,15.0,true)
		p.page.draw_polyline(path,NIGHT,12.0,true)
		p.slash(points[1].lerp(points[2],0.7),points[2],PAPER,8.0)
	p.shape(NIGHT,"439 654 442 673 405 677 336 675|c321 673 327 661 342 660|390 655 413 639 423 660",RIM,2.1)
	p.mark(PAPER,2.9,"336 667 343 663 366 661")
	p.shape(NIGHT,"586 650 590 674 477 675|c465 670 475 660 488 658|542 654 563 641 573 662",RIM,2)
	p.mark(PAPER,2,"477 665 491 662 513 659")
	p.mark(BRASS,2.2,"402 649 413 654")
	p.mark(BRASS,2.2,"549 651 560 656")
	p.mark(CHALK,1.2,"372 673 422 671")
	p.mark(CHALK,1.1,"523 670 559 670")


static func _coat(p: Pen, torso: Transform2D) -> void:
	p.at(torso)
	# A rounded, impossibly wide shoulder breaks into two knife-sharp tails.
	p.shape(INK,"353 179|c442 150 652 183 677 303|c696 397 616 432 613 465|627 551 578 516 585 539 554 514 403 510|c382 474 356 407 338 376|c307 316 290 215 353 179",RIM,3.0)
	p.shape(SHADE,"408 177|c571 179 665 227 672 317|c621 223 529 225 460 229")
	p.hatch(Vector2(499,191),Vector2(4.1,1.4),Vector2(-37,51),31,Color("ffefbf2e"))
	p.hatch(Vector2(616,232),Vector2(2.4,2.6),Vector2(-16,20),13,Color("ffd49158"))
	p.shape(NIGHT,"401 480|c485 467 595 455 620 417|610 455 617 519 574 492 583 509 534 494 411 501")
	p.shape(PAPER,"332 200 400 187|c447 202 456 339 428 438|c378 335 356 274 332 200")
	p.shape(Color("d6b580"),"345 204 389 196 424 214 394 250")
	p.shape(NIGHT,"360 216 382 209 392 223 387 237 427 317 423 382 397 340 380 238 367 236",NIGHT,2)
	p.shape(SHADE,"381 238 414 322 421 367 399 335")
	p.mark(RED,3.5,"381 236 394 287 400 317")
	p.mark(PAPER,1.5,"368 219 380 216")
	p.shape(SHADE,"328 199 344 207 390 351 360 315 327 278 340 269 314 255")
	p.shape(INK,"390 186 433 167 489 241 452 252 480 264 424 439 419 402|c434 329 428 235 390 186")
	p.mark(CHALK,2.3,"433 170 485 240 454 250 479 264 438 391")
	p.mark(CHALK,1.0,"463 260 475 266 453 329")
	p.mark(RIM,3.1,"459 181|c536 185 641 224 663 277")
	p.mark(CHALK,1.5,"528 198 573 211 602 224")
	p.mark(CHALK,1.2,"637 240 662 266 673 298")
	p.mark(GRIT,1.4,"379 434 412 503 459 504")
	p.mark(GRIT,1.7,"601 454 605 480 605 501")
	p.mark(BRASS,4.2,"496 451 562 443")
	p.mark(CHALK,1.8,"501 459 529 456")
	p.dot(430,466,8,BRASS)
	p.dot(431,467,4,NIGHT)
	p.dot(428,462,1.6,PAPER)
	# Analog pencil scratches follow the direction of the cloth.
	p.hatch(Vector2(491,422),Vector2(4.9,-0.3),Vector2(23,-36),21,Color("dfac603a"))
	p.hatch(Vector2(611,425),Vector2(2.7,-3.8),Vector2(-28,0.8),15,Color("9ab3a831"))
	p.mark(GRIT,1.25,"447 478 453 465 458 463")
	p.mark(GRIT,1.35,"462 476 466 467")
	p.mark(GRIT,1.2,"472 478 488 464")
	p.mark(GRIT,1.2,"583 480 592 463")
	p.mark(CHALK,1.4,"617 499 619 525")
	p.mark(CHALK,1.0,"625 406 646 377 650 368")
	p.mark(CHALK,2.1,"661 353 666 336")
	p.mark(PAPER,2.9,"666 287 671 301 672 325")
	p.mark(PAPER,1.5,"348 188 325 205 313 228")


static func _face(p: Pen, head: Transform2D, clock: float, impact: float, joy: float, loss: float) -> void:
	p.at(head)
	# Torch-shaped tail feathers at the nape echo the tails of the evening coat.
	p.shape(INK,"277 129|c290 70 390 38 434 118|448 144 431 138 454 165 432 159 446 184 399 177 386 207 361 209 321 173 300 171",RIM,2)
	p.shape(INK,"294 124|c296 81 324 73 372 78|c416 82 428 100 436 142|445 170 402 172 380 197 320 179")
	p.mark(PAPER,2.8,"307 118|c310 94 341 77 383 84")
	p.mark(RIM,1.7,"436 128 447 142 435 138")
	p.shape(SHADE,"372 119 402 112 429 137 414 132 433 159 392 145 391 154 367 139")
	p.mark(CHALK,1.5,"409 121 424 136 412 130")
	p.mark(GRIT,1.1,"401 135 418 144")
	# Long hooked bill. The lower mandible opens on the winning pose.
	p.at(head*_turn(Vector2(323,157),-0.14*joy))
	p.shape(NIGHT,"204 166 313 139 333 161 302 187 262 181",PAPER,2.0)
	p.mark(RED,3.0,"256 170 286 169 308 163")
	p.at(head)
	p.shape(INK,"155 211|c180 137 236 117 307 121|331 149|c269 171 192 151 155 211",RIM,3.0)
	p.shape(SHADE,"170 186|c197 149 245 135 293 132|267 144 277 146 224 151")
	p.mark(PAPER,3.3,"177 177|c207 135 265 124 288 126")
	p.mark(CHALK,1.3,"202 157 219 146 239 140")
	p.mark(BRASS,2.2,"201 169 265 158 292 158 318 151")
	p.shape(NIGHT,"252 139 264 134 271 136 265 139")
	p.mark(CHALK,1.4,"253 140 267 140 273 137")
	# Monocle, eye, moving pupil and brow.
	p.dot(346,128,31,BRASS)
	p.dot(346,128,27,NIGHT)
	p.mark(PAPER,2.3,"317 128|c317 110 335 95 349 98")
	var lid := maxf(_burst(fposmod(clock,4.7),3.58,3.65,3.79),impact)
	if lid < 0.78:
		var scale_y := 1.0-lid
		p.at(head*Transform2D(0,Vector2(1,scale_y),0,Vector2(0,130*(1.0-scale_y))))
		if loss>0.53:
			p.shape(PAPER,"325 129|c341 130 352 126 365 118|c366 146 338 150 325 129")
		else:
			p.shape(PAPER,"323 122|c337 119 353 121 365 112|c361 146 333 151 323 122")
		var look := _burst(fposmod(clock,6.6),2.05,2.32,3.21)
		var iris := Vector2(338+look*8+3*loss,131+loss*4-joy*3)
		p.dot(iris.x,iris.y,9-loss*2,RED)
		p.dot(iris.x-2,iris.y,5.3-loss,NIGHT)
		p.dot(iris.x-3,iris.y-3,2.0,PAPER)
		p.at(head)
	else:
		p.mark(PAPER,2.8,"324 129 343 132 362 124")
	p.at(head*_turn(Vector2(346,107),loss*0.74-joy*0.15,Vector2(0,-joy*4)))
	p.shape(NIGHT,"310 113 364 94 371 103 329 118")
	p.mark(PAPER,2.1,"319 111 342 107 363 98")
	p.at(head)
	p.mark(BRASS,2.5,"371 131 396 129 407 133")
	p.mark(BRASS,2.1,"372 142|c378 192 428 204 439 156")
	for i in 5:
		var v := Vector2(372,142).bezier_interpolate(Vector2(378,192),Vector2(428,204),Vector2(439,156),0.18*i+0.11)
		p.dot(v.x,v.y,2.4,RIM)
	# The slanted pork-pie hat lags slightly when the beak dips.
	p.at(head*_turn(Vector2(374,77),impact*0.08+loss*0.13-joy*0.04))
	p.shape(NIGHT,"290 57 332 60 333 14|c382 6 436 26 458 45|428 91 470 116|c466 126 363 101 301 77",RIM,2.7)
	p.shape(SHADE,"339 19|c380 12 431 36 452 45|c431 57 366 36 339 19")
	p.hatch(Vector2(356,28),Vector2(3.4,1.3),Vector2(-9,24),20,Color("cfdda829"))
	p.shape(RED,"333 48|c366 61 412 77 439 74|431 89 377 80 332 64")
	p.mark(PAPER,2.3,"339 18 358 16 400 25")
	p.mark(PAPER,1.8,"301 64 335 68 373 81")
	p.mark(GRIT,1.4,"348 28 344 48 353 34")
	p.mark(GRIT,1.2,"357 32 352 53")
	p.mark(CHALK,1.7,"438 50 442 49 428 68")


static func _sleeve(p: Pen, torso: Transform2D, wrist: Vector2, glove: Transform2D, wind: float, impact: float, joy: float, loss: float, idle_tap: float) -> void:
	var shoulder := torso*Vector2(576,298)
	var elbow := Vector2(465+wind*5+joy*6,381+impact*17-60*wind-25*joy+loss*23)
	# Each segment scales along the bone only, so cuff and shoulder retain volume.
	var upper := elbow-shoulder
	p.at(Transform2D(upper.angle(),Vector2(upper.length()/140,1),0,shoulder))
	p.shape(INK,"-49 -50|c-104 -18 -77 73 -19 74|76 63 156 46 165 -35 138 -57",SHADE,2.2)
	p.mark(CHALK,1.9,"-52 -46|c-84 -13 -70 65 -19 70")
	p.mark(GRIT,1.6,"-49 -37 -58 -13 -54 20")
	p.mark(GRIT,1.5,"7 60 25 60 56 54")
	p.mark(GRIT,1.0,"33 52 60 49 72 45")
	p.mark(GRIT,1.5,"97 -43 126 -51")
	p.hatch(Vector2(-58,33),Vector2(3.7,0.9),Vector2(39,-45),29,Color("bbc9aa26"))
	p.hatch(Vector2(-64,17),Vector2(1.9,2.2),Vector2(20,-26),17,Color("f6d29d38"))
	var lower := wrist-elbow
	p.at(Transform2D(lower.angle(),Vector2(lower.length()/250,1),0,elbow))
	p.shape(INK,"-60 -7|c-55 -75 21 -71 83 -58|201 -37 217 -34 214 35 84 47 14 48|c-25 48 -57 41 -60 -7")
	p.mark(CHALK,2.1,"-45 -40|c-12 -75 47 -60 85 -56|214 -32")
	p.mark(RIM,2.7,"109 -51 158 -42 209 -35")
	p.mark(GRIT,1.4,"-34 -36 0 -53 44 -54")
	p.mark(GRIT,1.5,"58 -52 82 -49 136 -37")
	p.mark(GRIT,1.4,"48 37 108 33 142 28")
	p.mark(SHADE,4,"91 48 198 38 212 38")
	p.hatch(Vector2(-26,-47),Vector2(4.5,0.24),Vector2(35,17),25,Color("f8d59226"))
	p.hatch(Vector2(71,44),Vector2(4.1,-0.33),Vector2(20,-30),25,Color("98b8b127"))
	p.shape(PAPER,"207 -34 248 -23 254 22 209 36",INK,2.2)
	p.shape(Color("d4a770"),"213 -29 246 -22 247 -15 214 -18")
	p.dot(225,-4,7.4,INK)
	p.dot(224,-5,4.0,BRASS)
	for i in 3:
		p.dot(146+19*i,-15,5.1,BRASS)
		p.dot(145+19*i,-14,2.6,NIGHT)
	# Three feather-fingers. The index reaches the head of the spring at frame .45.
	p.at(glove*_turn(Vector2(-37,7),0.16*wind-0.27*idle_tap*(1.0-impact)-0.11*loss))
	p.shape(INK,"-25 -9 -43 -1 -70 18 -63 22 -45 19 -21 7",PAPER,2.2)
	p.at(glove)
	p.shape(INK,"17 -18|c-23 -36 -73 -33 -97 -13|-114 4 -102 5 -85 -5 -63 -4 -81 0 -94 18 -78 14 -64 8 -51 6 -39 1 -20 17 15 14",PAPER,2.2)
	p.mark(CHALK,1.5,"-79 -14 -44 -21 -20 -16")
	p.mark(GRIT,1.3,"-48 -3 -25 -7 6 3")
	p.mark(BRASS,4.4,"-36 -24 -33 -12")
	p.dot(-39,-25,5.2,RED)
	p.mark(PAPER,1.4,"-45 -27 -38 -30")
