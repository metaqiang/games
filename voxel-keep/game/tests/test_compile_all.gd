extends SceneTree

const RESOURCES_TO_LOAD: Array[String] = [
	"res://scripts/core/loc.gd",
	"res://scripts/core/balance_db.gd",
	"res://scripts/core/game_state.gd",
	"res://scripts/core/audio_bank.gd",
	"res://scripts/core/main_game.gd",
	"res://scripts/entities/fireball_projectile.gd",
	"res://scripts/entities/breakable_crate.gd",
	"res://scripts/entities/spike_trap.gd",
	"res://scripts/entities/player_controller.gd",
	"res://scripts/entities/enemy_slime.gd",
	"res://scripts/entities/enemy_mage.gd",
	"res://scripts/entities/boss_warden.gd",
	"res://scripts/entities/relic_gem.gd",
	"res://scripts/entities/shrine_goal.gd",
	"res://scripts/level/camera_pixel_rig.gd",
	"res://scripts/level/court_art.gd",
	"res://scripts/level/echo_garden.gd",
	"res://scripts/level/time_art.gd",
	"res://scripts/level/time_weave.gd",
	"res://scripts/level/training_court.gd",
	"res://scripts/level/lesson_demo.gd",
	"res://scripts/level/keep_arena.gd",
	"res://scripts/ui/keep_ui.gd",
	"res://scripts/ui/sky_keep.gd",
	"res://scripts/ui/keep_title.gd",
	"res://scripts/ui/keep_menus.gd",
	"res://scripts/ui/lesson_strip.gd",
	"res://scripts/ui/hud_controller.gd",
	"res://scenes/main.tscn",
	"res://tests/test_routes.gd",
	"res://tests/test_routes.tscn",
	"res://tests/test_interface.gd",
	"res://tests/test_interface.tscn",
	"res://tests/test_tutorial.gd",
	"res://tests/test_tutorial.tscn",
	"res://tests/auto_playtest.gd",
	"res://tests/auto_playtest.tscn",
]


func _initialize() -> void:
	var ok_count: int = 0
	var fail_count: int = 0
	for path in RESOURCES_TO_LOAD:
		var res: Resource = load(path)
		if res == null:
			printerr("[COMPILE FAIL] Could not load %s" % path)
			fail_count += 1
		else:
			ok_count += 1
			print("[COMPILE OK] %s" % path)
	print("=== COMPILE CHECK SUMMARY: %d ok, %d failed ===" % [ok_count, fail_count])
	quit(0 if fail_count == 0 else 1)
