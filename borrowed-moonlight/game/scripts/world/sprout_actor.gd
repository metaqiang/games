class_name SproutActor
extends Node3D

## Keep the board-facing actor and resource paths stable across character art changes.
## The kitten's eyes and ears are children of its head. Local +Y is up the face.
const MODEL := preload("res://assets/models/sprout_toy.glb")
const REACTIONS := {"deny": 0.34, "warp": 0.50, "quench": 0.43, "turn": 0.38}

# A promenade can turn the whole body. The board rig stays readable from
# above and turns back towards the camera as each paw meets the floor.
var trail_heading := 0.0
var _heading := 0.0
var _toy: Node3D
var _coat := ShaderMaterial.new()
var _fire_side := Vector3.ZERO
var _fire_heat := 0.0
var _head: Node3D
var _tail: Node3D
var _scarf: Node3D
var _eyes: Node3D
var _pupils: Array[Node3D] = []
var _smile: MultiMeshInstance3D
var _effort: MultiMeshInstance3D
var _ears: Array[Node3D] = []
var _feet: Array[Node3D] = []
var _hands: Array[Node3D] = []
var _rest: Dictionary = {}
var _age := 0.0
var _step := 0.0
var _stride := 1.0
var _step_t := 0.0
var _rise := 0.0
var _push := false
var _load_factor := 1.0
var _won := false
var _dance_time := 0.0
var _move := Vector3.ZERO
var _reaction := ""
var _phase := 1.0


func _ready() -> void:
	_toy = MODEL.instantiate()
	_coat.shader = preload("res://shaders/kitten.gdshader")
	for part: MeshInstance3D in _toy.find_children("*", "MeshInstance3D", true, false):
		part.material_override = _coat
		# The keeper has a contact on the supporting tile. A second,
		# detached shadow on a lower floor resembles a puzzle receiver.
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_toy)
	_head = _part("Head")
	_tail = _part("Tail")
	_scarf = _part("Scarf")
	_eyes = _part("Eyes")
	for side in ["L", "R"]:
		_pupils.append(_part("Pupil" + side))
		_ears.append(_part("Ear" + side))
		_feet.append(_part("Foot" + side))
		_hands.append(_part("Hand" + side))
	_smile = _make_lids(false)
	_effort = _make_lids(true)
	_process(0.0)


# The keeper and braziers share the board's XZ plane. Use their rendered
# poses so the reflected warmth follows a push, a fall and its reversal.
func set_firelight(fires: Dictionary) -> void:
	var light := Vector3.ZERO
	var heat := 0.0
	for rec: Dictionary in fires.values():
		var lamp: Node3D = rec.node
		if not lamp.visible:
			continue
		var offset := lamp.position - position
		var height := absf(offset.y)
		offset.y = 0.0
		var distance := offset.length_squared()
		if distance >= 3.61 or height >= 1.05:
			continue
		var weight := (1.0 - smoothstep(0.66, 3.61, distance)) * (1.0 - smoothstep(0.24, 1.05, height))
		weight *= minf(1.0, lamp.scale.x) ** 3
		light += offset.normalized() * weight
		heat += weight
	_fire_side = light / maxf(heat, 0.001)
	var strength := minf(heat, 1.15)
	if not is_equal_approx(_fire_heat, strength):
		_fire_heat = strength
		_coat.set_shader_parameter("ember_heat", strength)


# Alternate, narrow glints under the hood. The ember dims in a bow and
# draws to a point at the inner corner when pushing.
func _make_lids(straining: bool) -> MultiMeshInstance3D:
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = Color("#ffcf73" if straining else "#e6a354")
	var block := BoxMesh.new()
	block.material = ink
	var lids := MultiMesh.new()
	lids.transform_format = MultiMesh.TRANSFORM_3D
	lids.mesh = block
	lids.instance_count = 6
	for i in 2:
		var centre := _pupils[i].position
		for j in 3:
			var side := -1.0 if i == 0 else 1.0
			var lift := 0.015 * (j - 1) if straining else (-0.004 if j == 1 else -0.012)
			var pos := centre + Vector3(side * (j - 1) * 0.032, lift, 0)
			var dim := Vector3(0.032, 0.026 if straining else 0.016, 0.022)
			lids.set_instance_transform(i * 3 + j, Transform3D(Basis.from_scale(dim), pos))
	var smile := MultiMeshInstance3D.new()
	smile.name = "EffortEyes" if straining else "HappyEyes"
	smile.multimesh = lids
	smile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smile.visible = false
	_head.add_child(smile)
	smile.transform = _eyes.transform
	return smile


func _part(id: String) -> Node3D:
	var item := _toy.find_child(id, true, false) as Node3D
	_rest[item] = item.transform
	return item


# Preserve the precise animation clock across coordinate systems. Otherwise
# a blink or a waving paw can jump when the room becomes the main board.
func match_pose(other: SproutActor) -> void:
	_age = other._age
	_stride = other._stride
	_reaction = other._reaction
	_phase = other._phase


func follow_trail(velocity: Vector3, gait: float) -> void:
	var stride := velocity.slide(Vector3.UP).normalized()
	trail_heading = clampf(stride.x * 1.3, -0.90, 0.90)
	set_motion(stride.x, stride.z, not stride.is_zero_approx(), fposmod(gait, 1.0),
		false, false, 0.0, 1.0 if gait < 1.0 else -1.0)


func set_motion(dx: float, dz: float, moving: bool, phase: float, pushing: bool, won: bool,
		rise := 0.0, leading_paw := 1.0, load_factor := 1.0) -> void:
	_step_t = clampf(phase, 0.0, 1.0) if moving else 0.0
	_rise = rise if moving else 0.0
	_stride = leading_paw
	_step = maxf(0.0, sin(PI * _step_t))
	_move = Vector3(dx, 0, dz)
	_push = pushing
	_load_factor = load_factor
	if won and not _won:
		_dance_time = 0.0
	_won = won


## Cosmetic response only. A fresh event replaces the last response without a timer or input lock.
func react(event: String) -> void:
	if REACTIONS.has(event):
		_reaction = event
		_phase = 0.0


func _roll(part: Node3D, amount: float) -> void:
	part.basis = (_rest[part] as Transform3D).basis * Basis(Vector3.FORWARD, amount)


func _process(delta: float) -> void:
	if not visible or not is_visible_in_tree():
		return
	var cam := get_viewport().get_camera_3d()
	if not cam:
		return
	_age += delta
	var reduced := bool(GameData.prefs["reduced"])
	if _reaction != "":
		_phase = 1.0 if reduced else minf(1.0, _phase + delta / float(REACTIONS[_reaction]))
		if _phase >= 1.0:
			_reaction = ""
	var pulse := sin(PI * _phase) if _reaction != "" else 0.0
	var shake := sin(TAU * _phase) * pulse if _reaction == "deny" else 0.0
	var surprise := pulse if _reaction == "warp" or _reaction == "turn" else 0.0
	var splash := pulse if _reaction == "quench" else 0.0
	var walk := 0.0 if reduced else _step
	var breath := 0.0 if reduced else sin(_age * 2.75)
	# Step left, step right, spring with both paws up, then settle.
	if _won:
		_dance_time = minf(_dance_time + delta, 1.1)
	var beat := _dance_time if _won and not reduced else 0.0
	var side_step := sin(TAU * minf(beat / 0.52, 1.0))
	var leap := sin(PI * clampf((beat - 0.52) / 0.43, 0.0, 1.0))
	var joy := 0.48 * absf(side_step) + leap
	var paw_up := 0.65 if _won and reduced else 0.0
	# Work in the kitten's parent space, including a rotated miniature.
	var local_camera := global_basis.orthonormalized().inverse() * cam.global_basis
	if _fire_heat > 0.0:
		# A single plane through the actor gives all articulated pieces the
		# same light direction while the deck turns or the inset shrinks.
		var side := global_basis * _fire_side / maxf(0.000001, global_basis.x.length_squared())
		_coat.set_shader_parameter("ember_plane", Vector4(side.x, side.y, side.z, -side.dot(global_position)))
	_heading = 0.0 if reduced else move_toward(_heading, trail_heading, delta * 10.0)
	var yaw := atan2(local_camera.z.x, local_camera.z.z) + _heading
	# Resolve intent against the actual camera, also after a board or view turn.
	var sideways := _move.dot(local_camera.x)
	var toward := _move.dot(local_camera.z.slide(Vector3.UP).normalized())
	var t := 0.0 if reduced else _step_t
	var focus := smoothstep(0.0, 0.21, t) * (1.0 - smoothstep(0.74, 1.0, t))
	var climb := smoothstep(0.0, 0.24, t) * (1.0 - smoothstep(0.32, 0.68, t)) if _rise > 0 else 0.0
	var dive := smoothstep(0.19, 0.62, t) * (1.0 - smoothstep(0.70, 0.82, t)) if _rise < 0 else 0.0
	var brace := sin(PI * minf(t / 0.28, 1.0)) if _rise > 0 else 0.0
	var land := sin(PI * clampf((t - 0.77) / 0.23, 0.0, 1.0)) if _rise != 0 else 0.0
	var push := focus if _push else 0.0
	# Load the hind legs, plant both paws, then flick the tail as the weight
	# comes off. Pure phase samples also give undo the same contact poses.
	var effort := _load_factor if _push and is_zero_approx(_rise) and not reduced else 0.0
	var crouch := effort * sin(PI * minf(t / 0.44, 1.0))
	var heave := effort * sin(PI * clampf((t - 0.16) / 0.61, 0.0, 1.0))
	var spring := effort * sin(PI * clampf((t - 0.60) / 0.40, 0.0, 1.0))
	var lean_in := 0.062 * walk + 0.076 * push + 0.077 * climb + 0.079 * heave - 0.065 * spring
	var squash := 0.11 * brace + 0.18 * land + 0.085 * push + 0.034 * walk + 0.11 * crouch - 0.085 * spring
	var turn := sideways * focus * (0.08 if _heading != 0.0 else 0.32)
	_toy.rotation = Vector3(0, yaw + turn + 0.22 * side_step, -sideways * lean_in - 0.13 * side_step)
	_toy.position = local_camera.x * (0.095 * side_step) + Vector3.UP * (0.045 * absf(side_step) + 0.22 * leap)
	_toy.position += _move * (0.055 * walk + 0.052 * push - 0.049 * brace - 0.053 * crouch - 0.068 * spring)
	_toy.scale = Vector3(1.0 + squash * 0.39, 1.0 + breath * 0.013 - squash + 0.061 * dive, 1.0)
	var forward := Basis(Vector3.UP, -_toy.rotation.y) * _move

	# Make quick eye shifts, then let the head follow with a smaller, slower lean.
	var cycle := fposmod(_age, 7.9)
	var idle := 0.0 if reduced or _won else (1.0 - walk) * (1.0 - pulse)
	var glance := idle * (smoothstep(1.2, 1.38, cycle) - smoothstep(2.92, 3.07, cycle))
	var lean := idle * (smoothstep(1.29, 1.68, cycle) - smoothstep(2.98, 3.45, cycle))
	var blink := 0.0 if reduced else 1.0 - smoothstep(0.012, 0.09, absf(fposmod(_age, 4.17) - 3.32))
	var hello := idle * (smoothstep(5.24, 5.53, cycle) - smoothstep(6.12, 6.48, cycle))
	_effort.visible = heave > 0.52 and not _won
	_smile.visible = not _effort.visible and (_won or splash > 0.4 or hello > 0.76)
	_eyes.visible = not _smile.visible and not _effort.visible
	_eyes.scale.y = 1.0 - 0.89 * blink + 0.07 * surprise
	_roll(_head, -0.09 * lean + 0.16 * shake + 0.08 * surprise + 0.05 * joy - 0.16 * side_step + 0.085 * hello)
	_head.rotate_object_local(Vector3.RIGHT, toward * 0.24 * focus - 0.25 * climb + 0.23 * dive + 0.08 * land)
	_head.rotate_object_local(Vector3.UP, sideways * 0.16 * focus)
	_head.position.y = (_rest[_head] as Transform3D).origin.y + 0.023 * surprise - 0.026 * splash + 0.032 * spring
	var swish := 0.0 if reduced else 0.13 * sin(3.8 * _age) + 0.25 * walk * _stride + 0.24 * dive - 0.17 * climb
	_roll(_tail, swish + 0.16 * surprise - 0.22 * joy - 0.41 * crouch + 0.48 * heave - 0.26 * spring)
	# Keep the knot planted. The free end trails behind the first step and
	# drops back as the foot lands, using the same reversible phase as the coat.
	var drift := 0.0 if reduced else 0.079 * sin(_age * 2.1 + 0.6) + 0.027 * sin(_age * 4.9 - 0.8)
	_roll(_scarf, drift - 0.16 * walk - 0.14 * heave + 0.09 * land - 0.23 * leap)
	if not reduced:
		_scarf.rotate_object_local(Vector3.RIGHT, 0.068 * sin(_age * 2.1 - 0.8) - 0.11 * dive)

	for i in range(2):
		var sign_x := -1.0 if i == 0 else 1.0
		var pupil := _pupils[i]
		var offset := lerpf(-0.024 * glance, 0.021 * sideways, walk)
		pupil.position = (_rest[pupil] as Transform3D).origin + Vector3(offset, 0.009 * glance + 0.018 * surprise - 0.022 * toward * focus, 0)
		pupil.scale = Vector3(1.0 + 0.1 * surprise, 1.0, 1.0)
		var flick := idle * pow(maxf(0.0, sin(2.64 * _age + i * 0.7)), 26.0)
		_roll(_ears[i], sign_x * (0.06 * flick + 0.08 * splash + 0.09 * joy - 0.04 * surprise + 0.12 * land + 0.065 * push + 0.14 * crouch - 0.08 * spring))

		var foot := _feet[i]
		var hand := _hands[i]
		var gait := (walk * _stride - side_step) * sign_x
		var stride := forward if not forward.is_zero_approx() else Vector3.BACK
		var lift_foot := maxf(gait, 0.0) * (0.102 + 0.135 * climb)
		foot.position = (_rest[foot] as Transform3D).origin + stride * (gait * 0.116 + 0.05 * dive)
		foot.position.y += lift_foot - 0.041 * dive
		foot.position -= stride * (0.060 * crouch + 0.084 * heave)
		# Plant both forepaws to push. At a ledge the leading paw reaches
		# over the lip, the rear feet gather, then both arms open to land.
		var reach := stride * (-gait * 0.076 * (1.0 - push) + 0.081 * push + 0.136 * climb)
		reach += Vector3.UP * (0.223 * climb + 0.067 * maxf(-gait, 0.0) - 0.028 * push - 0.086 * dive)
		reach += Vector3.RIGHT * sign_x * (0.085 * dive + 0.056 * land)
		reach += stride * (0.046 * crouch + 0.078 * heave)
		reach.y += 0.074 * push + 0.051 * spring
		var lifted := maxf(0.0, side_step * sign_x) + leap + paw_up
		var lift := 0.18 * lifted + 0.012 * breath + 0.054 * surprise + 0.03 * splash
		# A short, double paw wave, interrupted immediately by movement.
		var wave := hello if i == 1 else 0.0
		lift += wave * (0.165 + 0.026 * sin((cycle - 5.48) * 17.0))
		_roll(hand, -sign_x * (0.58 * lifted + 0.33 * climb + 0.28 * dive) - wave * (0.33 + 0.31 * sin((cycle - 5.48) * 17.0)))
		reach += wave * Vector3(0.083, 0.0, 0.030)
		hand.position = (_rest[hand] as Transform3D).origin + reach + Vector3(sign_x * 0.091 * lifted, lift, 0)
