extends SceneTree

func _initialize():
	call_deferred("_verify")

func _verify():
	var data = root.get_node("GameData")
	if data.levels.size() != 100 or data.islands.size() != 10 or data.routes_raw.size() != data.levels.size():
		quit(2)
		return
	if ProjectSettings.get_setting("application/config/version") != "@VERSION@":
		quit(3)
		return
	if ProjectSettings.get_setting("application/config/name") != "@TITLE@":
		quit(4)
		return
	if not ProjectSettings.has_setting("shader_globals/wsf_moon_time") or not ProjectSettings.has_setting("shader_globals/wsf_moon_ray") or not ProjectSettings.has_setting("shader_globals/wsf_moon_field"):
		printerr("Missing shared moonlight parameters")
		quit(5)
		return
	for asset in ["res://data/routes.json", "res://data/levels.json"]:
		if not FileAccess.file_exists(asset):
			printerr("Missing ", asset)
			quit(5)
			return
	for asset in ["res://assets/fonts/ark_pixel_12px_zh_cn.ttf", ProjectSettings.get_setting("application/config/icon"),
				  "res://shaders/moon_dapple.gdshaderinc", "res://shaders/kitten.gdshader",
				  "res://shaders/moon_rays.gdshader", "res://shaders/moon_slate.gdshader", "res://shaders/harbor_stone.gdshader",
				  "res://shaders/lagoon.gdshader", "res://shaders/ice_tile.gdshader",
				  "res://assets/audio/sfx/blast.wav", "res://shaders/light_shaft.gdshader",
				  "res://assets/models/keeper_statue.glb", "res://assets/models/quay_lantern.glb",
				  "res://assets/models/sunwake_beacon.glb", "res://assets/ui/kitten.png",
				  "res://assets/ui/moonrise.png", "res://assets/ui/drop_zh.svg", "res://assets/ui/drop_en.svg", "res://assets/ui/drop_caption.svg"]:
		if load(asset) == null:
			printerr("Cannot load ", asset)
			quit(6)
			return
	for island in 10:
		if load("res://assets/models/shoals/shore_%02d.glb" % island) == null:
			printerr("Missing shore for island ", island)
			quit(6)
			return
	data.prefs["bgm_enabled"] = false
	data.prefs["sfx_enabled"] = false
	if data.cleared_count() != 0 or data.Awards.BOOK.has("ALL_STARS"):
		printerr("Expected a fresh completion-only profile")
		quit(8)
		return
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	if not game.title_screen.active or not game.state.is_empty() or game.hud.visible:
		printerr("Expected title on startup")
		quit(9)
		return
	if game.title_screen._logo_rect(true).size != Vector2(384, 108) or game.title_screen._logo_rect(false).size != Vector2(384, 78):
		printerr("Pixel wordmarks have the wrong scale in this pack")
		quit(25)
		return
	game.title_screen.action_requested.emit("play")
	if not game.story.visible or data.developer_available():
		printerr("Expected the prologue and no developer controls in retail")
		quit(24)
		return
	game.story.skip()
	await process_frame
	if not game.picker.visible or not game.picker.is_zoomed() or game.picker.island_id != 0 or game.picker.selected_level != 0 \
			or game.transition.visible or not game.state.is_empty() or data.prefs.started:
		printerr("Expected a fresh start to land on the first island before entering any puzzle")
		quit(10)
		return
	game.picker.btn_home.pressed.emit()
	if not game.title_screen.active or game.picker.visible or data.prefs.started:
		printerr("Returning home from the first island created a save or lost the title")
		quit(28)
		return
	game.title_screen.action_requested.emit("play")
	if not game.picker.visible or not game.picker.is_zoomed() or game.story.visible:
		printerr("First island did not reopen after returning home")
		quit(28)
		return
	for zoomed in [true, false]:
		game.picker.island_canvas._process(1.0)
		for key in [KEY_Q, KEY_E]:
			game._handle_key_press(key)
			if game.picker.is_zoomed() != zoomed or game.picker.island_id != 0 or game.picker.selected_level != 0:
				printerr("A rotation key changed the map in the retail build")
				quit(30)
				return
		if zoomed:
			game.picker.go_back()
	game.picker.island_canvas.island_clicked.emit(1)
	game.picker.island_canvas._process(1.0)
	if game.picker.island_id != 1 or not game.picker.is_zoomed() or game.transition.visible or not game.state.is_empty():
		printerr("Clicking the second island should zoom in and wait for a stage")
		quit(22)
		return
	game.picker.go_back()
	game.picker.island_canvas._process(1.0)
	game.picker.island_canvas.island_clicked.emit(9)
	if game.picker.is_zoomed():
		printerr("Locked island opened")
		quit(23)
		return
	game.picker.level_selected.emit(data.levels.size() - 1)
	if data.developer_mode or game.transition.visible or data.is_level_unlocked(20):
		printerr("Locked map bypass")
		quit(21)
		return
	# A retail build can arrive at the final island only with earned lights.
	for n in int(data.FINALE_LANTERNS) - data.FINALE_TRIALS:
		data.prefs.record[str(n)] = true
	for n in data.FINALE_TRIALS:
		data.prefs.record[str(data.levels.size() - data.PER_ISLAND + n)] = true
	game.picker.refresh()
	game.picker.confirm_selected()
	game.picker.island_canvas._process(1.0)
	game.picker.island_canvas.stage_clicked.emit(data.levels.size() - 1)
	if not game.transition.visible or game.transition.heading != data.level_name(99):
		printerr("Missing stage title")
		quit(11)
		return
	for tick in 60:
		game._process(1.0 / 30.0)
	if game.level_idx != data.levels.size() - 1 or game.state.is_empty() or game.picker.visible:
		quit(11)
		return
	var languages: Array = data.Store.LANGUAGE_NAMES.keys()
	for lang in languages:
		if lang not in ["zh", "en"] and data._catalogue(lang).is_empty():
			printerr("Missing language pack ", lang)
			quit(24)
			return
	for level in data.levels.size():
		data.prefs.record[str(level)] = true
		data.prefs.lang = languages[level % languages.size()]
		game.start_level(level)
		await process_frame
		if game.level_idx != level or game.state.worlds.is_empty():
			printerr("Level failed to load: ", level + 1)
			quit(7)
			return
	# Open from the last stage, including a non-zero island and stop.
	game.hud.btn_levels.pressed.emit()
	if not game.picker.visible or not game.picker.is_zoomed() or game.picker.island_canvas.zoom_progress != 1.0 \
			or game.picker.island_id != data.island_for(game.level_idx) or game.picker.selected_level != game.level_idx:
		printerr("The in-game picker did not start on the current island and level")
		quit(32)
		return
	game._handle_key_press(KEY_ESCAPE)
	if not game.picker.visible or game.picker.is_zoomed():
		printerr("Back from the active island should show the overview")
		quit(32)
		return
	game._handle_key_press(KEY_ESCAPE)
	if game.picker.visible or not game.hud.visible or game.level_idx != data.levels.size() - 1:
		printerr("Back from the overview lost the active stage")
		quit(32)
		return
	if not _verify_tide_gate(game):
		printerr("Level 21 needs one water shadow on the ground beyond the step")
		quit(29)
		return
	if not _verify_far_bank(game):
		printerr("Level 22 click-to-walk failed to cross the portal and rewind")
		quit(31)
		return
	# Exercise the exported scripts and resources, not only the source project.
	data.developer_mode = false
	data.prefs.record = {"0": true, "1": true, "2": true}
	data.prefs.reduced = false
	game.start_level(3)
	await process_frame
	if not _verify_look(game):
		printerr("Level 4 shadow cue or optional free observation failed in retail")
		quit(26)
		return
	data.prefs.record["3"] = true
	if not _verify_shadow_lesson(game):
		printerr("The water landing did not track the perch in the exported game")
		quit(23)
		return
	if not _verify_deck(game):
		printerr("Packaged rotation lesson, undo or ledge lighting failed in levels 3 / 5")
		quit(27)
		return
	game.start_level(2)
	game.execute_world_key("Q")
	var stream := false
	var splash := false
	for tick in 120:
		if not game._busy:
			break
		if game.board_outer._shadow_flow.multimesh.visible_instance_count > 0:
			var phase = game._cur_phase.get("type", "")
			stream = stream or phase == "link"
			splash = splash or phase == "pulse"
		game._process(1.0 / 30.0)
		game.camera_rig._process(1.0 / 30.0)
	if not stream or not splash or game._busy or game.board_outer._shadow_flow.multimesh.visible_instance_count != 0:
		printerr("Shadow stream or impact failed in level 3")
		quit(12)
		return
	# The alternate left push from Chasing Light must still have a hint
	# all the way to victory in both exported resource packs.
	data.prefs.record = {"10": true}
	game.start_level(11)
	for n in 50:
		if game.is_win:
			break
		var key: String = "ULLL".substr(n, 1) if n < 4 else data.get_optimal_hint(game.state, 11)
		if key.length() != 1:
			printerr("Missing hint after the alternate drop")
			quit(13)
			return
		game.execute_world_key(key)
		for tick in 150:
			if not game._busy:
				break
			game._process(1.0 / 30.0)
			game.camera_rig._process(1.0 / 30.0)
		if n == 3 and (game.state.worlds[0].b != 18 or game.state.worlds[0].c[18] != -1):
			printerr("Fire did not fall onto the crystal in level 12")
			quit(14)
			return
	if not game.is_win or not data.is_cleared(11) or data.cleared_count() != 2:
		printerr("Alternate route did not clear exactly level 12")
		quit(15)
		return
	for tick in 90:
		game._process(1.0 / 30.0)
		game.picker._process(1.0 / 30.0)
	if not game.picker.visible or game.picker.is_travelling() or game.picker.selected_level != 12 or data.resume_level() != 12:
		printerr("Map and resume should select level 13 after clearing level 12")
		quit(19)
		return
	for n in data.lights_required(5):
		data.prefs.record[str(n)] = true
	data.prefs.record["50"] = true
	for level in range(51, 55):
		game.start_level(level)
		if game.board_outer._echo_drop == null:
			printerr("Missing echo on level ", level + 1)
			quit(16)
			return
		for key in String(data.get_level(level).solution):
			game.execute_world_key(key)
			for tick in 150:
				if not game._busy:
					break
				game._process(1.0 / 30.0)
				game.camera_rig._process(1.0 / 30.0)
		if not game.is_win:
			printerr("Echo solution failed on level ", level + 1)
			quit(17)
			return
	game.start_level(51)
	for key in "UREE":
		game.execute_world_key(key)
		for tick in 150:
			if not game._busy:
				break
			game._process(1.0 / 30.0)
			game.camera_rig._process(1.0 / 30.0)
	game.undo_move()
	for tick in 60:
		if not game._busy:
			break
		game._process(1.0 / 30.0)
		game.camera_rig._process(1.0 / 30.0)
	var restored: Dictionary = data.restore_session(51)
	if game._busy or game.state.steps != 3 or game.state.view != 1 or restored.get("state") != game.state or not is_equal_approx(game.camera_rig.current_turn, 1.0):
		printerr("Undo failed to rewind exactly one turn or lost the echo")
		quit(18)
		return
	var profile: Dictionary = data.store.read(data.Store.PROGRESS)
	if data.cleared_count() != data.lights_required(5) + 5 or profile.get("record") != data.prefs.record or profile.has("best_stars") or profile.has("bests"):
		printerr("Exported completion record did not survive the save")
		quit(19)
		return
	data.prefs.record.merge({"30": true, "31": true, "33": true})
	if not _verify_courtyard(game):
		printerr("Courtyard crossing or its undo failed in the exported game")
		quit(20)
		return
	game.queue_free()
	await process_frame
	print("PACKED_LEVELS_OK 100/100")
	quit()

# Sample the shipped scenes during actual traversal in both directions.
# A transfer must have intermediate frames and correctly switch the minimap.
func _settle(game: Node) -> int:
	var frames := 0
	for tick in 300:
		if not game._busy:
			return frames
		game._process(1.0 / 60.0)
		game.camera_rig._process(1.0 / 60.0)
		if not game.camera_rig.camera.global_transform.is_finite() or game.camera_rig.camera.size <= 0.0:
			return -1
		frames += 1
	return -1


func _verify_far_bank(game: Node) -> bool:
	game.start_level(21)
	var before: Dictionary = game.state.duplicate(true)
	var board = game.board_outer
	var tile: Vector3 = board.to_global(board.cell_to_local(before.worlds[0], 30))
	game._click_board_at(game.camera_rig.camera.unproject_position(tile) * game.pixel_container.scale)
	for cell in [41, 30]:
		game._process(1.0 / 60.0)
		if _settle(game) < 1 or game.state.worlds[0].p != cell or game.state.pushes != 0:
			return false
	for step in 2:
		game.undo_move()
		_settle(game)
	return game._walk_route.is_empty() and game.state == before


func _verify_courtyard(game: Node) -> bool:
	# L31 has a gate one step to the north. Enter, walk back through it,
	# rewind both crossings and compare both complete board snapshots.
	game.start_level(30)
	var outside: Dictionary = game.state.duplicate(true)
	game.execute_world_key("U")
	if _settle(game) < 3 or game.state.layer != 1 or not game.hud.pip_frame.visible:
		return false
	var inside: Dictionary = game.state.duplicate(true)
	game.execute_world_key("D")
	if _settle(game) < 3 or game.state.layer != 0 or game.hud.pip_frame.visible or game.state.steps != 2:
		return false
	game.undo_move()
	if _settle(game) < 3 or game.state != inside or not game.hud.pip_frame.visible:
		return false
	game.undo_move()
	if _settle(game) < 3 or game.state != outside or game.hud.pip_frame.visible:
		return false
	# Reproduce both reported gate positions using the shipped campaign.
	game.start_level(31)
	for key in "DLU":
		game.execute_world_key(key)
		if _settle(game) < 1:
			return false
	if game.state.layer != 1 or game.state.worlds[0].gold != 15 or game.state.worlds[1].p != 1:
		return false
	game.start_level(34)
	for key in "URULULLDDDUUURD":
		game.execute_world_key(key)
		if _settle(game) < 1:
			return false
	var ledge: Dictionary = game.state.duplicate(true)
	game.execute_world_key("L")
	return ledge.worlds[0].p == 9 and ledge.worlds[0].gold == 8 and not game._busy and game.state == ledge


func _verify_shadow_lesson(game: Node) -> bool:
	game.start_level(1)
	if not game.hud._lesson_landed or game.hud._lesson_height != 1:
		return false
	var tip: Rect2 = game.hud.lbl_subtitle.get_rect()
	var crystal: Vector3 = game.board_outer._water_node.global_position + Vector3.UP * 0.5
	var center: Vector2 = game.camera_rig.camera.unproject_position(crystal) * game.pixel_container.scale
	if not game.hud.lbl_subtitle.visible or tip.end.y >= center.y or absf(tip.get_center().x - center.x) > 3.0:
		return false
	game.execute_world_key("U")
	if _settle(game) < 1 or game.hud.lbl_subtitle.visible or not game.hud.lbl_banner.visible:
		return false
	game.start_level(3)
	for key in "RUUERQ":
		game.execute_world_key(key)
		if _settle(game) < 1:
			return false
	if not _landing_at(game, 2, 50):
		return false
	game.execute_world_key("R")
	if _settle(game) < 1 or not _landing_at(game, 1, 42):
		return false
	game.undo_move()
	if _settle(game) < 1 or not _landing_at(game, 2, 50):
		return false
	game.start_level(4)
	if game.hud._lesson_height >= 0 or game.board_outer.teach_shadow:
		return false
	# The first meeting should be on an empty floor tile, unlike L4.
	for key in "LUQ":
		game.execute_world_key(key)
		if _settle(game) < 1:
			return false
	game.execute_world_key("Q")
	for tick in 90:
		if game._cur_phase.get("type") == "link":
			var wave: Dictionary = game._cur_phase.op.frame.waves[0]
			return wave.meet == 9 and _settle(game) > 0
		game._process(1.0 / 60.0)
	return false


func _landing_at(game: Node, height: int, cell: int) -> bool:
	if game.hud._lesson_height != height or not game.hud._lesson_landed:
		return false
	var board = game.board_outer
	var target: Vector3 = board.cell_to_local(game.state.worlds[0], cell)
	for pool in board._shadow_pool:
		if pool.visible and pool.material_override.get_shader_parameter("show_landing"):
			return pool.position.distance_to(target) < 0.05
	return false


# Send a full gesture through the same viewport, HUD and input router as a player.
func _verify_look(game) -> bool:
	var hud = game.hud
	if not hud.lbl_subtitle.is_visible_in_tree() or not hud.lbl_banner.visible or hud._lesson_height != 2:
		return false
	for node in hud.get_children():
		if node is Label and node.visible and node not in [hud.lbl_banner, hud.lbl_subtitle]:
			return false
	var before: Dictionary = game.state.duplicate(true)
	var at := root.get_visible_rect().get_center()
	var press := InputEventMouseButton.new()
	press.position = at
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	root.push_input(press, true)
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.position = at + Vector2(200, 0)
	motion.relative = motion.position - at
	root.push_input(motion, true)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = motion.position
	release.pressed = false
	root.push_input(release, true)
	if game.camera_rig.camera_offset != 1 or not hud.lbl_subtitle.visible:
		return false
	game.camera_rig.recenter()
	return game.camera_rig.camera_offset == 0 and game.state == before and game.history.is_empty() and not game._busy


# Recreate the player's right push in lesson 3 via actual keyboard bindings.
func _verify_deck(game: Node) -> bool:
	game.start_level(2)
	if not game.hud._teach_turn or game.hud.flank_left_btn.coach <= 0.0 or game.hud.flank_right_btn.coach <= 0.0:
		return false
	var pose: Transform3D = game.camera_rig.camera.global_transform
	var light: Basis = game.biome_env.moon_light.basis
	for key in [KEY_E, KEY_Q, KEY_Q, KEY_E, KEY_UP, KEY_RIGHT]:
		game._handle_key_press(key)
		if _settle(game) < 1 or not pose.is_equal_approx(game.camera_rig.camera.global_transform):
			return false
		if game.hud._teach_turn or not light.is_equal_approx(game.biome_env.moon_light.basis):
			return false
		if game.state.steps == 1 and not game.turntable.global_basis.x.is_equal_approx(Vector3.BACK):
			return false
	if game.state.steps != 6 or game.state.worlds[0].b != 32 or not game.hud._lesson_landed:
		return false
	if game.hud._lesson_reach != 1 or not _single_water_at(game, 41) or not game.board_outer._beam_pool[0].visible:
		return false
	game._handle_key_press(KEY_Z)
	if _settle(game) < 1 or game.state.steps != 5 or game.state.worlds[0].b != 31 or game.hud._lesson_reach != 2 or not _single_water_at(game, 49):
		return false
	game.start_level(4)
	for key in [KEY_E, KEY_E, KEY_RIGHT, KEY_DOWN, KEY_LEFT, KEY_UP, KEY_LEFT]:
		game._handle_key_press(key)
		if _settle(game) < 1:
			return false
	return game.state.worlds[0].b == 24 and _single_water_at(game, 10)


# Inspect the actual marks, including any drawn outside the normal pool.
# A clipped shaft above the intervening step must not create a second shadow.
func _single_water_at(game: Node, cell: int) -> bool:
	var board = game.board_outer
	var target: Vector3 = board.cell_to_local(game.state.worlds[0], cell)
	var count := 0
	for mark: MeshInstance3D in board.shadows_root.get_children():
		if mark.is_queued_for_deletion() or not mark.visible:
			continue
		var mat := mark.material_override as ShaderMaterial
		if mat.get_shader_parameter("is_water") and mat.get_shader_parameter("fade") > 0.0:
			if mark.position.distance_to(target) > 0.04:
				return false
			count += 1
	return count == 1


func _verify_tide_gate(game: Node) -> bool:
	game.start_level(20)
	if game.level_idx != 20:
		return false
	for key in [KEY_UP, KEY_UP, KEY_RIGHT, KEY_DOWN, KEY_LEFT, KEY_LEFT]:
		game._handle_key_press(key)
		if _settle(game) < 1:
			return false
	var room: Dictionary = game.state.worlds[0]
	return room.p == 28 and room.b == 39 and room.z[48] == 1 and _single_water_at(game, 57)
