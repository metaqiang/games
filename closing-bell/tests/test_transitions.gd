extends SceneTree
## Exercise the production window, its actual composited frame and the async
## search. Run in a window with a real renderer. No normal profile is touched.
const Desk := preload("res://desk.gd")
var d:Desk
var failures:=0
var checks:=0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok:bool, label:String) -> void:
	checks+=1
	if not ok:
		printerr("FAIL ",label)
		failures+=1

func _wait(seconds:float) -> void:
	var until:=d.clock+seconds
	while d.clock<until:
		await process_frame

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		print("Requires a rendered window")
		quit()
		return
	d=Desk.new()
	d.profile_path="/private/tmp/cb-fade-%d-%d.json"%[OS.get_process_id(),Time.get_ticks_usec()]
	d.score.playback_enabled=false
	root.add_child(d)
	d.foley.set_quiet(true)
	var fade:=d.office.transition
	await _wait(.45)
	d._action("deal")
	_check(d.preparing!=null and not FileAccess.file_exists(d.profile_path),"search starts without committing")
	await process_frame
	await process_frame
	_check(d.office.travel>0. and d.office.travel<1.,"live camera before deal settles")
	_check(fade.shielded() and fade.texture!=null,"window transition")
	if fade.texture:
		var image:=fade.texture.get_image()
		var hi:=0.
		var lo:=1.
		for x in range(0,image.get_width(),16):
			for y in range(0,image.get_height(),16):
				var light:=image.get_pixel(x,y).get_luminance()
				hi=maxf(hi,light)
				lo=minf(lo,light)
		_check(hi-lo>.35,"captured the previous frame with full contrast")
	await _wait(1.7)
	_check(d.screen=="trade" and d.office.travel==1. and not fade.visible and d.game.hand.size()==5,"seated")
	_check(FileAccess.file_exists(d.profile_path) and d.preparing==null,"commit after search")
	d._action("settle")
	await _wait(1.3)
	_check(fade.page=="fork" and d.zones.has("route2"),"receipt to map")
	d._action("route2")
	await _wait(.06)
	_check(fade.page=="upgrade" and fade.shielded(),"map to upgrade")
	await _wait(.25)
	d._action("pick0")
	await _wait(.08)
	_check(fade.page=="trade" and fade.shielded(),"return with stamped card")
	await _wait(.6)
	var snapshot:=d.game.serialize()
	d._action("menu")
	await _wait(.42)
	_check(d.office.push==1. and fade.page=="menu","approach glass")
	d._action("close")
	await _wait(.42)
	_check(d.office.push==0. and d.game.serialize()==snapshot,"return to hand")
	d.calm=true
	d._action("deck")
	await _wait(.035)
	_check(fade.visible and fade.span<=.13,"reduced motion dissolves briefly")
	await _wait(.15)
	_check(not fade.visible,"reduced motion completes")
	d._action("close")
	d._action("title")
	d.calm=false
	d._action("new")
	await _wait(.45)
	_check(d.office.push==1. and d.zones.has("seed_field"),"setup is inside CRT")
	d.seed_text="2026"
	d._action("begin_run")
	await _wait(.32)
	_check(d.overlay=="confirm" and d.game.serialize()==snapshot,"replacement requires confirmation")
	d._action("confirm")
	for i in 300:
		await process_frame
		if not d.preparing: break
	_check(d.screen=="trade" and d.office.travel==1.,"setup pulls back directly to desk")
	await _wait(.6)
	_check(d.zones.has("settle") and d.game.run_seed==2026,"seeded deal ready")
	var path:=d.profile_path
	d.free()
	for suffix in ["",".bak",".new"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(path+suffix)
	print("Live transition checks: ",checks,", failures: ",failures)
	quit(int(failures>0))
