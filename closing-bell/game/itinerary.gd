extends RefCounted

## A four-night page of the city ledger. The same map can be opened during a
## trade to plan the next fork. Merely viewing a node never spends anything.
const Pix = preload("res://pixel_ui.gd")
const MAP = preload("res://financial_district.png")
const INK := Color("341807")
const PAPER := Color("ffd492")
const RED := Color("802008")
const GOLD := Color("ffda93")
const TEAL := Color("112a1e")
const LABELS := {
	"vault": "金库", "exchange": "交易所", "press": "印务局", "wire": "电报局", "insurance": "保险行",
	"auction": "拍卖行", "clearing": "清算所", "bell": "查账"
}
const START := Vector2(714, 651)
const FIRST := [Vector2(442,449), Vector2(718,449), Vector2(994,449)]
const LEGACY_FIRST := [Vector2(574,449), Vector2(852,449)]
const DISTRICTS := ["vault","exchange","press"]
const SECOND := [Vector2(466,251), Vector2(721,251), Vector2(973,251)]
const AUDIT := Vector2(758,78)

static func _tip(g: RefCounted, place: String) -> String:
	var cfg: Dictionary = g.DISTRICTS
	match place:
		"vault": return "领 $%d" % int(cfg.vault_cash)
		"exchange": return "三选一换牌"
		"press": return "升级一张牌"
		"insurance": return "停手线放宽 %d 点" % int(cfg.insurance_buffer)
		"wire": return "密约奖金 +$%d" % int(cfg.wire_bonus)
		"clearing": return ("×2 / ×4 手续费 −$%d" if g.has_piles() else "双倍手续费 −$%d") % int(cfg.fee_discount)
		"auction":
			# A future stop is an offer, not a judgement on tonight's cash.
			if g.day % 4 == 2 and g.phase == "reward" and g.capital <= int(cfg.auction_price):
				return "资金不足，仅选牌"
			return "藏品售价 $%d" % int(cfg.auction_price)
	return ""

static func _path(d: Node2D, points: PackedVector2Array, focus: bool, masked: bool) -> void:
	if masked:
		d.draw_polyline(points,Color("56311183"),2.5,true)
		return
	d.draw_polyline(points,Color("f6ce89cf"),10 if focus else 8,true)
	d.draw_polyline(points,RED if focus else Color("654221"),6 if focus else 4,true)

static func _stroke(d: Node2D, xy: Array, color: Color) -> void:
	var points := PackedVector2Array()
	for i in range(0, xy.size(), 2):
		points.append(Vector2(xy[i],xy[i+1]))
	d.draw_polyline(points,color,2.2,true)

# Small copperplate line art, drawn in the local space of each token.
static func _symbol(d: Node2D, place: String, ink: Color) -> void:
	match place:
		"vault":
			_stroke(d, [-18,-7, 0,-17, 18,-7, 18,-5, -18,-5, -18,-7], ink)
			for x in [-13,-4,4,13]: _stroke(d, [x,-3, x,10], ink)
			_stroke(d, [-16,12, 16,12], ink)
			_stroke(d, [-19,16, 19,16], ink)
		"exchange":
			_stroke(d, [-7,-14, -17,-12, -12,16, -6,14], ink)
			_stroke(d, [-4,-16, 16,-16, 16,16, -4,16, -4,-16], ink)
			_stroke(d, [6,-6, 11,0, 6,6, 1,0, 6,-6], ink)
		"press":
			_stroke(d,[-12,-6, -12,-17, 12,-17, 12,-6],ink)
			_stroke(d,[-12,8, -18,8, -18,-6, 18,-6, 18,8, 12,8],ink)
			_stroke(d,[-12,2, 12,2, 12,17, -12,17, -12,2],ink)
			_stroke(d,[-7,7, 7,7],ink)
			_stroke(d,[-7,12, 2,12],ink)
		"wire":
			_stroke(d, [-18,-12, 18,-12, 18,12, -18,12, -18,-12, 0,3, 18,-12], ink)
			for x in [-1,1]: _stroke(d, [18*x,12, 5*x,0], ink)
		"insurance":
			_stroke(d, [-14,-12, 0,-17, 14,-12, 14,-1, 11,8, 0,17, -11,8, -14,-1, -14,-12], ink)
			_stroke(d, [-8,-2, -2,5, 8,-6], ink)
		"auction":
			_stroke(d, [-15,-5, -1,-19, 10,-8, -4,6, -15,-5], ink)
			_stroke(d, [-11,-1, 3,-15], ink)
			_stroke(d, [1,2, 16,17, 19,14, 4,-1], ink)
			_stroke(d, [-17,17, -17,12, 4,12, 4,17, -17,17], ink)
		"clearing":
			d.draw_circle(Vector2.ZERO,17,ink,false,2.2,true)
			_stroke(d, [-8,9, 8,-9], ink)
			for i in [-1,1]: d.draw_circle(Vector2(7*i,7*i),2.5,ink,false,2.2,true)
		"bell":
			_stroke(d, [-18,10, -13,5, -11,-7, -8,-12, -4,-14, 4,-14, 8,-12, 11,-7, 13,5, 18,10, -18,10], ink)
			d.draw_circle(Vector2(0,-16),2.6,ink,true,-1,true)
			d.draw_arc(Vector2(0,11),4.0,0,PI,16,ink,2.2,true)
		_:
			for i in [-1,0,1]:
				var p := Vector2(i*10, -i*5)
				d.draw_line(p-Vector2(0,12),p+Vector2(0,12),ink,1.6,true)
				d.draw_rect(Rect2(p-Vector2(3,6),Vector2(6,12)),ink)

static func _pin(d: Node2D, center: Vector2, place: String, title: String, desc: String,
		slot: int, visited: bool, faded: bool, lit := false, primary := false) -> void:
	var active := slot >= 0
	var id := "route%d" % slot
	var r := 40.0 if active or primary else 31.0
	var y := center.y + r + 6
	var w := 228.0 if active or primary else (218.0 if not desc.is_empty() else 176.0)
	var box := Rect2(center.x - w/2, y, w, 40 if desc.is_empty() else 68)
	if active:
		d.zones[id] = Rect2(box.position.x,center.y-r-6,w,box.end.y-center.y+r+6)
		if lit and not d.calm: center.y -= 4.0 + 2.0 * sin(d.clock * 4)
	var dark := active or primary or visited
	var field := RED if visited or lit else (TEAL if dark else (Color("c39b62") if faded else Color("eabc72")))
	var ink := GOLD if dark else INK
	d.draw_circle(center+Vector2(1,6), r+2, Color("331908cf"),true,-1,true)
	d.draw_circle(center,r+2,INK,true,-1,true)
	d.draw_circle(center,r, GOLD if lit else Color("bc8132"),true,-1,true)
	d.draw_circle(center,r-4,field,true,-1,true)
	d.draw_circle(center,r-7,ink,false,1,true)
	d.draw_arc(center,r-1.5,3.6,5.6,40,GOLD,1.3,true)
	var scale_value := r / 37
	d.draw_set_transform(center,0,Vector2.ONE * scale_value)
	_symbol(d, place, ink)
	d.draw_set_transform_matrix(Transform2D.IDENTITY)
	if active:
		var travel := Pix.key(d,id,box,Pix.KEY_FACE,6,lit)
		y += travel
		if not d.controls.pad or lit:
			var number := center + Vector2(32,-27)
			d.draw_circle(number,15,INK,true,-1,true)
			d.draw_circle(number,13,GOLD,true,-1,true)
			d._mid("A" if d.controls.pad else str(slot+1),number.x-11,number.y+7,22,20,INK,d.mono)
	else:
		Pix.rounded(d,box,Color("d2a66c") if faded else PAPER,4,INK,1,4)
	var tint := Pix.PEARL if active else INK
	d._mid(title,box.position.x+8,y+27,w-16,24 if active else 21,tint,d.bold)
	if not desc.is_empty(): d._mid(desc,box.position.x+8,y+54,w-16,19,GOLD if active else INK,d.bold)

static func _summary(d: Node2D, peek: bool, place: String) -> void:
	var g: RefCounted = d.game
	var x := 39.0
	var y := 270.0 if peek else 225.0
	var w := 263.0
	Pix.enamel(d,Rect2(x,y,w,122 if peek else 330))
	d._mid("第 %d 夜" % g.day if peek else "第 %02d 夜收盘" % g.day,x+18,y+52,w-36,25,GOLD,d.face)
	d._mid("资金  $%d" % g.capital,x+18,y+90,w-36,22,Pix.PEARL,d.bold)
	if peek: return
	d._mid(d._money(g.last.pnl),x+18,y+132,w-36,29,d._amount_color(g.last.pnl),d.prize)
	d._button("details","收盘明细",x+26,y+150,w-52,44,"",18)
	d.draw_line(Vector2(x+31,y+213),Vector2(x+w-31,y+213),Color(GOLD,.45))
	var title: String = "选择下夜路线" if place.is_empty() else LABELS[place]
	var tip: String = _tip(g,place)
	match place:
		"": tip = "点击地点直接前往"
		"exchange": tip = "一张旧牌换一张新牌"
		"press": tip = "每次打出，结算 +$%d" % g.UPGRADE_BONUS
		"vault": tip = "领 $%d，直接进入下一夜" % int(g.DISTRICTS.vault_cash)
	d._mid(title,x+18,y+252,w-36,24,GOLD,d.face)
	d._mid(tip,x+18,y+291,w-36,18,Pix.PEARL,d.bold)

# A route command uses a local ordinal, while ink on the map and the
# permanent travel log use absolute columns. The press reaches 0 and 2.
static func _cursor(d: Node2D) -> int:
	if d.hover.begins_with("route") and d.hover.to_int() < d.game.route_lanes().size():
		return d.hover.to_int()
	return maxi(0,d.game.route_cursor) if d.controls.pad else d.game.route_cursor

static func paint(d: Node2D, peek := false) -> void:
	var g: RefCounted = d.game
	if not g.has_routes(): return
	var area: Rect2 = d._bounds()
	var scale := maxf(area.size.x / MAP.get_width(), area.size.y / MAP.get_height())
	var size := MAP.get_size() * scale
	d.draw_texture_rect(MAP,Rect2(area.get_center()-size*0.5,size),false,Color("d7bd99"))
	var first_day: int = (g.act - 1) * 4 + 1
	var from: int = (g.act - 1) * 2
	var chosen: int = g.route_log[from] if g.route_log.size() > from else -1
	var visited: int = g.route_log[from+1] if g.route_log.size() > from+1 else -1
	var step: int = 0 if peek else g.day - first_day + 1
	var cursor := -1 if peek else _cursor(d)
	var lanes: Array = g.districts[g.act-1]
	var options: Array = [] if peek else g.route_lanes()
	var first := FIRST if g.has_piles() else LEGACY_FIRST
	var origin := cursor if step==1 else chosen
	var service: int = options[cursor] if step==2 and cursor>=0 else visited
	var reachable: Array = g.service_columns(origin) if origin>=0 else [0,1,2]
	var place: String = ""
	if cursor>=0: place = DISTRICTS[cursor] if step==1 else lanes[service]
	# Draw the highlighted branch last to keep it continuous at crossings.
	for k in first.size():
		var i := (origin+1+k)%first.size()
		var focus := i==origin
		var dim := not focus and origin>=0
		var at: Vector2 = first[i]
		_path(d,[START,Vector2(lerpf(START.x,at.x,.58),593),at],focus,dim)
		for j: int in g.service_columns(i):
			var path := PackedVector2Array([at,Vector2((at.x+SECOND[j].x)*.5,380),SECOND[j]])
			# Take the long branch under the middle plaque so it never
			# looks like the press leads to the centre service.
			if i==2 and j==0:
				path = PackedVector2Array([at,Vector2(898,379),Vector2(540,379),SECOND[j]])
			var hot := focus and (service<0 or j==service)
			_path(d,path,hot,dim or (service>=0 and not hot))
	for i in SECOND.size():
		var dim := i not in reachable or (visited>=0 and i!=visited)
		_path(d,[SECOND[i],Vector2(547+i*202,192),AUDIT],i==service,dim or (service>=0 and i!=service))
		var slot := options.find(i) if step==2 else -1
		var show_offer := visited<0 and (not dim or step==1)
		_pin(d,SECOND[i],lanes[i],LABELS[lanes[i]],_tip(g,lanes[i]) if show_offer else "",
			slot,i==visited,dim,slot>=0 and slot==cursor)
	for i in first.size():
		var name: String = DISTRICTS[i]
		_pin(d,first[i],name,LABELS[name],_tip(g,name) if chosen<0 else "",i if step==1 else -1,
			i==chosen,chosen>=0 and i!=chosen,step==1 and i==cursor)
	_pin(d,START,"start","第 %d 夜" % first_day,"",-1,true,false)
	_pin(d,AUDIT,"bell",d.tr_text("第 %d 夜" % (first_day+3)) + "  " + d.tr_text("查账"),"目标 $%d" % g.target,-1,g.day==first_day+3,false,false,true)
	_summary(d,peek,place)
	if peek:
		d._button("close", "返回   Esc", 1161, 72, 144, 51, "bare", 21)
		if not g.service().is_empty():
			Pix.enamel(d,Rect2(1033,619,336,130))
			d._mid(LABELS[g.service()],1053,672,296,24,GOLD,d.bold)
			d._mid(_tip(g,g.service()),1053,713,296,20,Pix.PEARL,d.bold)
	else:
		d._table_menu()

static func key_input(d: Node2D, key: int) -> void:
	var count: int = d.game.route_lanes().size()
	var cursor := _cursor(d)
	match key:
		KEY_LEFT,KEY_A,KEY_UP,KEY_W,KEY_RIGHT,KEY_D,KEY_DOWN,KEY_S:
			var step := -1 if key in [KEY_LEFT,KEY_A,KEY_UP,KEY_W] else 1
			d.game.route_cursor = posmod(cursor+step,count) if cursor>=0 else (0 if step<0 else 1)
			d.hover = ""
			d.foley.cue("hover")
			d.queue_redraw()
		KEY_1,KEY_2,KEY_3,KEY_KP_1,KEY_KP_2,KEY_KP_3:
			var index := key - (KEY_KP_1 if key>=KEY_KP_1 else KEY_1)
			if index<count: d._action("route%d"%index)
		KEY_ENTER,KEY_KP_ENTER,KEY_SPACE:
			if cursor>=0: d._action("route%d"%cursor)

static func act(d: Node2D, id: String) -> bool:
	if d.overlay != "": return false
	var g: RefCounted = d.game
	if id == "map" and d.screen == "trade" and g.has_routes():
		d.overlay = "itinerary"
		d.hover = ""
		d.zones.clear()
		d.aim = -1
		d.foley.cue("paper")
		return true
	if d.screen != "reward" or g.phase != "reward": return false
	if id.begins_with("replace") and g.exchanging() and d.pending_spend == "":
		var slot := id.to_int()
		if slot >= 0 and slot < g.hand.size():
			g.replace_slot = slot
			d.foley.cue("click")
		return true
	if not g.needs_route(): return false
	if id in ["route0","route1","route2"]:
		if not g.choose_route(id.to_int()): return true
		d._change()
		d.foley.cue("cash" if g.phase=="trade" else "paper")
		if g.phase == "trade":
			d.night_rewound = false
			d.night_saw_risk = false
			d.best = maxi(d.best,g.capital)
			d.side = 1
			d.stake = 1
			d.screen = "trade"
			d._msg(d.tr_text("金库") + "   +$%d" % int(g.DISTRICTS.vault_cash))
		d._save()
		return true
	return false
