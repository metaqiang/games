class_name TimeWeave
extends Node3D

## A rewind and a gate crossing use the same polyline. The knight skips the
## distance on crossing, the echo has to cover it, including every detour.
var hero: PlayerController
var camera: CameraPixelRig
var locks: Array[RelicGem] = []
var marked: Array[RelicGem] = []
var trail := PackedVector3Array()
var route := PackedVector3Array()
var rewinding: bool = false
var echoing: bool = false
var sealed: bool = false
var guard: BossWarden
var passes: int = 0
var _spring_used: bool = false
var _cfg: Dictionary
var _cursor: int = 0
var _step: int = 1
var _speed: float = 0.0
var _recharge: float = 0.0
var _distance: float = 0.0
var _route_length: float = 0.0
var _rewind_pressed: bool = false
var _cross_pressed: bool = false
var _hit: Dictionary = {}
var _origin: Node3D
var _far: Node3D
var _echo: Node3D
var garden := EchoGarden.new()
var _marks: MultiMeshInstance3D
var _memory: MultiMeshInstance3D
var _hint: String = ""


func _ready() -> void:
	_cfg = BalanceDB.data["time_weave"] as Dictionary
	add_child(garden)
	_origin = TimeArt.gate(self, TimeArt.TEAL)
	_far = TimeArt.gate(self, TimeArt.IRIS)
	_echo = TimeArt.ghost(self)
	_marks = TimeArt.footprints(self, TimeArt.TEAL)
	_memory = TimeArt.footprints(self, TimeArt.IRIS)
	GameState.phase_changed.connect(_phase)


func _phase(phase: int) -> void:
	if phase != GameState.Phase.PLAYING:
		_rewind_pressed = false
		_cross_pressed = false


func request_rewind() -> void:
	if GameState.phase == GameState.Phase.PLAYING and not rewinding and not echoing:
		_rewind_pressed = true


func request_cross() -> void:
	if GameState.phase == GameState.Phase.PLAYING and not rewinding and not echoing:
		_cross_pressed = true


func _physics_process(delta: float) -> void:
	if GameState.phase != GameState.Phase.PLAYING or GameState.hitstop_timer > 0.0:
		return
	_recharge = maxf(0.0, _recharge - delta)
	if GameState.using_gamepad and not GameState.auto_test_mode and not GameState.demonstrating:
		if Input.is_action_just_pressed("rewind"):
			request_rewind()
		if Input.is_action_just_pressed("cross_gate"):
			request_cross()
	if rewinding:
		_follow(delta)
	elif not trail.is_empty() or hero.is_on_floor():
		_record()
		if echoing:
			_follow(delta)
		elif _cross_pressed:
			_cross_pressed = false
			_rewind_pressed = false
			_cross()
		elif _rewind_pressed and hero.is_on_floor():
			_rewind_pressed = false
			_rewind()
	if rewinding:
		TimeArt.crumbs(_marks, route, _cursor + 1)
	elif _marks.visible and not trail.is_empty() and Engine.get_physics_frames() % 4 == 0:
		TimeArt.crumbs(_marks, trail, trail.size())
	if not GameState.tutorial:
		_update_hint()


func _record() -> void:
	var p: Vector3 = hero.global_position
	if trail.is_empty():
		trail.append(p)
	var gap: float = trail[-1].distance_to(p)
	if gap >= float(_cfg.sample_distance):
		trail.append(p)
		_distance += gap
	# A sealed route keeps its own marks until the echo has finished.
	if sealed:
		return
	for gem: RelicGem in locks:
		if not is_instance_valid(gem) or gem in marked or gem.is_queued_for_deletion():
			continue
		if (p + Vector3.UP * 0.8).distance_to(gem.global_position) <= float(_cfg.touch_radius):
			trail.append(p)
			marked.append(gem)
			gem.set_marked(true)
			AudioBank.play_sfx("sfx_relic_pickup", 0.0)
			GameState.rumble(0.13, 0.05, 0.08)
	if trail.size() >= int(_cfg.sample_limit) and hero.is_on_floor():
		# Do not expire a mark if the player takes time to explore. Compact
		# older unmarked steps, retaining every turning point near a seal.
		_compact()


func _compact() -> void:
	var out := PackedVector3Array([trail[0]])
	_distance = 0
	for i in range(1, trail.size()):
		var p: Vector3 = trail[i]
		var at_seal: bool = false
		for gem in marked:
			if is_instance_valid(gem) and (p + Vector3.UP * 0.8).distance_to(gem.position) <= float(_cfg.touch_radius):
				at_seal = true
		if i % 2 == 1 and not at_seal and i < trail.size() - 1 and p.distance_to(out[-1]) < 0.9:
			continue
		_distance += out[-1].distance_to(p)
		out.append(p)
	trail = out
	if trail.size() >= int(_cfg.sample_limit):
		# After several hundred metres begin another trail on solid ground.
		# The new start must have been standable, so start a fresh record here.
		if not sealed:
			_clear_marks()
		_reset_trail(hero.global_position)
		GameState.banner_message.emit("trail_reset", [], TimeArt.TEAL)


func _clear_marks() -> void:
	for gem in marked:
		if is_instance_valid(gem) and not gem.is_queued_for_deletion():
			gem.set_marked(false)
	marked.clear()


func _reset_trail(start: Vector3) -> void:
	trail = PackedVector3Array([start])
	_distance = 0


func _rewind() -> void:
	if _recharge > 0:
		GameState.banner_message.emit("charging", [], TimeArt.TEAL)
		return
	if _distance < float(_cfg.min_length):
		GameState.banner_message.emit("walk_first", [], Color.CYAN)
		return
	if not marked.is_empty() and marked.size() != locks.size():
		GameState.banner_message.emit("find_pair", [], Color.PLUM)
		return
	if sealed:
		GameState.banner_message.emit("gate_first", [], Color.PLUM)
		return
	_route_length = _distance
	route = trail.duplicate()
	route.append(hero.global_position)
	garden.preview(route, get_parent())
	_cursor = route.size() - 2
	_step = -1
	_speed = clampf(_distance / float(_cfg.rewind_time), float(_cfg.min_speed), float(_cfg.max_speed))
	camera.frame_route(route, _distance / _speed + 1.36)
	rewinding = true
	hero.rewinding = true
	hero.stop_motion()
	_memory.hide()
	_marks.show()
	_origin.hide()
	_far.position = route[-1]
	_far.show()
	AudioBank.play_sfx("sfx_dash", 0.0)


func _land() -> void:
	hero.rewinding = false
	rewinding = false
	TimeArt.crumbs(_memory, route, route.size())
	_memory.show()
	_origin.position = route[0]
	_origin.show()
	hero.finish_warp(route[0], float(_cfg.arrival_grace))
	_reset_trail(route[0])
	if GameState.current_floor == 1:
		for gem in marked:
			gem.collect()
		if not marked.is_empty():
			locks.clear()
			marked.clear()
	else:
		sealed = not marked.is_empty()
	GameState.rumble(0.25, 0.12, 0.13)
	GameState.rewinds += 1
	if not _spring_used and GameState.route_config().get("disable_traps", false):
		_spring_used = true
		for trap: Node in get_parent().get_children():
			if trap is SpikeTrap:
				(trap as SpikeTrap).freeze()
		GameState.heal_player(int(GameState.route_config().rewind_heal), hero.global_position, true)
		GameState.banner_message.emit("frozen", [], Color.CYAN)


func near_end() -> int:
	if route.is_empty():
		return 0
	var a: float = hero.global_position.distance_to(route[0])
	var b: float = hero.global_position.distance_to(route[-1])
	if minf(a, b) > float(_cfg.gate_radius):
		return 0
	return 1 if a <= b else -1


func _cross() -> void:
	if _recharge > 0:
		return
	_step = near_end()
	if _step == 0:
		GameState.banner_message.emit("need_gate" if not route.is_empty() else "no_gate", [], Color.CYAN)
		return
	if not marked.is_empty() and not sealed:
		GameState.banner_message.emit("finish_path", [], Color.PLUM)
		return
	var from: Vector3 = route[0] if _step == 1 else route[-1]
	var to: Vector3 = route[-1] if _step == 1 else route[0]
	hero.finish_warp(to, float(_cfg.arrival_grace))
	camera.frame_route(route, minf(1.8, 0.55 + _route_length / float(_cfg.echo_speed)))
	camera.snap_to_target()
	_reset_trail(to)
	_echo.position = from
	hero.gate_target = Vector3.ZERO
	_echo.show()
	_cursor = 1 if _step == 1 else route.size() - 2
	_speed = float(_cfg.echo_speed)
	echoing = true
	_hit.clear()
	_recharge = float(_cfg.gate_recharge)
	passes += 1
	GameState.crossings += 1
	AudioBank.play_sfx("sfx_dash", 0.0)
	GameState.rumble(0.12, 0.28, 0.1)
	garden.bloom(guard)
	_sweep(from, from)


func _follow(delta: float) -> void:
	var mover: Node3D = hero if rewinding else _echo
	var left: float = _speed * delta
	while left > 0.0 and _cursor >= 0 and _cursor < route.size():
		var before: Vector3 = mover.global_position
		var target: Vector3 = route[_cursor]
		var distance: float = before.distance_to(target)
		mover.global_position = before.move_toward(target, left)
		if echoing:
			_sweep(before, mover.global_position)
			var v: Vector3 = target - before
			if v.length_squared() > 0.001:
				_echo.rotation.y = atan2(-v.x, -v.z)
		if distance <= left:
			_cursor += _step
		left -= distance
	if _cursor >= 0 and _cursor < route.size():
		return
	if rewinding:
		_land()
	else:
		echoing = false
		_echo.hide()
		if sealed:
			# If a mark moved outside of a sampled segment, never lose its target.
			_clear_marks()
			for i in range(locks.size() - 1, -1, -1):
				if not is_instance_valid(locks[i]) or locks[i].is_queued_for_deletion():
					locks.remove_at(i)
			sealed = false


func _sweep(a: Vector3, b: Vector3) -> void:
	if sealed:
		for gem in marked:
			if not is_instance_valid(gem) or gem.is_queued_for_deletion():
				continue
			var center: Vector3 = gem.global_position - Vector3.UP * 0.8
			var nearest: Vector3 = Geometry3D.get_closest_point_to_segment(center, a, b) if a != b else a
			if center.distance_to(nearest) <= float(_cfg.touch_radius):
				gem.collect()
	# Sweep segments, not just frames. A stationary enemy cannot take more
	# than one hit from the same pass, even on a self-intersecting path.
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(node) or node.is_queued_for_deletion() or _hit.has(node.get_instance_id()):
			continue
		var enemy := node as Node3D
		var p: Vector3 = enemy.global_position
		var point: Vector3 = Geometry3D.get_closest_point_to_segment(p, a, b) if a != b else a
		var radius: float = float(_cfg.boss_radius if node.is_in_group("boss") else _cfg.hit_radius)
		if point.distance_to(p) > radius:
			continue
		_hit[node.get_instance_id()] = true
		if node.is_in_group("boss"):
			guard.break_seal()
		var damage: int = int(_cfg.boss_damage if node.is_in_group("boss") else _cfg.damage)
		damage += int(GameState.route_config().get("echo_bonus", 0))
		enemy.call("take_hit", damage, (p - point).normalized(), true, false)


func _update_hint() -> void:
	var key: String
	if rewinding:
		key = "reverse"
	elif echoing:
		key = "echo"
	elif _recharge > 0 and near_end() != 0:
		key = "charging"
	elif garden.targets() > 0 and near_end() != 0:
		key = "close_garden"
	elif sealed:
		key = "use_gate" if near_end() != 0 else "return_gate"
	elif not marked.is_empty():
		key = "find_pair" if marked.size() < locks.size() else "trace_ready"
	elif not locks.is_empty():
		key = "seek_%d" % GameState.current_floor
	elif not route.is_empty() and near_end() != 0 and passes == 0:
		key = "use_gate"
	elif is_instance_valid(guard) and guard.shielded:
		key = "lure"
	elif GameState.is_shrine_open:
		key = "go_north"
	elif near_end() != 0:
		key = "gate_again"
	elif GameState.boss_active and GameState.relics_collected == GameState.relics_required:
		key = "fight"
	else:
		key = "free_trace" if GameState.garden_count > 0 else "teach_garden"
	if sealed and not echoing:
		hero.gate_target = route[0] if hero.global_position.distance_squared_to(route[0]) < hero.global_position.distance_squared_to(route[-1]) else route[-1]
	if _hint != key:
		_hint = key
		GameState.trace_changed.emit(key)
