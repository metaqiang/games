extends RefCounted

## A four-night page of the city ledger. The same map can be opened during a
## trade to plan the next fork. Merely viewing a node never spends anything.
const Pix = preload("res://pixel_ui.gd")
const MAP = preload("res://financial_district.png")
const INK := Color("341807")
const FAINT_INK := Color(.10,.05,.025,.23)
const RED := Color("8e240c")
const GOLD := Color("ffda93")
const TEAL := Color("112a1e")
const LABELS := {
	"vault": "金库", "exchange": "交易所", "press": "印务局", "wire": "电报局", "insurance": "保险行",
	"auction": "拍卖行", "clearing": "清算所", "bell": "查账"
}
const START := Vector2(756, 657)
const FIRST := [Vector2(536,462), Vector2(756,462), Vector2(976,462)]
const LEGACY_FIRST := [Vector2(631,462), Vector2(881,462)]
const DISTRICTS := ["vault","exchange","press"]
const SECOND := [Vector2(426,263), Vector2(646,263), Vector2(866,263), Vector2(1086,263)]
const LEGACY_SECOND := [Vector2(506,263), Vector2(756,263), Vector2(1006,263)]
const AUDIT := Vector2(756,83)
static var _wash: GradientTexture2D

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

static func _parchment(c: Node2D, area: Rect2) -> void:
	var on_desk := c.get_parent() is SubViewport
	var zoom := 1.13 if on_desk else 1.0
	var scale := maxf(area.size.x / MAP.get_width(), area.size.y / MAP.get_height()) * zoom
	var size := MAP.get_size() * scale
	var shift := Vector2(36.0, 6.0) if on_desk else Vector2.ZERO
	c.draw_texture_rect(MAP,Rect2(area.get_center()-size*.5+shift,size),false,Color("c8a97e") if on_desk else Color("d7bd99"))
	# Leave the engraved buildings, compass and outer folds untouched.
	if not _wash:
		_wash = GradientTexture2D.new()
		_wash.width = 256
		_wash.height = 256
		_wash.fill = GradientTexture2D.FILL_RADIAL
		_wash.fill_from = Vector2(.5,.5)
		_wash.fill_to = Vector2(1.,.5)
		_wash.gradient = Gradient.new()
		_wash.gradient.offsets = PackedFloat32Array([0.,.59,1.])
		_wash.gradient.colors = PackedColorArray([Color("edbd7a91"),Color("edbd7a80"),Color("edbd7a00")])
	c.draw_texture_rect(_wash,Rect2(202,-150,1108,1108),false,Color(1,1,1,.62 if on_desk else 1.))
	if on_desk:
		c.draw_rect(area.grow(-2),Color("2b1607c8"),false,4.)
		c.draw_rect(area.grow(-9),Color("4c2b1078"),false,1.5)

static func _draw_mid(d: Node2D, c: Node2D, s: String, x: float, y: float, width: float, sz: int, color: Color, font: Font) -> void:
	if c == d:
		d._mid(s, x, y, width, sz, color, font)
		return
	var text: String = d.tr_text(s).replace("\n", " ")
	var length := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	if length > width:
		sz = maxi(9, floori(sz * width / length))
		while sz > 9 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > width:
			sz -= 1
	var at := Vector2(x, y).round()
	if (font == d.mono or font == d.face) and sz >= 22 and color.get_luminance() > 0.53:
		c.draw_string(font, at + Vector2(0, 1.0), text, HORIZONTAL_ALIGNMENT_CENTER, width, sz, Color("061718bc"))
	c.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, sz, color)

static func _path(c: Node2D, lower: Vector2, upper: Vector2, state: String) -> void:
	# Leave room for the upper seal's caption. Fan the incoming paths
	# slightly apart so lines never pile up below the same name.
	var dx := lower.x-upper.x
	var end := upper+Vector2(dx*.18,76.)
	var p := lower+Vector2(-.38*dx,-54.)
	var q := end+Vector2(.16*dx,36.)
	var count := maxi(1,roundi(lower.distance_to(end)/16.))
	var trail := PackedVector2Array()
	var marks := PackedVector2Array()
	for i in count:
		var t := float(i)/count
		var length := (.60+.06*sin(i*2.4+dx))/count
		trail.append(lower.bezier_interpolate(p,q,end,t))
		marks.append(trail[-1])
		marks.append(lower.bezier_interpolate(p,q,end,minf(1.,t+length)))
	trail.append(end)
	match state:
		"visited":
			# Committed walked route: solid bold crimson track with a fine gold core.
			c.draw_polyline(trail,Color("f5ca876e"),12.5,true)
			c.draw_polyline(trail,Color("7a1c0b"),6.0,true)
			c.draw_polyline(trail,Color("f4c572b8"),1.6,true)
		"hover_next":
			# Hovered selectable branch: radiant gold-framed crimson dashes + arrowhead.
			c.draw_polyline(trail,Color("ffd88088"),13.,true)
			c.draw_multiline(marks,Color("b52b0e"),5.2,true)
			_arrow_head(c, trail[-2], end, Color("b52b0e"), Color("ffe29c"), 9.5)
		"option":
			# Available clickable branch: clear emerald dashes + directional arrowhead.
			c.draw_polyline(trail,Color("f5ca8774"),11.,true)
			c.draw_multiline(marks,Color("164733"),4.4,true)
			_arrow_head(c, trail[-2], end, Color("164733"), Color("f5d28b"), 7.8)
		"future_lit":
			# Preview of the onward link beyond a hovered option (distinct from walked solid).
			c.draw_polyline(trail,Color("f5ca8744"),9.,true)
			c.draw_multiline(marks,Color("6e3a16aa"),3.2,true)
		"future":
			c.draw_polyline(trail,Color("f5ca8734"),8.,true)
			c.draw_multiline(marks,Color("4a270e68"),2.8,true)
		_:
			# Missed / unreachable route: faint ghost line receding into the parchment.
			c.draw_multiline(marks,Color(.15,.08,.04,.13),2.2,true)

static func _arrow_head(c: Node2D, prev: Vector2, tip: Vector2, fill: Color, rim: Color, sz: float) -> void:
	var dir := (tip - prev).normalized()
	if dir.length_squared() < 0.001: return
	var perp := Vector2(-dir.y, dir.x)
	var pts := PackedVector2Array([
		tip + dir * 2.5,
		tip - dir * sz * 1.35 + perp * sz * 0.72,
		tip - dir * sz * 0.85,
		tip - dir * sz * 1.35 - perp * sz * 0.72
	])
	c.draw_colored_polygon(pts, fill)
	c.draw_polyline(pts + PackedVector2Array([pts[0]]), rim, 1.3, true)

static func _stroke(c: Node2D, xy: Array, color: Color) -> void:
	var points := PackedVector2Array()
	for i in range(0, xy.size(), 2):
		points.append(Vector2(xy[i],xy[i+1]))
	c.draw_polyline(points,color,2.2,true)

# Small copperplate line art, drawn in the local space of each token.
static func _symbol(c: Node2D, place: String, ink: Color) -> void:
	match place:
		"vault":
			_stroke(c, [-18,-7, 0,-17, 18,-7, 18,-5, -18,-5, -18,-7], ink)
			for x in [-13,-4,4,13]: _stroke(c, [x,-3, x,10], ink)
			_stroke(c, [-16,12, 16,12], ink)
			_stroke(c, [-19,16, 19,16], ink)
		"exchange":
			_stroke(c, [-7,-14, -17,-12, -12,16, -6,14], ink)
			_stroke(c, [-4,-16, 16,-16, 16,16, -4,16, -4,-16], ink)
			_stroke(c, [6,-6, 11,0, 6,6, 1,0, 6,-6], ink)
		"press":
			_stroke(c,[-12,-6, -12,-17, 12,-17, 12,-6],ink)
			_stroke(c,[-12,8, -18,8, -18,-6, 18,-6, 18,8, 12,8],ink)
			_stroke(c,[-12,2, 12,2, 12,17, -12,17, -12,2],ink)
			_stroke(c,[-7,7, 7,7],ink)
			_stroke(c,[-7,12, 2,12],ink)
		"wire":
			_stroke(c, [-18,-12, 18,-12, 18,12, -18,12, -18,-12, 0,3, 18,-12], ink)
			for x in [-1,1]: _stroke(c, [18*x,12, 5*x,0], ink)
		"insurance":
			_stroke(c, [-14,-12, 0,-17, 14,-12, 14,-1, 11,8, 0,17, -11,8, -14,-1, -14,-12], ink)
			_stroke(c, [-8,-2, -2,5, 8,-6], ink)
		"auction":
			_stroke(c, [-15,-5, -1,-19, 10,-8, -4,6, -15,-5], ink)
			_stroke(c, [-11,-1, 3,-15], ink)
			_stroke(c, [1,2, 16,17, 19,14, 4,-1], ink)
			_stroke(c, [-17,17, -17,12, 4,12, 4,17, -17,17], ink)
		"clearing":
			c.draw_circle(Vector2.ZERO,17,ink,false,2.2,true)
			_stroke(c, [-8,9, 8,-9], ink)
			for i in [-1,1]: c.draw_circle(Vector2(7*i,7*i),2.5,ink,false,2.2,true)
		"bell":
			_stroke(c, [-18,10, -13,5, -11,-7, -8,-12, -4,-14, 4,-14, 8,-12, 11,-7, 13,5, 18,10, -18,10], ink)
			c.draw_circle(Vector2(0,-16),2.6,ink,true,-1,true)
			c.draw_arc(Vector2(0,11),4.0,0,PI,16,ink,2.2,true)
		_:
			for i in [-1,0,1]:
				var p := Vector2(i*10, -i*5)
				c.draw_line(p-Vector2(0,12),p+Vector2(0,12),ink,1.6,true)
				c.draw_rect(Rect2(p-Vector2(3,6),Vector2(6,12)),ink)

static func _pin(d: Node2D, c: Node2D, out_zones: Dictionary, out_caps: Dictionary, center: Vector2, place: String, title: String,
		slot: int, state: String, lit := false, pulse := 0.5) -> void:
	var active := slot >= 0
	var id := "route%d" % slot if active else "place_" + place
	var width := clampf(d.bold.get_string_size(d.tr_text(title),HORIZONTAL_ALIGNMENT_LEFT,-1,23).x+16.,108.,198.)
	out_zones[id] = Rect2(center.x-width*.5,center.y-48.,width,124.)
	if active: out_caps[id] = true
	if lit and active and not d.calm: center.y -= 4.
	if state == "dead":
		# Unreachable / missed node: muted translucent seal receding into the map.
		var dr := 29.
		c.draw_circle(center,dr,Color("c8a67558"),true,-1,true)
		for seg in 14:
			var a0 := TAU * seg / 14.
			c.draw_arc(center,dr+1.5,a0,a0+TAU*0.042,4,Color(INK,.36 if lit else .26),1.6,true)
		c.draw_set_transform(center,0,Vector2.ONE*(dr/39.))
		_symbol(c,place,Color(INK,.44 if lit else .30))
		c.draw_set_transform_matrix(Transform2D.IDENTITY)
		_draw_mid(d,c,title,center.x-width*.5,center.y+62.,width,21,Color(INK,.54 if lit else .38),d.bold)
		return
	var is_current := state == "current"
	var is_visited := state == "visited" or is_current
	var is_option := state == "option"
	var dark := is_option or is_visited or place=="bell"
	var r := 37. if (is_option or is_current) else (34. if dark else 32.)
	# Soft outer aura rings distinguish "you are here" and "clickable next stops".
	if is_current:
		var glow_r := r + 8.5 + 2.2 * pulse
		c.draw_circle(center,glow_r+4.,Color(GOLD,.18+.08*pulse),true,-1,true)
		c.draw_arc(center,glow_r,0,TAU,48,Color(GOLD,.82),2.4,true)
		c.draw_arc(center,r+4.5,0,TAU,48,Color("9e240b",.85),1.8,true)
	elif is_option:
		var opt_r := r + (8.0 if lit else 5.5 + 1.8 * pulse)
		c.draw_circle(center,opt_r+3.,Color(GOLD,.26 if lit else (.12+.07*pulse)),true,-1,true)
		c.draw_arc(center,opt_r,0,TAU,48,Color(GOLD,.96 if lit else (.52+.22*pulse)),2.6 if lit else 1.8,true)
	var field := Color("6e2314") if state == "visited" else (RED if is_current else (Color("a22b10") if (is_option and lit) else (TEAL if dark else Color("eabc72"))))
	var ink := GOLD if dark else INK
	c.draw_circle(center+Vector2(1,4),r+2,Color("33190899"),true,-1,true)
	c.draw_circle(center,r+2,INK,true,-1,true)
	c.draw_circle(center,r,GOLD if (lit or is_current) else (Color("d7a148") if is_option else Color("bc8132")),true,-1,true)
	c.draw_circle(center,r-4,field,true,-1,true)
	c.draw_circle(center,r-7,ink,false,1.1,true)
	c.draw_arc(center,r-1.5,3.6,5.6,40,GOLD,1.4,true)
	c.draw_set_transform(center,0,Vector2.ONE * (r/37.))
	_symbol(c,place,ink)
	c.draw_set_transform_matrix(Transform2D.IDENTITY)
	if is_visited:
		# Gilt wax checkmark stamp on every visited station.
		var badge := center + Vector2(28,-25)
		c.draw_circle(badge,13.,INK,true,-1,true)
		c.draw_circle(badge,11.,GOLD if is_current else Color("d8aa5b"),true,-1,true)
		c.draw_polyline(PackedVector2Array([badge+Vector2(-5.5,0.5),badge+Vector2(-1.2,4.8),badge+Vector2(5.8,-4.5)]),INK,2.6,true)
	elif active and (not d.controls.pad or lit):
		var number := center+Vector2(30,-24)
		c.draw_circle(number,14.5,INK,true,-1,true)
		c.draw_circle(number,12.5,Color("fff0bf") if lit else GOLD,true,-1,true)
		_draw_mid(d,c,"A" if d.controls.pad else str(slot+1),number.x-11,number.y+7,22,19,INK,d.mono)
	c.draw_texture_rect(_wash,Rect2(center.x-width*.72,center.y+32.,width*1.44,49.),false)
	_draw_mid(d,c,title,center.x-width*.5,center.y+65.,width,23,RED if is_current else INK,d.bold)

static func _summary(d: Node2D, c: Node2D, out_zones: Dictionary, out_caps: Dictionary, peek: bool, place: String, place_state: String = "") -> void:
	var g: RefCounted = d.game
	var x := 39.0
	var y := 274.0 if peek else 210.0
	var w := 263.0
	Pix.enamel(c,Rect2(x,y,w,244 if peek else 354))
	_draw_mid(d,c,"第 %d 夜" % g.day if peek else "第 %02d 夜收盘" % g.day,x+18,y+52,w-36,25,GOLD,d.face)
	_draw_mid(d,c,"资金  $%d" % g.capital,x+18,y+90,w-36,22,Pix.PEARL,d.bold)
	if not peek:
		var last_pnl: int = g.last.get("pnl", 0)
		_draw_mid(d,c,d._money(last_pnl),x+18,y+132,w-36,29,d._amount_color(last_pnl),d.prize)
		var btn := Rect2(x+26,y+150,w-52,44)
		out_zones["details"] = btn
		out_caps["details"] = true
		var hot: bool = d.hover == "details"
		Pix.rounded(c, btn, Pix.KEY_HOT if hot else Pix.KEY_FACE, 6, Pix.GILT if hot else Pix.RIM, 2 if hot else 1)
		_draw_mid(d,c,"收盘明细",btn.position.x+8,btn.get_center().y+7,btn.size.x-16,18,Pix.PEARL if hot else Color("f7e6c3"),d.bold)
	if peek and place.is_empty(): place = g.service()
	var title: String = LABELS.get(place,"盘后行程")
	var tip: String = _tip(g,place)
	match place:
		"", "start", "bell":
			if peek or not place.is_empty():
				title = "第 %d 夜目标" % (g.act*4)
				tip = "$%d" % g.target
			else:
				tip = "点击地点直接前往"
		"exchange": tip = "一张旧牌换一张新牌"
		"press": tip = "每次打出，结算 +$%d" % g.UPGRADE_BONUS
		"vault": tip = "领 $%d，直接进入下一夜" % int(g.DISTRICTS.vault_cash)
	var status_tag := ""
	var status_col := GOLD
	match place_state:
		"current":
			status_tag = "当前位置"
			status_col = GOLD
		"visited":
			status_tag = "已走过"
			status_col = Color("d8b27c")
		"option":
			status_tag = "可选前往"
			status_col = Color("74e89c")
		"dead":
			status_tag = "本轮不可达"
			status_col = Color("b58a6d")
	var line := y+(109 if peek else 213)
	c.draw_line(Vector2(x+31,line),Vector2(x+w-31,line),Color(GOLD,.45))
	_draw_mid(d,c,title,x+18,line+39,w-36,24,GOLD,d.face)
	if not status_tag.is_empty():
		_draw_mid(d,c,status_tag,x+18,line+70,w-36,16,status_col,d.bold)
		_draw_mid(d,c,tip,x+18,line+102,w-36,19,Pix.PEARL if place_state != "dead" else Color(Pix.PEARL, .68),d.bold)
	else:
		_draw_mid(d,c,tip,x+18,line+78,w-36,20,Pix.PEARL,d.bold)

static func _close(d: Node2D, c: Node2D, out_zones: Dictionary, out_caps: Dictionary, bounds: Rect2) -> void:
	var at := Vector2(bounds.end.x-48,bounds.position.y+48)
	out_zones["close"] = Rect2(at-Vector2(27,27),Vector2(54,54))
	out_caps["close"] = true
	for side in [-1,1]:
		var arm := Vector2(side*10,10)
		c.draw_line(at-arm,at+arm,Color("271400bd"),6,true)
		c.draw_line(at-arm,at+arm,Color.WHITE if d.hover=="close" else GOLD,3,true)

# Route commands use local ordinals. Map positions and logs use absolute columns.
static func _cursor(d: Node2D) -> int:
	if d.hover.begins_with("place_"): return -1
	if d.hover.begins_with("route") and d.hover.to_int() < d.game.route_lanes().size():
		return d.hover.to_int()
	return maxi(0,d.game.route_cursor) if d.controls.pad else d.game.route_cursor

static func _pin_rect(d: Node2D, center: Vector2, title: String) -> Rect2:
	var width := clampf(d.bold.get_string_size(d.tr_text(title),HORIZONTAL_ALIGNMENT_LEFT,-1,23).x+16.,108.,198.)
	return Rect2(center.x-width*.5,center.y-48.,width,124.)

static func layout_zones(d: Node2D, peek: bool, area := Rect2(0, 0, 1440, 810)) -> Dictionary:
	var g: RefCounted = d.game
	var out_zones := {}
	var out_caps := {}
	if not g.has_routes() or g.act < 1: return {"zones": out_zones, "caps": out_caps}
	var first_day: int = (g.act - 1) * 4 + 1
	var step: int = 0 if peek else g.day - first_day + 1
	var lanes: Array = g.districts[g.act-1]
	var options: Array = [] if peek else g.route_lanes()
	var first := FIRST if g.has_piles() else LEGACY_FIRST
	var second := SECOND if lanes.size()==4 else LEGACY_SECOND
	for i in second.size():
		var slot := options.find(i) if step==2 else -1
		var lane: String = str(lanes[i])
		var id: String = "route%d" % slot if slot >= 0 else "place_" + lane
		out_zones[id] = _pin_rect(d, second[i], LABELS[lane])
		if slot >= 0: out_caps[id] = true
	for i in first.size():
		var name: String = DISTRICTS[i]
		var slot := i if step==1 else -1
		var id := "route%d" % slot if slot >= 0 else "place_" + name
		out_zones[id] = _pin_rect(d, first[i], LABELS[name])
		if slot >= 0: out_caps[id] = true
	out_zones["place_start"] = _pin_rect(d, START, "第 %d 夜" % first_day)
	out_zones["place_bell"] = _pin_rect(d, AUDIT, d.tr_text("第 %d 夜" % (first_day+3)) + "  " + d.tr_text("查账"))
	if not peek:
		out_zones["details"] = Rect2(65.0, 360.0, 211.0, 44.0)
		out_caps["details"] = true
	else:
		var at := Vector2(area.end.x-48, area.position.y+48)
		out_zones["close"] = Rect2(at-Vector2(27,27), Vector2(54,54))
		out_caps["close"] = true
	return {"zones": out_zones, "caps": out_caps}

static func paint(d: Node2D, peek := false) -> void:
	paint_to(d, d, peek, d.zones, d.key_caps)

static func paint_to(d: Node2D, c: Node2D, peek: bool, out_zones: Dictionary, out_caps: Dictionary) -> void:
	var g: RefCounted = d.game
	if not g.has_routes() or g.act < 1: return
	var area: Rect2 = d._bounds() if c == d else Rect2(0, 0, 1440, 810)
	_parchment(c, area)
	var first_day: int = (g.act - 1) * 4 + 1
	var from: int = (g.act - 1) * 2
	var chosen: int = g.route_log[from] if g.route_log.size() > from else -1
	var visited: int = g.route_log[from+1] if g.route_log.size() > from+1 else -1
	var step: int = 0 if peek else g.day - first_day + 1
	var lanes: Array = g.districts[g.act-1]
	var options: Array = [] if peek else g.route_lanes()
	var first := FIRST if g.has_piles() else LEGACY_FIRST
	var second := SECOND if lanes.size()==4 else LEGACY_SECOND
	var place: String = d.hover.trim_prefix("place_") if d.hover.begins_with("place_") else ""
	var cursor := -1 if peek else _cursor(d)
	if cursor >= 0: place = DISTRICTS[cursor] if step==1 else lanes[options[cursor]]
	var pulse := 0.5 if d.calm else (0.5 + 0.5 * sin(d.clock * 3.8))
	var reachable_second: Array = g.service_columns(chosen) if chosen>=0 else range(lanes.size())
	var legacy_press := first.size()==second.size()
	var hovered_first := DISTRICTS.find(place)
	var hovered_second := lanes.find(place)
	var far_link := legacy_press and (chosen==2 or (chosen<0 and (hovered_first==2 or hovered_second==0)))

	# Determine where the player's current standing beacon sits.
	var at_audit: bool = g.day == first_day + 3
	var current_tier: int = 3 if at_audit else (2 if visited >= 0 else (1 if chosen >= 0 else 0))

	# 1. Start -> First tier edges
	for i in first.size():
		var e_state := "dead"
		if chosen >= 0:
			e_state = "visited" if i == chosen else "dead"
		elif step == 1:
			e_state = "hover_next" if i == hovered_first else "option"
		else:
			e_state = "future_lit" if i == hovered_first else "future"
		_path(c, START, first[i], e_state)

	# 2. First tier -> Second tier edges
	for i in first.size():
		var links: Array = g.service_columns(i)
		for j: int in links:
			var e_state := "dead"
			if chosen >= 0:
				if i == chosen:
					if visited >= 0:
						e_state = "visited" if j == visited else "dead"
					elif step == 2:
						e_state = "hover_next" if j == hovered_second else "option"
					else:
						e_state = "future_lit" if j == hovered_second else "future"
				else:
					e_state = "dead"
			else:
				if step == 1 and hovered_first >= 0:
					e_state = "future_lit" if i == hovered_first else "dead"
				else:
					e_state = "future"
			if e_state == "dead" and (far_link or (i==2 and j==0)): continue
			_path(c, first[i], second[j], e_state)

	# 3. Second tier -> Audit edges
	for i in second.size():
		var e_state := "dead"
		if visited >= 0:
			if i == visited:
				e_state = "visited" if at_audit else "future_lit"
			else:
				e_state = "dead"
		elif i in reachable_second:
			if step == 2 and hovered_second >= 0:
				e_state = "future_lit" if i == hovered_second else "future"
			elif step == 1 and hovered_first >= 0:
				e_state = "future_lit" if i in g.service_columns(hovered_first) else "dead"
			else:
				e_state = "future"
		_path(c, second[i], AUDIT, e_state)

	# 4. Draw pins with unambiguous four-state visual hierarchy.
	var place_state := ""
	for i in second.size():
		var slot := options.find(i) if step==2 else -1
		var p_state := "dead"
		if visited >= 0:
			p_state = ("current" if current_tier == 2 else "visited") if i == visited else "dead"
		elif slot >= 0:
			p_state = "option"
		elif i in reachable_second:
			p_state = "future"
		if place == lanes[i]: place_state = p_state
		_pin(d,c,out_zones,out_caps,second[i],lanes[i],LABELS[lanes[i]],slot,p_state,place==lanes[i],pulse)
	for i in first.size():
		var name: String = DISTRICTS[i]
		var slot := i if step==1 else -1
		var p_state := "dead"
		if chosen >= 0:
			p_state = ("current" if current_tier == 1 else "visited") if i == chosen else "dead"
		elif slot >= 0:
			p_state = "option"
		else:
			p_state = "future"
		if place == name: place_state = p_state
		_pin(d,c,out_zones,out_caps,first[i],name,LABELS[name],slot,p_state,place==name,pulse)
	var start_state := "current" if current_tier == 0 else "visited"
	if place == "start": place_state = start_state
	_pin(d,c,out_zones,out_caps,START,"start","第 %d 夜" % first_day,-1,start_state,place=="start",pulse)
	var audit_state := "current" if at_audit else "future"
	if place == "bell": place_state = audit_state
	_pin(d,c,out_zones,out_caps,AUDIT,"bell",d.tr_text("第 %d 夜" % (first_day+3)) + "  " + d.tr_text("查账"),-1,audit_state,place=="bell",pulse)
	_summary(d,c,out_zones,out_caps,peek,place,place_state)
	if peek: _close(d,c,out_zones,out_caps,area)
	elif c == d: d._table_menu()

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
