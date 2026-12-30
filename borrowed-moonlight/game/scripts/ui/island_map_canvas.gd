class_name IslandMapCanvas
extends Control

## One navigable sea chart. All vessels, islands and hit areas share one projection.

signal stage_clicked(level_idx: int)
signal step_requested(dx: int, dy: int)
signal island_clicked(island_idx: int)
signal island_focused(island_idx: int)
signal sail_requested(delta: int)

const Grid := preload("res://scripts/world/district_lights.gd")
const HarbourView := preload("res://scripts/ui/archipelago_view.gd")
const Trail := preload("res://scripts/ui/lantern_trail.gd")
const DemoPreview := preload("res://scripts/ui/demo_preview.gd")

const RESIDENTS: Array = [
	["..a.....a..","a..a...a..a",".abbbbbba..","aabbbbbbb.a",".bwbbbbwbb.","aa.bbdbb.aa","..ccccccc..","..bcbbbcb..",".aa.ccc.aa."],
	["a.......a..","aa.....aa..","aba...aba..","aabbbbbaa..",".bbbbbbb..w",".bdbbbdb..w",".wwbdwww.bb","..wwwww.bba","..bbwbbaaa.","..cc.cc...."],
	[".....a.....","....aba....","..aabbbaa..","aabbbbbbbaa","abbwbbbwbba",".acbbcbbca.","...accca...",".....b.....",".....c.....","....c......"],
	["...aabb.....","..abbbaa....",".abbcbbbb.aa",".bcbbbcbbbbb","abbbbcbbbdab","caccaaccbbbb",".wawawawacc.","..cc...cc..."],
	["...aa......","..abbbb....","..bdbbb....","aaawwwbb...","..wwbbbb..a","..wwbbbaaa.","...wwbbaa..","....cca....","....c.c...."],
	["...ab..ba..","...ab..ba..","...aa..aa..","..bbbbbbb..",".bbbbbbbbb.",".bwbbbbbwb.",".bcbbdbbcb.","..bbbbbbb..","..abbbbba..",".aaa...aaa."],
	["....aaa....","..aabbaa...",".abbbbbba..","abbwbbbwba.","abbbbbbbba.","acbcbcbcba.",".cccccccc..","..a.b.a.b..",".a..b..a.b.","....b..a..."],
	["a....a....a","aa...a...aa","abba...abba","abawbdbwaba","cabbwcwbbac",".ccbbabbcc.","..cbcacbc..",".baababaab.",".ba..c..ab.","..a.....a.."],
	["a.a.......a.a","bbb.......bbb",".bb..a.a..bb.","..cbbbbbbbc..","...bwbbbwb...",".cbbbbbbbbbc.","..bbbaaaaab..",".ccaaaaaaacc.","c..cc...cc..c"],
	["....bbb....","...bbbbb...","..bbbbbbb..","..baabaab..","..bwaaawb..","..baadaab..",".bbaaaaabb.","bcaaaaaaacb","bcaaaaaaacb",".caaaaaaac.","..ccccccc..","..ddd.ddd.."]
]

var _view: HarbourView
var island_id: int = 0
var selected_level: int = 0
var hover_stage: int = -1
var hover_island: int = -1
var hover_arrow: int = 0 # -1 left, +1 right

const HARBOURS := Trail.HARBOURS
const CHANNELS := Trail.CHANNELS
const ZOOM_TIME := 0.42
var zoomed := false
var zoom_progress := 0.0
var _zoom_phase := 0.0
var first_flight := false
var voyage: Array[int] = []
var voyage_progress := 0.0
var _zoom_target := 0
var drift := Vector2.ZERO
var _clock := 0.0
var _drag_start := Vector2.ZERO
var _pressed := false
var _dragging := false
var _locked_pulse := 0.0
var _complete: Array[bool] = []
var _beacons: Array[int] = []
var _open: Array[bool] = []
var _availability: Dictionary = {}
var _charts: Array[Trail] = []
var _lamp_states := PackedInt32Array()
var _spark_stop := -1
var _spark_time := 0.0
const WALK_TIME := 0.14
var cell := Vector2i.ZERO
var _previous := Vector2i.ZERO
var _walk_fraction := 1.0
var _stride := 0
var _lights := 0
var _font_bold: Font
var _focus: Array[float] = []
var _cutout := Vector4.ZERO
var _preview: DemoPreview
var _preview_enabled := false


func _ready() -> void:
	_font_bold = UITheme.get_font(true)
	_view = HarbourView.new()
	add_child(_view)
	for i in GameData.islands.size():
		_charts.append(_chart_data(i))
		_focus.append(0.0)
	_view.build(GameData.islands, _charts)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(_clear_hover)
	resized.connect(_fit_edges)
	GameData.settings_changed.connect(_refresh_preview)
	_fit_edges()
	set_state(island_id, selected_level)


func _fit_edges() -> void:
	_cutout = InputGlyphs.safe_insets(size)
	_refresh_preview()


func enable_preview(enabled: bool) -> void:
	_preview_enabled = enabled
	_refresh_preview()


func _refresh_preview() -> void:
	if not _preview_enabled or not GameData.is_public_demo() or zoomed or zoom_progress > 0.0 \
			or first_flight or not voyage.is_empty() or not DemoPreview.EXAMPLES.has(island_id) \
			or _open.is_empty() or _open[island_id] or size.x < 100.0 or size.y < 100.0:
		if _preview != null:
			_preview.stop()
		return
	if _preview == null:
		_preview = DemoPreview.new()
		_preview.name = "DemoPreview"
		add_child(_preview)
	# Keep the projection in the open water between the two channels.
	# Even at 16:9 it clears every harbour's full interaction rectangle.
	var middle := Vector2((_port(2).x + _port(8).x) * 0.5, (_port(6).y + _port(7).y) * 0.5 + 4.5 * _ui())
	var span := Vector2(174, 96) * _ui()
	_preview.show_island(island_id, Rect2((middle - span * 0.5).round(), span))


func _clear_hover() -> void:
	hover_stage = -1
	hover_island = -1
	hover_arrow = 0
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	queue_redraw()


func set_state(isl_id: int, sel_level: int, sail_dir: int = 0) -> void:
	_clear_hover()
	_locked_pulse = 0.0
	_pressed = false
	_dragging = false
	island_id = clampi(isl_id, 0, GameData.islands.size() - 1)
	selected_level = clampi(sel_level, 0, GameData.levels.size() - 1)
	_lights = GameData.cleared_count()
	_complete.clear()
	_beacons.clear()
	_open.clear()
	_availability.clear()
	for i in GameData.islands.size():
		var lit: int = 0
		for j: int in GameData.PER_ISLAND:
			if GameData.is_cleared(i * GameData.PER_ISLAND + j):
				lit |= 1 << j
		_beacons.append(lit)
		_complete.append(lit == (1 << GameData.PER_ISLAND) - 1)
		_open.append(GameData.is_island_unlocked(i))
		if sail_dir == 0 or GameData.prefs["reduced"]:
			_focus[i] = float(i == island_id)
	_refresh_glass()
	_refresh_preview()
	queue_redraw()


func _refresh_glass() -> void:
	_lamp_states.clear()
	for j in GameData.PER_ISLAND:
		var idx := _zoom_target * GameData.PER_ISLAND + j
		var stage := HarbourView.Lamp.OPEN if _available(idx) else HarbourView.Lamp.SHUT
		if GameData.is_cleared(idx):
			stage = HarbourView.Lamp.LIT
		_lamp_states.append(stage)


func kindle(idx: int) -> void:
	if GameData.prefs.reduced or not GameData.is_cleared(idx):
		return
	_spark_stop = idx
	_spark_time = 0.0


func station_level() -> int:
	return _charts[_zoom_target].station(cell) if zoomed else -1


func lamp_cell(level: int) -> Vector2i:
	return _charts[GameData.island_for(level)].path[level % GameData.PER_ISLAND]


func pier_destination() -> int:
	return _charts[_zoom_target].destination(cell) if zoomed else -1


func safe_cell() -> Vector2i:
	return _charts[_zoom_target].safe_cell(cell)


# An unplayed island has one starting point regardless of the route in.
# On return, keep the matching pier close enough to retrace the voyage.
func landing(id: int, origin: int) -> Vector2i:
	var coast: Trail = _charts[id]
	if GameData.island_cleared_count(id) == 0:
		return coast.path[0]
	var at := coast.shore(origin)
	var stage := coast.station(at)
	if stage >= 0 and not GameData.is_level_unlocked(stage):
		return at + coast.outward(origin)
	return at


func at_departure() -> bool:
	return zoomed and _charts[_zoom_target].is_tip(cell)


func stand(at: Vector2i) -> void:
	var chart := _charts[_zoom_target]
	cell = chart.safe_cell(at) if chart.cells.has(at) else lamp_cell(selected_level)
	_previous = cell
	_walk_fraction = 1.0
	queue_redraw()


# Logical movement is immediate, as in the puzzle. Animation never
# delays the next step or determines the position saved on exit.
func step(direction: Vector2i) -> bool:
	if not zoomed or direction.length_squared() != 1 or not _charts[_zoom_target].cells.has(cell + direction):
		return false
	if _charts[_zoom_target].is_tip(cell + direction):
		var id := _charts[_zoom_target].destination(cell + direction)
		if id < 0 or not GameData.is_island_unlocked(id):
			indicate_lock()
			return false
	# An immediate reversal retraces the same arc instead of snapping
	# to the far side of the square and then coming back.
	var reversing := _previous == cell + direction and _walk_fraction < 1.0
	_previous = cell
	cell += direction
	_walk_fraction = 1.0 - _walk_fraction if reversing else 0.0
	if GameData.prefs.reduced:
		_walk_fraction = 1.0
	_stride = 1 - _stride
	queue_redraw()
	return true


func _feet() -> Vector3:
	var tiles := _charts[_zoom_target].cells
	var start := tiles[_previous]
	var end := tiles[cell]
	var at := start.lerp(end, smoothstep(0.0, 1.0, _walk_fraction))
	# Rise to clear the lip on the way up, fall after crossing it on the way down.
	var uphill := end.y > start.y
	var t := _walk_fraction if uphill else 1.0 - _walk_fraction
	at.y = lerpf(minf(start.y, end.y), maxf(start.y, end.y), smoothstep(0.0, 0.61, t))
	return at + Trail.PAWS + Vector3.UP * HarbourView.hop(_walk_fraction)


# Repaint at animation speed without recounting all lanterns per edge.
func _available(idx: int) -> bool:
	if not _availability.has(idx):
		_availability[idx] = GameData.is_level_unlocked(idx)
	return _availability[idx]


func indicate_lock() -> void:
	if not GameData.prefs["reduced"]:
		_locked_pulse = 1.0
	queue_redraw()


# Directional navigation and the currents all use this same undirected graph.
func _neighbours(id: int) -> Array[int]:
	return Trail.neighbours(id)


# Only sail along open straits. The next chapter may lie across two
# channels, or be isolated in a migrated save with special passage.
func course_to(origin: int, target: int) -> Array[int]:
	if not GameData.is_in_edition(origin * GameData.PER_ISLAND) or not GameData.is_in_edition(target * GameData.PER_ISLAND):
		return []
	var queue: Array[int] = [origin]
	var via := {origin: -1}
	while not queue.is_empty():
		var port: int = queue.pop_front()
		if port == target:
			var path: Array[int] = []
			while port >= 0:
				path.push_front(port)
				port = via[port]
			return path
		for next: int in _neighbours(port):
			if not via.has(next) and GameData.is_island_unlocked(next):
				via[next] = port
				queue.append(next)
	return []


# Keep the same harbour under the camera until the reverse journey is over.
# UI, unlike the water and land, never uses the camera's scale.
func set_zoomed(enabled: bool, immediate: bool = false) -> void:
	if enabled and not GameData.is_in_edition(selected_level):
		indicate_lock()
		return
	first_flight = false
	zoomed = enabled
	if not enabled and immediate:
		_view.keeper.visible = false
	_spark_stop = -1
	if enabled:
		_zoom_target = island_id
		stand(lamp_cell(selected_level))
	if immediate or GameData.prefs["reduced"]:
		_zoom_phase = float(enabled)
		zoom_progress = _zoom_phase
	_pressed = false
	_dragging = false
	_clear_hover()
	_refresh_preview()


func _process(delta: float) -> void:
	if not first_flight and voyage.is_empty() and _zoom_phase != float(zoomed):
		var step := 1.0 if GameData.prefs["reduced"] else delta / ZOOM_TIME
		_zoom_phase = move_toward(_zoom_phase, float(zoomed), step)
		zoom_progress = smoothstep(0.0, 1.0, _zoom_phase)
		if zoom_progress == 0.0:
			_refresh_preview()
		queue_redraw()
	if GameData.prefs.reduced:
		_walk_fraction = 1.0
		if _spark_stop >= 0:
			_spark_stop = -1
			_refresh_glass()
			queue_redraw()
		return
	if not is_visible_in_tree():
		return
	_walk_fraction = minf(1.0, _walk_fraction + delta / WALK_TIME)
	if _spark_stop >= 0:
		_spark_time += delta
		if _spark_time >= 1.28:
			_lamp_states[_spark_stop % GameData.PER_ISLAND] = HarbourView.Lamp.LIT
			_spark_stop = -1
	_clock += delta
	_locked_pulse = maxf(0.0, _locked_pulse - delta * 2.6)
	for i in HARBOURS.size():
		var target := 1.0 if i == island_id or i == hover_island else 0.0
		_focus[i] = move_toward(_focus[i], target, delta * 6.0)
	queue_redraw()


func _hover(pos: Vector2) -> void:
	_clear_hover()
	var unit := _unit()
	if _open[island_id] and _arrival_hit().has_point(pos):
		if zoomed:
			hover_stage = station_level()
		else:
			hover_island = island_id
	elif zoomed:
		var radius := _radius(unit)
		var perch := _project(_zoom_target, _feet() + Vector3.UP * 3.0, unit)
		if Rect2(perch - Vector2(radius, radius), Vector2.ONE * radius * 2).has_point(pos):
			hover_stage = station_level()
	else:
		var closest := INF
		for id in HARBOURS.size():
			if _island_hit(id).has_point(pos):
				var dist := pos.distance_squared_to(_port(id))
				if dist < closest:
					closest = dist
					hover_island = id
	if InputGlyphs.using_touch:
		for dir: int in [-1, 1]:
			if _arrow_hit(dir).has_point(pos):
				hover_arrow = dir
	if hover_stage >= 0 or hover_island >= 0 or hover_arrow != 0:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	queue_redraw()


func next_port(dir: Vector2) -> int:
	var best := 0.32
	var target := island_id
	for other in _neighbours(island_id):
		var toward := _port(other) - _port(island_id)
		var score := dir.normalized().dot(toward.normalized())
		if score > best:
			best = score
			target = other
	return target


func _gui_input(event: InputEvent) -> void:
	# Touch is handled once, not again on the emulated mouse release.
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag) or event.index != 0:
		return
	if event is InputEventScreenTouch and event.canceled:
		_pressed = false
		_dragging = false
		_clear_hover()
		return
	if not voyage.is_empty() or _zoom_phase != float(zoomed):
		accept_event()
		return
	if event is InputEventScreenDrag:
		var pos: Vector2 = event.position
		if _pressed and (_dragging or pos.distance_to(_drag_start) > 5.0):
			_dragging = true
			_clear_hover()
			if not zoomed:
				hover_island = next_port(_drag_start - pos)
			mouse_default_cursor_shape = Control.CURSOR_DRAG
		else:
			_hover(pos)
	else:
		accept_event()
		if event.pressed:
			_pressed = true
			_drag_start = event.position
		elif _pressed:
			_pressed = false
			if _dragging:
				_dragging = false
				_clear_hover()
				if zoomed:
					var swipe: Vector2 = event.position - _drag_start
					if swipe.length() > 5.0:
						if absf(swipe.x) > absf(swipe.y):
							step_requested.emit(signi(int(swipe.x)), 0)
						else:
							step_requested.emit(0, signi(int(swipe.y)))
					return
				var target := next_port(_drag_start - event.position)
				if target != island_id:
					island_focused.emit(target)
				return
			_hover(event.position)
			if hover_stage >= 0:
				stage_clicked.emit(hover_stage)
			elif hover_island >= 0:
				island_clicked.emit(hover_island)
			elif hover_arrow != 0:
				sail_requested.emit(hover_arrow)


func _chart_data(id: int) -> Trail:
	return Trail.new(id)


func _ui() -> float:
	return minf(size.x / 640.0, size.y / 360.0)


func _unit() -> float:
	return _ui() * lerpf(HarbourView.OVERVIEW, HarbourView.CLOSE, zoom_progress)


func _radius(unit: float) -> float:
	return unit * lerpf(8.4, 3.60, zoom_progress)


func _world_port(id: int) -> Vector2:
	var stretch := Vector2(minf(size.x / 640.0, 1.24 * _ui()), minf(size.y / 360.0, 1.20 * _ui()))
	return (HARBOURS[id] - Vector2(320, 180)) * stretch * (_unit() / (_ui() * HarbourView.OVERVIEW))


func _pan() -> Vector2:
	# Interpolate in screen space to avoid an initial swing away from the target.
	var ratio := HarbourView.OVERVIEW * _ui() / _unit()
	return _world_port(_zoom_target) * (1.0 - ratio * (1.0 - zoom_progress)) + drift * _ui()


func _port(id: int) -> Vector2:
	return size * 0.5 + _world_port(id) - _pan()


func _arrow_hit(dir: int) -> Rect2:
	# Keyboard navigation uses the map itself. Leave neither
	# shortcut glyphs nor invisible click targets at the bottom corners.
	if not InputGlyphs.using_touch and not InputGlyphs.using_gamepad:
		return Rect2()
	var center := Vector2(_cutout.x + 33.0 * _ui() if dir < 0 else size.x - _cutout.z - 33.0 * _ui(), size.y - _cutout.w - 19.0 * _ui())
	var half := Vector2(27, 19) if InputGlyphs.using_touch else Vector2(23, 15)
	return Rect2(center.round() - half, half * 2.0)


func _island_hit(id: int) -> Rect2:
	return Rect2(_port(id) - Vector2(70, 37) * _ui(), Vector2(140, 83) * _ui())


func _project(id: int, p: Vector3, unit: float) -> Vector2:
	return _port(id) + HarbourView.offset(p, unit, zoom_progress)


func _stop(idx: int, unit: float) -> Vector2:
	var id := GameData.island_for(idx)
	var point := _charts[id].stops[idx % GameData.PER_ISLAND] + Trail.LENS
	return _project(id, point, unit)


func _sync_view() -> void:
	var unit := _unit()
	_view.frame(Vector2i(size), unit, zoom_progress, _pan(), _boat_position(), _clock)
	var frame := Rect2(Vector2.ZERO, size).grow(60.0 * unit)
	for id in HARBOURS.size():
		var render := id == _zoom_target or (zoom_progress < 1.0 and frame.has_point(_port(id)))
		_view.place(id, _world_port(id), unit, zoom_progress, render, _open[id], id == island_id or id == hover_island)
	var trail := _charts[_zoom_target]
	var local := zoom_progress > 0.06
	if _spark_stop >= 0:
		_lamp_states[_spark_stop % GameData.PER_ISLAND] = HarbourView.Lamp.OPEN if _spark_time < 0.34 else HarbourView.Lamp.LIT
	_view.light_trail(_zoom_target, trail, _lamp_states, local, station_level(), _locked_pulse)
	if local:
		var direction := Vector3.ZERO
		if _walk_fraction < 1.0:
			direction = (trail.cells[cell] - trail.cells[_previous]).normalized()
		_view.walk(_zoom_target, _feet(), _stride + _walk_fraction, direction)
	else:
		_view.keeper.visible = false


func _draw() -> void:
	if size.x < 100.0 or size.y < 100.0:
		return
	var ui := _ui()
	var unit := _unit()
	_sync_view()
	_draw_sea()
	if zoom_progress < 0.56:
		_draw_channels()
	for id in HARBOURS.size():
		if _view.shores[id].visible:
			_draw_shallows(id, unit)
	if _view.shores[0].visible:
		_draw_beacon(unit)
	_draw_wake(_boat_position())
	draw_texture_rect(_view.get_texture(), Rect2(Vector2.ZERO, size), false)
	var bow := _view.bow().round()
	var light := 0.7 + 0.3 * cos(3.7 * _clock)
	draw_circle(bow, 5.0 + 3 * zoom_progress, Color("#ffc657", light * 0.26))
	_glint(bow, Color("#ffeda3", light))
	for id in HARBOURS.size():
		if not _view.shores[id].visible:
			continue
		if _open[id]:
			_draw_sparkles(id, unit)
		if zoom_progress < 0.22:
			_draw_name(id)
	if zoom_progress > 0.28:
		_draw_stops(unit)
	if zoom_progress > 0.0 and zoom_progress < 1.0:
		var shade := 0.96 * smoothstep(0.0, 0.075, zoom_progress) * (1.0 - smoothstep(0.54, 0.84, zoom_progress))
		for i in 8:
			var width := (31.0 + i * 3.0) * ui
			var ink := Color("#060f23", shade * 0.32)
			draw_rect(Rect2(0, 0, size.x, width), ink)
			draw_rect(Rect2(0, size.y - width, size.x, width), ink)
	# A restrained pair of gold marks frames the chapter title.
	var name_width := _font_bold.get_string_size(GameData.island_name(island_id), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	if zoomed and zoom_progress > 0.86 and name_width < size.x * 0.29:
		for side: int in [-1, 1]:
			var end := Vector2(size.x * 0.5 + side * (name_width * 0.5 + 10), _cutout.y + 18).round()
			draw_line(end, end + Vector2(side * 22, 0), Color("#b4a479", 0.54), 1.0)
			_glint(end, Color("#edcd8a"))
	if (first_flight or not voyage.is_empty()) and zoom_progress < 0.92:
		return
	_draw_progress(ui)
	_draw_caption(size.y - _cutout.w - 15.0 * ui)
	_draw_shortcuts()


func _draw_sea() -> void:
	var tide := smoothstep(0.05, 0.95, zoom_progress)
	# The moon path stays on Tideport's blue sound while browsing. Follow
	# the same camera curve in both directions when a harbour comes close.
	var district := int(GameData.get_island(_zoom_target).previous_id)
	var deep := Grid.DEEP[0].lerp(Grid.DEEP[district], tide)
	var shelf := Grid.SHALLOWS[0].lerp(Grid.SHALLOWS[district], tide)
	var light_strip := Grid.BUS[0].lerp(Grid.BUS[district], tide)
	var ocean := deep.lerp(shelf, 0.45)
	var night := deep.darkened(0.20)
	var reflection := light_strip.lerp(Color("#d3eeff"), 0.36)
	var ui := _ui()
	# A cool path of reflected light runs through the open sound. The
	# quantised surface stays still when reduced motion stops the map clock.
	var centre := size.x * 0.5 + 76.0 * ui
	for i in 96:
		var v := (i + 0.5) / 96.0
		var y := floorf(size.y * i / 96.0)
		var h := floorf(size.y * (i + 1) / 96.0) - y
		var weight := pow(sin(PI * v), 1.65)
		draw_rect(Rect2(0, y, size.x, h), night.lerp(ocean, weight))
		var axis := centre + (v - 0.5) * 49.0 * ui
		var width := ui * (66.0 + 95.0 * v)
		for j in 5:
			var span := width * (0.17 + j * 0.26)
			draw_rect(Rect2(floorf(axis - span), y, ceilf(2.0 * span), h), Color(reflection, 0.042 * weight))
	for i in 310:
		var v := fposmod(i * 0.618034, 1.0) * 0.83 + 0.08
		var phase := i * 7.33 + _clock * 0.73
		var dist := (sin(i * 13.2) + cos(i * 1.386)) * 0.5
		var x := centre + ((v - 0.5) * 49.0 + dist * (21.0 + v * 46.0) + sin(phase) * 4.8) * ui
		if i % 3 == 0:
			x = fposmod(i * 83.45 + 4.0 * cos(phase), size.x)
		var at := Vector2(x, size.y * v).round()
		var glint := pow(maxf(0, cos(phase * 1.34)), 3)
		var alpha := (0.06 + glint * 0.48) * (1.0 - absf(dist)) * sin(v * PI)
		var wide := roundf((3.0 + i % 13 + glint * 5) * ui)
		draw_rect(Rect2(at - Vector2(wide * 0.5, 0), Vector2(wide, 1)), Color(reflection, alpha))
		if i % 5 == 0:
			draw_rect(Rect2(at + Vector2(-1, 2), Vector2(4.0 * ui, 1)), Color("#fbefc5", alpha))
	if _preview == null or not _preview.visible:
		_draw_moonpath(tide, ui)
	_draw_horizon(tide, ui)
	for i in 62:
		var star := Vector2(fposmod(i * 137.28 + 71, size.x), fposmod(i * 67.41 + 26, size.y)).round()
		var light := 0.35 + 0.28 * sin(i + _clock * 1.12)
		if i % 7 == 0:
			_glint(star, Color("#add7e6", light))
		else:
			draw_rect(Rect2(star, Vector2.ONE), Color("#e7efee", light))
	# Keep only a quiet crop mark at each corner.
	for sign_x: int in [-1, 1]:
		var edge := _cutout.x if sign_x == -1 else size.x - _cutout.z
		var x := roundf(edge - sign_x * 10 * ui)
		for sign_y: int in [-1, 1]:
			var y := 10.0 * ui + _cutout.y if sign_y == -1 else size.y - _cutout.w - 10.0 * ui
			var corner := Vector2(x, y).round()
			var ink := Color("#d9b679", 0.55)
			draw_line(corner, corner - Vector2(sign_x * 26 * ui, 0), ink, 1.0)
			draw_line(corner, corner - Vector2(0, sign_y * 16 * ui), ink, 1.0)
			draw_rect(Rect2(corner - Vector2.ONE, Vector2(3, 3)), Color("#f7d596", 0.90))


# The crescent lives in the water between the two shipping lanes. Break
# its reflection into short pixel strokes, never over a name or a route.
func _draw_moonpath(tide: float, ui: float) -> void:
	var amount := 1.0 - smoothstep(0.0, 0.42, tide)
	if amount <= 0.0:
		return
	var p := (_port(4) + _port(7)) * 0.5 + Vector2(-11, -6) * ui
	var gold := Color("#ffe7b0")
	for i in range(8, 0, -1):
		_draw_ellipse(p, (19 + i * 5) * ui, (19 + i * 6) * ui, Color("#90cdf4", amount * 0.024))
	for row in range(-20, 21):
		var y := float(row)
		var outer := sqrt(maxf(0.0, 409.0 - y * y))
		var cut := 393.0 - (y + 7.0) * (y + 7.0)
		var end := minf(outer, 8.0 - sqrt(cut)) if cut > 0.0 else outer
		var sway := 0.85 * sin(y * 1.54 + _clock * 0.69) + 0.55 * sin(3.1 * y - _clock)
		var spark := 0.46 + 0.20 * cos(y * 2.2 - _clock * 1.24)
		var ink := gold.lerp(Color("#c6e5f2"), 0.5 - 0.02 * y)
		var width := roundf((outer + end) * ui)
		if width > 0.0:
			draw_rect(Rect2((p + Vector2(-outer + sway, y) * ui).round(), Vector2(width, ceilf(ui))), Color(ink, spark * amount))
	for k in 52:
		var t := k / 52.0
		var x := sin(47.3 * k) * (10 + 22 * t) + cos(k * 0.82 + _clock * 0.78) * 3
		var at := (p + Vector2(x - 2, 20 + 47 * t) * ui).round()
		var light := (0.3 + 0.21 * sin(k * 1.5 + _clock)) * (1.0 - t)
		draw_rect(Rect2(at, Vector2(2 + k % 11, 1) * ui), Color(gold, amount * light))


# Distant pressure towers stay behind the jetties. Their signal colours
# identify the selected district even before the camera finishes its dive.
func _draw_horizon(tide: float, ui: float) -> void:
	if tide < 0.3:
		return
	var district: int = int(GameData.get_island(_zoom_target).previous_id)
	var visibility: float = smoothstep(0.30, 0.97, tide)
	var base: float = size.y * 0.33
	for bank: int in [-1, 1]:
		var origin: float = size.x if bank == -1 else 0.0
		for k: int in 11:
			var seed: int = 13 * k + 2 * district + 6 + 5 * bank
			var x: float = roundf(origin + bank * (k * 24 + 8) * ui)
			var height: float = (36 + seed % 7 * 13) * ui
			var y: float = roundf(base - height)
			var w: float = roundf((19 + seed % 4 * 3) * ui)
			var colour := Color(Grid.DEEP[district].darkened(0.45), visibility * 0.84)
			var line: Color = Grid.BUS[district] if k % 3 != 0 else Grid.RELAY[district]
			draw_rect(Rect2(x - w * 0.5, y, w, height), colour)
			draw_rect(Rect2(x - w * 0.31, y - 5 * ui, w * 0.62, 5 * ui), colour)
			draw_rect(Rect2(x - w * 0.4, y + 2 * ui, w * 0.8, ui), Color(line, visibility * 0.55))
			for j: int in floori(height / (7.0 * ui)) - 1:
				var alpha: float = visibility * (0.24 + 0.16 * cos(seed + j * 8.7))
				var start: Vector2 = Vector2(x - 0.26 * w, y + (j + 1) * 7 * ui).round()
				draw_rect(Rect2(start, Vector2(0.26 * w, 2 * ui)), Color(line, alpha))
				draw_rect(Rect2(start + Vector2(0.36 * w, 0), Vector2(0.15 * w, 2 * ui)), Color(line, alpha))
			if k % 3 == 1:
				draw_rect(Rect2(x, y - 26 * ui, 2 * ui, 22 * ui), colour)
				_glint(Vector2(x, y - 26 * ui), Color(line, visibility * (0.42 + 0.14 * cos(_clock + k))))
		# The elevated transit line runs between towers and stops at the bay.
		var start_x: float = origin if bank > 0 else origin - 250 * ui
		draw_rect(Rect2(start_x, base - 26 * ui, 250 * ui, 6 * ui), Color(Grid.DEEP[district].darkened(0.49), visibility))
		draw_rect(Rect2(start_x, base - 25 * ui, 250 * ui, ui), Color(Grid.RELAY[district], 0.25 * visibility))


func _boat_position() -> Vector2:
	# The family boat comes in from the southwest as the cat relights the sea.
	var goal := mini(GameData.FINALE_LANTERNS, GameData.edition_level_count())
	var home := clampf(float(_lights) / goal, 0.0, 1.0)
	var west := size * 0.5 + _world_port(0) * HarbourView.OVERVIEW * _ui() / _unit()
	var bay := west + Vector2(-38.0 + 26.0 * home, 112.0 - home * 41.0) * _ui()
	var cove := size * 0.5 + Vector2(-273, 115) * _ui()
	return bay.lerp(cove, zoom_progress) + Vector2(0, sin(_clock * 1.4))


func _draw_wake(boat: Vector2) -> void:
	var u := _ui() * lerpf(1.0, 1.8, zoom_progress)
	_draw_ellipse(boat, u * 12.5, u * 3.1, Color("#051534", 0.64))
	for i in 5:
		var p := boat + Vector2(-14 - 2 * i + sin(i + _clock * 1.5), 1.6 * i - 2.0) * u
		draw_rect(Rect2(p.round(), Vector2(u * 6.0, 1)), Color("#aff2fa", 0.60 - i * 0.10))


func _draw_shallows(id: int, unit: float) -> void:
	var focus := float(id == island_id or id == hover_island) if GameData.prefs.reduced else _focus[id]
	var surface := _project(id, Vector3(0,-7.1,2.0), unit)
	var district := int(GameData.get_island(id).previous_id)
	var tone := Grid.BUS[district] if _open[id] else Grid.BUS[district].lerp(Color("#708ab5"), 0.43)
	var tilt := sin(HarbourView.pitch(zoom_progress))
	for k in 4:
		var length := (52.0 + 3.8 * k) * unit
		_draw_ellipse(surface, length, length * tilt * 0.70, Color(tone, 0.038 + focus * 0.016))
	_draw_ellipse(surface + Vector2(1.5, 0.9) * unit, 49.0 * unit, 33.0 * unit * tilt, Color(Grid.DEEP[district], 0.52))
	# Pale, interrupted wavelets only on the near coast.
	for k in 28:
		var a := PI * k / 27.0
		var d := 1.0 + 0.03 * sin(_clock * 1.7 + k * 0.86)
		var pos := surface + Vector2(cos(a) * 56.0, sin(a) * tilt * 40.0) * unit * d
		var tint := tone.lerp(Color("#ffed9d"), focus * (1.0 - zoom_progress))
		var opacity := 0.14 + 0.10 * sin(_clock * 1.85 + k) + focus * 0.20
		var wide := 2.0 + (k % 3) * unit
		draw_rect(Rect2(pos.round(), Vector2(wide, 1.0)), Color(tint, opacity))
		if k % 2 == 1:
			draw_rect(Rect2(pos.round() + Vector2(wide * 0.6, 2), Vector2(3.0 + unit, 1)), Color(tint, opacity * 0.58))


func _draw_beacon(unit: float) -> void:
	var phase := _clock * 0.34 - 0.45
	var source := _project(0, HarbourView.LENS, unit)
	var beam := Vector2.from_angle(phase) * _ui()
	var width := beam.orthogonal()
	for i in range(1, 7):
		var end := source + beam * (186 - 19 * i)
		var rim := width * (34 - 4.2 * i)
		draw_colored_polygon(PackedVector2Array([source, end - rim, end + rim]), Color("#ffe7a6", 0.035))


func _glint(pos: Vector2, ink: Color) -> void:
	draw_rect(Rect2(pos - Vector2(2, 0), Vector2(5, 1)), ink)
	draw_rect(Rect2(pos - Vector2(0, 2), Vector2(1, 5)), ink)


func _draw_sparkles(id: int, unit: float) -> void:
	if id == 0:
		var glow := _project(id, HarbourView.LENS, unit)
		for k in 3:
			_draw_ellipse(glow, unit * (3.7 + k * 1.8), unit * (2.1 + k * 1.3), Color("#ffdf72", 0.11))
		_glint(glow.round(), Color("#fffed0"))
	if zoom_progress < 0.32:
		return
	var model_id := int(GameData.get_island(id).previous_id)
	if model_id not in HarbourView.Model.STREAMS:
		for j in 12:
			var t := fposmod(0.23 * _clock + j * 0.413, 1.0)
			var at := Vector3(sin(3.26 * j) * 34.0, t * 6.0, -13.0 + sin(1.8 * j) * 5.0)
			var sparkle := _project(id, at, unit).round()
			var ink := Color("#fff7da", 0.8 * sin(t * PI))
			if j % 3 == 0:
				_glint(sparkle, ink)
			else:
				draw_rect(Rect2(sparkle, Vector2(2, 2)), ink)
		return
	for i in 9:
		var f := fposmod(_clock * 0.86 + i * 0.37, 1.0)
		var p := HarbourView.Model.FALL + Vector3((i % 4) * 0.87 - 1.2, -1.2 - f * 5.5, 0.67)
		var foam := _project(id, p, unit)
		var ink := Color("#ffea68") if model_id == 8 else Color("#e9ffff")
		draw_rect(Rect2(foam.round(), Vector2(1 + i % 2, 2 + i % 4)), Color(ink, 0.88))
		var spume := _project(id, Vector3(8 + (i - 4) * 0.8, -6.8, 36.0 + f * 3.8), unit)
		draw_rect(Rect2(spume.round(), Vector2(2 + i % 4, 1)), Color(ink, 0.94 - f * 0.8))
		if model_id == 8:
			var ash := _project(id, Vector3(sin(i * 2.0 + f) * 3.5, 12.5 + 7 * f, -22), unit)
			draw_rect(Rect2(ash.round(), Vector2(2, 2)), Color("#ffcc68", 1.0 - f))


# Each pair gets one course, independent of the direction of travel. The
# two long north/south passages bow out around the reflected moon.
const CHANNEL_BENDS: Dictionary[Vector2i, float] = {
	Vector2i(0, 1): 0.14, Vector2i(0, 2): -0.08, Vector2i(0, 3): -0.13,
	Vector2i(1, 2): 0.09, Vector2i(2, 3): 0.10,
	Vector2i(1, 4): 0.07, Vector2i(3, 5): -0.08,
	Vector2i(2, 4): -0.11, Vector2i(2, 5): 0.10,
	Vector2i(4, 5): -0.10, Vector2i(6, 7): 0.09,
	Vector2i(4, 6): 0.08, Vector2i(5, 7): -0.09,
	Vector2i(6, 8): 0.15, Vector2i(7, 8): -0.15
}


func _channel_point(a: int, b: int, t: float) -> Vector2:
	if a > b:
		return _channel_point(b, a, 1.0 - t)
	var start := _port(a)
	var end := _port(b)
	var bend: float = CHANNEL_BENDS.get(Vector2i(a, b), 0.08)
	return start.lerp(end, t) + (end - start).orthogonal() * (bend * sin(PI * t))


func _draw_channels() -> void:
	var alpha := 1.0 - smoothstep(0.0, 0.56, zoom_progress)
	var scale_px := maxf(1.0, roundf(_ui()))
	var focus := hover_island if hover_island >= 0 else island_id
	var leg := mini(floori(voyage_progress), voyage.size() - 2)
	for edge: Vector2i in CHANNELS:
		var a := edge.x
		var b := edge.y
		var active := _open[a] and _open[b]
		var nearby := a == focus or b == focus
		var cruising := leg >= 0 and a in [voyage[leg], voyage[leg + 1]] and b in [voyage[leg], voyage[leg + 1]]
		var sailing := active and (nearby if voyage.is_empty() else cruising)
		var line := PackedVector2Array()
		var segments := maxi(12, ceili(_port(a).distance_to(_port(b)) / (5.0 * _ui())))
		for k: int in range(segments + 1):
			line.append(_channel_point(a, b, float(k) / segments))
		if not active:
			# Dotted soundings remain visible even on a fully locked chart.
			var ink := Color("#9bbad9", (0.65 if nearby else 0.32) * alpha)
			for k: int in range(1, segments, 2):
				draw_rect(Rect2(line[k].round() - Vector2.ONE * scale_px, Vector2.ONE * 2 * scale_px), ink)
			continue
		var tone := Color("#ffda89") if sailing else Color("#65c6dc")
		draw_polyline(line, Color(tone, (0.16 if sailing else 0.065) * alpha), scale_px * (6 if sailing else 4))
		draw_polyline(line, Color(tone, (0.9 if sailing else 0.50) * alpha), scale_px)
		if cruising:
			var t := voyage_progress - leg
			var pilot := _channel_point(voyage[leg], voyage[leg + 1], t).round()
			draw_circle(pilot, 8.0 * scale_px, Color("#ffcd77", alpha * 0.30))
			_glint(pilot, Color("#fffce3", alpha))
		elif sailing:
			# A small wake travels outward from the current island. Freeze
			# the pilot light halfway across for reduced-motion players.
			var elapsed := 0.5 if GameData.prefs.reduced else fposmod(_clock * 0.34 + b * 0.27, 1.0)
			var t := lerpf(0.22, 0.78, elapsed)
			var destination := b if focus == a else a
			var pilot := _channel_point(focus, destination, t).round()
			var strength := alpha * sin(PI * elapsed)
			draw_circle(pilot, 4.0 * scale_px, Color(tone, 0.25 * strength))
			_glint(pilot, Color("#fffce3", strength))


func _draw_name(id: int) -> void:
	# Keep the skyline, roofs and jetty visible above their names.
	var at := (_port(id) + Vector2(0, 21) * _ui()).round()
	var margin := minf(at.y - 24.0 * _ui(), size.y - 26.0 * _ui() - at.y)
	var opacity := smoothstep(6.0, 16.0, margin) * (1.0 - smoothstep(0.01, 0.22, zoom_progress))
	if opacity <= 0.001:
		return
	var label := GameData.island_name(id)
	var pixels := 12
	var w := _font_bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
	while w > 112.0 * _ui() and pixels > 10:
		pixels -= 1
		w = _font_bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
	var inset := w * 0.5 + 16.0
	at.x = clampf(at.x, _cutout.x + inset, size.x - _cutout.z - inset)
	var focus := id == island_id or id == hover_island
	var col := Color("#ffecb9") if focus else (Color("#e3f2f7") if _open[id] else Color("#b5cce1"))
	var left := (at - Vector2(w * 0.5, 0)).round()
	for k in 6:
		_draw_ellipse(at, w * 0.5 + 8 + k * 5, 7 + k * 2, Color("#05112a", 0.24 * opacity))
	draw_string(_font_bold, left + Vector2(0, 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, Color("#01091d", opacity))
	draw_string(_font_bold, left + Vector2(0, 4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, Color(col, opacity))
	# Leave gaps for unfinished side paths, even after the final lamp.
	if _open[id] and not _complete[id]:
		var strip := at + Vector2(0, 10)
		draw_rect(Rect2(strip - Vector2(20, 2), Vector2(40, 5)), Color("#06152d", opacity * 0.85))
		for j: int in GameData.PER_ISLAND:
			var point := strip + Vector2((j - 4) * 4, 0)
			var lit := (_beacons[id] & (1 << j)) != 0
			var tone := Color("#ffda82") if lit else Color("#57778e")
			draw_rect(Rect2(point - Vector2.ONE, Vector2(3, 3)), Color(tone, opacity))
	if zoom_progress > 0.08:
		return
	if focus:
		for s: int in [-1, 1]:
			var end := (at + Vector2(s * (w * 0.5 + 7.0), 0)).round()
			draw_line(end, end + Vector2(s * 10, 0), Color("#edc577", 0.64), 1.0)
			_glint(end, Color("#ffdda2"))
	if not _open[id]:
		var bounce := 3.0 * sin(_locked_pulse * PI) if focus else 0.0
		_draw_badge(left - Vector2(10 if not focus else 24, bounce), 1, true)
	elif _complete[id]:
		_draw_badge(left - Vector2(10 if not focus else 24, 0), 1, false)


func _draw_progress(ui: float) -> void:
	var label := "%02d / %d" % [_lights, GameData.edition_level_count()]
	var w := _font_bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var at := Vector2(size.x - _cutout.z - 22.0 * ui - w, _cutout.y + 22.0 * ui).round()
	_draw_badge(at - Vector2(12, 0), 1, false)
	draw_string(_font_bold, at + Vector2(0, 4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#ffdf92"))
	if GameData.developer_mode:
		var mode := GameData.loc("开发者模式", "Developer mode")
		draw_string(_font_bold, Vector2(0, at.y + 21), mode, HORIZONTAL_ALIGNMENT_RIGHT, size.x - _cutout.z - 16.0 * ui, 12, UITheme.MINT)


func _arrival_layout(local: bool) -> Dictionary:
	var caption := "%02d  %s" % [GameData.level_number(selected_level), GameData.level_name(selected_level)] if local else GameData.island_name(island_id)
	if not local:
		var first := GameData.level_number(island_id * GameData.PER_ISLAND)
		caption = "%02d — %02d" % [first, first + GameData.PER_ISLAND - 1]
	var verb := GameData.loc("进入", "Start") if local else GameData.loc("放大", "Zoom in")
	if local and (GameData.prefs.session.get("level", -1) == selected_level or GameData.has_parked_game(selected_level)):
		verb = GameData.loc("继续", "Resume")
	elif local and GameData.is_cleared(selected_level):
		verb = GameData.loc("重玩", "Restart")
	var key := InputGlyphs.glyph("confirm")
	var left := _font_bold.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var right := _font_bold.get_string_size(verb, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var button := maxf(56.0, right + 20.0) if InputGlyphs.using_touch else maxf(22.0, _font_bold.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 12.0)
	var width := left + button + (12.0 if InputGlyphs.using_touch else 24.0 + right)
	return {"caption": caption, "verb": verb, "key": key, "left": left, "button": button, "width": width}


func _arrival_hit() -> Rect2:
	# Include the whole localized button even when the title is long.
	var layout := _arrival_layout(zoomed)
	var half := Vector2(maxf(85.0, layout.width * 0.5 + 4.0), 16 if InputGlyphs.using_touch else 13)
	return Rect2(Vector2(size.x * 0.5, size.y - _cutout.w - 15.0 * _ui() - 4.0) - half, half * 2.0)


func _draw_arrival(local: bool, y: float) -> void:
	var layout := _arrival_layout(local)
	var pen := Vector2((size.x - layout.width) * 0.5, y).round()
	var button: float = layout.button
	draw_string(_font_bold, pen, layout.caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#fff3cc"))
	pen.x += layout.left
	if InputGlyphs.using_touch:
		pen.x += 12.0
		_draw_rounded_box(pen + Vector2(button * 0.5, -4), button, 24, Color("#143440"), UITheme.MINT, 1)
		draw_string(_font_bold, pen, layout.verb, HORIZONTAL_ALIGNMENT_CENTER, button, 12, UITheme.MINT)
		return
	pen.x += 16.0
	for side: int in [0, 1]:
		var x := pen.x + side * (button - 1)
		draw_rect(Rect2(x, pen.y - 10, 1, 13), Color("#5b8a95"))
		for yy: int in [-11, 3]:
			draw_rect(Rect2(x - side * 3, pen.y + yy, 4, 1), Color("#8cd3d0"))
	draw_string(_font_bold, pen, layout.key, HORIZONTAL_ALIGNMENT_CENTER, button, 12, UITheme.MINT)
	pen.x += button + 8
	draw_string(_font_bold, pen, layout.verb, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UITheme.MINT)


# The first four paths are straight. Show the remaining steps to the
# next lamp even on the unlabelled paving stone. Never pick a branch.
func _next_lamp_guide() -> String:
	if not zoomed or island_id != 0 or selected_level < 0 or selected_level >= 4 or InputGlyphs.using_touch:
		return ""
	var next := selected_level + 1
	if not GameData.is_cleared(selected_level) or GameData.is_cleared(next) or not _available(next):
		return ""
	var start := lamp_cell(selected_level)
	var offset := lamp_cell(next) - start
	var direction := offset.sign()
	if direction.length_squared() != 1 or cell not in [start, start + direction]:
		return ""
	var arrow: String = {Vector2i.RIGHT: "→", Vector2i.DOWN: "↓", Vector2i.UP: "↑", Vector2i.LEFT: "←"}[direction]
	var distance := (lamp_cell(next) - cell).abs()
	var steps := arrow.repeat(distance.x + distance.y)
	return "%s  %s  %02d" % [steps, GameData.loc("下一关", "Next puzzle"), GameData.level_number(next)]


func _draw_caption(y: float) -> void:
	if zoom_progress == 1.0:
		var guide := _next_lamp_guide()
		if not guide.is_empty():
			var row := y if station_level() < 0 else y - 19.0
			draw_string(_font_bold, Vector2(0, row).round(), guide, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, UITheme.MINT)
	var pier := pier_destination()
	if zoom_progress >= 0.5 and station_level() < 0 and (pier < 0 or _open[pier]):
		return
	var idx := hover_stage if hover_stage >= 0 else _marker_level()
	var id := pier
	if id < 0:
		id = hover_island if hover_island >= 0 else island_id
	var caption := ""
	var col := Color("#f2f8ff")
	if not _open[id]:
		caption = GameData.island_lock_reason(id)
		if id != island_id and pier < 0:
			caption = GameData.island_name(id) + "  ·  " + caption
		col = Color("#ffdf92").lerp(Color.WHITE, _locked_pulse)
	elif zoom_progress < 0.5 and id == island_id:
		_draw_arrival(false, y)
		return
	elif zoom_progress < 0.5:
		caption = GameData.island_name(id) + "  ·  " + GameData.island_motif(id)
	elif not _available(idx):
		caption = GameData.level_lock_reason(idx)
		col = Color("#ffdf92").lerp(Color.WHITE, _locked_pulse)
	else:
		caption = "%02d  %s" % [GameData.level_number(idx), GameData.level_name(idx)]
		if idx == selected_level:
			_draw_arrival(true, y)
			return
		if GameData.is_cleared(idx):
			caption += GameData.loc("  ·  已解开", "  ·  Solved")
	var margin := 60.0 if _arrow_hit(1).has_area() else 16.0
	var max_width := size.x - 2.0 * (margin * _ui() + maxf(_cutout.x, _cutout.z))
	var text_width := _font_bold.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	if text_width > max_width and caption.contains(" · "):
		var split := caption.find(" · ")
		draw_string(_font_bold, Vector2(0, y - 15).round(), caption.left(split).strip_edges(), HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, col)
		caption = caption.substr(split + 3).strip_edges()
	draw_string(_font_bold, Vector2(0, y).round(), caption, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, col)


func _draw_shortcuts() -> void:
	for sgn: int in [-1, 1]:
		var target := _arrow_hit(sgn)
		if not target.has_area():
			return
		var pos := target.get_center()
		var col := UITheme.MINT if hover_arrow == sgn else Color("#c4d6e9")
		if InputGlyphs.using_touch:
			_draw_rounded_box(pos, 38, 26, Color("#12203b"), Color(col, 0.70), 1)
			for n in 7:
				draw_rect(Rect2(pos + Vector2(sgn * (3 - n) - 1, -n), Vector2(3, 2)), col)
				draw_rect(Rect2(pos + Vector2(sgn * (3 - n) - 1, n), Vector2(3, 2)), col)
			continue
		var text := InputGlyphs.glyph("turn_l") if sgn < 0 else InputGlyphs.glyph("turn_r")
		_draw_rounded_box(pos, 24, 17, Color("#12203b"), Color(col, 0.70), 1)
		draw_string(_font_bold, pos + Vector2(-12, 4), text, HORIZONTAL_ALIGNMENT_CENTER, 24, 12, col)
		for n in 5:
			draw_rect(Rect2(pos + Vector2(sgn * (20 - n) - 1, -n), Vector2(2, 1)), col)
			draw_rect(Rect2(pos + Vector2(sgn * (20 - n) - 1, n), Vector2(2, 1)), col)


# The boardwalk, lamps and nameplate all use the same chart coordinates.
# Keep the signs outside the playable tiles, clear of the title and cape.
func _jetty_sign(id: int, unit: float) -> Rect2:
	var chart := _charts[_zoom_target]
	var dir := chart.outward(id)
	var anchor := _project(_zoom_target, chart.cells[chart.wharves[id]], unit)
	var label := GameData.island_name(id)
	var width := ceilf(_font_bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x)
	var half := ceilf(minf(width, 128.0 * _ui()) * 0.5) + 14.0
	var centre := anchor
	if dir.y != 0:
		centre.y += dir.y * (25.0 * _ui() + 10.0)
		centre.y = clampf(centre.y, _cutout.y + 40.0 * _ui() + 11, size.y - _cutout.w - 30.0 * _ui() - 10)
		# Draw tall translated labels away from the central landmark.
		var side := signf(anchor.x - size.x * 0.5)
		centre.x += side * maxf(0.0, half + 44.0 * _ui() - absf(anchor.x - size.x * 0.5))
	else:
		centre -= Vector2(0.44 * Trail.TILE * dir.x, 9.7) * unit
		if dir.x < 0 and chart.wharves[id].y > 0:
			centre.x = minf(centre.x, anchor.x + 1.30 * Trail.TILE * unit - half)
			if centre.x < _cutout.x + 5 + half:
				centre.y -= 1.70 * Trail.TILE * unit
	centre.x = clampf(centre.x, _cutout.x + 5 + half, size.x - _cutout.z - 5 - half)
	return Rect2(centre.round() - Vector2(half, 10), Vector2(half * 2, 20))


func _draw_jetty(id: int, unit: float, opacity: float) -> void:
	var chart := _charts[_zoom_target]
	var dir := chart.outward(id)
	var active := chart.destination(cell) == id
	var ink := Color("#ffdda0") if active else Color("#bbf8ef")
	if not _open[id]:
		ink = Color("#b2bfd0").lerp(Color("#ffe0ae"), _locked_pulse if active else 0.0)
	else:
		for edge: int in [-1, 1]:
			var lantern := chart.mooring(id, edge) + Vector3.UP * 1.49
			var light := _project(_zoom_target, lantern, unit)
			var breath := 0.9 + 0.10 * cos(_clock * 2.4 + edge)
			for i in 4:
				draw_circle(light, unit * (0.65 + 0.45 * i), Color(ink, opacity * breath * (0.20 - 0.042 * i)))
	var label := GameData.island_name(id)
	var sign := _jetty_sign(id, unit)
	var centre := sign.get_center()
	var w := sign.size.x - 28
	var fs := 12
	while fs > 8 and _font_bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w:
		fs -= 1
	var side := 1 if chart.wharves[id].x > 0 else -1
	var icon := centre + Vector2(side * (sign.size.x * 0.5 - 9), 0)
	var text_x := centre.x - 7 * side - w * 0.5
	_draw_rounded_box(centre, sign.size.x, sign.size.y, Color("#0c2037", opacity * (0.94 if active else 0.83)), Color(ink, opacity * (0.87 if active else 0.36)), 1)
	draw_string(_font_bold, Vector2(text_x, centre.y + 4).round(), label, HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color(ink, opacity))
	if not _open[id]:
		if opacity > 0.5:
			_draw_badge(icon, 1, true)
	else:
		var shift := roundi(sin(_clock * 3.6)) if active and not GameData.prefs.reduced else 0
		var along := Vector2(dir)
		var across := Vector2(-dir.y, dir.x)
		for row in range(-4, 5):
			var point := icon + along * (2 - absi(row) + shift) + across * row
			var stroke := Vector2(3, 1) if dir.x else Vector2(1, 3)
			draw_rect(Rect2(point - along.abs(), stroke), Color(ink, opacity))


func _draw_stops(unit: float) -> void:
	var chart := _charts[_zoom_target]
	var detail := smoothstep(0.32, 0.85, zoom_progress)
	var opacity := smoothstep(0.76, 0.98, zoom_progress)
	var target := hover_stage if hover_stage >= 0 else _marker_level()
	if opacity > 0.0:
		for id: int in chart.wharves:
			_draw_jetty(id, unit, opacity)
	if _walk_fraction < 1.0:
		var step := smoothstep(0.0, 1.0, _walk_fraction)
		var landing := _project(_zoom_target, chart.cells[cell] + Trail.PAWS, unit)
		for n in 5:
			var mote := Vector2((n - 2) * (0.48 + step * 0.68), cos(n * 4.29) * 0.75 - step * 1.24)
			draw_rect(Rect2((landing + mote * unit).round(), Vector2.ONE), Color("#dcfff8", detail * sin(PI * step)))
	if _complete[_zoom_target] and detail > 0.9:
		var guest := _project(_zoom_target, Vector3(-42.0, 1.0, 22.0), unit)
		_draw_resident(_zoom_target, guest, 1.6, true, true)
	for j in GameData.PER_ISLAND:
		var idx := chart.first + j
		var centre := _stop(idx, unit)
		var lit := _lamp_states[j] == HarbourView.Lamp.LIT
		var near := idx == target
		if _lamp_states[j] != HarbourView.Lamp.SHUT:
			var glow := Color("#ffae38") if lit else Color("#5eeeff")
			var flicker := 0.95 + 0.05 * cos(_clock * 3.1 + j)
			var light := detail * flicker * (0.87 if lit else 0.55)
			if near:
				light *= 0.64
			var spark := 0.0
			if idx == _spark_stop and _spark_time >= 0.34:
				spark = 1.0 - smoothstep(0.34, 1.28, _spark_time)
				light *= 1.0 + spark
			for k in 5:
				var cap := centre - Vector2(0, 2.7 * unit)
				var radius := unit * (0.58 + 0.55 * k)
				_draw_ellipse(cap, radius, radius, Color(glow, light * (0.11 - k * 0.019)))
			for k in 8:
				var spread := unit * (0.84 + k * (0.54 + spark * 0.40))
				_draw_ellipse(centre, spread, spread * 0.84, Color(glow, light * (0.16 - 0.018 * k)))
			if lit:
				_draw_ellipse(centre + Vector2(0, 2.12) * unit, unit * 2.92, unit * 1.12, Color(glow, light * 0.16))
				for n in 4 if spark == 0.0 else 14:
					var t := fposmod(_clock * 0.43 + n * 0.28 + j * 0.43, 1.0)
					var air := Vector2(sin(n * 14.2 + j + t) * (1.9 + spark * 3.8), -t * (7.0 + spark * 5.0))
					draw_rect(Rect2((centre + air * unit).round(), Vector2.ONE), Color("#ffedac", sin(t * PI) * detail))

		# The numerals sit on the front lip, below the kitten and the glass.
		if opacity > 0.0:
			_draw_lamp_number(idx, unit, _lamp_states[j], opacity)


func _number_position(idx: int, unit: float) -> Vector2:
	var id := GameData.island_for(idx)
	var slab := _charts[id].stops[idx % GameData.PER_ISLAND]
	return _project(id, slab + Vector3(0, -0.85, Trail.TILE * 0.5), unit).round()


func _draw_lamp_number(idx: int, unit: float, state: int, opacity: float) -> void:
	var pen := _number_position(idx, unit) + Vector2(-10, 4)
	var digits := "%02d" % GameData.level_number(idx)
	var ink := Color("#b0c2dc")
	if state == HarbourView.Lamp.LIT:
		ink = Color("#ffdf96")
	elif state == HarbourView.Lamp.OPEN:
		ink = Color("#a6fff9")
	for offset: Vector2 in [Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT, Vector2.UP]:
		draw_string(_font_bold, pen + offset, digits, HORIZONTAL_ALIGNMENT_CENTER, 20, 12, Color("#081428", opacity))
	draw_string(_font_bold, pen, digits, HORIZONTAL_ALIGNMENT_CENTER, 20, 12, Color(ink, opacity))


func _marker_level() -> int:
	return station_level() if zoom_progress >= 0.5 else selected_level


# ==============================================================================
# HELPER VECTOR ART PRIMITIVES
# ==============================================================================
const LOCK_ICON := [
	"...11111...", "..1222221..", "..1211121..", "..121.121..", "..121.121..",
	".111111111.", "12222222221", "12333133321", "12331113321", "12333133321",
	"12333133321", "13333333331", ".111111111."
]
const LANTERN_ICON := [
	"....111....", "...12121...", "..1111111..", ".133333331.", "..1111111..",
	"..1322231..", "..1324231..", "..1344431..", "..1324231..", "..1322231..",
	"..1111111..", "...13331...", "....111...."
]


func _draw_badge(center: Vector2, pixel: int, locked: bool) -> void:
	draw_badge(self, center, pixel, locked)


static func draw_badge(target: CanvasItem, center: Vector2, pixel: int, locked: bool) -> void:
	var origin := (center - Vector2(5.5, 6.5) * pixel).round()
	var rows := LOCK_ICON if locked else LANTERN_ICON
	var tones := [Color.TRANSPARENT, Color("#111d35"), Color("#e2ecf6") if locked else Color("#ffdc54"), Color("#97a7bb") if locked else Color("#fc8e32"), Color("#fffacb")]
	for y in rows.size():
		var row: String = rows[y]
		var x := 0
		while x < row.length():
			var tone := row[x]
			var start := x
			x += 1
			while x < row.length() and row[x] == tone:
				x += 1
			if tone != ".":
				target.draw_rect(Rect2(origin + Vector2(start, y) * pixel, Vector2(x - start, 1) * pixel), tones[int(tone)])


static func draw_check(target: CanvasItem, centre: Vector2, pixel: int) -> void:
	var origin := (centre - Vector2(5.5, 4.5) * pixel).round()
	var rows := ["..1111111..", ".111111121.", "11111112221", "11211122211",
			"12221222111", "11222221111", "11122211111", ".111211111.", "..1111111.."]
	for y in rows.size():
		for x in 11:
			var tone: String = rows[y][x]
			if tone == ".":
				continue
			var colour := Color("#14223d") if tone == "1" else UITheme.MINT
			target.draw_rect(Rect2(origin + Vector2(x, y) * pixel, Vector2.ONE * pixel), colour)


func _draw_ellipse(center: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for i in range(20):
		var a: float = float(i) * TAU / 20.0
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)


func _draw_rounded_box(center: Vector2, w: float, h: float, bg: Color, border: Color, bw: float) -> void:
	var r: float = minf(7.0, minf(w, h) * 0.22)
	var x0: float = center.x - w * 0.5
	var y0: float = center.y - h * 0.5
	var x1: float = center.x + w * 0.5
	var y1: float = center.y + h * 0.5
	var pts: PackedVector2Array = PackedVector2Array([
		Vector2(x0 + r, y0), Vector2(x1 - r, y0), Vector2(x1, y0 + r),
		Vector2(x1, y1 - r), Vector2(x1 - r, y1), Vector2(x0 + r, y1),
		Vector2(x0, y1 - r), Vector2(x0, y0 + r)
	])
	if bg.a > 0.001:
		draw_colored_polygon(pts, bg)
	if bw > 0.0 and border.a > 0.001:
		var loop: PackedVector2Array = pts.duplicate()
		loop.append(pts[0])
		draw_polyline(loop, border, bw)


func _draw_resident(id: int, pos: Vector2, px: float, awake: bool, full: bool) -> void:
	var bob: float = sin(_clock * 2.6 + float(id)) * 2.0 if (awake and not bool(GameData.prefs["reduced"])) else 0.0
	var center := (pos + Vector2(0, bob)).round()
	draw_resident(self, id, center, px, awake)
	if full:
		# Homecoming is shared by the whole island.
		var heart := ["0110110", "1111111", "1111111", "0111110", "0011100", "0001000"]
		var p := maxf(1.0, roundf(px * 0.8))
		var model_id := int(GameData.get_island(id).previous_id)
		var corner := (center - Vector2(3.5 * p, RESIDENTS[model_id].size() * px * 0.5 + 8 * p)).round()
		for y in heart.size():
			for x in 7:
				if heart[y][x] == "1":
					draw_rect(Rect2(corner + Vector2(x, y + 1) * p, Vector2.ONE * p), Color("#552747"))
					draw_rect(Rect2(corner + Vector2(x, y) * p, Vector2.ONE * p), Color("#ff8f9d"))


static func draw_resident(canvas: CanvasItem, id: int, center: Vector2, px: float, awake: bool) -> void:
	var model_id := int(GameData.get_island(id).previous_id)
	var rows: Array = RESIDENTS[model_id]
	var w_col: Color = Color(String(GameData.get_island(id).get("wildlife_color", "#74f4cb")))
	if awake:
		canvas.draw_circle(center, 14.0 * px * 0.32, Color(w_col.r, w_col.g, w_col.b, 0.28))

	var palette: Dictionary = {
		"a": Color("#fff1bc"),
		"b": w_col,
		"c": w_col.lerp(Color("#10103b"), 0.54),
		"d": Color("#3d2147"),
		"w": w_col if not awake else Color("#14203b")
	}
	if model_id == 9:
		palette["a"] = Color("#e7faff")
		palette["c"] = Color("#242e66")
		palette["d"] = Color("#ffad51")
		palette["w"] = Color("#e7faff") if not awake else Color("#111f43")

	var rh: int = rows.size()
	var rw: int = String(rows[0]).length()
	var ox: float = center.x - float(rw) * px * 0.5
	var oy: float = center.y - float(rh) * px * 0.5
	for r in range(rh):
		var line: String = String(rows[r])
		for c_i in range(rw):
			var ch: String = line.substr(c_i, 1)
			if ch == ".":
				continue
			canvas.draw_rect(Rect2(ox + float(c_i) * px, oy + float(r) * px + px * 0.5, px, px), Color("#182038"), true)
	for r in range(rh):
		var line: String = String(rows[r])
		for c_i in range(rw):
			var ch: String = line.substr(c_i, 1)
			if palette.has(ch):
				canvas.draw_rect(Rect2(ox + float(c_i) * px, oy + float(r) * px, px, px), palette[ch], true)
