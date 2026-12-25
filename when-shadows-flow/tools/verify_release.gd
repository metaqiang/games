extends SceneTree

func _initialize():
	call_deferred("_verify")

func _verify():
	var data = root.get_node("GameData")
	if data.levels.size() != 50 or data.islands.size() != 10 or data.routes_raw.size() != data.levels.size():
		quit(2)
		return
	if ProjectSettings.get_setting("application/config/version") != "@VERSION@":
		quit(3)
		return
	if ProjectSettings.get_setting("application/config/name") != "@TITLE@":
		quit(4)
		return
	for asset in ["res://data/routes.json", "res://data/levels.json"]:
		if not FileAccess.file_exists(asset):
			printerr("Missing ", asset)
			quit(5)
			return
	for asset in ["res://assets/fonts/ark_pixel_12px_zh_cn.ttf", ProjectSettings.get_setting("application/config/icon"),
				  "res://assets/audio/sfx/blast.wav", "res://shaders/light_shaft.gdshader",
				  "res://assets/models/sprout_toy.glb", "res://assets/ui/kitten.png"]:
		if load(asset) == null:
			printerr("Cannot load ", asset)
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
	game.title_screen.action_requested.emit("play")
	await process_frame
	if not game.picker.visible or not game.picker.is_zoomed() or game.picker.island_id != 0 or game.picker.selected_level != 0 \
			or game.transition.visible or not game.state.is_empty() or data.prefs.started:
		printerr("Expected a fresh start to land on the first island before entering any puzzle")
		quit(10)
		return
	game.picker.go_back()
	game.picker.island_canvas._process(1.0)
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
	if data.developer_mode or game.transition.visible or data.is_level_unlocked(10):
		printerr("Locked map bypass")
		quit(21)
		return
	# Test the actual developer switch on standalone packs. In Steam staging
	# only the ordinary, earned path may open the last island.
	if data.developer_available():
		data.developer_mode = true
	else:
		for n in int(data.FINALE_LANTERNS) - data.FINALE_TRIALS:
			data.prefs.record[str(n)] = true
		for n in data.FINALE_TRIALS:
			data.prefs.record[str(data.levels.size() - data.PER_ISLAND + n)] = true
	game.picker.refresh()
	game.picker.confirm_selected()
	game.picker.island_canvas._process(1.0)
	game.picker.island_canvas.stage_clicked.emit(data.levels.size() - 1)
	if not game.transition.visible or game.transition.heading != data.level_name(49):
		printerr("Missing stage title")
		quit(11)
		return
	for tick in 60:
		game._process(1.0 / 30.0)
	if game.level_idx != data.levels.size() - 1 or game.state.is_empty() or game.picker.visible:
		quit(11)
		return
	for level in data.levels.size():
		data.prefs.lang = "en" if level % 2 else "zh"
		game.start_level(level)
		await process_frame
		if game.level_idx != level or game.state.worlds.is_empty():
			printerr("Level failed to load: ", level + 1)
			quit(7)
			return
	# Exercise the exported scripts and resources, not only the source project.
	data.developer_mode = false
	data.prefs.record = {}
	data.prefs.reduced = false
	if not _verify_shadow_lesson(game):
		printerr("The water landing did not track the perch in the exported game")
		quit(23)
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
	game.start_level(6)
	for n in 50:
		if game.is_win:
			break
		var key: String = "ULLL".substr(n, 1) if n < 4 else data.get_optimal_hint(game.state, 6)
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
			printerr("Fire did not fall onto the crystal in level 7")
			quit(14)
			return
	if not game.is_win or not data.is_cleared(6) or data.cleared_count() != 1:
		printerr("Alternate route did not clear exactly level 7")
		quit(15)
		return
	for tick in 90:
		game._process(1.0 / 30.0)
		game.picker._process(1.0 / 30.0)
	if not game.picker.visible or game.picker.is_travelling() or game.picker.selected_level != 7:
		printerr("Missing automatic walk to the next stage")
		quit(19)
		return
	for n in data.lights_required(5):
		data.prefs.record[str(n)] = true
	for level in range(26, 30):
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
	game.start_level(26)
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
	var restored: Dictionary = data.restore_session(26)
	if game._busy or game.state.steps != 3 or game.state.view != 1 or restored.get("state") != game.state or not is_equal_approx(game.camera_rig.current_turn, 1.0):
		printerr("Undo failed to rewind exactly one turn or lost the echo")
		quit(18)
		return
	var profile: Dictionary = data.store.read(data.Store.PROGRESS)
	if data.cleared_count() != data.lights_required(5) + 4 or profile.get("record") != data.prefs.record or profile.has("best_stars") or profile.has("bests"):
		printerr("Exported completion record did not survive the save")
		quit(19)
		return
	if not _verify_courtyard(game):
		printerr("Courtyard crossing or its undo failed in the exported game")
		quit(20)
		return
	game.queue_free()
	await process_frame
	print("PACKED_LEVELS_OK 50/50")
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


func _verify_courtyard(game: Node) -> bool:
	# L16 has a gate one step to the north. Enter, walk back through it,
	# rewind both crossings and compare both complete board snapshots.
	game.start_level(15)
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
	game.start_level(16)
	for key in "DLU":
		game.execute_world_key(key)
		if _settle(game) < 1:
			return false
	if game.state.layer != 1 or game.state.worlds[0].gold != 15 or game.state.worlds[1].p != 1:
		return false
	game.start_level(19)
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
