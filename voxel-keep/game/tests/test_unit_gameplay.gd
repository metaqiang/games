extends SceneTree

var _failed: int = 0
var _passed: int = 0


func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % msg)
	else:
		_failed += 1
		printerr("[FAIL] %s" % msg)


func _has_joy_binding(action_name: String) -> bool:
	var events: Array[InputEvent] = InputMap.action_get_events(action_name)
	for ev in events:
		if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
			return true
	return false


func _initialize() -> void:
	print("=== RUNNING GODOT 4.8 ROGUELIKE + SEED + GAMEPAD + I18N UNIT TESTS ===")
	await process_frame
	var loc: Node = root.get_node("Loc")
	var bdb: Node = root.get_node("BalanceDB")
	var gs: Node = root.get_node("GameState")
	_assert_true(loc != null and bdb != null and gs != null, "Loc, BalanceDB, GameState autoloads loaded")

	# 1. Localization default Chinese + English switch
	_assert_true(str(loc.get("current_lang")) == "zh", "Default language is Simplified Chinese (zh)")
	_assert_true(str(loc.call("t", "game_title")) == "像素古堡：余烬圣物", "Chinese title resolved")
	loc.call("toggle_language")
	_assert_true(str(loc.get("current_lang")) == "en", "Toggles to English (en)")
	_assert_true(str(loc.call("t", "game_title")) == "VOXEL KEEP: EMBER RELIC", "English title resolved")
	loc.call("toggle_language")
	_assert_true(str(loc.get("current_lang")) == "zh", "Toggles back to Chinese (zh)")

	# 2. Data-driven BalanceDB & Deterministic Seed Reproducibility
	var blessings_all: Array = bdb.call("get_all_blessing_ids") as Array
	_assert_true(blessings_all.size() == 8, "BalanceDB loaded all 8 Roguelike Blessings from JSON")
	gs.call("set_run_seed", "STEAM-9999")
	var rng_a: RandomNumberGenerator = gs.call("make_floor_rng", 1) as RandomNumberGenerator
	var rng_b: RandomNumberGenerator = gs.call("make_floor_rng", 1) as RandomNumberGenerator
	_assert_true(rng_a.randi() == rng_b.randi() and rng_a.randf() == rng_b.randf(), "Deterministic seed reproduces exact RNG stream")
	gs.call("set_run_seed", "OTHER-1234")
	var rng_c: RandomNumberGenerator = gs.call("make_floor_rng", 1) as RandomNumberGenerator
	_assert_true(rng_c.seed != rng_a.seed, "Different run seeds produce distinct dungeon RNG seeds")

	# 3. Full Gamepad InputMap Bindings Check
	for act in ["move_up", "move_down", "move_left", "move_right", "jump", "dash", "attack", "pause", "restart", "confirm", "toggle_lang", "rewind", "cross_gate", "lesson_demo"]:
		_assert_true(_has_joy_binding(act), "Gamepad binding registered for action '%s'" % act)

	# 4. 3-Floor Roguelike Loop + 3-Pick-1 Blessing Draft + Boss Gating + Victory Rank
	gs.call("set_run_seed", "KEEP-2026")
	gs.call("reset_run", true)
	_assert_true(int(gs.get("current_floor")) == 1, "Starts on Floor 1")
	for i in range(3):
		gs.call("collect_relic", Vector3.ZERO)
	_assert_true(bool(gs.get("is_shrine_open")), "Floor 1 portal opens after 3 relics")
	gs.call("enter_unlocked_shrine")
	_assert_true(int(gs.get("phase")) == 2, "Entering Floor 1 portal opens BLESSING_DRAFT (phase 2)")
	var offered: Array = gs.get("offered_blessings") as Array
	_assert_true(offered.size() == 3, "Blessing draft offers 3 deterministic cards")
	gs.call("choose_blessing", 0)
	var active_b: Array = gs.get("active_blessings") as Array
	_assert_true(active_b.size() == 1, "Choosing card #0 activates 1 blessing")

	# Floor 3 Boss Gate verification
	gs.call("prepare_next_floor") # Floor 2
	gs.call("prepare_next_floor") # Floor 3
	_assert_true(int(gs.get("current_floor")) == 3, "Advanced to Floor 3 (Boss Floor)")
	gs.call("register_boss_spawn", 18)
	for i in range(3):
		gs.call("collect_relic", Vector3.ZERO)
	_assert_true(not bool(gs.get("is_shrine_open")), "Floor 3 portal stays locked while Boss Warden is alive")
	gs.call("register_boss_defeated", Vector3.ZERO)
	_assert_true(bool(gs.get("is_shrine_open")), "Floor 3 portal unlocks once relics + Boss Warden are cleared")
	gs.call("enter_unlocked_shrine")
	_assert_true(int(gs.get("phase")) == 4, "Final portal transitions to VICTORY (phase 4)")
	var rank: String = str(bdb.call("compute_rank", int(gs.get("score"))))
	_assert_true(rank in ["S", "A", "B", "C"], "Victory Rank computed cleanly (%s)" % rank)

	var cuts: Dictionary = (bdb.get("data") as Dictionary)["ranks"] as Dictionary
	var tiers: Array[String] = ["S", "A", "B", "C"]
	for n in range(3):
		var cutoff: int = int(cuts[tiers[n] + "_min_score"])
		_assert_true(bdb.call("compute_rank", cutoff) == tiers[n] and bdb.call("compute_rank", cutoff - 1) == tiers[n + 1], "Exact cutoff for rank " + tiers[n])

	# 5. Scene Instantiation & Pixel Font Check
	root.size = Vector2i(1280, 720)
	gs.call("reset_run", false)
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var inst: Node = main_scene.instantiate()
	root.add_child(inst)
	await process_frame
	var vp: Node = inst.get_node_or_null("Pixel3DViewport")
	_assert_true(vp != null and (vp as SubViewport).size == Vector2i(480, 270), "16:9 viewport renders 480x270 pixels")
	inst.queue_free()

	print("=== UNIT TEST SUMMARY: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
