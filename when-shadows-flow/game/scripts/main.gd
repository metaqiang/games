extends Node3D

## Master Game Controller for Shadow Flows (影子会流) — Godot 4.8 PC Edition.
## Orchestrates:
## - True 3D stylized diorama gameplay across all 80 levels & 10 floating islands
## - Smooth multi-phase animation sequencer (Move/Push/Glide -> Portal Warp -> Link -> Water Cascade)
## - Full Keyboard + Mouse (hover/click-to-walk/click-to-push/right-drag free look/wheel zoom)
## - Full Gamepad Support (L-Stick/D-Pad with smart repeat, R-Stick free look, LT/RT zoom, LB/RB turn moon,
##   A/B/X/Y/Start/Select + tuned haptics + auto-switching UI glyphs)
## - Hold-to-Rewind Unlimited Undo, Exact routes.json Optimal Hints, and Live 3D Auto-Solution Demo!

var pixel_container: SubViewportContainer
var pixel_viewport: SubViewport
var camera_rig: CameraRig
var biome_env: BiomeEnvironment
var board_outer: BoardRenderer3D
var board_inner: BoardRenderer3D
var hud: HudOverlay
var picker: LevelPickerUI
var modals: ModalManager

var level_idx: int = 0
var state: Dictionary = {}
var history: Array[Dictionary] = []
var continuous_turn: float = 0.0
var is_win: bool = false

# Animation sequencer queue
var _phases: Array[Dictionary] = []
var _cur_phase: Dictionary = {}
var _phase_elapsed: float = 0.0
var _busy: bool = false
var _input_queue: Array[String] = []
var _walk_route: String = ""

# Auto-solution demo state
var _demo_active: bool = false
var _demo_keys: String = ""
var _demo_saved_state: Dictionary = {}
var _demo_saved_history: Array[Dictionary] = []
var _demo_saved_turn: float = 0.0
var _demo_timer: float = 0.0

# Right-mouse free look & Gamepad directional repeat
var _rmb_dragging: bool = false
var _gp_dir_held: String = ""
var _gp_dir_timer: float = 0.0
var _gp_dir_initial: bool = true
var _undo_hold_timer: float = 0.0
var _undo_holding: bool = false
var _active_layer_visual: int = 0


func _ready() -> void:
	_build_scene_tree()
	InputGlyphs.device_changed.connect(func(is_gp: bool, style: String) -> void:
		if is_gp and not picker.visible and not modals.is_open():
			var name_pad: String = "PlayStation" if style == "ps" else ("Switch" if style == "nintendo" else "Xbox / PC")
			hud.show_notice(GameData.loc("已切换手柄模式（%s）· 已启用震动反馈" % name_pad, "Gamepad Active (%s) · Haptics Enabled" % name_pad), 2.4)
	)
	start_level(int(GameData.prefs["level"]))


func _build_scene_tree() -> void:
	# 3D Pixel-Art Render Pipeline: render true 3D Forward+ world into crisp 640x360 SubViewport
	# (stretch_shrink=2 at 1280x720, MSAA disabled) upscaled with TEXTURE_FILTER_NEAREST!
	var world_layer: CanvasLayer = CanvasLayer.new()
	world_layer.name = "WorldPixelLayer"
	world_layer.layer = 0
	add_child(world_layer)

	pixel_container = SubViewportContainer.new()
	pixel_container.name = "PixelViewportContainer"
	pixel_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pixel_container.stretch = true
	pixel_container.stretch_shrink = 2
	pixel_container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pixel_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world_layer.add_child(pixel_container)

	pixel_viewport = SubViewport.new()
	pixel_viewport.name = "PixelViewport"
	pixel_viewport.msaa_3d = Viewport.MSAA_DISABLED
	pixel_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	pixel_viewport.use_debanding = false
	pixel_viewport.handle_input_locally = false
	pixel_container.add_child(pixel_viewport)

	biome_env = BiomeEnvironment.new()
	biome_env.name = "BiomeEnvironment"
	pixel_viewport.add_child(biome_env)

	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	pixel_viewport.add_child(camera_rig)

	board_outer = BoardRenderer3D.new()
	board_outer.name = "BoardOuter"
	board_outer.layer_index = 0
	pixel_viewport.add_child(board_outer)

	board_inner = BoardRenderer3D.new()
	board_inner.name = "BoardInner"
	board_inner.layer_index = 1
	board_inner.visible = false
	pixel_viewport.add_child(board_inner)

	var canvas: CanvasLayer = CanvasLayer.new()
	canvas.name = "UILayer"
	canvas.layer = 1
	add_child(canvas)

	hud = HudOverlay.new()
	hud.name = "HudOverlay"
	hud.action_requested.connect(_handle_action)
	canvas.add_child(hud)

	picker = LevelPickerUI.new()
	picker.name = "LevelPickerUI"
	picker.level_selected.connect(func(idx: int) -> void:
		picker.close_picker()
		start_level(idx)
	)
	picker.closed.connect(func() -> void:
		picker.close_picker()
		biome_env.apply_island(int(level_idx / 8))
		AudioManager.set_island_bgm(int(level_idx / 8))
		hud.visible = true
	)
	picker.island_previewed.connect(func(isl_id: int) -> void:
		biome_env.apply_island(isl_id)
		AudioManager.set_island_bgm(isl_id)
	)
	canvas.add_child(picker)

	modals = ModalManager.new()
	modals.name = "ModalManager"
	modals.action_triggered.connect(_handle_action)
	canvas.add_child(modals)


func start_level(idx: int) -> void:
	level_idx = clampi(idx, 0, GameData.levels.size() - 1)
	_stop_demo(false)
	_clear_animations()
	modals.close_modal()
	picker.close_picker()
	hud.visible = true
	hud.clear_notice()

	var lv: Dictionary = GameData.get_level(level_idx)
	state = PuzzleEngine.initial(lv)
	history.clear()
	continuous_turn = 0.0
	is_win = false
	_active_layer_visual = 0

	var island_id: int = int(level_idx / 8)
	biome_env.apply_island(island_id)
	biome_env.update_moon_direction(continuous_turn)
	AudioManager.set_island_bgm(island_id)

	board_outer.rebuild_for_level(state, island_id)
	board_inner.rebuild_for_level(state, island_id)
	board_outer.visible = true
	board_inner.visible = false
	hud.setup_pip_level(state, island_id)

	var m0: Dictionary = state["worlds"][0]
	var max_z: int = _room_max_z(m0)
	camera_rig.snap_to_board(int(m0["w"]), int(m0["h"]), max_z, continuous_turn)
	hud.update_hud(level_idx, state, continuous_turn, false)

	GameData.prefs["level"] = level_idx
	GameData.save_progress()


func _room_max_z(m: Dictionary) -> int:
	var mz: int = 0
	for v in m["z"]:
		mz = maxi(mz, int(v))
	return mz


func _clear_animations() -> void:
	_phases.clear()
	_cur_phase = {}
	_phase_elapsed = 0.0
	_busy = false
	_input_queue.clear()
	_walk_route = ""
	camera_rig.dive_amount = 0.0


func _active_board() -> BoardRenderer3D:
	return board_inner if int(state["layer"]) == 1 else board_outer


func _sync_boards(render_state: Dictionary, anim_info: Dictionary = {}, anim_t: float = 1.0) -> void:
	var cur_layer: int = int(render_state["layer"])
	_active_layer_visual = cur_layer
	board_outer.visible = (cur_layer == 0)
	board_inner.visible = (cur_layer == 1)
	if cur_layer == 0:
		board_outer.sync_state(render_state, anim_info, anim_t, is_win)
	else:
		board_inner.sync_state(render_state, anim_info, anim_t, is_win)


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
		AudioManager.play_sfx("deny")
		InputGlyphs.rumble("deny")
		hud.show_notice(GameData.translate_msg(String(op["error"])), 2.1)
		return

	history.append(before)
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
		"orbit": base_dur = 0.25
		"drive": base_dur = 0.27
		"enter", "leave": base_dur = 0.42
		"blast": base_dur = 0.44
		_: base_dur = 0.185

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
			var has_special: bool = false
			for w_v in fr["waves"]:
				var wv: Dictionary = w_v
				if bool(wv.get("shadow", false)) or bool(wv.get("mirror", false)):
					has_special = true
					break
			if has_special:
				_phases.append({
					"type": "link",
					"dur": (0.05 if reduced else 0.36 / speed),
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
				"wave_note": wave_n,
				"wave_hits": (fr["changes"] as Array).size()
			})
			temp_st = after_st

	_phases.append({"commit": op["state"]})
	_advance_phase()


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
		camera_rig.dive_amount = 0.0
		_sync_boards(state, {}, 1.0)
		var cur_room: Dictionary = state["worlds"][int(state["layer"])]
		camera_rig.frame_board_smooth(int(cur_room["w"]), int(cur_room["h"]), _room_max_z(cur_room))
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

	_cur_phase = nxt
	_phase_elapsed = 0.0
	var p_type: String = String(nxt["type"])
	var sfx: String = String(nxt.get("sfx", ""))
	if not sfx.is_empty():
		AudioManager.play_sfx(sfx)

	if p_type == "orbit":
		var spin: int = int(nxt["op"]["spin"])
		continuous_turn += float(spin)
		camera_rig.set_logical_turn(continuous_turn)
		InputGlyphs.rumble("orbit")
	elif p_type == "walk":
		InputGlyphs.rumble("step")
	elif p_type in ["push", "slide", "drive", "load", "unload"]:
		InputGlyphs.rumble("push")
	elif p_type == "warp":
		InputGlyphs.rumble("warp")
	elif p_type == "blast":
		nxt["crumbled"] = false

	_sync_boards(nxt["state"], _merge_anim_dict(nxt), 0.0)


func _merge_anim_dict(ph: Dictionary) -> Dictionary:
	var d: Dictionary = (ph.get("op", {}) as Dictionary).duplicate()
	d["type"] = ph["type"]
	d["before"] = ph.get("before", state)
	return d


func _on_level_won() -> void:
	is_win = true
	_walk_route = ""
	_input_queue.clear()
	AudioManager.play_sfx("win")
	InputGlyphs.rumble("win")
	if _demo_active:
		_demo_timer = 1.25
		return
	var win_rec: Dictionary = GameData.record_win(level_idx, int(state["steps"]))
	win_rec["steps"] = int(state["steps"])
	modals.open_modal("victory", level_idx, win_rec)


func undo_move() -> void:
	if _demo_active:
		_stop_demo(true)
		return
	if history.is_empty():
		AudioManager.play_sfx("deny")
		hud.show_notice(GameData.translate_msg("还没有可以撤销的操作"), 1.6)
		return
	if modals.current_modal == "victory":
		modals.close_modal()
	_clear_animations()
	is_win = false
	var prev_view: int = int(state["view"])
	state = history.pop_back()
	var new_view: int = int(state["view"])
	var dv: int = (new_view - prev_view + 4) % 4
	if dv == 1:
		continuous_turn += 1.0
	elif dv == 3:
		continuous_turn -= 1.0
	camera_rig.set_logical_turn(continuous_turn)
	biome_env.update_moon_direction(continuous_turn)

	var cur_room: Dictionary = state["worlds"][int(state["layer"])]
	camera_rig.frame_board_smooth(int(cur_room["w"]), int(cur_room["h"]), _room_max_z(cur_room))
	_sync_boards(state, {}, 1.0)
	hud.update_hud(level_idx, state, continuous_turn, false)
	AudioManager.play_sfx("menu")
	InputGlyphs.rumble("step", 0.7)


# ==============================================================================
# OPTIMAL HINT & AUTO-SOLUTION DEMO
# ==============================================================================
func _show_optimal_hint() -> void:
	modals.close_modal()
	if _busy:
		return
	var k: String = GameData.get_optimal_hint(state, level_idx)
	if not k.is_empty() and k != "done":
		hud.show_notice(_describe_hint_move(k), 4.2)
		return
	# Search backward in undo history to find the nearest solvable state!
	for i in range(history.size() - 1, -1, -1):
		var back_k: String = GameData.get_optimal_hint(history[i], level_idx)
		if not back_k.is_empty():
			var n_undo: int = history.size() - i
			hud.show_notice(GameData.loc("当前已偏离可解路线：建议撤销 %d 步再换一条路" % n_undo, "Dead-end reached: undo %d move(s) to return to a solvable branch" % n_undo), 4.6)
			return
	hud.show_notice(GameData.level_nudge(level_idx), 4.6)


func _describe_hint_move(world_k: String) -> String:
	if world_k == "Q":
		return GameData.loc("提示：向左转动月光（%s）" % InputGlyphs.glyph("turn_l"), "Hint: Turn moonlight left (%s)" % InputGlyphs.glyph("turn_l"))
	if world_k == "E":
		return GameData.loc("提示：向右转动月光（%s）" % InputGlyphs.glyph("turn_r"), "Hint: Turn moonlight right (%s)" % InputGlyphs.glyph("turn_r"))
	var op: Dictionary = PuzzleEngine.command_for(state, world_k)
	var scr_k: String = PuzzleEngine.as_screen(state, PuzzleEngine.DIRS.find(world_k))
	var d_idx: int = PuzzleEngine.DIRS.find(scr_k)
	var op_t: String = String(op.get("type", "walk"))
	var moves: Array = op.get("moves", [])
	var first_kind: String = String((moves[0] as Dictionary)["kind"]) if not moves.is_empty() else ""

	var verb_zh: String = "走一格"
	var verb_en: String = "Move"
	if first_kind == "bomb":
		verb_zh = "推炸弹"; verb_en = "Push the bomb"
	elif op_t == "drive":
		verb_zh = "推墙移动小院"; verb_en = "Push the wall to drive courtyard"
	elif op_t == "enter":
		verb_zh = "走进金色小院"; verb_en = "Enter the golden courtyard"
	elif op_t == "leave":
		verb_zh = "离开金色小院"; verb_en = "Exit the golden courtyard"
	elif bool(op.get("gold", false)):
		verb_zh = "推动金色小院"; verb_en = "Push the golden courtyard"
	elif op_t == "slide" or bool(op.get("red", false)):
		verb_zh = "推火块"; verb_en = "Push the fire cube"
	elif not moves.is_empty():
		verb_zh = "推水水晶"; verb_en = "Push the water crystal"

	return GameData.loc("提示：向【%s】%s" % [PuzzleEngine.DIR_NAMES_ZH[d_idx], verb_zh], "Hint: %s %s" % [verb_en, PuzzleEngine.DIR_NAMES_EN[d_idx]])


func _start_demo() -> void:
	modals.close_modal()
	_clear_animations()
	_demo_saved_state = PuzzleEngine.copy_state(state)
	_demo_saved_history = history.duplicate()
	_demo_saved_turn = continuous_turn
	_demo_active = true
	_demo_keys = String(GameData.get_level(level_idx)["solution"])
	_demo_timer = 0.45

	state = PuzzleEngine.initial(GameData.get_level(level_idx))
	history.clear()
	is_win = false
	continuous_turn = 0.0
	camera_rig.set_logical_turn(0.0, true)
	biome_env.update_moon_direction(0.0)
	_sync_boards(state, {}, 1.0)
	hud.update_hud(level_idx, state, continuous_turn, true)


func _stop_demo(restore_player: bool) -> void:
	if not _demo_active:
		return
	_demo_active = false
	_demo_keys = ""
	_clear_animations()
	if restore_player and not _demo_saved_state.is_empty():
		state = _demo_saved_state
		history = _demo_saved_history
		continuous_turn = _demo_saved_turn
		is_win = (PuzzleEngine.remaining(state) == 0)
		camera_rig.set_logical_turn(continuous_turn, true)
		biome_env.update_moon_direction(continuous_turn)
		_sync_boards(state, {}, 1.0)
		hud.update_hud(level_idx, state, continuous_turn, false)
		hud.show_notice(GameData.translate_msg("已回到你的进度"), 2.0)


# ==============================================================================
# UNIFIED ACTION DISPATCH (Keyboard + Mouse + Gamepad + HUD + Modals)
# ==============================================================================
func _handle_action(act: String) -> void:
	if act == "fullscreen":
		var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if mode == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	if act == "toggle_lang":
		GameData.toggle_language()
		return
	if act == "close":
		modals.close_modal()
		return
	if act == "menu":
		if _demo_active:
			_stop_demo(true)
			return
		if picker.visible:
			picker.closed.emit()
			return
		if modals.is_open():
			if modals.current_modal == "victory":
				return
			modals.close_modal()
		else:
			modals.open_modal("pause", level_idx)
		return
	if act == "levels":
		_stop_demo(true)
		modals.close_modal()
		hud.visible = false
		picker.open_for_level(level_idx)
		return
	if act == "settings":
		modals.open_modal("settings", level_idx)
		return
	if act == "help":
		modals.open_modal("help", level_idx)
		return
	if act == "hint":
		if _demo_active:
			_stop_demo(true)
			return
		if modals.current_modal == "hint":
			modals.close_modal()
		else:
			modals.open_modal("hint", level_idx)
		return
	if act == "hint_one":
		_show_optimal_hint()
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
	if act == "next":
		if level_idx + 1 < GameData.levels.size():
			start_level(level_idx + 1)
		else:
			_handle_action("levels")
		return

	# Gameplay directional / orbit inputs
	if _demo_active:
		_stop_demo(true)
		return
	if picker.visible or modals.is_open() or is_win:
		return
	if act in ["U", "R", "D", "L", "Q", "E"]:
		_walk_route = ""
		if _busy:
			if act == "Q" or act == "E":
				_input_queue = [act]
			elif _input_queue.size() < 2:
				_input_queue.append(act)
			return
		var world_k: String = act if (act == "Q" or act == "E") else PuzzleEngine.screen_to_world_key(state, act)
		execute_world_key(world_k)


# ==============================================================================
# INPUT HANDLING: KEYBOARD + MOUSE + FULL GAMEPAD
# ==============================================================================
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke: InputEventKey = event
		if ke.keycode == KEY_Z:
			_undo_holding = ke.pressed
			if not ke.pressed:
				_undo_hold_timer = 0.0
		if not ke.pressed:
			return
		if ke.echo and ke.keycode not in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
			return
		_handle_key_press(ke.keycode)
	elif event is InputEventJoypadButton:
		var jb: InputEventJoypadButton = event
		if jb.button_index == JOY_BUTTON_B:
			_undo_holding = jb.pressed
			if not jb.pressed:
				_undo_hold_timer = 0.0
		if not jb.pressed:
			return
		_handle_gamepad_button(jb.button_index)
	elif event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event as InputEventMouseMotion)


func _handle_key_press(code: Key) -> void:
	if code == KEY_F:
		_handle_action("fullscreen")
		return
	if code == KEY_ESCAPE:
		_handle_action("menu")
		return

	if picker.visible:
		match code:
			KEY_Q: picker.change_island(-1)
			KEY_E: picker.change_island(1)
			KEY_LEFT, KEY_A: picker.navigate_dir(-1, 0)
			KEY_RIGHT, KEY_D: picker.navigate_dir(1, 0)
			KEY_UP, KEY_W: picker.navigate_dir(0, -1)
			KEY_DOWN, KEY_S: picker.navigate_dir(0, 1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: picker.confirm_selected()
			KEY_L, KEY_TAB: picker.toggle_overview_mode()
			KEY_Z, KEY_BACKSPACE: picker.closed.emit()
		return

	if modals.is_open():
		match code:
			KEY_UP, KEY_W: modals.cycle_focus(-1)
			KEY_DOWN, KEY_S, KEY_TAB: modals.cycle_focus(1)
			KEY_LEFT, KEY_A:
				if not modals.adjust_focused_slider(-1):
					modals.cycle_focus(-1)
			KEY_RIGHT, KEY_D:
				if not modals.adjust_focused_slider(1):
					modals.cycle_focus(1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: modals.confirm_focused()
			KEY_Z:
				if modals.current_modal == "victory":
					_handle_action("undo")
				else:
					modals.close_modal()
			KEY_R:
				if modals.current_modal == "victory":
					_handle_action("reset")
			KEY_L:
				_handle_action("levels")
		return

	match code:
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
		if picker.visible:
			picker.closed.emit()
		else:
			_handle_action("levels")
		return
	if btn == JOY_BUTTON_RIGHT_STICK:
		camera_rig.reset_peek()
		camera_rig.target_zoom = 1.0
		return

	if picker.visible:
		match btn:
			JOY_BUTTON_LEFT_SHOULDER: picker.change_island(-1)
			JOY_BUTTON_RIGHT_SHOULDER: picker.change_island(1)
			JOY_BUTTON_DPAD_LEFT: picker.navigate_dir(-1, 0)
			JOY_BUTTON_DPAD_RIGHT: picker.navigate_dir(1, 0)
			JOY_BUTTON_DPAD_UP: picker.navigate_dir(0, -1)
			JOY_BUTTON_DPAD_DOWN: picker.navigate_dir(0, 1)
			JOY_BUTTON_A: picker.confirm_selected()
			JOY_BUTTON_B: picker.closed.emit()
			JOY_BUTTON_Y: picker.toggle_overview_mode()
		return

	if modals.is_open():
		match btn:
			JOY_BUTTON_DPAD_UP: modals.cycle_focus(-1)
			JOY_BUTTON_DPAD_DOWN: modals.cycle_focus(1)
			JOY_BUTTON_DPAD_LEFT:
				if not modals.adjust_focused_slider(-1):
					modals.cycle_focus(-1)
			JOY_BUTTON_DPAD_RIGHT:
				if not modals.adjust_focused_slider(1):
					modals.cycle_focus(1)
			JOY_BUTTON_A: modals.confirm_focused()
			JOY_BUTTON_B:
				if modals.current_modal == "victory":
					_handle_action("undo")
				else:
					modals.close_modal()
			JOY_BUTTON_X:
				if modals.current_modal == "victory":
					_handle_action("reset")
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


func _handle_mouse_button(mb: InputEventMouseButton) -> void:
	if picker.visible or modals.is_open():
		return
	if mb.button_index == MOUSE_BUTTON_RIGHT:
		_rmb_dragging = mb.pressed
		camera_rig.set_mouse_peek_active(mb.pressed)
		return
	if mb.button_index == MOUSE_BUTTON_MIDDLE and mb.pressed:
		camera_rig.reset_peek()
		camera_rig.target_zoom = 1.0
		return
	if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
		camera_rig.adjust_zoom(-0.08)
		return
	if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
		camera_rig.adjust_zoom(0.08)
		return
	if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
		if _demo_active:
			_stop_demo(true)
			return
		_click_board_at(mb.position)


func _handle_mouse_motion(mm: InputEventMouseMotion) -> void:
	if _rmb_dragging:
		camera_rig.add_mouse_peek(mm.relative)
		return
	if picker.visible or modals.is_open() or _demo_active or is_win:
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
	return _active_board().pick_cell_from_ray(origin, dir_v)


func _click_board_at(screen_pos: Vector2) -> void:
	if _busy or is_win:
		return
	var i: int = _ray_pick_cell(screen_pos)
	if i == -999:
		return
	var m: Dictionary = state["worlds"][int(state["layer"])]

	# Clicked Golden Courtyard Drive Arrow
	if i <= -10 and int(state["layer"]) == 1:
		var d_arr: int = -10 - i
		var scr: String = PuzzleEngine.as_screen(state, d_arr)
		if PuzzleEngine.wall_push_key(state) == scr:
			_handle_action(scr)
		else:
			hud.show_notice(GameData.translate_msg("先站到实墙中间的箭头上"), 2.0)
		return

	# Clicked Golden Courtyard Door Sill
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
				hud.show_notice(GameData.translate_msg("先清出一条通往金门的路"), 2.0)
			else:
				_walk_route = String(pth) + PuzzleEngine.DIRS.substr(d_gate, 1)
		return

	if i < 0 or i == int(m["p"]):
		return

	# Clicked Cracked Rock -> push bomb if lined up
	if int(m["c"][i]) == -3:
		for d in range(4):
			if int(m["bomb"]) >= 0:
				var test_op: Dictionary = PuzzleEngine.command_for(state, PuzzleEngine.DIRS.substr(d, 1))
				if test_op.has("blast") and (test_op["blast"]["rocks"] as Array).has(i):
					execute_world_key(PuzzleEngine.DIRS.substr(d, 1))
					return
		hud.show_notice(GameData.translate_msg("裂岩需要炸弹才能炸开"), 2.0)
		return

	# Clicked Adjacent Pushable Object
	if i == int(m["b"]) or i == int(m["gold"]) or i == int(m["bomb"]) or int(m["c"][i]) > 0:
		for d in range(4):
			if PuzzleEngine.neighbor(m, int(m["p"]), d) == i:
				execute_world_key(PuzzleEngine.DIRS.substr(d, 1))
				return
		hud.show_notice(GameData.translate_msg("先到小院的开口旁" if i == int(m["gold"]) else "先走到方块旁边再推"), 2.0)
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
	# Keep real 3D Moonlight aligned with current orbital turn
	biome_env.update_moon_direction(camera_rig.current_turn)

	# Poll Gamepad Left/Right Analog Sticks & LT/RT Zoom Triggers
	_poll_gamepad_analog(delta)

	# Hold Z / Gamepad B to continuously rewind moves!
	if _undo_holding and not picker.visible and not modals.is_open() and not _demo_active:
		_undo_hold_timer += delta
		if _undo_hold_timer >= 0.42:
			_undo_hold_timer = 0.27
			if not history.is_empty():
				undo_move()

	# Advance current animation phase
	if not _cur_phase.is_empty():
		_phase_elapsed += delta
		var dur: float = maxf(0.001, float(_cur_phase["dur"]))
		var t: float = clampf(_phase_elapsed / dur, 0.0, 1.0)
		var p_type: String = String(_cur_phase["type"])

		if p_type == "enter" or p_type == "leave":
			camera_rig.dive_amount = sin(t * PI)
		elif p_type == "blast" and not bool(_cur_phase.get("crumbled", false)) and t >= 0.26:
			_cur_phase["crumbled"] = true
			AudioManager.play_sfx("crumble")
			InputGlyphs.rumble("blast")
			camera_rig.add_shake(0.75)
		elif p_type == "pulse" and _cur_phase.has("after"):
			if t >= 0.35 and int(_cur_phase.get("wave_note", 0)) > 0:
				var note: int = int(_cur_phase["wave_note"])
				var hits: int = int(_cur_phase.get("wave_hits", 1))
				_cur_phase["wave_note"] = 0
				AudioManager.play_sfx("wave", note)
				InputGlyphs.rumble("wave", 0.75 + float(note) * 0.14)
				camera_rig.add_shake(clampf(0.22 + float(note) * 0.08 + float(hits) * 0.05, 0.2, 0.72))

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
				execute_world_key(k, false)
		return

	# Click-to-walk BFS stepping
	if not _walk_route.is_empty() and not is_win and not picker.visible and not modals.is_open():
		var wk: String = _walk_route.substr(0, 1)
		_walk_route = _walk_route.substr(1)
		execute_world_key(wk, true)


func _poll_gamepad_analog(delta: float) -> void:
	var pads: PackedInt32Array = Input.get_connected_joypads()
	if pads.is_empty():
		return
	var dev: int = InputGlyphs.active_joy_id if pads.has(InputGlyphs.active_joy_id) else pads[0]

	# Right Stick -> 0-cost Free 3D Look Peek!
	var rs: Vector2 = Vector2(
		Input.get_joy_axis(dev, JOY_AXIS_RIGHT_X),
		Input.get_joy_axis(dev, JOY_AXIS_RIGHT_Y)
	)
	if not picker.visible and not modals.is_open():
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
	var dir_now: String = ""
	if Vector2(lx, ly).length() > 0.52:
		if absf(lx) > absf(ly):
			dir_now = "R" if lx > 0.0 else "L"
		else:
			dir_now = "D" if ly > 0.0 else "U"

	if dir_now.is_empty():
		_gp_dir_held = ""
		_gp_dir_timer = 0.0
		_gp_dir_initial = true
	elif dir_now != _gp_dir_held:
		_gp_dir_held = dir_now
		_gp_dir_timer = 0.0
		_gp_dir_initial = true
		_emit_stick_dir(dir_now)
	else:
		_gp_dir_timer += delta
		var threshold: float = 0.24 if _gp_dir_initial else 0.12
		if _gp_dir_timer >= threshold:
			_gp_dir_timer = 0.0
			_gp_dir_initial = false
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
			modals.cycle_focus(-1 if d_key == "U" else 1)
	else:
		_handle_action(d_key)
