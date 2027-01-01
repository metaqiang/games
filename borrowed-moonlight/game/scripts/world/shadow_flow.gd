class_name ShadowFlow
extends MultiMeshInstance3D

## Direct water shadows well up on the receiving surface. Other contacts
## follow their own routes. The board clock also drives reverse playback.
const DEEP := Color("#148abe")
const WATER := Color("#23d4d8")
const SPRAY := Color("#83f9eb")
const FOAM := Color("#ebfffa")
const FLOW_START := 0.16
const POOL_START := 0.47
const RETURN_START := 0.64
const POOL_END := 0.78
var _count := 0
var steam := MultiMeshInstance3D.new()
var _wisps := 0


func _init(capacity := 256) -> void:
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
	multimesh.instance_count = capacity
	multimesh.visible_instance_count = 0
	multimesh.custom_aabb = AABB(Vector3(-16, -1, -16), Vector3(32, 8, 32))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	steam.name = "Steam"
	steam.cast_shadow = cast_shadow
	steam.multimesh = MultiMesh.new()
	steam.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	steam.multimesh.use_custom_data = true
	steam.multimesh.mesh = QuadMesh.new()
	steam.multimesh.instance_count = 32 # bounded even for simultaneous chains
	steam.multimesh.visible_instance_count = 0
	steam.multimesh.custom_aabb = multimesh.custom_aabb
	var vapor := ShaderMaterial.new()
	vapor.shader = preload("res://shaders/quench_steam.gdshader")
	steam.material_override = vapor
	add_child(steam)


func clear_flow() -> void:
	multimesh.visible_instance_count = 0
	steam.multimesh.visible_instance_count = 0


func _evaporate(at: Vector3, t: float) -> void:
	for k in 4:
		var u := (t - k * 0.067) / (1.0 - k * 0.067)
		if u <= 0.0 or u >= 1.0 or _wisps >= steam.multimesh.instance_count:
			continue
		var w := 0.21 + 0.46 * u
		var pos := at + Vector3(sin(k * 4.2 + 1.8*u) * w * 0.43, 0.49 + 0.69*u, cos(k*2.1) * 0.15)
		steam.multimesh.set_instance_transform(_wisps, Transform3D(Basis().scaled(Vector3(w, w*1.4, w)), pos))
		steam.multimesh.set_instance_custom_data(_wisps, Color(u, 0, 0, 1))
		_wisps += 1


## The water can travel against the light. A portal separates two local jets,
## while a direct hit stays between the two pieces.
static func legs(wave: Dictionary) -> Array[Vector2i]:
	var src := int(wave.from)
	var dst := int(wave.to)
	if wave.get("via") != null:
		var portal: Dictionary = wave.via
		var forward := src == int(portal.source)
		var inlet := int(portal.entrance if forward else portal.exit)
		var outlet := int(portal.exit if forward else portal.entrance)
		return [Vector2i(src, inlet), Vector2i(outlet, dst)]
	return [Vector2i(src, dst)]


# Only the crystal itself can cast a direct water shadow. A high flame
# shining onto a lower crystal still has its own return path.
static func is_water_landing(wave: Dictionary, room: Dictionary) -> bool:
	return wave.get("shadow", false) and wave.get("via") == null and wave.get("meet") == null \
			and not wave.has("special") and wave.from == room.b and room.b >= 0 and wave.to >= 0 \
			and room.z[wave.from] > room.z[wave.to]


# Match the engine's first, level contact only. Never suggest that a
# diagonal, a different terrace or an intervening portal can be crossed.
static func is_neighbor(wave: Dictionary, room: Dictionary) -> bool:
	if wave.get("shadow", false) or wave.get("mirror", false) or wave.get("via") != null or wave.has("special"):
		return false
	var src := int(wave.from)
	var dst := int(wave.to)
	return src >= 0 and src == room.b and dst >= 0 and src != dst and room.z[src] == room.z[dst] \
			and PuzzleEngine.neighbor(room, src, wave.d) == dst


func sample(tiles: Dictionary, frame: Dictionary, phase: String, t: float, room: Dictionary, reduced: bool) -> void:
	_count = 0
	_wisps = 0
	if not reduced and phase in ["link", "pulse"] and frame.has("waves"):
		for wave: Dictionary in frame.waves:
			if phase == "pulse" and wave.to >= 0 and tiles.has(wave.to):
				_evaporate(tiles[wave.to].pos, t)
			if is_neighbor(wave, room):
				var a: Vector3 = tiles[wave.from].pos
				var b: Vector3 = tiles[wave.to].pos
				var dir := (b - a).normalized()
				var drain := t if phase == "pulse" else 0.0
				var lip := b + Vector3.UP * lerpf(0.54, 0.08, drain)
				_crest(a + dir * 0.16 + Vector3.UP * 0.46, lip, dir,
						t if phase == "link" else 1.0 + drain * 0.48, 0.026)
				if phase == "pulse":
					_splash(lip, drain, 0.78)
			elif wave.get("shadow", false):
				_contact(tiles, wave, room, t if phase == "link" else 1.0 + t * 0.48)
	multimesh.visible_instance_count = _count
	steam.multimesh.visible_instance_count = _wisps


func _contact(tiles: Dictionary, wave: Dictionary, room: Dictionary, time: float) -> void:
	if is_water_landing(wave, room):
		_surface_ripples(tiles[wave.to].pos, time)
		return
	if wave.get("meet") != null and wave.get("via") == null:
		_meeting(tiles, wave, time)
		return
	# A direct hit on either a crate's tile or its raised top uses
	# the exact same edge-to-enamel segment as the visible shaft.
	if wave.get("via") == null and not wave.has("special") and wave.from != wave.to:
		_direct_contact(tiles, wave, time)
		return
	var crystal := int(room.b)
	var path := legs(wave)
	# Keep the last drops on the top of the shrinking ember.
	var quench := clampf((time - 1.0) / 0.48 * 1.35, 0.0, 1.0)
	for n in path.size():
		var pair := path[n]
		var first := n == 0
		var last := n == path.size() - 1
		var a: Vector3 = tiles[pair.x].pos
		var b: Vector3 = tiles[pair.y].pos
		if pair.x == pair.y:
			# A drop through a sill falls on the same tile as the flame.
			a += Vector3(0.0, 1.47, -0.34)
		var dir := (b - a).slide(Vector3.UP).normalized()
		if first and pair.x == crystal:
			a += Vector3.UP * 1.01 + dir * 0.23
		else:
			a += Vector3.UP * 0.09
		b += Vector3.UP * (0.07 + 0.92 * (1.0 - quench * quench) if last else 0.09)
		var start := 0.0 if first else 0.48
		var finish := 1.0 if last else 0.48
		var p := (time - start) / (finish - start)
		# Leave room for intervening ledges on ordinary and portal paths.
		var bend := 0.055
		if (b - a).slide(Vector3.UP).length() > 1.5:
			var mid := (pair.x + pair.y) >> 1
			if mid in [crystal, int(wave.to)]:
				bend = 0.73
			elif tiles.has(mid) and tiles[mid].pos.y > minf(a.y, b.y):
				bend = 0.28
		_crest(a, b, dir, p, bend)
		if not last:
			_splash(b, (time - finish) / 0.23, 0.36)
		elif time >= 1.0:
			_splash(b, (time - 1.0) / 0.48, 1.0)
		if not first and wave.get("via") != null:
			_splash(a, (time - start) / 0.20, 0.46)


# The shaft, contact wash and travelling water use the same endpoints.
# The receiving halo sits just below the tips of the flame and crystal.
static func crown(at: Vector3, size := 1.0) -> Vector3:
	return at + Vector3.UP * (0.984 * size)


static func pour_edge(at: Vector3, direction: Vector3, size := 1.0) -> Vector3:
	return at + (Vector3.UP * 0.93 + direction * 0.055) * size


# The first beat belongs to the light. Two broken crescents then travel
# out from the centre of that same mark, shrinking with the hot enamel.
func _surface_ripples(tile: Vector3, time: float) -> void:
	var collapse: float = clampf((time - 1.0) / 0.48 * 1.35, 0.0, 1.0)
	var ember: float = 1.0 - collapse * collapse
	if time <= 0.12 or ember < 0.02:
		return
	var centre: Vector3 = crown(tile, ember) + Vector3.UP * 0.007 * ember
	for ring: int in 2:
		var progress: float = (time - 0.12 - 0.34 * ring) / 0.85
		if progress <= 0.0 or progress >= 1.0:
			continue
		var radius: float = (0.021 + 0.192 * progress) * ember
		var gain: float = ember * smoothstep(0.0, 0.12, progress) * (1.0 - smoothstep(0.76, 1.0, progress))
		for pixel: int in 16:
			var angle: float = TAU * (pixel + ring * 0.5) / 16.0
			var at: Vector3 = centre + Vector3(cos(angle), 0.0, sin(angle)) * radius
			var glint: float = 0.72 + 0.28 * cos(2.0 * angle - 3.0 * progress)
			var size: float = minf(radius * 0.38, 0.069) * gain * glint
			_pixel(at, Vector3(size, 0.022 * gain, size), FOAM if glint > 0.8 else SPRAY)


func _direct_contact(tiles: Dictionary, wave: Dictionary, time: float) -> void:
	var water: Vector3 = tiles[wave.from].pos
	var fire: Vector3 = tiles[wave.to].pos
	var rising := water.y < fire.y
	var source := fire if rising else water
	var target := water if rising else fire
	var direction := (target - source).slide(Vector3.UP).normalized()
	var pulse := clampf((time - 1.0) / 0.48, 0.0, 1.0)
	var ember := 1.0 - pow(minf(1.0, pulse * 1.35), 2.0)
	var start := pour_edge(source, direction, ember if rising else 1.0)
	var end := crown(target, 1.0 if rising else ember)
	# When the fire cast this shaft the water travels back up it.
	_wash(start, end, direction.cross(Vector3.UP), time, rising)
	if time >= 1.0:
		_splash(start if rising else end, pulse, 0.76)


# The lower piece catches the incoming colour on its enamel. Its own
# outbound shadow can remain visible, but carries none of this water.
func _meeting(tiles: Dictionary, wave: Dictionary, t: float) -> void:
	if t <= FLOW_START:
		return
	var rising: bool = wave.meet == wave.from
	var surface: Vector3 = tiles[wave.meet].pos
	var high: Vector3 = tiles[wave.to if rising else wave.from].pos
	var direction: Vector3 = (surface - high).slide(Vector3.UP).normalized()
	var side: Vector3 = direction.cross(Vector3.UP)
	var pulse: float = clampf((t - 1.0) / 0.48, 0.0, 1.0)
	var ember: float = 1.0 - pow(minf(1.0, pulse * 1.35), 2)
	var start: Vector3 = pour_edge(high, direction, ember if rising else 1.0)
	var joint: Vector3 = crown(surface, 1.0 if rising else ember)
	if wave.get("special") == "memory":
		joint = surface + Vector3.UP * 0.035
		start = high + (Vector3.UP * 0.57 + direction * 0.24) * ember
	if rising:
		_pool(joint, side, (t - FLOW_START) / (POOL_END - FLOW_START))
		if t >= RETURN_START:
			_wash(start, joint, side, (t - RETURN_START) / (1.0 - RETURN_START), true)
	else:
		_wash(start, joint, side, (t - FLOW_START) / (POOL_START - FLOW_START), false)
		if t >= POOL_START:
			_pool(joint, side, (t - POOL_START) / (1.04 - POOL_START))
	if t >= 1.0:
		_splash(start if rising else joint, pulse, 0.76)


# One short, foamy sheet that travels along the lit surface.
# Sample both directions from the caster so undo also retraces the shaft.
func _wash(source: Vector3, joint: Vector3, side: Vector3, p: float, returning: bool) -> void:
	if p <= 0.0 or p >= 1.23:
		return
	var axis := joint - source
	var axes := Basis.looking_at(axis, Vector3.UP)
	for row in 10:
		var advance := p - 0.025 * row
		if advance <= 0.0 or advance >= 1.0:
			continue
		var u := 1.0 - advance if returning else advance
		var taper := smoothstep(0.0, 0.07, advance) * (1.0 - smoothstep(0.94, 1.0, advance))
		var at := source.lerp(joint, u)
		var width := taper * (0.32 - 0.019 * row)
		var length := 0.029 * axis.length() + 0.041 * taper
		_pixel(at, Vector3(width, width * 0.38, length), WATER if row < 6 else DEEP, axes)
		var crest := at + Vector3.UP * width * 0.21 + side * (0.045 * sin(u * 15.0))
		_pixel(crest, Vector3(width * 0.62, width * 0.22, length), FOAM if row in [0, 3, 7] else SPRAY, axes)
		if row % 2:
			var fleck := side * (0.21 if row % 4 == 1 else -0.19) + Vector3.UP * (0.12 + row * 0.009)
			_pixel(at + fleck * sin(PI * u), Vector3.ONE * (0.074 * taper), FOAM)


func _pool(joint: Vector3, side: Vector3, p: float) -> void:
	var strength := smoothstep(0.0, 0.16, p) * (1.0 - smoothstep(0.54, 1.0, p))
	var axes := Basis(side, Vector3.UP, side.cross(Vector3.UP))
	for row in 9:
		var offset := (row - 4) * 0.079
		var phase := clampf(1.35 * p - 0.08 * ((row * 3) % 5), 0.0, 1.0)
		var crest := lerpf(0.25, -0.25, phase) + 0.055 * sin(4.0 * row)
		var pos := joint + axes.z * offset + side * crest
		var weight := strength * (1.0 - 0.11 * absf(row - 4))
		_pixel(pos, Vector3(0.14, 0.025, 0.056) * weight, SPRAY if row % 2 else WATER, axes)
		_pixel(pos + Vector3.UP * 0.018 - side * 0.038, Vector3(0.066, 0.026, 0.046) * weight, FOAM, axes)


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
