extends Node

## The chart and mouse use the same world-space projections even in headless mode.
var picker := LevelPickerUI.new()
var chart: IslandMapCanvas
var chosen := -1
var exits := 0
var failures := 0
var checks := 0


func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 16:
			printerr("FAIL: ", detail)


func button(pos: Vector2, pressed: bool, index := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = pos * 2.0
	event.button_index = index
	event.pressed = pressed
	get_viewport().push_input(event, true)


func click(pos: Vector2, index := MOUSE_BUTTON_LEFT) -> void:
	button(pos, true, index)
	button(pos, false, index)


func inspect_stops() -> void:
	picker.open_for_level(0)
	check(not picker.is_zoomed() and is_zero_approx(chart.zoom_progress), "Map did not open in overview")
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
			previous_x = pos.x
			var playable := GameData.is_level_unlocked(idx)
			chosen = -1
			click(pos)
			check(chosen == (idx if playable else -1), "Mouse selection %d" % idx)
			chosen = -1
			if not playable:
				check(picker.selected_level == idx and chart.accessibility_name.contains(GameData.finale_reason()), "Missing finale preview")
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
	check(chart._neighbours(0).size() >= 4, "No hub")
	picker.navigate_dir(0, -1)
	check(picker.island_id in [2, 4], "Did not follow a northern channel")
	picker.jump_to_island(0)
	picker.navigate_dir(0, 1)
	check(picker.island_id == 3, "Did not follow the southern branch")
	picker.jump_to_island(0)
	click(chart._stop(5, chart._unit()))
	check(chosen == -1 and picker.is_zoomed() and picker.island_id == 1, "Island click skipped the local map")
	click(chart._stop(7, chart._unit()))
	check(chosen == 7, "Second click did not open the chosen stage")
	picker.open_for_level(0)
	chosen = -1
	var start := chart._stop(2, chart._unit())
	button(start, true)
	var motion := InputEventMouseMotion.new()
	motion.position = (start - Vector2(0.2 * chart.size.x, 0)) * 2.0
	get_viewport().push_input(motion, true)
	button(motion.position / 2.0, false)
	check(chosen == -1 and picker.island_id == 1 and not picker.is_zoomed(), "Drag accidentally opened an island")
	button(start, true, MOUSE_BUTTON_WHEEL_DOWN)
	check(picker.island_id == 2 and not picker.is_zoomed(), "Wheel skip")
	click(chart._arrow_hit(-1).get_center())
	check(picker.island_id == 1 and not picker.is_zoomed(), "Previous shortcut")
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
	check(picker.is_zoomed() and picker.selected_level == 5, "Crossed the start of the local trail")
	for step in GameData.PER_ISLAND:
		picker.navigate_dir(1, 0)
	check(picker.is_zoomed() and picker.selected_level == 9, "Crossed the end of the local trail")
	picker.change_island(-1)
	check(not picker.is_zoomed() and picker.island_id == 0, "Island shortcut skipped the overview")


func inspect_motion() -> void:
	chosen = -1
	picker.open_for_level(7)
	GameData.prefs.reduced = false
	click(chart._island_hit(1).get_center())
	for frame in 5:
		await get_tree().process_frame
	var halfway := chart.zoom_progress
	check(picker.is_zoomed() and halfway > 0.0 and halfway < 1.0, "Missing zoom transition")
	click(chart._stop(7, chart._unit()))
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
	check(chart._port(1).distance_to(chart.size * 0.5) < 1.0, "Focused island drifted on resize")
	click(chart._stop(8, chart._unit()))
	check(chosen == 8, "Settled local map did not accept selection")


func inspect_landing(source: int, destination: int, reduced: bool) -> void:
	GameData.prefs.reduced = reduced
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
	picker.confirm_selected()
	check(chosen == destination, "Landing confirmation did not start the next puzzle")


func inspect_finale() -> void:
	GameData.prefs.record = {}
	GameData.prefs.reduced = true
	for i in range(38):
		GameData.prefs.record[str(i)] = true
	picker.open_for_level(48)
	picker.confirm_selected()
	chosen = -1
	click(chart._stop(49, chart._unit()))
	check(chosen == -1 and picker.selected_level == 49, "Final trial cannot be previewed")
	for i in [45, 47]:
		GameData.prefs.record[str(i)] = true
	picker.open_for_level(48)
	picker.confirm_selected()
	click(chart._stop(49, chart._unit()))
	check(chosen == 49, "Final trial still locked after opening")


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
	picker.open_for_level(0)
	await get_tree().process_frame
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1280, 960), Vector2i(2520, 1080)]:
		get_window().size = window
		await get_tree().process_frame
		check(is_equal_approx(chart.size.aspect(), Vector2(window).aspect()), "Aspect ratio mismatch at %s" % window)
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
	inspect_navigation()
	await inspect_motion()
	for reduced: bool in [false, true]:
		await inspect_landing(1, 2, reduced)
		await inspect_landing(4, 5, reduced)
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
