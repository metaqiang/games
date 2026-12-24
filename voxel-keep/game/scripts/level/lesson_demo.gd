class_name LessonDemo
extends Node

## Drive the real knight through one fresh courtyard. Only input is simulated:
## pickups, timing, the gate path, hits and the exit all use the normal rules.
signal stalled

enum Beat {
	APPROACH_CRATE, SMASH, PARRY, GOLD, FIRST_MARK, SECOND_MARK, CLOSE_U,
	REWIND, CROSS, ECHO, DASH, DODGE, DUEL, STAIRS, CLIMB, EXIT,
}

var arena: KeepArena
var _hero: PlayerController
var _weave: TimeWeave
var _beat: Beat
var _wait: float = 1.2
var _elapsed: float = 0.0


func _ready() -> void:
	_hero = arena.player
	_weave = arena.weave
	_hero.external_input_enabled = true
	# Feed the knight and the weave before they consume this tick's input.
	process_physics_priority = -1
	match GameState.current_floor:
		1: _beat = Beat.APPROACH_CRATE
		2: _beat = Beat.FIRST_MARK
		3: _beat = Beat.PARRY


func _advance(next: Beat, pause: float = 0.8) -> void:
	_hero.external_move = Vector2.ZERO
	_beat = next
	_wait = pause
	_elapsed = 0.0


func _physics_process(delta: float) -> void:
	if not GameState.demonstrating or GameState.phase != GameState.Phase.PLAYING or GameState.hitstop_timer > 0:
		return
	_hero.external_move = Vector2.ZERO
	if _wait > 0.0:
		_wait -= delta
		return
	_elapsed += delta
	if _elapsed > 10.0:
		set_physics_process(false)
		stalled.emit()
		return
	match _beat:
		Beat.APPROACH_CRATE:
			var crate := arena.get_node("TrainingCrate") as BreakableCrate
			if _walk_to(crate.position + Vector3.BACK * 1.7):
				_advance(Beat.SMASH)
		Beat.SMASH:
			if arena.has_node("TrainingCrate"):
				_hero.external_attack_pressed = true
			else:
				_advance(Beat.FIRST_MARK)
		Beat.PARRY:
			if not arena.has_node("TrainingMage"):
				_advance(Beat.GOLD)
			else:
				_parry()
		Beat.GOLD:
			if GameState.relics_collected > 0:
				_advance(Beat.FIRST_MARK)
			else:
				_hero.external_move = Vector2.UP
		Beat.FIRST_MARK:
			if _walk_to(_weave.locks[0].position):
				_advance(Beat.SECOND_MARK if _weave.locks.size() > 1 else Beat.REWIND, 1.1)
		Beat.SECOND_MARK:
			if _walk_to(_weave.locks[1].position):
				_advance(Beat.CLOSE_U, 1.1)
		Beat.CLOSE_U:
			var end: Vector3 = _weave.locks[1].position
			end.z = _weave.trail[0].z
			if _walk_to(end):
				_advance(Beat.REWIND, 1.1)
		Beat.REWIND:
			if _weave.rewinding:
				return
			if _weave.route.is_empty():
				_weave.request_rewind()
			else:
				_advance(Beat.CROSS, 1.1)
		Beat.CROSS:
			if _weave.passes == 0:
				_weave.request_cross()
			else:
				_advance(Beat.ECHO, 0.0)
		Beat.ECHO:
			if not _weave.echoing:
				match GameState.current_floor:
					1: _advance(Beat.DASH)
					2: _advance(Beat.STAIRS, 1.1)
					3: _advance(Beat.DODGE, 0.0)
		Beat.DASH:
			_advance(Beat.STAIRS, 0.55)
			_hero.external_move = Vector2.UP
			_hero.external_dash_pressed = true
		Beat.DODGE:
			# Even a high-damage build should show how to jump the first shockwave.
			var windup: float = arena.boss._slam_windup
			if _hero.is_on_floor() and windup > 0.0 and windup < 0.22:
				_hero.external_jump_pressed = true
				_advance(Beat.DUEL, 0.8)
		Beat.DUEL:
			if GameState.boss_defeated_on_floor:
				_advance(Beat.STAIRS)
			else:
				_duel()
		Beat.STAIRS:
			# Line up with the middle of the stairs, out of reach of either brazier.
			if _walk_to(Vector3(0.0, 0.0, -3.0)):
				_advance(Beat.CLIMB)
		Beat.CLIMB:
			if _hero.is_on_floor() and _hero.position.y < arena.shrine.position.y - 0.1:
				_hero.external_jump_pressed = true
			if _walk_to(arena.shrine.position + Vector3.BACK * 2.6) and GameState.is_shrine_open:
				_advance(Beat.EXIT, 1.0)
		Beat.EXIT:
			_walk_to(arena.shrine.position)


func _walk_to(target: Vector3) -> bool:
	# Let friction finish each leg instead of overshooting when wearing Sky Boots.
	var gap := Vector2(target.x - _hero.position.x, target.z - _hero.position.z)
	var speed: float = maxf(0.0, Vector2(_hero.velocity.x, _hero.velocity.z).dot(gap.normalized()))
	var decel: float = PlayerController.GROUND_DECEL if _hero.is_on_floor() else PlayerController.AIR_ACCEL
	if gap.length() <= 0.12 + speed * speed / (2.0 * decel):
		return true
	_hero.external_move = gap.normalized()
	return false


func _parry() -> void:
	for node: Node in get_tree().get_nodes_in_group("projectiles"):
		var orb := node as FireballProjectile
		if orb != null and not orb.is_deflected and orb.position.distance_to(_hero.position) < 2.2:
			_hero.external_attack_pressed = true
			return


func _duel() -> void:
	var boss: BossWarden = arena.boss
	var gap: Vector3 = boss.position - _hero.position
	gap.y = 0.0
	if gap.length() > 2.5:
		_hero.external_move = Vector2(gap.x, gap.z).normalized()
	if gap.length() < 2.9 and _hero.attack_cooldown_timer <= 0.0:
		_hero.external_attack_pressed = true
