class_name MainGame
extends Control

const PIXEL_RES: Vector2i = CameraPixelRig.BASE_RES
const SHADER_PATH := "res://shaders/pixel_post.gdshader"

var pixel_viewport: SubViewport
var pixel_display: TextureRect
var arena: KeepArena
var hud: HudController


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_pixel_pipeline()
	hud = HudController.new()
	hud.name = "HudController"
	add_child(hud)

	GameState.restart_requested.connect(_rebuild_run_and_play)
	GameState.next_floor_requested.connect(_advance_to_next_floor)
	GameState.phase_changed.connect(_on_phase_changed)
	GameState.reset_run(false)
	_spawn_arena()


func _build_pixel_pipeline() -> void:
	pixel_viewport = SubViewport.new()
	pixel_viewport.name = "Pixel3DViewport"
	resized.connect(_fit_world)
	_fit_world()
	pixel_viewport.msaa_3d = Viewport.MSAA_DISABLED
	pixel_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	pixel_viewport.use_taa = false
	pixel_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(pixel_viewport)

	pixel_display = TextureRect.new()
	pixel_display.name = "PixelDisplay"
	pixel_display.set_anchors_preset(Control.PRESET_FULL_RECT)
	pixel_display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pixel_display.stretch_mode = TextureRect.STRETCH_SCALE
	pixel_display.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pixel_display.texture = pixel_viewport.get_texture()
	if ResourceLoader.exists(SHADER_PATH):
		var sh: Resource = load(SHADER_PATH)
		if sh is Shader:
			var smat := ShaderMaterial.new()
			smat.shader = sh as Shader
			pixel_display.material = smat
	add_child(pixel_display)


func _fit_world() -> void:
	# Preserve the 480 × 270 play area. Render extra pixels along the longer axis.
	var scale_factor: float = minf(size.x / PIXEL_RES.x, size.y / PIXEL_RES.y)
	if scale_factor > 0.0:
		pixel_viewport.size = Vector2i((size / scale_factor).round()).min(Vector2i(8192, 8192))
	else:
		pixel_viewport.size = PIXEL_RES


func _spawn_arena() -> void:
	var grade := pixel_display.material as ShaderMaterial
	if grade:
		grade.set_shader_parameter("light_tint", Color(["#77e7ff", "#72ffcb", "#ffb473"][GameState.current_floor - 1]))
	if is_instance_valid(arena):
		arena.queue_free()
	arena = KeepArena.new()
	arena.name = "KeepArena"
	pixel_viewport.add_child(arena)
	if is_instance_valid(arena.camera_rig):
		hud.world_camera = arena.camera_rig.camera


func _rebuild_run_and_play(with_new_seed: bool) -> void:
	if with_new_seed:
		var s: String = GameState.roll_random_seed()
		GameState.banner_message.emit("banner_seed_rolled", [s], Color(0.55, 0.94, 1.0))
	GameState.reset_run(true)
	AudioBank.start_bgm()
	_spawn_arena()


func _advance_to_next_floor() -> void:
	GameState.prepare_next_floor()
	_spawn_arena()


func _on_phase_changed(phase: int) -> void:
	var home: bool = phase == GameState.Phase.TITLE
	pixel_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED if home else SubViewport.UPDATE_ALWAYS
	pixel_display.visible = not home


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		if (event as InputEventJoypadButton).pressed:
			GameState.set_using_gamepad(true)
	elif event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) > 0.35:
			GameState.set_using_gamepad(true)
	elif event is InputEventKey:
		if (event as InputEventKey).pressed:
			GameState.set_using_gamepad(false)


func _unhandled_input(event: InputEvent) -> void:
	if GameState.auto_test_mode:
		return

	if event is InputEventKey and event.is_pressed() and not event.is_echo() and (event as InputEventKey).physical_keycode == KEY_F:
		var win: Window = get_window()
		win.mode = Window.MODE_WINDOWED if win.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
	elif event.is_action_pressed("toggle_lang"):
		Loc.toggle_language()
	elif hud.menus.handle(event):
		pass
	elif GameState.tutorial and GameState.phase == GameState.Phase.PLAYING and event.is_action_pressed("lesson_demo"):
		GameState.toggle_demo()
	elif GameState.phase in [GameState.Phase.PLAYING, GameState.Phase.PAUSED]:
		if event is InputEventJoypadMotion:
			return
		if event.is_action_pressed("rewind") and not GameState.demonstrating:
			arena.weave.request_rewind()
		elif event.is_action_pressed("cross_gate") and not GameState.demonstrating:
			arena.weave.request_cross()
		elif event.is_action_pressed("restart"):
			GameState.request_restart(false)
		elif event.is_action_pressed("pause"):
			GameState.toggle_pause()
		else:
			return
	else:
		return
	get_viewport().set_input_as_handled()
