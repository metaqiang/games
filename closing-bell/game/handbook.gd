extends RefCounted
## Inventory is printed directly into the 840 × 480 terminal texture.
## Show membership in collection order, never reveal the shuffle order.
const PILES := ["手","抽","弃"]

static func _header(d: Node2D, c: Node2D) -> void:
	var g=d.game
	var crt=d.Preferences
	crt._write(c,d.terminal,d.tr_text("牌库")+"  %d"%g.deck.size(),96,51,194,crt.AMBER,40)
	var counts: Array[int]=[g.hand.size(),g.draw_pile.size(),g.discard_pile.size()]
	for i in (3 if g.has_piles() else 1):
		var x:=300+i*134
		crt._write(c,d.terminal,d.tr_text(PILES[i]),x,51,76,crt.GREEN,29,HORIZONTAL_ALIGNMENT_RIGHT)
		crt._write(c,d.terminal,str(counts[i]),x+87,51,40,crt.AMBER if i==0 else crt.GREEN,32)

static func _cards(d: Node2D, c: Node2D) -> void:
	var g=d.game
	var crt=d.Preferences
	var rows:=maxi(3,ceili(g.deck.size()*.5))
	var step:=290./rows
	var compact:=rows>5
	c.draw_rect(Rect2(419,96,2,268),crt.RULE)
	for i: int in g.deck.size():
		var item: Dictionary=g.deck[i]
		var x:=46 if i<rows else 438
		var y:=86.+(i%rows+.5)*step
		var held: bool=item in g.hand
		var status: String=""
		if held: status="["+d.tr_text("手")+"]"
		elif g.has_piles(): status=d.tr_text("弃" if item in g.discard_pile else "抽")
		var ink: Color=crt.AMBER if held else crt.GREEN
		var detail: Color=crt.GREEN if held else Color("84b699")
		var rule: String=d.tr_text(d.Hand.description(item))
		var name: String=d.Hand.label(d,item)
		var row_y:=y if compact else y-13.
		crt._write(c,d.terminal,name,x,row_y,84 if compact else 254,ink,26 if compact else 32)
		crt._write(c,d.terminal,status,x+284,row_y,73,ink if held else crt.FAINT,22 if compact else 27,HORIZONTAL_ALIGNMENT_RIGHT)
		if compact:
			# The complete catalogue fits nine rows on each half of the glass.
			var lines:=rule.split("\n")
			for line in lines.size():
				crt._write(c,d.terminal,lines[line],x+92,y+(line-(lines.size()-1)*.5)*15.,186,detail,16 if lines.size()>1 else 22)
		else:
			crt._write(c,d.terminal,rule.replace("\n"," "),x,y+14.,357,detail,26)

static func _relics(d: Node2D, c: Node2D) -> void:
	var crt=d.Preferences
	var count: int=d.game.relics.size()
	crt._write(c,d.terminal,d.tr_text("藏品")+"  %d"%count,46,416,148,crt.AMBER,29)
	if count==0: return
	var step:=596./count
	for i in count:
		var name: String=d.tr_text(d.game.relics[i].name)
		crt._write(c,d.terminal,name,200+i*step,416,step-8,crt.GREEN,27,HORIZONTAL_ALIGNMENT_CENTER)

static func terminal(d: Node2D, c: Node2D) -> void:
	_header(d,c)
	_cards(d,c)
	_relics(d,c)
