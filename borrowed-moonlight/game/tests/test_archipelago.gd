extends Node

## The chart and native touch targets use the same world-space projections even in headless mode.
var picker := LevelPickerUI.new()
var chart: IslandMapCanvas
var chosen := -1
var exits := 0
var departures := 0
var arrivals := 0
var moves := 0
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
	for id: int in GameData.CHART_ORDER:
		var shore := view.shores[id]
		if is_zero_approx(chart.zoom_progress):
			check(shore.visible, "Overview hid island %d" % id)
			var paint := shore.material_override as StandardMaterial3D
			check(paint.emission_enabled != GameData.is_island_unlocked(id), "Stale lock tint on island %d" % id)
		if not shore.visible:
			continue
		check(shore.mesh is ArrayMesh and shore.mesh.get_aabb().size.y > 8.0, "Missing relief on island %d" % id)
		if id == 0:
			var beacon := shore.get_node("Beacon/SunwakeBeacon") as MeshInstance3D
			var shape := beacon.mesh.get_aabb()
			check(is_zero_approx(shape.position.y) and shape.size.y > 18.0, "Tower is floating or lost its lantern")
			var lens := view.eye.unproject_position(beacon.to_global(Vector3(0, 12.9, 3.1)))
			var glow := chart._project(0, chart.HarbourView.LENS, chart._unit())
			check(lens.distance_to(glow) < 0.4, "Tower light drifted from the lens")
		check(view.eye.unproject_position(shore.global_position).distance_to(chart._port(id)) < 0.4, "Harbour drift %d" % id)
		for j in GameData.PER_ISLAND:
			var local := chart._charts[id].stops[j] + chart.Trail.LENS
			var projected := view.eye.unproject_position(shore.to_global(local))
			if is_equal_approx(chart.zoom_progress, 1.0) and id == chart._zoom_target:
				var glass := view.lamps[j].to_global(Vector3(0, (chart.Trail.LENS.y - 0.36) / 3.70, 0))
				check(view.lamps[j].visible and view.eye.unproject_position(glass).distance_to(projected) < 0.4,
						"Lamp and glow diverged at %d / %d" % [id, j])
			check(projected.distance_to(chart._stop(id * GameData.PER_ISLAND + j, chart._unit())) < 0.4,
					"Projected trail and pointer diverged at %d / %d" % [id, j])


# Exercise all 108 chart stops without changing the player's slots. The
# original 81 flags stay separate from the later voyage's stable save IDs.
func light_stop(idx: int) -> void:
	if idx < GameData.levels.size():
		GameData.prefs.record[str(idx)] = true
	else:
		var key := GameData.voyage_ids[idx - GameData.levels.size()]
		GameData.prefs.session.moons[str(key)] = true


func record_first(count: int) -> void:
	GameData.prefs.record = {}
	GameData.prefs.session = {"moons": {}}
	for i in count:
		light_stop(i)


func open_after_stop(stop: int, first := false) -> void:
	# Victory enters through the gameplay ID. Map selection returns the
	# chart position, even if a voyage shares its source ID with a puzzle.
	var previous := GameData.moon_idx
	var offshore := stop >= GameData.levels.size()
	var board := GameData.voyage_ids[stop - GameData.levels.size()] if offshore else stop
	GameData.moon_idx = board if offshore else -1
	check(GameData.chart_index(board, offshore) == stop, "Wrong chart position for %d" % stop)
	picker.open_after_clear(board, first)
	GameData.moon_idx = previous


func inspect_channels() -> void:
	# Every open port must be accessible from every other open port via
	# direction keys at each unlock threshold, including the lesson gates.
	for threshold: int in [0, 5, 9, 15, 22, 28, 34, 46, 48, 64, 80, 81, 83, 84, 92, 93, 108]:
		record_first(threshold)
		picker.open_for_level(0)
		var routes := {}
		for id: int in GameData.CHART_ORDER:
			if not GameData.is_island_unlocked(id):
				continue
			routes[id] = []
			for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				picker.jump_to_island(id)
				picker.navigate_dir(dir.x, dir.y)
				check(id == picker.island_id or picker.island_id in chart._neighbours(id), "Crossed an uncharted channel")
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
			for id: int in GameData.CHART_ORDER:
				check(seen.has(id) == GameData.is_island_unlocked(id), "Stranded island %d from %d at %d lights" % [id, start, threshold])
	record_first(0)


# A turn between two lamps is fine, a hidden fork on a plain slab
# would make the unlocking choices impossible to read from the map.
func inspect_road_shapes() -> void:
	var unique := {}
	var plans := GameData.ISLAND_TRAILS + GameData.OUTER_TRAILS
	for id: int in GameData.CHART_ORDER:
		var trail := chart._charts[id]
		check(trail.first == id * 9 and trail.path.size() == 9 and trail.stops.size() == 9, "Wrong lamp count on %d" % id)
		check(trail.cells.size() == GameData.trail_cells[id].size() + 2 * trail.wharves.size(),
				"Unexpected landing outside the trail on %d" % id)
		for j in 9:
			var idx := trail.first + j
			var at := GameData.trail_stops[idx]
			check(GameData.is_valid_stop(idx) and GameData.island_for(idx) == id
					and trail.station(at) == idx and trail.stops[j] == trail.cells[at], "Misplaced lamp %d" % idx)
		var shape := ""
		for row: String in plans[id]:
			check(row.length() == 13, "Island plan width changed")
			for symbol in row:
				shape += "." if symbol == "." else "#"
		check(not unique.has(shape), "Repeated trail silhouette")
		unique[shape] = true
		for at: Vector2i in trail.cells:
			if trail.station(at) >= 0 or trail.destination(at) >= 0:
				continue
			var exits_on_land := 0
			for dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if trail.connected(at, at + dir) and trail.destination(at + dir) < 0:
					exits_on_land += 1
			check(exits_on_land == 2, "Branch or dead end between lamps")


func inspect_directional_trails() -> void:
	# Traverse the real grid via input, with no position assignments.
	# Every tile has to be reachable and each move must be reversible.
	record_first(GameData.trail_stops.size())
	# Early charts kept the first plank one or two columns closer to
	# the landmark. Reload each recorded position, then step back ashore.
	for home: int in [28, 65, 74]:
		var trail := chart._charts[GameData.island_for(home)]
		var old := GameData.trail_stops[home]
		old.y = -1 if old.y == 0 else 5
		picker.restore_position({"level": home, "zoom": true, "x": old.x, "y": old.y})
		var target := chart.pier_destination()
		check(chart.cell == Vector2i(-6, old.y) and target >= 0 and not chart.at_departure(),
				"Legacy pier lost at %d" % home)
		if target >= 0:
			var back := -trail.outward(target)
			picker.navigate_dir(back.x, back.y)
			check(chart.cell == trail.shore(target) and not picker.sailing(), "Stranded at legacy pier %d" % home)
	for trail in chart._charts:
		var previous_moves := moves
		picker.open_for_level(trail.first, true, true)
		check(previous_moves == moves, "Opening a map caused an early autosave")
		var seen := {}
		visit_square(trail, seen)
		check(seen.size() == trail.cells.size(), "Disconnected squares on island %d" % picker.island_id)
		for j in GameData.PER_ISLAND:
			check(seen.get(trail.path[j]) == trail.first + j, "Lamp %d unreachable" % (trail.first + j))
	record_first(0)


func visit_square(trail: IslandMapCanvas.Trail, seen: Dictionary) -> void:
	var start := chart.cell
	var level := picker.station_level()
	seen[start] = level
	var spot := picker.snapshot()
	check(spot.zoom and Vector2i(spot.x, spot.y) == start, "Outdated checkpoint")
	chosen = -1
	picker.confirm_selected()
	check(chosen == level, "Mismatched lamp under the cat")
	for dir: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		var next := start + dir
		if trail.is_tip(next) and trail.connected(start, next):
			# End planks have their own traversal and checkpoint tests.
			seen[next] = -1
			continue
		var previous_moves := moves
		picker.navigate_dir(dir.x, dir.y)
		if not trail.connected(start, next):
			check(chart.cell == start and moves == previous_moves, "Walked off the trail")
			continue
		check(chart.cell == next and moves == previous_moves + 1, "A step skipped a square")
		if not seen.has(next):
			visit_square(trail, seen)
		picker.navigate_dir(-dir.x, -dir.y)
		check(chart.cell == start and picker.station_level() == level, "Could not retrace a step")


func _stand_at_shore(source: int, target: int) -> void:
	var trail := chart._charts[source]
	var shore := trail.shore(target)
	var stop := trail.station(shore)
	picker.restore_position({"level": trail.first if stop < 0 else stop, "zoom": true, "x": shore.x, "y": shore.y})
	check(picker.island_id == source and chart.cell == shore and chart.pier_destination() == -1, "Missing shore %d → %d" % [source, target])


func _grant_passage(id: int) -> void:
	if id < GameData.islands.size():
		GameData.prefs.passage |= 1 << id
	else:
		GameData.prefs.session["passage_to"] = maxi(id, int(GameData.prefs.session.get("passage_to", -1)))


func _check_channel(source: int, target: int, solved: int) -> void:
	var label := "%d → %d (%d solved)" % [source, target, solved]
	var trail := chart._charts[source]
	var far := chart._charts[target]
	var direction := trail.outward(target)
	var tip := trail.wharves[target]
	var bearing := chart.HARBOURS[target] - chart.HARBOURS[source]
	check(direction.length_squared() == 1 and Vector2(direction).dot(bearing.normalized()) > 0.3, "Pier faces away from its island " + label)
	if absf(bearing.x) > 20 and absf(bearing.y) > 20:
		check(tip.x * bearing.x > 0 and direction.y * bearing.y > 0, "Diagonal pier is on the wrong coast " + label)
	check(tip == trail.shore(target) + direction * 2 and trail.is_tip(tip) and trail.destination(tip) == target,
			"Bad departure square " + label)
	# A migrated slot can have passage to a distant coast without having
	# cleared intermediate islands. Closed neighbours must never be skipped.
	record_first(GameData.trail_stops.size() if solved == GameData.PER_ISLAND else 0)
	if solved == 1:
		light_stop(far.first)
	GameData.prefs.passage = 0
	_grant_passage(source)
	if solved > 0:
		_grant_passage(target)
	_stand_at_shore(source, target)
	chosen = -1
	var prior := departures
	picker.navigate_dir(direction.x, direction.y)
	check(chart.cell == tip - direction and not chart.at_departure() and chart.pier_destination() == target,
			"Missing first plank " + label)
	check(chart.accessibility_name.contains(GameData.island_name(target)), "Wrong sign " + label)
	var plank := picker.snapshot()
	var saves := moves
	picker.confirm_selected()
	if solved == 0 and not GameData.is_island_unlocked(target):
		check(chart.accessibility_name.contains(GameData.island_lock_reason(target)), "No unlocking requirement " + label)
		picker.navigate_dir(direction.x, direction.y)
		check(picker.snapshot() == plank and departures == prior and moves == saves, "Bypassed locked channel " + label)
		_grant_passage(target)
		picker.refresh()
	picker.navigate_dir(direction.x, direction.y)
	var landing: Vector2i = far.path[0] if solved == 0 else far.shore(source)
	var station := far.station(landing)
	if station >= 0 and not GameData.is_level_unlocked(station):
		landing += far.outward(source)
	check(picker.island_id == target and picker.is_zoomed() and chart.cell == landing, "Wrong arrival " + label)
	check(moves == saves + 1 and chosen == -1 and departures == prior + 1 and departures == arrivals and not picker.sailing(),
			"Unexpected autosave, level launch or voyage delay " + label)
	var dock := picker.snapshot()
	if solved == 0:
		check(picker.station_level() == far.first and picker.selected_level == far.first and dock.level == far.first,
				"First lamp not selected and saved on arrival " + label)
		picker.confirm_selected()
		check(chosen == far.first, "Arrival required walking to the first lamp " + label)
		chosen = -1
	picker.restore_position(JSON.parse_string(JSON.stringify(dock)))
	check(chart.cell == landing and picker.snapshot() == dock and not chart.at_departure(), "Lost arrival " + label)
	if solved == 0:
		picker.confirm_selected()
		check(chosen == far.first, "First lamp lost on resume " + label)
		chosen = -1
		return
	# On revisits, the return passage is still just outside the landing.
	var back := far.outward(source)
	if landing == far.shore(source):
		picker.navigate_dir(back.x, back.y)
	check(chart.pier_destination() == source, "No return passage " + label)
	picker.navigate_dir(back.x, back.y)
	check(picker.island_id == source and not chart.at_departure() and departures == prior + 2, "Cannot return " + label)


func inspect_coasts() -> void:
	var passage: int = GameData.prefs.passage
	check(chart.CHANNELS.size() == 18, "Changed the number of charted channels")
	for source: int in GameData.CHART_ORDER:
		var trail := chart._charts[source]
		var routes := chart._neighbours(source)
		check(trail.wharves.size() == routes.size(), "Extra or missing pier on %d" % source)
		for target in routes:
			if not trail.wharves.has(target) or not chart._charts[target].wharves.has(source):
				check(false, "Unpaired piers %d → %d" % [source, target])
				continue
			for solved: int in [0, 1, GameData.PER_ISLAND]:
				_check_channel(source, target, solved)
	GameData.prefs.passage = passage


func inspect_voyages() -> void:
	GameData.prefs.reduced = true
	record_first(0)
	picker.open_for_level(8, true, true)
	picker.navigate_dir(1, 0)
	var plank := picker.snapshot()
	check(chart.pier_destination() == 2 and picker.station_level() < 0, "Pier is missing from the ninth lamp")
	check(chart.accessibility_name.contains(GameData.island_name(2)), "Missing destination on the pier")
	var saves := moves
	var prior := departures
	picker.navigate_dir(1, 0)
	check(picker.snapshot() == plank and departures == prior and saves == moves, "Crossed a locked strait")
	picker.close_picker()
	picker.open_for_level(0, true, true)
	picker.restore_position(JSON.parse_string(JSON.stringify(plank)))
	check(picker.snapshot() == plank, "Pier position lost on restore")
	picker.navigate_dir(-1, 0)
	check(picker.station_level() == 8, "Cannot turn back from the pier")
	inspect_coasts()
	picker.open_for_level(0, true)
	picker.navigate_dir(-1, 0)
	check(picker.station_level() == 0, "West edge of the archipelago wrapped")
	record_first(GameData.trail_stops.size())
	picker.open_for_level(GameData.trail_stops.size() - 1, true)
	picker.navigate_dir(1, 0)
	check(picker.station_level() == GameData.trail_stops.size() - 1, "Last lamp wrapped to the start")
	record_first(5)
	GameData.prefs.reduced = false
	picker.open_for_level(8, true)
	picker.navigate_dir(1, 0)
	picker.navigate_dir(1, 0)
	check(picker.sailing() and picker.snapshot() == plank, "Transient end plank saved")
	picker.go_back()
	check(not picker.is_zoomed() and not picker.sailing(), "Could not leave a crossing")
	picker.return_to_island()
	check(picker.snapshot() == plank and not chart.at_departure(), "Returned to a trigger instead of a plank")
	picker.navigate_dir(1, 0)
	saves = moves
	for frame in 70:
		if not picker.sailing():
			break
		picker.navigate_dir(1, 0)
		picker.change_island(1)
		picker.confirm_selected()
		await get_tree().process_frame
	check(moves == saves + 1 and chosen == -1 and picker.station_level() == 18, "Input leaked across crossing")
	check(departures == arrivals and not picker.sailing() and chart.drift.is_zero_approx(), "Crossing did not settle")
	picker.confirm_selected()
	check(chosen == 18, "First lamp not selectable on arrival")
	chosen = -1
	record_first(GameData.levels.size())
	_stand_at_shore(0, 1)
	var north := chart._charts[0].outward(1)
	picker.navigate_dir(north.x, north.y)
	plank = picker.snapshot()
	picker.navigate_dir(north.x, north.y)
	var departed := false
	var landed := false
	for frame in 70:
		if not picker.sailing():
			break
		if picker.island_id == 0:
			check(picker.snapshot() == plank, "Saved a northern departure trigger")
			departed = departed or chart.drift.y < -1.0
		else:
			landed = landed or chart.drift.y > 1.0
		await get_tree().process_frame
	check(departed and landed and picker.island_id == 1 and chart.drift.is_zero_approx(), "Camera missed the northbound channel")
	check(departures == arrivals and not picker.sailing() and chosen == -1, "Northern voyage did not settle")
	GameData.prefs.reduced = true
	record_first(0)


func inspect_checkpoint() -> void:
	record_first(1)
	picker.open_for_level(0, true, true)
	InputGlyphs.select_keyboard()
	check(picker.btn_back.text.contains("[Esc]"), "Island-to-map key is missing")
	check(chart._next_lamp_guide().begins_with("→→") and chart._next_lamp_guide().ends_with("02"), "Missing two steps to 02")
	picker.navigate_dir(1, 0)
	var trail := picker.snapshot()
	check(trail.level == 0 and picker.station_level() == -1, "First step should reach a plain tile")
	check(chart._next_lamp_guide().begins_with("→  "), "Guide must count down on paving stones")
	picker.go_back()
	check(not picker.btn_back.visible and picker.btn_back.text.is_empty(), "Redundant back prompt on the chart")
	picker.jump_to_island(8)
	var sea := picker.snapshot()
	check(not sea.zoom and GameData.island_for(sea.level) == 8, "Did not save the highlighted port")
	picker.close_picker()
	var previous_moves := moves
	picker.open_for_level(sea.level, false, true)
	picker.restore_position(JSON.parse_string(JSON.stringify(sea)))
	check(previous_moves == moves and not picker.is_zoomed(), "Restore overwrote the destination")
	picker.confirm_selected()
	check(not picker.is_zoomed(), "Selected a closed island after a restore")
	picker.return_to_island()
	check(picker.snapshot() == trail and picker.station_level() == -1, "Lost the plain tile on return")
	picker.open_for_level(2, true)
	picker.restore_position(trail)
	check(picker.snapshot() == trail, "Plain tile not restored from an island save")
	picker.navigate_dir(1, 0)
	check(picker.station_level() == 1, "Second step did not reach stage 02")
	check(chart._next_lamp_guide().is_empty(), "Unsolved stop pointed past 02")
	picker.go_back()
	picker.return_to_island()
	check(picker.station_level() == 1 and exits == 0, "L returned to a puzzle instead of the island")
	picker.restore_position({"level": 1, "zoom": true, "x": 99, "y": 99})
	check(picker.station_level() == 1, "Invalid cell should land on the last lamp")


func inspect_signs() -> void:
	var lang: String = GameData.prefs.lang
	var bounds := Rect2(Vector2.ZERO, chart.size)
	record_first(GameData.trail_stops.size())
	for id: int in GameData.CHART_ORDER:
		picker.open_for_level(id * GameData.PER_ISLAND, true, true)
		var trail := chart._charts[id]
		var unit := chart._unit()
		for language: String in GameData.Store.LANGUAGE_NAMES:
			GameData.prefs.lang = language
			var labels: Array[Rect2] = []
			for target: int in trail.wharves:
				var sign := chart._jetty_sign(target, unit)
				var tag := "%s %s %d->%d" % [chart.size, language, id, target]
				check(bounds.encloses(sign) and sign.end.y <= chart.size.y - 28 * chart._ui(), "Jetty label clipped " + tag)
				for other in labels:
					check(not sign.grow(2).intersects(other), "Overlapping jetty labels " + tag)
				labels.append(sign)
				for lamp in GameData.PER_ISLAND:
					var point := chart._stop(trail.first + lamp, unit)
					check(not sign.grow(3.2 * unit).has_point(point), "Jetty sign covers a lantern " + tag)
				var word := chart._font_bold.get_string_size(GameData.island_name(target), HORIZONTAL_ALIGNMENT_LEFT, -1, 8)
				check(word.x <= sign.size.x - 28.0, "Island name truncated " + tag)
	GameData.prefs.lang = lang
	record_first(0)


func inspect_stops() -> void:
	picker.open_for_level(0)
	check(not picker.is_zoomed() and is_zero_approx(chart.zoom_progress), "Map did not open in overview")
	inspect_projection()
	var bounds := Rect2(Vector2.ZERO, chart.size)
	for i in GameData.CHART_ORDER.size():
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
		tap(harbour.get_center())
		check(chosen == -1 and picker.island_id == i and picker.is_zoomed() == unlocked, "Harbour %d" % i)
		if not unlocked:
			var reason := GameData.island_lock_reason(i)
			check(not reason.is_empty() and chart.accessibility_name.contains(reason), "Missing unlocking requirement")
			picker.confirm_selected()
			check(chosen == -1 and not picker.is_zoomed() and is_zero_approx(chart.zoom_progress), "Entered locked harbour")
			continue
		var first: int = i * GameData.PER_ISLAND
		if not GameData.is_cleared(first):
			check(picker.station_level() == first and picker.selected_level == first, "Missed first lamp on overview entry %d" % i)
			picker.confirm_selected()
			check(chosen == first, "Overview arrival required walking on island %d" % i)
			chosen = -1
		inspect_projection()
		var unit := chart._unit()
		check(is_equal_approx(chart.zoom_progress, 1.0) and unit > overview_unit, "Reduced motion should magnify immediately")
		var previous_x := -INF
		for j in GameData.PER_ISLAND:
			var idx := i * GameData.PER_ISLAND + j
			var pos := chart._stop(idx, unit)
			var number := chart._number_position(idx, unit)
			check(bounds.encloses(Rect2(number - Vector2(7, 6), Vector2(14, 12))), "Lamp number clipped %d" % idx)
			check(number.y > pos.y and absf(number.x - pos.x + unit * chart.Trail.LENS.x) <= 0.51,
					"Lamp number not aligned with slab %d" % idx)
			check(bounds.encloses(Rect2(pos, Vector2.ZERO).grow(chart._radius(unit) * 1.3)), "Stop clipped %d" % idx)
			if i < GameData.islands.size():
				check(pos.x >= previous_x, "Main trail reversed at %d" % idx)
			for k in j:
				var other := chart._stop(i * GameData.PER_ISLAND + k, unit)
				check(pos.distance_to(other) > 2.55 * chart._radius(unit), "Overlapping stops at %d" % idx)
			previous_x = pos.x
			if picker.station_level() != idx:
				tap(pos)
				check(chosen == -1, "A remote tap bypassed the walk")
			picker.open_for_level(idx, true)
			var playable := GameData.is_level_unlocked(idx)
			chosen = -1
			tap(chart._arrival_hit().get_center())
			check(chosen == (idx if playable else -1), "Touch selection %d" % idx)
			chosen = -1
			if not playable:
				var reason := GameData.level_lock_reason(idx)
				check(not reason.is_empty() and chart.accessibility_name.contains(reason), "Missing prerequisite for %d" % idx)
			picker.confirm_selected()
			check(chosen == (idx if playable else -1), "Confirmation %d" % idx)
			chosen = -1
		picker.go_back()
		check(not picker.is_zoomed() and is_zero_approx(chart.zoom_progress) and picker.island_id == i and exits == 0,
				"Back should return to the same harbour immediately")
		if i < GameData.CHART_ORDER.size() - 1:
			check(bounds.has_point(chart._stop((i + 1) * GameData.PER_ISLAND, overview_unit)), "Broken sea route at %d" % i)
			if not GameData.is_island_unlocked(i + 1):
				chosen = -1
				tap(chart._stop((i + 1) * GameData.PER_ISLAND, overview_unit))
				check(chosen == -1 and picker.island_id == i + 1 and not picker.is_zoomed(), "Adjacent locked stage must only preview")


func inspect_touch_fork() -> void:
	var first := 2 * GameData.PER_ISLAND
	record_first(first)
	GameData.prefs.started = false
	GameData.prefs.reduced = true
	InputGlyphs.select_touch()
	picker.open_for_level(first)
	chosen = -1
	tap(chart._arrival_hit().get_center())
	check(picker.is_zoomed() and chosen == -1, "Touch bypassed island zoom")
	check(InputGlyphs.using_touch and picker.btn_back.tooltip_text.is_empty(), "Keyboard hint on touch map")
	tap(chart._stop(first + 3, chart._unit()))
	check(chosen == -1 and picker.station_level() == first, "Remote tap moved the cat")
	GameData.prefs.record[str(first)] = true
	picker.refresh()
	check(chart._available(first + 1) and chart._available(first + 2) and not chart._available(first + 3), "Fork should offer both branches")
	GameData.prefs.record[str(first + 2)] = true
	picker.refresh()
	for dir: Vector2i in [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.RIGHT, Vector2i.UP]:
		for step in 2:
			var finger := InputEventScreenTouch.new()
			finger.position = chart.size
			finger.pressed = true
			get_viewport().push_input(finger, true)
			var swipe := InputEventScreenDrag.new()
			swipe.position = finger.position + Vector2(dir) * 48
			get_viewport().push_input(swipe, true)
			finger.position = swipe.position
			finger.pressed = false
			get_viewport().push_input(finger, true)
	check(chosen == -1 and picker.station_level() == first + 3, "Swipe failed to reach the junction")
	tap(chart._arrival_hit().get_center())
	check(chosen == first + 3, "Lower route did not open the junction")
	tap(picker.btn_back.get_global_rect().get_center() / 2.0)
	check(not picker.is_zoomed() and picker.island_id == 2 and exits == 0, "Touch Back skipped overview")
	tap(chart._arrow_hit(-1).get_center())
	check(picker.island_id == 0 and InputGlyphs.using_touch, "Touch arrow did not change island")
	check(not picker.btn_back.visible, "Touch chart repeated the back action")
	tap(chart._port(2))
	check(picker.is_zoomed() and picker.station_level() == first + 3 and exits == 0, "Touch island selection lost the last landing")


func inspect_map_corners() -> void:
	record_first(GameData.PER_ISLAND)
	for local: bool in [false, true]:
		picker.open_for_level(GameData.PER_ISLAND, local)
		chosen = -1
		for dir: int in [-1, 1]:
			InputGlyphs.select_pad(0)
			var corner := chart._arrow_hit(dir)
			check(corner.has_area(), "Missing island shoulder prompt")
			click(corner.get_center())
			check(InputGlyphs.using_gamepad, "Mouse switched gamepad prompts")
			InputGlyphs.select_keyboard()
			click(corner.get_center())
			check(not chart._arrow_hit(dir).has_area() and chart.hover_arrow == 0, "Desktop island shortcut still visible")
			check(chosen == -1 and picker.selected_level == GameData.PER_ISLAND and picker.is_zoomed() == local, "Invisible corner changed the selection")


func _walk(steps: String) -> void:
	for key in steps:
		var dir: Vector2i = {"U": Vector2i.UP, "R": Vector2i.RIGHT, "D": Vector2i.DOWN, "L": Vector2i.LEFT}[key]
		picker.navigate_dir(dir.x, dir.y)


func inspect_navigation() -> void:
	GameData.prefs.record = {}
	GameData.prefs.started = false
	picker.open_for_level(0)
	chosen = -1
	tap(chart._arrival_hit().get_center())
	check(picker.is_zoomed() and chosen == -1, "Arrival shortcut skipped the first trail")
	tap(chart._arrival_hit().get_center())
	check(chosen == 0, "First trail shortcut did not select the first puzzle")
	picker.open_for_level(0)
	chosen = -1
	check(chart._neighbours(0).size() >= 3 and chart._neighbours(2).size() >= 4, "No hub")
	picker.navigate_dir(0, -1)
	check(picker.island_id in [1, 4], "Did not follow a northern channel")
	picker.jump_to_island(0)
	picker.navigate_dir(0, 1)
	check(picker.island_id == 3, "Did not follow the southern branch")
	picker.jump_to_island(0)
	var first := GameData.PER_ISLAND
	record_first(2 * first + 5)
	picker.refresh()
	tap(chart._stop(first, chart._unit()))
	check(chosen == -1 and picker.is_zoomed() and picker.island_id == 1, "Island click skipped the local map")
	tap(chart._stop(first + 6, chart._unit()))
	check(chosen == -1 and picker.station_level() == first, "Second click skipped the trail")
	picker.open_for_level(0)
	chosen = -1
	var start := chart._island_hit(0).get_center()
	var finger := InputEventScreenTouch.new()
	finger.position = start * 2.0
	finger.pressed = true
	get_viewport().push_input(finger, true)
	var motion := InputEventScreenDrag.new()
	motion.position = (start - Vector2(0.10 * chart.size.x, 0)) * 2.0
	get_viewport().push_input(motion, true)
	finger.position = motion.position
	finger.pressed = false
	get_viewport().push_input(finger, true)
	check(chosen == -1 and picker.island_id == 2 and not picker.is_zoomed(), "Drag accidentally opened an island")
	for direction in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
		button(start, true, direction)
		check(picker.island_id == 2 and not picker.is_zoomed(), "Wheel changed island")
	picker.confirm_selected()
	check(picker.is_zoomed() and chosen == -1, "First confirmation started the puzzle")
	var level := picker.selected_level
	picker.navigate_dir(0, -1)
	picker.confirm_selected()
	check(chosen == -1 and picker.station_level() == -1, "Confirmed a plain square")
	picker.navigate_dir(0, -1)
	picker.navigate_dir(1, 0)
	picker.navigate_dir(1, 0)
	check(picker.selected_level == level + 1, "Did not move along the trail")
	picker.confirm_selected()
	check(chosen == level + 1, "Second confirmation did not open the focused stage")
	click(chart.size * 0.5, MOUSE_BUTTON_RIGHT)
	check(picker.is_zoomed(), "Mouse right button changed zoom")
	picker.go_back()
	check(not picker.is_zoomed() and picker.island_id == 2 and exits == 0, "Back did not return to overview")
	picker.confirm_selected()
	check(picker.is_zoomed() and picker.selected_level == level + 1, "Reopening the same island lost focus")
	# The tidal basin turns down before heading east. Brass takes a
	# longer quay east at the same fork. The bridge island has two spans.
	for journey: Array in [[4, "DDRR", 6, "RRUU", 7], [first + 4, "RRRR", first + 7, "RRUU", first + 8],
			[2 * first, "DDRR", 2 * first + 2, "RRUU", 2 * first + 3],
			[2 * first + 4, "DDRRRR", 2 * first + 6, "UU", 2 * first + 7]]:
		picker.open_for_level(journey[0], true)
		_walk(journey[1])
		check(picker.station_level() == journey[2], "Could not reach lower branch")
		if journey[0] == 4:
			picker.navigate_dir(0, -1)
			check(picker.station_level() == journey[2], "Walked across an empty valley")
		_walk(journey[3])
		check(picker.station_level() == journey[4], "Could not reach the junction")
	picker.change_island(-1)
	check(not picker.is_zoomed() and picker.island_id == 0, "Island shortcut skipped the overview")


func inspect_replay_prompts() -> void:
	var language := String(GameData.prefs.lang)
	record_first(GameData.trail_stops.size())
	for code: String in GameData.Store.LANGUAGE_NAMES:
		GameData.prefs.lang = code
		for idx in GameData.trail_stops.size():
			open_after_stop(idx)
			var layout := chart._arrival_layout(true)
			check(layout.verb == GameData.loc("重玩", "Restart"), "Solved stage needs an explicit replay label")
			check(layout.width < chart.size.x - 120, "Replay prompt overlaps navigation in %s, L%d" % [code, idx + 1])
	GameData.prefs.lang = language
	picker.close_picker()


func inspect_motion() -> void:
	chosen = -1
	GameData.prefs.reduced = false
	picker.open_for_level(0, true, true)
	picker.introduce_archipelago()
	var lamp := picker.snapshot()
	picker._flight(0.98)
	check(chart.first_flight and chart.zoom_progress == 0.0 and picker._veil.color.a == 0.0, "No archipelago hold")
	picker._flight(2.0)
	check(chart.zoom_progress > 0.4 and chart.zoom_progress < 0.7 and lamp == picker.snapshot(), "Flight moved save")
	picker.confirm_selected()
	check(not chart.first_flight and chart.zoom_progress == 1.0 and chosen == -1 and picker.station_level() == 0, "Skip entered a level")
	picker.close_picker()
	GameData.prefs.reduced = true
	picker.open_for_level(0, true, true)
	picker.introduce_archipelago()
	check(not chart.first_flight and chart.zoom_progress == 1.0 and picker.lbl_island_title.modulate.a == 1.0, "Reduced flight")
	picker.close_picker()
	var last := 2 * GameData.PER_ISLAND - 1
	record_first(last)
	picker.open_for_level(last - 1)
	GameData.prefs.reduced = false
	tap(chart._island_hit(1).get_center())
	for frame in 5:
		await get_tree().process_frame
	inspect_projection()
	var halfway := chart.zoom_progress
	check(picker.is_zoomed() and halfway > 0.0 and halfway < 1.0, "Missing zoom transition")
	tap(chart._stop(last - 1, chart._unit()))
	picker.confirm_selected()
	check(chosen == -1 and picker.is_zoomed(), "Input leaked into a puzzle during zoom")
	picker.go_back()
	check(not picker.is_zoomed() and exits == 0, "Mid-zoom back closed the picker")
	check(is_equal_approx(chart.zoom_progress, halfway), "Reverse zoom jumped before moving")
	tap(chart._island_hit(0).get_center())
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
	_walk("RRUU")
	tap(chart._arrival_hit().get_center())
	check(chosen == last, "Settled local map did not accept selection")


func inspect_stride() -> void:
	GameData.prefs.reduced = false
	record_first(GameData.levels.size())
	var cat := chart._view.keeper
	for dir: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
		var stage := 0 if dir.x > 0 else 1 if dir.x < 0 else 4
		picker.open_for_level(stage, true)
		var start := chart._feet()
		picker.navigate_dir(dir.x, dir.y)
		var end := chart._charts[0].cells[chart.cell] + chart.Trail.PAWS
		chart._process(0.5 * chart.WALK_TIME)
		chart._sync_view()
		cat._process(0.07)
		check(chart._feet().y > maxf(start.y, end.y), "Paws failed to clear a ledge")
		check(cat._move.normalized().is_equal_approx(Vector3(dir.x, 0, dir.y)), "Keeper faces the wrong way")
		check(cat._step > 0.9 and chart._view._shadow.visible, "Did not animate the stride and shadow")
		chart._process(chart.WALK_TIME)
		chart._sync_view()
		check(chart._feet().is_equal_approx(end) and cat._step == 0, "Keeper didn't settle")


func inspect_lanterns() -> void:
	record_first(GameData.levels.size())
	GameData.prefs.reduced = false
	picker.open_for_level(0, true)
	var start := chart._feet()
	picker.navigate_dir(1, 0)
	check(chart._feet().is_equal_approx(start), "Cat moved before the animation")
	chart._process(0.5 * chart.WALK_TIME)
	var midway := chart._feet()
	check(midway.x > start.x and midway.x < start.x + chart.Trail.TILE, "Missing walk animation")
	picker.navigate_dir(-1, 0)
	check(chart._feet().is_equal_approx(midway), "Changing direction jumped to the edge")
	picker.navigate_dir(1, 0)
	chart._process(chart.WALK_TIME)
	check(is_equal_approx(chart._feet().x - start.x, chart.Trail.TILE), "Wrong stride length")
	chart._sync_view()
	check(chart._view._tiles.visible and chart._view._tiles.get_child_count() >= chart._charts[0].cells.size(), "Missing walkable slabs")
	record_first(1)
	picker.open_after_clear(0, true)
	chart._sync_view()
	check(chart._lamp_states[0] == chart.HarbourView.Lamp.OPEN, "First light started lit")
	chart._process(0.5)
	chart._sync_view()
	check(chart._lamp_states[0] == chart.HarbourView.Lamp.LIT and chart._lamp_states[1] == chart.HarbourView.Lamp.OPEN
			and chart._lamp_states[2] == chart.HarbourView.Lamp.SHUT, "Incorrect cleared, open or shut lantern glass")
	picker.open_after_clear(0)
	check(chart._spark_stop == -1 and chart._lamp_states[0] == chart.HarbourView.Lamp.LIT, "Relit on replay")
	picker.open_after_clear(0, true)
	chart._sync_view()
	GameData.prefs.reduced = true
	chart._process(0.05)
	chart._sync_view()
	check(chart._lamp_states[0] == chart.HarbourView.Lamp.LIT, "Reduced motion interrupted the lighting of a completed lamp")
	picker.open_after_clear(0, true)
	picker.navigate_dir(1, 0)
	check(chart._spark_stop == -1 and chart._walk_fraction == 1.0, "Reduced motion still animates")


func inspect_lamp_states() -> void:
	var view := chart._view
	GameData.prefs.reduced = true
	check(view._marks[0] != view._marks[1] and view._marks[1] != view._marks[2]
			and view._marks[0] != view._marks[2], "Lamp states rely on colour alone")
	# On each island, stand next to each kind of lantern. The selection
	# should never turn the unlocked prism into a burning wick.
	for trail in chart._charts:
		record_first(trail.first + 1)
		for offset: int in [0, 1, 7]:
			picker.open_for_level(trail.first + offset, true)
			chart._sync_view()
			for j in GameData.PER_ISLAND:
				var idx := trail.first + j
				var state := view.Lamp.OPEN if GameData.is_level_unlocked(idx) else view.Lamp.SHUT
				if GameData.is_cleared(idx):
					state = view.Lamp.LIT
				check(view._crowns[j].is_visible_in_tree() and view._crowns[j].mesh == view._marks[state], "Incorrect lamp shape at %d" % idx)
				var rock: Color = view._landings[j].get_shader_parameter("rock")
				check(rock.is_equal_approx(view.PAVING[state]), "Stale paving at %d" % idx)
		picker.go_back()
		chart._sync_view()
		check(not view._crowns[0].visible, "Stray glass on the sea chart")


func inspect_landing(source: int, reduced: bool) -> void:
	GameData.prefs.reduced = reduced
	record_first(source + 1)
	chosen = -1
	open_after_stop(source)
	check(picker.is_zoomed() and is_equal_approx(chart.zoom_progress, 1.0), "Clear lost the local map")
	for frame in 64:
		await get_tree().process_frame
		check(chosen == -1 and picker.selected_level == source, "Advanced from %d without input" % source)
		check(chart._marker_level() == source and picker.station_level() == source, "Cat left cleared stage %d" % source)
	check(not picker.btn_back.disabled, "Map controls blocked after a clear")
	picker.confirm_selected()
	check(chosen == source, "Replay did not start at %d" % source)
	if source == 4 or source == 18:
		for dir: int in [-1, 1]:
			open_after_stop(source)
			for step in 2:
				picker.navigate_dir(0, dir)
			for step in 2:
				picker.navigate_dir(1, 0)
			var branch := source + (1 if dir < 0 else 2)
			check(picker.selected_level == branch and picker.station_level() == branch, "Branch unavailable after clear")
			picker.confirm_selected()
			check(chosen == branch, "Could not confirm chosen branch")


func inspect_outer_voyage() -> void:
	var previous := GameData.prefs.duplicate(true)
	GameData.prefs.reduced = true
	GameData.prefs.passage = 0
	record_first(0)
	picker.open_for_level(0)
	inspect_projection()
	chosen = -1
	_walk("RRRRR")
	for id in [9, 10, 11]:
		if id != 9:
			_walk("D")
		check(picker.island_id == id, "Directional navigation missed offshore stop %d" % id)
		picker.confirm_selected()
		var reason := GameData.island_lock_reason(id)
		check(not chart._open[id] and picker.island_id == id and not picker.is_zoomed() and chosen == -1
				and not reason.is_empty() and chart.accessibility_name.contains(reason),
				"Missing locked preview of outer island %d" % id)
	GameData.developer_mode = true
	picker.open_for_level(0)
	for idx in GameData.trail_stops.size():
		check(GameData.is_level_unlocked(idx), "Rehearsal blocked stop %d" % idx)
	GameData.developer_mode = false
	check(not GameData.is_island_unlocked(9), "Rehearsal granted a crossing")

	record_first(80)
	check(not GameData.is_island_unlocked(9), "Skipped the homecoming")
	light_stop(80)
	open_after_stop(80, true)
	check(picker.station_level() == 81 and picker.snapshot() == picker.chart_after_clear(80)
			and chosen == -1 and GameData.level_number(81) == 82, "Homecoming missed lamp 82")
	for id: int in [9, 10]:
		var first := id * GameData.PER_ISLAND
		record_first(first)
		for j in GameData.PER_ISLAND:
			check(GameData.is_level_unlocked(first + j), "Outer lamp gated by a main trail %d" % (first + j))
		# A player can start anywhere. Check all 84 triples, including
		# selections that omit both ends of the trail.
		for a in 7:
			for b in range(a + 1, 8):
				for c in range(b + 1, 9):
					record_first(first)
					light_stop(first + a)
					light_stop(first + b)
					check(not GameData.is_island_unlocked(id + 1), "Two lamps opened the strait at %d" % id)
					light_stop(first + c)
					check(GameData.is_island_unlocked(id + 1) and GameData.island_cleared_count(id) == 3,
							"Strait did not open for %d lamps %d/%d/%d" % [id, a, b, c])
		open_after_stop(first + 8, true)
		check(picker.station_level() == first + 8 and not picker.sailing(), "Three lights forced a voyage")
		picker.open_for_level(first)
		picker.navigate_dir(0, 1)
		check(picker.island_id == id + 1 and not picker.is_zoomed(), "Down missed the next outer island")
		picker.confirm_selected()
		check(picker.station_level() == first + 9 and chosen == -1, "Crossing opened the wrong lamp")
	record_first(90)
	open_after_stop(80, true)
	check(picker.station_level() == 80 and picker.chart_after_clear(80).is_empty(),
			"Homecoming skipped over a completed first destination")
	record_first(108)
	check(GameData.cleared_count() == 81 and GameData.island_cleared_count(11) == 9,
			"Outer lamps changed campaign progress")
	open_after_stop(107, true)
	check(picker.station_level() == 107 and chosen == -1 and not picker.sailing(), "Last voyage wrapped around")
	picker.close_picker()
	GameData.prefs = previous


func inspect_chapter_voyages() -> void:
	var previous := GameData.prefs.duplicate(true)
	chosen = -1
	GameData.prefs.reduced = true
	GameData.prefs.passage = 0
	record_first(0)
	for chapter in GameData.CHAPTERS.size():
		var port: int = GameData.CHAPTERS[chapter]
		var end := (port + 1) * GameData.PER_ISLAND - 1
		for offset in GameData.PER_ISLAND:
			GameData.prefs.record[str(port * GameData.PER_ISLAND + offset)] = true
		var lamp: int = GameData.CHART_ORDER[chapter + 1] * GameData.PER_ISLAND
		picker.open_after_clear(end, true)
		check(picker.station_level() == lamp and not picker.sailing() and chosen == -1,
				"Reduced voyage skipped a chapter or auto-entered a puzzle at %d" % GameData.level_number(end))
		picker.open_after_clear(end, false)
		check(picker.station_level() == end and not picker.sailing(), "Replay changed island")
	# Chart 18 -> 19. Leave a branch behind, and resume a partially played
	# destination rather than walking through its solved lamps.
	record_first(10)
	GameData.prefs.record["26"] = true
	GameData.prefs.reduced = false
	picker.open_after_clear(26, true)
	var target := picker.snapshot()
	check(picker.sailing() and chart.voyage == [2, 1] and target.level == 10 and target.zoom,
			"Wrong course or save point leaving Twilight Bridge")
	picker._crossing.custom_step(1.35)
	check(is_zero_approx(chart.zoom_progress) and chart.voyage_progress > 0.0
			and chart.voyage_progress < 1.0 and picker.snapshot() == target, "Missing overview or unstable save")
	picker.navigate_dir(1, 0)
	picker._crossing.custom_step(1.2)
	check(picker.station_level() == 10 and picker.snapshot() == target and chosen == -1
			and not picker.sailing() and is_equal_approx(chart.zoom_progress, 1.0), "Journey missed the next unlit lamp")
	picker.open_after_clear(26, true)
	picker.confirm_selected()
	check(not picker.sailing() and picker.station_level() == 10 and chosen == -1, "Skip opened a board")
	picker.open_after_clear(26, true)
	picker._crossing.custom_step(1.3)
	picker.go_back()
	check(not picker.is_zoomed() and not picker.sailing() and picker.snapshot().home == 26,
			"Back failed to cancel the voyage")
	picker.restore_position(target)
	check(picker.station_level() == 10 and picker.snapshot() == target, "Reloaded on the water")
	GameData.prefs.record.erase("26")
	GameData.developer_mode = true
	GameData.record_win(26, 1)
	picker.open_after_clear(26, true)
	check(picker.sailing() and picker.snapshot().level == 10, "Manual rehearsal missed a voyage")
	picker.confirm_selected()
	picker.open_after_clear(26)
	check(not picker.sailing() and picker.station_level() == 26, "Rehearsal replay moved the cat")
	GameData.developer_mode = false
	check(not GameData.is_cleared(26), "Rehearsal voyage changed the player's progress")
	record_first(0)
	GameData.prefs.passage = (1 << 2) | (1 << 6)
	GameData.prefs.record["26"] = true
	picker.open_after_clear(26, true)
	check(not picker.sailing() and picker.station_level() == 26, "Crossed a locked strait on a migrated save")
	# The final shore can be open with only its separately locked finale left.
	GameData.prefs.reduced = true
	GameData.prefs.passage = (1 << 7) | (1 << 8)
	record_first(0)
	for idx in range(71, 80):
		GameData.prefs.record[str(idx)] = true
	picker.open_after_clear(71, true)
	check(picker.station_level() == 71 and picker.chart_after_clear(71).is_empty(), "Sailed to a locked finale")
	GameData.prefs.passage |= 1 << 9
	picker.open_after_clear(71, true)
	check(picker.station_level() == 80 and picker.snapshot() == picker.chart_after_clear(71), "Missed inherited finale access")
	check(departures == arrivals, "Unbalanced crossing events")
	picker.close_picker()
	GameData.prefs = previous


func inspect_finale() -> void:
	GameData.prefs.reduced = true
	var last := GameData.levels.size() - 1
	var first := GameData.levels.size() - GameData.PER_ISLAND
	record_first(first)
	picker.open_for_level(last - 1, true)
	chosen = -1
	_walk("RRUU")
	picker.confirm_selected()
	check(chosen == -1 and picker.selected_level == last, "Final trial cannot be previewed")
	for i in GameData.FINALE_TRIALS:
		GameData.prefs.record[str(first + i)] = true
	picker.refresh()
	tap(chart._arrival_hit().get_center())
	check(chosen == last, "Final trial still locked after opening")


func _ready() -> void:
	if DisplayServer.get_name() != "headless" or not OS.get_user_data_dir().get_file().begins_with("qa-"):
		printerr("Use a disposable qa- save.")
		get_tree().quit(1)
		return
	var previous := GameData.prefs.duplicate(true)
	record_first(0)
	GameData.prefs.passage = 0
	GameData.prefs.started = false
	GameData.prefs.reopen = {}
	GameData.prefs.reduced = true
	GameData.prefs.sfx_enabled = false
	add_child(picker)
	chart = picker.island_canvas
	check(GameData.CHART_ORDER.size() == 12 and chart.HARBOURS.size() == 12 and chart._view.shores.size() == 12
			and GameData.ISLAND_TRAILS.size() + GameData.OUTER_TRAILS.size() == 12 and chart._charts.size() == 12,
			"Expected twelve islands on the chart")
	check(GameData.trail_stops.size() == 108 and GameData.PER_ISLAND == 9 and not GameData.is_valid_stop(108),
			"Expected 108 individually numbered stops")
	inspect_road_shapes()
	picker.level_selected.connect(func(idx: int) -> void: chosen = idx)
	picker.closed.connect(func() -> void: exits += 1)
	picker.location_changed.connect(func() -> void: moves += 1)
	picker.voyage_started.connect(func() -> void: departures += 1)
	picker.voyage_finished.connect(func() -> void: arrivals += 1)
	picker.open_for_level(0)
	await get_tree().process_frame
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1280, 960), Vector2i(2520, 1080)]:
		get_window().size = window
		await get_tree().process_frame
		check(is_equal_approx(chart.size.aspect(), Vector2(window).aspect()), "Aspect ratio mismatch at %s" % window)
		inspect_channels()
		inspect_directional_trails()
		inspect_map_corners()
		inspect_signs()
		for language: String in ["zh", "en"]:
			GameData.prefs.lang = language
			record_first(0)
			inspect_stops()
			record_first(GameData.lights_required(2))
			inspect_stops()
			record_first(GameData.lights_required(4))
			inspect_stops()
			record_first(GameData.levels.size() - GameData.PER_ISLAND)
			inspect_stops()
			record_first(GameData.levels.size())
			inspect_stops()
			record_first(0)
			GameData.developer_mode = true
			inspect_stops()
			GameData.developer_mode = false
	get_window().size = Vector2i(1280, 720)
	await get_tree().process_frame
	inspect_replay_prompts()
	inspect_checkpoint()
	await inspect_voyages()
	inspect_touch_fork()
	inspect_navigation()
	await inspect_motion()
	inspect_stride()
	inspect_lanterns()
	inspect_lamp_states()
	for reduced: bool in [false, true]:
		for source in [0, 4, 5, 8, 18, 80, 81, 94, 107]:
			await inspect_landing(source, reduced)
	inspect_chapter_voyages()
	inspect_outer_voyage()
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
