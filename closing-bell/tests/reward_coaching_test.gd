extends SceneTree
## A saved second close where the player can take either action or keep both points.
class Reader:
	extends "res://desk.gd"
	var lines: Array[String] = []
	func _text(s: String, x: float, y: float, sz: int, color: Color=PAPER, font: Font=null, width: float=0, align: int=0) -> void:
		lines.append(tr_text(s))
		super._text(s, x, y, sz, color, font, width, align)

const OFFER := {"version":4, "seed":"0", "difficulty":1, "candles":5, "moves":[52,41,21,32,15,52,22]}
var d: Reader
var failures := 0
var checks := 0

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", message)

func _initialize() -> void:
	_run.call_deferred()

func _frame() -> String:
	d.lines.clear()
	d.queue_redraw()
	await process_frame
	await process_frame
	return " ".join(d.lines)

func _run() -> void:
	d = Reader.new()
	d.profile_path = "user://prize-%d-%d.json" % [OS.get_process_id(),Time.get_ticks_usec()]
	d.score.playback_enabled = false
	root.add_child(d)
	d.set_process(false)
	d.palette_chosen = true
	d.locale = "zh_CN"
	for action: String in ["pick0","bounty","reroll"]:
		_check(d.game.restore(OFFER), "saved offer")
		d._action("resume")
		d.teaching = true
		d._process(1.0)
		var text := await _frame()
		_check(text.contains("花 2 点重抽") and text.contains("花 2 点追赏"), "both actions have a price and unit")
		_check(text.contains("换一组奖励") and text.contains("下夜完成密约，多赚 $12"), "both outcomes are visible without hovering")
		_check(text.contains("也可以留点"), "path without spending")
		var before := d.game.serialize()
		for id: String in ["reroll", "bounty"]:
			var mouse := InputEventMouseButton.new()
			mouse.button_index = MOUSE_BUTTON_LEFT
			mouse.position = d.position + d.zones[id].get_center()
			mouse.pressed = true
			d._input(mouse)
			text = await _frame()
			_check(d.holding_key and d.press_key == id, "press has physical feedback before spending")
			mouse.position = d.position + d.zones["bounty" if id == "reroll" else "reroll"].get_center()
			mouse.pressed = false
			d._input(mouse)
			_check(not d.holding_key and d.game.serialize() == before, "releasing on the other offer cancels")
			_check(text.contains("2 → 0") and d.game.serialize() == before and d.game.win_chain == 2, "press shows cost without spending")
		d._action("help")
		_check(d.overlay == "help" and d.guidebook.page == 4, "practice opens on reward")
		d._action("guide_try")
		d._action("close")
		_check(d.game.serialize() == before, "practice does not consume an offer")
		d._action("teaching")
		text = await _frame()
		_check(not text.contains("也可以留点") and text.contains("花 2 点重抽"), "G hides instruction, never the cost")
		d._action("teaching")
		d._action(action)
		text = await _frame()
		if action != "pick0":
			_check(d.pending_spend == action and d.game.serialize() == before and "2 → 0" in text, "confirm an exact cost")
			_check(not d.zones.has("pick0") and d.zones.has("keep") and d.zones.has("spend"), "pending spend blocks accidental picks")
			d._action("pick0")
			d._escape()
			await _frame()
			_check(d.game.serialize() == before and d.overlay == "" and d.pending_spend == "" and d.zones.has("pick0"), "escape keeps points")
			d._action(action)
			d._action("spend")
			text = await _frame()
		if action == "pick0":
			_check(d.game.win_chain == 2 and d.game.day == 3, "keep points")
			_check(text.contains("新牌到手，立得 $14"), "connect payment and drawn card")
		else:
			_check(d.game.win_chain == 0 and not d.zones.has("reroll") and not d.zones.has("bounty"), "one spend only")
			_check(text.contains("已追赏" if action=="bounty" else "已重抽"), "acknowledge spend")
			if action == "bounty":
				d._action("pick2")
				text = await _frame()
				_check(d.cue_target=="contract" and text.contains("先签约，完成后额外赚 $12"), "bounty guides signing next night")
				d._action("contract")
				text = await _frame()
				_check(d.game.signed_contract and not text.contains("先签约，完成后"), "instruction advances on signing")
			else:
				_check(not d.game.bounty_active, "reroll did not start bounty")
	DirAccess.remove_absolute(d.profile_path)
	if FileAccess.file_exists(d.profile_path + ".bak"): DirAccess.remove_absolute(d.profile_path + ".bak")
	d.free()
	print("REWARD COACH ",checks," checks, ",failures," failures")
	quit(int(failures>0))
