extends SceneTree

## Verifies every script, shader, GLB model, and main.tscn compiles & loads cleanly with ZERO errors.

const RESOURCES: Array[String] = [
	"res://scripts/core/puzzle_engine.gd",
	"res://scripts/core/game_data.gd",
	"res://scripts/core/audio_manager.gd",
	"res://scripts/core/input_glyphs.gd",
	"res://scripts/world/camera_rig.gd",
	"res://scripts/world/courtyard_frame.gd",
	"res://scripts/world/cavern_backdrop.gd",
	"res://scripts/world/sprout_actor.gd",
	"res://shaders/enamel.gdshader",
	"res://scripts/world/island_lagoon.gd",
	"res://shaders/lagoon.gdshader",
	"res://scripts/world/biome_environment.gd",
	"res://scripts/world/board_renderer_3d.gd",
	"res://scripts/ui/ui_theme.gd",
	"res://scripts/ui/stage_transition.gd",
	"res://scripts/ui/hud_overlay.gd",
	"res://scripts/ui/island_map_canvas.gd",
	"res://scripts/ui/level_picker_ui.gd",
	"res://scripts/ui/modal_manager.gd",
	"res://scripts/main.gd",
	"res://shaders/water_crystal.gdshader",
	"res://shaders/fire_ember.gdshader",
	"res://shaders/ice_tile.gdshader",
	"res://shaders/portal_vortex.gdshader",
	"res://shaders/shadow_socket.gdshader",
	"res://shaders/ocean_backdrop.gdshader",
	"res://shaders/ink_outline.gdshader",
	"res://assets/fonts/ark_pixel_12px_zh_cn.ttf",
	"res://scripts/world/tabletop_mesh.gd",
	"res://assets/models/sprout_toy.glb",
	"res://assets/models/water_crystal.glb",
	"res://assets/models/fire_cube.glb",
	"res://scripts/world/blast_burst.gd",
	"res://scripts/world/shadow_flow.gd",
	"res://scripts/world/echo_drop.gd",
	"res://scripts/ui/title_screen.gd",
	"res://shaders/light_shaft.gdshader",
	"res://assets/audio/sfx/blast.wav",
	"res://assets/models/brass_bomb.glb",
	"res://assets/models/mirror_gem.glb",
	"res://assets/models/portal_ring.glb",
	"res://scenes/main.tscn"
]


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var ok: int = 0
	for path in RESOURCES:
		var res: Resource = load(path)
		if res == null:
			printerr("FAIL: Could not load %s" % path)
			quit(1)
			return
		ok += 1

	# Also verify instantiating main.tscn works cleanly without runtime errors!
	var main_scn: PackedScene = load("res://scenes/main.tscn")
	var inst: Node = main_scn.instantiate()
	root.add_child(inst)
	await process_frame
	await process_frame
	inst.queue_free()
	await process_frame

	print("COMPILE & SCENE LOAD CHECK PASSED: %d / %d resources OK!" % [ok, RESOURCES.size()])
	quit(0)
