extends SceneTree
## godot --headless --path closing-bell/game --script "$PWD/closing-bell/tests/test_chart.gd"
const Chart = preload("res://exchange.gd")
const Market = preload("res://market.gd")
var game := Market.new()
var failures := 0
var checks := 0

# Record the real chart's rulings, wick and hatch geometry, colours, stop
# position and bell total. Column annotations are the only text allowed to vary.
class RecordingStage extends "res://exchange.gd":
	func present(d: Node2D,projected: Array[int],q: Dictionary,ghost: bool) -> void:
		d.recording=true
		d.marks=[q.exit,q.liquidated]
		d.labels.clear()
		super(d,projected,q,ghost)
		d.marks.append(smooth_y.duplicate())
		d.recording=false

class PreviewDesk extends "res://desk.gd":
	var recording := false
	var marks: Array = []
	var labels: Array[String] = []

	func _line(x: float,y: float,u: float,v: float,c: Color=FRAME,w: float=1) -> void:
		if recording: marks.append([x,y,u,v,c,w])

	func _text(s: String,x: float,y: float,sz: int,color: Color=PAPER,font: Font=null,width: float=0,align: int=0) -> void:
		if not recording: return
		if y==383: labels.append(s)
		else: marks.append([s,x,y,sz,color])

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL chart ", label)
		failures += 1

func _tape(values: Array[int]) -> void:
	var count := values.size()
	for side: int in [1,-1]:
		for stake: int in [1,2]:
			var q := game.preview_deltas(values,side,stake)
			if q.is_empty():
				_check(false,"no quote for %d candles"%count)
				return
			var stop: int = -side*q.stop
			var chart := Chart._scale(values,stop,true)
			var ys: PackedFloat32Array = chart.ys
			var risk: float = chart.zero-stop*chart.step
			_check(risk>=Chart.TOP and risk<=Chart.BOTTOM,"stop visible")
			_check(ys.size()==count+1 and is_equal_approx(ys[0],chart.zero),"open at zero")
			# The wager path changes sign on a short. The candles never do.
			var first_hit := -1
			for i in count:
				var price: float = (chart.zero-ys[i+1])/chart.step
				_check(absf(price-q.path[i]*side)<0.0001,"market close %d"%i)
				_check(absf((ys[i]-ys[i+1])/chart.step-values[i])<0.0001,"body %d"%i)
				var lane := Chart.lane(i,count)
				for y in [ys[i],ys[i+1]]:
					_check(lane.has_point(Vector2(lane.get_center().x,y)),"clickable endpoint %d"%i)
				if first_hit<0 and (ys[i+1]-risk)*side>=-0.0001: first_hit=i
			_check(q.liquidated==(first_hit>=0) and q.exit==(first_hit if first_hit>=0 else count-1),"stop crossing")
			_check(chart.last==q.path[-1]*side,"show all closes even after a stop")

func _layout(count: int) -> void:
	var edge := 116.5
	var values: Array[int] = []
	for i in count:
		var lane := Chart.lane(i,count)
		_check(Rect2(0,0,1440,810).encloses(lane),"onscreen lane")
		_check(lane.position.x==edge,"adjacent lanes without overlap or gap")
		_check(lane.size.x>=100,"room for a preview label")
		if count==5: _check(lane.get_center().x==198+163*i,"classic lane center")
		edge = lane.end.x
		values.append(9)
	_check(edge==931.5,"all widths fill the same chart")
	var chart := Chart._scale(values,-8,true,true)
	_check(chart.last==count*9 and chart.ys.size()==count+1,"full price path at maximum rise")
	for y: float in chart.ys:
		_check(y>=chart.top and y<=Chart.BOTTOM,"price path clear of lesson and labels")

func _initialize() -> void:
	_run.call_deferred()

func _frame(d: PreviewDesk, dt:=0.016) -> void:
	d.clock+=dt
	d.elapsed+=dt
	d.queue_redraw()
	await process_frame
	await process_frame

func _aiming(d: PreviewDesk,count: int) -> bool:
	var g := d.game
	if not g.start(2026,Market.STANDARD,count): return false
	# The v5 deck is the random opening hand. This fixture needs flip,
	# double and echo in that order to exercise the stop and wraparound.
	g.opening_hint=Vector2i(0,0)
	g.hand.clear()
	for row: Array in Market.CARDS.slice(0,3):
		g.hand.append(g._item(row,"card"))
	_check(g.hand[0].id=="flip" and g.hand[1].id=="double" and g.hand[2].id=="echo", "preview fixture")
	g.deltas.fill(4)
	g.deltas[0]=-6
	d._go_trade()
	d.elapsed=1
	d.calm=false
	d.expanded=true
	await _frame(d)
	var baseline := d.marks
	var prices := d.apparatus.smooth_y.duplicate()
	_check(prices==Chart._scale(g.deltas,-8,true,true).ys,"cue space before selection")
	_check(g.preview_deltas(g.inspect_card(1,0),1,1).liquidated,"preview would cross stop")
	# Select without a target, hover, drag across the board and aim by keyboard.
	# Echo on the final lane changes the first candle rather than the source.
	for move: Vector2i in [Vector2i(1,-1),Vector2i(1,0),Vector2i(1,1),Vector2i(2,count-1),Vector2i(0,0),Vector2i(1,0)]:
		d.selected=move.x
		d.aim=move.y
		d.key_aim=move.x==0
		d.dragging=move.y==1
		d.hover="bar%d"%d.aim if not d.key_aim and d.aim>=0 else ""
		await _frame(d)
		_check(d.marks==baseline,"stable chart while aiming %s / %d"%[move,count])
		var tape := g.inspect_card(d.selected,d.aim)
		var expected: Array[String] = []
		for i in count:
			var label := d._pm(g.deltas[i])
			if not tape.is_empty() and g.deltas[i]!=tape[i]: label+=" → "+d._pm(tape[i])
			expected.append(label)
		_check(d.labels==expected,"only edited amounts annotated")
	d.previous=g.deltas.duplicate()
	d.played_at=d.clock
	if not g.play(d.selected,d.aim): return false
	d.selected=-1
	d.aim=-1
	await _frame(d)
	var target: PackedFloat32Array = Chart._scale(g.deltas,-8,true,true).ys
	_check(d.apparatus.smooth_y!=prices and d.apparatus.smooth_y!=target,"animate only after play")
	d.calm=true
	await _frame(d)
	_check(d.apparatus.smooth_y==target,"reduced motion snaps to committed values")
	var stopped := d.marks
	d.selected=0
	d.aim=0
	await _frame(d)
	_check(d.marks==stopped,"preview cannot un-fade stopped candles")
	return true

func _run() -> void:
	_check(game.restore({"version":3,"seed":"1","moves":[]}),"classic opening")
	var before := game.serialize()
	var opening := Chart._scale(game.deltas,-8,false)
	_check(opening.low==-4 and opening.high==3 and opening.last==3,"hidden stop leaves opening scale intact")
	_tape(game.deltas)
	_tape(game.inspect_card(0,0))
	_tape([5,-1,2,-2,6])
	_tape([9,9,9,9,9])
	_tape([-9,-9,-9,-9,-9])
	_tape([1,-1,1,-1,1])
	_check(before==game.serialize(),"read-only preview")
	for count in range(Market.MIN_CANDLES,Market.MAX_CANDLES+1):
		_layout(count)
		if not game.start(2026,Market.STANDARD,count):
			_check(false,"generate %d-candle market"%count)
			continue
		_check(game.deltas.size()==count,"chosen candle count")
		_tape(game.deltas)
		_tape(game.inspect_card(0,count-1))
	var d := PreviewDesk.new()
	d.apparatus=RecordingStage.new()
	d.profile_path="user://chart-%d-%d.json"%[OS.get_process_id(),Time.get_ticks_usec()]
	d.score.playback_enabled=false
	root.add_child(d)
	d.set_process(false)
	for count: int in [3,5,8]:
		_check(await _aiming(d,count),"completed aiming test for %d candles"%count)
	for suffix: String in ["", ".bak"]:
		if FileAccess.file_exists(d.profile_path+suffix): DirAccess.remove_absolute(d.profile_path+suffix)
	d.free()
	print("CHART ",checks," checks, ",failures," failures")
	quit(int(failures>0))
