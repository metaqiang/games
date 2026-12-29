class_name CavernBackdrop
extends Control

## Each room overlooks one fixed shore. Orbiting the puzzle changes the
## sightline slightly. The light opening stays high above the centre.
const SOURCE_SIZE := Vector2(480, 270)
const LAYOUT: Resource = preload("res://assets/backdrops/layers.tres")
const FOLDER := "res://assets/backdrops/"
const STEP := 1.0 / 30.0

# The atlas stores four settings, each with a distant, middle and near strip.
# The level chooses the setting. Camera turns never change it.
const SKY := 1536
const COAST := 1792
const FRAME := 2048

var _island: int = -1
var _level: int = 0
var _turn: float = 0.0
var _frozen_turn: float = 0.0
var _clock: float = 0.0
var _elapsed: float = 0.0
var _ambient: bool = true
var _reduced: bool = false
var _sheet: Texture2D
var _ring: Texture2D
var _layer: Dictionary
var _regions: Dictionary = {}
var _colors: Dictionary = {}
var _scale: Vector2
var _prefs: Dictionary


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true
	# Lower the distant sky one stop so it reads as night through the piers.
	self_modulate = Color(0.82, 0.87, 1.0)
	var fog := ShaderMaterial.new()
	fog.shader = preload("res://shaders/distant_coast.gdshader")
	material = fog
	var data := get_node_or_null("/root/GameData")
	if data != null:
		_prefs = data.get("prefs")
	if _island < 0:
		apply_island(0, 0)
	_process(0.0)


func apply_island(id: int, level: int) -> void:
	_level = posmod(level, GameData.PER_ISLAND)
	var layers: Array = LAYOUT.get_meta("layers")
	var next_id := int(GameData.get_island(id).previous_id)
	if next_id != _island:
		_island = next_id
		const Grid := preload("res://scripts/world/district_lights.gd")
		var coast := material as ShaderMaterial
		coast.set_shader_parameter("horizon", Grid.SHALLOWS[_island])
		coast.set_shader_parameter("beacon", Grid.BUS[_island])
		_sheet = load(FOLDER + "cave_%02d.png" % _island) as Texture2D
		_ring = load(FOLDER + "ring_%02d.png" % _island) as Texture2D
		_layer = layers[_island]
		_regions.clear()
		_colors.clear()
		for key: String in _layer.boxes:
			var r: Array = _layer.boxes[key]
			_regions[key] = Rect2(r[0], r[1], r[2], r[3])
		for code: String in _layer.pal:
			_colors[code] = Color.from_string(code, Color.WHITE)
	queue_redraw()


func update_turn(steps: float) -> void:
	if steps != _turn:
		_turn = steps
		if _ambient and not _reduced:
			queue_redraw()


func _process(delta: float) -> void:
	var light := bool(_prefs.get("ambient", true))
	var quiet := bool(_prefs.get("reduced", false))
	if quiet and not _reduced:
		_frozen_turn = _turn
	if light != _ambient or quiet != _reduced:
		_ambient = light
		_reduced = quiet
		queue_redraw()
	if not _ambient or _reduced:
		return
	_clock += delta
	_elapsed += delta
	if _elapsed >= STEP:
		_elapsed = fmod(_elapsed, STEP)
		queue_redraw()


func _pose(x: float = 0.0, y: float = 0.0, sx: float = 1.0, sy: float = 1.0) -> void:
	draw_set_transform(_scale * Vector2(x, y), 0.0, _scale * Vector2(sx, sy))


func _piece(key: String, at: Vector2 = Vector2.ZERO, alpha: float = 1.0, zoom: float = 1.0) -> void:
	var r: Rect2 = _regions[key]
	var dest := Rect2(at, r.size * zoom)
	draw_texture_rect_region(_sheet, dest, r, Color(1, 1, 1, alpha))


func _panorama(row: int, circumference: int, start: float, opacity: float = 1.0) -> void:
	# An extra pixel on the trailing edge permits fractional screen motion
	# while keeping the source texels and the join exactly aligned.
	var whole := floori(start)
	var first_x := posmod(whole, circumference)
	var first := mini(481, circumference - first_x)
	var offset := whole - start
	var tint := Color(1, 1, 1, opacity)
	var src := Rect2(first_x, row * 270, first, 270)
	draw_texture_rect_region(_ring, Rect2(offset, 0, first, 270), src, tint)
	if first < 481:
		src = Rect2(0, row * 270, 481 - first, 270)
		draw_texture_rect_region(_ring, Rect2(first + offset, 0, 481 - first, 270), src, tint)


func _light_at(x: float, y: float, key: String, radius: float, t: float) -> void:
	if x < -radius or x > 480.0 + radius:
		return
	var r := radius * (1.0 + 0.11 * sin(t * 1.05 + y * 0.4))
	_piece(key, Vector2(x - r, y - r), 0.37, r / 32.0)


func _draw() -> void:
	if _sheet == null or size.x <= 0 or size.y <= 0:
		return
	_scale = size / SOURCE_SIZE
	_pose()
	if _ambient and _ring != null:
		_draw_coast()
	else:
		_piece("quiet")
	_pose()
	# Narrow stepped fades protect text contrast without dimming the board.
	for j: int in range(20):
		var a := 1.0 - float(j) / 20.0
		draw_rect(Rect2(0, j, 480, 1), Color(0.019, 0.05, 0.06, a * 0.86))
		draw_rect(Rect2(0, 269 - j, 480, 1), Color(0.018, 0.039, 0.043, a * 0.81))


func _draw_coast() -> void:
	var t := _clock + float(_level) * 1.43
	var side := 1.0 if _level % 2 == 0 else -1.0
	var origin := 0.0 if side > 0 else 480.0
	var direction := float(_level >> 1) * 0.25
	var angle := fposmod(_frozen_turn if _reduced else _turn, 4.0) * PI * 0.5
	# Orthographic orbit around the centre. A full turn retraces each layer
	# and opposite views retain their landmarks. No accumulated pan or zoom.
	var lateral := sin(angle) * side
	var depth := (1.0 - cos(angle)) * 0.5
	var sky := direction * SKY + lateral * 1.65
	var coast := direction * COAST + lateral * 3.6
	var frame := direction * FRAME + lateral * 6.4
	_pose(origin, 0.0, side)
	_panorama(0, SKY, sky)
	_piece("quiet", Vector2.ZERO, 0.28)
	for j: int in range(4):
		var key := "band" + str(j)
		if not _regions.has(key):
			break
		var phase := t * (0.12 + j * 0.026) + j * 3
		var x := -float(_layer.bleed) + 5.0 * sin(phase) - 1.4 * lateral
		_piece(key, Vector2(x, 2.0 * cos(phase)), 0.39 + 0.08 * cos(phase * 2))
	_water(t, sky)
	_pose(origin, -depth, side)
	_panorama(1, COAST, coast, 0.78)
	_shore_lights(t, coast)
	_pose()
	_skylight(t, sin(angle), depth)
	_pose(origin, -1.5 * depth, side, 1.0 + depth * 0.011)
	_panorama(2, FRAME, frame, 0.90)
	for bank: Dictionary in _layer.sides:
		for glow: Array in bank.flora:
			var x := float(glow[0]) if bank.side > 0 else 480.0 - float(glow[0])
			x = wrapf(x - frame, -48.0, FRAME - 48.0)
			_light_at(x, glow[1], glow[3], glow[2], t)
	for i: int in range(3):
		var x := wrapf(523.0 + 16.0 * i - frame, -48.0, FRAME - 48.0)
		_light_at(x, 111.0 + i * 18.0, _layer.pal[4], 9.0, t + i)
	_pose(origin, 0, side)
	_draw_motes(t, coast)


func _skylight(t: float, lateral: float, depth: float) -> void:
	# Soft nested cones fade before the water line. All four directions
	# share the same overhead source, independently of shoreline mirroring.
	var lamp: Color = _colors[_layer.pal[3]].lerp(Color("#c9eaff"), 0.55)
	var centre := 240.0 + 1.5 * lateral
	var strength := 0.96 + 0.06 * cos(0.52 * t) - 0.07 * depth
	_piece(_layer.pal[3], Vector2(centre - 106.0, -102.0), 0.18 * strength, 3.3125)
	for i: int in range(3):
		var phase := t * (0.27 + 0.04 * i) + i * 3.9
		var root_x := centre + (i - 1) * 21.0
		var base := root_x + (i - 1) * 36.0 + 2.8 * sin(phase) + lateral * 5.0
		var reach := 161.0 - absf(i - 1) * 29.0
		var width := 26.0 if i == 1 else 10.0
		var alpha := strength * (0.044 + 0.009 * sin(phase))
		for j: int in range(3):
			var spread := width * (1.0 + 0.56 * j)
			var points := PackedVector2Array([Vector2(root_x, -18.0),
				Vector2(base - spread, reach), Vector2(base + spread, reach)])
			var fade := Color(lamp, 0.0)
			draw_polygon(points, PackedColorArray([Color(lamp, alpha / (1.0 + j)), fade, fade]))


func _water(t: float, sky: float) -> void:
	var lamp: Color = _colors[_layer.pal[3]]
	for j: int in range(4):
		for line: Array in _layer.mirrors:
			var world := float(line[0]) * 0.8 + j * 384.0
			var x := wrapf(world - sky, -16.0, SKY - 16.0)
			if x > 486:
				continue
			var p := Vector2(x + 1.7 * sin(t * 0.45 + world), line[1])
			draw_rect(Rect2(p.round(), Vector2(line[2], 1)), Color(lamp, 0.13 + 0.09 * sin(t * 1.3 + world + p.y)))


func _shore_lights(t: float, coast: float) -> void:
	var bank: Dictionary = _layer.sides[1]
	for light: Array in bank.lamps:
		var x := wrapf(522.0 - float(light[0]) - coast, -48.0, COAST - 48.0)
		_light_at(x, light[1], light[3], light[2], t)
	for x: float in [534.0, 857.0]:
		_light_at(wrapf(x - coast, -48.0, COAST - 48.0), 122.0, _layer.pal[4], 10.0, t)
	var falls: Array = _layer.sides[0].falls
	if not falls.is_empty():
		var head: Array = falls[0]
		_waterfall(head[0] - 42.0, head[1], head[2], t, coast)
	for x: float in [1273.0, 1285.0, 1291.0]:
		_waterfall(x, 155.0, 4, t, coast)


func _waterfall(world: float, y: float, width: int, t: float, coast: float) -> void:
	var x := wrapf(world - coast, -48.0, COAST - 48.0)
	if x < -width or x > 480:
		return
	var lamp: Color = _colors[_layer.pal[3]]
	for j: int in range(8):
		var progress := fposmod(float(j) * 0.136 + t * 0.43 + world, 1.0)
		var p := Vector2(x + (j * 7) % width, lerpf(y, float(_layer.floor) - 8.0, progress))
		draw_rect(Rect2(p.round(), Vector2(1, 2 + j % 6)), Color(lamp, 0.24))


func _draw_motes(t: float, coast: float) -> void:
	var snow := _regions.has("band0")
	for j: int in range(4):
		for mote: Array in _layer.droplets:
			var phase := float(mote[2]) + j * 1.73
			var world := float(mote[0]) * (448.0 / 480.0) + j * 448.0
			var x := wrapf(world - coast, -24.0, COAST - 24.0)
			if x > 494:
				continue
			var alpha: float
			var p := Vector2(x, mote[1])
			if snow:
				var f := fposmod(t * (0.061 + 0.016 * cos(phase)) + phase, 1.0)
				p.x += 6 * sin(t * 0.43 + phase)
				p.y = 270 * (0.12 + f * 0.68)
				alpha = (0.34 + 0.22 * sin(phase * 2 + t)) * sin(PI * f)
			else:
				var a := phase + t * 0.67
				p.x += 3 * sin(a)
				p.y += 5 * cos(a + phase)
				alpha = 0.27 + 0.20 * sin(phase * 6 + t * 1.1)
			draw_rect(Rect2(p.round(), Vector2.ONE), Color(_colors[mote[3]], alpha))
			if float(mote[2]) < 1.5:
				_piece(mote[3], p - Vector2(5, 5), alpha, 10.0 / 64.0)
