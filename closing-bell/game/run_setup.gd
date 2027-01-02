extends RefCounted

const Market = preload("res://market.gd")
const BAD := "!"
const MAX_INPUT := 32
static var _format := RegEx.create_from_string("\\A(?:CB([0-9]+)-([0-2])-([3-8])-)?([+-]?)([0-9]{1,19})\\z")



# Canonical decimal text preserves all 64 bits without passing through float.
# A prefixed code sets both run options; bare digits leave them unchanged.
static func parse(source: String) -> Dictionary:
	if source.length() > MAX_INPUT+8:
		return {}
	var match_code := _format.search(source.strip_edges().to_upper())
	if match_code == null:
		return {}
	var negative := match_code.get_string(4) == "-"
	var digits := match_code.get_string(5)
	var limit := "9223372036854775808" if negative else "9223372036854775807"
	if digits.length() == limit.length() and digits > limit:
		return {}
	var seed_value := str((("-" if negative else "") + digits).to_int())
	var result := {"seed": seed_value}
	if not match_code.get_string(1).is_empty():
		if match_code.get_string(1) not in ["5","6","7","8",str(Market.VERSION)]:
			return {}
		result.version = match_code.get_string(1).to_int()
		result.level = match_code.get_string(2).to_int()
		result.count = match_code.get_string(3).to_int()
	return result


static func _apply(d: Node2D, source: String) -> bool:
	var settings := parse(source)
	if settings.is_empty():
		d._msg("请输入数字种子或本版局码")
		d.seed_focus = true
		return false
	if settings.has("level"):
		d.seed_version = settings.version
		d.next_difficulty = settings.level
		d.next_candles = settings.count
	d.seed_text = settings.seed
	d.seed_focus = false
	return true


static func valid(d: Node2D) -> bool:
	return d.seed_text.is_empty() or _apply(d,d.seed_text)


static func paste(d: Node2D, source: String) -> void:
	# Never draw arbitrary clipboard data or start the wrong run after a bad paste.
	d.seed_version = Market.VERSION
	if not _apply(d,source):
		d.seed_text = BAD


static func share(d: Node2D) -> String:
	if d.game.phase.is_empty() or d.game._version < 5 or d.game._version > Market.VERSION:
		return ""
	return "CB%d-%d-%d-%d" % [d.game._version,d.game.difficulty,d.game.candles,d.game.run_seed]


static func copy(d: Node2D) -> void:
	var code := share(d)
	if code.is_empty():
		return
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(code)
		if DisplayServer.clipboard_get() == code:
			d._msg("局码已复制")
			return
	d._msg(code)


static func share_button(d: Node2D, rect: Rect2) -> void:
	if not share(d).is_empty():
		d._button("seed_copy","复制局码",rect.position.x,rect.position.y,rect.size.x,rect.size.y,"bare",18)


static func act(d: Node2D, id: String) -> bool:
	if id == "seed_copy":
		copy(d)
		return true
	if d.overlay != "setup":
		return false
	match id:
		"seed_field":
			d.seed_focus = true
		"seed_clear":
			d.seed_focus = true
			d.seed_text = ""
			d.seed_version = Market.VERSION
		"seed_paste":
			paste(d,DisplayServer.clipboard_get())
		_:
			if id.begins_with("difficulty") or id.begins_with("candles"):
				if d.seed_text.begins_with("C"):
					valid(d)
				d.seed_focus = false
			return false
	return true


static func input(d: Node2D, event: InputEvent) -> bool:
	if d.overlay != "setup":
		return false
	if event is InputEventJoypadButton and event.pressed:
		d._clear_drag()
		match event.button_index:
			JOY_BUTTON_B,JOY_BUTTON_START: d._action("close")
			JOY_BUTTON_A: d._action("begin_run")
			JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT:
				var step := -1 if event.button_index == JOY_BUTTON_DPAD_LEFT else 1
				d._action("candles%d"%clampi(d.next_candles+step,Market.MIN_CANDLES,Market.MAX_CANDLES))
			JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN:
				var step := -1 if event.button_index == JOY_BUTTON_DPAD_UP else 1
				d._action("difficulty%d"%posmod(d.next_difficulty+step,Market.DIFFICULTIES.size()))
			_: return false
		d.queue_redraw()
		return true
	if not (event is InputEventKey and event.pressed): return false
	var key: int = event.keycode
	if event.is_command_or_control_pressed() and key == KEY_V:
		if not event.echo:
			act(d,"seed_paste")
		return true
	if key == KEY_TAB:
		if not event.echo:
			d.seed_focus = not d.seed_focus
		return true
	if not d.seed_focus:
		return false
	match key:
		KEY_ENTER,KEY_KP_ENTER:
			return false # normal setup submission calls valid before starting
		KEY_ESCAPE:
			d.seed_focus = false
		KEY_BACKSPACE:
			d.seed_version = Market.VERSION
			d.seed_text = d.seed_text.left(-1)
		KEY_DELETE:
			d.seed_text = ""
			d.seed_version = Market.VERSION
		_:
			if event.is_command_or_control_pressed() or event.alt_pressed:
				return true
			var letter := String.chr(event.unicode).to_upper() if event.unicode > 0 else ""
			if letter.is_empty():
				if key in [KEY_C,KEY_B] or (key >= KEY_0 and key <= KEY_9):
					letter = String.chr(key)
				elif key >= KEY_KP_0 and key <= KEY_KP_9:
					letter = str(key-KEY_KP_0)
				elif key in [KEY_MINUS,KEY_KP_SUBTRACT]:
					letter = "-"
				elif key in [KEY_PLUS,KEY_KP_ADD]:
					letter = "+"
			if letter.length() == 1 and letter in "CB0123456789+-":
				if d.seed_text == BAD:
					d.seed_text = ""
				d.seed_version = Market.VERSION
				if d.seed_text.length() < MAX_INPUT:
					d.seed_text += letter
	return true
