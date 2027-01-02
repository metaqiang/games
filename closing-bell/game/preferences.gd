extends RefCounted
## Inventory, settings and setup share the monitor's 840 × 480 raster. All input
## geometry is in glass coordinates until the desk projects it.
const Handbook := preload("res://handbook.gd")
const PAGES := {"menu":"设置","language":"语言","setup":"新开局","palette":"涨跌颜色","confirm":"另开一局？","deck":"牌库"}
const RASTER := Vector2(840,480)
const CLOSE := Rect2(718,32,78,40)
const BLACK := Color("030a06")
const GREEN := Color("74e89c")
const FAINT := Color("579675")
const RULE := Color("28573e")
const AMBER := Color("efb752")
const SWITCH_LABELS := ["全部声音","背景音乐","全屏显示","减少动态效果","局内引导","涨跌颜色"]
const COMMANDS := {"controls":"操作说明","help":"玩法练习","archive":"收藏图鉴","deck":"牌库","seed_copy":"复制局码",
	"daily":"每日同局","study":"静桌残局","quit":"退出游戏","title":"保存并返回首页"}
const SHORTCUTS := {"mute":"M","full":"F","teaching":"G","help":"H","deck":"TAB","language":"L"}
const SWITCHES := ["mute","music","full","calm","teaching","palette_toggle"]
static var _studio_fish: ImageTexture

# Boot and desk receive input at different points in the transition. In both
# places consume Alt+Enter before normal Enter can activate a menu item.
static func fullscreen_key(event: InputEvent) -> bool:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return false
	return event.keycode in [KEY_F, KEY_F11] or (event.alt_pressed and event.keycode in [KEY_ENTER, KEY_KP_ENTER])

static func is_fullscreen(mode: Window.Mode) -> bool:
	return mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]

static func fills_screen(window: Window) -> bool:
	return is_fullscreen(window.mode)

# Match Borrowed Moonlight. Let the window manager choose the safe display
# area and restore the previous window instead of emulating a desktop-sized
# window above the menu bar. Mac's space change completes asynchronously.
static func toggle_fullscreen(window: Window) -> void:
	window.mode = Window.MODE_WINDOWED if fills_screen(window) else Window.MODE_FULLSCREEN

# Bottom-right studio signature sits in the expanded viewport, not at the
# edge of the narrower 1440x810 gameplay-safe rectangle. It is not clickable.
static func credit(d: Node2D) -> void:
	if not _studio_fish:
		_studio_fish = ImageTexture.create_from_image(d.Marquee.Finbone.fish())
	var label := "Finbone   ·   v%s" % ProjectSettings.get_setting("application/config/version")
	var width: float = ceilf(d.ui.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x) + 2.0
	var at: Vector2 = (d._bounds().end - Vector2(width + 58,49)).round()
	d.draw_texture_rect(_studio_fish,Rect2(at,Vector2(24,24)),false,Color.WHITE)
	d._text(label,at.x + 34,at.y + 18,16,Color("e1d9c6"),d.ui,width)

static func _links_for(d: Node2D) -> Array[String]:
	var entries: Array[String] = ["controls","help","archive"]
	if d.screen != "title":
		entries.append("deck")
		if not d.RunSetup.share(d).is_empty(): entries.append("seed_copy")
	else:
		entries.append_array(["daily","study"])
	entries.append("language")
	return entries

static func _footer_for(d: Node2D) -> Array[String]:
	var entries: Array[String] = ["quit"]
	if d.screen != "title": entries.append("title")
	return entries

# Derive neighbours from the same rows used to draw the monitor. The positions
# still work on the first input frame, before zones have been painted, and
# when a legacy save has no share-code button.
static func _next(d: Node2D, key: int) -> String:
	var links := _links_for(d)
	var footer := _footer_for(d)
	var current: String = d.hover
	var step := -1 if key in [KEY_LEFT,KEY_A,KEY_UP,KEY_W] else 1
	var horizontal := key in [KEY_LEFT,KEY_A,KEY_RIGHT,KEY_D]
	if current=="close":
		if horizontal: return footer.back() if step<0 else footer.front()
		return links.front() if step>0 else links.back()
	if current in footer:
		var next := footer.find(current)+step
		if horizontal: return footer[next] if next>=0 and next<footer.size() else "close"
		if step>0: return "close"
		return links.back() if current=="title" else SWITCHES.back()
	if current not in links and current not in SWITCHES:
		if key in [KEY_UP,KEY_W]: return "close"
		if key in [KEY_RIGHT,KEY_D]: return links.front()
		return SWITCHES.front()
	var from: Array = SWITCHES if current in SWITCHES else links
	var to: Array = links if current in SWITCHES else SWITCHES
	var i := from.find(current)
	if horizontal:
		return to[roundi(float(i) * (to.size()-1) / (from.size()-1))]
	if i + step < 0: return "close"
	if i + step >= from.size(): return footer.front() if current in SWITCHES else footer.back()
	return from[i + step]

static func menu_input(d: Node2D, event: InputEvent) -> bool:
	var key: int
	if event is InputEventKey and event.pressed and not event.echo:
		key = event.keycode
	elif event is InputEventJoypadButton and event.pressed:
		d.controls.pad = true
		match event.button_index:
			JOY_BUTTON_DPAD_UP: key = KEY_UP
			JOY_BUTTON_DPAD_DOWN: key = KEY_DOWN
			JOY_BUTTON_DPAD_LEFT: key = KEY_LEFT
			JOY_BUTTON_DPAD_RIGHT: key = KEY_RIGHT
			JOY_BUTTON_A: key = KEY_ENTER
			JOY_BUTTON_B, JOY_BUTTON_START: key = KEY_ESCAPE
			_: return false
	else:
		if event is InputEventMouseMotion or event is InputEventMouseButton:
			d.set_meta(&"terminal_focus","")
		return false
	if d.overlay == "language":
		if key not in [KEY_LEFT,KEY_A,KEY_RIGHT,KEY_D,KEY_UP,KEY_W,KEY_DOWN,KEY_S,KEY_ENTER,KEY_KP_ENTER,KEY_SPACE,KEY_ESCAPE]:
			return false
		d._clear_drag()
		d.languages.key_input(d,key)
		if d.overlay == "language": d.foley.cue("hover")
		return true
	if d.overlay == "palette":
		if key in [KEY_LEFT,KEY_A,KEY_UP,KEY_W]:
			d.hover = "red_up"
		elif key in [KEY_RIGHT,KEY_D,KEY_DOWN,KEY_S]:
			d.hover = "green_up"
		elif key in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE,KEY_ESCAPE]:
			d._clear_drag()
			d._action("close" if key == KEY_ESCAPE else ("green_up" if d.hover == "green_up" else "red_up"))
			return true
		else:
			return false
		d._clear_drag()
		d.foley.cue("hover")
		d.queue_redraw()
		return true
	if key in [KEY_LEFT,KEY_A,KEY_RIGHT,KEY_D,KEY_UP,KEY_W,KEY_DOWN,KEY_S]:
		d._clear_drag()
		d.hover = _next(d,key)
		d.set_meta(&"terminal_focus",d.hover)
		d.foley.cue("hover")
	elif key in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE,KEY_ESCAPE]:
		d._clear_drag()
		# Mouse hover alone must not turn Enter into an accidental Quit.
		var focused: String = d.get_meta(&"terminal_focus","")
		d._action("close" if key == KEY_ESCAPE or focused == "" or focused != d.hover else focused)
	else:
		return false
	d.queue_redraw()
	return true

static func _stroke(d: Node2D, c: Vector2, points: PackedVector2Array, color: Color) -> void:
	for i in points.size(): points[i] += c
	d.draw_polyline(points,color,1.9,true)

# The rules booklet also appears on the desk and the title screen.
static func _icon(d: Node2D, _which: String, c: Vector2, color: Color) -> void:
	for sx in [-1,1]:
		_stroke(d,c,[Vector2(0,-6),Vector2(5*sx,-8),Vector2(12*sx,-8),Vector2(12*sx,8),Vector2(5*sx,8),Vector2(0,10)],color)
	d.draw_line(c+Vector2(0,-6),c+Vector2(0,10),color,1.9,true)

static func _label(green: bool) -> String:
	return "绿涨红跌" if green else "红涨绿跌"

# Shared by the texture, the projected pointer targets and the 2D test desk.
# Query it independently of _draw so input is ready on the first menu frame.
static func terminal_zones(d: Node2D) -> Dictionary:
	var boxes := {"close":CLOSE}
	if d.overlay=="deck": return boxes
	if d.overlay == "setup":
		for i in d.Market.DIFFICULTIES.size(): boxes["difficulty%d"%i]=Rect2(246+184*i,95,176,46)
		for i in d.Market.MAX_CANDLES-d.Market.MIN_CANDLES+1:
			boxes["candles%d"%(d.Market.MIN_CANDLES+i)]=Rect2(246+92*i,156,84,46)
		boxes["seed_field"]=Rect2(45,309,521,51)
		boxes["seed_clear"]=Rect2(573,309,60,51)
		boxes["seed_paste"]=Rect2(641,309,151,51)
		boxes["begin_run"]=Rect2(226,396,388,46)
		return boxes
	if d.overlay == "confirm":
		boxes["cancel_confirm"]=Rect2(45,396,353,46)
		boxes["confirm"]=Rect2(438,396,354,46)
		return boxes
	if d.overlay == "palette":
		boxes["red_up"]=Rect2(58,126,345,202)
		boxes["green_up"]=Rect2(437,126,345,202)
		return boxes
	if d.overlay == "language":
		var cols: int = d.Languages.COLS
		var step := 756.0/cols
		for i in d.Languages.CODES.size():
			boxes["lang_"+d.Languages.CODES[i]] = Rect2(44+(i%cols)*step,116+floori(float(i)/cols)*80,step-8,56)
		return boxes
	for i in SWITCHES.size():
		boxes[SWITCHES[i]] = Rect2(44,91+i*47,412,43)
	var links := _links_for(d)
	var pitch := 282.0/links.size()
	for i in links.size():
		boxes[links[i]] = Rect2(488,91+roundf(pitch*(i+.5))-24,308,43)
	var footer := _footer_for(d)
	var span := 376.
	for i in footer.size():
		boxes[footer[i]] = Rect2(424+span*(i-footer.size()*.5),396,span-8,46)
	return boxes

static func _status(d: Node2D) -> String:
	if d.save_error: return "存档写入失败，请检查磁盘空间"
	if d.alert_time > 0: return d.alert
	if d.screen != "title": return d.game.setup_label()
	return "FINBONE  /  V%s" % ProjectSettings.get_setting("application/config/version")

static func terminal_signature(d: Node2D) -> String:
	if d.overlay=="deck":
		var g=d.game
		return str([d.overlay,d.locale,d.hover,d.holding_key,g.has_piles(),
			g.deck.hash(),g.hand.hash(),g.draw_pile.size(),g.discard_pile.hash(),g.relics.hash()])
	# Do not repaint an idle terminal each frame. Include window mode because
	# macOS completes a fullscreen switch asynchronously, after input returns.
	return str([d.overlay,d.screen,d.locale,d.languages.cursor,d.controls.pad,d.hover,
		d.holding_key,d.press_key,d.muted,d.music_on,fills_screen(d.get_window()),
		d.calm,d.teaching,d.green_up,_status(d),d.alert_time>0,d.save_error,d.preparing!=null,
		d.next_difficulty,d.next_candles,d.next_daily,d.seed_version,d.seed_text,d.seed_focus,
		d.overlay=="setup" and d.seed_focus and fmod(d._now(),1.)<.65])

static func _write(canvas: Node2D, font: Font, text: String, x: float, y: float,
		width: float, ink: Color, size := 32, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	# The 12-pixel fallback alphabet has a taller body than the Latin ROM.
	# Fit the actual translated run, keeping headings on the same baseline.
	var required := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size)
	if required.y > size*1.15: size = roundi(size*.75)
	while size>12 and font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x>width:
		size -= 1
	canvas.draw_string(font,Vector2(roundf(x),roundf(y+size*.30)),text,align,width,size,ink)

static func _focus(d: Node2D, canvas: Node2D, r: Rect2, id: String, focused: bool) -> Color:
	if not focused: return GREEN
	canvas.draw_rect(r,GREEN if d.holding_key and d.press_key==id else AMBER)
	return BLACK

static func _shortcut(d: Node2D, canvas: Node2D, id: String, right: float, y: float, ink: Color) -> float:
	var key: String = SHORTCUTS.get(id,"")
	if d.controls.pad or key=="": return 0
	var width := 60.0 if key.length()>1 else 36.0
	_write(canvas,d.terminal,"["+key+"]",right-width,y,width,ink,26,HORIZONTAL_ALIGNMENT_RIGHT)
	return width+10

static func _switches(d: Node2D, canvas: Node2D, boxes: Dictionary) -> void:
	var states := [not d.muted,d.music_on,fills_screen(d.get_window()),d.calm,d.teaching]
	for i in SWITCHES.size():
		var id: String = SWITCHES[i]
		var r: Rect2 = boxes[id]
		var y := r.get_center().y
		var lit: bool = d.hover==id
		var ink := _focus(d,canvas,r,id,lit)
		if lit: _write(canvas,d.terminal,">",r.position.x+8,y,18,ink)
		var label: String = d.tr_text(SWITCH_LABELS[i])
		if id=="palette_toggle":
			_write(canvas,d.terminal,label,72,y,169,ink)
			if lit: canvas.draw_rect(Rect2(242,y-18,30,36),BLACK)
			for j in 2:
				var p := Vector2(251+j*12,y+4*j-2)
				var c: Color = d.up_color if j==0 else d.down_color
				canvas.draw_rect(Rect2(p-Vector2(1,13),Vector2(2,26)),c)
				canvas.draw_rect(Rect2(p-Vector2(4,8),Vector2(8,16)),c)
			_write(canvas,d.terminal,d.tr_text(_label(d.green_up)),280,y,163,ink,29,HORIZONTAL_ALIGNMENT_RIGHT)
			continue
		var extra := _shortcut(d,canvas,id,324,y,ink if lit else FAINT)
		_write(canvas,d.terminal,label,72,y,252-extra,ink)
		var state: bool = states[i]
		var color := ink if lit else (AMBER if state else FAINT)
		_write(canvas,d.terminal,"[     ]",339,y,104,color,34,HORIZONTAL_ALIGNMENT_CENTER)
		_write(canvas,d.terminal,"ON" if state else "OFF",339,y,104,color,34,HORIZONTAL_ALIGNMENT_CENTER)

static func _commands(d: Node2D, canvas: Node2D, boxes: Dictionary) -> void:
	var footer := _footer_for(d)
	for id: String in _links_for(d)+footer:
		var r: Rect2 = boxes[id]
		var y := r.get_center().y
		var lit: bool = d.hover==id
		var ink := _focus(d,canvas,r,id,lit)
		var extra := _shortcut(d,canvas,id,r.end.x-12,y,ink if lit else FAINT)
		var label: String = d.Languages.NAMES[d.Languages.CODES.find(d.locale)] if id=="language" else d.tr_text(COMMANDS[id])
		if id in footer:
			_write(canvas,d.terminal,label,r.position.x+10,y,r.size.x-20-extra,ink if lit else AMBER,31,HORIZONTAL_ALIGNMENT_CENTER)
		else:
			_write(canvas,d.terminal,">",r.position.x+9,y,18,ink if lit else FAINT)
			_write(canvas,d.terminal,label,r.position.x+32,y,r.size.x-44-extra,ink)

static func _languages(d: Node2D, canvas: Node2D, boxes: Dictionary) -> void:
	for i in d.Languages.CODES.size():
		var code: String = d.Languages.CODES[i]
		var id := "lang_"+code
		var r: Rect2 = boxes[id]
		var lit: bool = d.hover==id or (d.hover.is_empty() and d.languages.cursor==i)
		var ink := _focus(d,canvas,r,id,lit)
		var y := r.get_center().y
		_write(canvas,d.terminal,"[X]" if code==d.locale else "[ ]",r.position.x+8,y,38,ink if lit else FAINT,28)
		_write(canvas,d.terminal,d.Languages.NAMES[i],r.position.x+54,y,r.size.x-61,ink)

static func _choice(d:Node2D, c:Node2D, boxes:Dictionary, id:String, caption:String, selected:=false) -> void:
	var r:Rect2=boxes[id]
	var hovered:bool=d.hover==id
	var ink:=_focus(d,c,r,id,hovered)
	if not hovered and selected:
		c.draw_rect(r,AMBER,false,2.)
		ink=AMBER
	_write(c,d.terminal,d.tr_text(caption),r.position.x+7,r.get_center().y,r.size.x-14,ink,32,HORIZONTAL_ALIGNMENT_CENTER)

static func _setup(d:Node2D,c:Node2D,boxes:Dictionary) -> void:
	for i in 2:
		var y:=118+i*61
		_write(c,d.terminal,d.tr_text("难度" if i==0 else "每夜 K 线"),49,y,139,GREEN,32)
		_write(c,d.tube,"↑↓" if i==0 else "←→",191,y,42,FAINT,30,HORIZONTAL_ALIGNMENT_CENTER)
	for i in d.Market.DIFFICULTIES.size():
		_choice(d,c,boxes,"difficulty%d"%i,d.Market.DIFFICULTIES[i],i==d.next_difficulty)
	for n in range(d.Market.MIN_CANDLES,d.Market.MAX_CANDLES+1):
		_choice(d,c,boxes,"candles%d"%n,str(n),n==d.next_candles)
	var goals:Array=d.Market.targets_for(d.next_difficulty,d.next_candles,d.seed_version)
	_write(c,d.terminal,d.tr_text("查账目标"),49,241,172,GREEN,32)
	_write(c,d.terminal,d.tr_text("本金 $%d"%d.Market.INITIAL),49,273,175,FAINT,27)
	for i in goals.size():
		var x:=246+i*184
		_write(c,d.terminal,d.tr_text("第 %d 夜"%((i+1)*4)),x,239,176,FAINT,27,HORIZONTAL_ALIGNMENT_CENTER)
		_write(c,d.terminal,"$%d"%goals[i],x,274,176,AMBER if i==2 else GREEN,37,HORIZONTAL_ALIGNMENT_CENTER)
	var r:Rect2=boxes.seed_field
	c.draw_rect(r,AMBER if d.seed_focus or d.hover=="seed_field" else RULE,false,2.)
	var prompt:String=d.seed_text
	var ink:=GREEN
	if prompt==d.RunSetup.BAD:
		prompt=d.tr_text("局码无效")
		ink=AMBER
	elif prompt=="" and not d.seed_focus:
		prompt=d.tr_text("种子或局码（留空随机）")
		ink=FAINT
	if d.seed_focus and fmod(d._now(),1.)<.65: prompt+="_"
	_write(c,d.terminal,prompt,61,335,487,ink,32)
	_choice(d,c,boxes,"seed_clear","×")
	_choice(d,c,boxes,"seed_paste","粘贴")
	var go_label:String=d.tr_text("正在生成行情...") if d.preparing!=null else d.tr_text("开始游戏")+("   [A]" if d.controls.pad else "   [ENTER]")
	_choice(d,c,boxes,"begin_run",go_label,true)

static func _palette(d:Node2D,c:Node2D,boxes:Dictionary) -> void:
	for id:String in ["red_up","green_up"]:
		var r:Rect2=boxes[id]
		var x:=r.get_center().x
		var green:=id=="green_up"
		var hovered:bool=d.hover==id
		c.draw_rect(r,RULE,false,2.)
		for j in 2:
			var ink:Color=d.COOL if green==(j==0) else d.HOT
			var center:=Vector2(x-58+116*j,188+5*j)
			c.draw_rect(Rect2(center-Vector2(2,42),Vector2(4,84)),ink)
			c.draw_rect(Rect2(center-Vector2(19,27),Vector2(38,54)),ink)
			_write(c,d.terminal,"+4" if j==0 else "-3",center.x-55,253,110,ink,34,HORIZONTAL_ALIGNMENT_CENTER)
		var caption:=Rect2(r.position.x+3,r.end.y-54,r.size.x-6,51)
		var text_ink:=_focus(d,c,caption,id,hovered)
		_write(c,d.terminal,("[2]  " if green else "[1]  ")+d.tr_text(_label(green)),x-158,300,316,text_ink,34,HORIZONTAL_ALIGNMENT_CENTER)
	_write(c,d.terminal,d.tr_text("可随时更改"),50,386,740,FAINT,31,HORIZONTAL_ALIGNMENT_CENTER)

static func _confirm(d:Node2D,c:Node2D,boxes:Dictionary) -> void:
	_write(c,d.terminal,d.tr_text("第 %d 夜"%d.game.day)+"    /    $%d"%d.game.capital,56,152,728,AMBER,46,HORIZONTAL_ALIGNMENT_CENTER)
	_write(c,d.terminal,d.tr_text("新局会覆盖当前存档。"),56,228,728,GREEN,39,HORIZONTAL_ALIGNMENT_CENTER)
	_write(c,d.terminal,d.tr_text("保留纪录和设置。"),56,290,728,FAINT,32,HORIZONTAL_ALIGNMENT_CENTER)
	_choice(d,c,boxes,"cancel_confirm","保留原局",true)
	_choice(d,c,boxes,"confirm","每日同局" if d.next_daily else "开始游戏")

static func terminal(d: Node2D, canvas: Node2D) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO,RASTER),BLACK)
	var boxes := terminal_zones(d)
	for i in 3:
		var c := Vector2(53+i*11,56-i*5)
		canvas.draw_rect(Rect2(c-Vector2(1,13),Vector2(2,26)),GREEN)
		canvas.draw_rect(Rect2(c-Vector2(4,7),Vector2(8,14)),GREEN)
	var ink:=_focus(d,canvas,CLOSE,"close",d.hover=="close")
	_write(canvas,d.terminal,"[ × ]",CLOSE.position.x,CLOSE.get_center().y,CLOSE.size.x,ink,32,HORIZONTAL_ALIGNMENT_CENTER)
	canvas.draw_rect(Rect2(44,78,752,2),RULE)
	if d.overlay not in ["language","palette"]: canvas.draw_rect(Rect2(44,383,752,2),RULE)
	if d.overlay=="deck": return Handbook.terminal(d,canvas)
	_write(canvas,d.terminal,d.tr_text(PAGES.get(d.overlay,"设置")),96,51,198,AMBER,40)
	_write(canvas,d.terminal,"CB-89",304,51,84,FAINT,29)
	_write(canvas,d.terminal,d.tr_text(_status(d)),398,51,299,AMBER if d.alert_time>0 or d.save_error else GREEN,27,HORIZONTAL_ALIGNMENT_RIGHT)
	if d.overlay=="setup": return _setup(d,canvas,boxes)
	if d.overlay=="palette": return _palette(d,canvas,boxes)
	if d.overlay=="confirm": return _confirm(d,canvas,boxes)
	if d.overlay=="language": return _languages(d,canvas,boxes)
	canvas.draw_rect(Rect2(471,95,2,273),RULE)
	_switches(d,canvas,boxes)
	_commands(d,canvas,boxes)

static func paint(d: Node2D) -> void:
	# Same CRT layout for the non-3D fallback and viewport tests.
	var scale: float = d.ALL.size.y/RASTER.y
	var transform := Transform2D(0.0,Vector2.ONE*scale,0.0,(d.ALL.size-RASTER*scale)*.5)
	d.draw_rect(d._bounds(),BLACK)
	d.draw_set_transform_matrix(transform)
	terminal(d,d)
	d.draw_set_transform_matrix(Transform2D.IDENTITY)
	var boxes := terminal_zones(d)
	for id: String in boxes:
		d.zones[id] = transform * boxes[id]
		d.key_caps[id] = true
