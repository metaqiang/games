extends SceneTree

## The bot lives outside the pack so players never ship with test scenes.
func _initialize() -> void:
	call_deferred("_verify")


func _verify() -> void:
	if ProjectSettings.get_setting("application/config/version") != "2.1.0" or not ResourceLoader.exists("res://scenes/main.tscn"):
		quit(2)
		return
	if ResourceLoader.exists("res://tests/auto_playtest.tscn") or FileAccess.file_exists("res://addons/godot_ai/plugin.cfg"):
		quit(3)
		return
	var driver := Node.new()
	var runner: Script = load(OS.get_cmdline_user_args()[0]) as Script
	if runner == null or not runner.can_instantiate():
		quit(4)
		return
	var audio: Node = root.get_node("AudioBank")
	if not audio.call("has_loaded_audio"):
		quit(5)
		return
	# No live mixer in a fixed-clock headless replay. Release test references
	# only after verifying that the exported WAV imports loaded successfully.
	(audio.get("_streams") as Dictionary).clear()
	driver.set_script(runner)
	root.add_child(driver)
