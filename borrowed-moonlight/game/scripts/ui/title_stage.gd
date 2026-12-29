extends SubViewport

## The tide bridge is a one-dimensional board. Its lens tracks along the
## parapet without tilting the horizon or touching the gameplay camera.
const BRIDGE := preload("res://assets/models/moonwalk.glb")
const STEPS := 12
const CAT_SCALE := 0.95
const PATH := Vector3(-4.0, 1.36, -11.4)
const LAMPS := [Vector3(-5.292, 3.388, -11.4), Vector3(9.052, 3.388, -11.4)]

var eye := Camera3D.new()
var cat := BridgeCat.new()
var _shadow := MeshInstance3D.new()
var _conduit: MultiMesh = MultiMesh.new()


# The puzzle toy is sculpted for a high camera. Level its upper body around
# the neck for this side view, keeping the feet on the paving and preserving
# the original blink, tail, ear and walk animation rigs.
class BridgeCat extends SproutActor:
	func _ready() -> void:
		super()
		var pivot := _head.position
		var level := Basis(Vector3.RIGHT, deg_to_rad(48))
		for part: Node3D in _toy.get_children():
			if part in _feet:
				part.position.z = 0.04
			else:
				part.position = pivot + level * (part.position - pivot) - Vector3.UP * 0.035
				part.basis = level * part.basis
			if _rest.has(part):
				_rest[part] = part.transform


func _ready() -> void:
	name = "TideBridge"
	own_world_3d = true
	transparent_bg = true
	gui_disable_input = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(eye)
	eye.current = true
	eye.fov = 42.0
	eye.environment = Environment.new()
	eye.environment.background_mode = Environment.BG_COLOR
	eye.environment.background_color = Color.TRANSPARENT
	eye.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	eye.environment.ambient_light_color = Color("#c1d8ff")
	eye.environment.ambient_light_energy = 0.52
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-38, 28, 0)
	key.light_energy = 1.75
	add_child(key)
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var model := BRIDGE.instantiate()
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		part.material_override = paint
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(model)
	_build_conduit()
	var shade := StandardMaterial3D.new()
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.albedo_color = Color("#050b23b8")
	var disc := CylinderMesh.new()
	disc.height = 0.007
	disc.radial_segments = 10
	_shadow.mesh = disc
	_shadow.material_override = shade
	_shadow.scale = Vector3(0.71, 1.0, 0.46) * CAT_SCALE
	add_child(_shadow)
	cat.scale = Vector3.ONE * CAT_SCALE
	add_child(cat)
	cat.set_process(false)


# The cable is inset between the old stone coping and the arches.
# Its twelve windows answer the cat's actual position in either direction.
func _build_conduit() -> void:
	var mount: BoxMesh = BoxMesh.new()
	mount.size = Vector3(1.0, 0.086, 0.075)
	var paint: StandardMaterial3D = StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_conduit.transform_format = MultiMesh.TRANSFORM_3D
	_conduit.use_colors = true
	_conduit.mesh = mount
	_conduit.instance_count = 2 * STEPS
	for j: int in STEPS:
		var centre: Vector3 = Vector3(PATH.x + j + 0.5, 1.00, -10.105)
		_conduit.set_instance_transform(j, Transform3D(Basis.IDENTITY, centre))
		_conduit.set_instance_color(j, Color("#06152e"))
		var window: Basis = Basis.from_scale(Vector3(0.84, 0.36, 0.60))
		_conduit.set_instance_transform(STEPS + j, Transform3D(window, centre + Vector3.BACK * 0.049))
	var duct: MultiMeshInstance3D = MultiMeshInstance3D.new()
	duct.name = "SupplyLine"
	duct.multimesh = _conduit
	duct.material_override = paint
	duct.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(duct)


func project(point: Vector3) -> Vector2:
	return eye.unproject_position(point) / Vector2(size)


func pose(steps: float, progress: float, direction: int, still: bool) -> void:
	# Keep both ends of the bridge reachable on narrow and ultrawide screens.
	var width := -2.0 * PATH.z * tan(deg_to_rad(eye.fov * 0.5)) * size.x / size.y
	var x := lerpf(PATH.x + 0.295 * width, PATH.x + STEPS - 0.235 * width, progress)
	eye.position = Vector3(x, 3.2, 0)
	for j: int in STEPS:
		var charge: float = clampf(steps - j, 0.0, 1.0)
		_conduit.set_instance_color(STEPS + j, Color("#32587b").lerp(Color("#72eddf"), charge))
	_shadow.position = PATH + Vector3(steps, 0.009, 0)
	var lift := 0.0 if still else 0.064 * CAT_SCALE * absf(sin(PI * steps))
	cat.position = PATH + Vector3(steps, lift, 0.0)
	cat.follow_trail(Vector3.RIGHT * direction, fposmod(steps, 2.0))
	# Turn towards the boat just before the cut. No extra step or idle delay.
	var glance := smoothstep(10.5, STEPS, steps)
	cat.trail_heading = atan2(x - cat.position.x, -PATH.z) + lerpf(direction * 0.79, -0.48, glance)
	if steps >= STEPS:
		cat._process(0.0)
	render_target_update_mode = SubViewport.UPDATE_ONCE
