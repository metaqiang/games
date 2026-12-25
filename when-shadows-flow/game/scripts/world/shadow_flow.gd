class_name ShadowFlow
extends MultiMeshInstance3D

## A short crest travelling along a resolved shadow contact. The board clock
## drives both flight and impact, so there is no particle timer left on undo.
const DEEP := Color("#148abe")
const WATER := Color("#23d4d8")
const SPRAY := Color("#83f9eb")
const FOAM := Color("#ebfffa")
var _count := 0


func _init() -> void:
	name = "ShadowFlow"
	var data := BoxMesh.new().get_mesh_arrays()
	var tones := PackedColorArray()
	for normal: Vector3 in data[Mesh.ARRAY_NORMAL]:
		var value := 1.0 if normal.y > 0.5 else (0.79 if normal.z > 0.5 else 0.59)
		tones.append(Color(value, value, value))
	data[Mesh.ARRAY_COLOR] = tones
	var block := ArrayMesh.new()
	block.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = block
	multimesh.instance_count = 128
	multimesh.visible_instance_count = 0
	multimesh.custom_aabb = AABB(Vector3(-16, -1, -16), Vector3(32, 8, 32))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The water can travel against the light. A portal separates two local jets,
## while overlapping shadows share an actual intermediate landing tile.
static func legs(wave: Dictionary) -> Array[Vector2i]:
	var src := int(wave.from)
	var dst := int(wave.to)
	if wave.get("via") != null:
		var portal: Dictionary = wave.via
		var forward := src == int(portal.source)
		var inlet := int(portal.entrance if forward else portal.exit)
		var outlet := int(portal.exit if forward else portal.entrance)
		return [Vector2i(src, inlet), Vector2i(outlet, dst)]
	if wave.get("meet") != null:
		var joint := int(wave.meet)
		return [Vector2i(src, joint), Vector2i(joint, dst)]
	return [Vector2i(src, dst)]


func sample(tiles: Dictionary, frame: Dictionary, phase: String, t: float, crystal: int, reduced: bool) -> void:
	_count = 0
	if not reduced and phase in ["link", "pulse"] and int(frame.get("layer", -1)) == 0:
		for wave: Dictionary in frame.waves:
			if wave.get("shadow", false):
				_contact(tiles, wave, crystal, t if phase == "link" else 1.0 + t * 0.48)
	multimesh.visible_instance_count = _count


func _contact(tiles: Dictionary, wave: Dictionary, crystal: int, time: float) -> void:
	var path := legs(wave)
	# Keep the last drops on the top of the shrinking ember.
	var quench := clampf((time - 1.0) / 0.48 * 1.35, 0.0, 1.0)
	for n in path.size():
		var pair := path[n]
		var first := n == 0
		var last := n == path.size() - 1
		var a: Vector3 = tiles[pair.x].pos
		var b: Vector3 = tiles[pair.y].pos
		var dir := (b - a).slide(Vector3.UP).normalized()
		if first and pair.x == crystal:
			a += Vector3.UP * 1.01 + dir * 0.23
		else:
			a += Vector3.UP * 0.09
		b += Vector3.UP * (0.07 + 0.92 * (1.0 - quench * quench) if last else 0.09)
		var start := 0.0 if first else 0.48
		var finish := 1.0 if last else 0.48
		var p := (time - start) / (finish - start)
		# When the shadows meet, one leg passes back over the other piece.
		# Bow around its side instead of clipping through it.
		var bend := 0.055
		if (b - a).slide(Vector3.UP).length() > 1.5:
			var mid := (pair.x + pair.y) >> 1
			if mid in [crystal, int(wave.to)]:
				bend = 0.73
			elif tiles.has(mid) and tiles[mid].pos.y > minf(a.y, b.y):
				bend = 0.28
		_crest(a, b, dir, p, bend)
		if not last:
			_splash(b, (time - finish) / 0.23, 0.56 if wave.get("meet") != null else 0.36)
		elif time >= 1.0:
			_splash(b, (time - 1.0) / 0.48, 1.0)
		if not first and wave.get("via") != null:
			_splash(a, (time - start) / 0.20, 0.46)


func _crest(a: Vector3, b: Vector3, dir: Vector3, p: float, bend: float) -> void:
	if p < 0.0 or p > 1.40:
		return
	# Drain the trailing edge into the impact as the ember disappears.
	p += 2.7 * pow(maxf(0.0, p - 1.0), 2.0)
	var side := dir.cross(Vector3.UP)
	var rise := b.y - a.y
	var arch := 0.23 + maxf(rise * 0.52, -rise * 0.26)
	var arc := Vector3.UP * arch + side * bend
	# A thick central current and a broken, lighter lip. Length follows speed
	# so the crest stays continuous as it accelerates down a tall ledge.
	for k in 18:
		var u := p - float(k) * 0.045
		if u < 0.0 or u > 1.0:
			continue
		var taper := (1.0 - 0.045 * k) * smoothstep(0.0, 0.09, u)
		var pos := a.lerp(b, u) + arc * (4.0 * u * (1.0 - u))
		var tangent := b - a + arc * (4.0 - 8.0 * u)
		var basis_local := Basis.looking_at(tangent, Vector3.UP)
		var width := 0.29 * taper
		var length := 0.055 * tangent.length() + 0.064 * taper
		_pixel(pos, Vector3(width, 0.17 * taper, length), WATER if k < 12 else DEEP, basis_local)
		var lip := pos + basis_local.y * (0.087 * taper) + side * (0.042 * sin(u * 17.0))
		_pixel(lip, Vector3(width * 0.59, 0.052 * taper, length * 0.94), FOAM if k in [0, 3, 7, 12, 15] else SPRAY, basis_local)
		if k in [1, 3, 6, 9, 12, 16]:
			var drift := side * (-1.0 if k in [1, 6, 12] else 1.0)
			var spray := pos + (drift * 0.22 + Vector3.UP * (0.08 + 0.018 * k)) * sin(PI * u)
			_pixel(spray, Vector3.ONE * (0.085 * taper), SPRAY if k == 3 else FOAM)


func _splash(center: Vector3, p: float, size: float) -> void:
	if p < 0.0 or p >= 1.0:
		return
	for i in 8:
		var angle := TAU * i / 8.0 + 0.28
		var outward := Vector3(cos(angle), 0.0, sin(angle))
		var radius := (0.09 + (0.57 if i % 2 else 0.42) * p) * size
		var lift := (0.38 if i % 2 else 0.55) * 4.0 * p * (1.0 - p) * size
		var at := center + outward * radius + Vector3.UP * lift
		var s := size * (1.0 - smoothstep(0.38, 1.0, p))
		_pixel(at, Vector3(0.099, 0.15, 0.099) * s, WATER if i % 2 else SPRAY)
		_pixel(at + Vector3.UP * (0.097 * s), Vector3.ONE * (0.071 * s), FOAM)


func _pixel(at: Vector3, size: Vector3, color: Color, axes := Basis.IDENTITY) -> void:
	if size[size.min_axis_index()] < 0.004 or _count >= multimesh.instance_count:
		return
	multimesh.set_instance_transform(_count, Transform3D(axes.scaled_local(size), at))
	multimesh.set_instance_color(_count, color.srgb_to_linear())
	_count += 1
