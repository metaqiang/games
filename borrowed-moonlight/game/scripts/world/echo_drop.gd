class_name EchoDrop
extends Node3D

## A rounded voxel shell keeps the face readable from above. The intention
## sign stays parallel to the board and follows the pending world direction.
const PIXEL := 0.033
const WATER := Color("#26e0d4")
const PALETTE := {
	"k": Color("#063447f5"), "b": Color("#087c94d5"), "p": Color("#0cb8bbc0"),
	"l": Color(WATER, 0.61), "i": Color("#43ffe6a8"), "g": Color("#93fff6bc"),
	"c": Color("#cafffaf6"), "w": Color("#fffdfaff"), "r": Color("#ffb0c9ff"),
	"h": Color("#ffdfa4ff"), "s": Color("#ff9675ff")
}
const DROP := [
	".............kkk........",
	"............kcwk........",
	"...........kcglk........",
	"..........kcgilk........",
	".........kcgiilk........",
	"........kcgiillpk.......",
	".......kcgiillllpk......",
	"..c...kcggiilllllpk.....",
	".cwc.kcwgiihhhhhllpk....",
	"..c.kcwggiiphphplllpk...",
	"....kwggiillphpllllpk...",
	"...kcwggiilphphpllllpk..",
	"...kwggiillhhhhhllllpk..",
	"..kcggiillllllllllllppk.",
	"..kggiikkkilllllkkklppk.",
	"..kgiikwkkillllkwkklppk.",
	"..kgiikkkkiilllkkkklppk.",
	"..kgiikkkkiilllkkkklppk.",
	"..kgiirrrillkkllrrrlppk.",
	"...kgiillllkllkllllppk..",
	"...kgiilllllllllllppbk..",
	"....kliilllllllllppbk.c.",
	".....kpllllllllpppbk.cwc",
	"......kbppppppppbbk...c.",
	"........kbbbbbbbk.......",
	".........kkkkkkk........"
]
const GO := [
	"....kkk....",
	"...kwwwk...",
	"..kwwcwwk..",
	".kwwcgcwwk.",
	"kwwcglgcwwk",
	"kcggpkpggck",
	".kppk.kppk.",
	"..kk...kk..",
	"....kgk....",
	"....kpk....",
	".....k....."
]
const STOP := [
	".kkkkkkkkk.",
	"ksssssssssk",
	"ksssssssssk",
	".kkkkkkkkk.",
	"....kkk....",
	"...khhhk...",
	"..khhshhk..",
	".khhskshhk.",
	".kskk.kksk.",
	"..k.....k..",
	"..........."
]

static var _faces: Texture2D
static var _signs: Texture2D
static var _shell: ArrayMesh
var _drop := MeshInstance3D.new()
var _skin := StandardMaterial3D.new()
var _shadow := MeshInstance3D.new()
var _expression := -1
var _sign := Sprite3D.new()
var _direction := Vector3.ZERO
var _blocked := false
var _clock := 0.0
var _quiet := false


# Bake the expression variations once. The hourglass remains legible while
# blinking, and a frown plus a bar indicate a wall even without colour.
static func _atlas(body: bool) -> Image:
	var cols := 24 if body else 11
	var rows := 26 if body else 11
	var frames := 3 if body else 2
	var result := Image.create(cols * frames, rows, false, Image.FORMAT_RGBA8)
	for pose in frames:
		var art: Array = DROP if body else (GO if pose == 0 else STOP)
		for y in rows:
			for x in cols:
				var key: String = art[y][x]
				if body and y >= 14 and y <= 17 and (x in range(6, 10) or x in range(15, 19)):
					if pose == 1:
						key = "k" if y == 16 else "l"
					elif pose == 2:
						var local := x - (6 if x < 10 else 15)
						key = "k" if y == (14 + (local >> 1) if x < 10 else 15 - (local >> 1)) else "l"
				if body and y in [18, 19] and x >= 11 and x <= 14:
					key = "l"
					if pose == 2:
						if x in [12, 13] and y == 18:
							key = "k"
					elif (x in [11, 14]) == (y == 18):
						key = "k"
				if key != ".":
					# The water is translucent, the intent glyph is solid.
					var ink: Color = PALETTE[key]
					result.set_pixel(x + cols * pose, y, ink if body else Color(ink, 1.0))
	return result


# Give every connected run of pixels a round cross-section. The separated
# glints have their own tiny profiles, independent of the body.
static func _thickness(x: int, y: int) -> float:
	if y < 0 or y >= DROP.size() or x < 0 or x >= 24 or DROP[y][x] == ".":
		return 0.0
	var left := x
	var right := x
	while left > 0 and DROP[y][left - 1] != ".":
		left -= 1
	while right < 23 and DROP[y][right + 1] != ".":
		right += 1
	var radius := (right - left + 1) * 0.5
	var dx := x - (left + right) * 0.5
	return PIXEL * (0.5 + floorf(0.81 * sqrt(radius * radius - dx * dx)))


# Bake one shared, closed mesh. Only emit the exposed part of each step;
# internal faces would darken the translucent water and show seams.
static func _sculpt() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cube := BoxMesh.new().get_mesh_arrays()
	var vertices: PackedVector3Array = cube[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = cube[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = cube[Mesh.ARRAY_INDEX]
	for y in DROP.size():
		for x in 24:
			var depth := _thickness(x, y)
			if depth <= 0.0:
				continue
			var center := Vector3(x - 11.5, 12.5 - y, 0.0) * PIXEL
			var uv := Vector2((x + 0.5) / 72.0, (y + 0.5) / 26.0)
			for face in range(0, indices.size(), 6):
				var normal := normals[indices[face]]
				var edge := absf(normal.z) < 0.5
				var adjacent := _thickness(x + roundi(normal.x), y - roundi(normal.y)) if edge else 0.0
				if adjacent >= depth:
					continue
				var tone := 1.0
				if edge:
					tone = 0.65 + 0.30 * normal.y - 0.16 * normal.x
				for side in (2 if edge and adjacent > 0.0 else 1):
					var extent := depth - adjacent if adjacent > 0.0 else 2.0 * depth
					var z := (depth + adjacent) * (0.5 if side == 0 else -0.5) if adjacent > 0.0 else 0.0
					for k in range(face, face + 6):
						st.set_normal(normal)
						st.set_uv(uv)
						st.set_color(Color(tone, tone, tone))
						st.add_vertex(center + Vector3(0, 0, z) + vertices[indices[k]] * Vector3(PIXEL, PIXEL, extent))
	st.index()
	return st.commit()


func _init() -> void:
	name = "EchoDrop"
	if _faces == null:
		_faces = ImageTexture.create_from_image(_atlas(true))
		_signs = ImageTexture.create_from_image(_atlas(false))
		_shell = _sculpt()
	for piece: GeometryInstance3D in [_drop, _shadow, _sign]:
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(piece)
	_drop.name = "Spirit"
	_skin.albedo_texture = _faces
	_skin.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_skin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_skin.vertex_color_use_as_albedo = true
	_drop.mesh = _shell
	_drop.material_override = _skin
	# Contact only. The spirit must never project a second puzzle shadow.
	_shadow.name = "ContactShadow"
	var foot := CylinderMesh.new()
	foot.top_radius = 0.30
	foot.bottom_radius = 0.30
	foot.height = 0.002
	foot.radial_segments = 12
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.albedo_color = Color("#06223e72")
	_shadow.mesh = foot
	_shadow.material_override = ink
	_sign.name = "Intention"
	_sign.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sign.pixel_size = PIXEL
	_sign.shaded = false
	_sign.texture = _signs
	_sign.hframes = 2
	_sign.visible = false
	# The short stop mark must still be visible at a raised wall.
	_sign.no_depth_test = true
	_sign.render_priority = 4
	_pose()


func sync_pose(at: Vector3, target: Vector3, queued: bool, blocked: bool, reduced: bool, warp_scale: float = 1.0, ground_y: float = NAN) -> void:
	position = at
	scale = Vector3.ONE * clampf(warp_scale, 0.001, 1.0)
	_direction = (target - at).slide(Vector3.UP).normalized() if queued else Vector3.ZERO
	_blocked = queued and blocked
	_quiet = reduced
	_drop.visible = warp_scale > 0.001
	var height := at.y - ground_y if not is_nan(ground_y) else 0.0
	_shadow.visible = _drop.visible and absf(height) < 0.23
	_shadow.position = Vector3(0, (0.03 - height) / scale.y, 0.055)
	_sign.visible = _drop.visible and not _direction.is_zero_approx()
	if _sign.visible:
		# Local +Y on the sprite points towards the intended tile.
		_sign.basis = Basis(_direction.cross(Vector3.UP), _direction, Vector3.UP)
		_sign.frame = 1 if _blocked else 0
	set_process(_drop.visible)
	_pose()


func _process(delta: float) -> void:
	if is_visible_in_tree():
		if not _quiet:
			_clock = fposmod(_clock + delta, 1000.0)
		_pose()


func _pose() -> void:
	var bob := 0.0 if _quiet else sin(_clock * 3.3)
	var blink := not _quiet and fposmod(_clock, 4.1) > 3.96
	var pose := 2 if _blocked else (1 if blink else 0)
	if _expression != pose:
		_expression = pose
		_skin.uv1_offset = Vector3(float(pose) / 3.0, 0, 0)
	# A slight cant exposes the stepped crown and flank. Track inspection
	# even with reduced motion, without animating the drop or its shadow.
	if is_inside_tree():
		var camera := get_viewport().get_camera_3d()
		if camera != null:
			var local_view := global_basis.orthonormalized().inverse() * camera.global_basis
			_drop.basis = local_view * Basis(Vector3.RIGHT, 0.22) * Basis(Vector3.UP, -0.15 + 0.11 * local_view.z.x)
	_drop.position = Vector3.UP * (0.53 + 0.046 * bob)
	_shadow.scale = Vector3(1.0, 1.0, 0.70) * (1.0 - 0.09 * bob)
	if _sign.visible:
		var advance := 0.0 if _quiet or _blocked else 0.024 * sin(_clock * 4.6)
		_sign.position = _drop.position + _direction * (0.57 + advance)
