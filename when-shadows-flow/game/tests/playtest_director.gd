extends Node

## Automated Metal visual playtest.
## Captures clear, onward walk, stage title, live courtyard, controls and atlas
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
		56:
			main_scene._handle_action("R")
			# Shot 2 (~f111): Level 1 clear lettering over the board
		158:
			# Await the map walk before explicitly confirming the destination.
			if not main_scene.picker.visible or main_scene.picker.is_travelling() or main_scene.picker.selected_level != 1:
				push_error("First clear did not arrive at 02")
			main_scene._handle_key_press(KEY_ENTER)
		183:
			if main_scene.transition.phase != StageTransition.Phase.INTRO or main_scene.transition.cover() < 0.99 or main_scene.level_idx != 1:
				push_error("Missing title card for 02")
		214:
			if main_scene.transition.visible or main_scene.level_idx != 1 or main_scene.state.steps != 0:
				push_error("Title did not reveal the untouched second board")
		222:
			# Shot 7 (~f236): Level 3 (Elevated Terrace + Real 3D Moonlight Shadows + Shadow Socket!)
			main_scene.start_level(2)
		246:
			main_scene._handle_action("E")
		278:
			# Shot 8 (~f292): Level 11 (Eddy Bay — Purple Portals!)
			GameData.developer_mode = true
			main_scene.start_level(10)
		304:
			# Shot 9 (~f320): Level 21 (Cloudhaven — Inside Golden Courtyard + Live 3D PiP!)
			main_scene.start_level(20)
			var sol21: String = String(GameData.get_level(20)["solution"])
			var st: Dictionary = main_scene.state
			for idx in range(sol21.length()):
				var op: Dictionary = PuzzleEngine.command_for(st, sol21.substr(idx, 1))
				if op.has("error"):
					break
				st = op["state"]
				if int(st["layer"]) == 1:
					break
			main_scene.state = st
			main_scene._sync_boards(st, {}, 1.0)
			main_scene.camera_rig.snap_to_board(0.0)
			main_scene.hud.update_hud(20, st, 0.0, false)
		334:
			# Shot 10 (~f348): Level 26 (Mirrorbloom — Mirror Gem + Ghost Reflection!)
			main_scene.start_level(25)
		364:
			# Shot 11 (~f378): Level 41 (Ember Crag — Bomb + Raised terraces + 3x3 Preview!)
			main_scene.start_level(40)
		394:
			# Shot 12 (~f408): Level 46 (Frostglass — Ice + Trajectory Chevrons + Xbox Gamepad HUD!)
			InputGlyphs.using_gamepad = true
			InputGlyphs.pad_style = "xbox"
			InputGlyphs.device_changed.emit(true, "xbox")
			main_scene.start_level(45)
		424:
			# Shot 13 (~f438): 10-Island Archipelago Atlas UI (full screen centered!)
			main_scene._handle_action("levels")
		454:
			# Shot 14 (~f468): PC Settings Modal (full screen centered with sliders!)
			main_scene.picker.closed.emit()
			main_scene._handle_action("settings")
		478:
			main_scene.modals.close_modal()
			main_scene.start_level(15)
		496:
			main_scene.execute_world_key("U")
		520:
			main_scene.execute_world_key("D")
		544:
			main_scene.start_level(45)
		550:
			# Cleanly stop audio 4 frames before quit so AudioServer releases MP3 playback cleanly!
			AudioManager._exit_tree()
		554:
			get_tree().quit(0)
