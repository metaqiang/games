extends Node2D
## A live phosphor display or printed slip, rendered on the actual mesh.
const Plate = preload("res://banknote.gd")
const Treasury = preload("res://treasury.gd")
const Rules = preload("res://hand.gd").RULES
const Advice = preload("res://advice.gd")
const Market = preload("res://market.gd")
const BLACK := Color("25190f")
const TUBE := Color("030a06")
const GOLD := Color("e8a849")
const MINT := Color("ade4b3")
const DIM := Color("81a88e")
const WARNING := Color("ed5543")
const GRID := Color("284437")
const MINOR := Color("10251c")
var desk: Node2D
var index := -1
var glass: ShaderMaterial
var show_lesson := false
var _notice := ""
var _credit := false
var up_color: Color:
	get: return desk.up_color
var down_color: Color:
	get: return desk.down_color
var key := ""
var tape := preload("res://tape_motion.gd").new()

# Drive the glass from the same clock as the actual bell and the last
# counted candle. Skipping the settlement also cuts the pulse immediately.
func _sync_glass() -> void:
	if not glass: return
	var d:=desk
	var pulse:=Vector2.ZERO
	if d.reel>=d.STRIKE and not d.calm and d.overlay=="":
		var close:Dictionary=d.game.last
		var age:float=d.reel-d.STRIKE
		var stop:bool=close.liquidated and d.tick==close.exit
		if stop: age-=close.exit*d.BEAT
		if age>=0. and age<.26:
			pulse=Vector2(age/.26,1. if stop else .65)
		elif d.reel_verdict and d.verdict_pnl<0:
			var vage:float=d.clock-d.verdict_at
			if vage>=0. and vage<.22:
				pulse=Vector2(vage/.22,.52)
	elif d.reel<0 and not d.calm and d.overlay=="" and d.vfx_at>=0.:
		var vage:float=d.clock-d.vfx_at
		if vage>=0. and vage<.30:
			var changed:=0
			var peak9:=false
			for k in mini(d.vfx_before.size(),d.vfx_after.size()):
				if d.vfx_before[k]!=d.vfx_after[k]:
					changed+=1
					if absi(d.vfx_after[k])==9: peak9=true
			var strength:=clampf(.32+.14*changed,.36,.82)
			if peak9: strength=maxf(strength,.88)
			pulse=Vector2(vage/.30,strength)
	glass.set_shader_parameter("discharge",pulse)

func _footer() -> String:
	var d:=desk
	var g=d.game
	if d.screen!="trade" or d.overlay!="" or d.reel>=0: return ""
	var received:bool=d.new_prize!="" and d.elapsed<2.6 and d.selected<0 and not g.has_played() and not g.signed_contract and not d.expanded
	_credit=received and d.new_prize=="card" and not g.exchanged_last_night() and d.elapsed<1.6
	if d.save_error: return "存档写入失败，请检查磁盘空间"
	if d.alert_time>0: return d.alert
	if received and d.new_prize=="upgrade" and g.fresh_slot>=0:
		return d.tr_text(g.hand[g.fresh_slot].name)+"  +    "+d.tr_text("每次打出，结算 +$%d"%g.UPGRADE_BONUS)
	if received and d.teaching:
		var fresh:String=d.tr_text("新收录")+"  ·  " if d.first_copy else ""
		if d.new_prize=="relic" and not g.relics.is_empty():
			var item:Dictionary=g.relics.back()
			return fresh+d.tr_text(item.name)+"  ·  "+d.tr_text(item.desc)
		if g.exchanged_last_night():
			var slot:int=g.fresh_slot if g.has_piles() else 0
			if slot>=0: return fresh+d.tr_text("换入新牌")+"  ·  "+d.tr_text(g.hand[slot].name)
	if not d.coaching() or d.lesson[0]=="": return ""
	# Once the first play has landed, the cards can still point out a move.
	# Reserve the terminal for material changes and actionable warnings.
	var opening:bool=g.day==1 and not g.has_played()
	if not opening:
		if d.selected>=0 and g.bounty_active and not g.signed_contract and d.lesson.size()>2:
			return d.lesson[2]
		if d.selected>=0: return ""
		if not (g.bounty_active or g.signed_contract or d.cue_target in ["one","long","short"]): return ""
	show_lesson=true
	return d.lesson[0]

func invalidate() -> void:
	var d:=desk
	var g=d.game
	if index==-2: return
	var signature:String
	if index==-1:
		_sync_glass()
		show_lesson=false
		_credit=false
	if index==-3:
		signature=str([d.locale,d.controls.pad,d.hover=="undo"])
	elif index>=10:
		var slot:=index-10
		var item:Dictionary=g.rewards[slot] if d.screen=="reward" and not g.needs_route() and slot<g.rewards.size() else {}
		signature=str([d.locale,d.screen,g.upgrading(),g.bidding(),g.exchanging(),item.get("kind",""),item.get("id",""),item.get("upgraded",false),d.hover=="pick%d"%slot])
	elif index>=0:
		var item:Dictionary=g.hand[index] if index<g.hand.size() else {}
		var name:String=item.get("id","")+("+" if item.get("upgraded",false) else "")
		signature=d.locale+("title" if d.screen in ["title","won","lost"] else name)
	elif d.overlay in d.Preferences.PAGES:
		signature="bios"+d.Preferences.terminal_signature(d)
	elif d.screen=="reward" and not g.needs_route() and d.overlay=="":
		var pop_step:=floori(clampf(d.elapsed/.34,0.,1.)*18.) if not d.calm else 18
		signature=str(["offer",d.locale,d.green_up,d.controls.pad,g.day,g.capital,g.target,g.win_chain,g.rerolled,g.bounty_active,g.replace_slot,g.rewards,d.pending_spend,d.hover,d.holding_key,d.press_key,d.teaching,pop_step])
	elif d.screen in ["title","won","lost"]:
		tape.reset()
		signature="idle"+str(floori(d._now()*12.))+str(d.green_up)
	else:
		tape.sync(g,d.clock,d.calm)
		_notice=_footer()
		var posting:=floori(d.elapsed*30.) if _credit and d.elapsed<.54 and not d.calm else -1
		var tick_step:=floori(clampf((d.clock-d.tick_at)/.16,0.,1.)*10.) if d.reel>=0 and not d.calm else 0
		var verdict_step:=floori(clampf((d.clock-d.verdict_at)/.28,0.,1.)*12.) if d.reel>=0 and d.reel_verdict and not d.calm else 0
		var vfx_step:=floori(clampf((d.clock-d.vfx_at)/.66,0.,1.)*32.) if (d.vfx_at>=0. and d.clock-d.vfx_at<.68 and not d.calm) else -1
		signature=str([tape.revision,_notice,show_lesson,_credit,posting,tick_step,verdict_step,vfx_step,
			d.locale,d.green_up,d.controls.pad,d.screen,g.day,g.deltas,g.used,g.plays(),g.signed_contract,d.side,d.stake,
			d.selected,d.aim,d.tick,d.reel>=0,d.reel_detail,d.reel_verdict,d.cue_target,d.tally_amount() if d.reel>=0 else 0,g.capital,g.contract])
	if key!=signature:
		key=signature
		get_viewport().render_target_update_mode=SubViewport.UPDATE_ONCE
		queue_redraw()

func _draw()->void:
	if index<=-2:
		draw_rect(Rect2(0,0,320,416),Color("131f16"))
		draw_set_transform(Vector2(160,208),0,Vector2(1.69,1.71))
		preload("res://hand.gd")._back(self,index==-3 and desk.hover=="undo")
		if index==-3:
			draw_set_transform_matrix(Transform2D.IDENTITY)
			draw_rect(Rect2(29,156,262,104),Color("f4dea6"))
			draw_rect(Rect2(33,160,254,96),Color("65381c"),false,3.)
			var key:="X" if desk.controls.pad else "Z"
			_label(desk.tr_text("撤回")+"  "+key,44,226,232,58,BLACK,desk.face)
	elif index>=10: _offer_card(index-10)
	elif index>=0: _card()
	elif desk.overlay in desk.Preferences.PAGES: desk.Preferences.terminal(desk,self)
	elif desk.screen=="reward" and not desk.game.needs_route() and desk.overlay=="": _offer_monitor()
	else: _monitor()

func _label(s:String, x:float, y:float, w:float, size:int, ink:Color, font:Font=null, align:=1)->void:
	if index==-1 and font!=desk.terminal: font=desk.tube
	elif not font: font=desk.bold
	var text:String=desk.tr_text(s).replace("\n"," ")
	if font==desk.terminal: text=text.replace("−","-")
	var width:=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	if width>w: size=maxi(10,floori(size*w/width))
	while size>10 and font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x>w: size-=1
	draw_string(font, Vector2(x,y),text,align,w,size,ink)

func _overprint()->void:
	# Two nested, scalloped printing plates interrupt the engraved rule.
	var red:=Color("7f2217")
	var center:=Vector2(160,280)
	for scale:float in [1.,.85]:
		var ring:=PackedVector2Array()
		for step in 121:
			var angle:=TAU*step/120.
			var edge:=1.+.064*cos(20.*angle)
			ring.append(center+Vector2.from_angle(angle)*Vector2(64,23)*scale*edge)
		if scale==1.: draw_colored_polygon(ring,red)
		else: draw_polyline(ring,Plate.STOCK,1.6,true)
	_label("+$%d"%desk.game.UPGRADE_BONUS,117,292,86,33,Plate.STOCK,desk.mono)

func _card()->void:
	var g=desk.game
	var item:Dictionary
	if desk.screen in ["title","won","lost"]:
		item=g._item(g.CARDS[[0,4,16,1,2][index]],"card")
	elif index<g.hand.size(): item=g.hand[index]
	else: return
	var ink:=Color("604023")
	draw_rect(Rect2(0,0,320,416),Plate.STOCK)
	for n in [8,13]:
		draw_rect(Rect2(n,n,320-2*n,416-2*n),ink,false,3. if n==8 else 1.5)
	for a in [-1,1]:
		for b in [-1,1]:
			Plate.ornament(self,Vector2(160-143*a,208-191*b),Vector2(a,b),ink)
	var upgraded:bool=item.get("upgraded",false)
	_label(item.name,42,69,236,54,BLACK,desk.face)
	Plate.icon(self,item.id,Rect2(42,84,236,170 if upgraded else 189))
	var rule_y:=280 if upgraded else 288
	for signum:int in [-1,1]:
		draw_line(Vector2(160+signum*(72 if upgraded else 12),rule_y),Vector2(160+signum*124,rule_y),ink,2,true)
	if upgraded: _overprint()
	else: draw_colored_polygon(PackedVector2Array([Vector2(153,288),Vector2(160,281),Vector2(167,288),Vector2(160,295)]),ink)
	var words:String=desk.tr_text(desk.Hand.description(item))
	if item.id=="front": words=words.replace("，幅度 ","\n幅度 ")
	var layout:=TextParagraph.new()
	layout.width=269
	layout.alignment=HORIZONTAL_ALIGNMENT_CENTER
	layout.break_flags=TextServer.BREAK_MANDATORY|TextServer.BREAK_WORD_BOUND|TextServer.BREAK_ADAPTIVE
	for size in range(33,13,-1):
		layout.clear()
		layout.add_string(words,desk.bold,size)
		if layout.get_size().y<=(82 if upgraded else 94): break
	layout.draw(get_canvas_item(),Vector2(26,(346 if upgraded else 339)-layout.get_size().y*.5),BLACK)
	draw_texture_rect(preload("res://hand.gd")._grain(),Rect2(0,0,320,416),false)

func _offer_card(slot:int)->void:
	var g=desk.game
	if slot>=g.rewards.size(): return
	var item:Dictionary=g.rewards[slot]
	var relic:bool=item.kind=="relic"
	var lit:bool=desk.hover=="pick%d"%slot
	var fill:Color=(Color("1c422c") if lit else Color("13281b")) if relic else Plate.STOCK
	var ink:Color=Color("fff3d4") if relic else BLACK
	var trim:Color=GOLD if relic else Color("604023")
	draw_rect(Rect2(0,0,320,416),fill)
	for n in [8,13]:
		draw_rect(Rect2(n,n,320-2*n,416-2*n),trim,false,3. if n==8 else 1.5)
	for a in [-1,1]:
		for b in [-1,1]:
			Plate.ornament(self,Vector2(160-143*a,208-191*b),Vector2(a,b),trim)
	var title:String=desk.Hand.label(desk,item)
	_label(title,36,69,248,50,ink,desk.face)
	var stamp_note:String=""
	if relic:
		stamp_note="−$%d  ·  "%int(g.DISTRICTS.auction_price)+desk.tr_text("整局生效") if g.bidding() else desk.tr_text("藏品 · 整局生效")
	elif g.upgrading():
		stamp_note=desk.tr_text("每次打出，结算 +$%d"%g.UPGRADE_BONUS)
	var has_stamp:bool=not stamp_note.is_empty()
	if relic:
		Treasury.icon(self,item.id,Rect2(72,88,176,176))
	else:
		Plate.icon(self,item.id,Rect2(42,84,236,168 if has_stamp else 189))
	var rule_y:=272 if has_stamp else 288
	for signum:int in [-1,1]:
		draw_line(Vector2(160+signum*12,rule_y),Vector2(160+signum*124,rule_y),trim,2,true)
	draw_colored_polygon(PackedVector2Array([Vector2(153,rule_y),Vector2(160,rule_y-7),Vector2(167,rule_y),Vector2(160,rule_y+7)]),trim)
	var words:String=desk.tr_text(desk.Hand.description(item))
	if item.id=="front": words=words.replace("，幅度 ","\n幅度 ")
	var layout:=TextParagraph.new()
	layout.width=266
	layout.alignment=HORIZONTAL_ALIGNMENT_CENTER
	layout.break_flags=TextServer.BREAK_MANDATORY|TextServer.BREAK_WORD_BOUND|TextServer.BREAK_ADAPTIVE
	for size in range(31,13,-1):
		layout.clear()
		layout.add_string(words,desk.bold,size)
		if layout.get_size().y<=(72 if has_stamp else 94): break
	layout.draw(get_canvas_item(),Vector2(27,(318 if has_stamp else 339)-layout.get_size().y*.5),ink)
	if has_stamp:
		var badge_ink:Color=GOLD if relic else Color("8c2219")
		var box:=Rect2(34,360,252,32)
		draw_rect(box,Color(badge_ink,.08))
		draw_rect(box,Color(badge_ink,.88),false,1.6)
		_label(stamp_note,42,383,236,21,badge_ink,desk.bold)
	draw_texture_rect(preload("res://hand.gd")._grain(),Rect2(0,0,320,416),false,Color(1.,1.,1.,.45 if relic else 1.))

static func offer_zones(d:Node2D)->Dictionary:
	var g=d.game
	var boxes:Dictionary={}
	boxes["details"]=Rect2(674,82,136,44)
	if g.exchanging() and d.pending_spend=="":
		var count:int=maxi(1,g.hand.size())
		var span:float=776./count
		for i in g.hand.size():
			boxes["replace%d"%i]=Rect2(32.+i*span,248.,span-8.,48.)
	if g.bells:
		if d.pending_spend!="":
			boxes["keep"]=Rect2(326.,346.,216.,50.)
			boxes["spend"]=Rect2(556.,346.,252.,50.)
		else:
			if g.can_reroll(): boxes["reroll"]=Rect2(326.,346.,226.,50.)
			if g.can_bounty(): boxes["bounty"]=Rect2(566.,346.,242.,50.)
	return boxes

func _chip(r:Rect2, text:String, hot:bool, primary:=false)->void:
	var fill:Color=GOLD if (hot or primary) else Color("0a1911")
	var border:Color=GOLD if (hot or primary) else GRID
	var ink:Color=TUBE if (hot or primary) else MINT
	draw_rect(r,fill)
	draw_rect(r,border,false,2.)
	_label(text,r.position.x+8,r.get_center().y+9,r.size.x-16,24,ink,desk.tube)

func _offer_monitor()->void:
	var d:=desk
	var g=d.game
	var q:Dictionary=g.last
	var pnl:int=q.get("pnl",0)
	var boxes:=offer_zones(d)
	draw_rect(Rect2(0,0,840,480),TUBE)
	# Top header: night status, balance, next audit goal.
	var title:String="第 %02d 夜收盘"%g.day if g.day%4 else "%s · 过关"%g.boss
	_label(title,32,49,256,30,GOLD if g.day%4==0 else MINT,d.tube,0)
	_label("资金",292,48,74,25,DIM,d.tube,2)
	_label("$%d"%g.capital,374,53,144,54,GOLD,d.terminal,0)
	var next_act:int=mini(g.day>>2,g.goals.size()-1)
	_label("第 %d 夜目标"%((next_act+1)*4),518,48,166,24,DIM,d.tube,2)
	_label("$%d"%g.goals[next_act],690,52,120,46,MINT,d.terminal,2)
	draw_line(Vector2(28,66),Vector2(812,66),GRID,1.8)
	# Hero P&L verdict block.
	var pop:=0. if d.calm or g.rerolled else sin(PI*clampf(d.elapsed/.34,0.,1.))
	var pnl_col:Color=up_color if pnl>0 else (WARNING if pnl<0 else MINT)
	_label(d._money(pnl),30,132,202,68+roundi(pop*10.),pnl_col,d.terminal,0)
	if d.hover=="details":
		var line:String=d._breakdown(q)
		var para:=TextParagraph.new()
		para.width=428.
		para.break_flags=TextServer.BREAK_MANDATORY|TextServer.BREAK_WORD_BOUND|TextServer.BREAK_ADAPTIVE
		for sz in [22,20,18,16,14]:
			para.clear()
			para.add_string(line,d.tube,sz)
			if para.get_size().y<=64.: break
		para.draw(get_canvas_item(),Vector2(236,112-para.get_size().y*.5),MINT)
	else:
		var total_pts:int=q.path[q.exit]*q.side if q.has("path") else 0
		var summary:String=d._trade_line(q)+"  "+d._money(q.path[q.exit]*q.stake) if q.has("path") else ""
		_label(summary,236,104,424,23,MINT,d.tube,0)
		var extras:=PackedStringArray()
		for item:Dictionary in q.get("details",[]):
			extras.append(d.tr_text(item.name)+" "+d._money(item.value))
		if not extras.is_empty():
			_label("  ·  ".join(extras),236,134,424,21,GOLD if pnl>=0 else WARNING,d.tube,0)
		elif total_pts==0:
			_label("$0",236,134,424,21,DIM,d.tube,0)
	_chip(boxes["details"],"收盘明细",d.hover=="details")
	draw_line(Vector2(28,164),Vector2(812,164),GRID,1.5)
	# Offer instruction & contextual card advice / exchange selector.
	var prompt:String=d.tr_text("选一件奖励")+"  (+$%d)"%Market.CARD_CASH
	if g.upgrading():
		prompt=d.tr_text("印务局")+" · "+d.tr_text("选一张牌升级")+" (+$%d)"%g.UPGRADE_BONUS
	elif g.exchanging():
		prompt=d.tr_text("交易所")+" · "+d.tr_text("选新牌替换「%s」"%d.Hand.label(d,g.hand[g.replace_slot]))
	elif g.bidding():
		var offer_msg:String=d.tr_text("选一件奖励")+" (+$%d / −$%d)"%[Market.CARD_CASH,int(g.DISTRICTS.auction_price)] if g.rewards.back().kind=="relic" else d.tr_text("资金不足，仅选牌")
		prompt=d.tr_text("拍卖行")+" · "+offer_msg
	elif g.has_routes() and g.day%4==2:
		var place:String=g.districts[g.act-1][g.route_log[-1]]
		prompt=d.tr_text("第 %d 夜"%(g.day+1))+" · "+d.tr_text(d.Itinerary._tip(g,place))+" · "+d.tr_text("选一件奖励")
	if d.pending_spend!="":
		prompt=d.tr_text("重抽") if d.pending_spend=="reroll" else d.tr_text("追赏")
	draw_polyline(PackedVector2Array([Vector2(34,193),Vector2(43,202),Vector2(34,211)]),GOLD,3.)
	_label(prompt,56,210,754,27,GOLD,d.tube,0)
	if g.exchanging() and d.pending_spend=="":
		for i in g.hand.size():
			var id:="replace%d"%i
			if boxes.has(id):
				var sel:bool=i==g.replace_slot
				var hot:bool=d.hover==id
				var text:String=d.Hand.label(d,g.hand[i])
				_chip(boxes[id],("▸ " if sel else "")+text,hot,sel)
		var inspect_slot:int=d.hover.to_int() if d.hover.begins_with("replace") else g.replace_slot
		if inspect_slot>=0 and inspect_slot<g.hand.size():
			var old:Dictionary=g.hand[inspect_slot]
			var note:String=d.tr_text("换出")+" · "+d.Hand.label(d,old)+" · "+d.tr_text(d.Hand.description(old)).replace("\n"," ")
			_label(note,34,316,774,20,DIM,d.tube,0)
	else:
		var tip:String=d.Reward._tip(d)
		if not tip.is_empty():
			_label(tip,56,262,754,23,MINT,d.tube,0)
		else:
			_label("1 / 2 / 3",56,262,754,21,DIM,d.tube,0)
	# Win-streak & terminal action bar (replaces riveted 2D bottom box).
	draw_line(Vector2(28,332),Vector2(812,332),GRID,1.5)
	if g.bells:
		var choice:String=d.pending_spend if d.pending_spend!="" else d.hover
		var spend:int=Market.REROLL_COST if g.can_reroll() and choice=="reroll" else (Market.BOUNTY_COST if g.can_bounty() and choice=="bounty" else 0)
		var chain_txt:String=d.tr_text("连胜点")+" %d"%g.win_chain
		if spend>0: chain_txt+=" → %d"%(g.win_chain-spend)
		_label(chain_txt,34,376,278,27,GOLD if g.win_chain>=2 else MINT,d.tube,0)
		_label("盈利 +1，否则清零",34,404,278,19,DIM,d.tube,0)
		if d.pending_spend!="":
			_chip(boxes["keep"],"[ESC] "+d.tr_text("返回"),d.hover=="keep")
			var ok_lbl:String="确认追赏" if d.pending_spend=="bounty" else "确认重抽"
			_chip(boxes["spend"],"[ENTER] "+d.tr_text(ok_lbl),d.hover=="spend",true)
		else:
			if boxes.has("reroll"):
				_chip(boxes["reroll"],"[R] "+d.tr_text("重抽")+" −%d"%Market.REROLL_COST,d.hover=="reroll")
			if boxes.has("bounty"):
				_chip(boxes["bounty"],"[B] "+d.tr_text("追赏")+" −%d"%Market.BOUNTY_COST,d.hover=="bounty")
			if not boxes.has("reroll") and not boxes.has("bounty"):
				var status:String="已重抽 · 选一件奖励" if g.rerolled else ("已追赏 · 下夜密约 +$%d"%Market.BOUNTY_PRIZE if g.bounty_active else "2 连胜点可重抽或追赏")
				_label(status,326,382,482,23,DIM,d.tube,2)
	# Audit forecast footer.
	draw_line(Vector2(28,424),Vector2(812,424),MINOR,1.5)
	var audit_line:String=""
	var act:int=g.day>>2
	if g.day%4==3:
		var gap:int=g.target-g.capital
		if d.hover.begins_with("pick") and d.hover.to_int()<g.rewards.size() and g.rewards[d.hover.to_int()].kind=="card":
			gap-=Market.CARD_CASH
		audit_line=d.tr_text("下夜查账")+" · %s · %s · "%[d.tr_text(Market.BOSS_NAMES[act]),d.tr_text(Market.BOSS_RULES[act])]+d.tr_text("还差 $%d"%gap if gap>0 else "已达标")
	elif g.day in [4,8]:
		audit_line=d.tr_text("下轮查账")+" · "+d.tr_text("第 %d 夜"%((act+1)*4))+" · "+d.tr_text(Market.BOSS_NAMES[act])+" · "+d.tr_text("目标 $%d"%g.goals[act])
	elif d.hover=="bounty" and g.can_bounty():
		audit_line=d.tr_text("与重抽二选一，只有下夜没有密约才退点")
	elif d.hover=="reroll" and g.can_reroll():
		audit_line=d.tr_text("保留现有行情，换一组奖励。每夜只能重抽或追赏一次。")
	if not audit_line.is_empty():
		_label(audit_line,32,458,776,21,DIM,d.tube,0)

func _balance(amount:int)->void:
	# The award is already booked. Move its delta into the readout without
	# showing a temporarily incorrect balance or crediting a card exchange.
	var jump:=0.
	if _credit:
		var t:=1. if desk.calm else clampf(desk.elapsed/.54,0.,1.)
		var slide:=1.-smoothstep(.0,.55,t)
		jump=sin(PI*smoothstep(.34,1.,t))
		_label("+$%d"%desk.game.CARD_CASH,185-24*slide,41+7*slide,109,35,MINT,desk.terminal,2)
	else:
		_label("资金",199,40,95,24,DIM,desk.tube,2)
	_label("$%d"%amount,309,45-4*jump,152,55,GOLD.lerp(MINT,.7*jump),desk.terminal,0)

func _message()->void:
	var color:=GOLD if show_lesson else (WARNING if desk.save_error else MINT)
	draw_line(Vector2(30,440),Vector2(810,440),GRID,1.5)
	draw_polyline(PackedVector2Array([Vector2(43,453),Vector2(51,461),Vector2(43,469)]),color,3.)
	_label(_notice,65,470,726,24,color,desk.tube,0)

func _monitor()->void:
	var d:=desk
	var g=d.game
	draw_rect(Rect2(0,0,840,480),TUBE)
	if d.screen in ["title","won","lost"] or g.deltas.is_empty():
		_idle()
		return
	var counting:bool=d.reel>=0
	var q:Dictionary=g.last if counting else g.preview(d.side,d.stake)
	var targets:Array[int]=[]
	if not counting: targets=g.affected_candles(d.selected,d.aim)
	var values:Array=g.deltas
	if tape.prices.size()!=g.deltas.size()+1: tape.sync(g,d.clock,true)
	var pos:int=g.capital-g.last.pnl+d.tally_amount() if counting else g.capital
	_label("第 %d 夜"%g.day,35,41,153,30,MINT,d.tube,0)
	_balance(pos)
	_label("第 %d 夜目标"%(g.act*4),464,40,193,24,DIM,d.tube,2)
	_label("$%d"%g.target,665,44,145,45,MINT,d.terminal,2)
	draw_line(Vector2(28,54),Vector2(812,54),GRID,1.8)
	_chart(values,q,targets)
	draw_line(Vector2(28,358),Vector2(812,358),GRID,2)
	var compact:=not _notice.is_empty()
	var baseline:=392 if compact else 404
	var total:int=q.path[q.exit]*d.side
	if counting:
		if d.reel_verdict:
			var final_pnl:int=q.pnl
			var vage:float=1. if d.calm else clampf((d.clock-d.verdict_at)/.28,0.,1.)
			var vpop:float=sin(PI*vage)
			var vcol:Color=GOLD if final_pnl>0 else (WARNING if final_pnl<0 else MINT)
			var badge:String="过关" if g.day%4==0 and g.capital>=g.target else ("停手" if q.liquidated else ("落袋" if q.get("took_profit",false) else "收盘"))
			_label(badge,32,402,170,29,WARNING if q.liquidated else GOLD,d.tube,0)
			_label(d._money(final_pnl),210,418,390,72+roundi(vpop*12.),vcol,d.terminal,1)
			_label("点击跳过" if not d.controls.pad else "A  "+d.tr_text("跳过"),610,404,200,22,DIM,d.tube,2)
			var breakdown:=PackedStringArray()
			breakdown.append(d._trade_line(q)+" "+d._money(q.path[q.exit]*q.stake))
			for item:Dictionary in q.details:
				breakdown.append(d.tr_text(item.name)+" "+d._money(item.value))
			_label("  ·  ".join(breakdown),32,462,776,20,MINT,d.tube,0)
		elif not d.counting() and d.reel_detail>=0:
			_label("收盘明细",32,402,200,27,MINT,d.tube,0)
			var running:int=q.path[q.exit]*q.stake
			var shown:=PackedStringArray()
			for idx in mini(d.reel_detail+1,q.details.size()):
				var item:Dictionary=q.details[idx]
				running+=item.value
				shown.append(d.tr_text(item.name)+" "+d._money(item.value))
			_label(d._money(running),240,414,340,62,GOLD if running>=0 else WARNING,d.terminal,1)
			_label("  ·  ".join(shown),32,462,776,21,GOLD,d.tube,0)
		else:
			_label("收盘明细",32,404,200,27,MINT,d.tube,0)
			var cur_val:int=d.tally_amount()
			_label(d._money(cur_val),240,416,345,66,up_color if cur_val>0 else (WARNING if cur_val<0 else GOLD),d.terminal,1)
			_label("A  "+d.tr_text("跳过") if d.controls.pad else "点击跳过",580,406,228,22,DIM,d.tube,2)
			if q.liquidated and d.tick==q.exit:
				_label("第 %d 根触线，算到这一根为止"%(q.exit+1),32,462,776,23,WARNING,d.tube,0)
			elif q.get("took_profit",false) and d.tick==q.exit:
				_label("第 %d 根落袋，算到这一根为止"%(q.exit+1),32,462,776,23,GOLD,d.tube,0)
			else:
				_label("押涨" if d.side==1 else "押跌",34,462,92,24,up_color if d.side==1 else down_color,d.face,0)
				_label("×%d"%d.stake,128,465,62,36,MINT,d.terminal)
				_label("手续费 $%d"%q.fee,204,462,220,24,DIM)
				_label("亏 %d 点停手"%q.stop,469,462,332,24,WARNING if q.liquidated else DIM,d.bold,2)
		return
	else:
		_label("合计",30,baseline,77,27,MINT)
		_label(d._pm(total),112,baseline+6,118,50 if compact else 60,up_color if total>=0 else down_color,d.terminal,0)
		var info:String="可出 %d 张"%(g.play_limit()-g.plays())
		if g.day==1 and g.bells and g.plays()<2: info=d.tr_text("出 2 张")+"   "+d.tr_text("合计")+" +15  →  +$6"
		if q.liquidated: info="第 %d 根停手"%(q.exit+1)
		elif q.get("took_profit",false): info="第 %d 根落袋，算到这一根为止"%(q.exit+1)
		elif q.bell_bonus>0: info=d.tr_text("金铃")+"   +$6"
		elif g.boss!="": info=g.rule
		_label(info,234,baseline,574,26,WARNING if q.liquidated else GOLD,d.bold,2)
	if compact: _message()
	else: draw_line(Vector2(30,426),Vector2(810,426),GRID,1.5)
	var order_y:=427 if compact else 462
	var active_q:Dictionary=q
	_label("押涨" if d.side==1 else "押跌",34,order_y,88,24,up_color if d.side==1 else down_color,d.face,0)
	_label("×%d"%d.stake,124,order_y+3,58,35,MINT,d.terminal)
	var bonus:int=active_q.get("upgrade_bonus",0)
	var tp:int=active_q.get("take_profit",0) if d.side==-1 else 0
	var fee_w:float=148. if (bonus>0 and tp>0) else (164. if (bonus>0 or tp>0) else 240.)
	_label("手续费 $%d"%active_q.fee,190,order_y,fee_w,23,DIM)
	if bonus>0 and tp>0:
		_label(d.tr_text("升级")+" +$%d"%bonus,344,order_y,126,22,GOLD)
		_label("赚 %d 点落袋"%tp,474,order_y,154,22,GOLD if active_q.get("took_profit",false) else Color(GOLD,.82))
		_label("亏 %d 点停手"%active_q.stop,632,order_y,176,22,WARNING if active_q.liquidated else DIM,d.bold,2)
	elif bonus>0:
		_label(d.tr_text("升级")+" +$%d"%bonus,364,order_y,156,23,GOLD)
		_label("亏 %d 点停手"%active_q.stop,530,order_y,278,23,WARNING if active_q.liquidated else DIM,d.bold,2)
	elif tp>0:
		_label("赚 %d 点落袋"%tp,364,order_y,190,23,GOLD if active_q.get("took_profit",false) else Color(GOLD,.82))
		_label("亏 %d 点停手"%active_q.stop,562,order_y,246,23,WARNING if active_q.liquidated else DIM,d.bold,2)
	else:
		_label("亏 %d 点停手"%active_q.stop,466,order_y,342,23,WARNING if active_q.liquidated else DIM,d.bold,2)

func _chart(values:Array, q:Dictionary, targets:Array[int])->void:
	var d:=desk
	var v_high:float=tape.view_high
	var v_low:float=tape.view_low
	var span:float=maxf(1.0,v_high-v_low)
	var limit:int=-d.side*q.stop
	const CHART_LEFT:=80.0
	const CHART_WIDTH:=730.0
	const CHART_TOP:=78.0
	const CHART_HEIGHT:=226.0
	const CHART_BOTTOM:=CHART_TOP+CHART_HEIGHT
	var step:=CHART_HEIGHT/span
	var zero:=CHART_TOP+v_high*step
	var spacing:=CHART_WIDTH/values.size()
	# Share the grid with the committed prices. Aim never moves any candle,
	# including downstream candles whose future opening price would change.
	for k in range(1,values.size()):
		var x:=CHART_LEFT+spacing*k
		draw_line(Vector2(x,60),Vector2(x,318),MINOR,1.)
	var hi_tick:int=tape.high
	var lo_tick:int=tape.low
	var tick_step:int=2 if span<=12. else (5 if span<=30. else 10)
	var zero_y:float=clampf(roundf(zero),CHART_TOP-4.,CHART_BOTTOM+4.)
	for j in [hi_tick,0,lo_tick]:
		var y:float=roundf(zero-j*step)
		if y<CHART_TOP-6. or y>CHART_BOTTOM+6.: continue
		if j!=0 and absf(y-zero_y)<22.: continue
		draw_line(Vector2(CHART_LEFT,y),Vector2(CHART_LEFT+CHART_WIDTH,y),GRID if j else Color("486957"),1.5)
		_label(d._pm(j),6,y+9,66,31,DIM,d.terminal,2)
	var first_tick:int=ceili(v_low/float(tick_step))*tick_step
	var last_tick:int=floori(v_high/float(tick_step))*tick_step
	for j in range(first_tick,last_tick+1,tick_step):
		if j==0 or j==hi_tick or j==lo_tick: continue
		var y:=zero-j*step
		if y<=CHART_TOP+14. or y>=CHART_BOTTOM-14.: continue
		draw_line(Vector2(CHART_LEFT,y),Vector2(CHART_LEFT+CHART_WIDTH,y),MINOR,1.)
		draw_line(Vector2(CHART_LEFT,y),Vector2(CHART_LEFT+8.,y),GRID,1.8)
		if absf(y-zero_y)>=24. and absf(y-(zero-hi_tick*step))>=22. and absf(y-(zero-lo_tick*step))>=22.:
			_label(d._pm(j),6,y+8,66,24,Color(DIM,.68),d.terminal,2)
	# Stop-loss line: draw in-place when inside view, or pin neatly at the
	# chart edge so a distant stop never squashes the main candles.
	if v_low<=float(limit) and float(limit)<=v_high:
		var sy:float=zero-limit*step
		var dash_col:=Color(WARNING,.76 if q.liquidated else .46)
		for dx in range(int(CHART_LEFT)+6,int(CHART_LEFT+CHART_WIDTH)-6,16):
			draw_line(Vector2(dx,sy),Vector2(minf(dx+9.,CHART_LEFT+CHART_WIDTH),sy),dash_col,1.8 if q.liquidated else 1.3)
		draw_colored_polygon(PackedVector2Array([Vector2(CHART_LEFT-7.,sy-6.),Vector2(CHART_LEFT+6.,sy),Vector2(CHART_LEFT-7.,sy+6.)]),WARNING)
		_label(d._pm(limit),724,sy-6 if limit>=0 else sy+21,84,22,Color(WARNING,.90),d.terminal,2)
	else:
		var below:bool=float(limit)<v_low
		var py:float=(CHART_BOTTOM+7.) if below else (CHART_TOP-7.)
		var pin_col:=Color(WARNING,.52)
		for dx in range(int(CHART_LEFT)+12,int(CHART_LEFT+CHART_WIDTH)-96,24):
			draw_line(Vector2(dx,py),Vector2(minf(dx+8.,CHART_LEFT+CHART_WIDTH-96.),py),pin_col,1.1)
		var tri_y:=py+(4. if below else -4.)
		draw_colored_polygon(PackedVector2Array([Vector2(726,py),Vector2(736,py),Vector2(731,tri_y)]),Color(WARNING,.75))
		_label(d._pm(limit),738,py+7.,70,20,Color(WARNING,.78),d.terminal,2)
	var tp:int=q.get("take_profit",0) if d.side==-1 else 0
	var tp_price:int=-tp
	if tp>0:
		if v_low<=float(tp_price) and float(tp_price)<=v_high:
			var ty:float=zero-tp_price*step
			var tp_hit:bool=q.get("took_profit",false)
			var tp_col:=Color(GOLD,.84 if tp_hit else .44)
			for dx in range(int(CHART_LEFT)+6,int(CHART_LEFT+CHART_WIDTH)-6,16):
				draw_line(Vector2(dx,ty),Vector2(minf(dx+9.,CHART_LEFT+CHART_WIDTH),ty),tp_col,1.8 if tp_hit else 1.3)
			draw_colored_polygon(PackedVector2Array([Vector2(CHART_LEFT,ty-6.),Vector2(CHART_LEFT+7.,ty),Vector2(CHART_LEFT,ty+6.),Vector2(CHART_LEFT-7.,ty)]),GOLD)
			_label(d._pm(tp_price),724,ty+21 if ty<CHART_BOTTOM-14. else ty-6,84,22,Color(GOLD,.92),d.terminal,2)
		else:
			var tp_below:bool=float(tp_price)<v_low
			var tpy:float=(CHART_BOTTOM+7.) if tp_below else (CHART_TOP-7.)
			var ttri:=tpy+(4. if tp_below else -4.)
			draw_colored_polygon(PackedVector2Array([Vector2(640,tpy),Vector2(650,tpy),Vector2(645,ttri)]),Color(GOLD,.75))
			_label(d._pm(tp_price),652,tpy+7.,68,20,Color(GOLD,.80),d.terminal,2)
	var vfx_age:float=d.clock-d.vfx_at
	var vfx_on:bool=not d.calm and d.reel<0 and d.vfx_at>=0. and vfx_age>=0. and vfx_age<.66 and d.vfx_before.size()==values.size() and d.vfx_after.size()==values.size()
	var bar_centers:Array[Vector2]=[]
	var bar_tops:Array[float]=[]
	var bar_bottoms:Array[float]=[]
	for i in values.size():
		var x:=roundf(CHART_LEFT+spacing*(i+.5))
		var v:int=d.game.deltas[i]
		var targeted:bool=i in targets
		var hit:bool=vfx_on and (d.vfx_after[i]!=d.vfx_before[i] or i in d.vfx_targets)
		var shade:=1.0
		if d.reel>=0: shade=1.0 if d.tick>=i and i<=q.exit else .18
		elif (q.liquidated or q.get("took_profit",false)) and i>q.exit: shade=.30
		var change:=tape.prices[i+1]-tape.prices[i]
		var col:=Color(down_color.lerp(up_color,smoothstep(-.65,.65,change)),shade)
		var y0:=zero-tape.prices[i]*step
		var y1:=zero-tape.prices[i+1]*step
		var width:=minf(88.,spacing*.56)
		var rect:=Rect2(x-width*.5,minf(y0,y1),width,maxf(2.0,absf(y0-y1)))
		bar_centers.append(rect.get_center())
		bar_tops.append(rect.position.y)
		bar_bottoms.append(rect.end.y)
		if i==d.aim or d.cue_target=="bar%d"%i:
			draw_rect(Rect2(x-spacing*.45,58,spacing*.90,296),Color(GOLD,.09))
			draw_colored_polygon(PackedVector2Array([Vector2(x-10,58),Vector2(x+10,58),Vector2(x,70)]),GOLD)
		elif targeted:
			draw_rect(Rect2(x-spacing*.45,58,spacing*.90,296),Color(GOLD,.045))
		var bar_rect:=rect
		var pop_amt:=0.
		var blast:=0.
		if hit:
			var hit_u:=clampf(vfx_age/.46,0.,1.)
			blast=pow(sin(PI*smoothstep(0.,1.,hit_u)),.75)
			bar_rect=rect.grow_individual(width*.18*blast,maxf(8.,rect.size.y*.18)*blast,width*.18*blast,maxf(8.,rect.size.y*.18)*blast)
			draw_rect(Rect2(x-spacing*.46,58,spacing*.92,296),Color(GOLD,.16*blast))
		if d.reel>=0 and i==d.tick and i<=q.exit:
			var age:float=1. if d.calm else clampf((d.clock-d.tick_at)/.16,0.,1.)
			pop_amt=sin(PI*age)
			bar_rect=rect.grow_individual(width*.13*pop_amt,maxf(6.,rect.size.y*.14)*pop_amt,width*.13*pop_amt,maxf(6.,rect.size.y*.14)*pop_amt)
			draw_rect(Rect2(x-spacing*.45,58,spacing*.90,296),Color(GOLD if v*d.side>=0 else WARNING,.10+.09*pop_amt))
		var draw_col:=col.lerp(Color("fff8dc"),.54*blast) if blast>.01 else col
		draw_line(Vector2(x,maxf(64.,bar_rect.position.y-10.)),Vector2(x,minf(316.,bar_rect.end.y+10.)),draw_col,4)
		draw_rect(bar_rect,draw_col)
		if blast>.02:
			draw_rect(bar_rect.grow(3.5),Color("fff4ce",.92*blast),false,2.8)
			draw_rect(bar_rect.grow(7.5),Color(GOLD,.45*blast),false,1.6)
		if d.reel>=0 and i==d.tick and i<=q.exit:
			draw_rect(bar_rect.grow(3),GOLD if v*d.side>=0 else WARNING,false,2.5)
		if d.reel>=0 and i<=d.tick and i<=q.exit:
			var delta_money:int=v*d.side*d.stake
			var lift_px:float=8.*pop_amt if i==d.tick else 0.
			var label_y:float=bar_rect.position.y-14.-lift_px if bar_rect.position.y>=102. else minf(316.,bar_rect.end.y+24.+lift_px)
			var mcol:Color=GOLD if delta_money>0 else (WARNING if delta_money<0 else MINT)
			var msz:int=mini(32 if i==d.tick else 24, maxi(17, roundi(spacing*0.34)))
			_label(d._money(delta_money),x-spacing*.47,label_y,spacing*.94,msz,mcol,d.terminal)
		if targeted:
			draw_rect(rect.grow(4),GOLD,false,2.5)
		_label(d._pm(v),x-44,347,88,46,GOLD if (targeted or blast>.25) else col,d.terminal)
		if q.liquidated and i==q.exit:
			draw_circle(Vector2(x,y1),9 if d.reel>=0 and d.tick==i else 8,WARNING)
			draw_circle(Vector2(x,y1),4,GOLD)
		elif q.get("took_profit",false) and i==q.exit:
			draw_circle(Vector2(x,y1),9 if d.reel>=0 and d.tick==i else 8,GOLD)
			draw_circle(Vector2(x,y1),4,TUBE)
	if vfx_on:
		_play_vfx(vfx_age,bar_centers,bar_tops,bar_bottoms,spacing,zero,step,CHART_LEFT,CHART_WIDTH,CHART_TOP,CHART_BOTTOM)

func _play_vfx(age:float, centers:Array[Vector2], tops:Array[float], bottoms:Array[float],
		spacing:float, zero:float, step:float, c_left:float, c_width:float, c_top:float, c_bottom:float)->void:
	var d:=desk
	var n:=centers.size()
	if n==0 or d.vfx_origin<0 or d.vfx_origin>=n: return
	var cid:String=d.vfx_card
	var src:Vector2=centers[d.vfx_origin]
	var fade:=1.-smoothstep(.34,.64,age)
	# 1. Category-specific phosphor energy choreography.
	if cid in ["echo","invert","spread","ends","follow","pair","twins","fix","limit"]:
		var u:=clampf(age/.42,0.,1.)
		var launch_a:=(1.-smoothstep(0.,.55,u))*.80
		if launch_a>.02:
			draw_arc(src,lerpf(8.,34.,smoothstep(0.,.55,u)),0.,TAU,28,Color(GOLD,launch_a),2.6,true)
		for t_idx in d.vfx_targets:
			if t_idx==d.vfx_origin or t_idx<0 or t_idx>=n: continue
			var dst:Vector2=centers[t_idx]
			var arc_h:float=-clampf(absf(dst.x-src.x)*.28+36.,42.,106.)
			var mid:Vector2=(src+dst)*.5+Vector2(0.,arc_h)
			var pts:=PackedVector2Array()
			var segs:=18
			var head_u:=smoothstep(0.,1.,minf(u*1.32,1.))
			var tail_u:=smoothstep(.28,1.,u)
			for s in segs+1:
				var st:=lerpf(tail_u,head_u,float(s)/segs)
				var q0:=src.lerp(mid,st)
				var q1:=mid.lerp(dst,st)
				pts.append(q0.lerp(q1,st))
			if pts.size()>=2 and head_u>tail_u+.02:
				draw_polyline(pts,Color(GOLD,.38*fade),12.,true)
				draw_polyline(pts,Color("ffe8a6",.86*fade),5.,true)
				draw_polyline(pts,Color("fffdf2",.96*fade),2.2,true)
				var tip:=pts[-1]
				draw_circle(tip,11.*fade,Color(GOLD,.45*fade))
				draw_circle(tip,4.8*fade,Color("fffef4",fade))
			if u>.35:
				var imp_u:=clampf((u-.35)/.65,0.,1.)
				draw_arc(dst,lerpf(8.,46.,smoothstep(0.,1.,imp_u)),0.,TAU,28,Color(GOLD,(1.-imp_u)*.82),2.8,true)
	elif cid=="pivot":
		var u:=smoothstep(0.,1.,clampf(age/.46,0.,1.))
		var x0:float=src.x-spacing*.42
		var x1:float=c_left+c_width
		var wx:=lerpf(x0,x1,u)
		var wfade:=1.-smoothstep(.30,.58,age)
		var band_w:=minf(82.,wx-x0)
		draw_rect(Rect2(maxf(x0,wx-band_w),c_top-14.,band_w,c_bottom-c_top+28.),Color(GOLD,.15*wfade))
		draw_rect(Rect2(maxf(x0,wx-minf(24.,band_w)),c_top-14.,minf(24.,band_w),c_bottom-c_top+28.),Color("fff4ce",.22*wfade))
		draw_line(Vector2(wx,c_top-14.),Vector2(wx,c_bottom+14.),Color(GOLD,.52*wfade),10.)
		draw_line(Vector2(wx,c_top-14.),Vector2(wx,c_bottom+14.),Color("fff9e0",.96*wfade),3.8)
	elif cid in ["mirror","rally","damp"]:
		var u:=clampf(age/.46,0.,1.)
		var wfade:=pow(sin(PI*u),.75)
		var ref_v:int=d.vfx_before[d.vfx_origin]
		var scan_y:float=clampf(zero-ref_v*step,c_top+8.,c_bottom-8.) if cid=="mirror" else clampf(zero,c_top+8.,c_bottom-8.)
		draw_line(Vector2(c_left,scan_y),Vector2(c_left+c_width,scan_y),Color(GOLD,.38*wfade),14.)
		draw_line(Vector2(c_left,scan_y),Vector2(c_left+c_width,scan_y),Color("fff8de",.95*wfade),3.2)
		var lock_r:=lerpf(8.,38.,smoothstep(0.,1.,u))
		draw_arc(src,lock_r,0.,TAU,28,Color(GOLD,.75*(1.-u)),2.6,true)
	elif cid=="absorb":
		var right_idx:int=(d.vfx_origin+1)%n
		var from_pt:Vector2=centers[right_idx]
		var u:=clampf(age/.48,0.,1.)
		for m in 8:
			var mu:=clampf((u-m*.055)/.54,0.,1.)
			if mu<=0. or mu>=1.: continue
			var mid:=(from_pt+src)*.5+Vector2(0.,-48.-m*5.)
			var pos:=from_pt.lerp(mid,mu).lerp(mid.lerp(src,mu),mu)
			draw_rect(Rect2(pos-Vector2(4,4),Vector2(8,8)),Color(GOLD,.55*sin(PI*mu)))
			draw_rect(Rect2(pos-Vector2(2.5,2.5),Vector2(5,5)),Color("fff8dc",sin(PI*mu)))
		var ring_r:=lerpf(14.,68.,smoothstep(.12,.96,u))
		draw_arc(src,ring_r,0.,TAU,32,Color(GOLD,.82*(1.-u)),3.0,true)
	elif cid=="front":
		var u:=smoothstep(0.,1.,clampf(age/.44,0.,1.))
		var dst:Vector2=centers[0]
		var trail_y:float=lerpf(src.y,dst.y,.5)
		var head_x:float=lerpf(src.x,dst.x,u)
		var tail_x:float=lerpf(src.x,dst.x,maxf(0.,u-.48))
		draw_line(Vector2(tail_x,trail_y),Vector2(head_x,trail_y),Color(GOLD,.45*fade),16.)
		draw_line(Vector2(tail_x,trail_y),Vector2(head_x,trail_y),Color("fff8dc",.96*fade),4.0)
		for k in 4:
			var cx:float=lerpf(dst.x,src.x,.16+.22*k)
			var chev:=PackedVector2Array([Vector2(cx+11,trail_y-13),Vector2(cx-7,trail_y),Vector2(cx+11,trail_y+13)])
			draw_polyline(chev,Color(GOLD,.82*fade),3.0,true)
	elif cid in ["flip","double"]:
		var u:=clampf(age/.48,0.,1.)
		var r1:=lerpf(12.,82.,smoothstep(0.,1.,u))
		var r2:=lerpf(8.,54.,smoothstep(.08,1.,u))
		var a1:=(1.-u)*.92
		draw_arc(src,r1,0.,TAU,36,Color(GOLD,a1),3.4,true)
		draw_arc(src,r2,0.,TAU,32,Color("fff8dc",a1*.92),2.2,true)
		var flare:=(1.-u)*34.
		if cid=="flip":
			draw_line(src+Vector2(-flare,0),src+Vector2(flare,0),Color("fff8dc",a1),3.2)
			draw_line(src+Vector2(0,-flare*1.45),src+Vector2(0,flare*1.45),Color(GOLD,a1),3.4)
		else:
			var d_fl:=flare*.95
			draw_line(src+Vector2(-d_fl,-d_fl),src+Vector2(d_fl,d_fl),Color("fff8dc",a1),3.0)
			draw_line(src+Vector2(-d_fl,d_fl),src+Vector2(d_fl,-d_fl),Color(GOLD,a1),3.0)
	# 2. Radial deterministic CRT pixel sparks & floating impact stamps on every altered bar.
	var spark_u:=clampf(age/.56,0.,1.)
	var spark_alpha:=1.-smoothstep(.38,1.,spark_u)
	var badge_alpha:=smoothstep(.02,.09,age)*(1.-smoothstep(.40,.64,age))
	for i in n:
		var old_v:int=d.vfx_before[i]
		var new_v:int=d.vfx_after[i]
		if old_v==new_v and not (cid=="front" and i==0): continue
		var anchor:=Vector2(centers[i].x,tops[i] if new_v>=0 else bottoms[i])
		var hot_col:Color=GOLD if absi(new_v)==9 else (up_color if new_v>old_v else down_color)
		if spark_alpha>.02:
			for k in 12:
				var ang:=float(k)*TAU/12.+float(i)*.73
				var spd:=28.+float((k*17+i*13)%32)
				var dist:=spd*smoothstep(0.,1.,spark_u)
				var p:=anchor+Vector2(cos(ang)*dist,sin(ang)*dist+18.*spark_u*spark_u)
				var sz:=5. if k%2==0 else 3.5
				var sc:Color=Color("fff9e0",spark_alpha) if k%3==0 else Color(hot_col,spark_alpha*.94)
				draw_rect(Rect2(p-Vector2(sz*.5,sz*.5),Vector2(sz,sz)),sc)
		if badge_alpha>.02:
			var tag:String=""
			if cid=="front" and i==0: tag="↑+4"
			elif absi(new_v)==9 and absi(old_v)<9: tag="=9"
			elif signi(new_v)==-signi(old_v) and absi(new_v)==absi(old_v): tag=d._pm(new_v)
			elif cid=="double" and i==d.vfx_origin: tag="×2+2"
			elif cid=="pair" and i in d.vfx_targets: tag="×2"
			else: tag=d._pm(new_v-old_v)
			var rise:=24.*smoothstep(0.,1.,clampf(age/.60,0.,1.))
			var ly:float=maxf(c_top+20.,tops[i]-12.-rise) if tops[i]>=c_top+26. else minf(c_bottom-6.,bottoms[i]+26.+rise*.4)
			var pill_w:=minf(spacing*.86,88.)
			var pill:=Rect2(centers[i].x-pill_w*.5,ly-25.,pill_w,30.)
			draw_rect(pill,Color(TUBE,.72*badge_alpha))
			draw_rect(pill,Color(GOLD,.45*badge_alpha),false,1.4)
			var bcol:Color=Color("fff9e0",badge_alpha) if absi(new_v)==9 else Color(GOLD,badge_alpha)
			_label(tag,centers[i].x-spacing*.45,ly,spacing*.90,mini(30,maxi(20,roundi(spacing*.36))),bcol,d.terminal)

func _idle()->void:
	var terms:=[2,3,-2,4,-3,2,-1,4]
	var y:=374.
	for i in 5:
		draw_line(Vector2(32,71+81*i),Vector2(808,71+81*i),MINOR,1.)
	for i in terms.size():
		var height:float=terms[i]*27.
		if i==7: height+=sin(desk._now()*1.5)*25.+cos(desk._now()*4.3)*8.
		var col:=up_color if height>0 else down_color
		var x:=79.+i*97.
		draw_line(Vector2(x,y+signf(height)*16.),Vector2(x,y-height-signf(height)*16.),col,6)
		draw_rect(Rect2(x-27,minf(y,y-height),54,absf(height)),col)
		y-=height
