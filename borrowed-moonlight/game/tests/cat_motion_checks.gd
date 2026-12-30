extends RefCounted


static func _check_eyes(cat: SproutActor, expected: Node3D, pose: String, failed: Array[String]) -> void:
	cat._process(0.0)
	for eyes: Node3D in [cat._eyes, cat._effort, cat._smile]:
		if eyes.is_visible_in_tree() != (eyes == expected):
			failed.append("wrong %s visibility during %s" % [eyes.name, pose])


## Run from test_motion after the tree is ready. Sample a motion at chosen
## instants with an isolated lens, without depending on the display rate.
static func verify() -> int:
	var failed: Array[String] = []
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var tree := Engine.get_main_loop() as SceneTree
	var host := tree.current_scene if tree.current_scene else tree.root
	host.add_child(viewport)
	var lens := Camera3D.new()
	viewport.add_child(lens)
	lens.current = true
	lens.rotation_degrees.x = -59
	var cat := SproutActor.new()
	viewport.add_child(cat)
	var head := cat.find_child("Head", true, false) as Node3D
	var was_reduced := bool(GameData.prefs.reduced)
	GameData.prefs.reduced = false
	cat._process(0.0)
	var rest := head.global_transform
	for direction: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		cat.set_motion(direction.x, direction.z, true, 0.5, false, false)
		cat._process(0.0)
		var gaze := head.global_basis.z.normalized() - rest.basis.z.normalized()
		if gaze.dot(direction) < 0.05:
			failed.append("missing directional pose %s" % direction)

	_check_eyes(cat, cat._eyes, "walking", failed)
	cat.set_motion(1, 0, true, 0.5, true, false)
	_check_eyes(cat, cat._effort, "pushing", failed)
	cat.set_motion(1, 0, true, 1.0, true, false)
	_check_eyes(cat, cat._eyes, "push release", failed)
	# Rewinding through the same contact must restore the effort pose.
	cat.set_motion(1, 0, true, 0.5, true, false)
	_check_eyes(cat, cat._effort, "reverse push", failed)
	cat.set_motion(1, 0, true, 0.5, true, true)
	_check_eyes(cat, cat._smile, "winning push", failed)
	cat.set_motion(1, 0, true, 0.5, true, false, 1.0)
	_check_eyes(cat, cat._eyes, "climbing", failed)
	cat.set_motion(1, 0, true, 0.29, true, false, 0.0, 1.0, 0.65)
	_check_eyes(cat, cat._eyes, "light push onset", failed)
	cat.set_motion(1, 0, true, 0.29, true, false, 0.0, 1.0, 1.25)
	_check_eyes(cat, cat._effort, "heavy push onset", failed)

	var start := Vector3.ZERO
	var top := Vector3(1, 1, 0)
	var climb := BoardRenderer3D._ledge_pose(start, top, 0.32)
	var drop := BoardRenderer3D._ledge_pose(top, start, 0.49)
	if climb.pos.y <= 0.4 or climb.pos.x >= 0.4:
		failed.append("kitten crossed the step before lifting")
	if drop.pos.y < 1.0 or drop.pos.x >= 0.5:
		failed.append("kitten dropped through the edge")
	for i in 21:
		var t := i / 20.0
		for pose: Dictionary in [BoardRenderer3D._ledge_pose(start, top, t), BoardRenderer3D._ledge_pose(top, start, t)]:
			if pose.pos.y < pose.ground - 0.001:
				failed.append("paws clipped at %.2f" % t)

	cat.set_motion(1, 0, true, 0.88, false, false, -1.0)
	cat._process(0.0)
	if head.global_position.y >= rest.origin.y:
		failed.append("missing landing compression")
	cat.set_motion(1, 0, true, 1.0, false, false, -1.0)
	cat._process(0.0)
	if not head.global_transform.is_equal_approx(rest):
		failed.append("pose did not settle")
	GameData.prefs.reduced = true
	cat.set_motion(1, 0, true, 0.5, true, false)
	_check_eyes(cat, cat._eyes, "reduced motion push", failed)
	cat.set_motion(1, 0, true, 0.35, true, false, 1.0)
	cat._process(0.0)
	if not head.global_transform.is_equal_approx(rest):
		failed.append("reduced motion changed pose")
	GameData.prefs.reduced = was_reduced
	viewport.free()
	for issue in failed:
		printerr("Cat motion: ", issue)
	return failed.size()
