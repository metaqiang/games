extends Control

## Seven short, self-contained scenes. No campaign boards, save slots,
## hints, audio manager or player input are involved in this viewport.
const EXAMPLES := {
	1: {"map": ["##.B.", "@G...", "..##."], "door": "D",
		"inside": ["...", ".1.", "..."], "light": "window",
		"relief": ["00010", "00000", "00000"], "actions": "RR"},
	3: {"map": ["..###..", "@B.O#O1", "...##.."], "actions": "RR"},
	4: {"map": ["..###..", ".B.M1..", "@.###.."], "actions": "UR"},
	5: {"map": ["T.1.#", "#####", "@...B"], "actions": "RRR"},
	6: {"map": ["=#B##", ".####", "1#=@.", "###.."], "light": "ferry",
		"relief": ["00200", "00000", "00000", "00000"], "actions": "LED", "height": 6.6, "focus": 0.95},
	# The blast breaks the pillar. The crystal lands beside a third
	# flame which was outside the explosion's eight neighbouring cells.
	7: {"map": ["##.1B1", "@!....", "#..1.#"],
		"relief": ["000010", "000020", "000000"], "actions": "RRR", "height": 5.2},
	8: {"map": ["#...#", "@BII.", "#...1"], "moon": [7, 8], "actions": "ERQR", "height": 5.85},
}
const DURATION := {"orbit": 0.82, "blast": 1.05, "walk": 0.37, "push": 0.46}
const LOOP_SECONDS := 5.0

var island := -1
var _scene := SubViewport.new()
var _camera := Camera3D.new()
var _board := BoardRenderer3D.new()
var _phases: Array[Dictionary] = []
var _phase := 0
var _elapsed := 0.0
var _still := false
var _opacity := 1.0
var _accent := Color.WHITE


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_scene.name = "PreviewScene"
	_scene.own_world_3d = true
	_scene.transparent_bg = true
	_scene.gui_disable_input = true
	_scene.size = Vector2i(440, 192)
	_scene.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_scene)
	_scene.add_child(_camera)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.current = true
	_camera.environment = Environment.new()
	_camera.environment.background_mode = Environment.BG_COLOR
	_camera.environment.background_color = Color.TRANSPARENT
	_camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_camera.environment.ambient_light_color = Color("#c0d6ff")
	_camera.environment.ambient_light_energy = 0.63
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-52, -26, 0)
	key.light_energy = 1.15
	key.light_color = Color("#f5f6ff")
	key.light_specular = 0.35
	_scene.add_child(key)
	_board.name = "PreviewBoard"
	_scene.add_child(_board)
	stop()


func stop() -> void:
	hide()
	set_process(false)
	_scene.process_mode = Node.PROCESS_MODE_DISABLED
	_scene.render_target_update_mode = SubViewport.UPDATE_DISABLED
	island = -1


func show_island(id: int, bounds: Rect2) -> void:
	position = bounds.position
	size = bounds.size
	accessibility_name = GameData.preview_title(id)
	queue_redraw()
	if island == id and _still == bool(GameData.prefs.reduced):
		return
	island = id
	_still = bool(GameData.prefs.reduced)
	_accent = Color(GameData.get_island(id).highlight).lerp(Color.WHITE, 0.42)
	_camera.size = float(EXAMPLES[id].get("height", 4.6))
	var target := Vector3.UP * float(EXAMPLES[id].get("focus", 0.18))
	_camera.position = target + Vector3(1.75, 12.5, 8.5)
	_camera.look_at(target)
	_phases = sequence(id)
	if _phases.is_empty():
		stop()
		return
	_phase = 0
	_elapsed = 0.0
	_opacity = 1.0 if _still else 0.0
	_board.rotation.y = 0.0
	_board.rebuild_for_level(_phases[0].state, island)
	_scene.render_target_update_mode = SubViewport.UPDATE_ONCE if _still else SubViewport.UPDATE_WHEN_VISIBLE
	_scene.process_mode = Node.PROCESS_MODE_DISABLED if _still else Node.PROCESS_MODE_INHERIT
	set_process(not _still)
	show()


static func sequence(id: int) -> Array[Dictionary]:
	var clip: Dictionary = EXAMPLES[id]
	var state := PuzzleEngine.initial(clip)
	var frames: Array[Dictionary] = [{"state": state, "seconds": 0.78}]
	for key: String in String(clip.actions):
		var op := PuzzleEngine.command_for(state, key)
		if op.has("error"):
			push_error("Illegal preview action %s on island %d" % [key, id])
			return []
		var arrived: Dictionary = op.get("arrived", op.state)
		var first: Dictionary = op.warp.transit if op.has("warp") else arrived
		var motion := op.duplicate()
		motion.before = state
		var duration := float(DURATION.get(op.type, 0.45))
		for move: Dictionary in op.moves:
			duration += 0.14 * float(move.get("glide", 0))
		frames.append({"state": first, "motion": motion, "seconds": duration})
		if op.has("warp"):
			var warp: Dictionary = op.warp.duplicate()
			warp.type = "warp"
			warp.before = first
			frames.append({"state": arrived, "motion": warp, "seconds": 0.52})
		# Each vignette has at most one wave. Leave a beat for players to
		# follow the reflection before the receiving flame shrinks away.
		if op.has("auto"):
			var wave: Dictionary = op.auto.frames[0]
			frames.append({"state": arrived, "motion": {"type": "link", "frame": wave}, "seconds": 0.32})
			frames.append({"state": arrived, "motion": {"type": "pulse", "frame": wave}, "seconds": 0.39})
		state = op.state
		frames.append({"state": state, "seconds": 0.21})
	frames[-1].seconds = 1.10
	# Keep the pace of each action relative to the other beats in its clip.
	var total := 0.0
	for frame: Dictionary in frames:
		total += float(frame.seconds)
	for frame: Dictionary in frames:
		frame.seconds *= LOOP_SECONDS / total
	return frames


func _process(delta: float) -> void:
	_elapsed += minf(delta, 0.10)
	var phase := _phases[_phase]
	if _elapsed >= phase.seconds:
		_elapsed -= float(phase.seconds)
		_phase = (_phase + 1) % _phases.size()
		phase = _phases[_phase]
	var t := _elapsed / float(phase.seconds)
	var motion: Dictionary = phase.get("motion", {})
	var pose: Dictionary = phase.state
	var turn := float(pose.view)
	if motion.get("type") == "orbit":
		turn -= float(motion.spin) * (1.0 - smoothstep(0.0, 1.0, t))
	elif motion.get("type") == "warp" and t < 0.5:
		pose = motion.before
	_board.rotation.y = turn * PI * 0.5
	_board.sync_state(pose, motion, t, false)
	_opacity = 1.0
	if _phase == 0:
		_opacity = smoothstep(0.0, 0.16, _elapsed)
	elif _phase == _phases.size() - 1:
		_opacity = 1.0 - smoothstep(0.82, 1.0, t)
	queue_redraw()


func _draw() -> void:
	if island < 0:
		return
	var face := UITheme.get_font()
	var unit := size.x / 174.0
	var caption := GameData.preview_title(island)
	var pixels := maxi(12, roundi(12.0 * unit))
	var width := face.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
	var fit := minf(1.0, (size.x - 16.0 * unit) / maxf(1.0, width))
	for i in 6:
		var pad := Vector2(i * 1.5 + 1, i + 1) * unit
		draw_rect(Rect2(pad, size - pad * 2.0), Color("#05132d", 0.24))
	for side: int in [-1, 1]:
		var corner := Vector2(1 if side == 1 else size.x - 1, 1)
		draw_rect(Rect2(corner, Vector2(side * 16 * unit, 1)), Color(_accent, 0.75))
		draw_rect(Rect2(corner, Vector2(1, 8 * unit)), Color(_accent, 0.75))
	var image := Rect2(Vector2.ZERO, Vector2(size.x, size.y - 19.0 * unit))
	draw_texture_rect(_scene.get_texture(), image, false, Color(1, 1, 1, _opacity))
	draw_set_transform(Vector2((size.x - width * fit) * 0.5, size.y - 7.0 * unit).round(), 0.0, Vector2(fit, 1.0))
	draw_string(face, Vector2.DOWN, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, Color("#041127"))
	draw_string(face, Vector2.ZERO, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, _accent)
