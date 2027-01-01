extends SceneTree
## Verify the renderer's actual cumulative coordinates rather than only the
## final rules result. Every target of each card, in every legal width.
const Market=preload("res://market.gd")
const Motion=preload("res://tape_motion.gd")
var checks:=0
var failures:=0

func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<8: printerr("FAIL ",why)

func close_path(values:Array[int])->PackedFloat32Array:
	var a:=PackedFloat32Array([0.])
	for v in values: a.append(a[-1]+v)
	return a

func _initialize()->void:
	var g:=Market.new()
	var chart:=Motion.new()
	for width in range(3,9):
		g.start_classic(1)
		g.candles=width
		g.deltas.assign([-2,3,5,-1,7,-8,6,-4].slice(0,width))
		g.original=g.deltas.duplicate()
		for card in g.CARDS:
			g.hand[0]=g._item(card,"card")
			chart.sync(g,0.,true)
			var start:=chart.prices.duplicate()
			var scale:=Vector2i(chart.low,chart.high)
			for slot in width:
				var before:=g.serialize()
				var values:=g.inspect_card(0,slot)
				chart.sync(g,1.,false)
				check(g.serialize()==before and chart.prices==start, "preview is inert")
				check(g.play(0,slot) and g.deltas==values,"live move")
				var finish:=close_path(values)
				chart.sync(g,2.,false)
				check(chart.prices==start,"no first-frame jump")
				for tick in range(1,10):
					var t:=tick/10.
					chart.sync(g,2.+Motion.DURATION*t,false)
					for k in width:
						var a:=chart.prices[k]
						var b:=chart.prices[k+1]
						check(minf(a,b)>=chart.low-.001 and maxf(a,b)<=chart.high+.001,"within printed scale")
						if values[k]==g.original[k]:
							check(absf((b-a)-values[k])<.0001,"unchanged height and direction")
						check(absf(b-lerpf(start[k+1],finish[k+1],smoothstep(0.,1.,t)))<.0001,"continuous cumulative path")
				chart.sync(g,3.,false)
				check(chart.prices==finish and not chart.moving and Vector2i(chart.low,chart.high)==scale,"exact close without zoom")
				for other in range(1,g.hand.size()):
					for at in width:
						var path:=Array(close_path(g.inspect_card(other,at)))
						check(path.min()>=chart.low and path.max()<=chart.high,"second play fits")
				check(g.undo(),"undo")
				chart.sync(g,4.,true)
				check(chart.prices==start and not chart.moving,"reduce motion instantly restores")
	print("Candle motion: %d checks, %d failures"%[checks,failures])
	quit(int(failures>0))
