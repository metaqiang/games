extends Node

## The chart and mouse use the same world-space projections even in headless mode.
var picker := LevelPickerUI.new()
var chart: IslandMapCanvas
var chosen := -1
var exits := 0
var homes := 0
var failures := 0
var checks := 0


func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 16:
			printerr("FAIL: ", detail)


func button(pos: Vector2, pressed: bool, index := MOUSE_BUTTON_LEFT, emulated := false) -> void:
	var event := InputEventMouseButton.new()
	if emulated:
		event.device = InputEvent.DEVICE_ID_EMULATION
	event.position = pos * 2.0
	event.button_index = index
	event.pressed = pressed
	get_viewport().push_input(event, true)


func click(pos: Vector2, index := MOUSE_BUTTON_LEFT) -> void:
	button(pos, true, index)
	button(pos, false, index)


func tap(pos: Vector2) -> void:
	for pressed: bool in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.position = pos * 2.0
		touch.pressed = pressed
		get_viewport().push_input(touch, true)
		# The project also emits a compatibility mouse event for the first finger.
		button(pos, pressed, MOUSE_BUTTON_LEFT, true)


func inspect_projection() -> void:
	# Exercise the actual orthographic camera. Comparing two canvas helpers
	# would miss a diverging 3D tilt, aspect ratio or screen-space offset.
	chart._sync_view()
	var view := chart._view
	check(view.own_world_3d and view.size == Vector2i(chart.size), "Chart shares a world or scale with the board")
	check(view.eye.projection == Camera3D.PROJECTION_ORTHOGONAL, "Lost the chart projection")
	for id in GameData.islands.size():
		var shore := view.shores[id]
		if not shore.visible:
			continue
		check(shore.mesh is ArrayMesh and shore.mesh.get_aabb().size.y > 8.0, "Missing relief on island %d" % id)
		if id == 0:
			var beacon := shore.get_node("Beacon/SunwakeBeacon") as MeshInstance3D
			var shape := beacon.mesh.get_aabb()
			check(is_zero_approx(shape.position.y) and shape.size.y > 18.0, "Tower is floating or lost its lantern")
			var lens := view.eye.unproject_position(beacon.to_global(Vector3(0, 12.9, 3.1)))
			var glow := chart._project(0, chart.HarbourView.Model.LAMP, chart._unit())
			check(lens.distance_to(glow) < 0.4, "Tower light drifted from the lens")
		check(view.eye.unproject_position(shore.global_position).distance_to(chart._port(id)) < 0.4, "Harbour drift %d" % id)
		for j in GameData.PER_ISLAND:
			var local: Vector2 = chart._charts[id].path[j]
			var projected := view.eye.unproject_position(shore.to_global(Vector3(local.x, 0, local.y)))
			check(projected.distance_to(chart._stop(id * GameData.PER_ISLAND + j, chart._unit())) < 0.4,
					"Projected trail and pointer diverged at %d / %d" % [id, j])


func inspect_channels() -> void:
	# Channels are undirected, but the closest direction to a neighbour
	# can differ in reverse. Check both ways without crossing locked ports.
	for threshold: int in [0, 6, 16, 30, 46, 59]:
		GameData.prefs.record = {}
		for i in threshold:
			GameData.prefs.record[str(i)] = true
		picker.open_for_level(0)
		var routes := {}
		for id in GameData.islands.size():
			if not GameData.is_island_unlocked(id):
				continue
			routes[id] = []
			for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				picker.jump_to_island(id)
				picker.navigate_dir(dir.x, dir.y)
				if GameData.is_island_unlocked(picker.island_id):
					routes[id].append(picker.island_id)
		for start: int in routes:
			var queue: Array[int] = [start]
			var seen := {start: true}
			while not queue.is_empty():
				var id: int = queue.pop_front()
				for target: int in routes[id]:
					if not seen.has(target):
						seen[target] = true
						queue.append(target)
			for id in GameData.islands.size():
				check(seen.has(id) == GameData.is_island_unlocked(id), "Stranded island %d from %d at %d lights" % [id, start, threshold])
	GameData.prefs.record = {}


func inspect_directional_trails() -> void:
	# Enter each completed island at its last stop, walk back to the start,
	# then visit both arms of every fork without clicking a numbered stop.
	for idx in GameData.levels.size():
		GameData.prefs.record[str(idx)] = true
	for id in GameData.islands.size():
		var first := id * GameData.PER_ISLAND
		picker.open_for_level(first + GameData.PER_ISLAND - 1, true)
		for step in GameData.PER_ISLAND:
			picker.navigate_dir(-1, 0)
		check(picker.is_zoomed() and picker.selected_level == first, "Cannot return to start of island %d" % id)
		var seen := {}
		for step in GameData.PER_ISLAND:
			seen[picker.selected_level] = true
			for dir in [-1, 1]:
				picker.navigate_dir(0, dir)
				seen[picker.selected_level] = true
			picker.navigate_dir(1, 0)
		for j in GameData.PER_ISLAND:
			check(seen.has(first + j), "Unreachable stage %d via direction keys" % (first + j + 1))
	GameData.prefs.record = {}


func inspect_stops() -> void:
	picker.open_for_level(0)
	check(not picker.is_zoomed() and is_zero_approx(chart.zoom_progress), "Map did not open in overview")
	inspect_projection()
	var bounds := Rect2(Vector2.ZERO, chart.size)
	for i in GameData.islands.size():
		var harbour := chart._island_hit(i)
		var overview_unit := chart._unit()
		check(bounds.encloses(harbour), "Navigation outside the map")
		for other in i:
			check(not harbour.intersects(chart._island_hit(other)), "Overlapping harbours %d and %d" % [i, other])
		for j in GameData.PER_ISLAND:
			var pos := chart._stop(i * GameData.PER_ISLAND + j, overview_unit)
			check(harbour.has_point(pos), "Stone outside its harbour")
		var unlocked := GameData.is_island_unlocked(i)
		check(chart._open[i] == unlocked, "Outdated lock %d" % i)
		chosen = -1
		click(harbour.get_center())
		check(chosen == -1 and picker.island_id == i and picker.is_zoomed() == unlocked, "Harbour %d" % i)
		if not unlocked:
			check(chart.accessibility_name.contains(str(GameData.lights_required(i))), "Missing unlocking requirement")
			picker.confirm_selected()
			check(chosen == -1 and not picker.is_zoomed() and is_zero_approx(chart.zoom_progress), "Entered locked harbour")
			continue
		inspect_projection()
		var path := chart._itinerary(0, i)
		check(path[0] == 0 and path[-1] == i, "Invalid lighthouse itinerary to %d" % i)
		for k in range(1, path.size()):
			check(path[k] in chart._neighbours(path[k - 1]) and chart._open[path[k]], "Sailed off-chart or over a locked island")
		var unit := chart._unit()
		check(is_equal_approx(chart.zoom_progress, 1.0) and unit > overview_unit, "Reduced motion should magnify immediately")
		var previous_x := -INF
		for j in GameData.PER_ISLAND:
			var idx := i * GameData.PER_ISLAND + j
			var pos := chart._stop(idx, unit)
			check(bounds.encloses(Rect2(pos, Vector2.ZERO).grow(chart._radius(unit) * 1.3)), "Stop clipped %d" % idx)
			check(pos.x > previous_x, "Local route not left to right at %d" % idx)
			for k in j:
				var other := chart._stop(i * GameData.PER_ISLAND + k, unit)
				check(pos.distance_to(other) > 2.55 * chart._radius(unit), "Overlapping stops at %d" % idx)
			for parent in GameData.route_parents(idx):
				check(idx in chart.exits_from(parent), "Missing incoming branch to %d" % idx)
			previous_x = pos.x
			var playable := GameData.is_level_unlocked(idx)
			var keeper := chart._last_open_level
			chosen = -1
			click(pos)
			check(chosen == (idx if playable else -1), "Mouse selection %d" % idx)
			chosen = -1
			if not playable:
				var reason := GameData.level_lock_reason(idx)
				check(picker.selected_level == idx and not reason.is_empty() and chart.accessibility_name.contains(reason), "Missing prerequisite for %d" % idx)
				check(chart._last_open_level == keeper and GameData.is_level_unlocked(keeper), "Cat moved to locked stop %d" % idx)
			picker.confirm_selected()
			check(chosen == (idx if playable else -1), "Confirmation %d" % idx)
		picker.go_back()
		check(not picker.is_zoomed() and is_zero_approx(chart.zoom_progress) and picker.island_id == i and exits == 0,
				"Back should return to the same harbour immediately")
		if i < GameData.islands.size() - 1:
			check(bounds.has_point(chart._stop((i + 1) * GameData.PER_ISLAND, overview_unit)), "Broken sea route at %d" % i)
			if not GameData.is_island_unlocked(i + 1):
				chosen = -1
				click(chart._stop((i + 1) * GameData.PER_ISLAND, overview_unit))
				check(chosen == -1 and picker.island_id == i + 1 and not picker.is_zoomed(), "Adjacent locked stage must only preview")


func inspect_touch_fork() -> void:
	GameData.prefs.record = {}
	GameData.prefs.started = false
	GameData.prefs.reduced = true
	InputGlyphs.select_touch()
	picker.open_for_level(10)
	chosen = -1
	tap(chart._arrival_hit().get_center())
	check(picker.is_zoomed() and chosen == -1, "Touch bypassed island zoom")
	check(InputGlyphs.using_touch and picker.btn_back.tooltip_text.is_empty(), "Keyboard hint on touch map")
	tap(chart._stop(13, chart._unit()))
	check(chosen == -1 and picker.selected_level == 13 and chart._last_open_level == 10, "Locked tap moved the cat")
	check(chart.accessibility_name.contains(GameData.level_lock_reason(13)), "Missing fork explanation")
	GameData.prefs.record["10"] = true
	picker.refresh()
	check(chart._available(11) and chart._available(12) and not chart._available(13), "Fork should offer both branches")
	GameData.prefs.record["12"] = true
	picker.refresh()
	tap(chart._stop(13, chart._unit()))
	check(chosen == 13 and chart._last_open_level == 13, "Lower route did not open the junction")
	var home := picker.btn_home.get_global_rect()
	check(picker.btn_home.tooltip_text.is_empty() and home.size.y >= 56.0, "Home has the wrong touch target")
	tap(home.get_center() / 2.0)
	check(homes == 1 and exits == 0 and chosen == 13, "Touch Home leaked into the island")
	tap(picker.btn_back.get_global_rect().get_center() / 2.0)
	check(not picker.is_zoomed() and picker.island_id == 1 and exits == 0, "Touch Back skipped overview")
	tap(home.get_center() / 2.0)
	check(homes == 2 and exits == 0 and not picker.is_zoomed(), "Touch Home missed the overview")
	tap(chart._arrow_hit(-1).get_center())
	check(picker.island_id == 0 and InputGlyphs.using_touch, "Touch arrow did not change island")


func inspect_map_corners() -> void:
	for local: bool in [false, true]:
		picker.open_for_level(10, local)
		chosen = -1
		for dir: int in [-1, 1]:
			InputGlyphs.select_pad(0)
			var corner := chart._arrow_hit(dir)
			check(corner.has_area(), "Missing island shoulder prompt")
			# A real mouse press switches back to desktop controls, even
			# when the preceding input was a shoulder button or a tap.
			click(corner.get_center())
			check(not chart._arrow_hit(dir).has_area() and chart.hover_arrow == 0, "Desktop island shortcut still visible")
			check(chosen == -1 and picker.selected_level == 10 and picker.is_zoomed() == local, "Invisible corner changed the selection")


func inspect_navigation() -> void:
	GameData.prefs.record = {}
	GameData.prefs.started = false
	picker.open_for_level(0)
	chosen = -1
	click(chart._arrival_hit().get_center())
	check(picker.is_zoomed() and chosen == -1, "Arrival shortcut skipped the first trail")
	click(chart._arrival_hit().get_center())
	check(chosen == 0, "First trail shortcut did not select the first puzzle")
	picker.open_for_level(0)
	chosen = -1
	check(chart._neighbours(0).size() >= 3 and chart._neighbours(1).size() >= 4, "No hub")
	picker.navigate_dir(0, -1)
	check(picker.island_id in [2, 4], "Did not follow a northern channel")
	picker.jump_to_island(0)
	picker.navigate_dir(0, 1)
	check(picker.island_id == 3, "Did not follow the southern branch")
	picker.jump_to_island(0)
	GameData.prefs.record["10"] = true
	GameData.prefs.record["15"] = true
	click(chart._stop(10, chart._unit()))
	check(chosen == -1 and picker.is_zoomed() and picker.island_id == 1, "Island click skipped the local map")
	click(chart._stop(17, chart._unit()))
	check(chosen == 17, "Second click did not open the chosen stage")
	picker.open_for_level(0)
	chosen = -1
	var start := chart._stop(2, chart._unit())
	button(start, true)
	var motion := InputEventMouseMotion.new()
	motion.position = (start - Vector2(0.10 * chart.size.x, 0)) * 2.0
	get_viewport().push_input(motion, true)
	button(motion.position / 2.0, false)
	check(chosen == -1 and picker.island_id == 1 and not picker.is_zoomed(), "Drag accidentally opened an island")
	button(start, true, MOUSE_BUTTON_WHEEL_DOWN)
	check(picker.island_id == 2 and not picker.is_zoomed(), "Wheel skip")
	button(start, true, MOUSE_BUTTON_WHEEL_UP)
	check(picker.island_id == 1 and not picker.is_zoomed(), "Previous island via wheel")
	picker.confirm_selected()
	check(picker.is_zoomed() and chosen == -1, "First confirmation started the puzzle")
	var level := picker.selected_level
	picker.navigate_dir(1, 0)
	check(picker.selected_level == level + 1, "Did not move along the trail")
	picker.confirm_selected()
	check(chosen == level + 1, "Second confirmation did not open the focused stage")
	click(chart.size * 0.5, MOUSE_BUTTON_RIGHT)
	check(not picker.is_zoomed() and picker.island_id == 1 and exits == 0, "Right click did not return to overview")
	picker.confirm_selected()
	check(picker.is_zoomed() and picker.selected_level == level + 1, "Reopening the same island lost focus")
	for step in GameData.PER_ISLAND:
		picker.navigate_dir(-1, 0)
	check(picker.is_zoomed() and picker.selected_level == 10, "Crossed the start of the local trail")
	for step in GameData.PER_ISLAND:
		picker.navigate_dir(1, 0)
	check(picker.is_zoomed() and picker.selected_level == 19, "Crossed the end of the local trail")
	picker.navigate_dir(0, 1)
	check(picker.selected_level == 19, "Down left the end of a trail")
	for fork in [10, 15]:
		picker.open_for_level(fork, true)
		picker.navigate_dir(0, 1)
		check(picker.selected_level == fork + 2, "Could not select lower fork")
		picker.navigate_dir(0, 1)
		check(picker.selected_level == fork + 2, "Down crossed the lower branch")
		picker.navigate_dir(0, -1)
		check(picker.selected_level == fork + 1, "Could not switch to upper fork")
		picker.navigate_dir(0, -1)
		check(picker.selected_level == fork + 1, "Up crossed the upper branch")
		picker.navigate_dir(0, 1)
		picker.navigate_dir(1, 0)
		check(picker.selected_level == fork + 3, "Could not reach the junction")
		picker.navigate_dir(-1, 0)
		check(picker.selected_level == fork + 2, "Junction forgot the chosen branch")
	picker.change_island(-1)
	check(not picker.is_zoomed() and picker.island_id == 0, "Island shortcut skipped the overview")


func inspect_motion() -> void:
	chosen = -1
	GameData.prefs.record["17"] = true
	picker.open_for_level(17)
	GameData.prefs.reduced = false
	click(chart._island_hit(1).get_center())
	for frame in 5:
		await get_tree().process_frame
	inspect_projection()
	var halfway := chart.zoom_progress
	check(picker.is_zoomed() and halfway > 0.0 and halfway < 1.0, "Missing zoom transition")
	click(chart._stop(17, chart._unit()))
	picker.confirm_selected()
	check(chosen == -1 and picker.is_zoomed(), "Input leaked into a puzzle during zoom")
	picker.go_back()
	check(not picker.is_zoomed() and exits == 0, "Mid-zoom back closed the picker")
	check(is_equal_approx(chart.zoom_progress, halfway), "Reverse zoom jumped before moving")
	click(chart._island_hit(0).get_center())
	picker.confirm_selected()
	check(not picker.is_zoomed() and picker.island_id == 1 and chosen == -1, "Reverse zoom accepted input too early")
	for frame in 36:
		await get_tree().process_frame
	check(is_zero_approx(chart.zoom_progress) and picker.island_id == 1, "Reverse zoom never settled")
	picker.confirm_selected()
	for frame in 36:
		await get_tree().process_frame
	check(is_equal_approx(chart.zoom_progress, 1.0) and chosen == -1, "Zoom never settled")
	get_window().size = Vector2i(1280, 960)
	await get_tree().process_frame
	inspect_projection()
	check(chart._port(1).distance_to(chart.size * 0.5) < 1.0, "Focused island drifted on resize")
	click(chart._stop(18, chart._unit()))
	check(chosen == 18, "Settled local map did not accept selection")


func inspect_landing(source: int, destination: int, reduced: bool) -> void:
	GameData.prefs.reduced = reduced
	GameData.prefs.record[str(source)] = true
	chosen = -1
	picker.open_after_clear(source, destination)
	check(picker.is_travelling() != reduced, "Travel should respect reduced motion")
	if not reduced:
		for frame in 120:
			if not picker.is_travelling() and is_equal_approx(chart.zoom_progress, 1.0):
				break
			if picker.is_travelling():
				click(chart.size * 0.5)
				picker.confirm_selected()
				check(chosen == -1 and picker.selected_level in [source, destination], "Input leaked during travel")
			await get_tree().process_frame
	check(not picker.is_travelling() and picker.selected_level == destination and chart._voyage.is_empty(), "Landing")
	check(picker.is_zoomed() and is_equal_approx(chart.zoom_progress, 1.0), "Landing lost the local map")
	check(chart._marker_level() == destination and chart._last_open_level == destination, "Cat and selection disagree")
	picker.confirm_selected()
	check(chosen == destination, "Landing confirmation did not start the next puzzle")


func inspect_finale() -> void:
	GameData.prefs.record = {}
	GameData.prefs.reduced = true
	for i in range(GameData.FINALE_LANTERNS - GameData.FINALE_TRIALS):
		GameData.prefs.record[str(i)] = true
	picker.open_for_level(98)
	picker.confirm_selected()
	chosen = -1
	click(chart._stop(99, chart._unit()))
	check(chosen == -1 and picker.selected_level == 99, "Final trial cannot be previewed")
	for i in [90, 92, 95, 98]:
		GameData.prefs.record[str(i)] = true
	picker.open_for_level(98)
	picker.confirm_selected()
	click(chart._stop(99, chart._unit()))
	check(chosen == 99, "Final trial still locked after opening")


func _ready() -> void:
	if DisplayServer.get_name() != "headless" or not OS.get_user_data_dir().get_file().begins_with("qa-"):
		printerr("Use a disposable qa- save.")
		get_tree().quit(1)
		return
	var previous := GameData.prefs.duplicate(true)
	GameData.prefs.record = {}
	GameData.prefs.reduced = true
	GameData.prefs.sfx_enabled = false
	add_child(picker)
	chart = picker.island_canvas
	picker.level_selected.connect(func(idx: int) -> void: chosen = idx)
	picker.closed.connect(func() -> void: exits += 1)
	picker.home_requested.connect(func() -> void: homes += 1)
	picker.open_for_level(0)
	await get_tree().process_frame
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1280, 960), Vector2i(2520, 1080)]:
		get_window().size = window
		await get_tree().process_frame
		check(is_equal_approx(chart.size.aspect(), Vector2(window).aspect()), "Aspect ratio mismatch at %s" % window)
		inspect_channels()
		inspect_directional_trails()
		inspect_map_corners()
		for language: String in ["zh", "en"]:
			GameData.prefs.lang = language
			GameData.prefs.record = {}
			inspect_stops()
			for i in GameData.lights_required(2):
				GameData.prefs.record[str(i)] = true
			inspect_stops()
			for i in GameData.lights_required(9):
				GameData.prefs.record[str(i)] = true
			inspect_stops()
			GameData.developer_mode = true
			inspect_stops()
			GameData.developer_mode = false
	inspect_touch_fork()
	inspect_navigation()
	await inspect_motion()
	for reduced: bool in [false, true]:
		await inspect_landing(1, 2, reduced)
		await inspect_landing(4, 5, reduced)
		await inspect_landing(9, 10, reduced)
		await inspect_landing(11, 12, reduced)
	inspect_finale()
	picker.go_back()
	check(exits == 0, "Backing out of the local map closed the picker")
	picker.go_back()
	check(exits == 1, "Back from overview did not close the picker once")
	picker.close_picker()
	GameData.prefs = previous
	print("Chart checks %d, failures %d" % [checks, failures])
	if not failures:
		print("ARCHIPELAGO CHECK PASSED")
	get_tree().quit(1 if failures else 0)
