extends Node2D
## A live phosphor display or printed slip, rendered on the actual mesh.
const Plate = preload("res://banknote.gd")
const Rules = preload("res://hand.gd").RULES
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
		if age<.26:
			pulse=Vector2(age/.26,1. if stop else .65)
	glass.set_shader_parameter("discharge",pulse)

func _footer() -> String:
	var d:=desk
	var g=d.game
	if d.screen!="trade" or d.overlay!="" or d.reel>=0: return ""
	var received:bool=d.new_prize!="" and d.elapsed<2.6 and d.selected<0 and g.used.is_empty() and not g.signed_contract and not d.expanded
	_credit=received and d.new_prize=="card" and not g.exchanged_last_night() and d.elapsed<1.6
	if d.save_error: return "存档写入失败，请检查磁盘空间"
	if d.alert_time>0: return d.alert
	if d.hover.begins_with("relic") and not d.dragging:
		var idx:int=d.hover.to_int()
		if idx<g.relics.size():
			var relic:Dictionary=g.relics[idx]
			return d.tr_text(relic.name)+"  ·  "+d.tr_text(relic.desc)
	if d.hover=="help": return d.tr_text("玩法练习")+"    [H]"
	if d.hover=="menu": return d.tr_text("设置")+"    [ESC]"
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
	show_lesson=true
	var pointed:bool=d.cue_target!="" and d.hover==d.cue_target
	var explain:bool=d.aim<0 and (pointed or d.thinking>4. or (d.elapsed>4. and g.used.is_empty() and d.selected<0))
	return d.lesson[2] if d.lesson.size()>2 and explain else d.lesson[0]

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
	elif index>=0:
		var item:Dictionary=g.hand[index] if index<g.hand.size() else {}
		var name:String=item.get("id","")+("+" if item.get("upgraded",false) else "")
		signature=d.locale+("title" if d.screen in ["title","won","lost"] else name)
	elif d.overlay in d.Preferences.PAGES:
		signature="bios"+d.Preferences.terminal_signature(d)
	elif d.screen in ["title","won","lost"]:
		tape.reset()
		signature="idle"+str(floori(d._now()*12.))+str(d.green_up)
	else:
		tape.sync(g,d.clock,d.calm)
		_notice=_footer()
		var posting:=floori(d.elapsed*30.) if _credit and d.elapsed<.54 and not d.calm else -1
		signature=str([tape.revision,_notice,show_lesson,_credit,posting,
			d.locale,d.green_up,d.controls.pad,d.screen,g.day,g.deltas,g.used,g.signed_contract,d.side,d.stake,
			d.selected,d.aim,d.tick,d.reel>=0,d.cue_target,d.tally_amount() if d.reel>=0 else 0,g.capital,g.contract])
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
	elif index>=0: _card()
	elif desk.overlay in desk.Preferences.PAGES: desk.Preferences.terminal(desk,self)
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
	var words:String=desk.tr_text(Rules.get(item.id,item.desc))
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

func _balance(amount:int)->void:
	# The award is already booked. Move its delta into the readout without
	# showing a temporarily incorrect balance or crediting a card exchange.
	var jump:=0.
	if _credit:
		var t:=1. if desk.calm else clampf(desk.elapsed/.54,0.,1.)
		var slide:=1.-smoothstep(.0,.55,t)
		jump=sin(PI*smoothstep(.34,1.,t))
		_label("+$%d"%desk.game.CARD_CASH,185-24*slide,49+9*slide,109,39,MINT,desk.terminal,2)
	else:
		_label("资金",199,48,95,26,DIM,desk.tube,2)
	_label("$%d"%amount,309,53-4*jump,152,61,GOLD.lerp(MINT,.7*jump),desk.terminal,0)

func _message()->void:
	var color:=GOLD if show_lesson else (WARNING if desk.save_error else MINT)
	draw_line(Vector2(30,410),Vector2(810,410),GRID,1.5)
	draw_polyline(PackedVector2Array([Vector2(43,428),Vector2(51,436),Vector2(43,444)]),color,3.)
	# Two lines keep longer translations legible on a small faceplate.
	var caption:=TextParagraph.new()
	caption.width=726
	caption.break_flags=TextServer.BREAK_MANDATORY|TextServer.BREAK_WORD_BOUND|TextServer.BREAK_ADAPTIVE
	var text:String=desk.tr_text(_notice).replace("\n"," ")
	for size in [27,24,22,20,18,16,14]:
		caption.clear()
		caption.add_string(text,desk.tube,size)
		if caption.get_size().y<=52: break
	# Avoid leaving a single word or syllable on the second line.
	if caption.get_line_count()==2 and caption.get_line_width(1)<360.:
		caption.width=.62*(caption.get_line_width(0)+caption.get_line_width(1))
		if caption.get_line_count()>2: caption.width=726
	caption.draw(get_canvas_item(),Vector2(65,436-caption.get_size().y*.5),color)

func _monitor()->void:
	var d:=desk
	var g=d.game
	draw_rect(Rect2(0,0,840,480),TUBE)
	if d.screen in ["title","won","lost"] or g.deltas.is_empty():
		_idle()
		return
	var counting:bool=d.reel>=0
	var q:Dictionary=g.last if counting else g.preview(d.side,d.stake)
	var values:Array=g.inspect_card(d.selected,d.aim) if not counting else []
	var ghost:=not values.is_empty()
	if not ghost: values=g.deltas
	if tape.prices.size()!=g.deltas.size()+1: tape.sync(g,d.clock,true)
	var pos:int=g.capital-g.last.pnl+d.tally_amount() if counting else g.capital
	_label("第 %d 夜"%g.day,35,49,153,32,MINT,d.tube,0)
	_balance(pos)
	_label("第 %d 夜目标"%(g.act*4),464,48,193,26,DIM,d.tube,2)
	_label("$%d"%g.target,665,52,145,49,MINT,d.terminal,2)
	draw_line(Vector2(28,65),Vector2(812,65),GRID,1.8)
	var proposed:Dictionary=g.preview_deltas(values,d.side,d.stake,d.selected) if ghost else q
	_chart(values,q,ghost)
	draw_line(Vector2(28,326),Vector2(812,326),GRID,2)
	var compact:=not _notice.is_empty()
	var baseline:=362 if compact else 381
	var total:int=q.path[q.exit]*d.side
	if counting:
		_label("收盘明细",28,389,250,30,MINT,d.face,0)
		_label(d._money(d.tally_amount()),240,402,345,68,GOLD,d.terminal)
		_label("A  "+d.tr_text("跳过") if d.controls.pad else "点击跳过",564,390,242,25,MINT,d.ui,2)
	else:
		_label("合计",30,baseline,77,29,MINT)
		_label(d._pm(total),116,baseline+7,118,54 if compact else 68,up_color if total>=0 else down_color,d.terminal,0)
		var info:String="可出 %d 张"%(g.play_limit()-g.used.size())
		if g.day==1 and g.bells and g.used.size()<2: info=d.tr_text("出 2 张")+"   "+d.tr_text("合计")+" +15  →  +$6"
		if q.liquidated: info="第 %d 根触线，算到这一根为止"%(q.exit+1)
		elif q.bell_bonus>0: info=d.tr_text("金铃")+"   +$6"
		elif g.boss!="": info=g.rule
		if ghost:
			var next:int=proposed.path[proposed.exit]*d.side
			_label("→  "+d._pm(next),231,baseline+6,150,52,GOLD,d.terminal,0)
			info=d.tr_text("预览")
			if proposed.liquidated: info+="    "+d.tr_text("第 %d 根触线，算到这一根为止"%(proposed.exit+1))
		var left:=394 if ghost else 236
		_label(info,left,baseline,805-left,28,WARNING if proposed.liquidated else GOLD,d.bold,2)
	if compact: _message()
	else: draw_line(Vector2(30,411),Vector2(810,411),GRID,1.5)
	var order_y:=401 if compact else 448
	_label("押涨" if d.side==1 else "押跌",36,order_y,98,26,up_color if d.side==1 else down_color,d.face,0)
	_label("×%d"%d.stake,134,order_y+3,66,38,MINT,d.terminal)
	var bonus:int=proposed.get("upgrade_bonus",0)
	_label("手续费 $%d"%q.fee,214,order_y,160 if bonus else 241,25,DIM)
	if bonus: _label(d.tr_text("升级")+" +$%d"%bonus,381,order_y,152,25,GOLD)
	var stop_left:=542 if bonus else 469
	_label("亏 %d 点停手"%q.stop,stop_left,order_y,801-stop_left,25,WARNING if q.liquidated else DIM,d.bold,2)

func _chart(values:Array, q:Dictionary, ghost:bool)->void:
	var d:=desk
	var high:=tape.high
	var low:=tape.low
	var limit:int=-d.side*q.stop
	var step:=161.0/(high-low)
	var zero:=96.0+high*step
	var spacing:=714.0/values.size()
	# Share the grid with the committed prices. Aim never moves any candle,
	# including downstream candles whose future opening price would change.
	for k in range(1,values.size()):
		var x:=87.+spacing*k
		draw_line(Vector2(x,76),Vector2(x,270),MINOR,1.)
	for j in [high,0,low]:
		var y:float=round(zero-j*step)
		if j!=0 and absf(y-zero)<23: continue
		draw_line(Vector2(88,y),Vector2(802,y),GRID if j else Color("486957"),1.5)
		_label(d._pm(j),7,y+9,68,33,DIM,d.terminal,2)
	for j in range(low+1,high):
		if j%5!=0 or j==0: continue
		var y:=zero-j*step
		draw_line(Vector2(88,y),Vector2(802,y),MINOR,1.)
		draw_line(Vector2(88,y),Vector2(96,y),GRID,1.8)
	if low<=limit and limit<=high:
		var sy:float=zero-limit*step
		draw_colored_polygon(PackedVector2Array([Vector2(81,sy-7),Vector2(94,sy),Vector2(81,sy+7)]),WARNING)
	for i in values.size():
		var x:=roundf(87+spacing*(i+.5))
		var v:int=d.game.deltas[i]
		var edited:bool=ghost and values[i]!=v
		var shade:=1.0
		if d.reel>=0: shade=1.0 if d.tick>=i and i<=q.exit else .18
		elif q.liquidated and i>q.exit: shade=.30
		var change:=tape.prices[i+1]-tape.prices[i]
		var col:=Color(down_color.lerp(up_color,smoothstep(-.65,.65,change)),shade)
		var y0:=zero-tape.prices[i]*step
		var y1:=zero-tape.prices[i+1]*step
		var width:=minf(73.,spacing*.5)
		var rect:=Rect2(x-width*.5,minf(y0,y1),width,maxf(1.5,absf(y0-y1)))
		if i==d.aim or d.cue_target=="bar%d"%i:
			draw_rect(Rect2(x-spacing*.44,73,spacing*.88,247),Color(GOLD,.075))
			draw_colored_polygon(PackedVector2Array([Vector2(x-10,72),Vector2(x+10,72),Vector2(x,85)]),GOLD)
		draw_line(Vector2(x,rect.position.y-11),Vector2(x,rect.end.y+11),col,4)
		draw_rect(rect,col)
		if edited:
			draw_rect(rect.grow(4),GOLD,false,2.5)
			_label(d._pm(v)+"→"+d._pm(values[i]),x-spacing*.48,309,spacing*.96,40,GOLD,d.terminal)
		else:
			_label(d._pm(v),x-42,311,84,49,col,d.terminal)
		if q.liquidated and i==q.exit:
			draw_circle(Vector2(x,y1),8,WARNING)
			draw_circle(Vector2(x,y1),4,GOLD)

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
