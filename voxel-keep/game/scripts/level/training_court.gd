class_name TrainingCourt
extends Node3D

## Read the same contacts, paths, attacks and unlocks as an ordinary run.
## Recording the result of a crossing (not a key press) also handles backtracking.
var _arena: KeepArena
var _hero: PlayerController
var _weave: TimeWeave
var _step: String = ""
var _passes: int = 0
var _after_blue: bool = false
var _dashed: bool = false
var _enclosed: bool = false
var _corner: Vector3
var _target: Vector3
var _ring: MeshInstance3D
var _trap: SpikeTrap
var _route_marks: MultiMeshInstance3D


func _ready() -> void:
	_arena = get_parent() as KeepArena
	_hero = _arena.player
	_weave = _arena.weave
	_ring = TimeArt.ring(self, 1.9, Color("#ffcf66"), false)
	if GameState.current_floor == 2:
		_trap = _arena.get_node("TrainingTrap") as SpikeTrap
		var a: Vector3 = _hero.position
		var b: Vector3 = _weave.locks[0].position
		var c: Vector3 = _weave.locks[1].position
		_corner = Vector3(c.x, 0.0, a.z)
		# Gold dotted U shows the three sides to walk. The crossing supplies the fourth.
		var marks := PackedVector3Array()
		for leg: Vector3 in [b, c, _corner]:
			var length: int = ceili(a.distance_to(leg) / 0.62)
			for i in range(length):
				var point: Vector3 = a.lerp(leg, float(i) / length)
				marks.append(Vector3(point.x, 0, point.z))
			a = leg
		_route_marks = TimeArt.footprints(self, Color("#ffd56c"))
		TimeArt.crumbs(_route_marks, marks, marks.size())
	if GameState.demonstrating:
		var demo := LessonDemo.new()
		demo.arena = _arena
		demo.stalled.connect(GameState.end_demo.bind(false))
		add_child(demo)
	_update_step()


func _physics_process(_delta: float) -> void:
	if GameState.phase != GameState.Phase.PLAYING or _arena.is_queued_for_deletion():
		return
	if _hero.dash_timer > 0:
		_dashed = true
	if _passes != _weave.passes:
		_passes = _weave.passes
		if _weave.locks.is_empty():
			_after_blue = true
		if _trap and EchoGarden.encloses(_weave.garden.outline, _trap.position):
			_enclosed = true
	if is_instance_valid(_arena.boss) and not _arena.boss.shielded and not _arena.boss.is_physics_processing():
		_arena.boss.set_physics_process(true)
	_update_step()


func _update_step() -> void:
	_target = Vector3.ZERO
	var next: String = _objective()
	_hero.gate_target = _target
	_ring.visible = _target != Vector3.ZERO and next not in ["gate", "warp", "seal", "harvest", "combat", "parry", "slam"]
	if _ring.visible:
		_ring.position = _target + Vector3.UP * 0.105
	if _route_marks:
		_route_marks.visible = not _enclosed and not _weave.sealed and not _weave.rewinding
	if next != _step:
		_step = next
		GameState.lesson_changed.emit(_step)


func _objective() -> String:
	if _weave.rewinding:
		return "reverse"
	if _weave.echoing:
		return "echo_%d" % GameState.current_floor
	if _weave.sealed:
		return _to_gate("harvest" if _trap else "seal")
	if GameState.current_floor == 1:
		if _seek_gold("EmberRelic_2"):
			return "gold"
		var crate := _arena.get_node_or_null("TrainingCrate") as BreakableCrate
		if crate:
			_target = crate.position
			return "crate"
		if not _weave.locks.is_empty():
			if not _weave.marked.is_empty():
				return "blue_q"
			_target = _weave.locks[0].position - Vector3.UP * 0.85
			return "blue"
		if not _after_blue:
			return _to_gate("warp")
		if not _dashed:
			_target = Vector3(0, 0, -2.7)
			return "dash"
	elif GameState.current_floor == 2:
		if not _weave.locks.is_empty():
			for gem: RelicGem in _weave.locks:
				if not gem.imprinted:
					_target = gem.position - Vector3.UP * 0.85
					return "violet" if _weave.marked.is_empty() else "pair"
			_target = _corner
			if _hero.position.distance_to(_corner) > 1.2 and not _enclosed:
				return "corner"
			return "loop_q"
		if not _enclosed:
			_target = _trap.position
			return "redraw"
	else:
		if _arena.has_node("TrainingMage") and GameState.parries_landed == 0 and _weave.marked.is_empty():
			_target = (_arena.get_node("TrainingMage") as EnemyMage).position
			return "parry"
		if _seek_gold("EmberRelic_2"):
			return "gold"
		if not _weave.locks.is_empty():
			if not _weave.marked.is_empty():
				return "boss_q"
			_target = _weave.locks[0].position - Vector3.UP * 0.85
			return "warden"
		if GameState.boss_active:
			_target = _arena.boss.position
			if _arena.boss.shielded:
				return "retry_shield"
			if _arena.boss._slam_windup > 0:
				return "slam"
			return "combat"
	GameState.finish_lesson()
	if _seek_gold("EmberRelic_3"):
		return "garden_gold" if _trap else "jump"
	_target = _arena.shrine.position
	return "gate" if _hero.position.y > 1.3 else "stairs"


func _seek_gold(node_name: String) -> bool:
	var gold := _arena.get_node_or_null(node_name) as RelicGem
	if not is_instance_valid(gold) or gold.is_queued_for_deletion():
		return false
	_target = gold.position - Vector3.UP * 0.85
	return true


func _to_gate(instruction: String) -> String:
	var start: Vector3 = _weave.route[0]
	var end: Vector3 = _weave.route[-1]
	_target = start if _hero.position.distance_to(start) <= _hero.position.distance_to(end) else end
	return instruction if _weave.near_end() != 0 else "return_gate"
