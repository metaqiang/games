extends Node3D

## The keeper is bolted to the outer quay. Rotate the joints in their
## Blender-authored frames so its tilted mask can blink at any bearing.
const MODEL := preload("res://assets/models/keeper_statue.glb")
const FINISH := preload("res://shaders/harbour_watch.gdshader")
var _coat := ShaderMaterial.new()
var _head: Node3D
var _left: Node3D
var _right: Node3D
var _eyes: Node3D
var _tail: Node3D
var _rest: Transform3D
var _respond := 0.0
var _sleeping := false


func _ready() -> void:
	name = "HarbourWatch"
	var model := MODEL.instantiate() as Node3D
	add_child(model)
	_coat.shader = FINISH
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		part.material_override = _coat
	_head = model.find_child("VisorPivot", true, false)
	_rest = _head.transform
	_left = _head.get_node("ReceiverL")
	_right = _head.get_node("ReceiverR")
	_eyes = _head.get_node("Lids")
	_tail = model.find_child("Rudder", true, false)


func light_beacons(amount: float) -> void:
	_respond = smoothstep(0.0, 1.0, amount)
	_coat.set_shader_parameter("relit", _respond)


static func _beat(t: float, at: float, width: float) -> float:
	return 1.0 - smoothstep(width * 0.10, width, absf(t - at))


func tick(seconds: float, animate: bool) -> void:
	if not animate and _sleeping:
		return
	_sleeping = not animate
	var t := seconds if animate else 0.0
	var beat := fposmod(t, 13.8)
	var blink := _beat(beat, 2.45, 0.15) + _beat(beat, 6.24, 0.16) + _beat(beat, 6.57, 0.12) + _beat(beat, 11.37, 0.16)
	var breath := sin(1.66 * t + 0.24 * sin(0.62 * t))
	var look := _beat(beat, 4.49, 1.78) - _beat(beat, 9.28, 1.94)
	var nod := _respond if animate else 0.0
	var pose := _rest
	pose.origin.y += 0.029 * breath + 0.044 * nod
	pose.basis = Basis(Vector3.UP, 0.18 * look) * _rest.basis * Basis.from_euler(Vector3(
		-0.03 * breath - 0.085 * nod, 0.0, 0.087 * look + 0.022 * sin(t * 0.91)))
	_head.transform = pose
	_eyes.scale.y = 1.0 - 0.928 * blink
	_left.rotation.z = 0.23 * _beat(beat, 3.69, 0.26) + 0.18 * _beat(beat, 4.04, 0.23)
	_right.rotation.z = -0.28 * _beat(beat, 8.19, 0.33) - 0.11 * nod
	_tail.rotation.y = 0.085 * sin(t * 1.51) + 0.082 * look
	_coat.set_shader_parameter("current", 0.065 * breath + 0.19 * absf(look))
