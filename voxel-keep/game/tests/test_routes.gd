extends Node

## Verify actual static boxes without enlisting the showcase bot, or changing
## permanent state. Ignore removable crates and enemies in the walkability graph.
const SIDE: int = 47
const NEIGHBORS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
var failures: int = 0
var rooms: int = 0
var targets: int = 0


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("%s seed=%s floor=%d path=%s" % [message, GameState.run_seed_text, GameState.current_floor, GameState.route_id])


func _ready() -> void:
	GameState.auto_test_mode = true
	var layouts: Dictionary = {}
	for n in range(1200):
		GameState.set_run_seed("ROUTE-%04d" % n)
		GameState.reset_run(false)
		var seen: Array[int] = []
		for level in range(1, 4):
			var layout: int = GameState.layout_for(level)
			_check(layout not in seen, "Duplicate layout")
			seen.append(layout)
			if level == 1:
				_check(layout == GameState.make_floor_rng(1).randi() % 3, "Seed preview mismatch")
			else:
				GameState.current_floor = level - 1
				GameState.roll_choices()
				var choices: Array[String] = GameState.offered_blessings.duplicate()
				var routes: Array[String] = GameState.offered_routes.duplicate()
				GameState.roll_choices()
				_check(choices == GameState.offered_blessings and routes == GameState.offered_routes, "Unstable offer")
				_check(choices.size() == 3 and routes.size() == 3, "Incomplete draft")
				for i in range(3):
					_check(choices[i] not in GameState.active_blessings and choices.count(choices[i]) == 1, "Duplicate blessing")
					_check(routes.count(routes[i]) == 1, "Duplicate route")
					_check(choices[i] in BalanceDB.data.draft_pools[i], "Wrong card category")
				GameState.active_blessings.append(choices[n % 3])
		layouts[str(seen)] = true
	_check(layouts.size() == 6, "Not all layout orders can occur")
	for n in range(18):
		GameState.set_run_seed("ROUTE-%04d" % n)
		for level in range(1, 4):
			GameState.reset_run(false)
			GameState.current_floor = level
			var paths: Array = [""] if level == 1 else (BalanceDB.data.routes as Dictionary).keys()
			for path: String in paths:
				GameState.route_id = path
				var arena := KeepArena.new()
				add_child(arena)
				_check_room(arena)
				arena.queue_free()
				await get_tree().process_frame
	print("ROUTE CHECK seeds=1200 orders=", layouts.size(), " rooms=", rooms, " targets=", targets, " failures=", failures)
	get_tree().quit(0 if failures == 0 else 1)


func _cell(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x * 2.0) + 23, roundi(p.z * 2.0) + 23)


func _index(v: Vector2i) -> int:
	return v.x + SIDE * v.y


func _check_room(arena: KeepArena) -> void:
	rooms += 1
	var heights := PackedFloat32Array()
	heights.resize(SIDE * SIDE)
	var sites: Array[Node3D] = []
	var traps: int = 0
	for node: Node in arena.get_children():
		if node is RelicGem or node is ShrineGoal:
			sites.append(node as Node3D)
		if node is SpikeTrap:
			traps += 1
			_check((node as Node3D).position.distance_to(Vector3(0,0,3.6)) > 2.0, "Trap in teaching lane")
		if not node is StaticBody3D or node is BreakableCrate:
			continue
		var body := node as StaticBody3D
		var shape := body.get_child(0) as CollisionShape3D
		if shape == null or not shape.shape is BoxShape3D:
			continue
		var box := shape.shape as BoxShape3D
		var half: Vector3 = box.size / 2.0
		var center: Vector3 = body.position + shape.position
		var blocked: bool = body.name.begins_with("Pillar") or body.name.begins_with("Torch")
		if blocked:
			half += Vector3(0.36, 0.0, 0.36)
		var lo := _cell(center - half)
		var hi := _cell(center + half)
		for z in range(maxi(lo.y, 0), mini(SIDE, hi.y + 1)):
			for x in range(maxi(lo.x, 0), mini(SIDE, hi.x + 1)):
				var k: int = x + z * SIDE
				heights[k] = maxf(heights[k], 99.0 if blocked else center.y + half.y)
	var desired: int = int(BalanceDB.get_floor_cfg(GameState.current_floor).spike_count) + int(GameState.route_config().get("extra_traps", 0))
	_check(traps == desired, "Trap budget")
	_check(sites.size() == GameState.relics_required + 1, "Wrong site count")
	_check(arena.has_node("EastBridge") == bool(GameState.route_config().get("side_bridges", false)), "Bridge mismatch")
	var start := _cell(arena.player.position)
	var queue: Array[Vector2i] = [start]
	var used := PackedByteArray()
	used.resize(SIDE * SIDE)
	used[_index(start)] = 1
	var read: int = 0
	while read < queue.size():
		var pos: Vector2i = queue[read]
		read += 1
		for step: Vector2i in NEIGHBORS:
			var q: Vector2i = pos + step
			if q.x < 0 or q.y < 0 or q.x >= SIDE or q.y >= SIDE:
				continue
			var k: int = _index(q)
			if used[k] or heights[k] - heights[_index(pos)] > 1.21:
				continue
			used[k] = 1
			queue.append(q)
	for site: Node3D in sites:
		targets += 1
		var k: int = _index(_cell(site.position))
		_check(used[k] == 1, "Unreachable site " + site.name)
		var elevation: float = 0.85 if site is RelicGem else 0.0
		_check(absf(heights[k] + elevation - site.position.y) < 0.06, "Site elevation " + site.name)
