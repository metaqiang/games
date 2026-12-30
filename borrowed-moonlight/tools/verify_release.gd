extends SceneTree

func _initialize():
	call_deferred("_verify")

func _verify():
	var data = root.get_node("GameData")
	var notices := FileAccess.get_file_as_string("res://Notices.txt")
	if not "Godot Engine contributors" in notices or not "Ark Pixel Font" in notices:
		printerr("Missing bundled engine or font notices")
		quit(5)
		return
	if data.levels.size() != 81 or data.islands.size() != 9 or data.routes_raw.size() != data.levels.size():
		quit(2)
		return
	# Use the rules and hint tables from the extracted pack itself.
	var rules = load("res://scripts/core/puzzle_engine.gd")
	var demo := "@CHANNEL@" == "playtest"
	for file in ["bonus", "bonus_i18n"]:
		if FileAccess.file_exists("res://data/%s.json" % file) != demo:
			printerr("Wrong bonus content in ", OS.get_user_data_dir())
			quit(2)
			return
	for level: Dictionary in data.levels:
		if demo:
			var included := int(level.id) < 9 or (int(level.id) >= 18 and int(level.id) < 27)
			if data.is_in_edition(level.id) != included or level.has("map") != included:
				printerr("Wrong edition map ", level.id)
				quit(2)
				return
			if not included:
				if level.size() != 4 or not data.routes_raw[int(level.id)].is_empty():
					printerr("Retail-only puzzle or route in Demo ", level.id)
					quit(2)
					return
				continue
		var board: Dictionary = rules.initial(level)
		var hold: Dictionary = board
		var total := "".join(level.map).count("1") + "".join(level.get("inside", [])).count("1")
		for turn in "QQQQEEEE":
			hold = rules.command_for(hold, turn).state
			if rules.remaining(hold) != total:
				printerr("Opening rotation put out a fire in level ", level.id + 1)
				quit(2)
				return
		for step in String(level.solution).length():
			var key: String = data.get_optimal_hint(board, level.id)
			var op: Dictionary = rules.command_for(board, key) if key.length() == 1 else {}
			if not op.has("state"):
				printerr("Broken packaged hint in level ", level.id + 1)
				quit(2)
				return
			board = op.state
		if rules.remaining(board) != 0:
			printerr("Packaged solution left fire in level ", level.id + 1)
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
	var expected_files: Dictionary = @PACKED_DATA@
	for asset: String in expected_files:
		if not FileAccess.file_exists(asset) or FileAccess.get_sha256(asset) != expected_files[asset]:
			printerr("Missing or outdated packaged data: ", asset)
			quit(5)
			return
	for asset in ["res://assets/fonts/ark_pixel_12px_zh_cn.ttf", ProjectSettings.get_setting("application/config/icon"),
				  "res://shaders/beam_volume.gdshaderinc",
				  "res://shaders/moon_dapple.gdshaderinc", "res://shaders/kitten.gdshader",
				  "res://shaders/moon_rays.gdshader", "res://shaders/moon_slate.gdshader", "res://shaders/harbor_stone.gdshader", "res://shaders/moon_casket.gdshader",
				  "res://shaders/lagoon.gdshader", "res://shaders/ice_tile.gdshader",
				  "res://assets/audio/sfx/blast.wav", "res://assets/audio/sfx/rewind.wav", "res://shaders/light_shaft.gdshader",
				  "res://assets/models/moon_dial.glb", "res://shaders/rewind.gdshader",
				  "res://assets/models/moonwalk.glb", "res://shaders/pause_veil.gdshader",
				  "res://assets/models/tide_relay.glb",
				  "res://assets/models/keeper_statue.glb", "res://assets/models/quay_lantern.glb",
				  "res://shaders/title_moonwell.gdshader", "res://shaders/distant_coast.gdshader", "res://shaders/harbour_watch.gdshader", "res://assets/models/moon_blossom.glb",
				  "res://assets/models/sunwake_beacon.glb", "res://assets/ui/kitten.png",
				  "res://assets/ui/moonrise.png", "res://assets/ui/drop_zh.svg", "res://assets/ui/drop_en.svg", "res://assets/ui/drop_caption.svg"]:
		if load(asset) == null:
			printerr("Cannot load ", asset)
			quit(6)
			return
	for theme in data.islands:
		var island := int(theme.previous_id)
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
	var launch = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(launch)
	await process_frame
	if not launch.has_node("Studio/Finbone") or launch.has_node("Main"):
		printerr("Missing Finbone opening in packaged game")
		quit(9)
		return
	_press_key(KEY_ESCAPE)
	for tick in 42:
		await process_frame
		if not launch.has_node("Studio"):
			break
	var game = launch.get_node_or_null("Main")
	if not game or launch.has_node("Studio") or not game.can_process() or game.modals.is_open():
		printerr("Studio skip did not hand off cleanly to game")
		quit(9)
		return
	if not game.title_screen.active or not game.state.is_empty() or game.hud.visible:
		printerr("Expected title on startup")
		quit(9)
		return
	var score = load("res://assets/audio/bgm/moonport.mp3")
	if not score is AudioStreamMP3 or score.get_length() < 30.0:
		printerr("Title score missing from release")
		quit(25)
		return
	var stage = game.title_screen._stage
	if not is_instance_valid(stage.cat) or not is_instance_valid(stage.eye) or not stage.own_world_3d:
		printerr("Missing animated cat or isolated quay in this pack")
		quit(25)
		return
	if game.title_screen._logo_rect(true).size != Vector2(384, 156) or game.title_screen._logo_rect(false).size != Vector2(384, 78):
		printerr("Pixel wordmarks have the wrong scale in this pack")
		quit(25)
		return
	_press_key(KEY_ESCAPE)
	await process_frame
	await process_frame
	var credit: Control = game.modals.content_vb.find_child("StudioCredit", true, false)
	if not credit or credit.get_child_count() != 2 or not credit.get_child(0) is TextureRect \
			or credit.get_child(0).texture == null or credit.get_child(0).texture.get_size() != Vector2(24, 24) \
			or not credit.get_child(1).text.begins_with("Finbone") \
			or credit.get_child(0).get_global_rect().end.x >= credit.get_child(1).global_position.x \
			or not root.get_visible_rect().encloses(credit.get_global_rect()):
		printerr("Missing or misplaced Finbone credit")
		quit(25)
		return
	var stamp := "Finbone · " + (str(data.demo_label()) + " " if demo else "") + "v@VERSION@"
	var shown := " ".join(String(credit.get_child(1).text).split(" ", false))
	if shown != stamp or game.modals.current_modal != "pause":
		printerr("Unexpected pause version or channel")
		quit(25)
		return
	_press_key(KEY_ESCAPE)
	if not await _verify_channel(game, data):
		printerr("Unexpected settings or developer access in @CHANNEL@")
		quit(24)
		return
	print("CHANNEL_OK @CHANNEL@")
	data.prefs.reduced = false
	for step in game.title_screen.STEPS:
		_press_key(KEY_RIGHT)
		game.title_screen._process(0.18)
	if not game.story.visible:
		printerr("Expected the prologue on first play")
		quit(24)
		return
	for frame in 60:
		game._process(1.0 / 30.0)
	if game.title_screen.visible or game.story.page != 0 or game.story.get_node("Narration").modulate.a < 1.0:
		printerr("The opening did not settle on the first illustrated page")
		quit(24)
		return
	var opening_pages := 5 if demo else 6
	if game.story._page_count() != opening_pages or game.story.DIALOGUE.size() - game.story.PROLOGUE_PAGES != 1:
		printerr("Unexpected number of prologue or ending pages")
		quit(24)
		return
	# Drive the same arrow keys as a player. Going back must stop at the
	# first page, not fall through to the title or wrap to the ending.
	_press_key(KEY_LEFT)
	for page: int in opening_pages:
		if page > 0:
			var start: float = game.story._shot
			var elapsed: float = game.story.clock
			_press_key(KEY_RIGHT)
			if game.story._shot != start or game.story.clock != elapsed:
				printerr("Prologue cut or restarted on page ", page + 1)
				quit(24)
				return
			for frame: int in 10:
				game._process(1.0 / 30.0)
			if game.story._shot <= start or game.story._shot >= page or game.story.clock <= elapsed:
				printerr("Missing continuous camera motion on page ", page + 1)
				quit(24)
				return
			for frame: int in 40:
				game._process(1.0 / 30.0)
		await process_frame
		var caption = game.story.get_node_or_null("Narration")
		if game.story.page != page or not is_equal_approx(game.story._shot, float(page)) \
				or caption == null or not caption.is_visible_in_tree() or caption.modulate.a < 1.0 or caption.text.is_empty() \
				or caption.text != game.story.accessibility_name or not caption.get_rect().has_area() \
				or caption.get_rect().end.y >= game.story.skip_rect().get_center().y - 44:
			printerr("Missing or clipped prologue caption on page ", page + 1)
			quit(24)
			return
	_press_key(KEY_LEFT)
	if not game.story.visible or game.story.page != opening_pages - 2 or game.story.is_last_page():
		printerr("Left arrow failed to return from the last prologue page")
		quit(24)
		return
	_press_key(KEY_RIGHT)
	if not game.story.visible or not game.story.is_last_page():
		printerr("Revisiting the last opening page prematurely dismissed the prologue")
		quit(24)
		return
	_press_key(KEY_RIGHT)
	await process_frame
	if not game.picker.visible or not game.picker.is_zoomed() or game.picker.island_id != 0 or game.picker.selected_level != 0 \
			or game.transition.visible or not game.state.is_empty() or data.prefs.session.has("level"):
		printerr("Expected a fresh start to land on the first island before entering any puzzle")
		quit(10)
		return
	if not game.picker.island_canvas.first_flight or game.picker.island_canvas.zoom_progress > 0.0:
		printerr("Missing first look at the archipelago")
		quit(28)
		return
	game.picker._arrival.custom_step(1.95)
	if game.picker.island_canvas.zoom_progress <= 0.0 or game.picker.island_canvas.zoom_progress >= 1.0:
		printerr("Missing descent to Tideport")
		quit(28)
		return
	game.picker._arrival.custom_step(1.0)
	game._process(0.05)
	if game.story.visible or not game.picker.visible or game.picker.station_level() != 0 \
			or not data.story_seen("prologue") or (not demo and not data.story_seen("island_0")):
		printerr("Tideport must hand control directly to the first lamp")
		quit(28)
		return
	_press_key(KEY_RIGHT)
	_press_key(KEY_ENTER)
	if game.picker.station_level() != -1 or game.transition.visible:
		printerr("Walking between lamps opened a puzzle")
		quit(28)
		return
	game._save_before_quit()
	data.load_save()
	game._resume_journey()
	if not game.picker.visible or game.picker.station_level() != -1 or game.story.visible:
		printerr("Could not resume at a path tile")
		quit(28)
		return
	_press_key(KEY_LEFT)
	for zoomed in [true, false]:
		game.picker.island_canvas._process(1.0)
		for key in [KEY_Q, KEY_E]:
			game._handle_key_press(key)
			if game.picker.is_zoomed() != zoomed or game.picker.island_id != 0 or game.picker.selected_level != 0:
				printerr("A rotation key changed the map in the exported build")
				quit(30)
				return
		if zoomed:
			_press_key(KEY_ESCAPE)
			if game.modals.is_open() or not game.picker.visible or game.picker.is_zoomed():
				printerr("Esc skipped the overview")
				quit(30)
				return
		else:
			_press_key(KEY_ESCAPE)
			if game.modals.current_modal != "pause" or not game.modals.content_vb.find_child("load_game", true, false):
				printerr("Esc failed to show the pause menu with an existing save")
				quit(30)
				return
			_press_key(KEY_ESCAPE)
	if data.CHAPTERS != [0, 2, 1, 3, 4, 5, 6, 7, 8] or data.level_number(18) != 10 or data.level_number(9) != 19 or data.level_number(54) != 55:
		printerr("Bridge, courtyard or reef chapters out of order")
		quit(22)
		return
	for i in data.lights_required(2):
		data.prefs.record[str(i)] = true
	game.picker.refresh()
	if not data.is_island_unlocked(2) or data.is_island_unlocked(1):
		printerr("Five lanterns must open the bridge island only")
		quit(22)
		return
	game.picker.island_canvas.island_clicked.emit(2)
	game.picker.island_canvas._process(1.0)
	if game.picker.island_id != 2 or not game.picker.is_zoomed() or game.transition.visible or not game.state.is_empty():
		printerr("Clicking the second island should zoom in and wait for a stage")
		quit(22)
		return
	game.picker.go_back()
	game.picker.island_canvas._process(1.0)
	game.picker.island_canvas.island_clicked.emit(8)
	if game.picker.is_zoomed():
		printerr("Locked island opened")
		quit(23)
		return
	game.picker.level_selected.emit(data.levels.size() - 1)
	if data.developer_mode or game.transition.visible or data.is_level_unlocked(27):
		printerr("Locked map bypass")
		quit(21)
		return
	if demo:
		if not await _verify_public_demo(game, data):
			printerr("Failed Demo checks at index ", game.level_idx, " with ", data.cleared_count(), " lights")
			quit(32)
			return
		game.queue_free()
		await process_frame
		print("PACKED_LEVELS_OK 18/18")
		quit()
		return
	# A normal game can arrive at the final island only with earned lights.
	for n in data.levels.size() - data.PER_ISLAND:
		data.prefs.record[str(n)] = true
	for n in data.FINALE_TRIALS:
		data.prefs.record[str(data.levels.size() - data.PER_ISLAND + n)] = true
	game.picker.refresh()
	game.picker.confirm_selected()
	game.picker.island_canvas._process(1.0)
	# Walk both upper arcs and the longer central causeway. Check each
	# landing before testing the actual stage title and transition.
	for leg: Array in [[73, ""], [74, "UURR"], [76, "RRDD"], [77, "RR"],
			[78, "RR"], [79, "UURR"], [81, "RRDD"]]:
		for move in leg[1]:
			_press_key({"R": KEY_RIGHT, "U": KEY_UP, "D": KEY_DOWN}[move])
		if game.picker.station_level() != leg[0] - 1 or game.transition.visible:
			printerr("Final island walk missed L", leg[0], " at ", game.picker.snapshot())
			quit(11)
			return
	_press_key(KEY_ENTER)
	if game.story.visible or not game.transition.visible or game.transition.heading != data.level_name(80):
		printerr("Missing stage title")
		quit(11)
		return
	for tick in 60:
		game._process(1.0 / 30.0)
	if game.level_idx != data.levels.size() - 1 or game.state.is_empty() or game.picker.visible:
		quit(11)
		return
	# First clear of the final puzzle goes straight to the return voyage.
	for key: String in String(data.get_level(80).solution):
		game.execute_world_key(key)
		if _settle(game) < 1:
			printerr("Finale move did not settle")
			quit(11)
			return
	for tick in 150:
		game._process(1.0 / 30.0)
	if not game.story.visible or not game.story.ending or game.story.page != game.story.PROLOGUE_PAGES or not data.ending_pending():
		printerr("Missing return voyage")
		quit(11)
		return
	_press_key(KEY_RIGHT)
	if not game.picker.visible or game.story.visible or not data.story_seen("ending") or data.ending_pending():
		printerr("Return voyage lost the chart")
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
		var teaches: bool = data.lesson_for(level) >= 0
		if level < data.PER_ISLAND and teaches != (level in [0, 1, 2, 3, 5, 6, 7]):
			printerr("Unexpected opening island lesson in level ", level + 1)
			quit(24)
			return
		if game.hud.lbl_banner.visible != teaches or game.hud.lbl_banner.text.is_empty() == teaches:
			printerr("Wrong teaching rule in packaged level ", level + 1)
			quit(24)
			return
		if game.hud.btn_hint.visible or not game.hud.btn_hint.disabled:
			printerr("Developer replay visible by default in level ", level + 1)
			quit(24)
			return
		if level == 0:
			_press_key(KEY_H)
			if game.modals.is_open() or game._demo_active:
				printerr("H opened a hint or replay in normal play")
				quit(24)
				return
			game._handle_gamepad_button(JOY_BUTTON_Y)
			if game.modals.is_open() or game._demo_active:
				printerr("Y opened a hint or replay in normal play")
				quit(24)
				return
		if game.level_idx != level or game.state.worlds.is_empty():
			printerr("Level failed to load: ", level + 1)
			quit(7)
			return
	for code in [KEY_SLASH, KEY_I]:
		_press_key(code)
		if game.modals.is_open():
			printerr("Removed shortcut opened a submenu during play")
			quit(33)
			return
	game._handle_key_press(KEY_ESCAPE)
	var keys := {"close": "Esc", "reset": "R", "achievements": "J", "levels": "L", "language": "Tab"}
	for id: String in keys:
		var cap := game.modals.content_vb.find_child(id, true, false).get_node_or_null("Shortcut") as Label
		if not cap or not cap.is_visible_in_tree() or cap.text != keys[id]:
			printerr("Missing pause shortcut in pack: ", id)
			quit(33)
			return
	for code: Key in [KEY_SLASH, KEY_I]:
		_press_key(code)
		if game.modals.current_modal != "pause":
			printerr("Removed shortcut changed pause menu")
			quit(33)
			return
	for id: String in ["keyboard", "graphics", "clue"]:
		var row := game.modals.content_vb.find_child(id, true, false) as Button
		var keycap := row.get_node_or_null("Shortcut") as Label if row else null
		if not row or not row.is_visible_in_tree() or (keycap and keycap.is_visible_in_tree()):
			printerr("Missing pause row or obsolete shortcut: ", id)
			quit(33)
			return
		row.grab_focus()
		_press_key(KEY_ENTER)
		if game.modals.current_modal != id:
			printerr("Pause action unavailable: ", id)
			quit(33)
			return
		_press_key(KEY_ESCAPE)
	game._handle_key_press(KEY_ESCAPE)
	# Open from the last stage, including a non-zero island and stop.
	game.hud.btn_levels.pressed.emit()
	if not game.picker.visible or not game.picker.is_zoomed() or game.picker.island_canvas.zoom_progress != 1.0 \
			or game.picker.island_id != data.island_for(game.level_idx) or game.picker.selected_level != game.level_idx:
		printerr("The in-game picker did not start on the current island and level")
		quit(32)
		return
	game._handle_key_press(KEY_BACKSPACE)
	if not game.picker.visible or game.picker.is_zoomed():
		printerr("Back from the active island should show the overview")
		quit(32)
		return
	game._handle_key_press(KEY_BACKSPACE)
	if game.picker.visible or not game.hud.visible or game.level_idx != data.levels.size() - 1:
		printerr("Back from the overview lost the active stage")
		quit(32)
		return
	if not _verify_low_court(game):
		printerr("L18 missing visible light behind the courtyard")
		quit(29)
		return
	if not _verify_tide_gate(game):
		printerr("Level 28 needs one water shadow on the first raised step")
		quit(29)
		return
	if not _verify_far_bank(game):
		printerr("Level 29 click-to-walk failed to cross the portal and rewind")
		quit(31)
		return
	# Exercise the exported scripts and resources, not only the source project.
	data.developer_mode = false
	data.prefs.record = {"0": true, "1": true, "2": true}
	data.prefs.reduced = false
	data.prefs.lang = "zh"
	root.get_node("InputGlyphs").select_keyboard()
	game.start_level(3)
	await process_frame
	if not _verify_look(game):
		printerr("Level 4 lighting, mouse isolation or keyboard camera failed in the export")
		quit(26)
		return
	data.prefs.record["3"] = true
	if not _verify_shadow_lesson(game):
		printerr("The water landing did not track the perch in the exported game")
		quit(23)
		return
	# Previous checks unlocked the whole campaign. Recreate a first visit.
	data.prefs.record = {"0": true, "1": true}
	data.prefs.session = {}
	if not _verify_deck(game):
		printerr("Packaged first turn or undo failed in level 3")
		quit(27)
		return
	data.prefs.record.merge({"2": true, "3": true})
	if not _verify_ice_lesson(game):
		printerr("Ice instructions must appear only in level 6 on the opening island")
		quit(27)
		return
	game.start_level(2)
	for key in "UR":
		game.execute_world_key(key)
		_settle(game)
	if not _fixed_lesson(game) or not _single_water_at(game, 41, 2):
		printerr("Unexpected lesson or missing landing when replaying level 3")
		quit(27)
		return
	game.execute_world_key("Q")
	var stream := false
	var splash := false
	for tick in 120:
		if not game._busy:
			break
		if not _fixed_lesson(game):
			printerr("Turn lesson changed during a replay")
			quit(27)
			return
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
	data.prefs.record = {"4": true, "5": true}
	game.start_level(7)
	for code in [KEY_Q, KEY_LEFT, KEY_DOWN]:
		game._handle_key_press(code)
		if _settle(game) < 1 or rules.remaining(game.state) != 9:
			printerr("A blocked fire shadow crossed a ledge in Chasing Light")
			quit(14)
			return
	if game.state.worlds[0].c[20] != 1:
		printerr("Chasing Light did not push the fire onto the ledge")
		quit(14)
		return
	game.start_level(7)
	for n in 50:
		if game.is_win:
			break
		var key: String = "ULLL".substr(n, 1) if n < 4 else data.get_optimal_hint(game.state, 7)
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
			printerr("Fire did not fall onto the crystal in level 8")
			quit(14)
			return
	if not game.is_win or not data.is_cleared(7) or data.cleared_count() != 3:
		printerr("Alternate route did not clear exactly level 8")
		quit(15)
		return
	for tick in 90:
		game._process(1.0 / 30.0)
		game.picker.island_canvas._process(1.0 / 30.0)
	if not game.picker.visible or not game.picker.is_zoomed() or game.picker.selected_level != 7 or data.resume_level() != 7:
		printerr("Map and resume must stay on the cleared stop")
		quit(19)
		return
	for n in data.lights_required(5):
		data.prefs.record[str(n)] = true
	data.prefs.record["27"] = true
	data.prefs.record["45"] = true
	for level in [46, 47, 48, 49, 50]:
		game.start_level(level)
		if level in [48, 49] and game.board_outer._echo_drop == null:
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
			printerr("Memory or echo solution failed on level ", level + 1)
			quit(17)
			return
	game.start_level(48)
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
	var restored: Dictionary = data.restore_session(48)
	if game._busy or game.state.steps != 3 or game.state.view != 1 or restored.get("state") != game.state or not is_equal_approx(game.camera_rig.current_turn, 1.0):
		printerr("Undo failed to rewind exactly one turn or lost the echo")
		quit(18)
		return
	var profile: Dictionary = data.store.read(data.Store.PROGRESS)
	if data.cleared_count() != data.lights_required(5) + 7 or profile.get("record") != data.prefs.record or profile.has("best_stars") or profile.has("bests"):
		printerr("Exported completion record did not survive the save")
		quit(19)
		return
	data.prefs.record.merge({"28": true, "29": true})
	if not _verify_courtyard(game):
		printerr("Courtyard crossing or its undo failed in the exported game")
		quit(20)
		return
	game.queue_free()
	await process_frame
	print("PACKED_LEVELS_OK 81/81")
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
	game.start_level(28)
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
	# L19 has a gate one step to the north. Enter, walk back through it,
	# rewind both crossings and compare both complete board snapshots.
	game.start_level(9)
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
	# Check the case and minimap together in the exported scene.
	game.start_level(10)
	game.execute_world_key("U")
	if _settle(game) < 3 or game.lagoon.visible or not game.hud.pip_frame.visible:
		return false
	# A crystal above this courtyard reaches its center while the cat is
	# inside. Check the physical surface and the lit mark in the shipped mesh.
	var room: Dictionary = game.state.worlds[1]
	var center: int = (int(room.h) >> 1) * int(room.w) + (int(room.w) >> 1)
	var mark: Node3D = game.board_inner._sill_marks[1]
	var dest: Vector3 = game.board_inner.cell_to_local(room, center)
	if not mark.is_visible_in_tree() or not mark.position.is_equal_approx(dest + Vector3.UP * 0.052):
		return false
	var casket: MeshInstance3D = game.lagoon._shrine
	if not casket.is_visible_in_tree() or casket.mesh == null or casket.mesh.resource_name != "MoonCasket":
		return false
	game.undo_move()
	if _settle(game) < 3 or not game.lagoon.visible or casket.visible or game.hud.pip_frame.visible:
		return false
	# Reproduce both reported gate positions using the shipped campaign.
	game.start_level(30)
	for key in "DLU":
		game.execute_world_key(key)
		if _settle(game) < 1:
			return false
	if game.state.layer != 1 or game.state.worlds[0].gold != 15 or game.state.worlds[1].p != 1:
		return false
	game.start_level(17)
	for key in "RURULULLDDDUUURD":
		game.execute_world_key(key)
		if _settle(game) < 1:
			return false
	var ledge: Dictionary = game.state.duplicate(true)
	game.execute_world_key("L")
	return ledge.worlds[0].p == 9 and ledge.worlds[0].gold == 8 and not game._busy and game.state == ledge


# Lessons stay below the board even when a shadow misses.
# Movement and turning have separate key prompts below their rules.
func _fixed_lesson(game: Node) -> bool:
	var hud = game.hud
	var banner: Label = hud.lbl_banner
	var controls: Label = hud.lbl_subtitle
	var data: Node = root.get_node("GameData")
	if data.lesson_for(game.level_idx) < 0:
		return not banner.visible and not controls.visible and banner.text.is_empty() and controls.text.is_empty()
	var expected: String = data.level_cue(data.lesson_for(game.level_idx))
	if expected.is_empty() or not banner.is_visible_in_tree() or banner.text != expected:
		return false
	var area := Rect2(Vector2.ZERO, hud.size)
	var strip: Rect2 = hud._caption_rect
	if strip.position.y < area.size.y * 0.65 or not area.encloses(strip) or not strip.encloses(banner.get_rect()) \
			or banner.get_theme_font_size("font_size") < 26:
		return false
	for other: Control in [hud.btn_levels, hud.btn_undo, hud.btn_menu, hud.btn_hint, hud.lbl_steps, hud.pip_frame]:
		if other.visible and other.get_rect().intersects(strip):
			return false
	if hud.flank_left_btn.visible or hud.flank_right_btn.visible:
		return false
	for node in hud.get_children():
		if node is Label and node.visible and node not in [banner, controls, hud.lbl_steps, hud.lbl_notice]:
			return false
	if game.level_idx in [0, 2]:
		if not controls.is_visible_in_tree() or controls.position.y < banner.get_rect().end.y \
				or not strip.encloses(controls.get_rect()) or controls.get_theme_font_size("font_size") < 22 \
				or controls.get_theme_font_size("font_size") >= banner.get_theme_font_size("font_size"):
			return false
		if game.level_idx == 2:
			return expected.contains("旋转") and expected.contains("月光") and expected.contains("不变") and controls.text == "按 Q 或 E 旋转棋盘"
		return controls.text.contains("WASD") and controls.text.contains("Z") and controls.text.contains("R")
	return not controls.visible and controls.text.is_empty()


# L04 has two clusters. The intervening step must take exactly one
# water shadow without extinguishing either cluster or leaving a trace.
func _verify_ridge_landing(game: Node) -> bool:
	var rules = load("res://scripts/core/puzzle_engine.gd")
	game.start_level(3)
	for key: String in "RQ":
		game.execute_world_key(key)
		if _settle(game) < 1 or not _fixed_lesson(game):
			return false
	var before: Dictionary = game.state.duplicate(true)
	game.execute_world_key("Q")
	if _settle(game) < 1 or not _fixed_lesson(game):
		return false
	var room: Dictionary = game.state.worlds[0]
	if room.b != 31 or room.z[22] != 1 or room.c[22] > 0 or room.c != before.worlds[0].c \
			or rules.remaining(game.state) != 9 or not _single_water_at(game, 22, 2):
		return false
	var beam: MeshInstance3D = game.board_outer._beam_pool[0]
	var tile: Vector3 = game.board_outer.cell_to_local(room, 22)
	if not beam.visible or (beam.position + 0.5 * beam.basis.y).distance_to(tile) > 0.05:
		return false
	game.undo_move()
	return _settle(game) > 0 and game.state == before and _fixed_lesson(game)


func _verify_shadow_lesson(game: Node) -> bool:
	var data := root.get_node("GameData")
	# The finale exercised projections earlier in this isolated test profile.
	# Start a clean first visit to check when the SHADOW award is first earned.
	data.prefs.record = {}
	data.prefs.achievements = {}
	game.start_level(0)
	game._process(30.0)
	if not _fixed_lesson(game) or not _single_water_at(game, -1, 0):
		return false
	# Two contact inputs, separated by a walk across the newly opened tile.
	# Every frame of this flat lesson must remain free of projected marks.
	var rules = load("res://scripts/core/puzzle_engine.gd")
	for key: String in "RRURD":
		game.execute_world_key(key)
		if _settle(game) < 1 or not _fixed_lesson(game) or not _single_water_at(game, -1, 0):
			return false
		if not rules.projections(game.state, 0).is_empty() or rules.remaining(game.state) != [4, 4, 2, 2, 2, 0][game.state.steps]:
			return false
		if game.state.steps == 4 and game.state.worlds[0].p != 32:
			return false
	if not game.is_win or not data.is_cleared(0) or data.prefs.achievements.has("SHADOW"):
		return false
	game.undo_move()
	if _settle(game) < 1 or game.is_win or rules.remaining(game.state) != 2 or not _fixed_lesson(game):
		return false
	game.start_level(1)
	if not _fixed_lesson(game) or not _single_water_at(game, 11, 1):
		return false
	# Both fires must move as one row twice while the landing stays fixed.
	for key: String in "UULLURR":
		game.execute_world_key(key)
		if _settle(game) < 1 or not _fixed_lesson(game):
			return false
		if not _single_water_at(game, 11, 1) or rules.remaining(game.state) != (2 if game.state.steps < 7 else 0):
			return false
	if not game.is_win or not data.is_cleared(1) or not data.prefs.achievements.has("SHADOW"):
		return false
	game.undo_move()
	if _settle(game) < 1 or not _single_water_at(game, 11, 1) or rules.remaining(game.state) != 2:
		return false
	# Turn toward a gap, then undo. The mark vanishes and returns;
	# the instruction must keep the same wording and position.
	game.start_level(2)
	if not _fixed_lesson(game) or not _single_water_at(game, 49, 2):
		return false
	var strip: Rect2 = game.hud.lbl_banner.get_rect()
	for key in "QQ":
		game.execute_world_key(key)
		if _settle(game) < 1 or not _fixed_lesson(game) or game.hud.lbl_banner.get_rect() != strip:
			return false
	if not _single_water_at(game, -1, 2):
		return false
	for i in 2:
		game.undo_move()
		if _settle(game) < 1 or not _fixed_lesson(game) or game.hud.lbl_banner.get_rect() != strip:
			return false
	if not _single_water_at(game, 49, 2):
		return false
	for key in "URQQ":
		game.execute_world_key(key)
		if _settle(game) < 1 or not _fixed_lesson(game) or game.hud.lbl_banner.get_rect() != strip:
			return false
		var room: Dictionary = game.state.worlds[0]
		if room.z[room.b] != 2 or rules.remaining(game.state) != [9, 9, 9, 3, 0][game.state.steps]:
			return false
	if not game.is_win or not data.is_cleared(2):
		return false
	if not _verify_ridge_landing(game):
		printerr("L04 ridge landing or undo failed")
		return false
	game.start_level(3)
	for key in "RRQDR":
		game.execute_world_key(key)
		if _settle(game) < 1 or not _fixed_lesson(game):
			return false
	var water_beam: MeshInstance3D = game.board_outer._beam_pool[0]
	var target: Vector3 = game.board_outer.cell_to_local(game.state.worlds[0], 34)
	if not water_beam.visible or (water_beam.position + 0.5 * water_beam.basis.y).distance_to(target) > 0.05:
		return false
	if not _single_water_at(game, 34, 2):
		return false
	game.execute_world_key("U")
	if _settle(game) < 1 or not _fixed_lesson(game) or not _single_water_at(game, 24, 1):
		return false
	game.undo_move()
	if _settle(game) < 1 or not _fixed_lesson(game) or not _single_water_at(game, 34, 2):
		return false
	data.prefs.record["3"] = true
	game.start_level(4)
	if not _fixed_lesson(game) or game.board_outer.teach_shadow:
		return false
	# L05 pushes a pair into the first pool. Only the top fire remains
	# for the final turn. No retained shadow should survive either move.
	for key: String in "RDLLDDDRR":
		game.execute_world_key(key)
		if _settle(game) < 1 or not _fixed_lesson(game) or not _single_water_at(game, 41, 2):
			return false
		if rules.remaining(game.state) != (3 if game.state.steps < 9 else 1) or not game.state.worlds[0].trace.is_empty():
			return false
	var before: Dictionary = game.state.duplicate(true)
	if before.worlds[0].c[25] <= 0 or before.worlds[0].c[40] > 0 or before.worlds[0].c[41] > 0:
		return false
	game.execute_world_key("E")
	var linked := false
	for tick in 180:
		if not game._busy:
			break
		if game._cur_phase.get("type") == "link":
			var wave: Dictionary = game._cur_phase.op.frame.waves[0]
			if wave.get("special") != null or wave.from != 27 or wave.to != 25 or wave.meet != null:
				return false
			linked = linked or game.board_outer._shadow_flow.multimesh.visible_instance_count > 0
		game._process(1.0 / 60.0)
	if not linked or not game.is_win or not data.is_cleared(4) or not _single_water_at(game, 25, 2):
		return false
	game.undo_move()
	return _settle(game) > 0 and game.state == before and _fixed_lesson(game) and _single_water_at(game, 41, 2)


# Send a full gesture through the same viewport, HUD and input router as a player.
func _verify_look(game) -> bool:
	var hud = game.hud
	if not _fixed_lesson(game) or not _single_water_at(game, 39, 2):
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
	if game.camera_rig.camera_offset != 0 or hud.btn_menu.get_mouse_filter_with_override() != Control.MOUSE_FILTER_IGNORE:
		return false
	for code in [KEY_Q, KEY_C]:
		_press_key(code, code == KEY_Q)
		if not _fixed_lesson(game) or (code == KEY_Q and game.camera_rig.camera_offset != 1):
			return false
	return game.camera_rig.camera_offset == 0 and game.state == before and game.history.is_empty() and not game._busy


# Recreate the player's right push in lesson 3 via actual keyboard bindings.
func _verify_deck(game: Node) -> bool:
	game.start_level(2)
	if not _fixed_lesson(game) or not _single_water_at(game, 49, 2):
		return false
	var pose: Transform3D = game.camera_rig.camera.global_transform
	var light: Basis = game.biome_env.moon_light.basis
	for key in [KEY_UP, KEY_RIGHT]:
		game._handle_key_press(key)
		if _settle(game) < 1 or not _fixed_lesson(game):
			return false
	if game.state.steps != 2 or game.state.worlds[0].b != 32:
		return false
	# One more push hits a wall. The fixed Q/E lesson must stand alone.
	game._handle_key_press(KEY_RIGHT)
	if game.hud.lbl_notice.visible or not _fixed_lesson(game) or game.state.steps != 2 or game.history.size() != 2:
		return false
	if not _single_water_at(game, 41, 2) or not game.board_outer._beam_pool[0].visible:
		return false
	game._handle_key_press(KEY_E)
	if _settle(game) < 1 or not pose.is_equal_approx(game.camera_rig.camera.global_transform):
		return false
	if not _fixed_lesson(game) or not light.is_equal_approx(game.biome_env.moon_light.basis):
		return false
	if not game.turntable.global_basis.x.is_equal_approx(Vector3.BACK) or not _single_water_at(game, 34, 2):
		return false
	for cell in [41, 49]:
		game._handle_key_press(KEY_Z)
		if _settle(game) < 1 or not _fixed_lesson(game) or not _single_water_at(game, cell, 2):
			return false
	return game.state.steps == 1 and game.state.worlds[0].b == 31


func _verify_ice_lesson(game: Node) -> bool:
	var data: Node = root.get_node("GameData")
	data.prefs.record["4"] = true
	game.start_level(5)
	if not _fixed_lesson(game) or not game.hud.lbl_banner.visible:
		return false
	for key: String in String(data.get_level(5).solution):
		var room: Dictionary = game.state.worlds[0]
		var origin := int(room.p)
		if not game.board_outer._preview_markers.is_empty():
			return false
		game.execute_world_key(key)
		if _settle(game) < 1 or not _fixed_lesson(game):
			return false
		var distance: int = absi(game.state.worlds[0].p - origin)
		if distance not in [0, 1, int(room.w)]:
			return false
	if not game.is_win:
		return false
	for id: int in [6, 7]:
		game.start_level(id)
		if game.level_idx != id or not game.hud.lbl_banner.visible or not _fixed_lesson(game):
			return false
	return true


# Inspect the actual marks, including any drawn outside the normal pool.
# An intervening step catches the beam. Only the first two shadow lessons add a tutorial glint.
func _single_water_at(game: Node, cell: int, height: int = -1) -> bool:
	var room: Dictionary = game.state.worlds[0]
	if height >= 0 and (room.b < 0 or room.z[room.b] != height):
		return false
	var rules = load("res://scripts/core/puzzle_engine.gd")
	var hits := 0
	for ray: Dictionary in rules.projections(game.state, 0):
		if ray.i != room.b:
			continue
		if ray.j != cell or (height >= 0 and ray.span != height - room.z[ray.j]):
			return false
		hits += 1
	if hits != (1 if cell >= 0 else 0):
		return false
	var board = game.board_outer
	var target: Vector3 = board.cell_to_local(room, cell) if cell >= 0 else Vector3.ZERO
	var count := 0
	for mark: MeshInstance3D in board.shadows_root.get_children():
		if mark.is_queued_for_deletion() or not mark.visible:
			continue
		var mat := mark.material_override as ShaderMaterial
		if mat.get_shader_parameter("is_water") and mat.get_shader_parameter("fade") > 0.0:
			var tutorial: bool = game.level_idx in [1, 2] and not mat.get_shader_parameter("is_live")
			if mat.get_shader_parameter("show_landing") != tutorial:
				return false
			if mark.position.distance_to(target) > 0.04:
				return false
			count += 1
	return count == hits


# Reproduce the off-route position with the packed controller and camera.
# The floor must already be readable before the court is pushed onto it.
func _verify_low_court(game: Node) -> bool:
	game.start_level(17)
	for key in "RURULLRDDDDDDDLULLURUQ":
		game.execute_world_key(key)
		if _settle(game) < 1:
			return false
	var room: Dictionary = game.state.worlds[0]
	if room.p != 28 or room.b != 31 or room.gold != 33 or not _single_water_at(game, 34, 3):
		return false
	var board: Node3D = game.board_outer
	var camera: Camera3D = game.camera_rig.camera
	var cell: Vector3 = board.cell_to_local(room, 34)
	var point := camera.unproject_position(board.to_global(cell))
	var origin := camera.project_ray_origin(point)
	var direction := camera.project_ray_normal(point)
	if board.pick_cell_from_ray(origin, direction) != 34 or board.pick_piece_top(origin, direction, 34) >= 0:
		return false
	for beam: MeshInstance3D in board._beam_pool:
		var tint: Color = beam.material_override.get_shader_parameter("tint")
		if beam.visible and tint.b > tint.r and tint.a > 0.1:
			var end := beam.position + beam.basis.y * 0.5
			return end.distance_to(cell) < 0.05
	return false


func _verify_tide_gate(game: Node) -> bool:
	game.start_level(27)
	if game.level_idx != 27:
		return false
	for key in [KEY_UP, KEY_UP, KEY_RIGHT, KEY_DOWN, KEY_LEFT, KEY_LEFT]:
		game._handle_key_press(key)
		if _settle(game) < 1:
			return false
	var room: Dictionary = game.state.worlds[0]
	return room.p == 28 and room.b == 39 and room.z[48] == 1 and _single_water_at(game, 48, 2)


func _press_key(code: Key, shift := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.shift_pressed = shift
		event.pressed = down
		root.push_input(event, true)


# Exercise the pause menu and standalone developer switch in the extracted PCK. A playtest is
# opt-in per launch. Neither channel may unlock stages by default.
func _verify_channel(game: Node, data: Node) -> bool:
	var playtest := "@CHANNEL@" == "playtest"
	if OS.has_feature("playtest") != playtest or OS.has_feature("retail") == playtest:
		return false
	if not data.developer_available() or data.developer_mode or data.is_level_unlocked(80):
		return false
	_press_key(KEY_ESCAPE)
	await process_frame
	await process_frame
	var content: Control = game.modals.content_vb
	if game.modals.current_modal != "pause":
		return false
	for old_name in ["settings", "saves", "controls", "vibration"]:
		if content.find_child(old_name, true, false):
			return false
	for name in ["graphics", "sound", "language", "keyboard", "gamepad", "new_game"]:
		if not content.find_child(name, true, false):
			return false
	if content.find_child("developer", true, false):
		return false
	var normal: Dictionary = data.prefs.duplicate(true)
	for key: Key in [KEY_M, KEY_O, KEY_O, KEY_N]:
		_press_key(key)
	await process_frame
	await process_frame
	if game.modals.current_modal != "pause" or not data.developer_mode or game.modals._focused_name() != "close":
		return false
	if not content.find_child("new_game", true, false) or content.find_child("developer", true, false):
		return false
	for level in data.levels.size():
		var expected: bool = not playtest or level < 9 or (level >= 18 and level < 27)
		if data.is_level_unlocked(level) != expected:
			return false
	game.modals.close_modal()
	game.start_level(26 if playtest else 80)
	if playtest:
		game.start_level(9)
		if game.level_idx != 26:
			return false
	if not game.hud.btn_hint.is_visible_in_tree() or game.hud.btn_hint.disabled:
		return false
	var before: Dictionary = game.state.duplicate(true)
	_press_key(KEY_H)
	if not game._demo_active or game._demo_paused or game.modals.is_open():
		return false
	_press_key(KEY_SPACE)
	if not game._demo_paused:
		return false
	_press_key(KEY_ESCAPE)
	if game._demo_active or game.modals.is_open() or game.state != before:
		return false
	_press_key(KEY_ESCAPE)
	for key: Key in [KEY_M, KEY_O, KEY_O, KEY_N]:
		_press_key(key)
	if game.modals.current_modal != "pause" or game.modals._focused_name() != "close":
		return false
	if data.developer_mode or data.is_level_unlocked(80) or data.prefs != normal:
		return false
	game.modals.close_modal()
	return game.title_screen.active and game.state.is_empty()


# Run every Demo board in an actual exported pack. Leave three side paths
# unlit until after the second island's finale, then return to finish them.
func _verify_bonus(game: Node, data: Node) -> bool:
	var chart: Dictionary = game.picker.snapshot()
	var suspended: Dictionary = data.prefs.session.duplicate(true)
	var awards: Dictionary = data.prefs.achievements.duplicate()
	var level: int = data.prefs.level
	if not game._future_prompt.visible or not data.bonus_available():
		printerr("Future route prompt missing at the fifth lamp")
		return false
	game._handle_key_press(KEY_T)
	await process_frame
	if game.modals.current_modal != "future":
		return false
	game._handle_key_press(KEY_ESCAPE)
	game._handle_gamepad_button(JOY_BUTTON_Y)
	await process_frame
	for i in 3:
		if game.modals._focused_name() != "bonus_%d" % i:
			printerr("Wrong bonus focus ", game.modals._focused_name())
			return false
		game._handle_gamepad_button(JOY_BUTTON_A)
		for frame in 90:
			game._process(1.0 / 30.0)
			if not game.transition.visible:
				break
		var idx: int = data.BONUS_BASE + i
		if game.level_idx != idx or data.is_in_edition(idx) or data.is_level_unlocked(idx) or game.hud.btn_levels.number != "ABC"[i]:
			printerr("Incorrect bonus start ", game.level_idx, " ", i)
			return false
		var initial: Dictionary = game.state.duplicate(true)
		var solution := String(data.get_level(idx).solution)
		game.execute_world_key(solution[0])
		if _settle(game) <= 0:
			return false
		game.undo_move()
		if _settle(game) < 0 or game.state != initial:
			printerr("Bonus undo failed ", i)
			return false
		for key in solution:
			game.execute_world_key(key)
			if _settle(game) <= 0:
				printerr("Invalid bonus input ", i, " ", key)
				return false
		if not game.is_win or not data.bonus_cleared(i) or data.bonus_count() != i + 1:
			printerr("Bonus completion missing ", i)
			return false
		for frame in 90:
			game._process(1.0 / 30.0)
			if not game.transition.visible:
				break
		await process_frame
		var returned: Dictionary = data.prefs.session.duplicate(true)
		returned.erase("bonus_mask")
		if not game.picker.visible or game.picker.snapshot() != chart or game.modals.current_modal != "future" \
				or data.cleared_count() != 5 or data.prefs.level != level or data.prefs.achievements != awards or suspended != returned:
			printerr("Bonus changed chart, checkpoint, lamps or achievements ", i, " ", suspended, " ", returned)
			return false
	game.modals.close_modal()
	# Leave a real turn on the board, visit a side puzzle and come back via L.
	game.start_level(18)
	game.execute_world_key(String(data.get_level(18).solution)[0])
	if _settle(game) <= 0:
		return false
	var paused: Dictionary = game.state.duplicate(true)
	game._handle_key_press(KEY_L)
	game._handle_key_press(KEY_T)
	await process_frame
	game._handle_key_press(KEY_ENTER)
	for frame in 90:
		game._process(1.0 / 30.0)
		if not game.transition.visible:
			break
	if not data.is_bonus(game.level_idx):
		return false
	game.execute_world_key(String(data.get_level(game.level_idx).solution)[0])
	if _settle(game) <= 0:
		return false
	game._handle_key_press(KEY_L)
	game._handle_key_press(KEY_ESCAPE)
	game._handle_action("resume_level")
	if game.picker.visible or game.level_idx != 18 or game.state != paused or game.history.size() != 1:
		printerr("Detour dropped campaign checkpoint")
		return false
	print("BONUS_PACK_OK 3/3")
	return true


func _verify_public_demo(game: Node, data: Node) -> bool:
	if not data.is_public_demo() or data.edition_level_count() != 18 or not OS.get_user_data_dir().ends_with(" Demo"):
		printerr("Missing Demo profile isolation")
		return false
	for i in 10:
		if ResourceLoader.exists("res://assets/audio/bgm/isle_%d.mp3" % i) != (i in [0, 1]):
			printerr("Unexpected soundtrack selection ", i)
			return false
	# The edition byline is branding. Counts belong to the map and save slots.
	var counts := RegEx.create_from_string("[0-9+·]")
	for lang in data.Store.LANGUAGE_NAMES:
		data.prefs.lang = lang
		if counts.search(data.demo_label()) != null:
			printerr("Unexpected content count in Demo byline ", lang)
			return false
		if data.demo_label().is_empty() or data.demo_complete_text().is_empty() or data.island_lock_reason(1).is_empty():
			return false
		for i in 3:
			var bonus: int = data.BONUS_BASE + i
			if data.level_name(bonus).is_empty() or data.level_cue(bonus).is_empty() or data.level_nudge(bonus).is_empty():
				printerr("Missing experience puzzle text ", lang, " ", bonus)
				return false
		for idx in data.levels.size():
			var in_demo: bool = data.is_in_edition(idx)
			if data.level_name(idx).is_empty() == in_demo or data.level_nudge(idx).is_empty() == in_demo:
				printerr("Unexpected Demo text ", lang, " ", idx)
				return false
	data.prefs.lang = "en"
	data.prefs.record.clear()
	data.prefs.level = 0
	data.prefs.reduced = true
	var order := [0, 1, 2, 3, 4, 5, 7, 8, 18, 19, 21, 22, 23, 25, 26, 6, 20, 24]
	var lights := 0
	for idx: int in order:
		if not data.is_level_unlocked(idx) or data.is_island_unlocked(2) != (lights >= 5):
			printerr("Unreachable Demo path ", idx)
			return false
		game.start_level(idx)
		if game.level_idx != idx or game.hud.btn_hint.visible:
			return false
		var before: Dictionary = game.state.duplicate(true)
		game.execute_world_key(String(data.get_level(idx).solution)[0])
		if _settle(game) < 1:
			return false
		game.undo_move()
		if _settle(game) < 0 or before != game.state:
			printerr("Demo undo failed ", idx)
			return false
		for key: String in String(data.get_level(idx).solution):
			game.execute_world_key(key)
			if _settle(game) < 1:
				printerr("Demo step failed ", idx, " ", key)
				return false
		lights += 1
		if not game.is_win or data.cleared_count() != lights or data.ending_pending():
			return false
		if (game.transition.heading == data.demo_complete_text()) != (idx == 26 or lights == 18):
			printerr("Missing or premature Demo wrap-up")
			return false
		for frame in 150:
			game._process(1.0 / 30.0)
			if not game.transition.visible:
				break
		if not game.picker.visible or game.story.visible or not data.is_in_edition(game.picker.selected_level):
			return false
		if lights < 5:
			game._handle_key_press(KEY_T)
			if game.modals.is_open() or data.bonus_available() or game._future_prompt.visible:
				printerr("Early bonus access")
				return false
		elif lights == 5 and not await _verify_bonus(game, data):
			return false
		if (idx == 26) != (game.modals.current_modal == "demo_end"):
			printerr("Wrong Demo end page timing ", idx)
			return false
		if idx == 8 and game.picker.selected_level != 18:
			printerr("Demo voyage missed first bridge")
			return false
		if idx == 26 and game.picker.selected_level != 26:
			printerr("Last Demo level sailed to an unavailable island")
			return false
		if idx == 26:
			await process_frame
			if game.modals._focused_name() != ("preview_full" if data.store_url().is_empty() else "store"):
				return false
			# Check all store states in memory, with no network operation.
			var configured: Variant = ProjectSettings.get_setting("store/full_app_id", null)
			var released: Variant = ProjectSettings.get_setting("store/released", null)
			ProjectSettings.set_setting("store/full_app_id", 480)
			if not data.store_url().is_empty():
				return false
			ProjectSettings.set_setting("store/full_app_id", 123456)
			for available in [false, true]:
				ProjectSettings.set_setting("store/released", available)
				game.modals._rebuild()
				if game.modals._focused_name() != "store" or data.store_label() != data.demo_copy("buy" if available else "wish") \
						or data.store_url() != "https://store.steampowered.com/app/123456/":
					printerr("Broken store target")
					return false
			ProjectSettings.set_setting("store/full_app_id", configured)
			ProjectSettings.set_setting("store/released", released)
			game._handle_action("preview_full")
			for island in [1, 3, 4, 5, 6, 7, 8]:
				if island != 1:
					game.picker.jump_to_island(island)
				game.picker.island_canvas._process(1.0)
				await process_frame
				var preview = game.picker.island_canvas.get_node_or_null("DemoPreview")
				if not preview or preview.island != island or not preview.visible or preview.is_processing() or data.is_island_unlocked(island):
					printerr("Locked island preview failed ", island)
					return false
				data.prefs.reduced = false
				data.settings_changed.emit()
				var duration := 0.0
				for phase: Dictionary in preview._phases:
					duration += float(phase.seconds)
				if not preview.is_processing() or not is_equal_approx(duration, 5.0):
					printerr("Invalid preview loop ", island)
					return false
				for tick in 155:
					preview._process(1.0 / 30.0)
				data.prefs.reduced = true
				data.settings_changed.emit()
				if preview.is_processing():
					printerr("Reduced motion ignored ", island)
					return false
			print("LOCKED_PREVIEWS_OK 7/7")
	game._save_before_quit()
	data.load_save()
	game._resume_journey()
	await process_frame
	if data.bonus_count() != 3 or data.cleared_count() != 18 or data.slot_summaries()[0].lanterns != 18 or data.ending_pending():
		return false
	if data.prefs.achievements.has("ALL_CLEAR") or not game.picker.visible or game.story.visible:
		return false
	game._open_menu("pause")
	game._open_menu("achievements")
	await process_frame
	game.modals._page(1)
	if game.modals._page_count() != 1 or game.modals._focused_name() != "back":
		printerr("Invalid Demo achievements page")
		return false
	game.modals.close_modal()
	# Even an old profile with every permanent passage cannot restore a
	# removed board, grant extra lights, load the ending or start a voyage.
	data.prefs.passage = 1023
	data.prefs.session["pending_ending"] = true
	for idx in data.levels.size():
		if idx in order:
			continue
		data.prefs.record[str(idx)] = true
		data.prefs.reopen[str(idx)] = true
		data.prefs.level = idx
		game.picker.level_selected.emit(idx)
		if data.is_level_unlocked(idx) or data.is_cleared(idx) or data.is_island_unlocked(data.island_for(idx)) \
				or game.transition.visible or not data.restore_session(idx).is_empty() or data.ending_pending():
			printerr("Retail-only level opened ", idx)
			return false
	return data.cleared_count() == 18 and data.is_in_edition(data.resume_level())
