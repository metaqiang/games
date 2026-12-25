class_name IslandLagoon
extends MeshInstance3D

## The orthographic playfield sits on basalt piles in a shallow pool. One
## continuous distance field avoids seams between adjacent submerged stones.
const WATERLINE := -0.39
const DENSITY := 20
const BORDER := 2
const SURFACE := preload("res://shaders/lagoon.gdshader")
var _water := ShaderMaterial.new()
var _time := 0.0
var _direction := Vector2.ZERO
var _field: Image
var _span := Vector2.ZERO
static var _stamp := PackedByteArray()


func _ready() -> void:
	var pool := PlaneMesh.new()
	pool.size = Vector2(64, 64)
	mesh = pool
	position.y = WATERLINE
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_water.shader = SURFACE
	_water.render_priority = -100
	material_override = _water
	set_light(0.0)


# Bake the rounded footprint once. Stamp it into a small R8 mask at level
# load instead of searching all the cells for every fragment every frame.
static func _make_stamp() -> void:
	var side := DENSITY * (2 * BORDER + 1)
	_stamp.resize(side * side)
	for y in side:
		for x in side:
			var q := ((Vector2(x, y) + Vector2(0.5, 0.5)) / DENSITY - Vector2.ONE * 2.5).abs()
			var d := (q - Vector2.ONE * 0.39).max(Vector2.ZERO).length() - 0.085
			_stamp[y * side + x] = clampi(roundi(255.0 * (d + 0.08) / 1.70), 0, 255)


func configure(room: Dictionary, island: int) -> void:
	if _stamp.is_empty():
		_make_stamp()
	var w := int(room["w"])
	var h := int(room["h"])
	var size_px := Vector2i(w + 2 * BORDER, h + 2 * BORDER) * DENSITY
	var pixels := PackedByteArray()
	pixels.resize(size_px.x * size_px.y)
	pixels.fill(255)
	var side := DENSITY * (2 * BORDER + 1)
	for i in range(w * h):
		if room["c"][i] == -2:
			continue
		var offset := (floori(float(i) / w) * size_px.x + i % w) * DENSITY
		for y in side:
			var row := offset + y * size_px.x
			var src := y * side
			for x in side:
				if pixels[row + x] > _stamp[src + x]:
					pixels[row + x] = _stamp[src + x]
	_field = Image.create_from_data(size_px.x, size_px.y, false, Image.FORMAT_R8, pixels)
	_span = Vector2(size_px) / DENSITY
	_water.set_shader_parameter("shore", ImageTexture.create_from_image(_field))
	_water.set_shader_parameter("span", _span)
	var pal: Array = GameData.get_island(island)["grotto"]
	_water.set_shader_parameter("deep", Color("#0b172c").lerp(Color(pal[0]), 0.5))
	_water.set_shader_parameter("shallows", Color("#225372").lerp(Color(pal[2]), 0.24))
	_water.set_shader_parameter("crest", Color("#84c9da").lerp(Color(pal[3]), 0.38))
	visible = true


# The pool belongs to the exterior. Its opening travels with the shoreline
# and reveals the existing cave under the inner room, without a scene fade.
func set_aperture(anchor: Vector3, extent: float) -> void:
	if extent == scale.x and is_equal_approx(extent, 1.0):
		return
	scale = Vector3(extent, 1.0, extent)
	position = Vector3(anchor.x * (1.0 - extent), WATERLINE, anchor.z * (1.0 - extent))
	_water.set_shader_parameter("opening", Vector3(anchor.x, anchor.z, (extent - 1.0) / extent))


func set_light(turn: float) -> void:
	var angle := -turn * PI * 0.5
	var direction := Vector2(sin(angle), cos(angle))
	if not _direction.is_equal_approx(direction):
		_direction = direction
		_water.set_shader_parameter("sun_path", direction)


func _process(delta: float) -> void:
	if visible and GameData.prefs["ambient"] and not GameData.prefs["reduced"]:
		_time += delta
		_water.set_shader_parameter("phase", _time)
