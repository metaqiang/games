extends Node

## Autoload: InputGlyphs
## Tracks live active input device (Keyboard vs Gamepad: Xbox/PlayStation/Switch),
## provides context-sensitive PC/Gamepad prompt strings.

signal device_changed(is_gamepad: bool, style: String)
signal active_pad_lost

var using_gamepad: bool = false
var using_touch := OS.has_feature("mobile")
var pad_style: String = "xbox" # "xbox", "ps", "nintendo"
var active_joy_id: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not OS.has_feature("mobile"):
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	var pads: PackedInt32Array = Input.get_connected_joypads()
	if not pads.is_empty():
		select_pad(pads[0])
	Input.joy_connection_changed.connect(_on_joy_connection_changed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and not OS.has_feature("mobile"):
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if connected:
		if not using_gamepad:
			select_pad(device)
		return
	if device != active_joy_id:
		return
	active_pad_lost.emit()
	var pads: PackedInt32Array = Input.get_connected_joypads()
	pads.erase(device)
	if using_gamepad and not pads.is_empty():
		select_pad(pads[0])
	elif using_gamepad:
		using_gamepad = false
		device_changed.emit(false, pad_style)


func select_touch() -> void:
	if not using_touch:
		using_touch = true
		using_gamepad = false
		device_changed.emit(false, "touch")


# Insets in logical canvas units. Desktop window decorations are not notches.
func safe_insets(canvas: Vector2) -> Vector4:
	if not OS.has_feature("mobile"):
		return Vector4.ZERO
	var physical := Vector2(DisplayServer.screen_get_size())
	var safe := DisplayServer.get_display_safe_area()
	if not safe.has_area() or physical.x <= 0.0 or physical.y <= 0.0:
		return Vector4.ZERO
	var scale := canvas / physical
	var start := Vector2(safe.position) * scale
	var end := (physical - Vector2(safe.end)) * scale
	return Vector4(start.x, start.y, end.x, end.y)


func select_pad(device: int) -> void:
	using_touch = false
	var previous: String = pad_style
	var changed: bool = not using_gamepad or active_joy_id != device
	active_joy_id = device
	_detect_style(device)
	using_gamepad = true
	if changed or pad_style != previous:
		device_changed.emit(true, pad_style)


func _detect_style(device: int) -> void:
	var jname: String = Input.get_joy_name(device).to_lower()
	if jname.contains("playstation") or jname.contains("dualshock") or jname.contains("dualsense") or jname.contains("ps4") or jname.contains("ps5"):
		pad_style = "ps"
	elif jname.contains("nintendo") or jname.contains("switch") or jname.contains("pro controller") or jname.contains("joy-con"):
		pad_style = "nintendo"
	else:
		pad_style = "xbox"


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		select_pad(event.device)
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.35:
		select_pad(event.device)
	elif event is InputEventScreenTouch:
		select_touch()
	elif event is InputEventKey and event.pressed:
		select_keyboard()


func select_keyboard() -> void:
	if using_gamepad or using_touch:
		using_touch = false
		using_gamepad = false
		device_changed.emit(false, pad_style)


func glyph(action_id: String) -> String:
	return glyph_for(action_id, using_gamepad)


# A bindings page describes the requested device even when opened with another.
func glyph_for(action_id: String, gamepad: bool) -> String:
	if not gamepad:
		match action_id:
			"move": return "WASD"
			"turn_l": return "Q"
			"turn_r": return "E"
			"turn": return "Q/E"
			"undo": return "Z"
			"reset": return "R"
			"hint": return "H"
			"levels": return "L"
			"menu": return "Esc"
			"confirm": return "Enter"
			"view_turn": return "Shift + Q/E"
			"view_reset": return "C"
			"zoom": return "+ / -"
			_: return action_id
	else:
		var is_ps: bool = (pad_style == "ps")
		var is_nin: bool = (pad_style == "nintendo")
		match action_id:
			"move": return "LS / D-Pad"
			"turn_l": return "L1" if is_ps else ("L" if is_nin else "LB")
			"turn_r": return "R1" if is_ps else ("R" if is_nin else "RB")
			"turn": return "L1/R1" if is_ps else ("L/R" if is_nin else "LB/RB")
			"undo": return "○" if is_ps else ("B" if not is_nin else "A")
			"reset": return "□" if is_ps else ("X" if not is_nin else "Y")
			"hint": return "△" if is_ps else ("Y" if not is_nin else "X")
			"levels": return "Share" if is_ps else ("-" if is_nin else "View")
			"menu": return "Options" if is_ps else ("+" if is_nin else "Menu")
			"confirm": return "✕" if is_ps else ("A" if not is_nin else "B")
			"peek": return "RS"
			"view_turn": return GameData.loc("右摇杆推至最左或最右再松开", "Tilt RS fully left or right, then release")
			"view_reset": return GameData.loc("按下右摇杆", "Press RS")
			"zoom": return "L2/R2" if is_ps else ("ZL/ZR" if is_nin else "LT/RT")
			_: return action_id


func pause_shortcut(action_id: String) -> String:
	if using_touch:
		return ""
	match action_id:
		"close": return glyph("menu")
		"reset", "levels": return glyph(action_id)
		"achievements": return glyph("hint") if using_gamepad else "J"
		"language": return "" if using_gamepad else "Tab"
		_: return ""
