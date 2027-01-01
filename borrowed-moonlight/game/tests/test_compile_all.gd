extends SceneTree

## Verifies every script, shader, GLB model, and main.tscn compiles & loads cleanly with ZERO errors.

const RESOURCES: Array[String] = [
	"res://scripts/core/puzzle_engine.gd",
	"res://scripts/core/board_gestures.gd",
	"res://scripts/core/game_data.gd",
	"res://scripts/core/audio_manager.gd",
	"res://scripts/core/input_glyphs.gd",
	"res://scripts/world/camera_rig.gd",
	"res://scripts/world/courtyard_frame.gd",
	"res://scripts/world/cavern_backdrop.gd",
	"res://scripts/world/sprout_actor.gd",
	"res://shaders/kitten.gdshader",
	"res://shaders/enamel.gdshader",
	"res://scripts/world/island_lagoon.gd",
	"res://scripts/world/beacon_court.gd",
	"res://scripts/world/moon_casket.gd",
	"res://scripts/world/harbor_masonry.gd",
	"res://shaders/moon_dapple.gdshaderinc",
	"res://shaders/beam_volume.gdshaderinc",
	"res://shaders/stone_contact.gdshaderinc",
	"res://assets/audio/bgm/moonport.mp3",
	"res://shaders/moon_rays.gdshader",
	"res://shaders/moon_slate.gdshader",
	"res://shaders/harbor_stone.gdshader",
	"res://shaders/moon_casket.gdshader",
	"res://shaders/quay_glow.gdshader",
	"res://scripts/ui/archipelago_view.gd",
	"res://scripts/ui/harbour_model.gd",
	"res://scripts/ui/lantern_island.gd",
	"res://scripts/ui/lantern_trail.gd",
	"res://shaders/lagoon.gdshader",
	"res://scripts/world/biome_environment.gd",
	"res://scripts/world/board_renderer_3d.gd",
	"res://scripts/ui/ui_theme.gd",
	"res://scripts/ui/stage_transition.gd",
	"res://scripts/ui/keeper_story.gd",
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
	"res://assets/fonts/moonquay_text.ttf",
	"res://assets/fonts/moonquay_display.ttf",
	"res://scripts/world/tabletop_mesh.gd",
	"res://assets/models/sprout_toy.glb",
	"res://assets/models/water_crystal.glb",
	"res://assets/models/fire_cube.glb",
	"res://scripts/world/blast_burst.gd",
	"res://scripts/world/shadow_flow.gd",
	"res://scripts/world/echo_drop.gd",
	"res://assets/ui/moonrise.png",
	"res://assets/ui/drop_zh.svg",
	"res://assets/ui/drop_en.svg",
	"res://scripts/ui/title_screen.gd",
	"res://scripts/ui/title_stage.gd",
	"res://shaders/pause_veil.gdshader",
	"res://shaders/moon_dust.gdshader",
	"res://shaders/slate_blossoms.gdshader",
	"res://scripts/world/slate_blossoms.gd",
	"res://assets/models/moonwalk.glb",
	"res://shaders/light_shaft.gdshader",
	"res://shaders/rewind.gdshader",
	"res://assets/audio/sfx/blast.wav",
	"res://assets/audio/sfx/rewind.wav",
	"res://assets/models/tide_relay.glb",
	"res://assets/models/keeper_statue.glb",
	"res://assets/models/quay_lantern.glb",
	"res://assets/models/sunwake_beacon.glb",
	"res://assets/models/moon_dial.glb",
	"res://assets/models/brass_bomb.glb",
	"res://assets/models/mirror_gem.glb",
	"res://assets/models/portal_ring.glb",
	"res://scripts/ui/finbone.gd",
	"res://scripts/core/launch_cache.gd",
	"res://shaders/reflected_enamel.gdshader",
	"res://scenes/launch.tscn",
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
		if res is Shader:
			(res as Shader).get_shader_uniform_list()
		ok += 1

	# Check the real entry point, including the new-player and low-motion
	# paths. Simulate frames rather than sleeping on the CI renderer.
	var entry: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	var data := root.get_node("GameData")
	var previous: bool = data.prefs.reduced
	for reduced: bool in [false, true]:
		data.prefs.reduced = reduced
		var inst := entry.instantiate()
		root.add_child(inst)
		var logo := inst.get_node_or_null("Studio/Finbone")
		if not logo or inst.has_node("Main") or logo._reduced != reduced:
			printerr("FAIL: Studio opening")
			quit(1)
			return
		var still: Image = logo.fish()
		var strip: Image = logo._poses.get_image()
		var end_x: int = 0 if reduced else logo.REST_POSE * logo.WIDTH
		if strip.get_width() != end_x + logo.WIDTH or strip.get_region(Rect2i(end_x, 0, 24, 24)).get_data() != still.get_data():
			printerr("FAIL: Swimming strip does not finish on the studio mark")
			quit(1)
			return
		if still.get_size() != Vector2i(24, 24) or still.get_used_rect().size != still.get_size() \
				or still.get_pixel(18, 7).a != 0.0 or still.get_pixel(12, 12) != Color.WHITE \
				or still.get_data() != logo.fish(2.1, 0.0).get_data() \
				or still.get_data() == logo.fish(2.1, 1.0).get_data():
			printerr("FAIL: Square studio mark or swimming pose")
			quit(1)
			return
		logo.set_process(false)
		var held := false
		for tick in 600:
			logo._process(1.0 / 60.0)
			if not held and (logo._cache != null or inst.has_node("Main")):
				printerr("FAIL: Game resources requested before the complete studio mark")
				quit(1)
				return
			held = held or logo._at_rest
			if logo.get_parent().is_queued_for_deletion():
				break
			OS.delay_msec(2)
			await process_frame
		await process_frame
		await process_frame
		if inst.has_node("Studio") or inst.get_child_count() != 1 or not inst.has_node("Main") \
				or not inst.get_node("Main").can_process():
			printerr("FAIL: Studio handoff")
			quit(1)
			return
		var main := inst.get_node("Main")
		var total: int = data.levels.size() + data.moonrise.size()
		if main.lagoon._districts.size() != total \
				or data._rescues.size() != total or data._catalogues.size() != data.Store.LANGUAGE_NAMES.size():
			printerr("FAIL: Incomplete launch cache")
			quit(1)
			return
		for island: Dictionary in data.islands:
			for pattern: String in ["res://assets/backdrops/cave_%02d.png", "res://assets/backdrops/ring_%02d.png", "res://assets/audio/bgm/isle_%d.mp3"]:
				var path := pattern % int(island.previous_id)
				if main.launch_assets.get(path) == null or not ResourceLoader.has_cached(path):
					printerr("FAIL: Missing pinned resource ", path)
					quit(1)
					return
		inst.queue_free()
		await process_frame
	data.prefs.reduced = previous

	print("COMPILE & SCENE LOAD CHECK PASSED: %d / %d resources OK!" % [ok, RESOURCES.size()])
	quit(0)
