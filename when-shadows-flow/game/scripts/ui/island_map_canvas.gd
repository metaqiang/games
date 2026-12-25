class_name IslandMapCanvas
extends Control

## One navigable sea chart. All vessels, islands and hit areas share one projection.

signal stage_clicked(level_idx: int)
signal island_clicked(island_idx: int)
signal island_focused(island_idx: int)
signal back_requested()
signal sail_requested(delta: int)

const KITTEN := preload("res://assets/ui/kitten.png")

# Clockwise coastline silhouettes in the same design space as the local trails.
# Shelf, terraces, tidal crescent, garden, harbour, petal, ice, star, basalt, vault.
const SHORES: Array = [
	[[30,225],[74,139],[200,97],[305,87],[363,42],[516,24],[660,46],[742,91],[844,99],[931,153],[975,242],[930,310],[793,341],[710,394],[542,417],[355,408],[232,366],[112,335]],
	[[24,201],[159,201],[159,152],[246,152],[246,99],[406,99],[406,60],[655,60],[655,99],[865,99],[865,151],[945,151],[945,260],[856,260],[856,326],[727,326],[727,396],[493,396],[493,368],[268,368],[268,330],[115,330],[115,296],[24,296]],
	[[37,236],[93,126],[253,57],[477,38],[580,61],[390,102],[356,164],[459,208],[647,179],[720,113],[872,79],[961,164],[914,271],[750,342],[588,395],[369,398],[130,330]],
	[[31,244],[146,178],[146,120],[339,120],[482,33],[635,112],[854,112],[854,164],[972,236],[857,293],[857,348],[627,348],[486,432],[324,352],[153,352],[153,300]],
	[[48,255],[106,163],[212,99],[370,64],[555,76],[736,122],[828,184],[959,188],[906,312],[763,368],[536,415],[316,398],[286,361],[175,359],[107,326]],
	[[72,254],[161,180],[125,113],[252,62],[395,121],[477,46],[567,44],[677,98],[819,54],[925,122],[866,202],[973,273],[864,351],[689,340],[515,432],[346,357],[205,396],[91,333]],
	[[8,215],[236,179],[160,105],[380,129],[476,11],[606,118],[745,53],[723,165],[961,164],[864,242],[953,322],[735,347],[608,423],[422,362],[269,407],[192,325],[27,333]],
	[[12,260],[284,170],[256,56],[443,125],[571,16],[649,154],[943,123],[854,226],[968,314],[744,340],[592,388],[555,427],[382,364],[141,393],[155,315]],
	[[41,237],[144,128],[276,114],[341,49],[570,89],[683,69],[749,152],[878,139],[961,257],[805,278],[708,381],[572,342],[483,398],[240,367],[189,303]],
	[[12,237],[153,123],[268,88],[388,117],[500,32],[706,96],[851,84],[946,164],[923,266],[754,367],[636,330],[515,423],[386,360],[261,412],[111,301]]
]

# Five stepping stones per island, left-to-right across its own shoreline.
const ROUTES_AT_SEA: Array = [
	[[141,237],[302,153],[477,304],[682,175],[842,253]],
	[[161,249],[342,284],[446,187],[643,280],[829,194]],
	[[155,218],[279,156],[468,298],[650,249],[815,177]],
	[[153,245],[313,171],[464,323],[675,286],[808,207]],
	[[158,253],[318,175],[523,304],[698,167],[859,237]],
	[[206,151],[332,287],[564,208],[682,286],[828,271]],
	[[176,237],[333,274],[532,298],[638,168],[808,240]],
	[[191,265],[354,196],[527,295],[659,164],[781,241]],
	[[143,232],[308,158],[433,314],[628,205],[806,208]],
	[[146,213],[321,307],[467,208],[638,164],[818,245]]
]

const LANDMARKS: Array[Vector2] = [
	Vector2(499, 128), Vector2(565, 123), Vector2(494, 82), Vector2(499, 123),
	Vector2(499, 128), Vector2(447, 128), Vector2(499, 110), Vector2(514, 108),
	Vector2(502, 128), Vector2(349, 143)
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

const RIVER_X: Array[float] = [435.0, 468.0, 491.0, 416.0, 430.0, 532.0, 507.0, 559.0, 521.0, 593.0]
const RIVER_BEND: Array[float] = [-48.0, 34.0, 45.0, 44.0, 66.0, -69.0, -25.0, 25.0, -28.0, -92.0]
const RIVER_JEWEL: Array[String] = ["#61e8ed","#f8dac3","#c4adff","#ffea98","#98efff","#ffe7fc","#89fcff","#ffe4b4","#ffbd55","#d8fdff"]
const RIVER_WATER: Array[String] = ["#389bbc","#db8466","#7c56d4","#5ba795","#3989bb","#a65fa1","#449aba","#7859b9","#d6492f","#3e7ec6"]

var island_id: int = 0
var selected_level: int = 0
var hover_stage: int = -1
var hover_island: int = -1
var hover_arrow: int = 0 # -1 left, +1 right

# Harbours in a 640 × 360 design space. Distant pairs open on different
# branches. The first harbour is a lighthouse, not the end of a line.
const HEIGHT_GAIN := 1.12
const HARBOURS: Array[Vector2] = [
	Vector2(308, 178), Vector2(488, 185), Vector2(389, 90), Vector2(287, 282),
	Vector2(230, 95), Vector2(137, 180), Vector2(552, 96), Vector2(94, 265),
	Vector2(78, 79), Vector2(494, 275)
]
const CHANNELS: Array[Vector2i] = [
	Vector2i(0, 1), Vector2i(0, 2), Vector2i(0, 3), Vector2i(0, 4), Vector2i(0, 5),
	Vector2i(1, 6), Vector2i(6, 2), Vector2i(2, 4), Vector2i(4, 8), Vector2i(8, 5),
	Vector2i(5, 7), Vector2i(7, 3), Vector2i(3, 9), Vector2i(9, 1)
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
var _charts: Array[Dictionary] = []
var _lights := 0
var _first_arrival := false
var _font_bold: Font
var _focus: Array[float] = []


func _ready() -> void:
	_font_bold = UITheme.get_font(true)
	for i in GameData.islands.size():
		_charts.append(_chart_data(i))
		_focus.append(0.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(_clear_hover)
	set_state(island_id, selected_level)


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
	for i in GameData.islands.size():
		_complete.append(GameData.island_cleared_count(i) == GameData.PER_ISLAND)
		_open.append(GameData.is_island_unlocked(i))
		if sail_dir == 0 or GameData.prefs["reduced"]:
			_focus[i] = float(i == island_id)
	queue_redraw()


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
		if zoomed and _first_arrival:
			hover_stage = 0
		elif not zoomed:
			hover_island = island_id
	elif zoomed:
		var radius := _radius(unit)
		var perch := _stop(selected_level, unit) - Vector2(0, radius * 2.15)
		if Rect2(perch - Vector2(radius, radius), Vector2.ONE * radius * 2).has_point(pos):
			hover_stage = selected_level
		var best := radius * 1.32
		for j in GameData.PER_ISLAND:
			var idx := island_id * GameData.PER_ISLAND + j
			var d := pos.distance_to(_stop(idx, unit))
			if d < best:
				best = d
				hover_stage = idx
	else:
		var closest := INF
		for id in HARBOURS.size():
			if _island_hit(id).has_point(pos):
				var dist := pos.distance_squared_to(_port(id))
				if dist < closest:
					closest = dist
					hover_island = id
	for dir: int in [-1, 1]:
		if _arrow_hit(dir).has_point(pos):
			hover_arrow = dir
	if hover_stage >= 0 or hover_island >= 0 or hover_arrow != 0:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	queue_redraw()


func next_port(dir: Vector2) -> int:
	var best := 0.35
	var target := island_id
	for other in _neighbours(island_id):
		var toward := _port(other) - _port(island_id)
		var score := dir.normalized().dot(toward.normalized())
		if score > best:
			best = score
			target = other
	return target


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		accept_event()
		if _from < 0:
			back_requested.emit()
		return
	if _from >= 0 or _zoom_phase != float(zoomed):
		accept_event()
		return
	if event is InputEventMouseMotion:
		var pos := (event as InputEventMouseMotion).position
		if _pressed and not zoomed and (_dragging or pos.distance_to(_drag_start) > 5.0):
			_dragging = true
			_clear_hover()
			hover_island = next_port(_drag_start - pos)
			mouse_default_cursor_shape = Control.CURSOR_DRAG
		else:
			_hover(pos)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
			var dir := 1 if mb.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT] else -1
			if island_id + dir >= 0 and island_id + dir < GameData.islands.size():
				sail_requested.emit(dir)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			if mb.pressed:
				_pressed = true
				_drag_start = mb.position
			elif _pressed:
				_pressed = false
				if _dragging:
					_dragging = false
					_clear_hover()
					var target := next_port(_drag_start - mb.position)
					if target != island_id:
						island_focused.emit(target)
					return
				_hover(mb.position)
				if hover_stage >= 0:
					stage_clicked.emit(hover_stage)
				elif hover_island >= 0:
					island_clicked.emit(hover_island)
				elif hover_arrow != 0:
					sail_requested.emit(hover_arrow)


func _chart_data(id: int) -> Dictionary:
	var path: Array[Vector2] = []
	for p: Array in ROUTES_AT_SEA[id]:
		path.append(Vector2(p[0], p[1]))
	var edge := PackedVector2Array()
	for cp: Array in SHORES[id]:
		edge.append(Vector2(cp[0], cp[1]))
	return {"edge": edge, "path": path}


func _ui() -> float:
	return minf(size.x / 640.0, size.y / 360.0)


func _unit() -> float:
	return _ui() * lerpf(0.144, 0.49, zoom_progress)


func _radius(unit: float) -> float:
	return unit * lerpf(64.0, 50.0, zoom_progress)


func _port(id: int) -> Vector2:
	var stretch := Vector2(minf(size.x / 640.0, 1.24 * _ui()), minf(size.y / 360.0, 1.20 * _ui()))
	var anchor := (HARBOURS[_zoom_target] - Vector2(320, 180)) * stretch
	var offset := (HARBOURS[id] - HARBOURS[_zoom_target]) * stretch
	return (size * 0.5 + anchor * (1.0 - zoom_progress) + offset * lerpf(1.0, 5.0, zoom_progress)).round()


func _arrow_hit(dir: int) -> Rect2:
	var center := Vector2(33.0 * _ui() if dir < 0 else size.x - 33.0 * _ui(), size.y - 19.0 * _ui())
	return Rect2(center.round() - Vector2(23, 15), Vector2(46, 30))


func _island_hit(id: int) -> Rect2:
	return Rect2(_port(id) - Vector2(70, 37) * _ui(), Vector2(140, 83) * _ui())


func _origin(id: int, unit: float) -> Vector2:
	return _port(id) - Vector2(500.0, 240.0 * HEIGHT_GAIN) * unit


func _stop(idx: int, unit: float) -> Vector2:
	var id := GameData.island_for(idx)
	var p: Vector2 = _charts[id].path[idx % GameData.PER_ISLAND]
	return _origin(id, unit) + Vector2(p.x, p.y * HEIGHT_GAIN) * unit


func _draw() -> void:
	if size.x < 100.0 or size.y < 100.0:
		return
	var ui := _ui()
	var unit := _unit()
	var radius := _radius(unit)
	_draw_sea()
	if zoom_progress < 1.0 or _zoom_target == 0:
		_draw_beacon(ui)
	if zoom_progress < 0.52:
		_draw_channels()
	for id in HARBOURS.size():
		if id != _zoom_target and (zoom_progress == 1.0 or not Rect2(Vector2.ZERO, size).grow(600.0 * unit).has_point(_port(id))):
			continue
		var focus := id == island_id or id == hover_island
		var scale_factor := 1.12 if id == 0 else (0.87 if _open[id] else 0.74)
		var emphasis := (1.0 if focus else 0.0) if GameData.prefs["reduced"] else smoothstep(0.0, 1.0, _focus[id])
		var land := unit * lerpf(lerpf(scale_factor, maxf(1.0, scale_factor), emphasis), 1.0, zoom_progress)
		var origin := _origin(id, land)
		_draw_chart(id, origin.x, origin.y, land, ui, radius)
		if zoom_progress < 0.24:
			_draw_name(id)
	if _open[GameData.island_for(_marker_level())]:
		_draw_walker(radius, unit)
	# A slim strip of open water behind the fixed HUD while islands sail past.
	if zoom_progress > 0.0 and zoom_progress < 1.0:
		var shade := 0.96 * smoothstep(0.0, 0.075, zoom_progress) * (1.0 - smoothstep(0.54, 0.84, zoom_progress))
		for i in 8:
			var width := (31.0 + i * 3.0) * ui
			var ink := Color("#0d152e", shade * 0.32)
			draw_rect(Rect2(0, 0, size.x, width), ink)
			draw_rect(Rect2(0, size.y - width, size.x, width), ink)
	_draw_progress(ui * 0.5)
	_draw_caption(size.y - 15.0 * ui)
	_draw_shortcuts()


func _draw_sea() -> void:
	# Midnight shelf and shallow turquoise water, with broken flecks of spindrift.
	var tide := smoothstep(0.05, 0.95, zoom_progress)
	var colour := Color(GameData.get_island(_zoom_target).get("cliff", "#154563"))
	var ocean := Color("#154563").lerp(colour, 0.36 * tide)
	for i in 36:
		var y := floorf(size.y * float(i) / 36.0)
		var strength := pow(sin(PI * (i + 0.5) / 36.0), 2.0)
		draw_rect(Rect2(0, y, size.x, ceilf(size.y / 36.0) + 1), Color("#0d152e").lerp(ocean, strength))
	for i in 214:
		var x := fposmod(float(i * 97) + sin(_clock * 0.6 + i) * 4.0, size.x + 20.0) - 10.0
		var y := 0.11 * size.y + fposmod(float(i * 73), 0.78 * size.y)
		x = fposmod(x + 10.0 + (x - HARBOURS[_zoom_target].x * _ui()) * tide * 0.33, size.x + 20.0) - 10.0
		var alpha := 0.09 + 0.072 * sin(i * 2.9 + _clock * 1.3)
		draw_rect(Rect2(roundf(x), floorf(y), float(i % 8 + 2), 1), Color("#72eaff", alpha))


func _draw_beacon(ui: float) -> void:
	# The lighthouse sweeps over the water behind the land, never over text.
	var phase := _clock * 0.34 - 0.45
	var source := _port(0) - Vector2(0, lerpf(25.0, 114.0, zoom_progress)) * ui
	var beam := Vector2.from_angle(phase) * ui
	var width := beam.orthogonal()
	for i in range(1, 7):
		var end := source + beam * (186 - 19 * i)
		var rim := width * (34 - 4.2 * i)
		draw_colored_polygon(PackedVector2Array([source, end - rim, end + rim]), Color("#ffe7a6", 0.027))
	for i in 4:
		var r := float(75 + i * 7) * ui
		_draw_ellipse(_port(0) + Vector2.DOWN * 7 * ui, r, r * 0.48, Color("#54e5cb", 0.038))


func _channel_point(a: int, b: int, t: float) -> Vector2:
	if a > b:
		return _channel_point(b, a, 1.0 - t)
	return _trail_point(_port(a), _port(b), a + b, t)


func _draw_channels() -> void:
	var alpha := 1.0 - smoothstep(0.0, 0.52, zoom_progress)
	for edge in CHANNELS:
		var a := edge.x
		var b := edge.y
		var active := _open[a] and _open[b]
		var focus := a == island_id or b == island_id
		var n := roundi(_port(a).distance_to(_port(b)) / (6.0 * _ui()))
		for k in range(1, n):
			var f := float(k) / n
			var p := _channel_point(a, b, f).round()
			var shimmer := maxf(0.0, sin(f * TAU - _clock * 2.4)) if active else 0.0
			var ink := Color("#92efe6").lerp(Color("#fff4ad"), shimmer) if active else Color("#879db7")
			var side := 3 if active and shimmer > 0.76 else 2
			draw_rect(Rect2(p - Vector2.ONE, Vector2.ONE * (side + 2)), Color("#142342", 0.42 * alpha))
			draw_rect(Rect2(p, Vector2.ONE * side), Color(ink, (1.0 if active or focus else 0.60) * alpha))


func _draw_name(id: int) -> void:
	var depth := 41.0 if id == 0 else (37.0 if _open[id] or id == island_id or id == hover_island else 33.0)
	var at := (_port(id) + Vector2(0, depth) * _unit() / 0.144).round()
	# Fade a moving name before it reaches the fixed header or the action
	# prompt. On the way back it reappears at the same camera position.
	var margin := minf(at.y - 40.0 * _ui(), size.y - 26.0 * _ui() - at.y)
	var opacity := smoothstep(8.0, 18.0, margin) * (1.0 - smoothstep(0.04, 0.24, zoom_progress))
	if opacity <= 0.001:
		return
	var label := GameData.island_name(id)
	var w := _font_bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var focus := id == island_id or id == hover_island
	var col := Color("#ffdf92") if focus else (Color("#e1eeff") if _open[id] else Color("#a6b7cb"))
	_draw_rounded_box(at, w + 12, 16, Color("#0d1e39", 0.94 * opacity), Color.TRANSPARENT, 0)
	draw_string(_font_bold, (at + Vector2(-w * 0.5, 4)).round(), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(col, opacity))
	if _complete[id] and opacity > 0.5:
		draw_check(self, at + Vector2(w * 0.5 + 8, 0), 1)


func _draw_progress(ui: float) -> void:
	var label := GameData.loc("海灯", "Lanterns") + "  %d/%d" % [_lights, GameData.levels.size()]
	var w := _font_bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var at := Vector2(size.x - 32.0 * ui - w, 39.0 * ui).round()
	_draw_badge(at - Vector2(12, 0), 1, false)
	draw_string(_font_bold, at + Vector2(0, 4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#ffdf92"))
	if GameData.developer_mode:
		var mode := GameData.loc("开发者模式", "Developer mode")
		draw_string(_font_bold, Vector2(0, at.y + 21), mode, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 32.0 * ui, 12, UITheme.MINT)


func lock_reason(id: int) -> String:
	var need := GameData.lights_required(id)
	var remaining := maxi(0, need - _lights)
	return GameData.loc("点亮 %d 盏海灯解锁  ·  还差 %d 盏", "Light %d lanterns to unlock  ·  %d more") % [need, remaining]


func _arrival_hit() -> Rect2:
	return Rect2(Vector2(size.x * 0.5, size.y - 15.0 * _ui() - 4.0) - Vector2(85, 13), Vector2(170, 26))


func _draw_arrival(caption: String, y: float) -> void:
	var key := InputGlyphs.glyph("confirm")
	var verb := GameData.loc("进入", "Start") if zoom_progress >= 0.5 else GameData.loc("放大", "Zoom in")
	var left := _font_bold.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var key_width := maxf(22.0, _font_bold.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 12.0)
	var right := _font_bold.get_string_size(verb, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var pen := Vector2((size.x - left - key_width - right - 24.0) * 0.5, y).round()
	draw_string(_font_bold, pen, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#fff3cc"))
	pen.x += left + 16
	_draw_rounded_box(pen + Vector2(key_width * 0.5, -4), key_width, 17, Color("#12283b"), UITheme.MINT, 1)
	draw_string(_font_bold, pen, key, HORIZONTAL_ALIGNMENT_CENTER, key_width, 12, UITheme.MINT)
	pen.x += key_width + 8
	draw_string(_font_bold, pen, verb, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UITheme.MINT)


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
		_draw_arrival(GameData.island_name(id), y)
		return
	elif zoom_progress < 0.5:
		caption = GameData.island_name(id) + "  ·  " + GameData.island_motif(id)
	elif not GameData.is_level_unlocked(idx):
		caption = GameData.finale_reason()
		col = Color("#ffdf92").lerp(Color.WHITE, _locked_pulse)
	else:
		caption = "%02d  %s" % [idx + 1, GameData.level_name(idx)]
		if _first_arrival and idx == 0 and _from < 0:
			_draw_arrival(caption, y)
			return
		if GameData.is_cleared(idx):
			caption += GameData.loc("  ·  已解开", "  ·  Solved")
	var ink := 1.0 if _from == _to else smoothstep(0.0, 0.16, absf(_fraction - 0.5))
	draw_string(_font_bold, Vector2(0, y).round(), caption, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, Color(col, ink))


func _draw_shortcuts() -> void:
	# The two shoulder shortcuts share the navigator's baseline.
	for sgn: int in [-1, 1]:
		var pos := _arrow_hit(sgn).get_center()
		var text := InputGlyphs.glyph("turn_l") if sgn < 0 else InputGlyphs.glyph("turn_r")
		var col := UITheme.MINT if hover_arrow == sgn else Color("#c4d6e9")
		_draw_rounded_box(pos, 24, 17, Color("#12203b"), Color(col, 0.70), 1)
		draw_string(_font_bold, pos + Vector2(-12, 4), text, HORIZONTAL_ALIGNMENT_CENTER, 24, 12, col)
		for n in 5:
			draw_rect(Rect2(pos + Vector2(sgn * (20 - n) - 1, -n), Vector2(2, 1)), col)
			draw_rect(Rect2(pos + Vector2(sgn * (20 - n) - 1, n), Vector2(2, 1)), col)


# A distant silhouette foreshadows each landmark before its lamps are lit.
func _draw_distant(id: int, at: Vector2, k: float) -> void:
	var shade := Color("#293756")
	var stone := Color("#7d90a7")
	var edge := Color("#aebfd1")
	var p := func(x: float, y: float) -> Vector2: return at + Vector2(x, y) * k
	match id:
		2, 7:
			var center: Vector2 = p.call(0, -9)
			draw_circle(center, 10 * k, shade)
			draw_arc(center, 10 * k, 0, TAU, 32, edge, 2 * k)
			if id == 7:
				_draw_star(center, 6 * k, edge)
			else:
				draw_circle(center, 4 * k, stone)
		3:
			for i in 3:
				var d := float(14 - 3 * i)
				var y := float(-3 - 6 * i)
				draw_rect(Rect2(p.call(-d * 0.5, y), Vector2(d, 6) * k), shade)
				draw_colored_polygon(PackedVector2Array([p.call(-d, y), p.call(0, y - 6), p.call(d, y), p.call(0, y + 2)]), edge)
		4:
			_draw_prism(at, k, 0, 0, 5, 14, 3, stone, shade, edge)
			var hub: Vector2 = p.call(0, -14)
			for i in 4:
				var vector := Vector2.from_angle(0.61 + i * PI * 0.5) * k
				draw_line(hub, hub + vector * 11, edge, 2 * k)
				draw_line(hub + vector * 5, hub + vector * 11, edge, 4 * k)
		5, 6:
			for i in range(-1, 2):
				var x := 10 * i
				var top := -23 + 11 * absi(i)
				draw_colored_polygon(PackedVector2Array([p.call(x - 7, -10), p.call(x, top), p.call(x, 1)]), edge)
				draw_colored_polygon(PackedVector2Array([p.call(x + 7, -10), p.call(x, top), p.call(x, 1)]), shade)
		8:
			draw_colored_polygon(PackedVector2Array([p.call(-18, 1), p.call(-7, -15), p.call(7, -15), p.call(18, 1)]), shade)
			draw_polyline(PackedVector2Array([p.call(-6, -16), p.call(6, -16), p.call(1, -9), p.call(5, 0)]), edge, 2 * k)
			_draw_ellipse(p.call(1, -21), 5 * k, 2 * k, stone)
			_draw_ellipse(p.call(6, -25), 6 * k, 2 * k, stone)
		9:
			draw_colored_polygon(PackedVector2Array([p.call(-14, 1),p.call(-10, -14),p.call(0, -24),p.call(10, -14),p.call(14, 1)]), edge)
			draw_colored_polygon(PackedVector2Array([p.call(-9, 1),p.call(-7, -11),p.call(0, -17),p.call(7, -11),p.call(9, 1)]), shade)
			_draw_star(p.call(0, -7), 5 * k, edge)


func _draw_chart(chart_id: int, ox: float, oy: float, unit: float, k_ui: float, node_r: float) -> void:
	var isl: Dictionary = GameData.get_island(chart_id)
	var grotto: Array = isl.get("grotto", ["#091028", "#154459", "#36d7c0", "#8affd0", "#edbb6f"])
	var c_top: Color = Color(String(isl.get("turf", "#8ed7ae"))).lerp(Color(String(grotto[1])), 0.24)
	var c_shade: Color = Color(String(isl.get("shade", "#459e8b"))).lerp(Color(String(grotto[0])), 0.36)
	var c_cliff: Color = Color(String(isl.get("cliff", "#24516a"))).lerp(Color(String(grotto[0])), 0.30)
	var c_dark: Color = c_cliff.lerp(Color("#090f28"), 0.56)
	var c_hi: Color = Color(String(isl.get("highlight", "#96ffe5")))
	var c_leaf: Color = Color(String(isl.get("foliage", "#216c65")))

	var locked := not _open[chart_id]
	if locked:
		c_top = Color("#4b617a")
		c_shade = Color("#485365")
		c_cliff = Color("#344055")
		c_dark = Color("#1c293f")
		c_hi = Color("#7991a8")
		c_leaf = Color("#4a586a")

	var map_pt := func(p: Vector2) -> Vector2:
		return Vector2(ox + p.x * unit, oy + p.y * unit * HEIGHT_GAIN)

	var chart: Dictionary = _charts[chart_id]
	var edge: PackedVector2Array = chart["edge"]
	var path: Array[Vector2] = chart["path"]

	# 1. Flanking mini sea-stack islets around the main island
	for mini_cfg in [[41.0, 109.0, 23.0], [97.0, 397.0, 18.0], [950.0, 368.0, 32.0], [820.0, 41.0, 16.0]]:
		if (int(mini_cfg[0]) + chart_id) % 3 == 0:
			continue
		_draw_mini_islet(map_pt.call(Vector2(mini_cfg[0], mini_cfg[1])), float(mini_cfg[2]) * unit, c_top, c_cliff, c_dark, c_leaf)

	# 2. Main Sculpted Floating Island Cliff & Top Deck!
	var screen_edge: PackedVector2Array = PackedVector2Array()
	var cliff_bottom: PackedVector2Array = PackedVector2Array()
	var thick: float = (88.0 if chart_id in [1, 8, 9] else 61.0) * unit
	var center_pt: Vector2 = map_pt.call(Vector2(500.0, 235.0))
	for i in range(edge.size()):
		var sp: Vector2 = map_pt.call(edge[i])
		screen_edge.append(sp)
		var wobble: float = 0.86 + 0.24 * absf(sin(float(i) * 2.1 + float(chart_id)))
		cliff_bottom.append(Vector2(sp.x, sp.y + thick * wobble))

	# Drop shadow ellipse on sea below island
	_draw_ellipse(center_pt + Vector2(0.0, 233.0 * unit), 460.0 * unit, 68.0 * unit, Color(0.02, 0.04, 0.12, 0.42))

	if unit > 0.19:
		# A broken silver tide line follows the actual foot of each cliff.
		for j in edge.size():
			var a := cliff_bottom[j]
			var b := cliff_bottom[(j + 1) % edge.size()]
			if a.x <= b.x:
				continue
			for k in 3:
				var phase := _clock * 1.6 + j + k * 1.97
				var p := a.lerp(b, (float(k) + 0.5) / 3.0)
				p += Vector2(2.0 * sin(phase), 4 + 3 * k + cos(phase))
				draw_rect(Rect2(p.round(), Vector2(4 + (j + k) % 7, 1)), Color(c_hi, 0.20 + 0.12 * sin(phase)))

	# Faceted cliff wall faces (only front-facing edges where next.x < cur.x in CW winding)
	var n_pts: int = screen_edge.size()
	for i in range(n_pts):
		var j: int = (i + 1) % n_pts
		var a: Vector2 = screen_edge[i]
		var b: Vector2 = screen_edge[j]
		if a.x - b.x < 0.1:
			continue
		var l_pt: Vector2 = cliff_bottom[i]
		var r_pt: Vector2 = cliff_bottom[j]
		var slope_lit: float = clampf(0.38 + (a.y - b.y) / maxf(1.0, a.x - b.x) * 0.25, 0.08, 0.78)
		var face_col: Color = c_dark.lerp(c_cliff, slope_lit)
		draw_colored_polygon(PackedVector2Array([a, b, r_pt, l_pt]), face_col)
		# Upper turf lip strip
		var lip_a: Vector2 = a + Vector2(0, thick * 0.18)
		var lip_b: Vector2 = b + Vector2(0, thick * 0.18)
		draw_colored_polygon(PackedVector2Array([a, b, lip_b, lip_a]), c_shade.lerp(c_dark, 0.25))

	# Island top surface + crisp rim highlight
	draw_colored_polygon(screen_edge, c_top)
	# Broken stretches of sand and grass catch the light just inside the shore.
	for i in screen_edge.size():
		var a := screen_edge[i]
		var b := screen_edge[(i + 1) % screen_edge.size()]
		var near := a.lerp(center_pt, 0.085)
		var far := b.lerp(center_pt, 0.085)
		var shore := Color(c_hi, 0.23) if b.x < a.x else Color(c_shade, 0.23)
		draw_colored_polygon(PackedVector2Array([a, b, far, near]), shore)
		if b.x < a.x:
			var stripe := a.lerp(b, 0.62).round() + Vector2.DOWN * (8 * unit)
			draw_rect(Rect2(stripe, Vector2(1, 2 + i % 3)), Color(c_leaf, 0.58))
			draw_rect(Rect2(stripe + Vector2(3, 0), Vector2(1, 2 + i % 3)), Color(c_leaf, 0.58))
	for i in 13:
		var seed_pos := Vector2(125 + (i * 167 + chart_id * 56) % 742, 116 + (i * 89 + chart_id * 22) % 214)
		var pos: Vector2 = map_pt.call(seed_pos).round()
		if Geometry2D.is_point_in_polygon(pos, screen_edge):
			draw_rect(Rect2(pos, Vector2(i % 3 + 1, 1)), Color(c_leaf, 0.38))
			draw_rect(Rect2(pos - Vector2(1, 1), Vector2(2, 1)), Color(c_hi, 0.65))
	var rim_loop: PackedVector2Array = screen_edge.duplicate()
	rim_loop.append(screen_edge[0])
	draw_polyline(rim_loop, c_hi if locked else c_hi.lerp(Color.WHITE, 0.35), maxf(1.0, 5.0 * unit), true)

	# 3. Winding River & Cascading Waterfall spilling over front cliff!
	if chart_id in [0, 1, 4, 8]:
		var r_x: float = RIVER_X[chart_id]
		var r_b: float = RIVER_BEND[chart_id]
		var r_water := Color("#40536b") if locked else Color(RIVER_WATER[chart_id])
		var r_jewel := Color("#98aabd") if locked else Color(RIVER_JEWEL[chart_id])
		var river_pts: PackedVector2Array = PackedVector2Array()
		for k in range(25):
			var u: float = float(k) / 24.0
			var rx: float = r_x + r_b * (1.0 - u) + sin(u * TAU) * (36.0 if chart_id % 2 == 1 else -34.0)
			var ry: float = lerpf(85.0, 378.0, u)
			river_pts.append(map_pt.call(Vector2(rx, ry)))
		draw_polyline(river_pts, c_hi * Color(1, 1, 1, 0.45), 34.0 * unit, true)
		draw_polyline(river_pts, r_water, 26.0 * unit, true)
		draw_polyline(river_pts, r_jewel * Color(1, 1, 1, 0.78), 16.0 * unit, true)
		# A spring at the head of the stream and whitewater at the cliff.
		var spring := river_pts[0]
		_draw_ellipse(spring, 32 * unit, 18 * unit, Color(c_hi, 0.47))
		_draw_ellipse(spring, 27 * unit, 14 * unit, r_water)
		_draw_ellipse(spring, 19 * unit, 9 * unit, r_jewel)
		draw_rect(Rect2((spring - Vector2(8, 4) * unit).round(), Vector2(14 * unit, 1)), Color.WHITE)
		var wf_top: Vector2 = map_pt.call(Vector2(r_x, 378.0))
		var wf_poly: PackedVector2Array = PackedVector2Array([
			wf_top + Vector2(-13.0 * unit, 0.0),
			wf_top + Vector2(13.0 * unit, 0.0),
			wf_top + Vector2(16.0 * unit, 92.0 * unit),
			wf_top + Vector2(-16.0 * unit, 92.0 * unit)
		])
		draw_colored_polygon(wf_poly, Color(r_jewel.r, r_jewel.g, r_jewel.b, 0.52))
		for n in 5:
			var fall := fposmod(_clock * 56 + n * 33, 88.0)
			var foam := wf_top + Vector2(-10 + 5 * n, fall) * unit
			draw_rect(Rect2(foam.round(), Vector2(1, 3)), Color("#e6ffff", 0.72))
			var ripple := wf_top + Vector2((n * 21) % 40 - 21, 92 + 3 * n) * unit
			draw_rect(Rect2(ripple.round(), Vector2(3 + n, 1)), Color(r_jewel, 0.62))
		draw_line(wf_top + Vector2(-13.0 * unit, 0.0), wf_top + Vector2(13.0 * unit, 0.0), Color("#f4ffff"), 3.0 * unit)

	# 4. Decorative Stylized Trees & Rocks around the perimeter (clear of the trail & monument)
	var clearing: Vector2 = [Vector2(301, 301), Vector2(248, 157), Vector2(268, 301),
		Vector2(249, 301), Vector2(700, 301), Vector2(735, 115), Vector2(737, 303),
		Vector2(678, 273), Vector2(703, 292), Vector2(690, 296)][chart_id]
	var watch_pt: Vector2 = map_pt.call(LANDMARKS[chart_id])
	for tr in [[126,198,0.88],[222,111,0.75],[320,121,0.72],[420,134,0.76],[562,122,0.58],[697,104,0.80],[810,130,0.86],[907,218,0.74],[192,300,0.68],[668,320,0.82],[586,103,0.66],[635,321,0.44],[416,343,0.51],[245,129,0.76],[329,115,0.50],[880,146,0.64],[580,345,0.81],[377,110,0.61],[725,89,0.68],[186,328,0.86]]:
		var foot := Vector2(float(tr[0]), float(tr[1]))
		if not Geometry2D.is_point_in_polygon(foot, edge):
			continue
		if chart_id in [0, 1, 4, 8] and absf(foot.x - RIVER_X[chart_id]) < 45:
			continue
		var tree_scale := float(tr[2]) * 1.45
		if foot.y >= 280.0 and absf(foot.x - 500.0) < 210.0:
			if chart_id != _zoom_target or zoom_progress <= 0.32:
				continue
			tree_scale *= smoothstep(0.32, 0.62, zoom_progress)
		var canopy := Rect2(foot - Vector2(26, 72) * tree_scale, Vector2(52, 80) * tree_scale)
		if foot.distance_to(LANDMARKS[chart_id]) < 83.0 or canopy.grow(24.0).has_point(clearing):
			continue
		# Leave room above every stop for the cat and below it for the
		# completion mark, even when another level is selected.
		var clear_ok := true
		for pp in path:
			if canopy.intersects(Rect2(pp - Vector2(62, 144), Vector2(124, 198))):
				clear_ok = false
				break
		if clear_ok:
			_draw_stylized_tree(map_pt.call(foot), tree_scale * unit, 0 if locked else chart_id, c_top, c_leaf, c_dark)

	var base := chart_id * GameData.PER_ISLAND
	var at := _port(chart_id)
	var focused := chart_id == island_id or chart_id == hover_island
	var local := chart_id == _zoom_target and zoom_progress > 0.0
	if locked:
		var bounce := 3.0 * sin(_locked_pulse * PI) if chart_id == island_id else 0.0
		_draw_distant(chart_id, at - Vector2(0, 5) * k_ui, k_ui)
		var c := at + Vector2(0, 7 * k_ui - bounce)
		var ink := Color("#ffdf92") if focused else Color("#dce6f3")
		_draw_rounded_box(c, 42, 20, Color("#172745"), ink if focused else Color.TRANSPARENT, 1)
		_draw_badge(c - Vector2(10, 0), 1, true)
		draw_string(_font_bold, c + Vector2(0, 4), str(GameData.lights_required(chart_id)), HORIZONTAL_ALIGNMENT_CENTER, 18, 12, ink)
		return
	# Landmarks stay visible through the whole trip. The five lamps in the
	# overview move apart and become the five numbered stones in close-up.
	var detail := smoothstep(0.0, 0.84, zoom_progress) if local else 0.0
	var marker := (at + Vector2(-3, 3)).lerp(watch_pt, detail)
	var landmark_scale := lerpf(1.83, 1.05, detail)
	_draw_monument(chart_id, marker, unit * landmark_scale, false)
	var companion := (at + Vector2(30, -3) * k_ui).lerp(map_pt.call(clearing), detail)
	_draw_resident(chart_id, companion, roundf(1.0 + detail * 2.0), GameData.island_cleared_count(chart_id) > 0, _complete[chart_id] and detail > 0.95)
	if not local or zoom_progress < 0.32:
		for j in GameData.PER_ISLAND:
			var point := at + Vector2(j * 12 - 24, 11) * k_ui
			if local:
				point = point.lerp(_stop(base + j, unit), smoothstep(0.0, 0.32, zoom_progress))
			if GameData.is_cleared(base + j):
				_draw_badge(point, 1, false)
			else:
				_draw_rounded_box(point, 6, 6, Color("#263954"), c_hi, 1)
		return

	for j in range(path.size() - 1):
		var a := _stop(base + j, _unit())
		var b := _stop(base + j + 1, _unit())
		var diff: Vector2 = b - a
		var cleared_seg: bool = GameData.is_cleared(base + j) and GameData.is_cleared(base + j + 1)
		var seg_pts: PackedVector2Array = PackedVector2Array()
		for k in range(17):
			var f: float = float(k) / 16.0
			seg_pts.append(_trail_point(a, b, j, f))
		draw_polyline(seg_pts, Color(0.06, 0.16, 0.25, 0.34), 15.0 * unit, true)
		draw_polyline(seg_pts, Color("#57cbb9b5") if cleared_seg else (Color("#fff5c86e")), 9.5 * unit, true)
		var dot_count: int = maxi(3, int(round(diff.length() / (20.0 * unit))))
		for k in range(1, dot_count):
			var f2: float = float(k) / float(dot_count)
			var dp := _trail_point(a, b, j, f2)
			var glint := 0.0
			if _from == base + j and _to == _from + 1:
				var behind := smoothstep(0.0, 1.0, _fraction) - f2
				glint = smoothstep(-0.08, 0.12, behind) * (1.0 - smoothstep(0.68, 1.0, _fraction))
			var ink := Color("#b8fff3") if cleared_seg else Color("#fffcdb")
			draw_circle(dp, (4.4 if cleared_seg else 3.2 + 1.5 * glint) * unit, ink.lerp(Color("#ffe175"), glint))

	# 8. Numbered stepping stones and the cat marker.
	for j in path.size():
		var lvl_i: int = base + j
		var pos := _stop(lvl_i, _unit())
		var selected := _selection(lvl_i)
		var is_hov: bool = (lvl_i == hover_stage)
		var is_clr: bool = GameData.is_cleared(lvl_i)

		var sc := lerpf(1.07 if is_hov else 1.0, 1.12, selected)
		var r: float = node_r * sc * lerpf(0.24, 1.0, smoothstep(0.32, 0.56, zoom_progress))
		_draw_rounded_box(pos + Vector2(0, 2.0 * sc * k_ui), r * 1.92, r * 1.92, Color("#182545"), Color.TRANSPARENT, 0.0)
		var fill_c := (Color("#5ee3c9") if is_clr else Color("#2f3c66")).lerp(Color("#ffdc79"), selected)
		var rim_c := (Color("#98fff2") if is_clr else Color("#d8e6ff")).lerp(Color("#fffad0"), selected)
		if _first_arrival and lvl_i == 0 and _from < 0 and not GameData.prefs["reduced"]:
			# Keep the kitten, number and hit area fixed. Only the light moves.
			var pulse := 0.5 + 0.5 * sin(_clock * 2.8)
			fill_c = fill_c.lerp(Color("#fff2b4"), pulse)
			for side: int in [-1, 1]:
				var tip := (pos + Vector2(side * (r + 3 + pulse * 2), 0)).round()
				var shine := Color("#fff8c4", 0.42 + 0.58 * pulse)
				draw_rect(Rect2(tip - Vector2(1, 0), Vector2(3, 1)), shine)
				draw_rect(Rect2(tip - Vector2(0, 1), Vector2(1, 3)), shine)
		var gated := not GameData.is_level_unlocked(lvl_i)
		if gated:
			fill_c = Color("#414f65")
			rim_c = Color("#f3f6ff") if selected > 0.45 or is_hov else Color("#96a3b4")
		_draw_rounded_box(pos, r * 1.92, r * 1.92, fill_c, rim_c, maxf(1.0, k_ui))

		if r < 8:
			continue
		# Only rasterise the native pixel face at integer multiples.
		var num_str: String = "%02d" % (lvl_i + 1)
		var txt_col := Color("#182a47") if (selected > 0.45 or is_clr) else Color.WHITE
		if gated:
			txt_col = Color("#d8dfe9")
		var fsize: int = 24 if r >= 18.0 else 12
		var tw: float = _font_bold.get_string_size(num_str, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
		draw_string(_font_bold, (pos + Vector2(-tw * 0.5, fsize * 0.36)).round(), num_str, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, txt_col)

		if is_clr or gated:
			var bounce := 3.0 * sin(_locked_pulse * PI) if gated else 0.0
			_draw_badge(pos + Vector2(r * 0.90, r * 0.87 - bounce), maxi(1, roundi(r / 16.0)), gated)


func _marker_level() -> int:
	return _zoom_level if zoom_progress >= 0.5 else selected_level


func _selection(idx: int) -> float:
	if _from != _to:
		if idx == _from:
			return 1.0 - smoothstep(0.0, 0.38, _fraction)
		if idx == _to:
			return smoothstep(0.60, 0.95, _fraction)
	return 1.0 if idx == _marker_level() else 0.0


# The kitten and the dotted path share one curve, including mirrored islands.
func _trail_point(a: Vector2, b: Vector2, segment: int, t: float) -> Vector2:
	var bend := -0.11 if segment % 2 == 1 else 0.11
	return a.lerp(b, t) + Vector2(b.y - a.y, a.x - b.x) * bend * sin(PI * t)


func _perch(idx: int, unit: float) -> Vector2:
	var port := _port(GameData.island_for(idx)) + Vector2(-28, 12) * _ui()
	var progress := zoom_progress if GameData.island_for(idx) == _zoom_target else 0.0
	return port.lerp(_stop(idx, unit), smoothstep(0.0, 0.64, progress))


func _draw_walker(radius: float, unit: float) -> void:
	var start := _perch(_from if _from >= 0 else _marker_level(), unit)
	var end := _perch(_to if _to >= 0 else _marker_level(), unit)
	var travel := smoothstep(0.0, 1.0, _fraction)
	var pos := start.lerp(end, travel)
	var lift := 0.0
	var r := radius * 1.12
	var perch := r * lerpf(0.92, 1.03, zoom_progress)
	if _from >= 0:
		if _to == _from:
			# A final little bounce in place instead of wrapping to level 1.
			lift = 23.0 * unit * sin(PI * travel)
		elif GameData.island_for(_from) == GameData.island_for(_to):
			pos = _trail_point(start, end, _from % GameData.PER_ISLAND, travel)
			perch *= smoothstep(0.13, 0.5, absf(travel - 0.5))
			lift = 12.0 * unit * absf(sin(3.0 * PI * travel))
		else:
			var leg := travel * (_voyage.size() - 1)
			var i := mini(floori(leg), _voyage.size() - 2)
			pos = _channel_point(_voyage[i], _voyage[i + 1], leg - i)
			pos += (start - _port(_voyage[0])) * (1.0 - smoothstep(0.0, 0.38, travel))
			pos += (end - _port(_voyage[-1])) * smoothstep(0.62, 1.0, travel)
			lift = 52.0 * unit * sin(PI * travel)
	_draw_kitten(pos - Vector2(0, perch), r * lerpf(2.25, 1.90, zoom_progress), lift)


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
	var r: float = minf(10.0, minf(w, h) * 0.25)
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
		draw_polyline(loop, border, bw, true)


func _draw_star(center: Vector2, rad: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for i in range(10):
		var a: float = float(i) * TAU / 10.0 - PI * 0.5
		var rr: float = rad if i % 2 == 0 else rad * 0.48
		pts.append(center + Vector2(cos(a) * rr, sin(a) * rr))
	draw_colored_polygon(pts, col)


func _draw_mini_islet(pos: Vector2, r: float, top_c: Color, cliff_c: Color, dark_c: Color, leaf_c: Color) -> void:
	var deck: PackedVector2Array = PackedVector2Array([
		pos + Vector2(r, 0), pos + Vector2(r * 0.47, r * 0.52), pos + Vector2(-r * 0.48, r * 0.50),
		pos + Vector2(-r, 0), pos + Vector2(-r * 0.47, -r * 0.46), pos + Vector2(r * 0.49, -r * 0.46)
	])
	var base: PackedVector2Array = PackedVector2Array([
		pos + Vector2(-r, 0), pos + Vector2(-r * 0.48, r * 0.50), pos + Vector2(r * 0.47, r * 0.52),
		pos + Vector2(r, 0), pos + Vector2(r * 0.65, r * 1.15), pos + Vector2(-r * 0.65, r * 1.12)
	])
	draw_colored_polygon(base, cliff_c.lerp(dark_c, 0.35))
	draw_colored_polygon(deck, top_c)
	if r > 18.0:
		draw_colored_polygon(PackedVector2Array([pos + Vector2(-r * 0.35, -r * 0.1), pos + Vector2(0, -r * 0.95), pos + Vector2(r * 0.35, -r * 0.1)]), leaf_c)


func _draw_stylized_tree(pos: Vector2, s: float, id: int, top_c: Color, leaf_c: Color, dark_c: Color) -> void:
	_draw_ellipse(pos + Vector2(4 * s, 0), 18 * s, 7 * s, Color(0.07, 0.14, 0.25, 0.28))
	draw_line(pos, pos + Vector2(0, -28 * s), Color("#443855"), maxf(2.0, 6.0 * s))
	if id == 8:
		# Volcanic basalt columns
		draw_rect(Rect2(pos.x - 10 * s, pos.y - 36 * s, 20 * s, 36 * s), Color("#6e3545"), true)
		draw_rect(Rect2(pos.x - 10 * s, pos.y - 40 * s, 20 * s, 6 * s), Color("#ffbe6b"), true)
	elif id == 3 or id == 5:
		var c1: Color = Color("#ffc146") if id == 3 else Color("#ffb5d6")
		var c2: Color = Color("#ffde75") if id == 3 else Color("#ffdcf0")
		draw_circle(pos + Vector2(-10 * s, -32 * s), 16 * s, c1)
		draw_circle(pos + Vector2(12 * s, -30 * s), 14 * s, c1)
		draw_circle(pos + Vector2(1 * s, -44 * s), 17 * s, c2)
	else:
		for tier in range(3):
			var ty: float = -12.0 * s - float(tier) * 15.0 * s
			var rr: float = (21.0 - float(tier) * 4.0) * s
			var tip_y: float = ty - 30.0 * s
			draw_colored_polygon(PackedVector2Array([pos + Vector2(-rr, ty), pos + Vector2(0, tip_y), pos + Vector2(0, ty + 6 * s)]), leaf_c.lerp(top_c, float(tier) * 0.2))
			draw_colored_polygon(PackedVector2Array([pos + Vector2(rr, ty), pos + Vector2(0, tip_y), pos + Vector2(0, ty + 6 * s)]), leaf_c.lerp(dark_c, 0.35))
			if id == 4 or id == 6 or id == 9:
				draw_colored_polygon(PackedVector2Array([pos + Vector2(-rr * 0.65, ty - 8 * s), pos + Vector2(0, tip_y), pos + Vector2(rr * 0.65, ty - 8 * s)]), Color("#e2f9ff"))


func _draw_prism(origin: Vector2, s: float, x: float, y: float, w: float, h: float, d: float, col_l: Color, col_r: Color, cap: Color) -> void:
	var P := func(px: float, py: float) -> Vector2: return origin + Vector2(px, py) * s
	draw_colored_polygon(PackedVector2Array([P.call(x - w, y - h), P.call(x, y - h + d), P.call(x, y + d), P.call(x - w, y)]), col_l)
	draw_colored_polygon(PackedVector2Array([P.call(x + w, y - h), P.call(x, y - h + d), P.call(x, y + d), P.call(x + w, y)]), col_r)
	draw_colored_polygon(PackedVector2Array([P.call(x - w, y - h), P.call(x, y - h - d), P.call(x + w, y - h), P.call(x, y - h + d)]), cap)


func _draw_monument(id: int, origin: Vector2, s: float, small: bool) -> void:
	var P := func(px: float, py: float) -> Vector2: return origin + Vector2(px, py) * s
	var gold: Color = Color("#ffce68")
	var cream: Color = Color("#fff2ca")
	var ink_c: Color = Color("#323361")
	_draw_ellipse(P.call(6, 4), 52 * s, 14 * s, Color(0.07, 0.14, 0.31, 0.28))

	match id:
		0: # 晴潮岛 Lighthouse
			_draw_prism(origin, s, 0, -2, 34, 9, 13, Color("#cadbdf"), Color("#7795ae"), Color("#fff5df"))
			for j in range(4):
				var y: float = -9.0 - float(j) * 18.0
				var red_band: bool = (j % 2 == 1)
				_draw_prism(origin, s, 0, y, 22.0 - float(j) * 1.6, 20.0, 8.0, Color("#ff8661") if red_band else Color("#fff3d7"), Color("#cd4f54") if red_band else Color("#a0b8ca"), Color("#ffda98"))
			_draw_prism(origin, s, 0, -82, 18, 22, 7, Color("#fff9b4"), Color("#ffd166"), cream)
			draw_colored_polygon(PackedVector2Array([P.call(-26, -104), P.call(0, -130), P.call(0, -96)]), Color("#ff8c5b"))
			draw_colored_polygon(PackedVector2Array([P.call(0, -130), P.call(26, -104), P.call(0, -96)]), Color("#c1464f"))
			if not small:
				draw_circle(P.call(-4, -94), 38 * s, Color(1.0, 0.92, 0.52, 0.28))
		1: # 暮照岭 Stepped Obelisks + Jewel
			for cfg in [[-26.0, 0.0, 16.0, 34.0], [0.0, -6.0, 21.0, 48.0], [26.0, 0.0, 16.0, 64.0]]:
				_draw_prism(origin, s, cfg[0], cfg[1], cfg[2], cfg[3], cfg[2] * 0.38, Color("#cadbdf"), Color("#7795ae"), Color("#fff5df"))
			var bob: float = sin(_clock * 1.7) * 3.0 if not small else 0.0
			draw_colored_polygon(PackedVector2Array([P.call(26, -118 + bob), P.call(42, -96 + bob), P.call(26, -74 + bob), P.call(10, -96 + bob)]), Color("#6df0da"))
		2: # 星洄湾 Portal Arch
			_draw_prism(origin, s, 0, -1, 48, 8, 16, Color("#cadbdf"), Color("#7795ae"), Color("#fff5df"))
			draw_circle(P.call(0, -56), 40 * s, Color("#553d9b"))
			draw_arc(P.call(0, -56), 40 * s, 0.0, TAU, 24, Color("#c6b5ff"), maxf(2.0, 6.0 * s))
			draw_circle(P.call(0, -56), 14 * s, Color("#fffbef"))
		3: # 金叶庭 Gilded Pagoda
			_draw_prism(origin, s, 0, 0, 48, 8, 16, Color("#ffda7d"), Color("#ce813d"), Color("#fff1aa"))
			for x_p in [-24.0, 0.0, 24.0]:
				_draw_prism(origin, s, x_p, -12, 6, 40, 3, Color("#b7503c"), Color("#833849"), gold)
			for j in range(2):
				var w_r: float = 56.0 - float(j) * 18.0
				var y_r: float = -52.0 - float(j) * 28.0
				draw_colored_polygon(PackedVector2Array([P.call(-w_r, y_r - 10), P.call(0, y_r - 32), P.call(w_r, y_r - 10), P.call(0, y_r + 8)]), Color("#397773"))
				draw_polyline(PackedVector2Array([P.call(-w_r, y_r - 10), P.call(0, y_r + 8), P.call(w_r, y_r - 10)]), gold, maxf(1.5, 3.5 * s))
		4: # 流云港 Windmill
			_draw_prism(origin, s, 0, -2, 34, 9, 13, Color("#cadbdf"), Color("#7795ae"), Color("#fff5df"))
			for j in range(4):
				_draw_prism(origin, s, 0, -9 - j * 18, 22 - j * 1.5, 20, 8, Color("#fff3d7"), Color("#a0b8ca"), Color("#ffda98"))
			draw_colored_polygon(PackedVector2Array([P.call(-28, -76), P.call(0, -108), P.call(28, -76)]), Color("#25517a"))
			var hub: Vector2 = P.call(-4, -76)
			var rot: float = (_clock * 0.55 if not small else 0.52)
			for b_i in range(4):
				var a: float = rot + float(b_i) * PI * 0.5
				var dir_v: Vector2 = Vector2(cos(a), sin(a))
				var perp: Vector2 = Vector2(-dir_v.y, dir_v.x)
				draw_line(hub, hub + dir_v * 52.0 * s, ink_c, maxf(1.8, 3.5 * s))
				draw_colored_polygon(PackedVector2Array([
					hub + dir_v * 18.0 * s, hub + dir_v * 50.0 * s,
					hub + dir_v * 50.0 * s + perp * 14.0 * s, hub + dir_v * 18.0 * s + perp * 14.0 * s
				]), Color("#fff8d9"))
			draw_circle(hub, 6.0 * s, gold)
		5: # 镜花洲 Mirror Lozenge
			_draw_prism(origin, s, 0, -1, 48, 8, 16, Color("#cadbdf"), Color("#7795ae"), Color("#fff5df"))
			draw_colored_polygon(PackedVector2Array([P.call(0, -108), P.call(40, -64), P.call(-40, -64)]), Color("#bc84fc"))
			draw_colored_polygon(PackedVector2Array([P.call(-40, -64), P.call(40, -64), P.call(0, -20)]), Color("#5cffe6"))
			draw_polyline(PackedVector2Array([P.call(0, -108), P.call(40, -64), P.call(0, -20), P.call(-40, -64), P.call(0, -108)]), cream, maxf(1.5, 3.5 * s))
		6: # 极光礁 Aurora Crystal Spires
			for cfg in [[-30.0, -22.0, 0.9], [6.0, -52.0, 1.45], [34.0, -16.0, 0.72]]:
				var cx: float = cfg[0]
				var cy: float = cfg[1]
				var ks: float = cfg[2]
				draw_colored_polygon(PackedVector2Array([P.call(cx, cy - 38 * ks), P.call(cx + 18 * ks, cy), P.call(cx, cy + 26 * ks), P.call(cx - 18 * ks, cy)]), Color("#85ffdc"))
		7: # 星落海 Star Orrery
			_draw_prism(origin, s, 0, 0, 46, 10, 14, Color("#cadbdf"), Color("#7795ae"), Color("#fff5df"))
			var oc: Vector2 = P.call(0, -72)
			draw_arc(oc, 44 * s, 0.0, TAU, 24, gold, maxf(1.5, 2.5 * s))
			draw_colored_polygon(PackedVector2Array([oc + Vector2(0, -28 * s), oc + Vector2(18 * s, 0), oc + Vector2(0, 28 * s), oc + Vector2(-18 * s, 0)]), Color("#74ffeb"))
		8: # 烬石岛 Ember Volcano
			draw_colored_polygon(PackedVector2Array([P.call(-52, -12), P.call(-22, -82), P.call(24, -80), P.call(52, -12), P.call(0, 4)]), Color("#412b49"))
			draw_colored_polygon(PackedVector2Array([P.call(-22, -82), P.call(0, -90), P.call(24, -80), P.call(2, -72)]), Color("#ff8a38"))
			draw_polyline(PackedVector2Array([P.call(-4, -76), P.call(-10, -52), P.call(0, -40), P.call(-4, -12)]), Color("#ffbb54"), maxf(2.0, 5.0 * s))
		9: # 霜镜岛 Faceted Ice Vault
			_draw_prism(origin, s, 0, -4, 48, 9, 14, Color("#52acd9"), Color("#34529b"), Color("#edfeff"))
			draw_colored_polygon(PackedVector2Array([P.call(-42, -8), P.call(-38, -74), P.call(0, -104), P.call(40, -74), P.call(44, -8), P.call(22, -4), P.call(20, -58), P.call(0, -74), P.call(-18, -58), P.call(-20, -4)]), Color("#73c5f0"))
			draw_circle(P.call(0, -42), 20 * s, Color(0.50, 0.98, 1.0, 0.45))
			_draw_star(P.call(0, -42), 16 * s, Color("#ffffff"))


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
