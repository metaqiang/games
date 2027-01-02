extends RefCounted
## Printed ivory cards and claret backs. All stock is drawn in local space.
const Pix = preload("res://pixel_ui.gd")
const CARD := Rect2(-93, -120, 186, 240)
const INK := Color("0c1831")
const RUBY := Color("ae273d")
const FOIL := Color("edc581")
const BRASS := Color("a0753a")
const NIGHT := Color("0f271f")
const RADIUS := 13.0
static var _paper: ImageTexture
const RULES := {
	"flip": "涨跌反转",
	"double": "幅度翻倍，最多 9",
	"echo": "复制到右边一根",
	"follow": "左右两根跟随\n这根的涨跌方向",
	"pivot": "从这根起\n涨跌全部反转",
	"mirror": "幅度比这根小的\n涨跌都反转",
	"limit": "这根幅度变 9\n右边一根翻面",
	"rally": "同方向的每根\n幅度都加 2",
	"absorb": "加上右边的幅度\n右边幅度降至 1",
	"invert": "翻面后\n复制到右边一根",
	"front": "移到最前，幅度 +4",
	"spread": "复制到左右两根",
	"pair": "这根和右边一根\n幅度都翻倍",
	"damp": "反方向的每根\n幅度都变 1",
	"ends": "复制到开头和末尾",
	"twins": "和左边一起翻面\n幅度各加 3",
	"fix": "右边跟这根涨跌\n两根幅度都变 6",
}

# A single piece of cotton stock under both the 3D and draft printing plates.
# Local randomness makes the grain stationary and independent of the run seed.
static func _grain() -> ImageTexture:
	if _paper != null: return _paper
	const W := 288
	const H := 396
	const LIGHT := Color("fff9da")
	const SHADE := Color("81441c")
	var img := Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	var noise := RandomNumberGenerator.new()
	noise.seed = 431
	# Use a coarse density field, then scatter short, irregular cotton fibres
	# through it. A straight cut darkens gradually as the pulp meets the edge.
	var pulp := Image.create_empty(24,33,false,Image.FORMAT_L8)
	for y in 33:
		for x in 24:
			pulp.set_pixel(x,y,Color.from_hsv(0,0,noise.randf()))
	pulp.resize(W,H,Image.INTERPOLATE_CUBIC)
	for y in H:
		var edge_y := mini(y, H - 1 - y)
		var fibre := 0.0
		for x in W:
			var edge_x := mini(x, W - 1 - x)
			var distance := mini(edge_x,edge_y)
			if distance < 8 and maxi(0,8-edge_x)**2 + maxi(0,8-edge_y)**2 > 64: continue
			var speck := noise.randf() - 0.5
			fibre = 0.58 * fibre + 0.42 * speck
			var density := pulp.get_pixel(x,y).r - .5
			var age := 1.0 - smoothstep(0., 34. + density * 24., distance)
			var light := speck * .115 + fibre * .086 + density * .062 - age * (.10 + speck * .08)
			if distance < 4: light -= .15 * (1. - distance * .25)
			img.set_pixel(x, y, Color(LIGHT if light > 0 else SHADE, absf(light)))
	for strand in 1060:
		var point := Vector2(noise.randf_range(10,W-10),noise.randf_range(10,H-10))
		var angle := noise.randf_range(-PI,PI)
		var tint := LIGHT if strand % 3 == 0 else SHADE
		for i in noise.randi_range(2,7):
			point += Vector2.from_angle(angle)
			angle += noise.randf_range(-.26,.26)
			img.set_pixelv(Vector2i(point),Color(tint,noise.randf_range(.03,.095)))
	img.generate_mipmaps()
	_paper = ImageTexture.create_from_image(img)
	return _paper


static func _shadow(d: Node2D, lift: float, rect: Rect2 = CARD, radius: float = RADIUS) -> void:
	# Broad penumbra, narrow contact and a dark, layered deckle on the cut.
	var edge := Rect2(rect.position + Vector2(-1, 3), rect.size)
	var spread := 10. + roundf(lift * .48)
	Pix.rounded(d, Rect2(edge.position + Vector2(-2, 2),edge.size),Color("2517048a"),radius,Color.TRANSPARENT,1,spread)
	Pix.rounded(d, edge, Color("805324"), radius, Color("60391d"), 1, 4.)
	Pix.rounded(d, Rect2(rect.position + Vector2(-.5,1.8),rect.size), Color("c59b68"),radius)


static func stock(d: Node2D, rect: Rect2, radius: float, fill: Color, edge: Color, dark := false) -> void:
	Pix.rounded(d, rect, fill, radius, edge, 1.2)
	d.draw_texture_rect(_grain(), rect.grow(-1.3), false, Color(1.0, 1.0, 1.0, 0.55 if dark else 1.0))


# Gilt sunburst and the three price bars from the exchange sign.
static func _back(d: Node2D, lit: bool) -> void:
	var foil := Color("ffe8ae") if lit else FOIL
	stock(d, CARD, RADIUS, Color("275341") if lit else NIGHT, Color("d0a45e"), true)
	Pix.rounded(d, CARD.grow(-8), Color.TRANSPARENT, 6, Color(foil,.75), 1.3)
	Pix.rounded(d, CARD.grow(-13), Color.TRANSPARENT, 4, Color(foil,.42), 1.0)
	for i in 19:
		var dir := Vector2.from_angle(PI + PI*i/18.)
		var ray := Vector2(dir.x*66,dir.y*(89 if i % 2 == 0 else 76))
		d.draw_line(Vector2(0,16)+dir*45,Vector2(0,16)+ray,Color(foil,.78),1.6,true)
	d.draw_arc(Vector2(0,16),39,PI,TAU,40,foil,2.6,true)
	for i in 3:
		var x := (i-1)*15.0
		var y := (1-i)*6.0
		d.draw_rect(Rect2(x-1,y-16,2,32),foil)
		d.draw_rect(Rect2(x-4,y-9,8,18),foil)
	for i in 3:
		var w := 61.-i*10.
		d.draw_line(Vector2(-w,23+i*7),Vector2(w,23+i*7),foil,3. if i==0 else 1.5,true)
	for i in range(-3,4):
		var x := i * 9.
		d.draw_line(Vector2(x,50),Vector2(x,83-absf(x)),foil,2.,true)


# The tear-off stub identifies the effect even when it moves in the hand.
static func serial(d: Node2D, code: String, x: float, y: float, w: float, pigment: Color) -> void:
	var scale := w / 24.
	var bits := code.hash()
	for row in 24:
		var wide := (bits >> row) & 1
		d.draw_rect(Rect2(x+3*scale, y+(7+row*2.6)*scale, (18 if row%4 else 14)*scale,(1.+wide)*scale),Color(pigment,.62))


static func suit(d: Node2D, x: float, y: float, size: float, ink: Color) -> void:
	d.draw_colored_polygon(PackedVector2Array([
		Vector2(x, y - size), Vector2(x + size * 0.76, y),
		Vector2(x, y + size), Vector2(x - size * 0.76, y)
	]), ink)


# The same card reads identically in the hand, reward, book and exercises.
static func description(item: Dictionary) -> String:
	if item.has("rule_text"): return item.rule_text
	return RULES.get(item.id, item.desc)

static func label(d: Node2D, item: Dictionary) -> String:
	return d.tr_text(item.name) + (" +" if item.get("upgraded",false) else "")

static func _front(d: Node2D, _idx: int, lit: bool, locked: bool, muted: bool, card: Dictionary) -> void:
	var sheet := Color("fff4dc") if lit else Color("f9efda")
	if muted: sheet = Color("dfcfb6")
	if locked: sheet = Color("b4b0a5")
	stock(d, CARD, RADIUS, sheet, Color("fff9ed") if lit else Color("e3cdab"))
	Pix.rounded(d, Rect2(-66, -107, 132, 132), BRASS, 5.0)
	d._item_tile(card, -64, -105, 128, Color("9c9794") if locked else Color.WHITE)
	serial(d,card.id,-90,-92,23,INK)
	Pix.hdash(d,-80,80,64,Color(BRASS,.41),5,4,1.2)
	d._mid(label(d,card), -77, 58, 154, 28, INK, d.face)
	var lines: PackedStringArray = d.tr_text(description(card)).split("\n")
	for i in lines.size():
		d._mid(lines[i], -81, (94 if lines.size() == 1 else 85) + i * 20, 162, 17, INK, d.ui)


static func _card(d: Node2D, idx: int, baseline: float) -> void:
	var id := "card%d" % idx
	var used: bool = idx in d.game.used
	var locked: bool = used or d.game.plays() >= d.game.play_limit() or d.reel >= 0
	var focus: bool = not locked and (d.selected == idx or d.cue_target == id)
	var hover: bool = d.hover == id and not locked and d.selected < 0
	var reach := smoothstep(0, 0.13, d.clock - d.hover_at) if hover else 0.0
	var lift := 0.0 if d.calm else (18.0 if focus else reach * 12.0)
	var deal: float = 1.0 - d._step(idx * 0.045, 0.36)
	var p := Vector2(244 + 210 * idx if d.game.hand.size() > 3 else 318 + 210 * idx, baseline + 6 * abs(idx - 1) + deal * 18 - lift)
	if not locked:
		d.zones[id] = Rect2(p + CARD.position, CARD.size + Vector2(0, lift))
	var angle := (idx - 1) * (0.036 + 0.065 * deal)
	if not d.calm:
		angle += clampf((d.pointer.x - p.x) / 92.0, -1, 1) * reach * 0.035
	var flip: bool = used and idx == d.turned_card and not d.calm
	var turn := clampf((d.clock - d.turning_at) / 0.30, 0, 1) if flip else 1.0
	p.y -= sin(PI * turn) * 12.0
	d.draw_set_transform(p, angle, Vector2(maxf(0.018, absf(cos(PI * turn))), 1.0 + sin(PI * turn) * 0.04))
	_shadow(d, lift)
	if focus:
		Pix.rounded(d, CARD.grow(4.0), d.GOLD, RADIUS + 4.0)
	if used and turn >= 0.5:
		_back(d, false)
	else:
		var muted: bool = d.selected >= 0 and not focus
		_front(d, idx, focus or hover, locked, muted, d.game.hand[idx])
	d.draw_set_transform_matrix(Transform2D.IDENTITY)

static func _pile(d: Node2D, baseline: float) -> void:
	var lit: bool = d.hover == "pile"
	var at := Vector2(132, baseline - 12)
	if d.reel < 0:
		d.zones["pile"] = Rect2(at - Vector2(62, 82), Vector2(124, 193))
	d.draw_set_transform(at, -0.09, Vector2(0.60, 0.60))
	_shadow(d, 4, Rect2(CARD.position + Vector2(9, 16), CARD.size))
	for i in range(4, 0, -1):
		var edge := Rect2(CARD.position + Vector2(i * 2.4, i * 4), CARD.size)
		Pix.rounded(d, edge, Color("e1cbac"), RADIUS, Color("91775b"), 1.7)
	if lit and not d.calm:
		d.draw_set_transform(at - Vector2(0, 6), -0.05, Vector2(0.60, 0.60))
	_back(d, lit)
	d.draw_set_transform_matrix(Transform2D.IDENTITY)
	var stock := "牌库  %d" % d.game.deck.size()
	if d.game.has_piles():
		stock = d.tr_text("抽牌堆")+"  %d"%d.game.draw_pile.size()
		d._mid(d.tr_text("弃牌堆")+"  %d"%d.game.discard_pile.size(),67,at.y+128,128,16,d.DIM,d.bold)
	d._mid(stock,67,at.y+108,128,16,d.GOLD if lit else d.PAPER,d.bold)

static func _plays(d: Node2D, baseline: float) -> void:
	var count: int = d.game.play_limit()
	var left: int = count - d.game.plays()
	var y := baseline - 27.0
	var x := 1250.0 if d.game.hand.size() > 3 else 918.0
	for i in count:
		var cx := x + (i - (count - 1) * 0.5) * 33.0
		d.draw_circle(Vector2(cx, y), 11.0, Color("0d1c34"), true, -1, true)
		d.draw_circle(Vector2(cx, y), 10.0, FOIL, false, 1.6, true)
		if i < left:
			d.draw_circle(Vector2(cx, y), 6.5, d.GOLD, true, -1, true)
	d._mid("可出 %d 张" % left if left else "已出完", x - 60, y + 44, 120, 17, d.PAPER, d.bold)
	if d.reel >= 0 or not d.game.has_played() or not d.game.allows_undo():
		return
	var spot := Rect2(x - 57, y + 66, 114, 48)
	d.zones["undo"] = spot
	var lit: bool = d.hover == "undo" or d.cue_target == "undo"
	var ink: Color = INK if lit else d.PAPER
	var fill: Color = FOIL if lit else Color("183453")
	var dy := Pix.key(d, "undo", spot, fill, 11)
	d._mid("取消" if d.selected >= 0 else "撤回", x - 52, y + 97 + dy, 68, 18, ink, d.bold)
	Pix.rounded(d, Rect2(x + 20, y + 78 + dy, 26, 24), Color(ink, 0.11), 5.0, Color(ink, 0.48))
	d._mid("Z", x + 20, y + 96 + dy, 26, 15, ink, d.mono)


static func paint(d: Node2D) -> void:
	var baseline: float = 651.0 + d._offset * 0.8
	_pile(d, baseline)
	_plays(d, baseline)
	for idx in d.game.hand.size():
		_card(d, idx, baseline)
