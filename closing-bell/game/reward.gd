extends RefCounted
## The draft shows the next audit before the player spends a streak.
const Market = preload("res://market.gd")
const Plate = preload("res://banknote.gd")
const Hand = preload("res://hand.gd")
const Itinerary = preload("res://itinerary.gd")
const Advice = preload("res://advice.gd")
const Pix = preload("res://pixel_ui.gd")
const CARD := Rect2(-144, -198, 288, 396)
const FOIL := Color("edc581")
const TYPE := Color("fff4da")
const ENAMEL := Color("102017")
const RADIUS := 9.0

static func _result(d: Node2D, y: float) -> void:
	var g = d.game
	var pnl: int = g.last.pnl
	var title := "第 %02d 夜收盘" % g.day if g.day % 4 else "%s · 过关" % g.boss
	d._text(title, 236, y + 72, 29, TYPE, d.face, 315)
	d._right("资金  $%d" % g.capital, 1204, y + 53, 282, 24, TYPE, d.bold)
	# An audit just passed. All forward-looking figures must now use
	# the following target, even before this reward advances the clock.
	var next_act := mini(g.day >> 2, g.goals.size() - 1)
	d._right(d.tr_text("第 %d 夜目标" % ((next_act + 1) * 4)) + "  $%d" % g.goals[next_act], 1204, y + 79, 282, 18, FOIL, d.ui)
	for side in [-1,1]:
		d.draw_line(Vector2(720+side*110,y+100), Vector2(720+side*486,y+100),Color(FOIL,.63),1.,true)
		Hand.suit(d,720+side*101,y+100,4.,FOIL)
	var pop := 0.0 if d.calm or g.rerolled else sin(PI * clampf(d.elapsed / 0.33, 0, 1))
	d._mid(d._money(pnl), 535, y + 71, 370, 49 + roundi(pop * 6), d._amount_color(pnl), d.prize)
	var detail := Rect2(623,y+78,194,44)
	d.zones["details"] = detail
	d.key_caps["details"] = true
	var detail_ink := TYPE if d.hover == "details" else FOIL
	var press := 1. if d.holding_key and d.press_key == "details" and not d.calm else 0.
	d._mid("收盘明细",630,y+107+press,180,19,detail_ink,d.bold)
	if d.hover=="details":
		d.draw_line(Vector2(673,y+115),Vector2(767,y+115),FOIL,1.,true)
	# The close is final. Connect the last play to the profit in one tap.
	if d.hover == "details":
		d._mid(d._breakdown(g.last), 82, y + 174, 1276, 20, TYPE, d.bold)
		return
	var heading := "选一件奖励"
	if g.upgrading():
		heading = d.tr_text("印务局") + "   ·   " + d.tr_text("选一张牌升级")
	elif g.exchanging():
		heading = d.tr_text("交易所") + "   ·   " + d.tr_text("选新牌替换「%s」" % Hand.label(d,g.hand[g.replace_slot]))
	elif g.bidding():
		var offer: String = heading if g.rewards.back().kind == "relic" else "资金不足，仅选牌"
		heading = d.tr_text("拍卖行") + "   ·   " + d.tr_text(offer)
	elif g.has_routes() and g.day % 4 == 2 and not g.needs_route():
		var place: String = g.districts[g.act-1][g.route_log[-1]]
		heading = d.tr_text(heading) + "   ·   " + d.tr_text("第 %d 夜" % (g.day + 1)) + "   " + d.tr_text(Itinerary._tip(g,place))
	if d.pending_spend != "": heading = "追赏" if d.pending_spend == "bounty" else "重抽"
	d._mid(heading,245,y+166,950,30,TYPE,d.face)

# A two-pass letterpress stamp. Publish only the actual benefit, and
# measure the translated line before sizing the die.
static func _stamp(d: Node2D, note: String, relic: bool, i: int, pose: Transform2D) -> void:
	var ink := FOIL if relic else Color("92211a")
	var text: String = d.tr_text(note)
	var width: float = d.bold.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x
	# On long receipts reserve a dedicated column for the price instead
	# of shrinking an entire sentence to the size of the printer's marks.
	var parts := text.split("·",false,1)
	var columns := width > 262. and parts.size()==2 and parts[0].contains("$")
	var span := clampf(width + 49,141.,240.)
	var half := span*.5
	var angle := -.028 + .012 * i
	d.draw_set_transform_matrix(pose * Transform2D(angle,Vector2(0,155)))
	var r := Rect2(-half,-22 if columns else -18,span,44 if columns else 36)
	d.draw_rect(r,Color(ink,.045))
	d.draw_rect(r,Color(ink,.93),false,1.8,true)
	d.draw_rect(r.grow(-3.3),Color(ink,.8),false,.85,true)
	if columns:
		d._mid(parts[0].strip_edges(),-112,6,58,20,ink,d.mono)
		d.draw_line(Vector2(-48,-17),Vector2(-48,17),ink,1.,true)
		var phrase := parts[1].strip_edges()
		var cut := phrase.find(" ",floori(phrase.length()*.5))
		var left := phrase.rfind(" ",floori(phrase.length()*.5))
		if left>0 and (cut<0 or left+cut>phrase.length()): cut=left
		if cut>0:
			d._mid(phrase.left(cut),-43,-3,154,16,ink,d.bold)
			d._mid(phrase.substr(cut+1),-43,14,154,16,ink,d.bold)
		else: d._mid(phrase,-43,6,154,17,ink,d.bold)
	else:
		var inset := 21. if width<248. else 9.
		if inset>10:
			for side in [-1,1]: Hand.suit(d,(half-12)*side,0,5.,ink)
		var scale := minf(1.,(span-inset*2.)/maxf(width,1.))
		d._mid(text,-half+inset,roundf(6.8*scale),span-inset*2.,19,ink,d.bold)
	d.draw_set_transform_matrix(pose)

static func _print(d: Node2D, item: Dictionary, i: int, lit: bool, lift: float, pose: Transform2D) -> void:
	var relic: bool = item.kind == "relic"
	var ink := TYPE if relic else Color("25190f")
	var trim := FOIL if relic else Color("604023")
	var fill := Plate.STOCK
	if relic: fill = Color("214a32") if lit else Color("14291c")
	Hand._shadow(d, lift + 3, CARD, RADIUS)
	if lit:
		Pix.rounded(d, CARD.grow(2.2), d.GOLD, RADIUS + 2., Color.TRANSPARENT, 1, 4)
	Pix.rounded(d, CARD, fill, RADIUS, FOIL if relic else Color("d4b583"), 1.2)
	for inset in [7,11]:
		Pix.rounded(d,CARD.grow(-inset),Color.TRANSPARENT,4,trim,2 if inset==7 else 1)
	for side in [-1,1]:
		Plate.ornament(d,Vector2(-127*side,-180),Vector2(side,1),trim)
		d.draw_line(Vector2(11*side,58),Vector2(116*side,58),trim,1.4,true)
	d.draw_colored_polygon(PackedVector2Array([Vector2(-6,58),Vector2(0,52),Vector2(6,58),Vector2(0,64)]),trim)
	d._mid(Hand.label(d,item),-114,-134,228,38,ink,d.face)
	if relic:
		d._item_tile(item,-78,-112,156)
	else:
		Plate.icon(d,item.id,Rect2(-111,-114,222,158))
	# Center the translated effect in a reserved strip. Long Latin text
	# wraps at words before reducing the size. No line can reach the price.
	var effect := TextParagraph.new()
	var words: String = d.tr_text(Hand.description(item))
	effect.width = 246
	effect.alignment = HORIZONTAL_ALIGNMENT_CENTER
	effect.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	for size in range(22,9,-1):
		effect.clear()
		effect.add_string(words,d.ui,size)
		if effect.get_size().y <= 64: break
	effect.draw(d.get_canvas_item(),Vector2(-123,roundf(96-effect.get_size().y*.5)),ink)
	var note: String = "藏品 · 整局生效" if relic else "+$%d   ·   " % Market.CARD_CASH + d.tr_text("下夜必抽")
	if d.game.exchanging(): note = "下夜必抽"
	if d.game.upgrading(): note = "每次打出，结算 +$%d" % d.game.UPGRADE_BONUS
	if relic and d.game.bidding():
		note = "−$%d   ·   " % int(d.game.DISTRICTS.auction_price) + d.tr_text("整局生效")
	_stamp(d,note,relic,i,pose)
	# Print the cotton texture last: no untextured rectangle behind the
	# engraving and just enough paper showing through the seal and ink.
	d.draw_texture_rect(Hand._grain(),CARD,false,Color(1.,1.,1.,.48 if relic else 1.))

static func _pick(d: Node2D, i: int, y: float) -> void:
	var id := "pick%d" % i
	var lit: bool = d.hover == id
	var t: float = d._step(i * 0.064, 0.33)
	var lift := smoothstep(0.0, 0.11, d.clock - d.hover_at) * 12.0 if lit and not d.calm else 0.0
	var p := Vector2(720 + (i - 1) * 348, y + 6 * abs(i - 1) - 9 * (1 - t) - lift)
	if d.pending_spend == "":
		d.zones[id] = Rect2(p + CARD.position, CARD.size + Vector2(0, lift))
	var angle := (i - 1) * (0.024 + 0.045 * (1 - t))
	if lit and not d.calm:
		angle += clampf((d.pointer.x - p.x) / 145.0, -1, 1) * 0.022
	var scale := Vector2.ONE
	if d.game.rerolled and not d.calm:
		var reveal := clampf((d.elapsed - i * 0.055) / 0.295, 0.0, 1.0)
		var width := maxf(0.018, absf(cos(PI * reveal)))
		p.y -= 15.0 * sin(PI * reveal)
		if reveal < 0.5:
			d.draw_set_transform(p, angle, Vector2(288.0 / 186.0 * width, 396.0 / 240.0))
			Hand._shadow(d, 0)
			Hand._back(d, true)
			d.draw_set_transform_matrix(Transform2D.IDENTITY)
			return
		scale = Vector2(width, 1.0 + 0.025 * sin(PI * reveal))
	var pose := Transform2D(angle,scale,0,p)
	d.draw_set_transform_matrix(pose)
	_print(d, d.game.rewards[i], i, lit, lift, pose)
	if d.pending_spend != "": Pix.rounded(d, CARD, Color("0b191155"), RADIUS)
	d.draw_set_transform_matrix(Transform2D.IDENTITY)

# All footer controls share a single brass-bound ledger. The separators
# are scored into its surface. Only the selected slip is inlaid in brass.
static func _divider(d: Node2D, x: float, y: float, height: float) -> void:
	d.draw_line(Vector2(x,y-height),Vector2(x,y+height),Color("040b08"),2.)
	d.draw_line(Vector2(x+1,y-height),Vector2(x+1,y+height),Color(FOIL,.45),1.)

static func _ledger(d: Node2D, y: float, half: float, swapping: bool) -> void:
	var top := y - (94. if swapping else 44.)
	var box := Rect2(720-half,top,2*half,y+44-top)
	Pix.rounded(d,box,Color("372315"),8,Color("b58040"),1.,11.)
	Pix.rounded(d,box.grow(-3),Color("10251c"),6,Color("dfbd81"),1.)
	d.draw_texture_rect(Pix._leather(),box.grow(-6),true)
	for side in [-1,1]:
		var pos := Vector2(720.+(half-14.)*side,box.get_center().y)
		d.draw_circle(pos,5.,Color("3f240f"),true,-1.,true)
		d.draw_circle(pos,4.,FOIL,true,-1.,true)
		d.draw_line(pos-Vector2(2,2),pos+Vector2(2,2),Color("6b4427"),1.3,true)
	if swapping:
		d.draw_line(Vector2(720-half+26,y-36),Vector2(720+half-26,y-36),Color(FOIL,.52),1.,true)

static func _spend(d: Node2D, rect: Rect2, id: String, key: String, label: String, outcome: String) -> void:
	var hot: bool = d.hover == id
	var ink := ENAMEL if hot else TYPE
	var x := rect.position.x
	d.zones[id] = rect
	var y := rect.position.y + Pix.key(d,id,rect,d.GOLD if hot else Pix.KEY_FACE,4)
	var center := Vector2(x+26,y+29)
	d.draw_circle(center,15.,Color(ink,.56),false,1.,true)
	d._mid(("X" if key=="R" else "Y") if d.controls.pad else key,x+11,y+35,30,17,ink,d.mono)
	d._mid(label,x+48,y+25,rect.size.x-58,21,ink if hot else FOIL,d.bold)
	d._mid(outcome,x+48,y+47,rect.size.x-58,16,ink if hot else TYPE,d.ui)

static func _streak(d: Node2D, y: float) -> void:
	var g = d.game
	var redraw: bool = g.can_reroll()
	var boost: bool = g.can_bounty()
	var cost := Market.REROLL_COST
	var prize := Market.BOUNTY_PRIZE
	var swapping: bool = g.exchanging() and d.pending_spend == ""
	var half := 492. if swapping or redraw or boost else 368.
	_ledger(d,y,half,swapping)
	if swapping: _swap(d,y-61.)
	var x := 720.-half+43.
	var choice: String = d.pending_spend if d.pending_spend != "" else d.hover
	var spending := cost if redraw and choice == "reroll" else (Market.BOUNTY_COST if boost and choice == "bounty" else 0)
	for i in cost:
		var c: Color = d.GOLD if i < g.win_chain else Color("958e73")
		Hand.suit(d,x+i*19,y+2.,9.,c)
		if i >= g.win_chain - spending: Hand.suit(d,x+i*19,y+2.,5.,ENAMEL)
	var points := str(g.win_chain)
	if spending: points += " → %d" % (g.win_chain - spending)
	d._text(d.tr_text("连胜点") + "  " + points,x+45,y-2,21,TYPE,d.bold,203)
	d._text("盈利 +1，否则清零",x+45,y+22,17,d.DIM,d.ui,203)
	_divider(d,x+261.,y+2.,23.)
	if d.pending_spend != "":
		d._button("keep","B   "+d.tr_text("返回") if d.controls.pad else "返回   Esc",552,y-27,277,58,"",21)
		var confirm := "确认追赏" if d.pending_spend == "bounty" else "确认重抽"
		d._button("spend","A   "+d.tr_text(confirm) if d.controls.pad else confirm,839,y-27,338,58,"action",23)
		return
	if redraw:
		_spend(d,Rect2(552,y-27,277,58),"reroll","R","花 %d 点重抽" % cost,"换一组奖励")
	if boost:
		_spend(d,Rect2(839,y-27,338,58),"bounty","B","花 %d 点追赏" % Market.BOUNTY_COST,
				"下夜完成密约，多赚 $%d" % prize)
	if redraw or boost:
		if not boost: d._mid("每夜一次",839,y+8,338,17,d.DIM,d.ui)
		return
	var note := "再赢 %d 夜可重抽" % maxi(0, cost - g.win_chain)
	if g.supports_bounty(): note = "2 连胜点可重抽或追赏"
	if g.rerolled: note = d.tr_text("已重抽") + "   ·   " + d.tr_text("选一件奖励")
	elif g.bounty_active: note = d.tr_text("已追赏") + "   ·   " + d.tr_text("下夜完成密约，多赚 $%d" % prize)
	d._mid(note,x+275.,y+8,2.*half-350.,20,FOIL,d.bold)

static func _tip(d: Node2D) -> String:
	var g = d.game
	if d.pending_spend == "bounty": return "下夜完成密约，多赚 $%d" % Market.BOUNTY_PRIZE
	if d.pending_spend == "reroll": return "换一组奖励"
	if g.upgrading(): return d.tr_text("整局生效")+"   ·   "+d.tr_text("下夜必抽")
	if d.hover.begins_with("pick"):
		var item: Dictionary = g.rewards[d.hover.to_int()]
		return Advice.pick_tip(g, item)
	if not d.teaching or d.hover in ["details", "reroll", "bounty"]: return ""
	if g.rerolled or g.bounty_active: return ""
	if g.can_reroll() and g.can_bounty(): return "每夜二选一，也可以留点"
	if g.day == 1 and g.rewards.back().kind=="relic":
		return "选新牌拿现金，选藏品赚长期奖励"
	return ""

static func _forecast(d: Node2D, y: float) -> void:
	var g = d.game
	var audit: bool = g.day % 4 == 3
	var act: int = g.day >> 2
	var note := ""
	if audit:
		var gap: int = g.target - g.capital
		if d.hover.begins_with("pick") and g.rewards[d.hover.to_int()].kind == "card":
			gap -= Market.CARD_CASH
		var target: String = d.tr_text("还差 $%d" % gap if gap > 0 else "已达标")
		note = "下夜查账    /    %s    ·    %s       目标 $%d    %s" % [Market.BOSS_NAMES[act], Market.BOSS_RULES[act], g.target, target]
	elif g.day in [4, 8]:
		note = "下轮查账    /    " + d.tr_text("第 %d 夜" % ((act + 1) * 4)) + "    ·    %s    ·    目标 $%d" % [Market.BOSS_NAMES[act], g.goals[act]]
	var choice: String = d.pending_spend if d.pending_spend != "" else d.hover
	if g.exchanging() and d.pending_spend == "" and (choice.begins_with("replace") or choice.begins_with("pick")):
		# Inspect a card before removing it from the deck. Hover alone
		# never changes which card will be surrendered.
		var slot: int = choice.to_int() if choice.begins_with("replace") else g.replace_slot
		if slot >= 0 and slot < g.hand.size():
			var old: Dictionary = g.hand[slot]
			note = Hand.label(d,old) + "   ·   " + d.tr_text(Hand.description(old)).replace("\n"," ")
			if old.get("upgraded",false): note += "   ·   " + d.tr_text("每次打出，结算 +$%d" % g.UPGRADE_BONUS)
	if choice == "bounty" and g.can_bounty():
		note = "与重抽二选一，只有下夜没有密约才退点"
	elif choice == "reroll" and g.can_reroll():
		note = "保留现有行情，换一组奖励。每夜只能重抽或追赏一次。"
	d._mid(note, 64, y, 1312, 18, TYPE, d.bold)

static func _swap(d: Node2D, y: float) -> void:
	var g: RefCounted = d.game
	if d.controls.pad:
		d._mid("换出",253,y+1,100,18,FOIL,d.bold)
		d._mid("LB  /  RB",253,y+17,100,14,TYPE,d.mono)
	else: d._mid("换出",253,y+7,100,20,FOIL,d.bold)
	var span: float = 815. / g.hand.size()
	for i in g.hand.size():
		var id := "replace%d"%i
		var x: float = 363.+i*span
		var slot := Rect2(x+3.,y-21.,span-6.,42.)
		var selected: bool = i == g.replace_slot
		var hot: bool = d.hover == id
		d.zones[id] = slot
		d.key_caps[id] = true
		var travel := 1. if d.holding_key and d.press_key==id and hot and not d.calm else 0.
		_divider(d,x,y,13.)
		if selected or hot:
			var plate := Rect2(slot.position + Vector2(0,travel),slot.size).grow(-2)
			Pix.rounded(d,plate,FOIL if selected else Color("50391e"),3,Color("ffda90"),1.)
		var color := ENAMEL if selected else TYPE
		if selected: Hand.suit(d,x+16.,y+travel,4.8,color)
		d._mid(Hand.label(d,g.hand[i]),x+21.,y+7+travel,span-35.,20,color,d.bold)

static func paint(d: Node2D) -> void:
	if d.game.needs_route():
		Itinerary.paint(d)
		return
	var offset: float = d._offset
	_result(d, -offset * 0.6)
	var baseline := 401.0 if d.game.bells else 425.0
	for i in d.game.rewards.size():
		_pick(d, i, baseline)
	if not d.game.exchanging() or d.pending_spend != "":
		d._mid(_tip(d), 115, baseline + 235, 1210, 19, FOIL, d.bold)
	if d.game.bells:
		_streak(d, (718.0 if d.game.exchanging() else 695.0) + offset * 0.6)
	_forecast(d, (792.0 if d.game.exchanging() else 775.0) + offset * 0.83)
	d._table_menu()
