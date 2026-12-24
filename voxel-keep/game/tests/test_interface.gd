extends Node

## Run only in a disposable project with a dummy audio driver.
var _main: MainGame
var failures: int = 0
var checks: int = 0


func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)


func _press(code: Key) -> void:
	for down: bool in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = code
		key.keycode = code
		key.pressed = down
		get_viewport().push_input(key)


func _ticks(count: int) -> void:
	for i in range(count):
		await get_tree().physics_frame


func _ready() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as MainGame
	add_child(_main)
	await _ticks(3)
	_check(GameState.phase == GameState.Phase.TITLE, "Starts at the keep")
	await _check_framing()
	_check_castle_click()
	_press(KEY_L)
	_check(Loc.current_lang == "en", "Language shortcut")
	_press(KEY_L)
	_press(KEY_DOWN)
	_press(KEY_DOWN)
	_press(KEY_ENTER)
	_check(_main.hud.menus.page == "seed", "Open seed dialog")
	_main.hud.menus._save_seed(" keep-2026 ")
	_check(GameState.run_seed_text == "KEEP-2026", "Seed normalization")
	_press(KEY_ENTER)
	await _ticks(10)
	_check(GameState.phase == GameState.Phase.PLAYING and not GameState.tutorial, "Seed entry leads to an adventure")
	var w: TimeWeave = _main.arena.weave
	_press(KEY_E)
	await _ticks(1)
	_check(w.route.is_empty() and w.passes == 0, "Cannot warp before a rewind")
	var player: PlayerController = _main.arena.player
	player.external_input_enabled = true
	var start: Vector3 = player.position
	player.external_move = Vector2.UP
	await _ticks(39)
	player.external_move = Vector2.ZERO
	_check(w.marked.size() == 1 and GameState.relics_collected == 0, "Touch primes the blue relic")
	_press(KEY_Q)
	await _ticks(4)
	_check(w.rewinding, "Q begins reverse traversal")
	_press(KEY_ESCAPE)
	var before: Vector3 = player.position
	await _ticks(4)
	_check(GameState.phase == GameState.Phase.PAUSED and player.position == before, "Pause freezes rewind")
	_press(KEY_ESCAPE)
	await _ticks(59)
	_check(player.position.distance_to(start) < 0.28 and GameState.relics_collected == 1, "Homecoming without double credit")
	_press(KEY_E)
	await _ticks(3)
	_check(w.echoing and w.near_end() == -1, "E moves the knight ahead of the echo")
	_press(KEY_E)
	await _ticks(32)
	_check(not w.echoing and w.passes == 1, "No nested echoes")
	_press(KEY_E)
	await _ticks(2)
	_check(w.passes == 1 and w._recharge > 0.0, "Short routes cannot chain invulnerability")
	await _ticks(60)
	_press(KEY_E)
	await _ticks(3)
	_check(w.passes == 2 and w.near_end() == 1, "Reverse crossing")
	GameState.damage_player(GameState.max_hp)
	_check(GameState.phase == GameState.Phase.GAME_OVER, "Defeat")
	_press(KEY_R)
	await _ticks(4)
	_check(GameState.crossings == 0 and _main.arena.weave.route.is_empty(), "Retry clears old gate pair")
	_press(KEY_ESCAPE)
	_main.hud.menus._return_home()
	_check(GameState.phase == GameState.Phase.TITLE, "Return to home")
	_test_garden()
	await _test_second_floor()
	if failures == 0:
		print("INTERFACE OK ", checks)
	get_tree().quit(1 if failures > 0 else 0)


func _check_castle_click() -> void:
	var gate := _main.hud.menus.find_child("EnterKeep", true, false) as Button
	var center: Vector2 = gate.get_global_transform_with_canvas() * (gate.size * 0.5)
	for down: bool in [false, true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = center
		click.pressed = down
		get_viewport().push_input(click, true)
		if down:
			_check(GameState.phase == GameState.Phase.TITLE, "A release alone cannot skip the menu")
	_check(GameState.phase == GameState.Phase.PLAYING and not GameState.tutorial, "Click the castle to play directly")
	_main.hud.menus._return_home()


func _test_garden() -> void:
	var l := PackedVector3Array([Vector3.ZERO, Vector3(0, 2, 6), Vector3(6, 0, 6)])
	var poly: PackedVector2Array = EchoGarden.boundary(l)
	_check(EchoGarden.encloses(poly, Vector3(1, 1, 4)), "Portal chord closes an L-shaped walk")
	_check(not EchoGarden.encloses(poly, Vector3(4, 0, 1)), "Outside the garden")
	_check(not EchoGarden.encloses(poly, Vector3(3, 0, 3)), "No credit on chord")
	l.reverse()
	_check(EchoGarden.encloses(EchoGarden.boundary(l), Vector3(1, 3, 4)), "Both directions have the same interior")
	var arena: KeepArena = _main.arena
	GameState.start_game()
	var trap := SpikeTrap.new()
	trap.position = Vector3(1, 0, 5)
	arena.add_child(trap)
	var gem := RelicGem.new()
	gem.position = Vector3(1, 0.85, 4)
	arena.add_child(gem)
	arena.weave.garden.preview(l, arena)
	_check(not trap.dormant and GameState.relics_collected == 0, "Preview has no side effects")
	arena.weave.garden.bloom(null)
	_check(trap.dormant and GameState.relics_collected == 1, "Enclosure grows flowers and takes only gold")
	var tally: int = GameState.garden_count
	arena.weave.garden.bloom(null)
	_check(tally == GameState.garden_count and GameState.relics_collected == 1, "No warp farming")


func _test_second_floor() -> void:
	GameState.reset_run(true)
	GameState.route_id = "bridge"
	_main._advance_to_next_floor()
	await _ticks(8)
	var weave: TimeWeave = _main.arena.weave
	_check(_main.arena.has_node("WestBridge") and _main.arena.has_node("EastBridge"), "Both side bridges generated")
	_check(weave.locks.size() == 2, "Violet pair")
	var first: RelicGem = weave.locks[0]
	weave.hero.position = first.position - Vector3.UP * 0.85
	await _ticks(2)
	_press(KEY_Q)
	await _ticks(4)
	_check(not weave.rewinding and weave.marked.size() == 1 and not weave.sealed, "Early rewind keeps the first violet mark")
	GameState.route_id = "forge"
	_main._advance_to_next_floor()
	await _ticks(3)
	var boss: BossWarden = _main.arena.boss
	boss.take_hit(999, Vector3.FORWARD)
	_check(boss.hp == boss.max_hp, "Sword cannot bypass the Warden shield")
	var w: TimeWeave = _main.arena.weave
	w._sweep(boss.position, boss.position)
	var hp: int = boss.hp
	w._sweep(boss.position, boss.position)
	_check(not boss.shielded and hp < boss.max_hp and boss.hp == hp, "One hit per pass, including overlapping segments")


# A changing aspect ratio reveals more of the scene without changing the
# projected position of a landmark relative to the center of the camera.
func _check_framing() -> void:
	var sizes: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1680, 720)]
	var expected: Array[Vector2i] = [Vector2i(480, 270), Vector2i(480, 300), Vector2i(630, 270)]
	var reference: Vector2 = Vector2.ZERO
	for i in range(sizes.size()):
		get_window().size = sizes[i]
		await _ticks(2)
		var world: Vector2i = _main.pixel_viewport.size
		_check(world == expected[i], "World coverage at %s" % sizes[i])
		_check(_main.pixel_display.size == Vector2(sizes[i]), "Display fills %s" % sizes[i])
		_check(_main.hud.offset == Vector2(sizes[i] - sizes[0]) * 0.5, "Centered HUD at %s" % sizes[i])
		var camera: Camera3D = _main.arena.camera_rig.camera
		var pixel: Vector2 = camera.unproject_position(Vector3(8, 0, 4)) - Vector2(world) * 0.5
		if i == 0:
			reference = pixel
		else:
			_check(pixel.distance_to(reference) < 0.1, "Stable projection at %s" % sizes[i])
	get_window().size = sizes[0]
	await _ticks(2)
