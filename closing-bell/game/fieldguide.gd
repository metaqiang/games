extends RefCounted

## A small, repeatable practice table. All trades (including the first prize
## and the resulting contract) run through Market on a separate fixed seed.
const Market = preload("res://market.gd")
const SUBJECTS := ["出牌", "方向", "双倍", "密约", "奖励", "查账"]
const HEADINGS := ["改写一根", "押涨还是押跌", "双倍的代价", "少出一张牌", "收盘三选一", "撑过十二夜"]
const SYMBOLS := [0, 19, 1, 30, 24, 31]
const FAINT := Color("715736")
const BOARD := Color("0a272c")
const KEY_ROWS := [
	[[["1","2","3"],"选牌或奖励"], [["←","→"],"选 K 线或押注方向"], [["↑","↓"],"切换单倍、双倍"],
	 [["回车","空格"],"出牌、敲钟或跳过计数"], [["Z"],"撤回上一张牌"], [["C"],"出牌前签约或撤约"]],
	[[["Esc","右键"],"取消、返回或打开菜单"], [["Tab"],"局内查看牌库"], [["H"],"玩法练习"],
	 [["G"],"切换前四夜引导"], [["M"],"静音或恢复声音"], [["F"],"切换全屏"]]
]

var page := 0
var keys := false
var stage := 0
var sample := Market.new()
var _old := false
var _changed := -10.0

func open(d: Node2D) -> void:
	_old = d.game.legacy and (d.screen!="title" or d._running())
	var topic := 0
	if d.screen=="reward":
		topic = 4
	elif d.screen in ["lost","won"]:
		topic = 5
	elif d.screen=="trade":
		if d.game.preview(d.side,d.stake).liquidated or d.stake==2: topic=2
		elif d.game.signed_contract: topic=3
		elif d.game.day%4==0: topic=5
		elif d.game.day==2 and not d.game.contract.is_empty(): topic=3
		elif not d.game.used.is_empty(): topic=1
	_reset(topic)
	_changed = -10.0

func _reset(index: int) -> void:
	page = posmod(index,SUBJECTS.size())
	keys = false
	stage = 0
	sample.start_classic(1)
	if page==3 or page==4:
		sample.settle(1,1)
		if page==3:
			# The wave relic and the deal pay out together on five falling candles.
			sample.pick(2)

func act(id: String, d: Node2D) -> void:
	_changed = d.clock
	var sound := "paper"
	if id=="guide_keys":
		keys = not keys
	elif id=="guide_prev" or id=="guide_next":
		if keys: return
		_reset(page+(1 if id=="guide_next" else -1))
	elif id.begins_with("guide_page"):
		_reset(id.to_int())
	elif id=="guide_try" and not keys:
		sound = "stamp" if not stage else "undo"
		match page:
			0:
				if stage==0: sample.play(0,0)
				else: sample.undo()
				stage = 1-stage
			3:
				if stage==0:
					sample.toggle_contract()
					stage=1
				elif stage==1:
					sample.play(0,2)
					stage=2
					sound="stamp"
				else: _reset(page)
			5:
				stage=(stage+1)%3
				sound="paper"
			_: stage=1-stage
	else:
		return
	d.foley.cue(sound)

func _lesson() -> Array:
	match page:
		0:
			if stage: return ["跌 4 点变涨 4 点","押涨多赚 $8","撤回"]
			return ["每夜最多两张牌","用「翻面」把跌变涨","翻转第一根"]
		1:
			return ["今晚共涨 3 点","押涨赚 $3，押跌亏 $3","改押涨" if stage else "改押跌"]
		2:
			if stage: return ["第一根就亏 4 点，停手","亏 $8，再扣 $8 手续费","换回单倍"]
			return ["单倍每点 $1，双倍每点 $2","双倍累计亏 3 点就停手","试试双倍"]
		3:
			if stage==2: return ["前三根全跌，履约","五根全跌，「潮头」也生效","再试一次"]
			if stage==1: return ["签约后只能出一张牌","用「拐点」翻转后三根","对第三根用拐点"]
			return ["第二夜起，出牌前可签约" if not _old else "旧局无密约，这里可练习","未达成或提前停手都要赔钱","试着签约"]
		4:
			if stage: return ["藏品留到本局结束","每夜满足条件就生效","看看新牌"]
			return ["拿新牌，立得 $%d"%Market.CARD_CASH,"下一夜必抽到这张牌","看看藏品"]
		_:
			return ["$%d 开局，每四夜查账"%Market.INITIAL,"查账未达标或赔光就出局","查看第 %d 夜"%(((stage+1)%3+1)*4)]

func _tab(d: Node2D,id: String,label: String,x: float,y: float,w: float,active:=false) -> void:
	var lit: bool = d.hover==id
	d.zones[id] = Rect2(x,y,w,46)
	if active or lit: d._wash(Rect2(x,y,w,46),d.INK if active else Color("e8c88e"),2)
	d._mid(label,x+4,y+30,w-8,19,d.IVORY if active else d.INK,d.bold)

func paint(d: Node2D) -> void:
	d._paper(Rect2(223,117,1000,579),Color("906947"))
	d._paper(Rect2(217,110,1006,580),d.PAPER)
	d._line(235,127,233,671,Color("bc674c88"),2)
	d._line(238,127,236,671,Color("bc674c88"))
	d._text("操作说明" if keys else "玩法练习",264,177,30,d.INK,d.face)
	if keys:
		if d.game.bells or not d._running():
			d._text("V   标准档试算本单      R   重抽奖励",465,175,18,FAINT,d.bold,368)
		_tab(d,"guide_keys","玩法练习   Tab",855,146,171,true)
	else:
		d._text("随便试，不影响当前对局",420,175,18,FAINT,d.ui,388)
		_tab(d,"guide_keys","操作说明",909,146,117)
	_tab(d,"close","返回   Esc",1047,146,135)
	d._line(262,207,1181,205,Color("9d724d99"),1.4)
	if keys:
		_controls(d)
	else:
		var lesson := _lesson()
		if page==0 or page==2: d._item_tile(sample.deck[SYMBOLS[page]],264,254,66)
		else: d._tile(SYMBOLS[page],264,254,66)
		d._text(HEADINGS[page],346,302,35,d.INK,d.face,248)
		d._text(lesson[0],264,372,21,d.INK,d.ui,335)
		d._text(lesson[1],264,411,21,d.INK,d.ui,335)
		if page==4 and (d.game.bells or not d._running()):
			d._text("连赢两夜可按 R 重抽一次",264,446,17,FAINT,d.bold,335)
		var hot: bool = d.hover=="guide_try"
		var rise := 2 if hot and not d.calm else 0
		d.zones["guide_try"] = Rect2(264,470,312,63)
		d._wash(Rect2(267,474,312,63),Color("763625"),2)
		d._wash(Rect2(264,470-rise,312,63),Color("c94629") if hot else d.RED,2)
		d._mid(lesson[2],267,509-rise,224,22,d.IVORY,d.bold)
		d._line(494,481-rise,493,522-rise,Color("fff1c778"))
		d._mid("空格",495,507-rise,78,16,d.IVORY,d.ui)
		d._wash(Rect2(617,235,563,328),BOARD,2.5)
		if page==4: _prize(d)
		elif page==5: _audit(d)
		else: _chart(d)
	d._line(262,590,1181,588,Color("9d724d99"),1.4)
	if keys:
		_mouse_hint(d)
		return
	_tab(d,"guide_prev","←",262,612,58)
	for i in SUBJECTS.size():
		_tab(d,"guide_page%d"%i,SUBJECTS[i],333+i*130,612,124,i==page)
	_tab(d,"guide_next","→",1121,612,58)

func _chart(d: Node2D) -> void:
	var side := -1 if page==3 or (page==1 and stage==1) else 1
	var stake := 2 if page==2 and stage==1 else 1
	var q := sample.preview(side,stake)
	var cap := ("押涨" if side==1 else "押跌")+"    /    "+("单倍" if stake==1 else "双倍")
	d._text(cap,644,279,20,d.PAPER,d.bold)
	if page==0:
		d._right("第一根",1014 if stage else 1100,279,116,19,d.GOLD,d.bold)
		d._right(d._pm(sample.original[0]),1061 if stage else 1151,279,46,21,d._amount_color(sample.original[0]),d.bold)
		if stage:
			d._mid("→",1063,279,42,19,d.PAPER,d.bold)
			d._right(d._pm(sample.deltas[0]),1151,279,46,21,d._amount_color(sample.deltas[0]),d.bold)
	elif page==1:
		var total: int = q.path[-1]*side
		d._right("合计",1088,279,120,19,d.GOLD,d.bold)
		d._right(d._pm(total),1151,279,58,21,d._amount_color(total),d.bold)
	else:
		var caption := "累计亏 %d 点就停手"%q.stop if page==2 else String(sample.contract.rule)
		d._right(caption,1151,279,326,19,d.GOLD,d.bold)
	var prices: Array[int] = [0]
	for v in sample.deltas: prices.append(prices[-1]+v)
	var lo := mini(-2,prices.min())
	var hi := maxi(2,prices.max())
	var unit := 112.0/(hi-lo)
	var zero := 313+hi*unit
	d._line(646,zero,1152,zero,d.FRAME,1.4)
	if page==2 and stage:
		d.draw_dashed_line(Vector2(646,zero+q.stop*unit),Vector2(1152,zero+q.stop*unit),d.HOT,1.7,7)
	for i in 5:
		var x := 689+i*105
		var v := sample.deltas[i]
		var c: Color = d.up_color if v>0 else d.down_color
		if i>q.exit: c=d.FRAME
		var y := zero-maxi(prices[i],prices[i+1])*unit
		var h := absi(v)*unit
		var lit := (page==0 and i==0) or (page==3 and i<3)
		if lit:
			var pulse := 0.0 if d.calm else 1.7*sin(d.clock*3)
			d._wash(Rect2(x-26,y,52,h).grow(3.5+pulse),d.GOLD,1.4)
		d._line(x,y-9,x,y+h+9,c,2)
		d._wash(Rect2(x-26,y,52,h),c,1.9)
		d._mid("不计" if i>q.exit else d._pm(v),x-49,468,98,21,d.DIM if i>q.exit else c,d.bold)
	d._line(645,489,1151,488,d.FRAME)
	var note := "净收益"
	if page==2 and stage: note="连押双倍，每晚多收 $%d 手续费"%Market.STREAK_FEE
	elif page==3:
		if stage==0: note="达成 +$%d    违约 −$%d"%[sample.contract.reward,sample.contract.penalty]
		else:
			note="行情 "+d._money(q.path[q.exit])
			for item: Dictionary in q.details:
				note+="    "+item.name+" "+d._money(item.value)
	d._text(note,645,532,19,d.PAPER,d.ui,354)
	var bounce := 0.0 if d.calm else 7.0*(1.0-smoothstep(0,0.17,d.clock-_changed))
	d._right(d._money(q.pnl),1151,535-bounce,142,32,d._amount_color(q.pnl),d.mono)

func _prize(d: Node2D) -> void:
	var prize := sample.rewards[0 if stage==0 else 2]
	d._item_tile(prize,647,289,201)
	d._text("新牌" if stage==0 else "藏品",882,320,20,d.GOLD,d.bold)
	d._text(prize.name,882,382,41,d.IVORY,d.face)
	var lines: PackedStringArray = prize.desc.split("\n")
	for i in lines.size():
		d._text(lines[i],884,434+i*30,20,d.PAPER,d.ui,264)

func _audit(d: Node2D) -> void:
	var goals: Array = d.game.goals if d.screen!="title" or d._running() else Market.TARGETS
	for i in 3:
		var x := 650+i*169
		var on := i==stage
		if on: d._wash(Rect2(x,272,154,122),d.GOLD,2)
		d._mid("第 %d 夜"%((i+1)*4),x,316,154,20,d.INK if on else d.DIM,d.bold)
		d._mid("$%d"%goals[i],x,367,154,31,d.INK if on else d.IVORY,d.mono)
	d._mid(Market.BOSS_NAMES[stage],638,462,518,28,d.GOLD,d.face)
	d._mid(Market.BOSS_RULES[stage],640,507,515,21,d.PAPER,d.ui)

func _controls(d: Node2D) -> void:
	d._line(718,236,718,562,Color("9d724d66"))
	for i in KEY_ROWS.size():
		for j in KEY_ROWS[i].size():
			var x := 264+i*482
			var y: int = 242+55*j
			var entry: Array = KEY_ROWS[i][j]
			var caps: Array = entry[0]
			var w := 36 if caps.size()==3 else 55
			for k in caps.size():
				var left := x+(w+6)*k
				d._wash(Rect2(left+1,y+3,w,35),Color("a58357"),1.3)
				d._wash(Rect2(left,y,w,35),d.INK,1.3)
				d._mid(caps[k],left,y+24,w,18,d.PAPER,d.bold)
			d._text(entry[1],x+140,y+25,20,d.INK,d.ui,290)

func _mouse_hint(d: Node2D) -> void:
	d._wash(Rect2(456,614,34,40),d.INK,1.5)
	d._item_tile(sample.deck[0],459,620,28)
	d.draw_dashed_line(Vector2(499,634),Vector2(567,634),FAINT,1.7,5)
	d._line(559,628,567,634,FAINT,2)
	d._line(559,640,567,634,FAINT,2)
	d._wash(Rect2(580,614,40,40),d.INK,1.5)
	d._line(600,618,600,650,d.up_color,2)
	d._box(593,624,14,20,d.up_color)
	var t := 0.2 if d.calm else fposmod(d.clock,2.4)
	var opacity := smoothstep(0.0,0.2,t)*(1.0-smoothstep(1.8,2.15,t))
	var p := Vector2(482+119*smoothstep(0.3,1.0,t),639)
	var cursor := PackedVector2Array([p,p+Vector2(5,21),p+Vector2(10,14),p+Vector2(19,13)])
	d.draw_colored_polygon(cursor,Color(d.IVORY,opacity))
	cursor.append(p)
	d.draw_polyline(cursor,Color(d.INK,opacity),1.7,true)
	d._text("拖牌到 K 线上，或先点牌再点 K 线",651,642,21,d.INK,d.bold,511)
