extends Control

## A square cut from one colour. Three pairs of ribs meet a single spine.
## The last swimming pose is also the native-size mark in the pause menu.
const WIDTH := 24
const CENTER := WIDTH >> 1
const SWIM_FPS := 24
const REST_POSE := 45
const SWIM_TIME := 1.86
const STILL_TIME := 0.90
const HOLD_END := 3.15
const FADE := 0.30
const REVEAL := 0.32
const LaunchCache := preload("res://scripts/core/launch_cache.gd")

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
var _poses: ImageTexture
var _game: Node
var _cache: LaunchCache
var _ready_to_play := false
var _opening_frames := 6
var _at_rest := false
var _presented := false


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


# A single small strip avoids allocating images or updating GPU textures
# while the mark is moving. The last cell matches the pause-menu stamp.
static func _swim_strip() -> Image:
	var strip := Image.create_empty((REST_POSE + 1) * WIDTH, WIDTH, false, Image.FORMAT_RGBA8)
	for frame in REST_POSE + 1:
		var t := float(frame) / SWIM_FPS
		var pose := fish(t * 9.2, 1.0 - smoothstep(0.65, SWIM_TIME, t))
		strip.blit_rect(pose, Rect2i(0, 0, WIDTH, WIDTH), Vector2i(frame * WIDTH, 0))
	return strip


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reduced = get_node("/root/GameData").prefs.reduced
	_poses = ImageTexture.create_from_image(fish() if _reduced else _swim_strip())


func _exit_tree() -> void:
	if _cache:
		_cache.drain()


func _mark_presented() -> void:
	_presented = true


func _prepare() -> bool:
	if _cache == null:
		_cache = LaunchCache.new()
		_cache.begin()
		return false
	if _game == null:
		if not _cache.advance():
			return false
		var journey := _cache.assets[_cache.MAIN] as PackedScene
		_game = journey.instantiate()
		_game.process_mode = Node.PROCESS_MODE_DISABLED
		_game.launch_assets = _cache.assets
		owner.add_child(_game)
		return false
	return _game.prepare_next_district()


func _input(event: InputEvent) -> void:
	var confirm: bool = event is InputEventKey and event.pressed and not event.echo \
			and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE]
	if event is InputEventJoypadButton:
		confirm = event.pressed and event.button_index in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_START]
	if event is InputEventScreenTouch and OS.has_feature("mobile"):
		confirm = event.pressed
	if confirm:
		_skip = true
		_elapsed = maxf(_elapsed, SWIM_TIME)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	# Let the window and the two canvas pipelines settle on black. A skip
	# goes straight to the completed wordmark, never to a half-loaded board.
	if _opening_frames > 0 and not _skip:
		_opening_frames -= 1
		return
	var dt := minf(delta, 0.05)
	if _ready_to_play:
		_fade_time += dt
		modulate.a = 1.0 - smoothstep(0.0, REVEAL, _fade_time)
		if _fade_time >= REVEAL:
			_game.process_mode = Node.PROCESS_MODE_INHERIT
			get_parent().queue_free()
		return
	if not _leaving:
		_elapsed += dt
		if not _presented:
			queue_redraw()
			if not _at_rest and _elapsed >= (STILL_TIME if _reduced else SWIM_TIME):
				_at_rest = true
				# The renderer must submit the completed logo before even the
				# threaded requests start. Headless tests have no draw signal.
				if DisplayServer.get_name() == "headless":
					_mark_presented()
				else:
					RenderingServer.frame_post_draw.connect(_mark_presented, CONNECT_ONE_SHOT)
			return
		# Skip only the animation. Do not reveal a partially prepared scene.
		if _prepare() and (_skip or _elapsed >= (1.6 if _reduced else HOLD_END)):
			_leaving = true
		queue_redraw()
	if _leaving:
		_fade_time += dt
		if _fade_time >= (0.10 if _skip else FADE):
			# Only now may we restore a slot, start music or change progress.
			_game.finish_startup()
			_ready_to_play = true
			_fade_time = 0.0
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
	if _ready_to_play:
		return
	var pixel := maxf(1.0, floorf(minf(size.x / 240.0, size.y / 180.0)))
	var center := (size * 0.5).round()
	var t := _elapsed
	var light := 1.0 - smoothstep(0.0, 0.10 if _skip else FADE, _fade_time)
	var body := light * smoothstep(0.0, 0.32 if _reduced else 0.54, t)
	var drift := 0.0
	var rise := 0.0
	var pose := 0
	if not _reduced:
		drift = -46.0 * pow(1.0 - minf(t / SWIM_TIME, 1.0), 3)
		var strength := 1.0 - smoothstep(0.65, SWIM_TIME, t)
		rise = sin(t * 4.2 + 0.6) * 2.8 * strength
		pose = REST_POSE if _at_rest else int(t * SWIM_FPS)
	var mark_pixel := floorf(pixel * 1.25)
	var origin := center + (Vector2(drift, rise - 8.0) * pixel - Vector2.ONE * CENTER * mark_pixel).round()
	# Submit the textured pipeline on black before the first visible pose.
	draw_texture_rect_region(_poses, Rect2(origin, Vector2.ONE * WIDTH * mark_pixel),
			Rect2(pose * WIDTH, 0, WIDTH, WIDTH), Color.BLACK if t == 0.0 else Color(1, 1, 1, body))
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
	if _at_rest:
		# One block for each ninth of the actual scenery cache. This
		# remains readable even with ambient animation disabled.
		var count: int = _game.lagoon._districts.size() if _game != null else 0
		for i in 9:
			var alpha := 0.72 if count * 9 >= (i + 1) * (GameData.levels.size() + GameData.moonrise.size()) else 0.16
			draw_rect(Rect2(center + Vector2((i - 4) * 5 - 1, 29) * pixel, Vector2(2, 1) * pixel),
					Color(1, 1, 1, light * alpha))
