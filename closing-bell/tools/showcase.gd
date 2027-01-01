extends SceneTree
## Capture with --fixed-fps 30 --disable-render-loop --script ... -- OUTPUT_DIR.
## Only the shuffle seed is fixed. Every move is a pointer gesture on the desk.
const Desk = preload("res://desk.gd")
var d: Desk
var hand: Pointer
var stage: SubViewport
var out_dir := ""
var index := 0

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
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		out_dir = args[0]
		if DirAccess.make_dir_recursive_absolute(out_dir) != OK:
			quit(1)
			return
		root.mode = Window.MODE_MINIMIZED
	_play.call_deferred()

# Capture an independent viewport even when the OS occludes the window.
func _snap() -> void:
	RenderingServer.force_draw(false)
	var frame := stage.get_texture().get_image()
	if not frame or frame.save_jpg(out_dir.path_join("%05d.jpg" % index),0.96) != OK:
		quit(1)
	index += 1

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
	var held_cap := d.holding_key
	await _frames(3)
	# The desktop may withdraw focus while the movie is being recorded.
	# Retry only an interrupted press on the same, still visible control.
	if held_cap and not d.holding_key and d._zone_at(hand.position) == id:
		_button(true)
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
	# Record in the project's 16:9 frame even on a taller Retina display.
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	d=Desk.new()
	d.profile_path="user://showcase-%d-%d.json"%[OS.get_process_id(),Time.get_ticks_usec()]
	if out_dir != "":
		stage=SubViewport.new()
		stage.size=Vector2i(Desk.ALL.size)
		stage.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		root.add_child(stage)
		stage.add_child(d)
		process_frame.connect(_snap)
	else:
		root.add_child(d)
	d.set_process_input(false)
	d.locale="zh_CN"
	hand=Pointer.new()
	d.add_child(hand)
	hand.position=Vector2(924,620)
	d.green_up=true
	d.palette_chosen=true
	await _frames(46)
	# Use a repeatable random stream for the quick-start button itself.
	seed(19890512)
	await _click("deal",20,10)
	await _frames(71)
	var opening:=d.game.opening_hint
	await _drag(opening.x,opening.y)
	var next:=d.game.bell_follow_up(d.side,d.stake)
	await _drag(next.x,next.y)
	await _click("two",18,9)
	await _frames(22)
	await _click("settle",22,10)
	await _frames(66)
	await _click("pick0",21,19)
	await _frames(65)
	await _click("menu",23,9)
	await _click("archive",18,13)
	await _frames(37)
	await _click("arc_tab_1",18,10)
	await _frames(28)
	await _click("arc_tab_2",15,8)
	await _frames(32)
	await _click("arc_close",17,8)
	await _click("title",14,8)
	await _frames(55)
	await _click("new",19,8)
	await _click("seed_field",18,10)
	for ch in "CB5-1-5-7":
		var key:=InputEventKey.new()
		key.pressed=true
		key.unicode=ch.unicode_at(0)
		d._input(key)
		await _frames(4)
	await _frames(26)
	var completed:bool=d.game.day==2 and d.archive_ids.size()==4 and d.game.last.bell_bonus>0
	await _click("begin_run",15,8)
	await _click("confirm",18,10)
	await _frames(73)
	print("SHOWCASE ",d.game.serialize()," balance ",d.game.capital)
	d.set_process(false)
	d.foley.set_quiet(true)
	d.score.silence()
	await _frames(12)
	var passed:bool=completed and d.screen=="trade" and d.game.run_seed==7 and d.archive_ids.size()>=4
	DirAccess.remove_absolute(d.profile_path)
	if FileAccess.file_exists(d.profile_path + ".bak"): DirAccess.remove_absolute(d.profile_path + ".bak")
	if stage: process_frame.disconnect(_snap)
	d.free()
	if stage: stage.free()
	await process_frame
	quit(0 if passed else 1)
