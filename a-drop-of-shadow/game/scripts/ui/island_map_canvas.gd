class_name IslandMapCanvas
extends Control

## One navigable sea chart. All vessels, islands and hit areas share one projection.

signal stage_clicked(level_idx: int)
signal island_clicked(island_idx: int)
signal island_focused(island_idx: int)
signal back_requested()
signal sail_requested(delta: int)

const KITTEN := preload("res://assets/ui/kitten.png")

const HarbourView := preload("res://scripts/ui/archipelago_view.gd")
# Both walks follow the shore from west to east. The second fork straddles
# the two timber bridges. Sunwake teaches the first five puzzles in order.
const TRAIL: Array[Vector2] = [
	Vector2(-38, 5), Vector2(-28, -7), Vector2(-27, 24), Vector2(-17, 11), Vector2(-8, -3),
	Vector2(2, 10), Vector2(15, -7), Vector2(16, 24), Vector2(27, 11), Vector2(38, -2)
]
const FIRST_STEPS: Array[Vector2] = [
	Vector2(-38, 2), Vector2(-30, 23), Vector2(-22, 7), Vector2(-14, -5), Vector2(-6, 22)
]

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

# The starting pair is west of two diverging channels. Both channels rejoin
# at Frostglass. No prerequisite depends on which branch the player sailed.
const HARBOURS: Array[Vector2] = [
	Vector2(78, 179), Vector2(231, 175), Vector2(181, 82), Vector2(171, 272),
	Vector2(338, 77), Vector2(325, 278), Vector2(494, 84), Vector2(410, 182),
	Vector2(485, 271), Vector2(562, 174)
]
const CHANNELS: Array[Vector2i] = [
	Vector2i(0,1), Vector2i(0,2), Vector2i(0,3), Vector2i(1,2), Vector2i(1,3),
	Vector2i(1,4), Vector2i(1,5), Vector2i(2,4), Vector2i(3,5), Vector2i(4,6),
	Vector2i(4,7), Vector2i(5,7), Vector2i(5,8), Vector2i(6,7), Vector2i(6,9),
	Vector2i(7,8), Vector2i(7,9), Vector2i(8,9)
]
const ZOOM_TIME := 0.42
var zoomed := false
var zoom_progress := 0.0
var _zoom_phase := 0.0
var _zoom_target := 0
var _zoom_level := 0
var _clock := 0.0
var _drag_start := Vector2.ZERO
var _pressed := false
var _dragging := false
var _from := -1
var _to := -1
var _fraction := 0.0
var _voyage: Array[int] = []
var _locked_pulse := 0.0
var _complete: Array[bool] = []
var _open: Array[bool] = []
var _availability: Dictionary = {}
var _charts: Array[Dictionary] = []
var _lights := 0
var _first_arrival := false
var _last_open_level := 0
var _font_bold: Font
var _focus: Array[float] = []
var _cutout := Vector4.ZERO


func _ready() -> void:
	_font_bold = UITheme.get_font(true)
	_view = HarbourView.new()
	add_child(_view)
	_view.build(GameData.islands)
	for i in GameData.islands.size():
		_charts.append(_chart_data(i))
		_focus.append(0.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(_clear_hover)
	resized.connect(_fit_edges)
	_fit_edges()
	set_state(island_id, selected_level)


func _fit_edges() -> void:
	_cutout = InputGlyphs.safe_insets(size)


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
	if zoomed and _zoom_target == island_id:
		_zoom_level = selected_level
	_first_arrival = selected_level == 0 and GameData.is_new_journey()
	_lights = GameData.cleared_count()
	_complete.clear()
	_open.clear()
	_availability.clear()
	for i in GameData.islands.size():
		_complete.append(GameData.island_cleared_count(i) == GameData.PER_ISLAND)
		_open.append(GameData.is_island_unlocked(i))
		if sail_dir == 0 or GameData.prefs["reduced"]:
			_focus[i] = float(i == island_id)
	if _available(selected_level):
		_last_open_level = selected_level
	elif _open[island_id] and (GameData.island_for(_last_open_level) != island_id or not _available(_last_open_level)):
		_last_open_level = island_id * GameData.PER_ISLAND
	elif not _available(_last_open_level):
		_last_open_level = 0
	queue_redraw()


# Repaint at animation speed without recounting all 100 lanterns per edge.
func _available(idx: int) -> bool:
	if not _availability.has(idx):
		_availability[idx] = GameData.is_level_unlocked(idx)
	return _availability[idx]


func indicate_lock() -> void:
	if not GameData.prefs["reduced"]:
		_locked_pulse = 1.0
	queue_redraw()


# The pulse, the cat and the currents all use this same undirected graph.
func _neighbours(id: int) -> Array[int]:
	var result: Array[int] = []
	for edge in CHANNELS:
		if edge.x == id:
			result.append(edge.y)
		elif edge.y == id:
			result.append(edge.x)
	return result


func _itinerary(start: int, finish: int) -> Array[int]:
	var queue: Array[int] = [start]
	var back: Dictionary = {start: -1}
	while not queue.is_empty():
		var port: int = queue.pop_front()
		if port == finish:
			var stops: Array[int] = []
			while port != -1:
				stops.push_front(port)
				port = back[port]
			return stops
		for other in _neighbours(port):
			if not back.has(other) and _open[other]:
				back[other] = port
				queue.append(other)
	# Only needed when previewing a future layout whose route is incomplete.
	return [start, finish]


func sample_trip(source: int, destination: int, fraction: float) -> void:
	if source != _from or destination != _to:
		_voyage = _itinerary(GameData.island_for(source), GameData.island_for(destination))
	_from = source
	_to = destination
	_fraction = fraction
	queue_redraw()


func end_trip() -> void:
	_from = -1
	_to = -1
	_fraction = 0.0
	_voyage.clear()
	_pressed = false
	_dragging = false
	_clear_hover()


# Keep the same harbour under the camera until the reverse journey is over.
# UI, unlike the water and land, never uses the camera's scale.
func set_zoomed(enabled: bool, immediate: bool = false) -> void:
	zoomed = enabled
	if enabled:
		_zoom_target = island_id
		_zoom_level = selected_level
	if immediate or GameData.prefs["reduced"]:
		_zoom_phase = float(enabled)
		zoom_progress = _zoom_phase
	_pressed = false
	_dragging = false
	_clear_hover()


func _process(delta: float) -> void:
	if _zoom_phase != float(zoomed):
		var step := 1.0 if GameData.prefs["reduced"] else delta / ZOOM_TIME
		_zoom_phase = move_toward(_zoom_phase, float(zoomed), step)
		zoom_progress = smoothstep(0.0, 1.0, _zoom_phase)
		queue_redraw()
	if not is_visible_in_tree() or GameData.prefs["reduced"]:
		return
	_clock += delta
	_locked_pulse = maxf(0.0, _locked_pulse - delta * 2.6)
	for i in HARBOURS.size():
		var target := 1.0 if i == island_id or i == hover_island else 0.0
		_focus[i] = move_toward(_focus[i], target, delta * 6.0)
	queue_redraw()


func _hover(pos: Vector2) -> void:
	_clear_hover()
	var unit := _unit()
	if _arrival_hit().has_point(pos) and _open[island_id]:
		if zoomed:
			hover_stage = selected_level
		else:
			hover_island = island_id
	elif zoomed:
		var radius := _radius(unit)
		var perch := _stop(_last_open_level, unit) - Vector2(0, radius * 2.12)
		if Rect2(perch - Vector2(radius, radius), Vector2.ONE * radius * 2).has_point(pos):
			hover_stage = _last_open_level
		# Prefer the nearest stone where two generous touch targets meet.
		var distance := INF
		for j in GameData.PER_ISLAND:
			var idx := island_id * GameData.PER_ISLAND + j
			var extent := Vector2(1.58 if idx + 1 >= 100 else 1.38, 1.30) * radius
			var at := _stop(idx, unit)
			if Rect2(at - extent, extent * 2).has_point(pos) and at.distance_squared_to(pos) < distance:
				distance = at.distance_squared_to(pos)
				hover_stage = idx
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
	# Handle the first finger directly. Its emulated mouse release must
	# never start a second action on the newly magnified island.
	if (event is InputEventMouseButton or event is InputEventMouseMotion) and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		if event.index != 0:
			return
		if event is InputEventScreenTouch and event.canceled:
			_pressed = false
			_dragging = false
			_clear_hover()
			return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		accept_event()
		if _from < 0:
			back_requested.emit()
		return
	if _from >= 0 or _zoom_phase != float(zoomed):
		accept_event()
		return
	if event is InputEventMouseMotion or event is InputEventScreenDrag:
		var pos: Vector2 = event.position
		if _pressed and not zoomed and (_dragging or pos.distance_to(_drag_start) > 5.0):
			_dragging = true
			_clear_hover()
			hover_island = next_port(_drag_start - pos)
			mouse_default_cursor_shape = Control.CURSOR_DRAG
		else:
			_hover(pos)
	elif event is InputEventMouseButton or event is InputEventScreenTouch:
		var button: MouseButton = event.button_index if event is InputEventMouseButton else MOUSE_BUTTON_LEFT
		if event.pressed and button in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
			var dir := 1 if button in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT] else -1
			if island_id + dir >= 0 and island_id + dir < GameData.islands.size():
				sail_requested.emit(dir)
			accept_event()
		elif button == MOUSE_BUTTON_LEFT:
			accept_event()
			if event.pressed:
				_pressed = true
				_drag_start = event.position
			elif _pressed:
				_pressed = false
				if _dragging:
					_dragging = false
					_clear_hover()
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


func _chart_data(id: int) -> Dictionary:
	var path: Array[Vector2] = []
	var edges: Array[Vector2i] = []
	for j in TRAIL.size():
		var stone := FIRST_STEPS[j] if id == 0 and j < FIRST_STEPS.size() else TRAIL[j]
		path.append(stone + Vector2(0, sin(id * 4.2 + j * 1.4) * 1.35))
		var idx := id * GameData.PER_ISLAND + j
		for parent in GameData.route_parents(idx):
			edges.append(Vector2i(parent, idx))
	return {"path": path, "edges": edges}


func exits_from(idx: int) -> Array[int]:
	var options: Array[int] = []
	for edge: Vector2i in _charts[GameData.island_for(idx)].edges:
		if edge.x == idx:
			options.append(edge.y)
	return options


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
	return _world_port(_zoom_target) * (1.0 - ratio * (1.0 - zoom_progress))


func _port(id: int) -> Vector2:
	return size * 0.5 + _world_port(id) - _pan()


func _arrow_hit(dir: int) -> Rect2:
	# Keyboard and mouse navigation use the map itself. Leave neither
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
	var p: Vector2 = _charts[id].path[idx % GameData.PER_ISLAND]
	return _project(id, Vector3(p.x, 0, p.y), unit)


func _sync_view() -> void:
	var unit := _unit()
	_view.frame(Vector2i(size), unit, zoom_progress, _pan(), _boat_position(), _clock)
	var frame := Rect2(Vector2.ZERO, size).grow(60.0 * unit)
	for id in HARBOURS.size():
		var render := id == _zoom_target or (zoom_progress < 1.0 and frame.has_point(_port(id)))
		_view.place(id, _world_port(id), unit, zoom_progress, render, _open[id], id == island_id or id == hover_island)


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
		_draw_stops(unit, _radius(unit))
	_draw_walker(unit)
	if zoom_progress > 0.0 and zoom_progress < 1.0:
		var shade := 0.96 * smoothstep(0.0, 0.075, zoom_progress) * (1.0 - smoothstep(0.54, 0.84, zoom_progress))
		for i in 8:
			var width := (31.0 + i * 3.0) * ui
			var ink := Color("#0d152e", shade * 0.32)
			draw_rect(Rect2(0, 0, size.x, width), ink)
			draw_rect(Rect2(0, size.y - width, size.x, width), ink)
	_draw_progress(ui)
	_draw_caption(size.y - _cutout.w - 15.0 * ui)
	_draw_shortcuts()


func _draw_sea() -> void:
	var tide := smoothstep(0.05, 0.95, zoom_progress)
	var colour := Color(GameData.get_island(_zoom_target).cliff)
	var ocean := Color("#164f68").lerp(colour, 0.48 * tide)
	for i in 44:
		var y := floorf(size.y * i / 44.0)
		var strength := pow(sin(PI * (i + 0.5) / 44.0), 1.6)
		var sea := Color("#0b1733").lerp(ocean, strength)
		draw_rect(Rect2(0, y, size.x, ceilf(size.y / 44.0) + 1), sea)
	for i in 260:
		var x := fposmod(i * 137.2 + sin(_clock * 0.6 + i) * 4.0, size.x + 20.0) - 10.0
		var y := 0.09 * size.y + fposmod(i * 73.4, 0.82 * size.y)
		x = fposmod(x + 10.0 + (x - HARBOURS[_zoom_target].x * _ui()) * tide * 0.33, size.x + 20.0) - 10.0
		var alpha := 0.10 + 0.075 * sin(i * 2.9 + _clock * 1.3)
		draw_rect(Rect2(roundf(x), floorf(y), float(i % 8 + 2), 1), Color("#72eaff", alpha))
		if i % 6 == 0:
			draw_rect(Rect2(roundf(x) + 2, floorf(y) + 2, 7, 1), Color("#92f6ff", alpha))
		if i % 17 == 0:
			_glint(Vector2(x, y).round(), Color("#cef9fb", alpha * 3.0))


func _boat_position() -> Vector2:
	# The family boat comes in from the southwest as the cat relights the sea.
	var home := clampf(float(_lights) / GameData.FINALE_LANTERNS, 0.0, 1.0)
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
	var tone := Color(GameData.get_island(id).highlight) if _open[id] else Color("#7392c1")
	var tilt := sin(HarbourView.pitch(zoom_progress))
	for k in 4:
		var length := (52.0 + 3.8 * k) * unit
		_draw_ellipse(surface, length, length * tilt * 0.70, Color(tone, 0.045 + focus * 0.035))
	_draw_ellipse(surface + Vector2(1.5, 0.9) * unit, 51.0 * unit, 37.0 * unit * tilt, Color("#061538", 0.48))
	# A broken tidal ring follows the selected shore.
	for k in 28:
		var a := TAU * k / 28.0
		var d := 1.0 + 0.03 * sin(_clock * 1.7 + k * 0.86)
		var pos := surface + Vector2(cos(a) * 56.0, sin(a) * tilt * 40.0) * unit * d
		var tint := tone.lerp(Color("#ffed9d"), focus * (1.0 - zoom_progress))
		var opacity := 0.14 + 0.10 * sin(_clock * 1.85 + k) + focus * 0.20
		draw_rect(Rect2(pos.round(), Vector2(2.0 + (k % 3) * unit, 1.0)), Color(tint, opacity))


func _draw_beacon(unit: float) -> void:
	var phase := _clock * 0.34 - 0.45
	var source := _project(0, HarbourView.Model.LAMP, unit)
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
		var glow := _project(id, HarbourView.Model.LAMP, unit)
		for k in 3:
			draw_circle(glow, unit * (4.5 + k * 2.3), Color("#ffdf72", 0.10))
		_glint(glow.round(), Color("#fffed0"))
	if zoom_progress < 0.32:
		return
	if id not in HarbourView.Model.STREAMS:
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
		var p := HarbourView.Model.FALL + Vector3((i % 4) * 0.87 - 1.2, -f * 6.6, 0.67)
		var foam := _project(id, p, unit)
		var ink := Color("#ffea68") if id == 8 else Color("#e9ffff")
		draw_rect(Rect2(foam.round(), Vector2(1 + i % 2, 2 + i % 4)), Color(ink, 0.88))
		var spume := _project(id, Vector3(8 + (i - 4) * 0.8, -6.8, 36.0 + f * 3.8), unit)
		draw_rect(Rect2(spume.round(), Vector2(2 + i % 4, 1)), Color(ink, 0.94 - f * 0.8))
		if id == 8:
			var ash := _project(id, Vector3(sin(i * 2.0 + f) * 3.5, 12.5 + 7 * f, -22), unit)
			draw_rect(Rect2(ash.round(), Vector2(2, 2)), Color("#ffcc68", 1.0 - f))


func _channel_point(a: int, b: int, t: float) -> Vector2:
	if a > b:
		return _channel_point(b, a, 1.0 - t)
	return _trail_point(_port(a), _port(b), a + b, t)


func _draw_channels() -> void:
	var alpha := 1.0 - smoothstep(0.0, 0.56, zoom_progress)
	for edge in CHANNELS:
		var a := edge.x
		var b := edge.y
		var active := _open[a] and _open[b]
		var focus := a == island_id or b == island_id
		var n := roundi(_port(a).distance_to(_port(b)) / (5.0 * _ui()))
		for k in range(1, n):
			var f := float(k) / n
			var p := _channel_point(a, b, f).round()
			if not Rect2(Vector2.ZERO, size).has_point(p):
				continue
			var shimmer := maxf(0.0, sin(f * TAU - _clock * 2.4)) if active else 0.0
			var ink := Color("#a1f6df").lerp(Color("#ffed9e"), shimmer) if active else Color("#90adc8")
			var side := 3 if active else 2
			draw_rect(Rect2(p - Vector2.ONE, Vector2.ONE * (side + 2)), Color("#142342", 0.52 * alpha))
			draw_rect(Rect2(p, Vector2.ONE * side), Color(ink, (1.0 if active or focus else 0.66) * alpha))
			if active and shimmer > 0.97:
				_glint(p + Vector2.ONE, Color("#fff5bc", alpha))


func _draw_name(id: int) -> void:
	var at := (_port(id) + Vector2(0, 36) * _ui()).round()
	var margin := minf(at.y - 40.0 * _ui(), size.y - 26.0 * _ui() - at.y)
	var opacity := smoothstep(6.0, 16.0, margin) * (1.0 - smoothstep(0.01, 0.22, zoom_progress))
	if opacity <= 0.001:
		return
	var first := id * GameData.PER_ISLAND + 1
	var label := "%02d–%02d  %s" % [first, first + GameData.PER_ISLAND - 1, GameData.island_name(id)]
	# The closest harbours are 152px apart on the 640px chart.
	var pixels := 12
	var w := _font_bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
	while w > 126.0 * _ui() and pixels > 10:
		pixels -= 1
		w = _font_bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
	var inset := w * 0.5 + 14.0
	at.x = clampf(at.x, _cutout.x + inset, size.x - _cutout.z - inset)
	var focus := id == island_id or id == hover_island
	var col := Color("#ffdf92") if focus else (Color("#e1eeff") if _open[id] else Color("#c3d2e7"))
	var rim := Color("#ffdf92", opacity * 0.9) if focus else Color.TRANSPARENT
	_draw_rounded_box(at, w + 12, 17, Color("#0d1e39", 0.94 * opacity), rim, 1)
	draw_string(_font_bold, (at + Vector2(-w * 0.5, 4)).round(), label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, Color(col, opacity))
	if zoom_progress > 0.08:
		return
	if not _open[id]:
		var bounce := 3.0 * sin(_locked_pulse * PI) if id == island_id else 0.0
		var c := (_port(id) + Vector2(0, 11.0 * _ui() - bounce)).round()
		_draw_rounded_box(c, 46, 17, Color("#10203e"), Color("#6885a3"), 1)
		_draw_badge(c - Vector2(14, 0), 1, true)
		_draw_badge(c - Vector2(1, 0), 1, false)
		draw_string(_font_bold, c + Vector2(5, 4), str(GameData.lights_required(id)), HORIZONTAL_ALIGNMENT_CENTER, 14, 12, Color("#ffe59e"))
	elif _complete[id]:
		draw_check(self, at + Vector2(w * 0.5 + 7, 0), 1)


func _draw_progress(ui: float) -> void:
	var label := GameData.loc("海灯", "Lanterns") + "  %d/%d" % [_lights, GameData.levels.size()]
	var w := _font_bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var at := Vector2(size.x - _cutout.z - 16.0 * ui - w, _cutout.y + 19.5 * ui).round()
	_draw_badge(at - Vector2(12, 0), 1, false)
	draw_string(_font_bold, at + Vector2(0, 4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#ffdf92"))
	if GameData.developer_mode:
		var mode := GameData.loc("开发者模式", "Developer mode")
		draw_string(_font_bold, Vector2(0, at.y + 21), mode, HORIZONTAL_ALIGNMENT_RIGHT, size.x - _cutout.z - 16.0 * ui, 12, UITheme.MINT)


func lock_reason(id: int) -> String:
	var need := GameData.lights_required(id)
	var remaining := maxi(0, need - _lights)
	return GameData.loc("点亮 %d 盏海灯解锁  ·  还差 %d 盏", "Light %d lanterns to unlock  ·  %d more") % [need, remaining]


func _arrival_layout(local: bool) -> Dictionary:
	var caption := "%02d  %s" % [selected_level + 1, GameData.level_name(selected_level)] if local else GameData.island_name(island_id)
	var verb := GameData.loc("进入", "Start") if local else GameData.loc("放大", "Zoom in")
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
	_draw_rounded_box(pen + Vector2(button * 0.5, -4), button, 17, Color("#12283b"), UITheme.MINT, 1)
	draw_string(_font_bold, pen, layout.key, HORIZONTAL_ALIGNMENT_CENTER, button, 12, UITheme.MINT)
	pen.x += button + 8
	draw_string(_font_bold, pen, layout.verb, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UITheme.MINT)


func _draw_caption(y: float) -> void:
	var idx := hover_stage if hover_stage >= 0 else _marker_level()
	var id := GameData.island_for(idx) if hover_stage >= 0 or hover_island < 0 else hover_island
	var caption := ""
	var col := Color("#f2f8ff")
	if not _open[id]:
		caption = lock_reason(id)
		if id != island_id:
			caption = GameData.island_name(id) + "  ·  " + caption
		col = Color("#ffdf92").lerp(Color.WHITE, _locked_pulse)
	elif zoom_progress < 0.5 and id == island_id and _from < 0:
		_draw_arrival(false, y)
		return
	elif zoom_progress < 0.5:
		caption = GameData.island_name(id) + "  ·  " + GameData.island_motif(id)
	elif not _available(idx):
		caption = GameData.level_lock_reason(idx)
		col = Color("#ffdf92").lerp(Color.WHITE, _locked_pulse)
	else:
		caption = "%02d  %s" % [idx + 1, GameData.level_name(idx)]
		if _from < 0 and idx == selected_level and not GameData.is_cleared(idx):
			_draw_arrival(true, y)
			return
		if GameData.is_cleared(idx):
			caption += GameData.loc("  ·  已解开", "  ·  Solved")
	var ink := 1.0 if _from == _to else smoothstep(0.0, 0.16, absf(_fraction - 0.5))
	var margin := 60.0 if _arrow_hit(1).has_area() else 16.0
	var max_width := size.x - 2.0 * (margin * _ui() + maxf(_cutout.x, _cutout.z))
	var text_width := _font_bold.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	if text_width > max_width and caption.contains(" · "):
		var split := caption.find(" · ")
		draw_string(_font_bold, Vector2(0, y - 15).round(), caption.left(split).strip_edges(), HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, Color(col, ink))
		caption = caption.substr(split + 3).strip_edges()
	draw_string(_font_bold, Vector2(0, y).round(), caption, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, Color(col, ink))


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


func _draw_stops(unit: float, radius: float) -> void:
	var base := _zoom_target * GameData.PER_ISLAND
	var detail := smoothstep(0.28, 0.75, zoom_progress)
	if detail > 0.70:
		var visitor := _project(_zoom_target, Vector3(-42, 0, 19), unit)
		_draw_resident(_zoom_target, visitor, 2, GameData.island_cleared_count(_zoom_target) > 0, _complete[_zoom_target])
	for edge: Vector2i in _charts[_zoom_target].edges:
		_draw_path(edge.x, edge.y, unit, detail)
	for j in GameData.PER_ISLAND:
		var idx := base + j
		var pos := _stop(idx, unit).round()
		var selected := _selection(idx)
		var hover := idx == hover_stage
		var cleared := GameData.is_cleared(idx)
		var gated := not _available(idx)
		var r := radius * lerpf(1.07 if hover else 1.0, 1.10, selected) * lerpf(0.16, 1.0, detail)
		var width := roundf(r * (2.55 if idx + 1 >= 100 else 2.14))
		var height := roundf(r * 1.84)
		var fill := (Color("#62e3c5") if cleared else Color("#233963")).lerp(Color("#ffdc79"), selected)
		var rim := (Color("#9ffff0") if cleared else Color("#d8e6ff")).lerp(Color("#fffad0"), selected)
		if gated:
			fill = Color("#414f65")
			rim = Color("#ffed99") if selected > 0.45 or hover else Color("#a7b5cc")
			if idx == selected_level or hover:
				for side: int in [-1, 1]:
					_glint(pos + Vector2(0, side * (height * 0.5 + 8)), Color("#ffed99", detail))
		if hover:
			rim = Color.WHITE
			fill = fill.lerp(Color.WHITE, 0.16)
		if _first_arrival and idx == 0 and _from < 0 and not GameData.prefs.reduced:
			var pulse := 0.5 + 0.5 * sin(_clock * 2.8)
			fill = fill.lerp(Color("#fff2b4"), pulse)
			for side: int in [-1, 1]:
				var tip := (pos + Vector2(side * (r + 6 + pulse * 2), 0)).round()
				_glint(tip, Color("#fff8c4", 0.42 + 0.58 * pulse))
		_draw_rounded_box(pos + Vector2(1, 5), width + 3, height + 2, Color("#102940", 0.38), Color.TRANSPARENT, 0)
		_draw_rounded_box(pos + Vector2(0, 3), width + 1, height + 1, Color("#182545"), Color("#182545"), 2)
		_draw_rounded_box(pos, width, height, fill, rim, 2 if r > 14 else 1)
		if r < 9:
			continue
		var number := "%02d" % (idx + 1)
		var ink := Color("#182a47") if selected > 0.45 or cleared else Color.WHITE
		if gated:
			ink = Color("#d8dfe9")
		var fsize := 24 if r >= 17.0 else 12
		var tw := _font_bold.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
		draw_string(_font_bold, (pos + Vector2(-tw * 0.5, fsize * 0.36)).round(), number, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, ink)
		if cleared or gated:
			var bounce := 3.0 * sin(_locked_pulse * PI) if gated and selected > 0.45 else 0.0
			_draw_badge(pos + Vector2(width * 0.45, height * 0.46 - bounce), 1, gated)


func _draw_path(a: int, b: int, unit: float, t: float) -> void:
	var start := _stop(a, unit)
	var end := _stop(b, unit)
	var lit := GameData.is_cleared(a)
	var open := _available(b)
	var focus := hover_stage if hover_stage >= 0 else _marker_level()
	var highlighted := b == focus or (a == focus and not GameData.is_cleared(b))
	var colour := Color("#71ffe2") if lit and open else Color("#9aaab9")
	if highlighted:
		colour = Color("#fff4a5")
	var points := PackedVector2Array()
	for k in 15:
		points.append(_trail_point(start, end, a % GameData.PER_ISLAND, k / 14.0))
	var width := 1.48 if highlighted else 1.15
	draw_polyline(points, Color("#142847", t * 0.50), unit * width)
	if lit or highlighted:
		draw_polyline(points, Color(colour, t * 0.60), unit * (width - 0.58))
	for k in range(3, 12, 2):
		var p := points[k].round()
		draw_rect(Rect2(p - Vector2.ONE, Vector2.ONE * 2.0), Color(colour, t))


func _marker_level() -> int:
	return _zoom_level if zoom_progress >= 0.5 else selected_level


func _selection(idx: int) -> float:
	if _from != _to:
		if idx == _from:
			return 1.0 - smoothstep(0.0, 0.38, _fraction)
		if idx == _to:
			return smoothstep(0.60, 0.95, _fraction)
	return 1.0 if idx == _marker_level() else 0.0


# The kitten and the dotted path share one curve, including both forks.
func _trail_point(a: Vector2, b: Vector2, segment: int, t: float) -> Vector2:
	var bend := -0.11 if segment % 2 == 1 else 0.11
	if segment == 0 or segment == 5:
		bend = 0.15 if b.y < a.y else -0.15
	return a.lerp(b, t) + Vector2(b.y - a.y, a.x - b.x) * bend * sin(PI * t)


func _perch(idx: int, unit: float) -> Vector2:
	var port := _port(GameData.island_for(idx)) + Vector2(-21, 17) * _ui()
	var progress := zoom_progress if GameData.island_for(idx) == _zoom_target else 0.0
	return port.lerp(_stop(idx, unit), smoothstep(0.0, 0.64, progress))


func _draw_walker(unit) -> void:
	# A locked preview keeps the keeper at the last accessible harbour.
	var marker := _marker_level()
	if not _available(marker):
		marker = _last_open_level
	var start := _perch(_from if _from >= 0 else marker, unit)
	var end := _perch(_to if _to >= 0 else marker, unit)
	var travel := smoothstep(0.0, 1.0, _fraction)
	var pos := start.lerp(end, travel)
	var lift := 0.0
	var r := lerpf(11.0, 20.5, zoom_progress) * _ui()
	var perch := r * lerpf(0.92, 1.03, zoom_progress)
	if _from >= 0:
		if _to == _from:
			# A final little bounce in place instead of wrapping to level 1.
			lift = 2.5 * unit * sin(PI * travel)
		elif GameData.island_for(_from) == GameData.island_for(_to):
			pos = _trail_point(start, end, _from % GameData.PER_ISLAND, travel)
			perch *= smoothstep(0.13, 0.5, absf(travel - 0.5))
			lift = 1.5 * unit * absf(sin(3.0 * PI * travel))
		else:
			var leg := travel * (_voyage.size() - 1)
			var i := mini(floori(leg), _voyage.size() - 2)
			pos = _channel_point(_voyage[i], _voyage[i + 1], leg - i)
			pos += (start - _port(_voyage[0])) * (1.0 - smoothstep(0.0, 0.38, travel))
			pos += (end - _port(_voyage[-1])) * smoothstep(0.62, 1.0, travel)
			lift = 6.0 * unit * sin(PI * travel)
	_draw_kitten(pos - Vector2(0, perch), r * lerpf(2.25, 1.64, zoom_progress), lift)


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
		var corner := (center - Vector2(3.5 * p, RESIDENTS[id].size() * px * 0.5 + 8 * p)).round()
		for y in heart.size():
			for x in 7:
				if heart[y][x] == "1":
					draw_rect(Rect2(corner + Vector2(x, y + 1) * p, Vector2.ONE * p), Color("#552747"))
					draw_rect(Rect2(corner + Vector2(x, y) * p, Vector2.ONE * p), Color("#ff8f9d"))


static func draw_resident(canvas: CanvasItem, id: int, center: Vector2, px: float, awake: bool) -> void:
	var rows: Array = RESIDENTS[clampi(id, 0, 9)]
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
	if id == 9:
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


func _draw_kitten(paws: Vector2, height: float, lift: float) -> void:
	var side := floorf(height)
	var breath := 0.0 if GameData.prefs["reduced"] else 0.5 - 0.5 * cos(_clock * 2.8)
	var size_px := Vector2(side, side - roundf(side * 0.032 * breath))
	# Account for the curled tail on the left when centering the paws.
	var corner := (paws - Vector2(side * 0.57, size_px.y * 0.965 + lift)).round()
	var depth := 1.0 / (1.0 + lift / side)
	_draw_ellipse(paws, side * 0.25 * depth, side * 0.052, Color(0.05, 0.09, 0.22, 0.18 * depth))
	draw_texture_rect(KITTEN, Rect2(corner, size_px), false)
