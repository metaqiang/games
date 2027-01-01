extends SceneTree
## Exercise every practice state without opening a real player's profile.
const Book = preload("res://fieldguide.gd")

class PracticeDesk extends "res://desk.gd":
	var exercise := Book.new()
	func _draw() -> void:
		zones.clear()
		exercise.paint(self)

var desk: PracticeDesk
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, note: String) -> void:
	if not value:
		printerr("FAIL ",note)
		failures+=1

func _display() -> void:
	desk.queue_redraw()
	await process_frame
	await process_frame
	for id: String in desk.zones:
		var area: Rect2 = desk.zones[id]
		_check(Rect2(0,0,1440,810).encloses(area),id+" outside")
		_check(desk._zone_at(area.get_center())==id,id+" covered")
	_check(desk.zones.has("guide_try")!=desk.exercise.keys,"example on practice pages")
	_check(desk.zones.has("close"),"can return")

func _run() -> void:
	desk=PracticeDesk.new()
	desk.profile_path="user://guide-%s-%s.json"%[OS.get_process_id(),Time.get_ticks_usec()]
	root.add_child(desk)
	desk.set_process(false)
	var book := desk.exercise
	desk.game.start(77)
	desk.game.play(1,4)
	desk.side=-1
	desk.stake=2
	var before := desk.game.serialize()
	book.open(desk)
	_check(book.page==0 and book.sample!=desk.game,"independent practice")
	for page in 6:
		_check(book.page==page,"page %d"%page)
		await _display()
		book.act("guide_try",desk)
		await _display()
		match page:
			0: _check(book.sample.preview(1,1).pnl==11,"flip earns $8 extra")
			1: _check(book.sample.preview(-1,1).pnl==-3,"opposite bet")
			2:
				var stop := book.sample.preview(1,2)
				_check(stop.exit==0 and stop.liquidated and stop.pnl==-16,"first candle fails")
				book.act("guide_try",desk)
				await _display()
				var high := book.sample.preview(1,4)
				_check(book.stage==2 and high.liquidated and high.stop==2 and high.pnl==-16-high.fee,"4× stop and fee")
				_check(book._lesson()[1].contains("$%d"%high.fee),"4× fee read from current terms")
			3:
				_check(book.sample.signed_contract and book.sample.play_limit()==1,"costs one play")
				book.act("guide_try",desk)
				await _display()
				var deal := book.sample.preview(-1,1)
				_check(deal.contract_bonus==10 and deal.pnl==39,"contract and relic stack")
			4:
				_check(book.sample.rewards[2].kind=="relic","prize")
				book.act("guide_try",desk)
				await _display()
				_check(book._lesson()[1].contains("$%d"%desk.game.UPGRADE_BONUS),"permanent upgrade")
				book.act("guide_try",desk)
				await _display()
				_check(book._lesson()[1].contains("弃牌堆"),"reshuffling")
			5:
				book.act("guide_try",desk)
				await _display()
		book.act("guide_try",desk)
		_check(book.stage==0,"reversible exercise")
		book.act("guide_next",desk)
	_check(book.page==0,"wrap")
	book.act("guide_keys",desk)
	await _display()
	book.act("guide_page3",desk)
	_check(book.page==3 and not book.keys,"topic navigation")
	_check(desk.game.serialize()==before and desk.side==-1 and desk.stake==2,"saved run untouched")
	_check(not FileAccess.file_exists(desk.profile_path),"no disk writes")
	desk.game.start_classic(77,true)
	desk.calm=true
	book.open(desk)
	book.act("guide_page2",desk)
	book.act("guide_try",desk)
	book.act("guide_try",desk)
	_check(book.stage==0 and book.sample.stakes()==[1,2],"legacy leverage skips 4×")
	for p in [3,5]:
		book.act("guide_page%d"%p,desk)
		await _display()
	desk.free()
	print("PRACTICE 6 pages, keyboard and legacy, ",failures," failures")
	quit(int(failures>0))
