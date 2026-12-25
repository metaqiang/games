class_name SproutActor
extends Node3D

## Keep the board-facing actor and resource paths stable across character art changes.
## The kitten's eyes and ears are children of its head. Local +Y is up the face.
const MODEL := preload("res://assets/models/sprout_toy.glb")
const REACTIONS := {"deny": 0.34, "warp": 0.50, "quench": 0.43, "turn": 0.38}

var _toy: Node3D
var _head: Node3D
var _tail: Node3D
var _eyes: Node3D
var _pupils: Array[Node3D] = []
var _smile: MultiMeshInstance3D
var _ears: Array[Node3D] = []
var _feet: Array[Node3D] = []
var _hands: Array[Node3D] = []
var _rest: Dictionary = {}
var _age := 0.0
var _step := 0.0
var _stride := 1.0
var _last_phase := 1.0
var _push := false
var _won := false
var _dance_time := 0.0
var _move := Vector3.ZERO
var _reaction := ""
var _phase := 1.0


func _ready() -> void:
	_toy = MODEL.instantiate()
	var coat := ShaderMaterial.new()
	coat.shader = preload("res://shaders/kitten.gdshader")
	for part: MeshInstance3D in _toy.find_children("*", "MeshInstance3D", true, false):
		part.material_override = coat
	add_child(_toy)
	_head = _part("Head")
	_tail = _part("Tail")
	_eyes = _part("Eyes")
	for side in ["L", "R"]:
		_pupils.append(_part("Pupil" + side))
		_ears.append(_part("Ear" + side))
		_feet.append(_part("Foot" + side))
		_hands.append(_part("Hand" + side))
	_smile = _make_smile()
	_process(0.0)


# A single six-block mesh draws two happy, closed eyes. Its centres follow
# the model, so a new head sculpt needs no hard-coded face coordinates.
func _make_smile() -> MultiMeshInstance3D:
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color("#191928")
	ink.roughness = 0.9
	var block := BoxMesh.new()
	block.material = ink
	var lids := MultiMesh.new()
	lids.transform_format = MultiMesh.TRANSFORM_3D
	lids.mesh = block
	lids.instance_count = 6
	for i in 2:
		var centre := _pupils[i].position
		for j in 3:
			var top := j == 1
			var pos := centre + Vector3(float(j - 1) * 0.057, 0.02 if top else -0.018, 0)
			var dim := Vector3(0.076 if top else 0.038, 0.038, 0.038)
			lids.set_instance_transform(i * 3 + j, Transform3D(Basis.from_scale(dim), pos))
	var smile := MultiMeshInstance3D.new()
	smile.name = "HappyEyes"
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


func set_motion(dx: float, dz: float, moving: bool, phase: float, pushing: bool, won: bool) -> void:
	if moving and _last_phase > 0.9 and phase < 0.1:
		_stride *= -1.0
	_last_phase = phase
	_step = sin(PI * phase) if moving else 0.0
	_move = Vector3(dx, 0, dz)
	_push = pushing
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
	var yaw := atan2(local_camera.z.x, local_camera.z.z)
	var sideways := _move.dot(local_camera.x)
	var weight := (0.23 if _push else 0.115) * walk
	_toy.rotation = Vector3(0, yaw + sideways * weight + 0.22 * side_step, -sideways * walk * 0.062 - 0.13 * side_step)
	_toy.position = local_camera.x * (0.095 * side_step) + Vector3.UP * (0.045 * absf(side_step) + 0.22 * leap)
	_toy.scale.y = 1.0 + breath * 0.013 - weight * 0.14

	# Make quick eye shifts, then let the head follow with a smaller, slower lean.
	var cycle := fposmod(_age, 7.9)
	var idle := 0.0 if reduced or _won else (1.0 - walk) * (1.0 - pulse)
	var glance := idle * (smoothstep(1.2, 1.38, cycle) - smoothstep(2.92, 3.07, cycle))
	var lean := idle * (smoothstep(1.29, 1.68, cycle) - smoothstep(2.98, 3.45, cycle))
	var blink := 0.0 if reduced else 1.0 - smoothstep(0.012, 0.09, absf(fposmod(_age, 4.17) - 3.32))
	var hello := idle * (smoothstep(5.24, 5.53, cycle) - smoothstep(6.12, 6.48, cycle))
	_smile.visible = _won or splash > 0.4 or hello > 0.76
	_eyes.visible = not _smile.visible
	_eyes.scale.y = 1.0 - 0.89 * blink + 0.07 * surprise
	_roll(_head, -0.09 * lean + 0.16 * shake + 0.08 * surprise + 0.05 * joy - 0.16 * side_step + 0.085 * hello)
	_head.position.y = (_rest[_head] as Transform3D).origin.y + 0.023 * surprise - 0.026 * splash
	var swish := 0.0 if reduced else 0.13 * sin(3.8 * _age) + 0.17 * walk * _stride
	_roll(_tail, swish + 0.16 * surprise - 0.22 * joy)

	for i in range(2):
		var sign_x := -1.0 if i == 0 else 1.0
		var pupil := _pupils[i]
		var offset := lerpf(-0.024 * glance, 0.021 * sideways, walk)
		pupil.position = (_rest[pupil] as Transform3D).origin + Vector3(offset, 0.009 * glance + 0.018 * surprise, 0)
		pupil.scale = Vector3(1.0 + 0.1 * surprise, 1.0, 1.0)
		var flick := idle * pow(maxf(0.0, sin(2.64 * _age + i * 0.7)), 26.0)
		_roll(_ears[i], sign_x * (0.13 * flick + 0.12 * splash + 0.14 * joy - 0.07 * surprise))

		var foot := _feet[i]
		var hand := _hands[i]
		var gait := (walk * _stride - side_step) * sign_x
		foot.position = (_rest[foot] as Transform3D).origin + Vector3(0, maxf(gait, 0.0) * 0.067, gait * 0.083)
		var reach := Vector3(sideways * weight * 0.21, -weight * 0.28, weight * 0.46) if _push else Vector3(0, 0, -gait * 0.05)
		var lifted := maxf(0.0, side_step * sign_x) + leap + paw_up
		var lift := 0.18 * lifted + 0.012 * breath + 0.054 * surprise + 0.03 * splash
		# A short, double paw wave, interrupted immediately by movement.
		var wave := hello if i == 1 else 0.0
		lift += wave * (0.165 + 0.026 * sin((cycle - 5.48) * 17.0))
		_roll(hand, -sign_x * 0.58 * lifted - wave * (0.33 + 0.31 * sin((cycle - 5.48) * 17.0)))
		reach += wave * Vector3(0.083, 0.0, 0.030)
		hand.position = (_rest[hand] as Transform3D).origin + reach + Vector3(sign_x * 0.091 * lifted, lift, 0)
