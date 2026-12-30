extends SceneTree
## Capture a repeatable playthrough via Godot --write-movie at 30 fps.
## Only the shuffle seed is fixed. Every move is a pointer gesture on the desk.
const Desk = preload("res://desk.gd")
var d: Desk
var hand: Pointer

class Pointer extends Node2D:
	var held := false
	var age := 30
	func _process(_dt: float) -> void:
		age+=1
		queue_redraw()
	func _draw() -> void:
		if age<10:
			draw_circle(Vector2.ZERO,6+age*2,Color(1,0.88,0.53,(10-age)*0.095),false,2,true)
		var shape := PackedVector2Array([Vector2.ZERO,Vector2(3,24),Vector2(8,18),
				Vector2(13,27),Vector2(17,25),Vector2(12,16),Vector2(21,15),Vector2.ZERO])
		draw_polyline(shape,Color("051011"),3.5,true)
		draw_colored_polygon(shape,Color("ffb034" if held else "ffeed0"))

func _initialize() -> void:
	_play.call_deferred()

func _frames(count: int) -> void:
	for i in count: await process_frame

func _move(id: String, frames: int, offset := Vector2.ZERO) -> void:
	if not d.zones.has(id):
		printerr("Missing target ",id," at ",d.screen)
		quit(1)
		await process_frame
		return
	var start := hand.position
	var end: Vector2 = d.zones[id].get_center()+offset
	for i in frames:
		var t := smoothstep(0,1,(i+1.0)/frames)
		hand.position=start.lerp(end,t)+Vector2(22,-24)*sin(PI*t)
		var event := InputEventMouseMotion.new()
		event.position=hand.position+d.position
		d._input(event)
		await process_frame

func _button(pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position=d.position+hand.position
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=pressed
	d._input(e)
	hand.held=pressed
	if pressed: hand.age=0

func _click(id: String, frames := 15, rest := 8, offset := Vector2.ZERO) -> void:
	await _move(id,frames,offset)
	await _frames(rest)
	_button(true)
	await _frames(3)
	_button(false)
	await _frames(2)

func _drag(card: int, bar: int) -> void:
	await _move("card%d"%card,14,Vector2(31,-24))
	await _frames(6)
	_button(true)
	await _frames(3)
	await _move("bar%d"%bar,16,Vector2(18,-13))
	await _frames(20)
	# Losing OS window focus cancels a drag. The slot remains selected, so
	# finish with the normal two-click control if the capture is in the background.
	if d.press_index<0 and d.selected==card: _button(true)
	_button(false)
	await _frames(23)

func _play() -> void:
	d=Desk.new()
	d.profile_path="user://showcase-%d-%d.json"%[OS.get_process_id(),Time.get_ticks_usec()]
	root.add_child(d)
	d.set_process_input(false)
	hand=Pointer.new()
	hand.position=Vector2(543,574)
	d.add_child(hand)
	await _frames(42)
	await _click("new",14,8,Vector2(77,0))
	await _click("red_up",17,12,Vector2(32,0))
	await _click("begin_run",15,9,Vector2(20,0))
	d.game.start_classic(1)
	await _frames(22)
	await _drag(0,0)
	await _drag(1,4)
	await _click("two",18,9,Vector2(2,9))
	await _click("gong",16,8,Vector2(-2,-67))
	await _frames(60)
	await _click("pick2",15,10,Vector2(92,21))
	await _frames(21)
	await _click("contract",16,9,Vector2(37,1))
	await _frames(11)
	await _drag(0,2)
	await _click("short",17,8,Vector2(-2,8))
	await _click("settle",14,9,Vector2(86,3))
	await _frames(62)
	if d.game.capital!=167 or not d.game.can_reroll():
		printerr("Unexpected trade result ",d.game.serialize())
		quit(1)
		return
	await _click("reroll",16,12,Vector2(-45,4))
	await _frames(40)
	print("SHOWCASE ",d.game.serialize()," balance ",d.game.capital)
	d.set_process(false)
	d.foley.set_quiet(true)
	d.score.silence()
	await _frames(12)
	var passed:=d.game.rerolled
	DirAccess.remove_absolute(d.profile_path)
	d.free()
	await process_frame
	quit(0 if passed else 1)
