class_name MainGame
extends Control

const PIXEL_RES := Vector2i(480, 270)
const SHADER_PATH := "res://shaders/pixel_post.gdshader"

var pixel_viewport: SubViewport
var pixel_display: TextureRect
var arena: KeepArena
var hud: HudController
var _joy_nav_cd: float = 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_pixel_pipeline()
	hud = HudController.new()
	hud.name = "HudController"
	add_child(hud)

	GameState.restart_requested.connect(_rebuild_run_and_play)
	GameState.next_floor_requested.connect(_advance_to_next_floor)
	GameState.reset_run(false)
	_spawn_arena()


func _build_pixel_pipeline() -> void:
	pixel_viewport = SubViewport.new()
	pixel_viewport.name = "Pixel3DViewport"
	pixel_viewport.size = PIXEL_RES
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


func _spawn_arena() -> void:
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


func _process(delta: float) -> void:
	if _joy_nav_cd > 0.0:
		_joy_nav_cd = maxf(0.0, _joy_nav_cd - delta)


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

	# Language toggle works in EVERY phase via Keyboard L or Gamepad Y!
	if event.is_action_pressed("toggle_lang"):
		Loc.toggle_language()
		GameState.banner_message.emit("banner_lang_switched", [], Color(0.55, 0.92, 1.0))
		get_viewport().set_input_as_handled()
		return

	# Between-Floor 3-Pick-1 Roguelike Blessing Draft navigation (Keys 1/2/3, Arrows/DPad/Stick + Enter/A)
	if GameState.phase == GameState.Phase.BLESSING_DRAFT:
		if event is InputEventKey and (event as InputEventKey).pressed:
			var kc: Key = (event as InputEventKey).physical_keycode
			if kc == KEY_1:
				GameState.choose_blessing(0)
				get_viewport().set_input_as_handled()
				return
			elif kc == KEY_2:
				GameState.choose_blessing(1)
				get_viewport().set_input_as_handled()
				return
			elif kc == KEY_3:
				GameState.choose_blessing(2)
				get_viewport().set_input_as_handled()
				return
		if _joy_nav_cd <= 0.0:
			if event.is_action_pressed("move_left"):
				hud.move_draft_cursor(-1)
				_joy_nav_cd = 0.18
				get_viewport().set_input_as_handled()
				return
			elif event.is_action_pressed("move_right"):
				hud.move_draft_cursor(1)
				_joy_nav_cd = 0.18
				get_viewport().set_input_as_handled()
				return
		if event.is_action_pressed("confirm"):
			hud.confirm_draft_cursor()
			get_viewport().set_input_as_handled()
			return
		return

	# Title Screen controls (Enter/Space/A starts, N or LB/RB rolls random seed!)
	if GameState.phase == GameState.Phase.TITLE:
		if event.is_action_pressed("new_seed") or event.is_action_pressed("dash") or event.is_action_pressed("attack"):
			if not (event is InputEventMouseButton):
				var s: String = GameState.roll_random_seed()
				GameState.banner_message.emit("banner_seed_rolled", [s], Color(0.55, 0.94, 1.0))
				get_viewport().set_input_as_handled()
				return
		if event.is_action_pressed("confirm"):
			_rebuild_run_and_play(false)
			get_viewport().set_input_as_handled()
			return
		return

	# Victory / Game Over shortcuts
	if GameState.phase == GameState.Phase.VICTORY or GameState.phase == GameState.Phase.GAME_OVER:
		if event.is_action_pressed("new_seed"):
			_rebuild_run_and_play(true)
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("confirm") or event.is_action_pressed("restart"):
			_rebuild_run_and_play(false)
			get_viewport().set_input_as_handled()
			return
		return

	# Playing / Paused shortcuts
	if event.is_action_pressed("restart"):
		_rebuild_run_and_play(false)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause"):
		GameState.toggle_pause()
		get_viewport().set_input_as_handled()
