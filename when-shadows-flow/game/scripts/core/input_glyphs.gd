extends Node

## Autoload: InputGlyphs
## Tracks live active input device (Keyboard+Mouse vs Gamepad: Xbox/PlayStation/Switch),
## provides context-sensitive PC/Gamepad prompt strings, and triggers tuned controller haptics.

signal device_changed(is_gamepad: bool, style: String)

var using_gamepad: bool = false
var pad_style: String = "xbox" # "xbox", "ps", "nintendo"
var active_joy_id: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var pads: PackedInt32Array = Input.get_connected_joypads()
	if pads.size() > 0:
		active_joy_id = pads[0]
		_detect_style(active_joy_id)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if connected:
		active_joy_id = device
		_detect_style(device)
	else:
		var pads: PackedInt32Array = Input.get_connected_joypads()
		if pads.is_empty():
			if using_gamepad:
				using_gamepad = false
				device_changed.emit(false, pad_style)
		else:
			active_joy_id = pads[0]
			_detect_style(active_joy_id)


func _detect_style(device: int) -> void:
	var jname: String = Input.get_joy_name(device).to_lower()
	if jname.contains("playstation") or jname.contains("dualshock") or jname.contains("dualsense") or jname.contains("ps4") or jname.contains("ps5"):
		pad_style = "ps"
	elif jname.contains("nintendo") or jname.contains("switch") or jname.contains("pro controller") or jname.contains("joy-con"):
		pad_style = "nintendo"
	else:
		pad_style = "xbox"


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		active_joy_id = event.device
		_detect_style(event.device)
		if not using_gamepad:
			using_gamepad = true
			device_changed.emit(true, pad_style)
	elif event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) > 0.35:
			active_joy_id = event.device
			_detect_style(event.device)
			if not using_gamepad:
				using_gamepad = true
				device_changed.emit(true, pad_style)
	elif event is InputEventKey and (event as InputEventKey).pressed:
		if using_gamepad:
			using_gamepad = false
			device_changed.emit(false, pad_style)
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		if using_gamepad:
			using_gamepad = false
			device_changed.emit(false, pad_style)


func glyph(action_id: String) -> String:
	if not using_gamepad:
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
			"peek": return GameData.loc("右键拖拽", "RMB Drag")
			"zoom": return GameData.loc("滚轮", "Scroll")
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
			"zoom": return "L2/R2" if is_ps else ("ZL/ZR" if is_nin else "LT/RT")
			_: return action_id


func rumble(kind: String, intensity: float = 1.0) -> void:
	if not using_gamepad or not bool(GameData.prefs["vibration"]):
		return
	var pads: PackedInt32Array = Input.get_connected_joypads()
	if pads.is_empty():
		return
	var dev: int = active_joy_id if pads.has(active_joy_id) else pads[0]
	match kind:
		"step":
			Input.start_joy_vibration(dev, 0.08 * intensity, 0.0, 0.04)
		"push":
			Input.start_joy_vibration(dev, 0.22 * intensity, 0.12 * intensity, 0.09)
		"orbit":
			Input.start_joy_vibration(dev, 0.14, 0.06, 0.07)
		"wave":
			Input.start_joy_vibration(dev, 0.28 * clampf(intensity, 0.6, 1.5), 0.18 * clampf(intensity, 0.6, 1.5), 0.12)
		"warp":
			Input.start_joy_vibration(dev, 0.25, 0.35, 0.14)
		"blast":
			Input.start_joy_vibration(dev, 0.72, 0.58, 0.28)
		"deny":
			Input.start_joy_vibration(dev, 0.32, 0.0, 0.11)
		"win":
			Input.start_joy_vibration(dev, 0.25, 0.45, 0.32)
