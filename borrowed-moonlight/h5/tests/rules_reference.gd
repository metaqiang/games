extends SceneTree

# The test harness copies only these two data sources into a temporary
# project. Never start the desktop scene or touch the player's saves.
const EngineRules = preload("res://puzzle_engine.gd")
const KEYS := "URDLQE"


func snapshot(g: Dictionary) -> Dictionary:
	var blocked: Array = []
	var windows: Array = []
	var air: Array = []
	var rays := EngineRules.trace(g, 0, blocked, windows, air)
	return {
		"position_key": EngineRules.position_key(g),
		"rays": rays, "blocked": blocked, "windows": windows, "air": air,
		"mirror": EngineRules.mirror_cell(g.worlds[0]), "bridge": g.worlds[0].bridge,
	}


func _initialize() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://levels.json"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 224811
	for level: Dictionary in data.levels:
		var g := EngineRules.initial(level)
		var states: Array[Dictionary] = [g]
		var file := FileAccess.open("res://%d.ndjson" % int(level.id), FileAccess.WRITE)
		file.store_line(JSON.stringify([g, snapshot(g)]))
		# Every official prefix tests all possible inputs, including rejections.
		for world_key: String in String(level.solution):
			var next: Dictionary = {}
			for screen: String in KEYS:
				var key := EngineRules.screen_to_world_key(g, screen)
				var op := EngineRules.command_for(g, key)
				file.store_line(JSON.stringify([screen, key, op, snapshot(op.state) if op.has("state") else null]))
				if key == world_key:
					next = op
			g = next.state
			states.append(g)
		# Also exercise sequences off the optimal path, with deterministic restarts.
		for segment in 8:
			var start := rng.randi_range(0, states.size() - 2)
			g = states[start]
			for j in 16:
				var screen := KEYS.substr(rng.randi_range(0, KEYS.length() - 1), 1)
				var key := EngineRules.screen_to_world_key(g, screen)
				var op := EngineRules.command_for(g, key)
				file.store_line(JSON.stringify([screen, key, op, snapshot(op.state) if op.has("state") else null, start if j == 0 else -1]))
				if op.has("state"):
					g = op.state
				if EngineRules.remaining(g) == 0:
					break
		file.close()
	quit()
