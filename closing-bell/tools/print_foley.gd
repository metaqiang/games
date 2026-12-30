extends SceneTree
## Print the desk samples used by cut_score.py outside the game directory.
const Foley = preload("res://foley.gd")

func _initialize() -> void:
	_print_samples.call_deferred()

func _print_samples() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1 or not args[0].is_absolute_path():
		printerr("Pass an absolute output directory after --")
		quit(2)
		return
	var folder := args[0]
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:
		printerr("Cannot create ",folder)
		quit(1)
		return
	var table := Foley.new()
	table.set_quiet(true)
	root.add_child(table)
	var failed := false
	for key in table.PEAKS:
		var stream := table._players[key].stream as AudioStreamWAV
		if stream.save_to_wav(folder.path_join(key+".wav"))!=OK:
			failed = true
			printerr("Could not print ",key)
	table.free()
	quit(int(failed))
