extends RefCounted

## The main scene owns the fixed dependency graph (models, shaders, actors,
## UI and story). Also pin everything selected at runtime by island or locale.
## ResourceLoader only keeps weak references once a request has been collected.
const MAIN := "res://scenes/main.tscn"
var assets: Dictionary[String, Resource] = {}
var _pending: Array[String] = []
var _languages: Array = []
var _data_ready := false


func begin() -> void:
	# Keep GDScript class initialization on the main thread. The large
	# imported dependencies can be fetched in parallel before assembly.
	for folder: String in ["res://assets/ui/", "res://assets/models/", "res://assets/models/shoals/"]:
		for file: String in ResourceLoader.list_directory(folder):
			if file.get_extension() in ["glb", "png", "svg"]:
				_request(folder + file)
	_request("res://assets/fonts/ark_pixel_12px_zh_cn.ttf")
	_request("res://assets/fonts/moonquay_text.ttf")
	_request("res://assets/fonts/moonquay_display.ttf")
	_request("res://assets/audio/bgm/moonport.mp3")
	for island: Dictionary in GameData.islands:
		var id := int(island.previous_id)
		_request("res://assets/backdrops/cave_%02d.png" % id)
		_request("res://assets/backdrops/ring_%02d.png" % id)
		_request(AudioManager.BGM_BASE % id)
	_languages = GameData.Store.LANGUAGE_NAMES.keys()


func _request(path: String) -> void:
	if ResourceLoader.load_threaded_request(path) == OK:
		_pending.append(path)
	else:
		assets[path] = load(path)


func advance() -> bool:
	# Never block the swimming mark waiting for a loader thread. On an
	# aborted request use the ordinary loader once and report its error.
	for i in range(_pending.size() - 1, -1, -1):
		var path := _pending[i]
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		var resource := ResourceLoader.load_threaded_get(path)
		assets[path] = resource if resource != null else load(path)
		_pending.remove_at(i)
	if not _data_ready:
		GameData.prepare_rescues()
		_data_ready = true
	elif not _languages.is_empty():
		GameData._catalogue(_languages.pop_back())
	if not _pending.is_empty() or not _languages.is_empty():
		return false
	assets[MAIN] = load(MAIN)
	return true


func drain() -> void:
	# The window can be closed before the first frame has been rendered.
	for path: String in _pending:
		ResourceLoader.load_threaded_get(path)
	_pending.clear()
