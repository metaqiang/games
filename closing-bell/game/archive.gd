extends RefCounted
## A read-only record of items acquired in real runs. The six discoveries keep
## their own save keys so an old constellation never has to be earned twice.
const Market := preload("res://market.gd")
const Stars := preload("res://epiphany.gd")
const Pix := preload("res://pixel_ui.gd")
const Hand := preload("res://hand.gd")


const TABS := ["交易单", "藏品", "隐星"]
const BOUNDS := Rect2(139,74,1162,662)
const STAR_HINT := Stars.HINTS
const COLS := 6
const PAPER := Pix.PEARL
const INK := Pix.HOLLOW
const MIST := Pix.SOFT
const GOLD := Pix.GILT
const GRID := Color("695739")

var page := 0
var index := 0


static func sanitize(raw: Variant) -> Array[String]:
	var clean: Array[String] = []
	if not raw is Array: return clean
	var valid := {}
	for row: Array in Market.CARDS: valid["card:" + row[0]] = true
	for row: Array in Market.RELICS: valid["relic:" + row[0]] = true
	for id: Variant in raw:
		if id is String and valid.has(id) and not clean.has(id):
			clean.append(id)
	return clean


static func _size(p: int) -> int:
	match p:
		0: return Market.CARDS.size()
		1: return Market.RELICS.size()
	return Stars.ORDER.size()


static func _has(d: Node2D, p: int, i: int) -> bool:
	match p:
		0: return d.archive_ids.has("card:" + Market.CARDS[i][0])
		1: return d.archive_ids.has("relic:" + Market.RELICS[i][0])
	return d.stars.has(Stars.ORDER[i])


static func _count(d: Node2D, p: int) -> int:
	var total := 0
	for i in _size(p):
		if _has(d,p,i): total += 1
	return total


func open(d: Node2D, start_page := 0) -> void:
	_select_page(d, start_page)


func _select_page(d: Node2D, p: int) -> void:
	page = posmod(p, TABS.size())
	index = 0
	for i in _size(page):
		if _has(d,page,i):
			index = i
			break
	d.hover = ""
	d.queue_redraw()


func act(d: Node2D, id: String) -> void:
	if id == "arc_close":
		d._action("close")
		return
	if id.begins_with("arc_tab_"):
		var requested := id.trim_prefix("arc_tab_")
		if requested.is_valid_int() and requested.to_int() >= 0 and requested.to_int() < TABS.size():
			_select_page(d,requested.to_int())
	elif id.begins_with("arc_entry_"):
		var requested := id.trim_prefix("arc_entry_")
		if requested.is_valid_int() and requested.to_int() >= 0 and requested.to_int() < _size(page):
			index = requested.to_int()
			d.queue_redraw()


func key_input(d: Node2D, key: int) -> void:
	d.hover = ""
	var count := _size(page)
	match key:
		KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER: d._action("close")
		KEY_1, KEY_2, KEY_3: _select_page(d, key-KEY_1)
		KEY_Q, KEY_PAGEUP: _select_page(d,page-1)
		KEY_TAB, KEY_E, KEY_PAGEDOWN: _select_page(d,page+1)
		KEY_LEFT, KEY_A: index = posmod(index-1,count)
		KEY_RIGHT, KEY_D: index = posmod(index+1,count)
		KEY_UP, KEY_W:
			if index >= COLS: index -= COLS
			else: index += COLS * floori((count-1-index)/float(COLS))
		KEY_DOWN, KEY_S:
			index = index+COLS if index+COLS < count else index%COLS
	d.queue_redraw()


# Small atlas cache avoids submitting hundreds of individual rectangles per
# entry per frame; the full-size stamp uses the exact same printer.
func _stamp(d: Node2D, i: int, pos: Vector2, size: float) -> void:
	match page:
		0: d._item_tile({"kind":"card","id":Market.CARDS[i][0]},pos.x,pos.y,size)
		1: d._item_tile({"kind":"relic","id":Market.RELICS[i][0]},pos.x,pos.y,size)
		2:
			var center := pos + Vector2.ONE * (size*.5)
			var scale := size/72.
			for k in i+3:
				var point := center + Vector2.UP.rotated(TAU*k/(i+3))*size*.44
				d.draw_line(center,point,Color(GOLD,.48),maxf(1.,scale),true)
				d.draw_circle(point,2.2*scale,PAPER)
			Pix.star(d,center.x,center.y,15.*scale,20.*scale,GOLD)
			Pix.diamond(d,center.x,center.y,4.*scale,PAPER)


func _sealed(d: Node2D, center: Vector2, scale: float) -> void:
	var shape := Color("20372c")
	match page:
		0:
			var frame := Rect2(center-Vector2(23,30)*scale,Vector2(46,60)*scale)
			Pix.rounded(d,frame,shape,4*scale,GRID)
			Pix.rounded(d,frame.grow(-4*scale),Color.TRANSPARENT,2*scale,Color(Pix.RIM,.52))
			for sign_y in [-1,1]:
				Pix.diamond(d,center.x,center.y+sign_y*18*scale,2*scale,Pix.RIM)
		1:
			d.draw_circle(center,26.*scale,shape,true,-1,true)
			for radius in [22.,26.]:
				d.draw_arc(center,radius*scale,0,TAU,64,GRID,1.4,true)
		2:
			Pix.star(d,center.x,center.y,26.*scale,31.*scale,GRID)
			Pix.star(d,center.x,center.y,23.*scale,28.*scale,shape)
	d._mid("?",center.x-16*scale,center.y+8*scale,32*scale,roundi(21*scale),MIST,d.face)


func _detail(d: Node2D, i: int) -> void:
	var known := _has(d,page,i)
	var routes: bool = not d._running() or d.game.has_routes()
	var label := "未收录"
	var rule := ""
	if page==2:
		var key: String = Stars.ORDER[i]
		if known: label = Stars.CATALOG[key].name
		rule = Stars.CATALOG[key].note if known else STAR_HINT[key]
	elif known:
		var row: Array = Market.CARDS[i] if page==0 else Market.RELICS[i]
		label = row[1]
		rule = Hand.description(d.game._item(row,"card" if page==0 else "relic"))
	elif page==1:
		if routes:
			rule = d.tr_text("拍卖行") + "\n" + d.tr_text("藏品售价 $%d" % int(Market.DISTRICTS.auction_price))
		else: rule = "偶尔出现在收盘奖励中。\n选中后收录。"
	else:
		var starter: bool = Market.CARDS[i][0] in Market.DISTRICTS.open_pool if routes else i<Market.STARTER_COUNT
		rule = "开局拿到或收盘时选中。" if starter else "收盘时选中这张牌。"
	var panel := Rect2(883,227,358,426)
	var light := known and page==0
	var text := INK if light else PAPER
	var accent := Hand.BRASS if light else GOLD
	if light: Hand.stock(d,panel,9,Color("fff1d5"),accent)
	else: Pix.rounded(d,panel,INK,9,accent if known else GRID)
	d._mid("%02d" % (i+1),899,269,42,21,accent if known else MIST,d.mono)
	if known: _stamp(d,i,Vector2(966,259),192)
	else: _sealed(d,Vector2(1062,357),2.65)
	d._mid(label,904,511,316,35,text if known else MIST,d.face)
	d._line(903,535,1221,535,Color(accent,.57))
	var lines: PackedStringArray = d.tr_text(rule).split("\n")
	for j in lines.size():
		var y := 601 - (lines.size()-1)*14 + j*28
		d._mid(lines[j],898,y,328,22,text,d.ui)


func paint(d: Node2D) -> void:
	Pix.enamel(d,BOUNDS)
	d._text("收藏图鉴",198,155,41,PAPER,d.face,528)
	var full := _size(0)+_size(1)+_size(2)
	d._right("%d / %d" % [d.archive_ids.size()+d.stars.size(),full],1060,154,173,29,GOLD,d.mono)
	d._button("arc_close","返回  Esc",1090,110,161,57,"bare",21)
	d._line(198,184,1241,184,GRID)
	for p in TABS.size():
		var rect := Rect2(198+p*218,221,207,57)
		var id := "arc_tab_%d" % p
		d.zones[id] = rect
		var on: bool = p == page
		var c := GOLD if on else PAPER
		Pix.key(d,id,rect,Pix.CAP,7,on)
		d._text(TABS[p],rect.position.x+13,258,22,c,d.bold,99)
		d._right("%d / %d" % [_count(d,p),_size(p)],rect.end.x-10,257,79,18,c,d.mono)
	var active := index
	var y0 := 295 + (3-ceili(_size(page)/float(COLS)))*59
	for i in _size(page):
		var area := Rect2(198+(i%COLS)*109,y0+(i/COLS)*120,98,105)
		var id := "arc_entry_%d" % i
		d.zones[id] = area
		if d.hover == id: active = i
	for i in _size(page):
		var box: Rect2 = d.zones["arc_entry_%d" % i]
		var ink := GOLD if active==i else GRID
		Pix.rounded(d,box,Pix.KEY_HOT if active==i else INK,7,ink,2 if active==i else 1)
		if _has(d,page,i): _stamp(d,i,box.get_center().floor()-Vector2.ONE*32,64.)
		else: _sealed(d,box.get_center(),1.)
	_detail(d,active)
	d._mid("1   2   3    ·    切换分类",198,697,643,17,MIST,d.ui)
