extends "res://scripts/world/harbor_masonry.gd"

## A service lift under the lid. The brass rail, winding drive and power
## strips sit on the same painted steel as the surrounding district.
const Grid := preload("res://scripts/world/district_lights.gd")
const FINISH := preload("res://shaders/moon_casket.gdshader")
var _base: Color
var _steel: Color
var _lip: Color
const BRONZE := Color("#875032")
const BRASS := Color("#d0924e")
const GOLD := Color("#ffe3a1")
var _lamp_ink: Color
const SIDES := [-1.0, 1.0]
# The fourth vertex channel identifies the finish in moon_casket.gdshader.
const LINER := 0.12
const PANEL := 0.24
const METAL := 0.4

var _lining: Color
var _enamel: Color
var _radius: float
var _axles := PackedVector2Array()


func build(room: Dictionary, theme: Dictionary, stop: int) -> ArrayMesh:
	var half := Vector2(room.w, room.h) * 0.5
	_radius = (half + Vector2.ONE * CourtyardFrame.WALL).length() + 0.12
	var district := int(theme.previous_id)
	_base = Grid.DEEP[district]
	_steel = Grid.STONE[district].lerp(_base, 0.29)
	_lip = Grid.STONE[district]
	_lining = _base.lerp(Grid.SHALLOWS[district], 0.46)
	_enamel = Grid.BUS[district]
	_lamp_ink = Grid.RELAY[district].lerp(Color("#fff0c2"), 0.25)
	_backing()
	var span := 2.0 * (_radius + 1.88)
	block(0, 0, -1.22, span, span, 0.42, _lining, LINER)
	_dial(stop)
	for d in 4:
		axes = Basis(Vector3.UP, d * PI * 0.5)
		origin = axes.z * _radius
		_wall(d)
		if d % 2:
			var offset := 0.55 * sin(float(stop + 2 * d))
			# The winding drive sits in a recessed steel inspection panel,
			# lined up with the running lights on the larger harbour piers.
			block(offset - 0.35, 0.94, -0.796, 2.34, 1.39, 0.036, _base, PANEL)
			block(offset - 0.35, 0.94, -0.76, 2.24, 1.28, 0.032, _steel.darkened(0.25), PANEL)
			block(offset - 0.77, 0.35, -0.723, 1.24, 0.039, 0.014, _enamel, 0.58)
			_wheel(offset, 0.94, 0.62, 16, 0.16 * stop)
			# Half a tooth out of phase so the two combs interleave.
			_wheel(offset - 1.01, 0.94, 0.34, 8, PI / 8.0 - 0.32 * stop)
			_lamp(offset + 1.34, 1.05)
			_crescent(-_radius + 0.20, 0.88)
		elif d == 2:
			for sign_x: float in SIDES:
				_hinge(sign_x * (_radius - 0.78))
		else:
			_clasp()
	var result := finish(Vector2.ONE * _radius, FINISH)
	var metal := result.surface_get_material(0) as ShaderMaterial
	metal.set_shader_parameter("axles", _axles)
	metal.set_shader_parameter("bus", _enamel)
	metal.set_shader_parameter("relay", _lamp_ink)
	result.resource_name = "MoonCasket"
	return result


# Short triangles keep the backing intact across the clip planes when
# the camera pulls out. Only the upper face can ever be seen.
func _backing() -> void:
	const PANELS := 16
	const STRIDE := PANELS + 1
	for z in STRIDE:
		for x in STRIDE:
			var i := _points.size()
			_points.append(Vector3(x * 4.0 - 32.0, -1.19, z * 4.0 - 32.0))
			_normals.append(Vector3.UP)
			_colors.append(Color(_base, PANEL))
			if x < PANELS and z < PANELS:
				_indices.append_array(PackedInt32Array([i, i + 1, i + STRIDE, i + STRIDE, i + 1, i + STRIDE + 1]))


func _dial(stop: int) -> void:
	for i in 64:
		axes = Basis(Vector3.UP, TAU * i / 64.0)
		var major := i % 8 == 0
		var length := 0.17 if major else (0.095 if i % 2 == 0 else 0.05)
		block(0, _radius - length * 0.5, -0.803, 0.046 if major else 0.023, length, 0.016, BRASS, METAL)
		if major:
			block(0, _radius + 0.11, -0.80, 0.14, 0.14, 0.035, BRONZE, METAL)
			block(0, _radius + 0.11, -0.765, 0.084, 0.084, 0.024, _enamel, 0.58)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1769 + stop * 179
	for i in 84:
		axes = Basis(Vector3.UP, rng.randf() * TAU)
		var r := rng.randf_range(_radius + 0.27, _radius + 1.67)
		var size := 0.026 if i % 5 else 0.051
		block(0, r, -0.801, size, size, 0.007, GOLD if i % 3 else _enamel, 0.51)


# Each fascia carries a recessed supply strip and segmented return line.
func _wall(side: int) -> void:
	for i in 3:
		var reach := _radius + 1.65 + i * 0.44
		var length := 2.0 * reach + (0.88 if side % 2 else 0.0)
		var top := -0.40 + i * 0.33
		block(0, reach - _radius + 0.22, -1.2, length, 0.44, top + 1.2, _steel.darkened(0.08 * i), PANEL)
		block(0, reach - _radius + 0.04, top, length, 0.078, 0.022, _lip, PANEL)
		block(0, reach - _radius + 0.28, top, length, 0.034, 0.012, BRASS, METAL)
		if i == 0:
			# Keep the door axis clear. The side strips continue the external
			# conduits, with inactive gaps at the gear mounts.
			for sign_x: float in SIDES:
				var u := sign_x * reach * 0.54
				block(u, 1.77, top + 0.018, reach * 0.62, 0.092, 0.016, _base)
				block(u, 1.77, top + 0.035, reach * 0.60, 0.044, 0.014, _enamel, 0.58)
				for k in 3:
					block(u + sign_x * (reach * 0.32 + 0.105 * k), 1.77, top + 0.014,
							0.043, 0.11, 0.018, _enamel, 0.58)
	var x := _radius + 2.24
	block(x, 2.24, -0.82, 1.46, 1.46, 1.13, _base, PANEL)
	block(x, 2.24, 0.31, 1.32, 1.32, 0.064, BRONZE, METAL)
	block(x, 2.24, 0.374, 1.11, 1.11, 0.052, _steel, PANEL)
	for sign_x: float in SIDES:
		block(x + sign_x * 0.43, 2.24, 0.426, 0.085, 0.085, 0.026, BRASS, METAL)
	_lamp(x, 2.24, 0.426)


# A pixel crescent let into the lining beside each winding key.
func _crescent(x: float, r: float) -> void:
	var widths := [3, 2, 2, 2, 3, 6, 4]
	var left := [2, 1, 0, 0, 0, 1, 2]
	for i in widths.size():
		var length := 0.065 * float(widths[i])
		var u := x + 0.065 * (float(left[i]) - 4.0) + 0.5 * length
		block(u, r + 0.065 * (3 - i), -0.8, length, 0.065, 0.014, BRASS, METAL)
	block(x + 0.075, r + 0.065, -0.80, 0.072, 0.072, 0.018, GOLD, 0.51)


func _hinge(x: float) -> void:
	block(x, 2.22, -0.55, 1.24, 1.38, 0.85, _base, PANEL)
	block(x, 2.22, 0.30, 1.13, 1.36, 0.08, BRONZE, METAL)
	for sign_x: float in SIDES:
		block(x + sign_x * 0.40, 1.76, 0.38, 0.088, 0.088, 0.034, GOLD, METAL)
	for i in 5:
		var u := x + (i - 2) * 0.25
		block(u, 2.29, 0.37, 0.232, 0.52, 0.25, BRASS if i % 2 else BRONZE, METAL)
		block(u, 2.29, 0.62, 0.232, 0.27, 0.069, BRASS, METAL)


func _clasp() -> void:
	block(0, 2.32, -0.65, 1.72, 1.54, 0.96, _base, PANEL)
	block(0, 2.32, 0.31, 1.52, 1.39, 0.07, BRASS, METAL)
	block(0, 2.32, 0.38, 1.34, 1.21, 0.04, BRONZE, METAL)
	for sign_x: float in SIDES:
		block(sign_x * 0.53, 2.32, 0.42, 0.086, 0.086, 0.048, GOLD, METAL)
	block(0, 2.18, 0.42, 0.35, 0.33, 0.013, _base)
	block(0, 2.50, 0.42, 0.16, 0.32, 0.013, _base)


func _wheel(x: float, r: float, radius: float, teeth: int, turn: float) -> void:
	var wall := axes
	var mount := origin
	origin += axes * Vector3(x, -0.79, r)
	# Reserve four enamel codes for the batched gear teeth and their
	# spokes. The square caps are stationary, like the lid and its lamps.
	var gear_code := 0.62 + 0.04 * _axles.size()
	_axles.append(Vector2(origin.x, origin.z))
	var pitch := TAU / teeth
	var width := radius * pitch
	for i in teeth:
		axes = wall * Basis(Vector3.UP, turn + pitch * i)
		block(0, radius * 0.83, 0, width * 1.03, radius * 0.24, 0.126, _base, gear_code)
		block(0, radius * 0.83, 0.126, width * 1.03, radius * 0.16, 0.03, BRASS, gear_code)
		block(0, radius * 1.00, 0.015, width * 0.48, 0.22 * radius, 0.129, _lip, gear_code)
		if i % 2 == 0:
			block(0, radius * 0.47, 0, 0.14 * radius, radius * 0.62, 0.118, BRONZE, gear_code)
	axes = wall
	var cap := radius * 0.56
	block(0, 0, 0, cap, cap, 0.2, BRASS, METAL)
	block(0, 0, 0.2, cap * 0.69, cap * 0.69, 0.045, _base)
	block(0, 0, 0.245, cap * 0.48, cap * 0.48, 0.03, _enamel, 0.54)
	origin = mount


func _lamp(x: float, r: float, y := -0.8) -> void:
	carving(RELAY_MODEL, Vector3(x, y, r), 0.0, 0.55, _lamp_ink, _enamel)
	glow(x, r, y + 0.32, 0.63, _lamp_ink)
