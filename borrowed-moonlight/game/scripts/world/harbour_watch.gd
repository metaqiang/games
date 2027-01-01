extends Node3D

## The brass meridian faces the returning boat. Only its inner dial and
## the pair of amber bearings rotate. The stone yoke stays on the quay.
const MODEL := preload("res://assets/models/keeper_statue.glb")
const FINISH := preload("res://shaders/harbour_watch.gdshader")
var _coat := ShaderMaterial.new()
var _dial: Node3D
var _rest: Basis
var _respond := 0.0
var _sleeping := false


func _ready() -> void:
	name = "HarbourWatch"
	var model := MODEL.instantiate() as Node3D
	add_child(model)
	_coat.shader = FINISH
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		part.material_override = _coat
	_dial = model.find_child("Armillary", true, false)
	_rest = _dial.basis


func light_beacons(amount: float) -> void:
	_respond = smoothstep(0.0, 1.0, amount)
	_coat.set_shader_parameter("relit", _respond)


func tick(seconds: float, animate: bool) -> void:
	if not animate and _sleeping:
		return
	_sleeping = not animate
	var t := seconds if animate else 0.0
	var sweep := 0.060 * t + (_respond * PI * 0.25 if animate else 0.0)
	_dial.basis = _rest * Basis(Vector3.BACK, sweep)
	_coat.set_shader_parameter("current", 0.086 * sin(t * 0.93))
