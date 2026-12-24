extends "res://tests/test_interface.gd"

## Play through the tutorial in an isolated copy via the normal input handlers.
## Reuse the interface test's key events, physics clock and assertion reporting.
## Run with --fixed-fps 60 or --write-movie to get matching frame references.
const PHASE := GameState.Phase
var _hero: PlayerController


func _shot(label: String) -> void:
	print("[LESSON] frame ", Engine.get_process_frames(), "  ", label)


func _key(code: Key) -> void:
	_press(code)
	await _ticks(3)


func _ready() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as MainGame
	add_child(_main)
	await _ticks(12)
	_shot("Title")
	var menu: KeepMenus = _main.hud.menus
	_check(menu.buttons[menu.cursor].name == "BtnTutorial", "First choice is the tutorial")
	_check(menu.buttons[1].name == "BtnStart", "Adventure remains available directly")
	var seed_text: String = GameState.run_seed_text
	var best: int = GameState.best_score
	await _key(KEY_ENTER)
	await _check_entry(1)
	var lesson: LessonStrip = _main.hud._lesson
	var initial_text: String = lesson._task.text
	await _key(KEY_L)
	_check(Loc.current_lang == "en" and lesson._task.text != initial_text, "Language updates the current instruction")
	_check(_main.hud._objective.text == Loc.t("lesson_goal"), "Goal follows language changes")
	await _ticks(12)
	_shot("English lesson")
	await _key(KEY_L)
	await _key(KEY_T)
	_check(GameState.demonstrating, "Start the demonstration")
	await _ticks(48)
	_check(_main.arena.player.external_input_enabled and Loc.t("demo_end") in lesson._watch.text, "Demonstration offers manual control")
	_shot("Demonstration")
	await _key(KEY_T)
	_check(not GameState.demonstrating and not _main.arena.player.external_input_enabled, "Cancel restores player input")
	_check(GameState.tutorial and GameState.relics_collected == 0, "Cancel returns to the start of the lesson")
	await _key(KEY_ESCAPE)
	_check(GameState.phase == PHASE.PAUSED, "Pause tutorial")
	await _key(KEY_UP)
	await _key(KEY_ENTER)
	_check(GameState.phase == PHASE.TITLE and not GameState.tutorial, "Leave training via pause")
	await _key(KEY_ENTER)
	await _check_entry(1)
	await _basics()
	if failures == 0:
		await _draft("bridge", 2)
		await _garden()
	if failures == 0:
		await _draft("spring", 3)
		await _warden()
	if failures == 0:
		_check(GameState.phase == PHASE.VICTORY and GameState.best_score == best, "Practice cannot set high scores")
		await _key(KEY_ENTER)
		_check(not lesson.is_visible_in_tree() and _main.hud._mission.is_visible_in_tree(), "Show the goal without practice controls")
		_check(not GameState.tutorial and GameState.phase == PHASE.PLAYING and GameState.current_floor == 1, "Start an adventure after training")
		_check(GameState.run_seed_text == seed_text and GameState.active_blessings.is_empty() and GameState.route_id == "", "Adventure keeps the seed only")
		_check(GameState.relics_collected == 0 and GameState.rewinds == 0 and GameState.score == 0, "No carry-over from training")
		_check(GameState.hp == GameState.max_hp and _main.arena.weave.route.is_empty(), "No stale damage or gates")
	if failures == 0:
		print("TUTORIAL OK ", checks)
	get_tree().quit(1 if failures > 0 else 0)


func _check_entry(room: int) -> void:
	_hero = _main.arena.player
	_hero.external_input_enabled = true
	await _ticks(6)
	_check(GameState.tutorial and GameState.phase == PHASE.PLAYING and GameState.current_floor == room, "Enter lesson %d" % room)
	_check(GameState.relics_collected == 0 and not GameState.is_shrine_open, "New objective in lesson %d" % room)
	_check(_main.hud._mission.is_visible_in_tree() and _main.hud._lesson.is_visible_in_tree(), "Objective and instruction visible")
	_check(_main.hud._lesson._step == ["gold", "violet", "parry"][room - 1], "Correct first instruction in room %d" % room)
	_shot("Enter room %d" % room)


func _check_demo() -> void:
	# Keep the short capture's frame numbers stable. CI also watches the
	# full performance in each room before attempting it with player input.
	if not OS.get_cmdline_user_args().has("--demos"):
		return
	var room: int = GameState.current_floor
	var messages: Array[String] = []
	var watch: Callable = func(key: String, _args: Array, _color: Color) -> void:
		messages.append(key)
	GameState.banner_message.connect(watch)
	await _key(KEY_T)
	for i in range(1800):
		if not GameState.demonstrating:
			break
		await _ticks(1)
	GameState.banner_message.disconnect(watch)
	_check("your_turn" in messages, "Demo reaches the exit in room %d" % room)
	_hero = _main.arena.player
	_check(GameState.current_floor == room and GameState.relics_collected == 0 and not _hero.external_input_enabled, "Return to a fresh practice room %d" % room)
	_hero.external_input_enabled = true


func _walk(x: float, z: float) -> void:
	# Leave half a metre to coast to a stop. Inputs go through normal acceleration
	# and collisions so a misplaced obstacle fails here instead of being skipped.
	for i in range(180):
		var diff: Vector2 = Vector2(x - _hero.position.x, z - _hero.position.z)
		if diff.length() < 0.6:
			break
		_hero.external_move = diff.normalized()
		await _ticks(1)
	_hero.external_move = Vector2.ZERO
	await _ticks(14)
	_check(Vector2(x - _hero.position.x, z - _hero.position.z).length() < 0.8, "Reach (%s, %s) from %s" % [x, z, _hero.position])


func _rewind() -> void:
	var weave: TimeWeave = _main.arena.weave
	await _key(KEY_Q)
	_check(weave.rewinding, "Rewind starts")
	await _ticks(16)
	_shot("Rewinding %d" % GameState.current_floor)
	await _ticks(44)
	_check(not weave.rewinding and weave.near_end() == 1, "Return to the first gate")
	_shot("Gate preview %d" % GameState.current_floor)


func _cross() -> void:
	var weave: TimeWeave = _main.arena.weave
	await _key(KEY_E)
	_check(weave.echoing and weave.near_end() == -1, "Crossing precedes the echo")
	await _ticks(18)
	_shot("Echo %d" % GameState.current_floor)
	for i in range(120):
		if not weave.echoing:
			break
		await _ticks(1)
	_check(not weave.echoing and not weave.sealed, "Echo completes its trip")


func _basics() -> void:
	await _check_demo()
	await _ticks(82)
	_shot("First objective")
	# Pause when the gold enters the pickup radius, before Jolt reports
	# the contact. On resume the knight should not need to step out and back.
	_hero.external_move = Vector2.UP
	await _ticks(17)
	await _key(KEY_ESCAPE)
	_check(GameState.relics_collected == 0, "No pickup during pause")
	await _key(KEY_ESCAPE)
	_check(GameState.relics_collected == 1, "Resume inside gold collects exactly once")
	await _walk(0, 4.5)
	_check(GameState.relics_collected == 1, "Collect gold by contact")
	_shot("Crate")
	_hero.external_attack_pressed = true
	await _ticks(14)
	_check(GameState.crates_smashed == 1, "Break the crate with a sword")
	await _walk(0, 0.6)
	_check(_main.arena.weave.marked.size() == 1 and GameState.relics_collected == 1, "Touch only marks blue")
	_shot("Blue crystal")
	_check(_main.hud._lesson._key.text == "Q", "Rewind prompt at the blue seal")
	GameState.set_using_gamepad(true)
	_check(_main.hud._lesson._key.text == "LT", "Gamepad hint updates without changing step")
	await _rewind()
	_check(GameState.relics_collected == 2, "Rewind collects blue")
	await _cross()
	_hero.external_move = Vector2.UP
	_hero.external_dash_pressed = true
	await _ticks(3)
	_check(_hero.dash_timer > 0, "Dash towards the terrace")
	_shot("Dash")
	await _exit_room()


func _exit_room() -> void:
	for i in range(240):
		if GameState.phase != PHASE.PLAYING:
			break
		_hero.external_move = Vector2.UP
		if _hero.is_on_floor() and _hero.position.z < -2.1 and _hero.position.y < 1.4:
			_hero.external_jump_pressed = true
		await _ticks(1)
	_hero.external_move = Vector2.ZERO
	_check(GameState.relics_collected == 3 and GameState.is_shrine_open, "Three relics and north gate open")
	_check(GameState.phase == (PHASE.VICTORY if GameState.current_floor == 3 else PHASE.BLESSING_DRAFT), "Exit at north shrine from %s" % _hero.position)
	await _ticks(22)
	_shot("Room %d clear" % GameState.current_floor)


func _draft(route: String, room: int) -> void:
	var index: int = GameState.offered_routes.find(route)
	_check(index >= 0, "Draft includes " + route)
	await _key([KEY_1, KEY_2, KEY_3][index])
	await _check_entry(room)
	_check(GameState.route_id == route and GameState.active_blessings.size() == room - 1, "Activate route and blessing")


func _garden() -> void:
	await _check_demo()
	var gifts: Array[String] = GameState.active_blessings.duplicate()
	await _walk(-2.8, 0.5)
	await _key(KEY_Q)
	_check(not _main.arena.weave.rewinding and _main.arena.weave.marked.size() == 1, "Early rewind keeps the first mark")
	await _key(KEY_R)
	await _check_entry(2)
	_check(_main.arena.weave.marked.is_empty() and GameState.active_blessings == gifts and GameState.route_id == "bridge", "Retry resets this room and keeps the draft")
	await _ticks(78)
	_shot("Trace a U")
	await _walk(-2.8, 0.5)
	await _walk(2.8, 0.5)
	await _walk(2.8, 6.8)
	_check(_main.arena.weave.marked.size() == 2, "Both violet crystals marked")
	await _rewind()
	_check(_main.arena.weave.garden.targets() == 2 and GameState.relics_collected == 0, "Preview catches gold and spikes without collecting")
	await _cross()
	_check(GameState.garden_count >= 2 and GameState.relics_collected == 3, "Enclose gold and spikes while the echo takes violet")
	_shot("Garden in bloom")
	await _walk(0, 6.8)
	await _exit_room()


func _warden() -> void:
	await _check_demo()
	for i in range(300):
		if GameState.parries_landed > 0:
			break
		for shot: Node in get_tree().get_nodes_in_group("projectiles"):
			if (shot as Node3D).position.distance_to(_hero.position) < 2.5:
				_hero.external_attack_pressed = true
		await _ticks(1)
	_check(GameState.parries_landed > 0, "Parry an incoming fireball")
	_shot("Parry")
	await _ticks(45)
	_check(GameState.slimes_defeated > 0, "Return the fireball to defeat the mage")
	await _walk(0, -0.7)
	_check(_main.arena.boss.shielded and not GameState.is_shrine_open, "Warden is shielded")
	await _rewind()
	await _cross()
	_check(not _main.arena.boss.shielded, "Echo breaks the shield")
	_shot("Shield broken")
	for i in range(540):
		if not GameState.boss_active:
			break
		var diff: Vector3 = _main.arena.boss.position - _hero.position
		_hero.external_move = Vector2(diff.x, diff.z).normalized() if diff.length() > 1.6 else Vector2.ZERO
		if diff.length() < 2.8 and _hero.attack_cooldown_timer <= 0:
			_hero.external_attack_pressed = true
		await _ticks(1)
	_check(GameState.boss_defeated_on_floor, "Sword combo defeats the Warden")
	_hero.external_move = Vector2.ZERO
	await _ticks(24)
	await _exit_room()
