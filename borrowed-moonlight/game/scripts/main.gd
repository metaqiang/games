extends Node3D

## Master Game Controller for Borrowed Moonlight (借月) — Godot 4.8 PC Edition.
## Orchestrates:
## - True 3D stylized diorama gameplay across the archipelago
## - Smooth multi-phase animation sequencer (Move/Push/Glide -> Portal Warp -> Link -> Water Cascade)
## - Keyboard and gamepad on desktop; separate native touch gesture path.
## - Full Gamepad Support (L-Stick/D-Pad with smart repeat, R-Stick free look, LT/RT zoom, LB/RB turn board,
##   A/B/X/Y/Start/Select + auto-switching UI glyphs)
## - Hold-to-rewind undo and developer-only in-engine solution playback.

const TIME_WAVE := preload("res://shaders/rewind.gdshader")
var _wave := ShaderMaterial.new()
var _lens := ShaderMaterial.new()
var _rest_filter: ShaderMaterial
var _wave_phase := 1.0
var _wave_carry := 0.0
var _rewinding := false

var pixel_container: SubViewportContainer
var pixel_viewport: SubViewport
var camera_rig: CameraRig
var biome_env: BiomeEnvironment
var cavern: CavernBackdrop
var turntable := Node3D.new()
var board_outer: BoardRenderer3D
var board_inner: BoardRenderer3D
var lagoon: IslandLagoon
var hud: HudOverlay
var picker: LevelPickerUI
var modals: ModalManager
var title_screen: TitleScreen
# Remember a visit to the chart separately from the playable checkpoint.
var _opening_chart := false
var _chart_delay := 0.0
var _landfall := -1
var _story_input_delay := 0.0
var _walk_key := 0
var _walk_pad := -1
var _walk_dir := Vector2i.ZERO
var _walk_delay := 0.0
var _before_restart: Dictionary = {}
var _fork_delay := 0.0
var _offered_fork := -1
var _save_warning := Label.new()

const Story := preload("res://scripts/ui/keeper_story.gd")
var story: Story
var _returning_boat := false
var _new_lantern := false
var _can_map_undo := false

var level_idx: int = 0
var state: Dictionary = {}
var history: Array[Dictionary] = []
var continuous_turn: float = 0.0
var is_win: bool = false
var transition: StageTransition

# Animation sequencer queue
var _phases: Array[Dictionary] = []
var _cur_phase: Dictionary = {}
var _phase_elapsed: float = 0.0
var _busy: bool = false
var _input_queue: Array[String] = []
var _walk_route: String = ""

# Auto-solution demo state
var _demo_active: bool = false
var _demo_paused := false
var _demo_keys: String = ""
var _demo_saved_state: Dictionary = {}
var _demo_saved_history: Array[Dictionary] = []
var _demo_saved_turn: float = 0.0
var _demo_timer: float = 0.0

# Board gestures & gamepad directional repeat
var _touch := preload("res://scripts/core/board_gestures.gd").new()
var _gp_dir_held: String = ""
var _gp_dir_timer: float = 0.0
var _stick_needs_center: bool = false
var _undo_hold_timer: float = 0.0
var _undo_holding: bool = false
var _active_layer_visual: int = 0
var launch_assets: Dictionary[String, Resource] = {}
var _district_queue: Array[int] = []
var _preparing := false
var _built_level := -1


func _ready() -> void:
	get_window().title = ProjectSettings.get_setting("application/config/name")
	_build_scene_tree()
	GameData.progress_write_failed.connect(_report_save_failure)
	InputGlyphs.active_pad_lost.connect(_pad_disconnected)
	InputGlyphs.device_changed.connect(func(is_gp: bool, style: String) -> void:
		_release_held_inputs(false)
		if is_gp and not title_screen.active and not picker.visible and not modals.is_open():
			var name_pad: String = "PlayStation" if style == "ps" else ("Switch" if style == "nintendo" else "Xbox / PC")
			hud.show_notice(GameData.loc("已连接 %s 手柄", "%s connected") % name_pad, 1.8)
	)
	if not launch_assets.is_empty():
		_preparing = true
		_district_queue.assign(range(GameData.levels.size()))
		for idx: String in GameData.moonrise:
			_district_queue.append(int(idx) + GameData.levels.size())
		# Draw through the actual MSAA viewport beneath the opaque studio
		# layer. Never enter a puzzle or touch a save during this pass.
		pixel_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	finish_startup()


func prepare_next_district() -> bool:
	if _district_queue.is_empty():
		return true
	var tile: int = _district_queue.pop_back()
	var idx := tile % GameData.levels.size()
	var island := GameData.board_style(idx, tile != idx)
	var initial := PuzzleEngine.initial(GameData.get_level(idx) if tile == idx else GameData.moonrise[str(idx)])
	var room: Dictionary = initial.worlds[0]
	var inner: Dictionary = initial.worlds[1] if initial.worlds.size() > 1 else {}
	lagoon.bake_district(room, island, tile, inner)
	transition.prepare_shore(island)
	if tile != idx:
		return false
	# One sample of each material family including the courtyard, ice,
	# portal, reflection, echo, ferry and blast. Last frame is Tideport.
	if idx in [0, 5, 7, 18, 37, 40, 48, 55, 68, 75] and DisplayServer.get_name() != "headless":
		lagoon.configure(room, island, idx, inner)
		_build_layout(initial, idx, island)
		board_outer.position = -CameraRig.deck_center(room)
		biome_env.set_court(room)
		camera_rig.set_room(room, false)
		camera_rig.snap_to_board(0.0)
		pixel_container.material = _wave if idx == 5 else _rest_filter
		pixel_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	return false


func finish_startup() -> void:
	if _preparing:
		_preparing = false
		pixel_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_resume_journey()
	if GameData.demo_imported and not GameData.save_failed:
		var notice := _save_warning.duplicate() as Label
		_save_warning.get_parent().add_child(notice)
		notice.name = "ImportNotice"
		notice.text = GameData.demo_import_notice()
		notice.add_theme_color_override("font_color", UITheme.MINT)
		notice.show()
		var fade := notice.create_tween()
		fade.tween_interval(3.2)
		fade.tween_property(notice, "modulate:a", 0.0, 0.32)
		fade.tween_callback(notice.queue_free)
		GameData.demo_imported = false


func _report_save_failure() -> void:
	# The HUD is hidden at the exact moment a clear is saved. Keep the
	# warning above the chart, transition or menu as well as the live puzzle.
	_save_warning.text = GameData.loc("存档写入失败，原文件已保留", "Save failed. Existing files were kept.")
	_save_warning.show()


func _sync_sampling() -> void:
	_size_board(BiomeEnvironment.limited_gpu())


func _size_board(limited: bool) -> void:
	# Keep UI and pixel scenery independent from the GPU budget of the board.
	var logical := get_viewport().get_visible_rect().size
	if logical.x < 1.0 or logical.y < 1.0:
		return
	var high := bool(GameData.prefs["graphics_high"])
	var native := Vector2(get_window().size)
	var density := minf(native.x / logical.x, native.y / logical.y)
	var budget := 3840.0 * 2160.0 if high else 1280.0 * 720.0
	if limited:
		budget = minf(budget, 1920.0 * 1080.0)
	elif high:
		# Downsample fine geometry on smaller displays. Never sacrifice
		# native pixels at higher densities to fit the supersampling cap.
		density = maxf(density, minf(density * 1.5, sqrt(3686400.0 / (logical.x * logical.y))))
	density = minf(density, sqrt(budget / (logical.x * logical.y)))
	var pixels := (logical * density).round().max(Vector2(2, 2))
	# At UHD native detail takes priority over extra multisampling.
	pixel_viewport.msaa_3d = Viewport.MSAA_4X if high and not limited and pixels.x * pixels.y <= 4200000 else Viewport.MSAA_2X
	pixel_container.size = pixels
	pixel_container.scale = logical / pixels
	# Reuse the 3D viewport's final blit. Never filter text or copy
	# the whole screen, and keep the economical route a direct blit.
	_rest_filter = _lens if high and not limited else null
	_wave.set_shader_parameter("edge_focus", _rest_filter != null)
	if pixel_container.material != _wave:
		pixel_container.material = _rest_filter


func _build_scene_tree() -> void:
	var world_layer: CanvasLayer = CanvasLayer.new()
	world_layer.name = "WorldPixelLayer"
	world_layer.layer = 0
	add_child(world_layer)
	cavern = CavernBackdrop.new()
	cavern.name = "Cavern"
	world_layer.add_child(cavern)
	cavern.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_wave.shader = TIME_WAVE
	_lens.shader = TIME_WAVE
	_lens.set_shader_parameter("edge_focus", true)
	_lens.set_shader_parameter("strength", 0.0)
	pixel_container = SubViewportContainer.new()
	pixel_container.name = "PixelViewportContainer"
	pixel_container.stretch = true
	# Smooth only the offscreen 3D pass when it is scaled to a Retina window.
	# Glyphs, the map and cave sprites keep their own pixel sampling.
	pixel_container.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	pixel_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world_layer.add_child(pixel_container)

	pixel_viewport = SubViewport.new()
	pixel_viewport.name = "PixelViewport"
	pixel_viewport.msaa_3d = Viewport.MSAA_DISABLED
	pixel_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	pixel_viewport.use_debanding = false
	pixel_viewport.handle_input_locally = false
	pixel_viewport.transparent_bg = true
	pixel_container.add_child(pixel_viewport)
	get_viewport().size_changed.connect(_sync_sampling)
	GameData.settings_changed.connect(_sync_sampling)
	_sync_sampling()

	biome_env = BiomeEnvironment.new()
	biome_env.name = "BiomeEnvironment"
	pixel_viewport.add_child(biome_env)

	turntable.name = "Turntable"
	pixel_viewport.add_child(turntable)
	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	camera_rig.view_changed.connect(func(logical: float, visual: float) -> void:
		# Only the playable cells and their stone edging share this pivot.
		var bearing := fposmod(logical, 4.0) * PI * 0.5
		turntable.rotation.y = bearing
		if lagoon:
			lagoon.set_board_bearing(bearing)
		cavern.update_turn(visual)
	)
	pixel_viewport.add_child(camera_rig)

	lagoon = IslandLagoon.new()
	lagoon.name = "Lagoon"
	pixel_viewport.add_child(lagoon)

	board_outer = BoardRenderer3D.new()
	board_outer.name = "BoardOuter"
	board_outer.layer_index = 0
	turntable.add_child(board_outer)

	board_inner = BoardRenderer3D.new()
	board_inner.name = "BoardInner"
	board_inner.layer_index = 1
	board_inner.visible = false
	turntable.add_child(board_inner)

	var canvas: CanvasLayer = CanvasLayer.new()
	canvas.name = "UILayer"
	canvas.layer = 1
	add_child(canvas)

	hud = HudOverlay.new()
	hud.name = "HudOverlay"
	hud.action_requested.connect(_handle_action)
	hud.lesson_height_changed.connect(camera_rig.set_lesson_height)
	canvas.add_child(hud)
	_touch.tap.connect(_click_board_at)
	_touch.step.connect(_handle_action)
	_touch.zoom.connect(camera_rig.adjust_zoom)
	_touch.look.connect(func(delta: Vector2) -> void:
		if not camera_rig._is_peeking_mouse:
			camera_rig.set_mouse_peek_active(true)
		camera_rig.add_mouse_peek(delta)
	)
	_touch.release_view.connect(camera_rig.set_mouse_peek_active.bind(false))
	_touch.recenter.connect(camera_rig.recenter)
	camera_rig.heading_changed.connect(func(offset: int) -> void:
		hud.camera_offset = offset
		if not state.is_empty():
			hud.update_hud(level_idx, state, continuous_turn, _demo_active)
			_active_board().set_hover_cell(-999)
	)

	title_screen = TitleScreen.new()
	title_screen.name = "TitleScreen"
	canvas.add_child(title_screen)
	title_screen.action_requested.connect(_quay_action)

	picker = LevelPickerUI.new()
	picker.name = "LevelPickerUI"
	picker.level_selected.connect(func(stop: int) -> void:
		if GameData.is_valid_level(stop):
			_request_level(stop)
		elif GameData.is_valid_stop(stop):
			_request_level(GameData.voyage_ids[stop - GameData.levels.size()], true)
	)
	picker.closed.connect(_close_chart)
	picker.location_changed.connect(_remember_chart)
	# A direction held while choosing a harbour must not walk past its lamp.
	picker.island_confirmed.connect(_release_held_inputs)
	picker.voyage_started.connect(_release_held_inputs)
	picker.voyage_finished.connect(_release_held_inputs)
	picker.island_previewed.connect(func(isl_id: int) -> void:
		isl_id = GameData.style_for(isl_id)
		biome_env.apply_island(isl_id)
		cavern.apply_island(isl_id, isl_id * GameData.PER_ISLAND)
		AudioManager.set_island_bgm(isl_id)
	)
	canvas.add_child(picker)

	modals = ModalManager.new()
	modals.name = "ModalManager"
	modals.action_triggered.connect(_handle_action)
	modals.slot_requested.connect(_choose_slot)
	canvas.add_child(modals)
	modals.visibility_changed.connect(_pause_changed)

	transition = StageTransition.new()
	transition.name = "StageTransition"
	canvas.add_child(transition)
	story = Story.new()
	story.name = "KeeperStory"
	canvas.add_child(story)
	transition.paint_shore = story.paint_shore
	story.quay_covered.connect(title_screen.dismiss)
	story.finished.connect(_story_finished)
	_save_warning.name = "SaveWarning"
	_save_warning.hide()
	_save_warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_save_warning.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_save_warning.add_theme_font_override("font", UITheme.get_font())
	_save_warning.add_theme_font_size_override("font_size", 20)
	_save_warning.add_theme_color_override("font_color", Color("#ffce91"))
	_save_warning.add_theme_color_override("font_outline_color", Color("#05122c"))
	_save_warning.add_theme_constant_override("outline_size", 5)
	canvas.add_child(_save_warning)
	_save_warning.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_save_warning.offset_top = 58
	_save_warning.offset_bottom = 90
	GameData.language_changed.connect(func(_lang: String) -> void:
		if GameData.save_failed:
			_report_save_failure()
	)
	if GameData.save_failed:
		_report_save_failure()
	# The viewport can update hover/tooltip state before _input runs.
	# Block pointer hit-testing independently of focus and keyboard input.
	if not OS.has_feature("mobile"):
		for panel: Control in [hud, title_screen, picker, modals, transition, story]:
			panel.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED


func _story_finished(ending: bool) -> void:
	_release_held_inputs()
	_story_input_delay = 0.0
	var key := story.story_key()
	GameData.mark_story_seen(key)
	if key.begins_with("island_"):
		# The chart and any suspended puzzle remain exactly where they were.
		return
	if ending:
		if is_win:
			_can_map_undo = true
			picker.open_after_clear(level_idx, _new_lantern)
			_remember_chart()
		else:
			_resume_journey()
	else:
		_open_chart(0, true)
		picker.introduce_archipelago()


func _restore_board_view() -> void:
	var island := GameData.board_style(level_idx, level_idx == GameData.moon_idx)
	biome_env.apply_island(island)
	cavern.apply_island(island, level_idx)
	AudioManager.set_island_bgm(island)
	hud.modulate.a = 1.0
	hud.visible = true


func _request_level(idx: int, far: bool = false) -> void:
	if not GameData.can_play(idx, far) or transition.visible or story.visible:
		return
	if _begin_landfall():
		return
	_release_held_inputs()
	camera_rig.reset_peek()
	transition.introduce(idx, far)


func _advance_transition(delta: float) -> void:
	match transition.advance(delta):
		StageTransition.Event.LOAD_BOARD:
			_load_level(transition.index, false, GameData.change_board(transition.index, transition.far_side))
			camera_rig.menu_open = false
		StageTransition.Event.OPEN_MAP:
			camera_rig.celebrating = false
			hud.visible = false
			hud.modulate.a = 1.0
			camera_rig.menu_open = true
			if _returning_boat:
				_returning_boat = false
				transition.cancel()
				story.begin(true)
			else:
				_can_map_undo = true
				picker.open_after_clear(level_idx, _new_lantern)
				_remember_chart()
		StageTransition.Event.FINISHED:
			_release_held_inputs()
	if transition.phase == StageTransition.Phase.CLEAR and not transition.changed:
		hud.modulate.a = 1.0 - smoothstep(0.0, 0.19, transition.elapsed)
		lagoon.light_beacons(1.0 if GameData.prefs.reduced else clampf(transition.elapsed / 0.78, 0.0, 1.0))


func _can_resume() -> bool:
	return not is_win and GameData.prefs.session.get("level", -1) == level_idx and GameData.can_play(level_idx, level_idx == GameData.moon_idx)


func _close_chart() -> void:
	if not picker.visible or transition.visible or not _can_resume():
		return
	_release_held_inputs()
	_chart_delay = 0.0
	GameData.prefs.session.erase("chart")
	picker.close_picker()
	if state.is_empty():
		start_level(level_idx, true)
	else:
		_restore_board_view()
		GameData.save_progress()


func _remember_chart() -> void:
	if _opening_chart or not picker.visible:
		return
	# Never promote the lamp under the cat to the saved puzzle. Legacy
	# progression treats the saved puzzle as unlocked, even on a branch.
	GameData.prefs.started = true
	GameData.prefs.session.erase("arrival")
	GameData.prefs.session["chart"] = picker.snapshot()
	_chart_delay = 0.22
	_landfall = picker.island_id if picker.is_zoomed() and GameData.island_story_due(picker.island_id) else -1


# Both a manual landing and an automatic voyage save a local chart. Wait
# for the camera to settle so that a preview or a passing port never plays.
func _begin_landfall() -> bool:
	if _landfall < 0 or not picker.visible or not picker.is_zoomed() or picker.island_id != _landfall \
			or picker.sailing() or picker.island_canvas.first_flight or picker.island_canvas.zoom_progress < 1.0 \
			or story.visible or transition.visible or modals.is_open():
		return false
	var id := _landfall
	_landfall = -1
	if not GameData.island_story_due(id):
		return false
	_release_held_inputs()
	# Saving before playback makes the unread landfall resumable on quit.
	# Acknowledgement alone sets its bit, even when the player skips.
	_chart_delay = 0.0
	GameData.save_progress()
	_story_input_delay = 0.2
	story.begin_island(id)
	return true


func _open_chart(idx: int, zoom: bool, position: Dictionary = {}) -> void:
	_can_map_undo = false
	_release_held_inputs()
	hud.visible = false
	camera_rig.reset_peek()
	camera_rig.menu_open = true
	_opening_chart = true
	var stop := GameData.chart_index(idx, position.is_empty() and idx == GameData.moon_idx)
	picker.open_for_level(stop, zoom, not _can_resume())
	if not position.is_empty():
		picker.restore_position(position)
	_opening_chart = false
	picker.island_previewed.emit(picker.island_id)
	_remember_chart()


func _resume_journey() -> void:
	_before_restart = {}
	_can_map_undo = false
	_landfall = -1
	_story_input_delay = 0.0
	story.hide()
	_chart_delay = 0.0
	_end_wave()
	_release_held_inputs()
	_stop_demo(false)
	_clear_animations()
	state = {}
	history.clear()
	is_win = false
	continuous_turn = 0.0
	_returning_boat = false
	transition.cancel()
	camera_rig.celebrating = false
	camera_rig.reset_peek()
	camera_rig.menu_open = true
	hud.visible = false
	pixel_container.visible = false
	picker.close_picker()
	title_screen.dismiss()
	modals.close_modal()
	GameData.restore_side()
	level_idx = GameData.resume_level()
	var spot := GameData.saved_chart(GameData.prefs)
	if GameData.ending_pending():
		AudioManager.set_island_bgm(GameData.island_for(level_idx))
		story.begin(true)
	elif not spot.is_empty():
		_open_chart(int(spot.level), spot.zoom, spot)
	elif GameData.is_new_journey():
		if GameData.story_seen("prologue") or GameData.developer_mode:
			_open_chart(0, true)
		else:
			AudioManager.set_title_bgm()
			title_screen.present()
	else:
		var saved := clampi(int(GameData.prefs.level), 0, GameData.levels.size() - 1)
		if not GameData.can_play(saved, saved == GameData.moon_idx):
			_open_chart(saved, GameData.is_island_unlocked(GameData.island_for(saved)))
			picker.island_canvas.indicate_lock()
		elif not GameData.prefs.session.has("level") and GameData.is_cleared(saved):
			_open_chart(saved, true)
		else:
			start_level(level_idx, true)


func _quay_action(action: String) -> void:
	if action != "prologue" or not title_screen.active or modals.is_open() or story.visible:
		return
	_release_held_inputs()
	# Hold the final pose behind the illustrated sea until it covers the bridge.
	story.begin_from_quay(title_screen.bow_light_uv(), title_screen.harbour_time(), title_screen.moon_uv())


func _pause_changed() -> void:
	_release_held_inputs()
	# Keep the scene in the veil, without a second layer of text behind
	# the last menu items. Leave lesson state and layout intact.
	hud.modulate.a = 0.0 if modals.visible else 1.0
	if title_screen.active:
		title_screen.freeze(modals.visible)


func _open_menu(page: String) -> void:
	_release_held_inputs()
	modals.context = "quay" if title_screen.active else ("map" if picker.visible else "level")
	modals.can_resume = picker.visible and _can_resume()
	if page == "clue":
		modals.rescue_steps = _rescue_steps()
		if modals.rescue_steps > 0:
			_fork_delay = 0.0
			_offered_fork = history.size() - modals.rescue_steps
	modals.open_modal(page, picker.selected_level if picker.visible else level_idx)


func _rescue_steps() -> int:
	if is_win or _demo_active or modals.context != "level" or history.is_empty():
		return 0
	return GameData.rescue_distance(level_idx, history)


# Only the height lesson gently surfaces the existing manual rewind. A
# short or absent shadow alone is never evidence that the path is lost.
func _arm_fork_notice() -> void:
	_fork_delay = 0.0
	if history.size() <= _offered_fork:
		_offered_fork = -1
	if board_outer.teach_reach and not history.is_empty() and _offered_fork < 0 and not _demo_active:
		_fork_delay = 4.0


func _check_fork_notice(delta: float) -> void:
	if hud.lbl_notice.visible or _undo_holding:
		return
	_fork_delay = maxf(0.0, _fork_delay - delta)
	if _fork_delay > 0.0:
		return
	var distance := GameData.rescue_distance(level_idx, history)
	if distance <= 0:
		return
	_offered_fork = history.size() - distance
	var menu := GameData.loc("暂停", "Pause") if InputGlyphs.using_touch else InputGlyphs.glyph("menu")
	var clue := GameData.loc("本关线索", "Puzzle clue")
	var rescue := GameData.loc("回到分岔处（撤销 %d 步）", "Rewind to the fork  ·  -%d") % distance
	hud.show_notice("  →  ".join([menu, clue, rescue]), 6.0)


func _rewind_to_fork() -> void:
	if modals.current_modal != "clue" or modals.rescue_steps <= 0 or modals.rescue_steps != _rescue_steps():
		return
	var keep := history.size() - modals.rescue_steps
	var prior := history[keep].duplicate()
	prior.erase("_command")
	# Also safe during a pending move. The scene rebuild cancels the queued
	# effects and saves just the prefix, without replaying intermediate wins.
	_load_level(level_idx, false, {"state": prior, "turn": prior.view, "history": history.slice(0, keep)})
	_start_wave(true)
	AudioManager.play_sfx("rewind")


func _choose_slot(slot: int, fresh: bool) -> void:
	if transition.visible or story.visible or GameData.developer_mode:
		return
	if slot < 0 or slot >= GameData.Store.SLOT_COUNT:
		return
	var occupied: bool = GameData.slot_summaries()[slot].used
	var expected := ("overwrite" if occupied else "new_game") if fresh else "load_game"
	if modals.current_modal != expected or (not fresh and not occupied):
		return
	# Pausing alone must not settle the last wave or grant a win. Only
	# commit a pending action once the player really leaves this slot.
	if _busy and not picker.visible:
		_save_before_quit()
	if not GameData.switch_slot(slot, fresh):
		modals.slot_failed()
		return
	_resume_journey()


func _enter_game() -> void:
	_chart_delay = 0.0
	title_screen.dismiss()
	if not pixel_container.visible:
		camera_rig._recede = 0.0 if GameData.prefs["reduced"] else 1.0
	pixel_container.visible = true
	camera_rig.menu_open = false
	hud.visible = true


# Direct loads are for retries and restoring a saved position. Entering a
# puzzle from the map or a new game goes through _request_level first.
func start_level(idx: int, continuing: bool = false) -> void:
	if not GameData.can_play(idx, idx == GameData.moon_idx):
		return
	transition.cancel()
	_load_level(idx, continuing)


func _build_layout(initial: Dictionary, idx: int, island: int) -> void:
	# Rewinds, retries and slot changes on the same board only need a fresh
	# pose. Always start from the uncollapsed terrain, even after a blast.
	if idx != _built_level:
		board_outer.rebuild_for_level(initial, island)
		board_inner.rebuild_for_level(initial, island)
		hud.setup_pip_level(initial, island)
		_built_level = idx
	elif initial.worlds.size() > 1:
		board_inner.sync_state(initial, {}, 1.0, false)
		hud.pip_board.sync_state(initial, {}, 1.0, false)
	board_outer.visible = true
	board_inner.visible = false


func _load_level(idx: int, continuing: bool, restored: Dictionary = {}) -> void:
	if not GameData.is_valid_level(idx):
		return
	_before_restart = {}
	_can_map_undo = false
	_landfall = -1
	_story_input_delay = 0.0
	_end_wave()
	_returning_boat = false
	story.hide()
	hud.modulate.a = 1.0
	_enter_game()
	_release_held_inputs()
	level_idx = idx
	_stop_demo(false)
	_clear_animations()
	modals.close_modal()
	picker.close_picker()
	hud.visible = true
	hud.clear_notice()

	var lv: Dictionary = GameData.play_board(level_idx)
	var far := GameData.moon_idx == idx
	var tile := idx + GameData.levels.size() if far else idx
	if continuing:
		restored = GameData.restore_session(level_idx)
	var expired: bool = restored.is_empty() and continuing and GameData.prefs.session.has("level")
	# Build geometry from the untouched island. Otherwise a collapsed tile has
	# no raised plinth or blast emitter left when the player undoes after load.
	var initial: Dictionary = PuzzleEngine.initial(lv)
	if restored.is_empty():
		state = initial
		history.clear()
		continuous_turn = 0.0
	else:
		state = restored["state"]
		history.assign(restored["history"])
		continuous_turn = float(restored["turn"])
	is_win = false
	_active_layer_visual = 0

	var island_id: int = GameData.board_style(level_idx, far)
	biome_env.apply_island(island_id)
	cavern.apply_island(island_id, level_idx)
	AudioManager.set_island_bgm(island_id)

	lagoon.configure(initial["worlds"][0], island_id, tile,
			initial["worlds"][1] if initial["worlds"].size() > 1 else {})
	board_outer.teach_shadow = lv.get("teach", false) and lv.get("teach_shadow", false)
	board_outer.teach_reach = lv.get("teach_reach", false)
	_offered_fork = -1
	_arm_fork_notice()
	_build_layout(initial, tile, island_id)

	var m0: Dictionary = initial["worlds"][0]
	board_outer.position = -CameraRig.deck_center(m0)
	biome_env.set_court(m0)
	camera_rig.set_room(m0, false)
	if board_outer.nested_board != null:
		camera_rig.set_courtyard(state["worlds"][1])
	_sync_boards(state)
	camera_rig.snap_to_board(continuous_turn)
	hud.camera_offset = 0
	hud.begin_lesson(level_idx)
	hud.update_hud(level_idx, state, continuous_turn, false)
	GameData.save_session(level_idx, history)
	if GameData.save_failed:
		_report_save_failure()
	elif restored.get("truncated", false):
		hud.show_notice(GameData.loc("本关已更新，已回到最近可用的一步", "This puzzle has changed. Back to the last valid move."), 3.0)
	elif expired:
		hud.show_notice(GameData.loc("本关已更新，从起点开始", "This puzzle changed. Restarting from the beginning."), 3.0)
	elif GameData.steam.offline_notice:
		GameData.steam.offline_notice = false
		hud.show_notice(GameData.loc("Steam 未连接，正在使用本地存档", "Steam unavailable. Playing on the local profile."), 4.0)
	elif GameData.store.recovered:
		GameData.store.recovered = false
		hud.show_notice(GameData.loc("已从备份恢复进度", "Progress restored from backup."), 3.0)


func _clear_animations() -> void:
	_phases.clear()
	_cur_phase = {}
	_phase_elapsed = 0.0
	_busy = false
	_input_queue.clear()
	_walk_route = ""
	camera_rig.dive_amount = 0.0
	board_outer.reset_passage()
	board_outer.clear_quench_tails()
	board_inner.clear_quench_tails()
	hud.pip_board.clear_quench_tails()


func _active_board() -> BoardRenderer3D:
	return board_inner if int(state["layer"]) == 1 else board_outer


func _sync_boards(render_state: Dictionary, anim_info: Dictionary = {}, anim_t: float = 1.0) -> void:
	if anim_info.is_empty() or anim_info.get("type") == "pulse":
		lagoon.show_fires(PuzzleEngine.remaining(render_state))
	lagoon.show_imprint(not render_state.worlds[0].trace.is_empty())
	# One animation clock drives the turntable, cast beams and restored
	# flames. The camera must not finish a tick behind the pieces on undo.
	if anim_info.get("type") == "orbit":
		var spin := float(anim_info.spin)
		var start := continuous_turn if anim_info.has("undo_fires") else continuous_turn - spin
		var shown := continuous_turn if GameData.prefs.reduced else start + spin * smoothstep(0.0, 1.0, anim_t)
		camera_rig.set_logical_turn(shown)
	var cur_layer: int = int(render_state["layer"])
	var crossing: bool = anim_info.get("type", "") in ["enter", "leave"] and not GameData.prefs["reduced"]
	# Frame the real miniature instead of inventing a move out of the case.
	var exterior: bool = cur_layer == 1 and (is_win or anim_info.get("exterior", false))
	var pulling: bool = anim_info.get("type") == "pullback" and not GameData.prefs.reduced
	hud.pip_reveal = 0.0 if exterior else 1.0
	if crossing or exterior:
		cur_layer = 0
	if not (crossing or pulling):
		if camera_rig.dive_amount > 0.0 and cur_layer == 1:
			board_inner._bud_node.match_pose(board_outer._bud_node)
		board_outer.reset_passage()
		lagoon.set_aperture(Vector3.ZERO, 1.0)
		camera_rig.dive_amount = 0.0
	var handoff := cur_layer != _active_layer_visual
	if handoff:
		biome_env.set_inside(cur_layer == 1)
		if exterior:
			board_outer.nested_board._bud_node.match_pose(board_inner._bud_node)
		elif crossing:
			board_outer._bud_node.match_pose(board_inner._bud_node)
		camera_rig.set_room(render_state["worlds"][cur_layer], cur_layer == 1)
	_active_layer_visual = cur_layer
	lagoon.visible = (cur_layer == 0)
	lagoon.set_inner_room(cur_layer == 1)
	board_outer.visible = (cur_layer == 0)
	board_inner.visible = (cur_layer == 1)
	if cur_layer == 0:
		board_outer.sync_state(render_state, anim_info, anim_t, is_win)
		if crossing or pulling:
			var enter: bool = anim_info["type"] == "enter"
			var outside: Dictionary = anim_info["before"] if enter else render_state
			var inside: Dictionary = render_state if enter or pulling else anim_info["before"]
			var progress := anim_t if enter else 1.0 - anim_t
			var nested := board_outer.nested_board
			var travel: Dictionary
			if pulling:
				progress = 1.0 - clampf(anim_t / 0.85, 0.0, 1.0)
				travel = board_outer.frame_courtyard(inside, progress)
			else:
				travel = board_outer.cross_threshold(outside, inside, progress, anim_info)
			camera_rig.approach_start = board_outer.to_global(travel.start)
			camera_rig.approach_end = board_outer.to_global(travel.end)
			camera_rig.approach_foot = board_outer.to_global(travel.foot)
			camera_rig.courtyard_origin = nested.global_position
			camera_rig.courtyard_scale = nested.scale.x
			camera_rig.dive_amount = travel.focus
			lagoon.set_aperture(board_outer._gold_node.global_position, travel.extent, nested.global_transform)
			hud.pip_reveal = smoothstep(0.65, 1.0, progress)
			hud.sync_pip(inside, continuous_turn)
	else:
		board_inner.sync_state(render_state, anim_info, anim_t, is_win)
		if anim_info.has("frame") or anim_info.get("type", "") in ["drive", "warp", "orbit"] \
				or render_state.worlds[0].echo >= 0:
			hud.sync_pip(render_state, camera_rig.current_turn, anim_info, anim_t)
	if (handoff or exterior) and not (crossing or pulling):
		hud.sync_pip(render_state, continuous_turn)
	if crossing or pulling or handoff:
		camera_rig._apply_transform()


# ==============================================================================
# GAMEPLAY EXECUTION & MULTI-PHASE ANIMATION SEQUENCER
# ==============================================================================
func execute_world_key(world_key: String, fast_walk: bool = false) -> void:
	if _busy or is_win:
		return
	var before: Dictionary = state
	var op: Dictionary = PuzzleEngine.command_for(before, world_key)
	if op.has("error"):
		_stop_walk_repeat()
		_input_queue.clear()
		_walk_route = ""
		_active_board().react("deny")
		AudioManager.play_sfx("deny")
		if op.get("show_notice", true):
			hud.show_notice(GameData.translate_msg(String(op["error"])), 2.1)
		return

	# A deliberate new move ends the window for undoing a restart.
	if not _demo_active:
		_before_restart = {}
	if op.has("auto") or world_key in ["Q", "E"]:
		_stop_walk_repeat()
	var checkpoint := before.duplicate()
	checkpoint["_command"] = world_key
	history.append(checkpoint)
	_arm_fork_notice()
	_busy = true
	hud.clear_notice()

	var speed: float = float(GameData.prefs["anim_speed"])
	var reduced: bool = bool(GameData.prefs["reduced"])
	var arrived: Dictionary = op.get("arrived", op["state"])
	var first_state: Dictionary = op["warp"]["transit"] if op.has("warp") else arrived
	var op_type: String = String(op["type"])
	var cross: bool = (op_type == "enter" or op_type == "leave")

	var base_dur: float = 0.17
	match op_type:
		"walk": base_dur = 0.095 if fast_walk else 0.135
		"orbit": base_dur = CameraRig.ROTATE_SECONDS
		"drive": base_dur = 0.27
		"enter", "leave": base_dur = 0.48
		"blast": base_dur = 0.64
		_: base_dur = 0.185

	# A climb needs time to plant the forepaws. On a drop keep a shorter
	# landing beat. A warp uses the entrance tile, not the remote exit.
	if op_type in ["walk", "push", "slide"] and before.layer == first_state.layer:
		var origin: Dictionary = before.worlds[before.layer]
		var landing: Dictionary = first_state.worlds[first_state.layer]
		if origin.p >= 0 and landing.p >= 0:
			var rise: int = landing.z[landing.p] - origin.z[origin.p]
			if rise != 0:
				base_dur = maxf(base_dur, 0.255 if rise > 0 else 0.225)
	if op.has("echo"):
		base_dur = maxf(base_dur, 0.32 if op.echo.via != op.echo.to else 0.17)
	var max_glide: int = 0
	for mv_v in op.get("moves", []):
		max_glide = maxi(max_glide, int((mv_v as Dictionary).get("glide", 0)))
	if max_glide > 0:
		base_dur += float(max_glide) * 0.068

	var sfx: String = ""
	if op_type == "walk":
		sfx = "step"
	elif cross:
		sfx = "pick"
	elif bool(op.get("scoop", false)):
		sfx = "skill"
	elif op_type != "orbit" and op_type != "blast":
		sfx = "tap"

	_phases.append({
		"type": op_type,
		"dur": (0.04 if reduced else base_dur / speed),
		"state": first_state,
		"before": before,
		"op": op,
		"sfx": sfx
	})

	if op.has("warp"):
		_phases.append({
			"type": "warp",
			"dur": (0.04 if reduced else 0.36 / speed),
			"state": arrived,
			"before": first_state,
			"op": op["warp"],
			"sfx": "skill"
		})

	var solved_inside: bool = op.state.layer == 1 and PuzzleEngine.remaining(op.state) == 0
	var exterior := false
	if op.has("auto"):
		var auto_d: Dictionary = op["auto"]
		var temp_st: Dictionary = arrived
		var wave_n: int = 0
		for frame_v in auto_d["frames"]:
			var fr: Dictionary = frame_v
			# A fire ray meeting a held water shadow returns along that
			# same ray. Keep this visual event out of the solver and history.
			for hit: Dictionary in fr.waves:
				if hit.get("special") == "memory" and hit.from != hit.to:
					fr = fr.duplicate(true)
					for contact: Dictionary in fr.waves:
						if contact.get("special") == "memory" and contact.from != contact.to:
							contact.meet = contact.from
					break
			# Hold the first exterior wave until it fills the screen. This
			# shows the live contact and chain, not an already empty island.
			if solved_inside and not exterior and fr.layer == 0:
				_queue_pullback(temp_st)
				exterior = true
			var contact_time := 0.0
			var shared_stone := false
			var show_landing: bool = false
			var first_pour := false
			for wv: Dictionary in fr["waves"]:
				if wv.get("shadow", false):
					var travel := 0.56 if wv.get("via") != null else 0.42
					if wv.get("meet") != null:
						shared_stone = true
						travel = 1.85 if level_idx < GameData.PER_ISLAND and not GameData.is_cleared(level_idx) else 1.40
					# In the first shadow lessons let the player see the
					# receiving square before the connected fires go out.
					if board_outer.teach_shadow and not reduced and not GameData.is_cleared(level_idx) \
							and ShadowFlow.is_water_landing(wv, temp_st.worlds[fr.layer]):
						show_landing = true
						travel = 0.90
					contact_time = maxf(contact_time, travel)
				elif wv.get("mirror", false):
					contact_time = maxf(contact_time, 0.36)
				elif not reduced and ShadowFlow.is_neighbor(wv, temp_st.worlds[fr.layer]):
					first_pour = level_idx == 0 and not GameData.is_cleared(0)
					contact_time = maxf(contact_time, 0.36 if first_pour else 0.21)
			if contact_time > 0.0:
				_phases.append({
					"type": "link",
					"dur": ((0.40 if shared_stone else 0.05) if reduced else contact_time / speed),
					"state": temp_st,
					"before": arrived,
					"op": {"type": "link", "frame": fr, "exterior": exterior, "show_landing": show_landing, "first_pour": first_pour},
					"sfx": ""
				})
			var after_st: Dictionary = PuzzleEngine.copy_state(temp_st)
			for ch_v in fr["changes"]:
				var ch: Dictionary = ch_v
				var room: Dictionary = after_st["worlds"][int(ch["layer"])]
				room["c"][int(ch["i"])] = int(ch["after"])
				if int(ch["after"]) == -1:
					room["dye"][int(ch["i"])] = true
			wave_n += 1
			_phases.append({
				"type": "pulse",
				"dur": (0.06 if reduced else (0.39 if first_pour else maxf(0.18, 0.29 - float(wave_n) * 0.016)) / speed),
				"state": temp_st,
				"after": after_st,
				"before": arrived,
				"op": {"type": "pulse", "frame": fr, "exterior": exterior},
				"sfx": "skill" if wave_n == 1 else "",
				"wave_note": wave_n
			})
			temp_st = after_st

	# Entirely indoor solutions keep the last flame in close-up first.
	if solved_inside and not exterior:
		_queue_pullback(op.state)
	_phases.append({"commit": op["state"], "action": op})
	_advance_phase()


func _queue_pullback(snapshot: Dictionary) -> void:
	_phases.append({
		"type": "pullback",
		"dur": 0.19 if GameData.prefs.reduced else 0.68 / float(GameData.prefs.anim_speed),
		"state": snapshot,
		"before": snapshot,
		"op": {"exterior": true}
	})


# The first half of a lesson's water ripple stays visible even during
# a held move. Undo and restart always bypass this input buffer.
const LANDING_HOLD: float = 0.54


# The engine has already resolved every contact. On the next input, leave
# the last few frames of the reaction to the renderer and use the settled
# board for movement, hit testing and undo. Victory keeps its final flourish.
func _release_cascade() -> bool:
	if _demo_active or _cur_phase.get("type", "") not in ["pulse", "link"] or _phases.is_empty():
		return false
	# Buffer the next move through the first projection lessons. Otherwise a
	# held direction can skip the entire explanation before its first frame.
	if _cur_phase.op.get("first_pour", false):
		return false
	if _cur_phase.op.get("show_landing", false):
		if _phase_elapsed < float(_cur_phase.dur) * LANDING_HOLD:
			return false
	elif level_idx < GameData.PER_ISLAND and _cur_phase.type == "link" and not GameData.is_cleared(level_idx) and not GameData.prefs.reduced:
		for wave: Dictionary in _cur_phase.op.frame.waves:
			if wave.get("meet") != null:
				return false
	var resolved: Dictionary = _phases.back().get("commit", {})
	if resolved.is_empty() or PuzzleEngine.remaining(resolved) == 0:
		return false
	var board: BoardRenderer3D = board_inner if int(resolved["layer"]) == 1 else board_outer
	board.finish_quenching(resolved)
	_persist_action(_phases.back())
	_phases.clear()
	_cur_phase = {}
	_busy = false
	state = resolved
	_sync_boards(state)
	hud.update_hud(level_idx, state, continuous_turn, false)
	return true


# Called only for forward commands that reach their settled state. Undo has
# its own synchronous save, even while its reverse animation is playing.
func _persist_action(phase: Dictionary) -> void:
	if _demo_active or not phase.has("action"):
		return
	GameData.observe_action(phase["action"])
	if PuzzleEngine.remaining(phase["commit"]) > 0:
		GameData.save_session(level_idx, history)


func _advance_phase() -> void:
	if _phases.is_empty():
		_busy = false
		_cur_phase = {}
		return
	var nxt: Dictionary = _phases.pop_front()
	if nxt.has("commit"):
		_cur_phase = {}
		_busy = false
		state = nxt["commit"]
		_persist_action(nxt)
		if PuzzleEngine.remaining(state) == 0:
			_on_level_won()
			return
		_sync_boards(state, {}, 1.0)
		hud.update_hud(level_idx, state, continuous_turn, _demo_active)
		if _demo_active:
			_demo_timer = 0.26
			return
		if not _input_queue.is_empty():
			var qk: String = _input_queue.pop_front()
			_handle_action(qk)
		return

	_cur_phase = nxt
	_phase_elapsed = 0.0
	var p_type: String = String(nxt["type"])
	var sfx: String = String(nxt.get("sfx", ""))
	if not sfx.is_empty():
		AudioManager.play_sfx(sfx)

	if nxt.get("reverse", false):
		_sync_boards(nxt["state"], _merge_anim_dict(nxt), nxt.get("start_fraction", 1.0))
		return
	if p_type == "orbit":
		var spin: int = int(nxt["op"]["spin"])
		continuous_turn += float(spin)
		_active_board().react("turn")
	elif p_type == "warp":
		_active_board().react("warp")
	elif p_type == "blast":
		nxt["crumbled"] = false

	_sync_boards(nxt["state"], _merge_anim_dict(nxt), 0.0)
	if not _input_queue.is_empty() and _release_cascade():
		_handle_action(_input_queue.pop_front())


func _merge_anim_dict(ph: Dictionary) -> Dictionary:
	var d: Dictionary = (ph.get("op", {}) as Dictionary).duplicate()
	d["type"] = ph["type"]
	d["before"] = ph.get("before", state)
	return d


func _on_level_won() -> void:
	is_win = true
	_sync_boards(state)
	hud.update_hud(level_idx, state, continuous_turn, _demo_active)
	_walk_route = ""
	_input_queue.clear()
	AudioManager.play_sfx("win")
	if _demo_active:
		_demo_timer = 1.25
		return
	_new_lantern = not GameData.is_cleared(GameData.chart_index(level_idx, level_idx == GameData.moon_idx))
	var win_rec: Dictionary = GameData.record_win(level_idx, int(state["steps"]))
	_release_held_inputs()
	camera_rig.celebrating = true
	_returning_boat = level_idx == GameData.levels.size() - 1 and GameData.ending_pending()
	transition.celebrate(level_idx, win_rec.homecoming, _new_lantern and not GameData.developer_mode)


# Only restart has a spatial effect. Undo fades the entire board evenly.
func _start_wave(backwards: bool) -> void:
	if GameData.prefs.reduced:
		_end_wave()
		return
	if not backwards:
		var room: Dictionary = state.worlds[state.layer]
		var cell: int = room.b if room.b >= 0 else room.gold
		var focus := Vector2(0.5, 0.5)
		if cell >= 0:
			var board := _active_board()
			var point := board.to_global(board.cell_to_local(room, cell) + Vector3.UP * 0.48)
			focus = camera_rig.camera.unproject_position(point) / Vector2(pixel_viewport.size)
		_wave.set_shader_parameter("focus_uv", focus.clamp(Vector2.ZERO, Vector2.ONE))
	# Keep the current desaturation across repeated Z presses.
	_wave_carry = _wave_strength() if _wave_phase < 1.0 and _rewinding and backwards else 0.0
	_rewinding = backwards
	_wave_phase = 0.0
	_wave.set_shader_parameter("rewind", backwards)
	pixel_container.material = _wave
	_tick_wave(0.0)


func _wave_strength() -> float:
	var attack := lerpf(_wave_carry, 1.0, smoothstep(0.0, 0.11, _wave_phase))
	return attack * (1.0 - smoothstep(0.44 if _rewinding else 0.57, 1.0, _wave_phase))


func _tick_wave(delta: float) -> void:
	_wave_phase += delta / (0.34 if _rewinding else 0.40)
	if _wave_phase >= 1.0 or GameData.prefs.reduced or title_screen.active or picker.visible or modals.is_open() or story.visible or transition.visible:
		_end_wave()
		return
	_wave.set_shader_parameter("phase", _wave_phase)
	_wave.set_shader_parameter("strength", _wave_strength())


func _end_wave() -> void:
	_wave_phase = 1.0
	if pixel_container.material == _wave:
		pixel_container.material = _rest_filter


func _restart_level() -> void:
	# The last input already won but its water is still travelling. Do not
	# let an adjacent R/X erase that win before record_win runs. Z still
	# rewinds it, and replay is available as soon as the clear card opens.
	if _busy and not _phases.is_empty() and PuzzleEngine.remaining(_phases.back().commit) == 0:
		modals.close_modal()
		_release_held_inputs()
		return
	var replaying := not history.is_empty()
	# R sits right beside E. Keep one local checkpoint until the first new
	# move, including a push still animating when the player pressed R.
	var checkpoint := _before_restart
	if replaying and not is_win:
		checkpoint = GameData.Store.checkpoint(level_idx, GameData.play_board(level_idx), history)
	transition.cancel()
	_load_level(level_idx, false)
	_before_restart = checkpoint
	if not checkpoint.is_empty():
		hud.show_notice(InputGlyphs.glyph("undo") + "  " + GameData.loc("撤销重玩", "Undo restart"), 3.5)
	if replaying:
		_start_wave(false)


func undo_move() -> void:
	if _demo_active:
		_stop_demo(true)
		return
	_stop_walk_repeat()
	if history.is_empty() and not _before_restart.is_empty():
		var previous := GameData.Store.restore(level_idx, GameData.play_board(level_idx), _before_restart)
		if not previous.is_empty():
			_load_level(level_idx, false, previous)
			_start_wave(true)
			AudioManager.play_sfx("rewind")
			return
	if history.is_empty():
		AudioManager.play_sfx("deny")
		hud.show_notice(GameData.translate_msg("还没有可以撤销的操作"), 1.6)
		return
	var was_playing := _busy
	var crossing: bool = _cur_phase.get("type", "") in ["enter", "leave", "orbit"]
	if crossing and _cur_phase.get("reverse", false):
		# A second press must not tear down a half-restored courtyard.
		_input_queue = ["undo"]
		return
	var fraction := 1.0
	if crossing:
		fraction = clampf(_phase_elapsed / float(_cur_phase.dur), 0.0, 1.0)
	if is_win:
		_can_map_undo = false
		camera_rig.celebrating = false
		lagoon.light_beacons(0.0)
		transition.cancel()
		camera_rig.menu_open = false
		hud.modulate.a = 1.0
		if picker.visible:
			picker.close_picker()
			_restore_board_view()
	_clear_animations()
	is_win = false
	hud.clear_notice()
	state = history.pop_back()
	_arm_fork_notice()
	var key := String(state.get("_command", ""))
	state.erase("_command")
	GameData.save_session(level_idx, history)
	# Use the nearest equivalent angle so crossing north never spins 270°.
	if key in ["Q", "E"]:
		continuous_turn += wrapf(float(state.view) - continuous_turn, -2.0, 2.0)


	# The puzzle returns immediately to its checkpoint. Animate the original
	# displacement backwards without trying to invert a push or a portal.
	hud.update_hud(level_idx, state, continuous_turn, false)
	var rewind: bool = (not was_playing or crossing) and not bool(GameData.prefs["reduced"]) and key in PuzzleEngine.GAME_KEYS
	if rewind:
		var op := PuzzleEngine.command_for(state, key)
		if not op.has("error"):
			var arrival: Dictionary = op.get("arrived", op["state"])
			var travel: Dictionary = op["warp"]["transit"] if op.has("warp") else arrival
			var duration := 0.29 if op.type == "blast" else 0.135
			if op.type in ["enter", "leave"]:
				duration = 0.38 * fraction / float(GameData.prefs.anim_speed)
			if op.type == "orbit":
				duration = CameraRig.ROTATE_SECONDS * fraction / float(GameData.prefs.anim_speed)
				op["undo_fires"] = op.state
			elif op.has("echo") and op.echo.via != op.echo.to:
				duration = 0.24
			_busy = true
			if op.has("warp") and not crossing:
				_phases.append({"type":"warp", "state":arrival, "before":travel, "op":op["warp"], "dur":0.11, "reverse":true})
			_phases.append({"type":op["type"], "state":travel, "before":state, "op":op, "dur":duration, "reverse":true, "start_fraction":fraction})
			_phases.append({"commit":state})
			_advance_phase()
	if not _busy:
		camera_rig.set_logical_turn(continuous_turn)
		_sync_boards(state, {}, 1.0)
	_start_wave(true)
	AudioManager.play_sfx("rewind")


# ==============================================================================
# DEVELOPER PLAYBACK
# ==============================================================================
func _developer_changed() -> void:
	# Developer mode owns a temporary profile. Leaving it must restore
	# the normal chart or board, even if a different island was tested.
	if title_screen.active:
		# Wait until the player actually dismisses pause to leave the quay.
		return
	if GameData.developer_mode:
		if picker.visible:
			_open_chart(picker.selected_level, picker.is_zoomed(), picker.snapshot())
		elif not state.is_empty():
			hud.update_hud(level_idx, state, continuous_turn, _demo_active)
		return
	_resume_journey()
	# A pending story owns the controls until it closes.
	if not story.visible:
		_open_menu("pause")


func _start_demo() -> void:
	if not GameData.developer_mode or _demo_active or is_win or title_screen.active or picker.visible:
		return
	if state.is_empty() or modals.is_open() or story.visible or transition.visible:
		return
	_release_held_inputs()
	_end_wave()
	hud.clear_notice()
	# A demonstration must never capture a half-finished animation as a turn.
	if _busy and not _phases.is_empty():
		var last: Dictionary = _phases.back()
		if last.commit.layer == 1 and PuzzleEngine.remaining(last.commit) == 0:
			return # Let the winning pullback and its exterior chain finish.
		state = last["commit"]
		_persist_action(last)
		if PuzzleEngine.remaining(state) == 0:
			_clear_animations()
			_on_level_won()
			return
	_clear_animations()
	_demo_saved_state = PuzzleEngine.copy_state(state)
	_demo_saved_history = history.duplicate()
	_demo_saved_turn = continuous_turn
	_demo_active = true
	_demo_paused = false
	hud.demo_paused = false
	_demo_keys = String(GameData.play_board(level_idx)["solution"])
	_demo_timer = 0.45
	hud.demo_input = ""

	state = PuzzleEngine.initial(GameData.play_board(level_idx))
	history.clear()
	is_win = false
	continuous_turn = 0.0
	camera_rig.set_logical_turn(0.0)
	_sync_boards(state, {}, 1.0)
	hud.update_hud(level_idx, state, continuous_turn, true)


func _stop_demo(restore_player: bool) -> void:
	if not _demo_active:
		return
	_demo_active = false
	_demo_paused = false
	hud.demo_paused = false
	_demo_keys = ""
	_clear_animations()
	if restore_player and not _demo_saved_state.is_empty():
		state = _demo_saved_state
		history = _demo_saved_history
		_demo_saved_history = []
		_demo_saved_state = {}
		continuous_turn = _demo_saved_turn
		is_win = (PuzzleEngine.remaining(state) == 0)
		camera_rig.set_logical_turn(continuous_turn)
		_sync_boards(state, {}, 1.0)
		hud.update_hud(level_idx, state, continuous_turn, false)
		hud.show_notice(GameData.translate_msg("已回到你的进度"), 2.0)


# ==============================================================================
# UNIFIED ACTION DISPATCH (Keyboard + Mouse + Gamepad + HUD + Modals)
# ==============================================================================
func _handle_action(act: String) -> void:
	if act == "rescue":
		_rewind_to_fork()
		return
	if act == "hint":
		_start_demo()
		return
	if _demo_active and act != "fullscreen":
		_stop_demo(true)
		return
	if act == "fullscreen":
		var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if mode in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN] else DisplayServer.WINDOW_MODE_FULLSCREEN)
		modals.call_deferred("refresh_fullscreen")
		return
	if act == "quit":
		_save_before_quit()
		get_tree().quit()
		return
	if act == "close":
		modals.go_back()
		return
	if act == "menu":
		if modals.is_open():
			modals.go_back()
		elif picker.visible and picker.is_zoomed():
			_can_map_undo = false
			_release_held_inputs()
			picker.go_back()
		else:
			_open_menu("pause")
		return
	if act == "levels":
		if not title_screen.active and not picker.visible and not state.is_empty():
			if _busy and not _phases.is_empty() and _phases.back().has("commit") and PuzzleEngine.remaining(_phases.back().commit) == 0:
				# A request to leave on the last frame must not bypass the
				# win event, or leave a solved board suspended under the map.
				modals.close_modal()
				_release_held_inputs()
				return
			if _busy:
				_save_before_quit()
			modals.close_modal()
			_open_chart(level_idx, true)
			if GameData.ending_pending():
				# Keep an undo checkpoint if the finale starts on leaving the board.
				GameData.save_progress()
				_resume_journey()
		return
	if act in ["world", "resume_level"] and picker.visible:
		modals.close_modal()
		_release_held_inputs()
		if act == "resume_level":
			_close_chart()
		elif picker.is_zoomed():
			_can_map_undo = false
			picker.go_back()
		else:
			_can_map_undo = false
			picker.return_to_island()
		return
	if act in ["graphics", "sound", "language", "keyboard", "gamepad", "achievements", "new_game", "load_game", "clue"]:
		_open_menu(act)
		return
	if act == "developer_enabling":
		# Include the last pending push in the normal save before copying it.
		if _busy and not GameData.developer_mode:
			_save_before_quit()
		return
	if act == "developer_changed":
		_developer_changed()
		return
	if title_screen.active or picker.visible:
		return
	if act == "reset":
		_restart_level()
		return
	if act == "undo":
		undo_move()
		return

	# Gameplay directional / orbit inputs
	if modals.is_open() or is_win:
		return
	if act in ["U", "R", "D", "L", "Q", "E"]:
		_walk_route = ""
		if _busy and not _release_cascade():
			# Preserve the order of discrete taps, including turns. Convert
			# to board space only when the preceding movement has settled.
			if _input_queue.size() < 2:
				_input_queue.append(act)
			return
		var world_k: String = PuzzleEngine.screen_to_world_key(state, act, true, camera_rig.camera_offset)
		execute_world_key(world_k)


# ==============================================================================
# INPUT HANDLING: KEYBOARD + TOUCH + FULL GAMEPAD
# ==============================================================================
func _stop_walk_repeat() -> void:
	_walk_key = 0
	_walk_pad = -1
	_walk_dir = Vector2i.ZERO
	if not _gp_dir_held.is_empty():
		_gp_dir_timer = INF


func _release_held_inputs(wait_for_center: bool = true) -> void:
	_stop_walk_repeat()
	# Finish the current step, but don't replay buffered movement when a
	# menu closes, the window regains focus or the controller disconnects.
	_walk_route = ""
	_input_queue.clear()
	_touch.cancel()
	if camera_rig and camera_rig._is_peeking_mouse:
		camera_rig.reset_peek()
	_undo_holding = false
	_undo_hold_timer = 0.0
	_gp_dir_held = ""
	_gp_dir_timer = 0.0
	var dev: int = InputGlyphs.active_joy_id
	_stick_needs_center = wait_for_center and Input.get_connected_joypads().has(dev) and Vector2(
		Input.get_joy_axis(dev, JOY_AXIS_LEFT_X), Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y)).length() > 0.35


func _pad_disconnected() -> void:
	_release_held_inputs()
	camera_rig.reset_peek()
	if InputGlyphs.using_gamepad and not transition.visible and not story.visible and not modals.is_open() and not is_win:
		_stop_demo(true)
		_open_menu("pause")


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_release_held_inputs()
		if camera_rig:
			camera_rig.reset_peek()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST and not _preparing:
		_save_before_quit()


func _save_before_quit() -> void:
	if picker.visible:
		_remember_chart()
		_chart_delay = 0.0
		GameData.save_progress()
		return
	var first_clear := is_win and _new_lantern and not _demo_active
	# A window close can land between the push and the final water pulse.
	if _busy and not _demo_active and not _phases.is_empty() and _phases.back().has("action"):
		var last: Dictionary = _phases.back()
		_persist_action(last)
		if PuzzleEngine.remaining(last["commit"]) > 0:
			return # _persist_action saved the unfinished puzzle.
		first_clear = not GameData.is_cleared(GameData.chart_index(level_idx, level_idx == GameData.moon_idx))
		GameData.record_win(level_idx, int(last["commit"]["steps"]))
	if first_clear and not GameData.developer_mode:
		var destination := picker.chart_after_clear(GameData.chart_index(level_idx, level_idx == GameData.moon_idx))
		if not destination.is_empty():
			GameData.prefs.session["chart"] = destination
	GameData.save_progress()


func _board_accepts_pointer() -> bool:
	return not (title_screen.active or story.visible or transition.visible or picker.visible or modals.is_open() or _demo_active or is_win)


# Intercept pad input before Control's built-in ui_accept and focus traversal.
# A single press must never activate both a modal and the scene beneath it.
func _input(event: InputEvent) -> void:
	if picker.visible and picker.sailing():
		# Back keeps the current chart. Confirm finishes an automatic
		# crossing only, without opening the puzzle under the new lamp.
		get_viewport().set_input_as_handled()
		if event.is_pressed() and not event.is_echo() and not transition.visible:
			if event is InputEventKey:
				InputGlyphs.select_keyboard()
				if event.keycode in [KEY_ESCAPE, KEY_BACKSPACE, KEY_L]:
					picker.go_back()
				elif event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
					picker.confirm_selected()
				elif event.keycode == KEY_Z and is_win and _can_map_undo and not history.is_empty():
					undo_move()
			elif event is InputEventJoypadButton:
				InputGlyphs.select_pad(event.device)
				if event.button_index in [JOY_BUTTON_START, JOY_BUTTON_B, JOY_BUTTON_BACK]:
					picker.go_back()
				elif event.button_index == JOY_BUTTON_A:
					picker.confirm_selected()
		return
	# Keep emulated taps available only for the native mobile UI. Never
	# interpret a desktop wheel, drag, trackpad pinch or mouse button as a key.
	if event is InputEventMouse or event is InputEventGesture:
		if not (OS.has_feature("mobile") and event.device == InputEvent.DEVICE_ID_EMULATION):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed:
		InputGlyphs.select_keyboard()
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		InputGlyphs.select_touch()
		if _board_accepts_pointer():
			if event is InputEventScreenTouch and event.canceled:
				_touch.cancel()
				camera_rig.reset_peek()
			elif _touch.feed(event, hud.over_control(event.position)):
				get_viewport().set_input_as_handled()
				return
	if story.visible:
		get_viewport().set_input_as_handled()
		if _story_input_delay <= 0.0:
			story.accept(event)
		return
	if transition.visible:
		# Consume the entire press before a focussed map button or the
		# newly loaded puzzle can also act on it.
		get_viewport().set_input_as_handled()
		if not event.is_pressed() or event.is_echo() or (picker.visible and transition.changed):
			return
		if event is InputEventJoypadButton:
			InputGlyphs.select_pad(event.device)
		var key: Key = event.keycode if event is InputEventKey else KEY_NONE
		var pad: JoyButton = event.button_index if event is InputEventJoypadButton else JOY_BUTTON_INVALID
		if transition.phase == StageTransition.Phase.CLEAR:
			if key == KEY_Z or pad == JOY_BUTTON_B:
				undo_move()
				return
			if key == KEY_R or pad == JOY_BUTTON_X:
				_restart_level()
				return
		if key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE] or pad == JOY_BUTTON_A:
			transition.hurry()
		return
	if _demo_active:
		if event is InputEventKey or event is InputEventJoypadButton:
			get_viewport().set_input_as_handled()
			if not event.is_pressed() or event.is_echo():
				return
			var key: Key = event.keycode if event is InputEventKey else KEY_NONE
			var pad: JoyButton = event.button_index if event is InputEventJoypadButton else JOY_BUTTON_INVALID
			if key == KEY_SPACE or pad == JOY_BUTTON_A:
				_demo_paused = not _demo_paused
				hud.demo_paused = _demo_paused
				hud.update_hud(level_idx, state, continuous_turn, true)
			elif key == KEY_R or pad == JOY_BUTTON_X:
				_stop_demo(true)
				_start_demo()
			else:
				_stop_demo(true)
		return
	if modals.secret_input(event):
		get_viewport().set_input_as_handled()
		return
	# A focused Control would otherwise use the arrows for GUI traversal.
	if event is InputEventKey and modals.current_modal == "pause" and event.keycode in [KEY_LEFT, KEY_RIGHT]:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:
			modals.navigate_horizontal(-1 if event.keycode == KEY_LEFT else 1)
		return
	# Handle the labelled shortcut before the focused button treats Tab as
	# focus traversal. Subpages keep their normal focus traversal.
	if event is InputEventKey and event.keycode == KEY_TAB and modals.current_modal == "pause":
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:
			_open_menu("language")
		return
	# Consume both edges before Control sees ui_accept. Reusing the footer
	# otherwise lets key release press the still-focused button a second time.
	if modals.is_open() and event is InputEventKey and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:
			modals.confirm_focused()
		return
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	if (event is InputEventJoypadButton and event.pressed) or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.35):
		InputGlyphs.select_pad(event.device)
	get_viewport().set_input_as_handled()
	if event is InputEventJoypadButton:
		if not event.pressed and event.button_index == _walk_pad:
			_walk_pad = -1
			_walk_dir = Vector2i.ZERO
		if event.button_index == JOY_BUTTON_B:
			_undo_holding = event.pressed and not picker.visible and not modals.is_open() and not _demo_active
			_undo_hold_timer = 0.0
		if event.pressed:
			_handle_gamepad_button(event.button_index)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke: InputEventKey = event
		# Movement and rewind repeat on the game clock, never on OS echo.
		if ke.echo:
			return
		if not ke.pressed and ke.keycode == _walk_key:
			_walk_key = 0
			_walk_dir = Vector2i.ZERO
		if ke.keycode == KEY_Z:
			_undo_holding = ke.pressed and not picker.visible and not modals.is_open() and not _demo_active
			if not ke.pressed:
				_undo_hold_timer = 0.0
		if not ke.pressed:
			return
		if ke.keycode in WALK_KEYS and not modals.is_open():
			_begin_walk(WALK_KEYS[ke.keycode], ke.keycode, -1)
			return
		_handle_key_press(ke.keycode, ke.shift_pressed)


func _handle_key_press(code: Key, shift := false) -> void:
	if code == KEY_F:
		_handle_action("fullscreen")
		return
	if code == KEY_ESCAPE:
		_handle_action("menu")
		return

	if not modals.is_open() or modals.current_modal == "pause":
		match code:
			KEY_R:
				_handle_action("reset")
				return
			KEY_TAB:
				_open_menu("language")
				return
			KEY_L:
				_handle_action("world" if picker.visible else "levels")
				return
	if modals.is_open():
		if code == KEY_J and modals.current_modal == "pause":
			_open_menu("achievements")
			return
		if modals.current_modal == "achievements" and code in [KEY_PAGEUP, KEY_PAGEDOWN, KEY_Q, KEY_E]:
			modals._page(-1 if code in [KEY_PAGEUP, KEY_Q] else 1)
			return
		match code:
			KEY_UP, KEY_W: modals.navigate_vertical(-1)
			KEY_DOWN, KEY_S: modals.navigate_vertical(1)
			KEY_TAB: modals.cycle_focus(1)
			KEY_LEFT, KEY_A:
				modals.navigate_horizontal(-1)
			KEY_RIGHT, KEY_D:
				modals.navigate_horizontal(1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: modals.confirm_focused()
			KEY_Z, KEY_BACKSPACE: modals.go_back()
		return
	if picker.visible or title_screen.active:
		var dir: Vector2i = WALK_KEYS.get(code, Vector2i.ZERO)
		if dir != Vector2i.ZERO:
			_begin_walk(dir, code, -1)
		elif title_screen.active and code in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			title_screen.show_walk_prompt()
		elif picker.visible:
			if code in [KEY_BACKSPACE, KEY_Z]:
				_release_held_inputs()
			match code:
				KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: picker.confirm_selected()
				KEY_BACKSPACE:
					_can_map_undo = false
					picker.go_back()
				KEY_Z:
					if is_win and _can_map_undo and picker.is_zoomed() and not history.is_empty():
						undo_move()
					else:
						_can_map_undo = false
						picker.go_back()
		return

	if shift and code in [KEY_Q, KEY_E]:
		camera_rig.inspect(1 if code == KEY_Q else -1)
		return
	match code:
		KEY_C: camera_rig.recenter()
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD: camera_rig.adjust_zoom(-0.08)
		KEY_MINUS, KEY_KP_SUBTRACT: camera_rig.adjust_zoom(0.08)
		KEY_W, KEY_UP: _handle_action("U")
		KEY_S, KEY_DOWN: _handle_action("D")
		KEY_A, KEY_LEFT: _handle_action("L")
		KEY_D, KEY_RIGHT: _handle_action("R")
		KEY_Q: _handle_action("Q")
		KEY_E: _handle_action("E")
		KEY_Z: _handle_action("undo")
		KEY_H: _handle_action("hint")


func _handle_gamepad_button(btn: JoyButton) -> void:
	if btn == JOY_BUTTON_START:
		_handle_action("menu")
		return
	if btn == JOY_BUTTON_BACK:
		if modals.is_open() and modals.current_modal != "pause":
			modals.go_back()
		elif not title_screen.active:
			_handle_action("world" if picker.visible else "levels")
		return
	if btn == JOY_BUTTON_X and (not modals.is_open() or modals.current_modal == "pause"):
		_handle_action("reset")
		return
	if modals.is_open():
		if btn == JOY_BUTTON_Y and modals.current_modal == "pause":
			_open_menu("achievements")
			return
		if modals.current_modal == "achievements" and btn in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
			modals._page(-1 if btn == JOY_BUTTON_LEFT_SHOULDER else 1)
			return
		match btn:
			JOY_BUTTON_DPAD_UP: modals.navigate_vertical(-1)
			JOY_BUTTON_DPAD_DOWN: modals.navigate_vertical(1)
			JOY_BUTTON_DPAD_LEFT:
				modals.navigate_horizontal(-1)
			JOY_BUTTON_DPAD_RIGHT:
				modals.navigate_horizontal(1)
			JOY_BUTTON_A: modals.confirm_focused()
			JOY_BUTTON_B:
				_release_held_inputs()
				modals.go_back()
		return

	if btn in WALK_BUTTONS:
		_begin_walk(WALK_BUTTONS[btn], 0, btn)
		return
	if picker.visible or title_screen.active:
		if title_screen.active and btn == JOY_BUTTON_A:
			title_screen.show_walk_prompt()
		elif picker.visible:
			if btn in [JOY_BUTTON_B, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
				_release_held_inputs()
			match btn:
				JOY_BUTTON_A: picker.confirm_selected()
				JOY_BUTTON_B:
					_can_map_undo = false
					picker.go_back()
				JOY_BUTTON_LEFT_SHOULDER:
					_can_map_undo = false
					picker.change_island(-1)
				JOY_BUTTON_RIGHT_SHOULDER:
					_can_map_undo = false
					picker.change_island(1)
		return
	match btn:
		JOY_BUTTON_RIGHT_STICK: camera_rig.recenter()
		JOY_BUTTON_LEFT_SHOULDER: _handle_action("Q")
		JOY_BUTTON_RIGHT_SHOULDER: _handle_action("E")
		JOY_BUTTON_B: _handle_action("undo")
		JOY_BUTTON_Y: _handle_action("hint")
		JOY_BUTTON_A:
			if _demo_active:
				_stop_demo(true)


func _ray_pick_cell(screen_pos: Vector2) -> int:
	if camera_rig == null or camera_rig.camera == null or pixel_viewport == null:
		return -999
	var win_size: Vector2 = get_viewport().get_visible_rect().size
	if win_size.x <= 1.0 or win_size.y <= 1.0:
		return -999
	var vp_pos: Vector2 = screen_pos * Vector2(pixel_viewport.size) / win_size
	var origin: Vector3 = camera_rig.camera.project_ray_origin(vp_pos)
	var dir_v: Vector3 = camera_rig.camera.project_ray_normal(vp_pos)
	var board := _active_board()
	var ground := board.pick_cell_from_ray(origin, dir_v)
	var piece := board.pick_piece_top(origin, dir_v, ground)
	return piece if piece != -999 else ground


func _click_board_at(screen_pos: Vector2) -> void:
	if is_win:
		return
	if _busy and not _release_cascade():
		# A tap during auto-walk is a stop request. The cat can be between
		# cells or halfway through a portal, so don't require a tile hit.
		_walk_route = ""
		return
	var i: int = _ray_pick_cell(screen_pos)
	if i == -999:
		return
	var m: Dictionary = state["worlds"][int(state["layer"])]

	# A fresh click takes over from auto-walk, including clicking the cat to stop.
	_walk_route = ""
	# The rail and its arrow target the same wall segment. Walk to the
	# clicked tile first, then issue the same world-space push as a key.
	if i <= BoardRenderer3D.WALL_HIT and int(state.layer) == 1:
		var segment := BoardRenderer3D.WALL_HIT - i
		var cell := segment >> 2
		var d := segment % 4
		if not PuzzleEngine.is_solid_wall(state, cell, d):
			return
		if int(m.p) == cell:
			execute_world_key(PuzzleEngine.DIRS[d])
			return
		var target := PuzzleEngine.drive_target(state, d)
		if target.has("error"):
			hud.show_notice(GameData.translate_msg(target.error), 2.0)
			return
		var approach: Variant = PuzzleEngine.path_to(m, cell)
		if approach == null:
			hud.show_notice(GameData.translate_msg("暂时走不到这里"), 1.8)
		else:
			_walk_route = String(approach) + PuzzleEngine.DIRS[d]
		return

	# Clicked a gap in the golden courtyard wall
	if i < 0 and int(state["layer"]) == 1:
		var door_idx: int = -1 - i
		if door_idx < (state["doors"] as Array).size():
			var d_gate: int = int(state["doors"][door_idx])
			var gate_i: int = int(state["gates"][d_gate])
			if (int(m["b"]) == gate_i or int(m["c"][gate_i]) > 0) and PuzzleEngine.neighbor(m, int(m["p"]), d_gate) == gate_i:
				execute_world_key(PuzzleEngine.DIRS.substr(d_gate, 1))
				return
			var pth: Variant = PuzzleEngine.path_to(m, gate_i)
			if pth == null:
				hud.show_notice(GameData.translate_msg("先清出通往缺口的路"), 2.0)
			else:
				_walk_route = String(pth) + PuzzleEngine.DIRS.substr(d_gate, 1)
		return

	if i < 0 or i == int(m["p"]):
		return

	# The blast preview and mouse use the same predicted impact as a key push.
	if int(m["bomb"]) >= 0:
		for d in range(4):
			if PuzzleEngine.neighbor(m, int(m["p"]), d) != int(m["bomb"]):
				continue
			var key := PuzzleEngine.DIRS.substr(d, 1)
			var forecast := PuzzleEngine.command_for(state, key)
			if forecast.has("blast") and i in [forecast.blast.target, forecast.blast.impact]:
				execute_world_key(key)
				return

	# Clicked Adjacent Pushable Object
	if i == int(m["b"]) or i == int(m["gold"]) or i == int(m["bomb"]) or int(m["c"][i]) > 0:
		for d in range(4):
			if PuzzleEngine.neighbor(m, int(m["p"]), d) == i:
				execute_world_key(PuzzleEngine.DIRS.substr(d, 1))
				return
		# A player may point at the receiver below the ledge instead of the
		# piece in front of them. Accept only a verified water/fire landing.
		if i == int(m["b"]) or int(m["c"][i]) > 0:
			for d in 4:
				var front := PuzzleEngine.neighbor(m, int(m.p), d)
				if front < 0 or (front != m.b and int(m.c[front]) <= 0):
					continue
				var key := PuzzleEngine.DIRS.substr(d, 1)
				var forecast := PuzzleEngine.command_for(state, key)
				for mv: Dictionary in forecast.get("moves", []):
					if mv.get("stack", false) and mv.tl == state.layer and mv.to == i:
						execute_world_key(key)
						return
		hud.show_notice(GameData.translate_msg("先走到金墙的缺口旁" if i == int(m["gold"]) else "先走到方块旁边再推"), 2.0)
		return

	# Clicked Walkable Floor -> BFS auto-walk!
	var route_v: Variant = PuzzleEngine.path_to(m, i)
	if route_v == null:
		hud.show_notice(GameData.translate_msg("暂时走不到这里"), 1.8)
	else:
		_walk_route = String(route_v)


# ==============================================================================
# FRAME UPDATE: ANIMATIONS, GAMEPAD STICKS/TRIGGERS, HOLD-UNDO, AUTO-WALK & DEMO
# ==============================================================================
func _process(delta: float) -> void:
	if _save_warning.visible and not GameData.save_failed:
		_save_warning.hide()
	if title_screen.active and GameData.developer_mode and not modals.is_open() and not story.visible:
		_resume_journey()
		return
	if _wave_phase < 1.0:
		_tick_wave(delta)
	if story.visible:
		_story_input_delay = maxf(0.0, _story_input_delay - delta)
		story.advance(delta)
		return
	if transition.visible:
		_advance_transition(delta)
		return
	if _begin_landfall():
		return
	if _chart_delay > 0.0:
		_chart_delay -= delta
		if _chart_delay <= 0.0:
			GameData.save_progress()
	if picker.visible and picker.sailing():
		return
	# Only fresh taps may enter the animation buffer. OS repeat rates can
	# be faster than the board, which used to push twice after key-up.
	if not modals.is_open() and _walk_dir != Vector2i.ZERO:
		_walk_delay -= delta
		if _walk_delay <= 0.0 and (title_screen.active or picker.visible or not _busy):
			_walk_delay = 0.18 if title_screen.active or picker.visible else 0.14
			_walk_step(_walk_dir)
	if title_screen.active:
		_poll_gamepad_analog(delta)
		return
	if not camera_rig.menu_open and (picker.visible or modals.is_open()):
		_touch.cancel()
		camera_rig.reset_peek()
	camera_rig.menu_open = picker.visible or modals.is_open()

	# Poll Gamepad Left/Right Analog Sticks & LT/RT Zoom Triggers
	_poll_gamepad_analog(delta)
	if picker.visible or modals.is_open():
		_undo_holding = false
		return

	if _demo_active and _demo_paused:
		return

	# Hold Z / Gamepad B to continuously rewind moves!
	if _undo_holding and not picker.visible and not modals.is_open() and not _demo_active:
		_undo_hold_timer += delta
		if _undo_hold_timer >= 0.42 and not _busy:
			_undo_hold_timer = 0.27
			if not history.is_empty():
				undo_move()

	# Advance current animation phase
	if not _cur_phase.is_empty():
		_phase_elapsed += delta
		var dur: float = maxf(0.001, float(_cur_phase["dur"]))
		var t: float = clampf(_phase_elapsed / dur, 0.0, 1.0)
		var p_type: String = String(_cur_phase["type"])

		if _cur_phase.get("reverse", false):
			var fraction := float(_cur_phase.get("start_fraction", 1.0)) * (1.0 - t)
			_sync_boards(_cur_phase["state"], _merge_anim_dict(_cur_phase), fraction)
			if t >= 1.0:
				_advance_phase()
			return
		if p_type == "blast" and not bool(_cur_phase.get("crumbled", false)) and t >= 0.26:
			_cur_phase["crumbled"] = true
			var impact: Dictionary = _cur_phase["op"]["blast"]
			AudioManager.play_sfx("blast")
			if not impact["lowered"].is_empty():
				AudioManager.play_sfx("crumble")
			_active_board().react("warp")
			camera_rig.add_shake(0.66)
		elif p_type == "pulse" and _cur_phase.has("after"):
			if t >= 0.35 and int(_cur_phase.get("wave_note", 0)) > 0:
				var note: int = int(_cur_phase["wave_note"])
				_cur_phase["wave_note"] = 0
				if note == 1:
					var actor_board := board_outer.nested_board if _cur_phase.op.get("exterior", false) else _active_board()
					actor_board.react("quench")
				AudioManager.play_sfx("wave", note)

		var reveal := p_type == "pulse" and _cur_phase.has("after") and t >= 0.35
		var render_st: Dictionary = _cur_phase["after"] if reveal else _cur_phase["state"]
		_sync_boards(render_st, _merge_anim_dict(_cur_phase), t)

		if p_type == "link" and _cur_phase.op.get("show_landing", false) and t >= LANDING_HOLD \
				and not _input_queue.is_empty() and _release_cascade():
			_handle_action(_input_queue.pop_front())
			return
		if t >= 1.0:
			_advance_phase()
		return

	# Auto-Solution Demo playback stepping
	if _demo_active:
		_demo_timer -= delta
		if _demo_timer <= 0.0:
			if _demo_keys.is_empty():
				_stop_demo(true)
			else:
				var k: String = _demo_keys.substr(0, 1)
				_demo_keys = _demo_keys.substr(1)
				var screen := PuzzleEngine.turn_key(k) if k in ["Q", "E"] else PuzzleEngine.as_screen(state, PuzzleEngine.DIRS.find(k), true, camera_rig.camera_offset)
				hud.demo_input = {"U":"↑", "R":"→", "D":"↓", "L":"←", "Q":"Q", "E":"E"}[screen]
				hud.update_hud(level_idx, state, continuous_turn, true)
				execute_world_key(k, false)
		return

	if _fork_delay > 0.0 and not is_win and _walk_route.is_empty():
		_check_fork_notice(delta)

	# Click-to-walk BFS stepping
	if not _walk_route.is_empty() and not is_win and not picker.visible and not modals.is_open():
		var wk: String = _walk_route.substr(0, 1)
		_walk_route = _walk_route.substr(1)
		execute_world_key(wk, true)


func _poll_gamepad_analog(delta: float) -> void:
	var pads: PackedInt32Array = Input.get_connected_joypads()
	if pads.is_empty() or not InputGlyphs.using_gamepad:
		return
	var dev: int = InputGlyphs.active_joy_id if pads.has(InputGlyphs.active_joy_id) else pads[0]

	# Right Stick -> 0-cost Free 3D Look Peek!
	var rs: Vector2 = Vector2(
		Input.get_joy_axis(dev, JOY_AXIS_RIGHT_X),
		Input.get_joy_axis(dev, JOY_AXIS_RIGHT_Y)
	)
	if not title_screen.active and not picker.visible and not modals.is_open() and not _demo_active:
		camera_rig.set_stick_peek(rs)

	# LT / RT -> Smooth 3D Camera Zoom!
	var lt: float = Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_LEFT)
	var rt: float = Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT)
	if not title_screen.active and not picker.visible and not modals.is_open():
		if lt > 0.15:
			camera_rig.adjust_zoom(lt * delta * 0.85)
		if rt > 0.15:
			camera_rig.adjust_zoom(-rt * delta * 0.85)

	# Left Stick -> Cardinal 4-Way Movement with clean repeat timing
	var lx: float = Input.get_joy_axis(dev, JOY_AXIS_LEFT_X)
	var ly: float = Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y)
	_stick_move(Vector2(lx, ly), delta)


func _stick_move(stick: Vector2, delta: float) -> void:
	if _stick_needs_center:
		_stick_needs_center = stick.length() > 0.35
		return
	var lx: float = stick.x
	var ly: float = stick.y
	var dir_now: String = ""
	if stick.length() > (0.52 if _gp_dir_held.is_empty() else 0.36):
		if absf(lx) > absf(ly):
			dir_now = "R" if lx > 0.0 else "L"
		else:
			dir_now = "D" if ly > 0.0 else "U"

	if dir_now.is_empty():
		_gp_dir_held = ""
		_gp_dir_timer = 0.0
	elif dir_now != _gp_dir_held:
		_gp_dir_held = dir_now
		_gp_dir_timer = 0.30
		_emit_stick_dir(dir_now)
	elif modals.current_modal == "pause" and dir_now in ["L", "R"]:
		# Only change one language per tilt, as for a D-pad press.
		return
	else:
		_gp_dir_timer -= delta
		if _gp_dir_timer <= 0.0 and (not _busy or modals.is_open() or picker.visible):
			_gp_dir_timer = 0.14
			_emit_stick_dir(dir_now)


const WALK_KEYS := {
	KEY_W: Vector2i.UP, KEY_UP: Vector2i.UP, KEY_S: Vector2i.DOWN, KEY_DOWN: Vector2i.DOWN,
	KEY_A: Vector2i.LEFT, KEY_LEFT: Vector2i.LEFT, KEY_D: Vector2i.RIGHT, KEY_RIGHT: Vector2i.RIGHT,
}
const WALK_BUTTONS := {
	JOY_BUTTON_DPAD_UP: Vector2i.UP, JOY_BUTTON_DPAD_DOWN: Vector2i.DOWN,
	JOY_BUTTON_DPAD_LEFT: Vector2i.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2i.RIGHT,
}


func _begin_walk(direction: Vector2i, key: int, pad: int) -> void:
	_walk_dir = direction
	_walk_key = key
	_walk_pad = pad
	_walk_delay = 0.28
	_walk_step(direction)


func _walk_step(direction: Vector2i) -> void:
	if title_screen.active:
		title_screen.move_step(direction)
	elif picker.visible:
		# The first press can still finish the introductory flight. Once the
		# island is selected, wait for its story before stepping onto a pier.
		if _landfall == picker.island_id and picker.is_zoomed() and not picker.island_canvas.first_flight:
			_stop_walk_repeat()
			return
		_can_map_undo = false
		picker.navigate_dir(direction.x, direction.y)
	else:
		_handle_action({Vector2i.UP: "U", Vector2i.RIGHT: "R", Vector2i.DOWN: "D", Vector2i.LEFT: "L"}[direction])


func _emit_stick_dir(d_key: String) -> void:
	if modals.is_open():
		if d_key == "L":
			modals.navigate_horizontal(-1)
		elif d_key == "R":
			modals.navigate_horizontal(1)
		else:
			modals.navigate_vertical(-1 if d_key == "U" else 1)
	elif picker.visible or title_screen.active:
		_walk_step({"L": Vector2i.LEFT, "R": Vector2i.RIGHT, "U": Vector2i.UP, "D": Vector2i.DOWN}[d_key])
	else:
		_handle_action(d_key)
