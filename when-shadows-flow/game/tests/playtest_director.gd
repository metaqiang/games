extends Node

## Automated Metal Visual Playtest Director (Round 2 Verification).
## Ensures Victory 3-Star modal, Live 3D Courtyard PiP, Gamepad HUD, Atlas, and Settings are captured cleanly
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
			# Shot 1 (~f14): Level 1 (Sunwake — First Splash, full PC HUD)
			main_scene.start_level(0)
		20:
			main_scene._handle_action("R")
		56:
			main_scene._handle_action("R")
			# Shot 2 (~f114): Level 1 Victory 3-Star Celebration Panel!
		122:
			# Shot 3 (~f136): Level 3 (Elevated Terrace + Real 3D Moonlight Shadows + Shadow Socket!)
			main_scene.start_level(2)
		146:
			main_scene._handle_action("E")
		178:
			# Shot 4 (~f192): Level 17 (Eddy Bay — Purple Portals!)
			main_scene.start_level(16)
		204:
			# Shot 5 (~f220): Level 33 (Cloudhaven — Inside Golden Courtyard + Live 3D PiP!)
			main_scene.start_level(32)
			var sol33: String = String(GameData.get_level(32)["solution"])
			var st: Dictionary = main_scene.state
			for idx in range(sol33.length()):
				var op: Dictionary = PuzzleEngine.command_for(st, sol33.substr(idx, 1))
				if op.has("error"):
					break
				st = op["state"]
				if int(st["layer"]) == 1:
					break
			main_scene.state = st
			main_scene._sync_boards(st, {}, 1.0)
			var rm: Dictionary = st["worlds"][int(st["layer"])]
			main_scene.camera_rig.snap_to_board(int(rm["w"]), int(rm["h"]), 0, 0.0)
			main_scene.hud.update_hud(32, st, 0.0, false)
		234:
			# Shot 6 (~f248): Level 41 (Mirrorbloom — Mirror Gem + Ghost Reflection!)
			main_scene.start_level(40)
		264:
			# Shot 7 (~f278): Level 65 (Ember Crag — Bomb + Cracked Basalt Rocks + 3x3 Preview!)
			main_scene.start_level(64)
		294:
			# Shot 8 (~f308): Level 73 (Frostglass — Ice + Trajectory Chevrons + Xbox Gamepad HUD!)
			InputGlyphs.using_gamepad = true
			InputGlyphs.pad_style = "xbox"
			InputGlyphs.device_changed.emit(true, "xbox")
			main_scene.start_level(72)
		324:
			# Shot 9 (~f338): 10-Island Archipelago Atlas UI (full screen centered!)
			main_scene._handle_action("levels")
		354:
			# Shot 10 (~f368): PC Settings Modal (full screen centered with sliders!)
			main_scene.picker.closed.emit()
			main_scene._handle_action("settings")
		378:
			# Cleanly stop audio 4 frames before quit so AudioServer releases MP3 playback cleanly!
			AudioManager._exit_tree()
		382:
			get_tree().quit(0)
