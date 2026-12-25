extends Node3D

## Master Game Controller for A Drop of Shadow (一滴月影) — Godot 4.8 PC Edition.
## Orchestrates:
## - True 3D stylized diorama gameplay across the archipelago
## - Smooth multi-phase animation sequencer (Move/Push/Glide -> Portal Warp -> Link -> Water Cascade)
## - Full Keyboard + Mouse (hover/click-to-walk/click-to-push/drag free look/wheel zoom)
## - Full Gamepad Support (L-Stick/D-Pad with smart repeat, R-Stick free look, LT/RT zoom, LB/RB turn board,
##   A/B/X/Y/Start/Select + tuned haptics + auto-switching UI glyphs)
## - Hold-to-Rewind Unlimited Undo, Exact routes.json Optimal Hints, and Live 3D Auto-Solution Demo!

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
var _at_title := false
# Remember a visit to the chart separately from the playable checkpoint.
var _chart_cursor := -1
var _chart_zoom := false
const Story := preload("res://scripts/ui/keeper_story.gd")
var story: Story
var _saw_opening := false
var _returning_boat := false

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
const CLICK_SLOP := 8.0
var _touch := preload("res://scripts/core/board_gestures.gd").new()
var _mouse_button: MouseButton = MOUSE_BUTTON_NONE
var _mouse_origin := Vector2.ZERO
var _gp_dir_held: String = ""
var _gp_dir_timer: float = 0.0
var _stick_needs_center: bool = false
var _undo_hold_timer: float = 0.0
var _undo_holding: bool = false
var _active_layer_visual: int = 0
var _first_push: Sprite3D


func _ready() -> void:
	get_window().title = ProjectSettings.get_setting("application/config/name")
	_build_scene_tree()
	InputGlyphs.active_pad_lost.connect(_pad_disconnected)
	InputGlyphs.device_changed.connect(func(is_gp: bool, style: String) -> void:
		_release_held_inputs(false)
		if is_gp and not _at_title and not picker.visible and not modals.is_open():
			var name_pad: String = "PlayStation" if style == "ps" else ("Switch" if style == "nintendo" else "Xbox / PC")
			hud.show_notice(GameData.loc("已连接 %s 手柄", "%s connected") % name_pad, 1.8)
	)
	level_idx = GameData.resume_level()
	_show_title()


func _sync_sampling() -> void:
	# Keep UI and pixel scenery independent from the GPU budget of the board.
	var logical := get_viewport().get_visible_rect().size
	if logical.x < 1.0 or logical.y < 1.0:
		return
	var high := bool(GameData.prefs["graphics_high"])
	pixel_viewport.msaa_3d = Viewport.MSAA_4X if high else Viewport.MSAA_2X
	var native := Vector2(get_window().size)
	var density := minf(native.x / logical.x, native.y / logical.y)
	var budget := 2560.0 * 1440.0 if high else 1280.0 * 720.0
	density = minf(density, sqrt(budget / (logical.x * logical.y)))
	var pixels := (logical * density).round().max(Vector2(2, 2))
	pixel_container.size = pixels
	pixel_container.scale = logical / pixels


func _build_scene_tree() -> void:
	var world_layer: CanvasLayer = CanvasLayer.new()
	world_layer.name = "WorldPixelLayer"
	world_layer.layer = 0
	add_child(world_layer)
	cavern = CavernBackdrop.new()
	cavern.name = "Cavern"
	world_layer.add_child(cavern)
	cavern.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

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
		if is_instance_valid(hud):
			hud.sync_light(camera_rig.camera)
	)
	pixel_viewport.add_child(camera_rig)

	lagoon = IslandLagoon.new()
	lagoon.name = "Lagoon"
	pixel_viewport.add_child(lagoon)

	board_outer = BoardRenderer3D.new()
	board_outer.name = "BoardOuter"
	board_outer.layer_index = 0
	turntable.add_child(board_outer)
	_first_push = _make_first_push_marker()
	board_outer.add_child(_first_push)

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
	hud.lesson_camera = camera_rig.camera
	hud.lesson_board = board_outer
	hud.action_requested.connect(_handle_action)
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
		_mouse_button = MOUSE_BUTTON_NONE
		hud.camera_offset = offset
		if not state.is_empty():
			hud.update_hud(level_idx, state, continuous_turn, _demo_active)
			_active_board().set_hover_cell(-999)
	)

	title_screen = TitleScreen.new()
	title_screen.name = "TitleScreen"
	canvas.add_child(title_screen)
	title_screen.action_requested.connect(_title_action)

	picker = LevelPickerUI.new()
	picker.name = "LevelPickerUI"
	picker.level_selected.connect(_request_level)
	picker.closed.connect(_close_chart)
	picker.home_requested.connect(_close_chart.bind(true))
	picker.island_previewed.connect(func(isl_id: int) -> void:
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

	transition = StageTransition.new()
	transition.name = "StageTransition"
	canvas.add_child(transition)
	story = Story.new()
	story.name = "KeeperStory"
	canvas.add_child(story)
	story.finished.connect(_story_finished)


func _story_finished(ending: bool) -> void:
	_release_held_inputs()
	if ending:
		GameData.prefs.session.erase("pending_ending")
		GameData.save_progress()
		if not _at_title:
			picker.open_after_clear(level_idx, GameData.resume_level())
		elif state.is_empty() and GameData.prefs.session.is_empty():
			_open_title_map(GameData.resume_level(), true)
		else:
			# Continue the checkpoint made by undoing the winning move.
			_title_action("play")
	else:
		_saw_opening = true
		if GameData.prefs.started and GameData.is_new_journey():
			GameData.prefs.session["prologue"] = true
			GameData.save_progress()
		_open_title_map(0, true)


func _restore_board_view() -> void:
	var island := GameData.island_for(level_idx)
	biome_env.apply_island(island)
	cavern.apply_island(island, level_idx)
	AudioManager.set_island_bgm(island)
	hud.modulate.a = 1.0
	hud.visible = true


func _request_level(idx: int) -> void:
	if not GameData.is_level_unlocked(idx) or transition.visible or picker.is_travelling():
		return
	_release_held_inputs()
	camera_rig.reset_peek()
	transition.introduce(clampi(idx, 0, GameData.levels.size() - 1))


func _advance_transition(delta: float) -> void:
	match transition.advance(delta):
		StageTransition.Event.LOAD_BOARD:
			_load_level(transition.index, false)
			camera_rig.menu_open = false
		StageTransition.Event.OPEN_MAP:
			hud.visible = false
			hud.modulate.a = 1.0
			camera_rig.menu_open = true
			if _returning_boat:
				_returning_boat = false
				transition.cancel()
				story.begin(true)
			else:
				picker.open_after_clear(level_idx, GameData.resume_level())
		StageTransition.Event.FINISHED:
			if hud.visible:
				hud.reveal_shadow_lesson()
			_release_held_inputs()
	if transition.phase == StageTransition.Phase.CLEAR and not transition.changed:
		hud.modulate.a = 1.0 - smoothstep(0.0, 0.19, transition.elapsed)
		lagoon.light_beacons(1.0 if GameData.prefs.reduced else clampf(transition.elapsed / 0.78, 0.0, 1.0))


func _close_chart(home: bool = false) -> void:
	if not picker.visible or picker.is_travelling() or transition.visible:
		return
	if home or is_win or _at_title:
		_chart_cursor = picker.selected_level
		_chart_zoom = picker.is_zoomed()
		if is_win:
			# The solved board cannot resume. Visiting another island never
			# changes the destination of Continue.
			level_idx = GameData.resume_level()
			state = {}
			history.clear()
			is_win = false
		_show_title()
	else:
		_release_held_inputs()
		picker.close_picker()
		_restore_board_view()


func _show_title() -> void:
	_at_title = true
	_release_held_inputs()
	camera_rig.reset_peek()
	hud.visible = false
	pixel_container.visible = false
	picker.close_picker()
	modals.close_modal()
	cavern.apply_island(GameData.island_for(level_idx), level_idx)
	AudioManager.set_island_bgm(GameData.island_for(level_idx))
	title_screen.present(bool(GameData.prefs["started"]) or not state.is_empty())


func _open_title_map(idx: int, focus_level: bool = false) -> void:
	_release_held_inputs()
	title_screen.dismiss()
	picker.open_for_level(idx, focus_level, true)
	picker.island_previewed.emit(picker.island_id)


func _title_action(action: String) -> void:
	if not _at_title or picker.visible or modals.is_open() or transition.visible or story.visible:
		return
	if action == "play":
		if GameData.ending_pending():
			title_screen.dismiss()
			_release_held_inputs()
			story.begin(true)
		elif state.is_empty() and GameData.is_new_journey():
			if _saw_opening or GameData.prefs.session.get("prologue", false) or GameData.developer_mode:
				_open_title_map(0, true)
			else:
				title_screen.dismiss()
				_release_held_inputs()
				story.begin(false)
		elif state.is_empty():
			# Old builds allowed the last island with 24 lights. Show that
			# island's new conditions before replacing a saved puzzle.
			var saved := int(GameData.prefs.level)
			if saved >= 0 and saved < GameData.levels.size() and not GameData.is_level_unlocked(saved):
				_open_title_map(saved, true)
				picker.island_canvas.indicate_lock()
			elif GameData.prefs["session"].is_empty():
				_request_level(GameData.resume_level())
			else:
				start_level(GameData.resume_level(), true)
		else:
			# Return from pause without discarding the current position or undo.
			_enter_game()
			_restore_board_view()
	elif action == "levels":
		_open_title_map(_chart_cursor if _chart_cursor >= 0 else level_idx, _chart_cursor >= 0 and _chart_zoom)
	elif action in ["new_game", "load_game"] and not GameData.developer_mode:
		if _busy:
			_save_before_quit()
		modals.open_modal(action, level_idx)
	elif action == "language":
		modals.open_modal("language", level_idx)
	elif action in ["settings", "quit"]:
		_handle_action(action)


func _choose_slot(slot: int, fresh: bool) -> void:
	if not _at_title or picker.visible or transition.visible or GameData.developer_mode:
		return
	if slot < 0 or slot >= GameData.Store.SLOT_COUNT:
		return
	var occupied: bool = GameData.slot_summaries()[slot].used
	var expected := ("overwrite" if occupied else "new_game") if fresh else "load_game"
	if modals.current_modal != expected or (not fresh and not occupied):
		return
	if not GameData.switch_slot(slot, fresh):
		modals.slot_failed()
		return
	_chart_cursor = -1
	modals.close_modal()
	_release_held_inputs()
	_clear_animations()
	state = {}
	history.clear()
	continuous_turn = 0.0
	is_win = false
	level_idx = GameData.resume_level()
	_saw_opening = false
	_title_action("play")


func _enter_game() -> void:
	_chart_cursor = -1
	if not _at_title:
		return
	_at_title = false
	_release_held_inputs()
	title_screen.dismiss()
	pixel_container.visible = true
	hud.visible = true
	camera_rig._recede = 0.0 if GameData.prefs["reduced"] else 1.0


func _make_first_push_marker() -> Sprite3D:
	var icon := Image.create(23, 17, false, Image.FORMAT_RGBA8)
	for offset in [1, 0]:
		var colour := Color("#111c3c") if offset else Color("#fffccc")
		for i in range(7):
			for dy in [-1, 1]:
				icon.fill_rect(Rect2i(18 - i, 6 + i * dy + offset, 3, 2), colour)
		icon.fill_rect(Rect2i(1, 6 + offset, 18, 3), colour)
	var marker := Sprite3D.new()
	marker.name = "FirstPush"
	marker.texture = ImageTexture.create_from_image(icon)
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.pixel_size = 0.032
	marker.visible = false
	return marker


# Direct loads are for retries and restoring a saved position. Entering a
# puzzle from the map or a new game goes through _request_level first.
func start_level(idx: int, continuing: bool = false) -> void:
	if not GameData.is_level_unlocked(idx):
		return
	transition.cancel()
	_load_level(idx, continuing)


func _load_level(idx: int, continuing: bool) -> void:
	_returning_boat = false
	story.hide()
	hud.modulate.a = 1.0
	var requested := clampi(idx, 0, GameData.levels.size() - 1)
	_enter_game()
	_release_held_inputs()
	level_idx = requested
	_stop_demo(false)
	_clear_animations()
	modals.close_modal()
	picker.close_picker()
	hud.visible = true
	hud.clear_notice()

	var lv: Dictionary = GameData.get_level(level_idx)
	var restored: Dictionary = GameData.restore_session(level_idx) if continuing else {}
	var expired: bool = continuing and restored.is_empty() and not GameData.prefs["session"].is_empty()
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

	var island_id: int = GameData.island_for(level_idx)
	biome_env.apply_island(island_id)
	cavern.apply_island(island_id, level_idx)
	AudioManager.set_island_bgm(island_id)

	lagoon.configure(initial["worlds"][0], island_id, level_idx,
			initial["worlds"][1] if initial["worlds"].size() > 1 else {})
	board_outer.teach_shadow = lv.get("teach_shadow", false)
	board_outer.rebuild_for_level(initial, island_id)
	board_inner.rebuild_for_level(initial, island_id)
	board_outer.visible = true
	board_inner.visible = false
	hud.setup_pip_level(initial, island_id)

	var m0: Dictionary = initial["worlds"][0]
	board_outer.position = -CameraRig.deck_center(m0)
	_first_push.visible = false
	if level_idx == 0:
		var ahead := PuzzleEngine.neighbor(m0, m0["b"], 1)
		if ahead >= 0:
			_first_push.position = board_outer.cell_to_local(m0, ahead) + Vector3.UP * 0.23
	biome_env.set_court(m0)
	camera_rig.set_room(m0, false)
	if board_outer.nested_board != null:
		camera_rig.set_courtyard(state["worlds"][1])
	_sync_boards(state)
	camera_rig.snap_to_board(continuous_turn)
	hud.camera_offset = 0
	hud.begin_level(level_idx, history)
	hud.update_hud(level_idx, state, continuous_turn, false)
	GameData.save_session(level_idx, history)
	if GameData.save_failed:
		hud.show_notice(GameData.loc("存档写入失败，原文件已保留", "Save failed. Existing files were kept."), 5.0)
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
	# One animation clock drives the turntable, cast beams and restored
	# flames. The camera must not finish a tick behind the pieces on undo.
	if anim_info.get("type") == "orbit":
		var spin := float(anim_info.spin)
		var start := continuous_turn if anim_info.has("undo_fires") else continuous_turn - spin
		var shown := continuous_turn if GameData.prefs.reduced else start + spin * smoothstep(0.0, 1.0, anim_t)
		camera_rig.set_logical_turn(shown)
	var cur_layer: int = int(render_state["layer"])
	var crossing: bool = anim_info.get("type", "") in ["enter", "leave"] and not GameData.prefs["reduced"]
	if crossing:
		cur_layer = 0
	else:
		if camera_rig.dive_amount > 0.0 and cur_layer == 1:
			board_inner._bud_node.match_pose(board_outer._bud_node)
		board_outer.reset_passage()
		lagoon.set_aperture(Vector3.ZERO, 1.0)
		camera_rig.dive_amount = 0.0
	var handoff := cur_layer != _active_layer_visual
	if handoff:
		if crossing:
			board_outer._bud_node.match_pose(board_inner._bud_node)
		camera_rig.set_room(render_state["worlds"][cur_layer], cur_layer == 1)
	_active_layer_visual = cur_layer
	lagoon.visible = (cur_layer == 0)
	lagoon.set_inner_room(cur_layer == 1)
	board_outer.visible = (cur_layer == 0)
	board_inner.visible = (cur_layer == 1)
	if cur_layer == 0:
		board_outer.sync_state(render_state, anim_info, anim_t, is_win)
		if crossing:
			var enter: bool = anim_info["type"] == "enter"
			var outside: Dictionary = anim_info["before"] if enter else render_state
			var inside: Dictionary = render_state if enter else anim_info["before"]
			var progress := anim_t if enter else 1.0 - anim_t
			var nested := board_outer.nested_board
			var travel := board_outer.cross_threshold(outside, inside, progress, anim_info)
			camera_rig.approach_start = board_outer.to_global(travel.start)
			camera_rig.approach_end = board_outer.to_global(travel.end)
			camera_rig.approach_foot = board_outer.to_global(travel.foot)
			camera_rig.courtyard_origin = nested.global_position
			camera_rig.courtyard_scale = nested.scale.x
			camera_rig.dive_amount = travel.focus
			lagoon.set_aperture(board_outer._gold_node.global_position, travel.extent, nested.global_transform)
			hud.sync_pip(inside, continuous_turn, {}, 1.0, smoothstep(0.65, 1.0, progress))
	else:
		board_inner.sync_state(render_state, anim_info, anim_t, is_win)
		if anim_info.has("frame") or anim_info.get("type", "") in ["drive", "warp", "orbit"]:
			hud.sync_pip(render_state, camera_rig.current_turn, anim_info, anim_t)
	if handoff and not crossing:
		hud.sync_pip(render_state, continuous_turn)
	if crossing or handoff:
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
		_input_queue.clear()
		_walk_route = ""
		_active_board().react("deny")
		AudioManager.play_sfx("deny")
		InputGlyphs.rumble("deny")
		hud.show_notice(GameData.translate_msg(String(op["error"])), 2.1)
		return

	var checkpoint := before.duplicate()
	checkpoint["_command"] = world_key
	history.append(checkpoint)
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

	if op.has("auto"):
		var auto_d: Dictionary = op["auto"]
		var temp_st: Dictionary = arrived
		var wave_n: int = 0
		for frame_v in auto_d["frames"]:
			var fr: Dictionary = frame_v
			var contact_time := 0.0
			for wv: Dictionary in fr["waves"]:
				if wv.get("shadow", false):
					var relay: bool = wv.get("via") != null or wv.get("meet") != null
					contact_time = maxf(contact_time, 0.56 if relay else 0.42)
				elif wv.get("mirror", false):
					contact_time = maxf(contact_time, 0.36)
			if contact_time > 0.0:
				_phases.append({
					"type": "link",
					"dur": (0.05 if reduced else contact_time / speed),
					"state": temp_st,
					"before": arrived,
					"op": {"type": "link", "frame": fr},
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
				"dur": (0.06 if reduced else maxf(0.15, 0.24 - float(wave_n) * 0.012) / speed),
				"state": temp_st,
				"after": after_st,
				"before": arrived,
				"op": {"type": "pulse", "frame": fr},
				"sfx": "skill" if wave_n == 1 else "",
				"wave_note": wave_n
			})
			temp_st = after_st

	_phases.append({"commit": op["state"], "action": op})
	_advance_phase()


# The engine has already resolved every contact. On the next input, leave
# the last few frames of the reaction to the renderer and use the settled
# board for movement, hit testing and undo. Victory keeps its final flourish.
func _release_cascade() -> bool:
	if _demo_active or _cur_phase.get("type", "") not in ["pulse", "link"] or _phases.is_empty():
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
		_sync_boards(state, {}, 1.0)
		hud.update_hud(level_idx, state, continuous_turn, _demo_active)

		if PuzzleEngine.remaining(state) == 0:
			_on_level_won()
			return
		if _demo_active:
			_demo_timer = 0.26
			return
		if not _input_queue.is_empty():
			var qk: String = _input_queue.pop_front()
			_handle_action(qk)
		return

	var was_cascade: bool = _cur_phase.get("type", "") in ["link", "pulse"]
	_cur_phase = nxt
	_phase_elapsed = 0.0
	var p_type: String = String(nxt["type"])
	var sfx: String = String(nxt.get("sfx", ""))
	if not sfx.is_empty():
		AudioManager.play_sfx(sfx)

	if nxt.get("reverse", false):
		_sync_boards(nxt["state"], _merge_anim_dict(nxt), nxt.get("start_fraction", 1.0))
		return
	# Show the new reach when the crystal lands. Cascades can keep running
	# for several waves before the action is committed to the save.
	if board_outer.teach_shadow and not _demo_active and not was_cascade and p_type in ["link", "pulse"]:
		hud.update_hud(level_idx, nxt["state"], continuous_turn, false)
	if p_type == "orbit":
		var spin: int = int(nxt["op"]["spin"])
		continuous_turn += float(spin)
		_active_board().react("turn")
		InputGlyphs.rumble("orbit")
	elif p_type == "walk":
		InputGlyphs.rumble("step")
	elif p_type in ["push", "slide", "drive", "load", "unload"]:
		InputGlyphs.rumble("push")
	elif p_type == "warp":
		_active_board().react("warp")
		InputGlyphs.rumble("warp")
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
	_walk_route = ""
	_input_queue.clear()
	AudioManager.play_sfx("win")
	InputGlyphs.rumble("win")
	if _demo_active:
		_demo_timer = 1.25
		return
	var first := not GameData.is_cleared(level_idx)
	var win_rec: Dictionary = GameData.record_win(level_idx, int(state["steps"]))
	_release_held_inputs()
	camera_rig.menu_open = true
	_returning_boat = level_idx == GameData.levels.size() - 1 and GameData.ending_pending()
	transition.celebrate(level_idx, win_rec.homecoming, first and not GameData.developer_mode)


func undo_move() -> void:
	if _demo_active:
		_stop_demo(true)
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
	AudioManager.play_sfx("menu")
	InputGlyphs.rumble("step", 0.7)


# ==============================================================================
# DEVELOPER PLAYBACK
# ==============================================================================
func _developer_changed() -> void:
	_chart_cursor = -1
	if GameData.developer_mode:
		if _at_title:
			title_screen.present(bool(GameData.prefs["started"]) or not state.is_empty())
		return
	# Drop all test-only scene state. The normal checkpoint and its full undo
	# history live in the original profile and are restored by Continue.
	_stop_demo(false)
	_clear_animations()
	state = {}
	history.clear()
	is_win = false
	level_idx = GameData.resume_level()
	_show_title()
	modals.open_modal("settings", level_idx)


func _start_demo() -> void:
	if not GameData.developer_mode or _demo_active or is_win or _at_title or picker.visible:
		return
	modals.close_modal()
	# A demonstration must never capture a half-finished animation as a turn.
	if _busy and not _phases.is_empty():
		var last: Dictionary = _phases.back()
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
	_demo_keys = String(GameData.get_level(level_idx)["solution"])
	_demo_timer = 0.45
	hud.demo_input = ""

	state = PuzzleEngine.initial(GameData.get_level(level_idx))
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
		hud.begin_level(level_idx, history)
		hud.show_notice(GameData.translate_msg("已回到你的进度"), 2.0)


# ==============================================================================
# UNIFIED ACTION DISPATCH (Keyboard + Mouse + Gamepad + HUD + Modals)
# ==============================================================================
func _handle_action(act: String) -> void:
	if act in ["levels", "menu", "close", "hint", "settings", "title", "achievements", "help"]:
		_release_held_inputs()
	if _demo_active and act != "fullscreen":
		_stop_demo(true)
		return
	if act == "fullscreen":
		var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if mode in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN] else DisplayServer.WINDOW_MODE_FULLSCREEN)
		modals.call_deferred("refresh_fullscreen")
		return
	if act == "title":
		_show_title()
		return
	if act == "quit":
		_save_before_quit()
		get_tree().quit()
		return
	if act == "close":
		modals.go_back()
		return
	if act == "menu":
		if picker.visible:
			picker.go_back()
			return
		if modals.is_open():
			modals.go_back()
		else:
			modals.open_modal("pause", level_idx)
		return
	if act == "levels":
		_stop_demo(true)
		modals.close_modal()
		hud.visible = false
		picker.open_for_level(level_idx, true)
		return
	if act in ["settings", "achievements"]:
		modals.open_modal(act, level_idx)
		return
	if act == "help":
		modals.open_modal("help", level_idx)
		return
	if act == "hint":
		if modals.current_modal == "hint":
			modals.close_modal()
		else:
			modals.open_modal("hint", level_idx)
		return
	if act == "developer_enabling":
		# Include the last pending push in the normal save before copying it.
		if _busy and not GameData.developer_mode:
			_save_before_quit()
		return
	if act == "developer_changed":
		_developer_changed()
		return
	if act == "hint_strategy":
		modals.open_modal("strategy", level_idx)
		return
	if act == "hint_demo":
		_start_demo()
		return
	if act == "reset":
		start_level(level_idx)
		return
	if act == "undo":
		undo_move()
		return

	# Gameplay directional / orbit inputs
	if picker.visible or modals.is_open() or is_win:
		return
	if act in ["U", "R", "D", "L", "Q", "E"]:
		_walk_route = ""
		if _busy and not _release_cascade():
			if act == "Q" or act == "E":
				_input_queue = [act]
			elif _input_queue.size() < 2:
				_input_queue.append(act)
			return
		var world_k: String = PuzzleEngine.screen_to_world_key(state, act, true, camera_rig.camera_offset)
		execute_world_key(world_k)


# ==============================================================================
# INPUT HANDLING: KEYBOARD + MOUSE + FULL GAMEPAD
# ==============================================================================
func _release_held_inputs(wait_for_center: bool = true) -> void:
	# Finish the current step, but don't replay buffered movement when a
	# menu closes, the window regains focus or the controller disconnects.
	_walk_route = ""
	_input_queue.clear()
	_touch.cancel()
	_cancel_mouse()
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
	if InputGlyphs.using_gamepad and not transition.visible and not _at_title and not modals.is_open() and not picker.visible and not is_win:
		_stop_demo(true)
		modals.open_modal("pause", level_idx)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_release_held_inputs()
		if camera_rig:
			camera_rig.reset_peek()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_before_quit()


func _save_before_quit() -> void:
	# A window close can land between the push and the final water pulse.
	if _busy and not _demo_active and not _phases.is_empty() and _phases.back().has("action"):
		var last: Dictionary = _phases.back()
		_persist_action(last)
		if PuzzleEngine.remaining(last["commit"]) == 0:
			GameData.record_win(level_idx, int(last["commit"]["steps"]))
	else:
		GameData.save_progress()


func _board_accepts_pointer() -> bool:
	return not (_at_title or story.visible or transition.visible or picker.visible or modals.is_open() or _demo_active or is_win)


# Intercept pad input before Control's built-in ui_accept and focus traversal.
# A single press must never activate both a modal and the scene beneath it.
func _input(event: InputEvent) -> void:
	# Only unhandled presses can start a board gesture. Once started, keep
	# its motion and release together even if the pointer crosses the HUD.
	if _mouse_button != MOUSE_BUTTON_NONE and event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseMotion:
			_handle_mouse_motion(event)
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseButton and event.button_index == _mouse_button:
			_handle_mouse_button(event)
			get_viewport().set_input_as_handled()
			return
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
		story.accept(event)
		return
	if transition.visible or picker.is_travelling():
		# Consume the entire press before a focussed map button or the
		# newly loaded puzzle can also act on it.
		get_viewport().set_input_as_handled()
		if picker.is_travelling() or not event.is_pressed() or event.is_echo():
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
				start_level(level_idx)
				return
		if key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE] or pad == JOY_BUTTON_A \
				or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
			transition.hurry()
		return
	if _demo_active:
		if event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton:
			get_viewport().set_input_as_handled()
			if not event.is_pressed() or event.is_echo():
				return
			var key: Key = event.keycode if event is InputEventKey else KEY_NONE
			var pad: JoyButton = event.button_index if event is InputEventJoypadButton else JOY_BUTTON_INVALID
			if key == KEY_SPACE or pad == JOY_BUTTON_A or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
				_demo_paused = not _demo_paused
				hud.demo_paused = _demo_paused
				hud.update_hud(level_idx, state, continuous_turn, true)
			elif key == KEY_R or pad == JOY_BUTTON_X:
				_stop_demo(true)
				_start_demo()
			else:
				_stop_demo(true)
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
	if _at_title and not picker.visible and not modals.is_open():
		title_screen.handle_input(event)
		return
	if event is InputEventJoypadButton:
		if event.button_index == JOY_BUTTON_B:
			_undo_holding = event.pressed and not picker.visible and not modals.is_open() and not _demo_active
			_undo_hold_timer = 0.0
		if event.pressed:
			_handle_gamepad_button(event.button_index)


func _unhandled_input(event: InputEvent) -> void:
	if _at_title and not picker.visible and not modals.is_open():
		if event is InputEventKey and event.pressed and event.keycode == KEY_F:
			_handle_action("fullscreen")
		else:
			title_screen.handle_input(event)
		return
	if event is InputEventKey:
		var ke: InputEventKey = event
		if ke.keycode == KEY_Z:
			_undo_holding = ke.pressed and not picker.visible and not modals.is_open() and not _demo_active
			if not ke.pressed:
				_undo_hold_timer = 0.0
		if not ke.pressed:
			return
		if ke.echo and ke.keycode not in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
			return
		_handle_key_press(ke.keycode, ke.shift_pressed)
	elif event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event as InputEventMouseMotion)
	elif event is InputEventMagnifyGesture and _board_accepts_pointer() and not hud.over_control(event.position):
		# Trackpad factors are relative. Match the logarithmic touch pinch.
		if event.factor > 0.0 and is_finite(event.factor):
			camera_rig.adjust_zoom(-log(event.factor))
			get_viewport().set_input_as_handled()


func _handle_key_press(code: Key, shift := false) -> void:
	if code == KEY_F:
		_handle_action("fullscreen")
		return
	if code == KEY_ESCAPE:
		_handle_action("menu")
		return

	if picker.visible:
		match code:
			KEY_HOME, KEY_H: picker.go_home()
			KEY_LEFT, KEY_A: picker.navigate_dir(-1, 0)
			KEY_RIGHT, KEY_D: picker.navigate_dir(1, 0)
			KEY_UP, KEY_W: picker.navigate_dir(0, -1)
			KEY_DOWN, KEY_S: picker.navigate_dir(0, 1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: picker.confirm_selected()
			KEY_Z:
				if is_win:
					undo_move()
				else:
					picker.go_back()
			KEY_BACKSPACE: picker.go_back()
		return

	if modals.is_open():
		if modals.current_modal in ["help", "achievements"] and code in [KEY_PAGEUP, KEY_PAGEDOWN, KEY_Q, KEY_E]:
			modals._page(-1 if code in [KEY_PAGEUP, KEY_Q] else 1)
			return
		match code:
			KEY_UP, KEY_W: modals.navigate_vertical(-1)
			KEY_DOWN, KEY_S: modals.navigate_vertical(1)
			KEY_TAB: modals.cycle_focus(1)
			KEY_LEFT, KEY_A:
				if not modals.adjust_focused_slider(-1):
					modals.cycle_focus(-1)
			KEY_RIGHT, KEY_D:
				if not modals.adjust_focused_slider(1):
					modals.cycle_focus(1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: modals.confirm_focused()
			KEY_Z: modals.go_back()
			KEY_L:
				if not _at_title:
					_handle_action("levels")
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
		KEY_R: _handle_action("reset")
		KEY_H: _handle_action("hint")
		KEY_L: _handle_action("levels")
		KEY_I: _handle_action("settings")
		KEY_SLASH: _handle_action("help")


func _handle_gamepad_button(btn: JoyButton) -> void:
	if btn == JOY_BUTTON_START:
		_handle_action("menu")
		return
	if btn == JOY_BUTTON_BACK:
		if _at_title and modals.is_open():
			modals.go_back()
		elif picker.visible:
			picker.go_back()
		else:
			_handle_action("levels")
		return
	if btn == JOY_BUTTON_RIGHT_STICK and not picker.visible and not modals.is_open():
		camera_rig.recenter()
		return

	if picker.visible:
		match btn:
			JOY_BUTTON_Y: picker.go_home()
			JOY_BUTTON_LEFT_SHOULDER: picker.change_island(-1)
			JOY_BUTTON_RIGHT_SHOULDER: picker.change_island(1)
			JOY_BUTTON_DPAD_LEFT: picker.navigate_dir(-1, 0)
			JOY_BUTTON_DPAD_RIGHT: picker.navigate_dir(1, 0)
			JOY_BUTTON_DPAD_UP: picker.navigate_dir(0, -1)
			JOY_BUTTON_DPAD_DOWN: picker.navigate_dir(0, 1)
			JOY_BUTTON_A: picker.confirm_selected()
			JOY_BUTTON_B: picker.go_back()
		return

	if modals.is_open():
		if modals.current_modal in ["help", "achievements"] and btn in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
			modals._page(-1 if btn == JOY_BUTTON_LEFT_SHOULDER else 1)
			return
		match btn:
			JOY_BUTTON_DPAD_UP: modals.navigate_vertical(-1)
			JOY_BUTTON_DPAD_DOWN: modals.navigate_vertical(1)
			JOY_BUTTON_DPAD_LEFT:
				if not modals.adjust_focused_slider(-1):
					modals.cycle_focus(-1)
			JOY_BUTTON_DPAD_RIGHT:
				if not modals.adjust_focused_slider(1):
					modals.cycle_focus(1)
			JOY_BUTTON_A: modals.confirm_focused()
			JOY_BUTTON_B:
				_release_held_inputs()
				modals.go_back()
		return

	match btn:
		JOY_BUTTON_DPAD_UP: _handle_action("U")
		JOY_BUTTON_DPAD_DOWN: _handle_action("D")
		JOY_BUTTON_DPAD_LEFT: _handle_action("L")
		JOY_BUTTON_DPAD_RIGHT: _handle_action("R")
		JOY_BUTTON_LEFT_SHOULDER: _handle_action("Q")
		JOY_BUTTON_RIGHT_SHOULDER: _handle_action("E")
		JOY_BUTTON_B: _handle_action("undo")
		JOY_BUTTON_X: _handle_action("reset")
		JOY_BUTTON_Y: _handle_action("hint")
		JOY_BUTTON_A:
			if _demo_active:
				_stop_demo(true)


func _cancel_mouse() -> void:
	_mouse_button = MOUSE_BUTTON_NONE
	if camera_rig and camera_rig._is_peeking_mouse:
		camera_rig.reset_peek()


func _update_mouse_drag(point: Vector2) -> void:
	var distance := point - _mouse_origin
	if not camera_rig._is_peeking_mouse:
		if distance.length() < CLICK_SLOP:
			return
		camera_rig.set_mouse_peek_active(true)
		_active_board().set_hover_cell(-999)
	camera_rig.set_mouse_peek(distance)


func _handle_mouse_button(mb: InputEventMouseButton) -> void:
	# BoardGestures already owns emulated taps.
	if mb.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if not _board_accepts_pointer() or mb.canceled:
		_cancel_mouse()
		return
	if mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		if mb.pressed:
			if _mouse_button != MOUSE_BUTTON_NONE or hud.over_control(mb.position):
				return
			_mouse_button = mb.button_index
			_mouse_origin = mb.position
		elif mb.button_index == _mouse_button:
			# A quick flick may arrive without an intervening motion event.
			_update_mouse_drag(mb.position)
			_mouse_button = MOUSE_BUTTON_NONE
			if camera_rig._is_peeking_mouse:
				camera_rig.set_mouse_peek_active(false)
			elif mb.button_index == MOUSE_BUTTON_LEFT and not hud.over_control(mb.position):
				_click_board_at(_mouse_origin)
		return
	if mb.button_index == MOUSE_BUTTON_MIDDLE and mb.pressed:
		camera_rig.recenter()
		return
	if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
		camera_rig.adjust_zoom(-0.08)
		return
	if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
		camera_rig.adjust_zoom(0.08)
		return

func _handle_mouse_motion(mm: InputEventMouseMotion) -> void:
	if mm.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if not _board_accepts_pointer():
		_cancel_mouse()
		return
	if _mouse_button != MOUSE_BUTTON_NONE:
		var mask := MOUSE_BUTTON_MASK_LEFT if _mouse_button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
		if not (mm.button_mask & mask):
			_cancel_mouse()
		else:
			_update_mouse_drag(mm.position)
		return
	var cell: int = _ray_pick_cell(mm.position)
	_active_board().set_hover_cell(cell)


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
	if story.visible:
		story.advance(delta)
		return
	if transition.visible:
		_advance_transition(delta)
		return
	if picker.is_travelling():
		return
	if _at_title:
		if picker.visible or modals.is_open():
			_poll_gamepad_analog(delta)
		return
	if not camera_rig.menu_open and (picker.visible or modals.is_open()):
		_touch.cancel()
		_mouse_button = MOUSE_BUTTON_NONE
		camera_rig.reset_peek()
	camera_rig.menu_open = picker.visible or modals.is_open()
	_first_push.visible = level_idx == 0 and history.is_empty() and not _busy and not _demo_active and not camera_rig.menu_open and absf(camera_rig.peek_yaw) < 0.12 and camera_rig.camera_offset == 0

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
			InputGlyphs.rumble("blast")
			_active_board().react("warp")
			camera_rig.add_shake(0.66)
		elif p_type == "pulse" and _cur_phase.has("after"):
			if t >= 0.35 and int(_cur_phase.get("wave_note", 0)) > 0:
				var note: int = int(_cur_phase["wave_note"])
				_cur_phase["wave_note"] = 0
				if note == 1:
					_active_board().react("quench")
				AudioManager.play_sfx("wave", note)
				InputGlyphs.rumble("wave", 0.75 + float(note) * 0.14)

		var render_st: Dictionary = _cur_phase["after"] if (p_type == "pulse" and _cur_phase.has("after") and t >= 0.35) else _cur_phase["state"]
		_sync_boards(render_st, _merge_anim_dict(_cur_phase), t)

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
	if not picker.visible and not modals.is_open() and not _demo_active:
		camera_rig.set_stick_peek(rs)

	# LT / RT -> Smooth 3D Camera Zoom!
	var lt: float = Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_LEFT)
	var rt: float = Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT)
	if not picker.visible and not modals.is_open():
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
	else:
		_gp_dir_timer -= delta
		if _gp_dir_timer <= 0.0:
			_gp_dir_timer = 0.14
			_emit_stick_dir(dir_now)


func _emit_stick_dir(d_key: String) -> void:
	if picker.visible:
		match d_key:
			"L": picker.navigate_dir(-1, 0)
			"R": picker.navigate_dir(1, 0)
			"U": picker.navigate_dir(0, -1)
			"D": picker.navigate_dir(0, 1)
	elif modals.is_open():
		if d_key == "L":
			if not modals.adjust_focused_slider(-1):
				modals.cycle_focus(-1)
		elif d_key == "R":
			if not modals.adjust_focused_slider(1):
				modals.cycle_focus(1)
		else:
			modals.navigate_vertical(-1 if d_key == "U" else 1)
	else:
		_handle_action(d_key)
