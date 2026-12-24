class_name EchoGarden
extends Node3D

## The path is one edge of the garden. A portal jump closes the open edge.
## Even-odd fill also handles a figure eight, without an invalid triangulation.
var outline := PackedVector2Array()
var _bed: MultiMeshInstance3D
var _pending: Array[Node3D] = []


func _ready() -> void:
	_bed = MultiMeshInstance3D.new()
	_bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tiles := MultiMesh.new()
	tiles.transform_format = MultiMesh.TRANSFORM_3D
	var pebble := PlaneMesh.new()
	pebble.size = Vector2(0.35, 0.35)
	pebble.material = TimeArt.glow(Color("#73ffca"), 0.18)
	tiles.mesh = pebble
	_bed.multimesh = tiles
	add_child(_bed)


static func boundary(path: PackedVector3Array) -> PackedVector2Array:
	var polygon := PackedVector2Array()
	for v: Vector3 in path:
		var p := Vector2(v.x, v.z)
		if polygon.is_empty() or polygon[-1].distance_squared_to(p) > 0.00001:
			polygon.append(p)
	return polygon


static func encloses(polygon: PackedVector2Array, at: Vector3) -> bool:
	# Do not count straight segments or targets that lie on a doubled-back edge.
	if polygon.size() < 3:
		return false
	var p := Vector2(at.x, at.z)
	if not Geometry2D.is_point_in_polygon(p, polygon):
		return false
	for i in range(polygon.size()):
		var a: Vector2 = polygon[i - 1]
		var b: Vector2 = polygon[i]
		if a != b and p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < 0.0001:
			return false
	return true


func preview(path: PackedVector3Array, arena: Node) -> void:
	outline = boundary(path)
	_pending.clear()
	_bed.hide()
	var platforms: Array[StaticBody3D] = []
	for child: Node in arena.get_children():
		if child is StaticBody3D and ("Step" in child.name or "Bridge" in child.name or "Platform" in child.name or "Terrace" in child.name):
			platforms.append(child as StaticBody3D)
		var trap: bool = child is SpikeTrap and not (child as SpikeTrap).dormant
		var gold: bool = child is RelicGem and not (child as RelicGem).time_locked
		if (trap or gold) and encloses(outline, (child as Node3D).position):
			_pending.append(child as Node3D)
	if outline.size() < 3:
		return
	var dots := PackedVector3Array()
	for row in range(-24, 24):
		var z: float = row * 0.5 + 0.25
		var xs := PackedFloat32Array()
		for i in range(outline.size()):
			var a: Vector2 = outline[i - 1]
			var b: Vector2 = outline[i]
			if (a.y > z) != (b.y > z):
				xs.append(lerpf(a.x, b.x, (z - a.y) / (b.y - a.y)))
		xs.sort()
		for pair in range(1, xs.size(), 2):
			for j in range(ceili((xs[pair-1] - 0.25) * 2.0), ceili((xs[pair] - 0.25) * 2.0)):
				var pos := Vector3(j * 0.5 + 0.25, 0.066, z)
				for plinth: StaticBody3D in platforms:
					var box := (plinth.get_child(0) as CollisionShape3D).shape as BoxShape3D
					if absf(pos.x - plinth.position.x) < box.size.x * 0.5 and absf(z - plinth.position.z) < box.size.z * 0.5:
						pos.y = maxf(pos.y, plinth.position.y + box.size.y * 0.5 + 0.066)
				dots.append(pos)
	_bed.multimesh.instance_count = dots.size()
	for i in range(dots.size()):
		_bed.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, dots[i]))
	_bed.visible = not dots.is_empty()


func targets() -> int:
	return _pending.size()


func bloom(boss: BossWarden) -> void:
	var count: int = 0
	for node: Node3D in _pending:
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node is RelicGem:
			(node as RelicGem).collect()
			count += 1
		elif node is SpikeTrap and not (node as SpikeTrap).dormant:
			(node as SpikeTrap).freeze()
			count += 1
	_pending.clear()
	if count > 0:
		GameState.garden_count += count
		GameState.banner_message.emit("bloom", [count], TimeArt.TEAL)
	if is_instance_valid(boss) and boss.shielded and encloses(outline, boss.position):
		boss.break_seal()
	_bed.hide()
