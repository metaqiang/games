extends Control

const Preferences = preload("res://preferences.gd")
# Keep the room and its art, audio and scripts out of boot.tscn's dependency
# graph. Both desktop presets export all resources, including this scene.
const DESK_PATH := "res://desk.tscn"
const ASSETS := [
	"res://financial_district.png", "res://gilt.png", "res://banknotes.png",
	"res://dealer.png", "res://daybreak.png", "res://wordmark.png",
	"res://cabinet.png", "res://relics.png",
	"res://audio/opening-bell.ogg", "res://audio/ticker-room.ogg", "res://audio/fast-tape.ogg",
	"res://audio/margin-call.ogg",
	"res://fonts/moonquay_text.ttf", "res://fonts/press_latin.ttf",
	"res://fonts/terminal.ttf", "res://fonts/press_serif.ttf", "res://fonts/press_serif_bold.ttf",
	"res://fonts/press_serifkr.ttf", "res://fonts/press_serifkr_bold.ttf",
	"res://fonts/crt_pixel_16.ttf", "res://fonts/ark_pixel_12px_zh_cn.ttf"
]
enum Stage { LOGO, PRESENT, REQUEST, LOADING, ASSEMBLE, PREWARM, SETTLE, HOLD, REVEAL, DONE }

## A square cut from one colour. Three pairs of ribs meet a single spine.
## The final pose and hand-lettered wordmark match the title-page signature.
const WIDTH := 24
const CENTER := WIDTH >> 1
const SWIM_FPS := 24
const REST_POSE := 45
const SWIM_TIME := 1.86
const STILL_TIME := 0.90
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
var _fade_time := 0.0
var _skip := false
var _stage := Stage.LOGO
var _poses: ImageTexture
var _game: Node
var _scene: PackedScene
var _hold_until := 0
var _pending: Array[String] = []
var _assets: Array[Resource] = []
var _requested_count := 0
var _settled_once := false
var _shown_progress := 0.0
var profile_path := "user://night.json"


static func fish(phase: float = 0.0, strength: float = 0.0) -> Image:
	var image := Image.create_empty(WIDTH, WIDTH, false, Image.FORMAT_RGBA8)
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


# Reuse Borrowed Moonlight's small pose strip. The last cell matches the
# signature on the desk and no new GPU texture is allocated while it swims.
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
	if FileAccess.file_exists(profile_path):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(profile_path))
		_reduced = data is Dictionary and is_same(data.get("calm"), true)
	_poses = ImageTexture.create_from_image(fish() if _reduced else _swim_strip())


func _exit_tree() -> void:
	# Balance an outstanding request even on a close during a cold boot.
	for path in _pending:
		ResourceLoader.load_threaded_get(path)
	_pending.clear()
	_assets.clear()


func _collect_assets() -> bool:
	# Imported resources can load in parallel. Keep the GDScript class graph
	# on the main thread just like Borrowed Moonlight. Keep strong references
	# until the scene owns its preloads. Failed requests fall back to the
	# standard scene loader, which reports missing assets with their paths.
	for i in range(_pending.size()-1,-1,-1):
		var path := _pending[i]
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		var asset := ResourceLoader.load_threaded_get(path)
		if asset: _assets.append(asset)
		_pending.remove_at(i)
	return _pending.is_empty()


func _after_frame(next: Stage) -> void:
	if DisplayServer.get_name() == "headless":
		_stage = next
	else:
		RenderingServer.frame_post_draw.connect(_advance.bind(next), CONNECT_ONE_SHOT)


func _advance(next: Stage) -> void:
	_stage = next


func _attach_desk() -> void:
	if _scene == null:
		_stage = Stage.DONE
		push_error("Unable to load " + DESK_PATH)
		get_tree().quit(1)
		return
	# Instantiate on the main thread only. Let the first real 3D draw and
	# shader compilation finish underneath the fully opaque, stationary logo.
	_stage = Stage.PREWARM
	_game = _scene.instantiate()
	_scene = null
	_assets.clear()
	_game.set("profile_path", profile_path)
	_game.process_mode = Node.PROCESS_MODE_DISABLED
	owner.add_child(_game)
	_after_frame(Stage.SETTLE)


func _input(event: InputEvent) -> void:
	if Preferences.fullscreen_key(event):
		get_viewport().set_input_as_handled()
		Preferences.toggle_fullscreen(get_window())
		return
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
		_elapsed = maxf(_elapsed, SWIM_TIME)
		get_viewport().set_input_as_handled()


func _load_progress() -> float:
	var total := float(maxi(1, _requested_count) + 3)
	match _stage:
		Stage.LOGO, Stage.PRESENT, Stage.REQUEST:
			return 0.0
		Stage.LOADING:
			var done := maxi(0, _requested_count - _pending.size())
			return float(done) / total
		Stage.ASSEMBLE:
			return float(_requested_count + 1) / total
		Stage.PREWARM:
			return float(_requested_count + (2.5 if _settled_once else 1.5)) / total
		Stage.SETTLE:
			return float(_requested_count + 2) / total
		Stage.HOLD, Stage.REVEAL, Stage.DONE:
			return 1.0
	return 0.0


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_elapsed += dt
	var target_progress := _load_progress()
	if _reduced or _skip:
		_shown_progress = target_progress
	else:
		_shown_progress = move_toward(_shown_progress, target_progress, dt * 3.6)
	match _stage:
		Stage.LOGO:
			queue_redraw()
			if _elapsed >= (STILL_TIME if _reduced else SWIM_TIME):
				# A skip goes straight to the complete mark, never to black.
				_stage = Stage.PRESENT
				_after_frame(Stage.REQUEST)
		Stage.PRESENT:
			queue_redraw()
		Stage.REQUEST:
			# Count time spent preparing graphics towards the hold. On a cold
			# driver, don't add another full hold after shader compilation.
			_hold_until = Time.get_ticks_msec() + (450 if _reduced else roundi(1000 * (HOLD_END-SWIM_TIME)))
			for path: String in ASSETS:
				if ResourceLoader.load_threaded_request(path) == OK:
					_pending.append(path)
			_requested_count = maxi(1, _pending.size())
			_stage = Stage.LOADING
			queue_redraw()
		Stage.LOADING:
			queue_redraw()
			if _collect_assets():
				_scene = load(DESK_PATH) as PackedScene
				_stage = Stage.ASSEMBLE
		Stage.ASSEMBLE:
			queue_redraw()
			_attach_desk()
		Stage.PREWARM:
			queue_redraw()
		Stage.SETTLE:
			# The monitor itself is a viewport texture. Wait until the room
			# has sampled its populated surface before exposing either layer.
			_settled_once = true
			_stage = Stage.PREWARM
			queue_redraw()
			_after_frame(Stage.HOLD)
		Stage.HOLD:
			queue_redraw()
			if _skip or Time.get_ticks_msec() >= _hold_until or _elapsed >= (1.35 if _reduced else HOLD_END):
				_shown_progress = 1.0
				_stage = Stage.REVEAL
		Stage.REVEAL:
			_shown_progress = 1.0
			_fade_time += dt
			var overlap := 0.05 if _skip else FADE * 0.5
			modulate.a = 1.0 - smoothstep(overlap, overlap + REVEAL, _fade_time)
			queue_redraw()
			if _fade_time >= overlap + REVEAL:
				_stage = Stage.DONE
				set_process_input(false)
				_game.process_mode = Node.PROCESS_MODE_INHERIT
				get_parent().queue_free()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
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
		pose = REST_POSE if _stage != Stage.LOGO else int(t * SWIM_FPS)
	var mark_pixel := floorf(pixel * 1.25)
	var origin := center + (Vector2(drift, rise - 8.0) * pixel - Vector2.ONE * CENTER * mark_pixel).round()
	draw_texture_rect_region(_poses, Rect2(origin, Vector2.ONE * WIDTH * mark_pixel),
			Rect2(pose * WIDTH, 0, WIDTH, WIDTH), Color(1, 1, 1, body))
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
	if _stage != Stage.LOGO:
		# One crisp pixel dash for each ninth of the real startup progress,
		# matching Borrowed Moonlight's studio boot screen.
		var fill := clampf(_shown_progress, 0.0, 1.0)
		for i in 9:
			var alpha := 0.72 if fill >= float(i + 1) / 9.0 - 0.001 else 0.16
			draw_rect(Rect2(center + Vector2((i - 4) * 5 - 1, 29) * pixel, Vector2(2, 1) * pixel),
					Color(1, 1, 1, light * alpha))
