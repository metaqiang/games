extends Node

## Automated Metal visual playtest.
## Captures clear, route selection, stage title, live courtyard, controls and atlas
## with zero leaked AudioStreamPlayback instances at exit.

var main_scene: Node
var _frame: int = 0


func _ready() -> void:
	var scn: PackedScene = load("res://scenes/main.tscn")
	main_scene = scn.instantiate()
	add_child(main_scene)


func _process(_delta: float) -> void:
	_frame += 1
	match _frame:
		1:
			# Shot 1 (~f14): Level 1 (Sunwake — First Tide, full PC HUD)
			main_scene.start_level(0)
		20:
			main_scene._handle_action("R")
		29:
			main_scene._handle_action("R")
		51:
			# The first pour still has a steam tail at this input. Check the
			# settled pair on the next beat, after the queued walk commits.
			main_scene._handle_action("U")
		57:
			if main_scene.is_win or PuzzleEngine.remaining(main_scene.state) != 2 or main_scene.state.steps != 3:
				push_error("L01 first contact must leave the second fire burning")
			main_scene._handle_action("R")
		63:
			if main_scene.state.worlds[0].p != 12:
				push_error("L01 cannot stand on the extinguished tile")
			main_scene._handle_action("D")
		111:
			if not main_scene.is_win or main_scene.transition.phase != StageTransition.Phase.CLEAR or main_scene.state.steps != 5:
				push_error("L01 missing two-contact victory at capture frame 111")
		165:
			if not main_scene.picker.visible or not main_scene.picker.is_zoomed() or main_scene.picker.selected_level != 0:
				push_error("First clear left 01 before a route was chosen")
			main_scene._handle_key_press(KEY_RIGHT)
			main_scene._handle_key_press(KEY_RIGHT)
			main_scene._handle_key_press(KEY_ENTER)
		183:
			if main_scene.transition.phase != StageTransition.Phase.INTRO or main_scene.transition.cover() < 0.99 or main_scene.level_idx != 1:
				push_error("Missing title card for 02")
		217:
			if main_scene.transition.visible or main_scene.level_idx != 1 or main_scene.state.steps != 0:
				push_error("Title did not reveal the untouched second board")
		222:
			# Shot 7 (~f236): Level 3 (Elevated Terrace + Real 3D Moonlight Shadows + Shadow Socket!)
			GameData.developer_mode = true
			main_scene.start_level(2)
		246:
			main_scene._handle_action("E")
		278:
			# Shot 8 (~f292): Level 28 (Eddy Bay — Purple Portals!)
			GameData.developer_mode = true
			main_scene.start_level(27)
		304:
			# Shot 9 (~f320): Level 38 (Reverse Loading, inside the court)
			main_scene.start_level(37)
			var courtyard_solution: String = String(GameData.get_level(37)["solution"])
			var st: Dictionary = main_scene.state
			for idx in range(courtyard_solution.length()):
				var op: Dictionary = PuzzleEngine.command_for(st, courtyard_solution.substr(idx, 1))
				if op.has("error"):
					break
				st = op["state"]
				if int(st["layer"]) == 1:
					break
			main_scene.state = st
			main_scene._sync_boards(st, {}, 1.0)
			main_scene.camera_rig.snap_to_board(0.0)
			main_scene.hud.update_hud(37, st, 0.0, false)
		334:
			# Shot 10 (~f348): Level 49 (Mirrorbloom — Late water drop)
			main_scene.start_level(48)
		364:
			# Shot 11 (~f378): Level 64 (Ember Crag — Bomb + Raised terraces + 3x3 Preview!)
			main_scene.start_level(63)
		394:
			# Shot 12 (~f408): Level 76 (Frostglass — Ice + Trajectory Chevrons + Xbox Gamepad HUD!)
			InputGlyphs.using_gamepad = true
			InputGlyphs.pad_style = "xbox"
			InputGlyphs.device_changed.emit(true, "xbox")
			main_scene.start_level(75)
		424:
			# Shot 13 (~f438): 9-Island Archipelago Atlas UI (full screen centered!)
			main_scene._handle_action("levels")
			main_scene.picker.go_back()
		454:
			# Shot 14 (~f468): PC Settings Modal (full screen centered with sliders!)
			main_scene.picker.closed.emit()
			main_scene._handle_action("graphics")
		478:
			main_scene.modals.close_modal()
			main_scene.start_level(9)
		496:
			main_scene.execute_world_key("U")
		520:
			main_scene.execute_world_key("D")
		544:
			main_scene.start_level(75)
		550:
			# Cleanly stop audio 4 frames before quit so AudioServer releases MP3 playback cleanly!
			AudioManager._exit_tree()
		554:
			get_tree().quit(0)
