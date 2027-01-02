extends RefCounted

## A small, repeatable practice table. All trades (including the first prize
## and the resulting contract) run through Market on a separate fixed seed.
const Market = preload("res://market.gd")
const BOUNDS := Rect2(162,85,1116,640)
const SUBJECTS := ["出牌", "方向", "双倍", "密约", "奖励", "查账"]
const HEADINGS := ["翻面", "押涨或押跌", "双倍", "密约", "三选一", "查账"]
const ICONS := ["flip", "bull", "double", "match", "watch", "bell"]
const Pix = preload("res://pixel_ui.gd")
const FAINT := Pix.SOFT
const KEY_ROWS := [
	[[["1–5"],"选牌"], [["←","→"],"选 K 线或方向"], [["↑","↓"],"1× / 2×"],
	 [["回车","空格"],"出牌、敲钟、跳过"], [["Z"],"撤回"], [["C"],"签约或撤约"], [["1–3"],"奖励"]],
	[[["Esc","右键"],"取消、返回、菜单"], [["Tab"],"牌库"], [["H"],"练习"],
	 [["G"],"局内引导"], [["M"],"静音"], [["F"],"全屏"], [["R"],"行程"]]
]

const PAD_ROWS := [
	[[["←","→"],"选牌"], [["A"],"选牌 / 出牌"], [["X"],"撤回"], [["Y"],"敲钟收盘"],
	 [["LB"],"押涨或押跌"], [["RB"],"1× / 2×"], [["↑"],"签约或撤约"]],
	[[["B"],"返回"], [["Start"],"设置"], [["View"],"牌库"], [["↓"],"行程"],
	 [["←","→"],"奖励"], [["X"],"奖励 · 重抽"], [["Y"],"奖励 · 追赏"]]
]

var page := 0
var keys := false
var stage := 0
var sample := Market.new()
var motion := preload("res://tape_motion.gd").new()
var _old := false
var _routes := true
var _piles := true
var _changed := -10.0

func open(d: Node2D) -> void:
	_routes = not d._running() or d.game.has_routes()
	_piles = not d._running() or d.game.has_piles()
	_old = d.game.legacy and (d.screen!="title" or d._running())
	var topic := 0
	if d.screen=="reward":
		topic = 4
	elif d.screen in ["lost","won"]:
		topic = 5
	elif d.screen=="trade":
		if d.game.preview(d.side,d.stake).liquidated or d.stake>1: topic=2
		elif d.game.signed_contract: topic=3
		elif d.game.day%4==0: topic=5
		elif d.game.day==2 and not d.game.contract.is_empty(): topic=3
		elif not d.game.used.is_empty(): topic=1
	_reset(topic)
	_changed = -10.0

func _reset(index: int) -> void:
	motion.reset()
	page = posmod(index,SUBJECTS.size())
	keys = false
	stage = 0
	if page==2 and _piles:
		# Same example tape on all three settings, with current fees and stops.
		sample.start(1)
		sample.deltas=Market.OPENING.duplicate()
		sample.original=sample.deltas.duplicate()
	else:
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
			2: stage=(stage+1)%sample.stakes().size()
			3:
				if stage==0:
					sample.toggle_contract()
					stage=1
				elif stage==1:
					sample.play(0,2)
					stage=2
					sound="stamp"
				else: _reset(page)
			4:
				stage=(stage+1)%(4 if _piles else 2)
				sound="paper"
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
			if stage: return ["−4 → +4", "押涨多赚 $8", "撤回"]
			return ["五张牌，最多出两张" if _routes else "每夜最多两张牌", "把跌翻成涨", "翻转第一根"]
		1:
			return ["合计 +3", "押涨 +$3   /   押跌 −$3", "押涨" if stage else "押跌"]
		2:
			if stage:
				var q:=sample.preview(1,sample.stakes()[stage])
				var next:="四倍" if _piles and stage==1 else "单倍"
				return ["第一根就停手", "−$%d   /   手续费 $%d"%[-q.stake*q.path[q.exit],q.fee], next]
			if _piles: return ["1×  $1    /    2×  $2    /    4×  $4", "单倍可重置手续费", "双倍"]
			return ["1×  $1    /    2×  $2", "双倍亏 3 点停手", "双倍"]
		3:
			if stage==2: return ["前三根全跌，履约", "五根全跌，触发潮头", "再试一次"]
			if stage==1: return ["签约后只出一张", "翻转后三根", "拐点"]
			return ["第二夜起，出牌前签约" if not _old else "旧局无密约", "触发停手就算违约", "签约"]
		4:
			if stage==3: return ["起始 %d 张，每夜抽 %d 张"%[Market.OPENING_SIZE,Market.HAND_SIZE], "抽完后，重洗弃牌堆再抽", "新牌"]
			if stage==2: return ["第 1、5、9 夜后可升级", "每次打出，结算 +$%d"%Market.UPGRADE_BONUS, "牌库"]
			if stage: return ["藏品售价 $%d" % int(Market.DISTRICTS.auction_price) if _routes else "藏品整局有效", "藏品 · 整局生效" if _routes else "满足条件自动生效", "印务局" if _piles else "新牌"]
			return ["新牌 +$%d"%Market.CARD_CASH, "下夜必抽", "藏品"]
		_:
			return ["本金 $%d"%Market.INITIAL, "赔光或查账未过就出局", "第 %d 夜"%(((stage+1)%3+1)*4)]

func _tab(d: Node2D,id: String,label: String,x: float,y: float,w: float,active:=false) -> void:
	d.zones[id] = Rect2(x,y,w,55)
	var hot: bool = d.hover==id
	if active or hot:
		Pix.rounded(d,d.zones[id].grow(-4),d.GOLD if active else Color(d.GOLD,.14),6)
	d._mid(label,x+6,y+36,w-12,23,d.INK if active else (d.IVORY if hot else FAINT),d.bold)

func paint(d: Node2D) -> void:
	Pix.enamel(d, BOUNDS)
	d._text("按键" if keys else "练习",218,175,43,d.IVORY,d.face,346)
	if keys and not d.controls.pad and (d.game.bells or not d._running()):
		d._text("奖励",468,170,21,FAINT,d.ui,95)
		d._text("R  重抽",578,170,21,d.GOLD,d.bold,128)
		if d.game._version>=4 or not d._running():
			d._text("B  追赏",720,170,21,d.GOLD,d.bold,142)
	elif not keys:
		d._text("不影响本局",566,170,21,FAINT,d.ui,295)
	var label:= "练习   Tab" if keys else "按键   Tab"
	if d.controls.pad: label = "X   "+d.tr_text("练习" if keys else "按键")
	d._button("guide_keys",label,881,134,178,55,"",21)
	d._button("close","B   "+d.tr_text("返回") if d.controls.pad else "返回   Esc",1077,134,147,55,"",21)
	if keys:
		_controls(d)
		if not d.controls.pad: _mouse_hint(d)
		return
	var lesson := _lesson()
	var kind := "card" if page in [0,2,5] else "relic"
	d._item_tile({"kind":kind,"id":ICONS[page]},218,248,72)
	var heading:String=HEADINGS[page]
	if page==2 and _piles: heading="杠杆"
	if page==4 and _routes: heading=[HEADINGS[4],"拍卖行","印务局","牌库"][stage]
	d._text(heading,307,297,36,d.GOLD,d.face,275)
	d._text(lesson[0],218,372,26,d.IVORY,d.bold,364)
	d._text(lesson[1],218,413,24,d.PAPER,d.ui,364)
	if page==0:
		d._text("单根最多 9 点，末根右边是首根",218,450,18,FAINT,d.bold,364)
	if page==4 and stage==2:
		d._text("下夜必抽    /    整局生效",218,450,19,FAINT,d.bold,364)
	elif page==4 and stage==3:
		d._text("每夜抽牌不重复",218,450,19,FAINT,d.bold,364)
	elif page==4 and (d.game.bells or not d._running()):
		d._text("2 连胜点可重抽或追赏" if d.game._version>=4 or not d._running() else "2 连胜点可重抽",218,450,19,FAINT,d.bold,364)
	d._button("guide_try", lesson[2],218,479,257,67,"action",24)
	d._mid("A" if d.controls.pad else "空格",481,521,105,19,FAINT,d.bold)
	Pix.rounded(d, Rect2(612,223,582,350), Pix.HOLLOW, 8, Color(Pix.RIM,0.75))
	if page==4: _prize(d)
	elif page==5: _audit(d)
	else: _chart(d)
	_tab(d,"guide_prev","←",200,623,65)
	for i in SUBJECTS.size():
		_tab(d,"guide_page%d"%i,"杠杆" if _piles and i==2 else SUBJECTS[i],267+i*151,623,148,i==page)
	_tab(d,"guide_next","→",1174,623,65)

func _chart(d: Node2D) -> void:
	var side := -1 if page==3 or (page==1 and stage==1) else 1
	var stake := sample.stakes()[stage] if page==2 else 1
	var q := sample.preview(side,stake)
	var cap:String=("押涨" if side==1 else "押跌")+"    /    "+["单倍","双倍","四倍"][stage if page==2 else 0]
	d._text(cap,644,279,23,d.PAPER,d.bold,191)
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
		var caption := "亏 %d 点停手"%q.stop if page==2 else String(sample.contract.rule)
		d._right(caption,1151,279,305,22,d.GOLD,d.bold)
	motion.sync(sample,d.clock,d.calm)
	var prices:=motion.prices
	# Practice only permits one particular play. Reserve room for its
	# before and after values so that the short lesson can be read at a glance.
	var lo := -2
	var hi := 2
	var example:=sample.original
	var options: Array=[example]
	if page==0 or page==3: options.append(sample.effect_on(example,0,0 if page==0 else 2))
	for option: Array in options:
		var price:=0
		for v:int in option:
			price+=v
			hi=maxi(price,hi)
			lo=mini(price,lo)
	var unit := 112.0/(hi-lo)
	var zero := 313+hi*unit
	d._line(646,zero,1152,zero,d.FRAME,1.4)
	if page==2 and stage:
		d._line(646,zero+q.stop*unit,1152,zero+q.stop*unit,d.HOT,1.7)
	for i in 5:
		var x := 689+i*105
		var v := sample.deltas[i]
		var c: Color = d.down_color.lerp(d.up_color,smoothstep(-.7,.7,prices[i+1]-prices[i]))
		if i>q.exit: c=Color(c,0.38)
		var y := zero-maxf(prices[i],prices[i+1])*unit
		var h := maxf(1.,absf(prices[i+1]-prices[i])*unit)
		var lit := (page==0 and i==0) or (page==3 and i<3)
		if lit:
			var pulse := 0.0 if d.calm else 1.7*sin(d.clock*3)
			d._wash(Rect2(x-26,y,52,h).grow(3.5+pulse),d.GOLD,1.4)
		d._line(x,y-9,x,y+h+9,c,2)
		Pix.candle(d, Rect2(x-26,y,52,h), c, v < 0, i > q.exit)
		if q.liquidated and q.exit == i:
			Pix.diamond(d, x, zero - prices[i+1]*unit, 8, d.HOT)
			Pix.diamond(d, x, zero - prices[i+1]*unit, 3, d.IVORY)
		d._mid("不计" if i>q.exit else d._pm(v),x-49,468,98,24,d.DIM if i>q.exit else c,d.mono)
	d._line(645,489,1151,489,d.FRAME)
	var note := "净收益"
	if page==2 and stage:
		var fee := "下夜四倍手续费 $%d" if stake==4 else "下夜双倍手续费 $%d"
		d._text(fee % sample.margin_fee(1,stake),218,450,19,FAINT,d.bold,364)
		if _piles:
			note="连续杠杆，每夜加收 $%d"%(sample.margin_fee(1,stake)-q.fee)
	elif page==3:
		if stage==0: note="履约 +$%d    违约 −$%d"%[sample.contract.reward,sample.contract.penalty]
		else:
			note=d.tr_text("押跌")+" "+d._money(q.path[q.exit])
			for item: Dictionary in q.details:
				note+="    "+item.name+" "+d._money(item.value)
	d._text(note,645,532,21,d.PAPER,d.ui,354)
	var bounce := 0.0 if d.calm else 7.0*(1.0-smoothstep(0,0.17,d.clock-_changed))
	d._right(d._money(q.pnl),1151,535-bounce,142,36,d._amount_color(q.pnl),d.mono)

func _prize(d: Node2D) -> void:
	if stage==3:
		var counts:=[Market.OPENING_SIZE-Market.HAND_SIZE,Market.HAND_SIZE,0]
		for i in 3:
			var x:=635+i*182
			d._mid(["抽牌堆","手牌","弃牌堆"][i],x,327,166,23,d.GOLD,d.bold)
			d._mid(str(counts[i]),x,418,166,57,d.IVORY,d.mono)
			if i<2: d._mid("→",x+155,396,36,25,FAINT,d.bold)
		d._mid("收盘后，手牌进入弃牌堆",642,512,522,22,d.PAPER,d.ui)
		return
	if stage==2:
		var upgraded:Dictionary=sample.deck[0]
		d._item_tile(upgraded,647,289,201)
		d._text("升级一张牌",882,320,23,d.GOLD,d.bold,265)
		d._text(d.tr_text(upgraded.name)+" +",882,382,41,d.IVORY,d.face,262)
		d._text("+$%d"%Market.UPGRADE_BONUS,882,450,38,d.GOLD,d.mono,262)
		return
	var prize := sample.rewards[0 if stage==0 else 2]
	d._item_tile(prize,647,289,201)
	d._text("新牌" if stage==0 else "藏品",882,320,23,d.GOLD,d.bold,265)
	d._text(prize.name,882,382,41,d.IVORY,d.face,262)
	var lines: PackedStringArray = d.tr_text(d.Hand.description(prize)).split("\n")
	for i in lines.size():
		d._text(lines[i],884,434+i*30,20,d.PAPER,d.ui,264)

func _audit(d: Node2D) -> void:
	var goals: Array = d.game.goals if d.screen!="title" or d._running() else Market.TARGETS
	for i in 3:
		var x := 650+i*169
		var on := i==stage
		if on: Pix.rounded(d, Rect2(x,272,154,122),d.GOLD,11)
		d._mid("第 %d 夜"%((i+1)*4),x,316,154,22,d.INK if on else d.DIM,d.bold)
		d._mid("$%d"%goals[i],x,367,154,34,d.INK if on else d.IVORY,d.mono)
	d._mid(Market.BOSS_NAMES[stage],638,462,518,32,d.GOLD,d.face)
	d._mid(Market.BOSS_RULES[stage],640,507,515,23,d.PAPER,d.ui)

func _controls(d: Node2D) -> void:
	d._line(718,241,718,607,Color(Pix.RIM,0.52))
	var rows:=PAD_ROWS if d.controls.pad else KEY_ROWS
	for i in rows.size():
		for j in rows[i].size():
			var x := 220+i*530
			var y: int = 242+55*j
			var entry: Array = rows[i][j]
			if entry[1]=="行程" and not _routes: continue
			var caps: Array = entry[0]
			var label:String=entry[1]
			if _piles and label=="1× / 2×":
				label="1× / 2× / 4×"
				if not d.controls.pad: caps=["↑","↓","Q"]
			var w := 42 if caps.size()==3 else 66
			for k in caps.size():
				var left := x+(w+6)*k
				Pix.rounded(d, Rect2(left,y,w,38), Pix.HOLLOW, 7, Color(Pix.RIM,0.78))
				d._mid(caps[k],left+2,y+26,w-4,20,d.GOLD,d.bold)
			d._text(label,x+153,y+26,23,d.IVORY,d.ui,318)

func _mouse_hint(d: Node2D) -> void:
	d._wash(Rect2(456,614,34,40),d.INK,1.5)
	d._item_tile(sample.deck[0],459,620,28)
	d._line(499,634,567,634,FAINT,1.7)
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
	d._text("拖牌，或依次点牌和 K 线",651,642,23,d.IVORY,d.bold,554)
