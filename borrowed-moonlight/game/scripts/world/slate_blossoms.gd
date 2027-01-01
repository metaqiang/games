class_name SlateBlossoms
extends MultiMeshInstance3D

## A few rock-garden plants growing from the outside corners of the slate.
## One mesh, one material, no physics or independent animation clocks.
const WIND := preload("res://shaders/slate_blossoms.gdshader")
const PETALS := ["#fff3ba", "#ffcc76", "#ffd0de", "#d8c8ff", "#faf2c9",
		"#ffb8df", "#c1e6ff", "#ffd29a", "#e6daff"]
static var _tuft: ArrayMesh
var cells: Array[int] = []
var _poses: Array[Transform3D] = []
var _traits: Array[Color] = []


# Each little stalk is made of overlapping upright voxels. UV.x switches
# between leaf, blossom and pollen. UV.y marks the parts of the flower stalk.
static func _voxel(st: SurfaceTool, cube: Array, at: Vector3, extent: Vector3, tint: Color, tag := Vector2.ZERO) -> void:
	st.set_color(tint)
	st.set_uv(tag)
	for index: int in cube[Mesh.ARRAY_INDEX]:
		st.set_normal(cube[Mesh.ARRAY_NORMAL][index])
		st.add_vertex(at + cube[Mesh.ARRAY_VERTEX][index] * extent)


static func _sculpt() -> ArrayMesh:
	if _tuft != null:
		return _tuft
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cube := BoxMesh.new().get_mesh_arrays()
	# Deep moss and stepped blades. The broad crown is readable from above.
	_voxel(st, cube, Vector3(0, 0.007, 0), Vector3(0.15, 0.027, 0.105), Color("#1f5052"))
	for i in 6:
		var side := Vector3(cos(i * 2.4), 0, sin(i * 2.4))
		var steps := 2 + i % 3
		for tier in steps:
			var tip := side * (0.031 + 0.019 * tier) + Vector3.UP * (0.026 + tier * 0.031)
			var ink := Color("#276055").lerp(Color("#a7dd91"), float(tier) / steps)
			_voxel(st, cube, tip, Vector3(0.039, 0.043, 0.035), ink)
	var crown := Vector3(0.0, 0.158, 0.0)
	_voxel(st, cube, crown * 0.5, Vector3(0.022, 0.161, 0.022), Color("#78ab67"), Vector2(0, 1))
	for i in 5:
		var angle := i * TAU / 5.0
		var at := crown + Vector3(cos(angle), 0.09 * (i % 2), sin(angle)) * 0.040
		_voxel(st, cube, at, Vector3(0.045, 0.035, 0.046), Color.WHITE, Vector2(1, 1))
	_voxel(st, cube, crown + Vector3.UP * 0.016, Vector3(0.043, 0.036, 0.043), Color("#ffbd51"), Vector2(0.5, 1))
	st.index()
	_tuft = st.commit()
	return _tuft


static func _occupied(room: Dictionary, cell: int) -> bool:
	return room.c[cell] > 0 or cell in [room.p, room.b, room.gold, room.bomb, room.echo] or cell in room.trace


func plant(state: Dictionary, tiles: Dictionary, island: int) -> void:
	name = "SlateBlossoms"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 0.08
	var room: Dictionary = state.worlds[0]
	var receivers: Array[int] = []
	for path: Dictionary in PuzzleEngine.projections(state, 0):
		receivers.append(path.j)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([room.c, room.z, room.w, island])
	var candidates: Array[Dictionary] = []
	for i: int in tiles:
		if room.c[i] != 0 or _occupied(room, i) or i == room.mirror or room.portals.has(i) or room.gaps.has(i):
			continue
		if receivers.has(i) or (not room.ice.is_empty() and room.ice[i]):
			continue
		# Prefer corners on the water or a drop. Keep the tile centre clear.
		var score := -INF
		var bend := 0
		for corner in 4:
			var weight := rng.randf()
			for side: int in [corner, (corner + 1) % 4]:
				var j := PuzzleEngine.neighbor(room, i, side)
				if j < 0 or room.c[j] == -2 or room.z[i] > room.z[j]:
					weight += 0.48
				elif room.z[i] < room.z[j]:
					weight -= 1.1
			if weight > score:
				score = weight
				bend = corner
		var turn := Basis(Vector3.UP, -bend * PI * 0.5)
		var at: Vector3 = tiles[i].pos + turn * Vector3(0.35, 0, -0.37)
		candidates.append({"cell": i, "score": score, "at": at, "turn": turn})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score > b.score)
	var target := clampi(ceili(candidates.size() * 0.20), 2, 7)
	for pick in candidates:
		if _poses.any(func(t: Transform3D) -> bool: return t.origin.distance_to(pick.at) < 1.65):
			continue
		var scale_y := rng.randf_range(0.86, 1.1)
		var frame: Basis = pick.turn
		_poses.append(Transform3D(frame.scaled(Vector3(1, scale_y, 1)), pick.at))
		_traits.append(Color(rng.randf(), float(cells.size() % 2 == 0), 1, 1))
		cells.append(pick.cell)
		if cells.size() >= target:
			break
	if cells.is_empty():
		return
	var mat := ShaderMaterial.new()
	mat.shader = WIND
	mat.set_shader_parameter("petal", Color(PETALS[island]))
	material_override = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	# Bind a neutral instance multiplier on GL. The plant colours are
	# authored per vertex, independent of the growth data.
	multimesh.use_colors = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	multimesh.mesh = _sculpt()
	multimesh.instance_count = cells.size()
	for k in cells.size():
		multimesh.set_instance_transform(k, _poses[k])
		if multimesh.use_colors:
			multimesh.set_instance_color(k, Color.WHITE)
		multimesh.set_instance_custom_data(k, _traits[k])


# Follow the rendered cap through each frame of a blast, including reverse
# playback. Fold under passing pieces, and lower blossoms at shadow receivers.
func follow(tiles: Dictionary, room: Dictionary, before: Dictionary, t: float, projections: Array) -> void:
	for k in cells.size():
		var i := cells[k]
		var y: float = tiles[i].pos.y
		if not is_equal_approx(_poses[k].origin.y, y):
			_poses[k].origin.y = y
			multimesh.set_instance_transform(k, _poses[k])
		var growth := float(not _occupied(room, i))
		if t < 1.0:
			growth = lerpf(float(not _occupied(before, i)), growth, smoothstep(0.15, 0.85, t))
		for ray: Dictionary in projections:
			if ray.j == i:
				growth *= 0.32
				break
		if not is_equal_approx(_traits[k].b, growth):
			_traits[k].b = growth
			multimesh.set_instance_custom_data(k, _traits[k])
