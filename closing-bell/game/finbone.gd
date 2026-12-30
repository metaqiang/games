extends Control

## A square cut from one colour. Three pairs of ribs meet a single spine.
## The final pose and hand-lettered wordmark match the title-page signature.
const WIDTH := 24
const CENTER := WIDTH >> 1
const SWIM_TIME := 1.86
const HOLD_END := 2.48
const FADE := 0.30
const REVEAL := 0.32

# Hand-lettered mixed-case wordmark. Each string is a row of a glyph,
# encoded as bits, with the ascenders aligned to the top of the capital F.
const GLYPHS := [
	[63, 63, 48, 48, 62, 48, 48, 48, 48],
	[3, 3, 0, 3, 3, 3, 3, 3, 3],
	[0, 0, 0, 62, 51, 51, 51, 51, 51],
	[48, 48, 48, 62, 51, 51, 51, 51, 62],
	[0, 0, 0, 30, 51, 51, 51, 51, 30],
	[0, 0, 0, 62, 51, 51, 51, 51, 51],
	[0, 0, 0, 30, 51, 63, 48, 48, 31],
]

var _elapsed := 0.0
var _reduced := false
var _leaving := false
var _fade_time := 0.0
var _skip := false
var _fish: ImageTexture
var _last_frame := -1
var _game: Node
var profile_path := "user://night.json"
@export var journey: PackedScene


static func fish(phase: float = 0.0, strength: float = 0.0) -> Image:
	var image := Image.create(WIDTH, WIDTH, false, Image.FORMAT_RGBA8)
	# The eye and head lead. The fork sweeps farther and catches up last.
	# Leave space for the undulation inside the texture, then unfold the
	# fins to the edge of the square as the mark comes to rest.
	for x in WIDTH:
		var lag := 1.0 - float(x) / WIDTH
		var flex := strength * lag * lag
		var offset := roundi(3.0 * flex * sin(phase - 4.0 * lag))
		var inset := roundi(3.0 * flex)
		for y in range(inset, WIDTH - inset):
			var edge := mini(y, WIDTH - 1 - y)
			var cut := x - (edge >> 1)
			if edge >= 7 + x or (edge < CENTER - 2 and cut >= 0 and cut < CENTER and (cut & 3) >= 2):
				continue
			if x >= 17 and x < 21 and y >= 6 and y < 10:
				continue
			image.set_pixel(x, y + offset, Color.WHITE)
	return image


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if FileAccess.file_exists(profile_path):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(profile_path))
		_reduced = data is Dictionary and is_same(data.get("calm"), true)
	_fish = ImageTexture.create_from_image(fish())


func _input(event: InputEvent) -> void:
	var confirm: bool = event is InputEventKey and event.pressed and not event.echo \
			and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE]
	if event is InputEventMouseButton:
		confirm = event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if event is InputEventJoypadButton:
		confirm = event.pressed and event.button_index in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_START]
	if event is InputEventScreenTouch and OS.has_feature("mobile"):
		confirm = event.pressed
	if confirm:
		_skip = true
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	# Do not count shader compilation or the initial window resize as playback.
	var dt := minf(delta, 0.05)
	if _game != null:
		_fade_time += dt
		modulate.a = 1.0 - smoothstep(0.0, REVEAL, _fade_time)
		if _fade_time >= REVEAL:
			_game.process_mode = Node.PROCESS_MODE_INHERIT
			get_parent().queue_free()
		return
	if not _leaving:
		_elapsed += dt
		_leaving = _skip or _elapsed >= (1.35 if _reduced else HOLD_END)
		queue_redraw()
	if _leaving:
		_fade_time += dt
		if _fade_time >= (0.10 if _skip else FADE):
			# The previous frame has faded to black. Start the original game
			# exactly once and keep its inputs asleep until the veil lifts.
			_game = journey.instantiate()
			_game.set("profile_path", profile_path)
			_game.process_mode = Node.PROCESS_MODE_DISABLED
			owner.add_child(_game)
			_fade_time = 0.0
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
	if _game != null:
		return
	var pixel := maxf(1.0, floorf(minf(size.x / 240.0, size.y / 180.0)))
	var center := (size * 0.5).round()
	var t := _elapsed
	var light := 1.0 - smoothstep(0.0, 0.10 if _skip else FADE, _fade_time)
	var body := light * smoothstep(0.0, 0.32 if _reduced else 0.54, t)
	var drift := 0.0
	var rise := 0.0
	var strength := 0.0
	if not _reduced:
		drift = -46.0 * pow(1.0 - minf(t / SWIM_TIME, 1.0), 3)
		strength = 1.0 - smoothstep(0.65, SWIM_TIME, t)
		rise = sin(t * 4.2 + 0.6) * 2.8 * strength
		var frame := int(t * 24.0)
		if frame != _last_frame:
			_fish.update(fish(t * 9.2, strength))
			_last_frame = frame
	var mark_pixel := floorf(pixel * 1.25)
	var origin := center + (Vector2(drift, rise - 8.0) * pixel - Vector2.ONE * CENTER * mark_pixel).round()
	draw_texture_rect(_fish, Rect2(origin, _fish.get_size() * mark_pixel), false, Color(1, 1, 1, body))
	if not _reduced:
		for i in 3:
			var p := clampf((t - 0.38 - 0.19 * i) / 0.95, 0.0, 1.0)
			var air := Vector2(drift + 17 + i * 4 + 1.6 * sin(5.0 * p), -12 - 17 * p)
			var side := pixel * (1.0 if i == 1 else 0.65)
			draw_rect(Rect2(center + (air * pixel).round(), Vector2.ONE * side), Color(1, 1, 1, body * 0.58 * sin(PI * p)))
	var x := -25
	for i in GLYPHS.size():
		var reveal := 0.12 if _reduced else 0.76 + 0.07 * i
		var color := Color(1, 1, 1, light * smoothstep(reveal, reveal + 0.55, t))
		var width := 2 if i == 1 else 6
		for row in 9:
			var bits: int = GLYPHS[i][row]
			for col in width:
				if bits & (1 << (width - 1 - col)):
					draw_rect(Rect2(center + Vector2(x + col, 13 + row) * pixel, Vector2.ONE * pixel), color)
		x += width + 2
