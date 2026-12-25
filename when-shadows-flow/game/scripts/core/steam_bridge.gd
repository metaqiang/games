extends RefCounted

## Optional GodotSteam 4.x backend. Standalone builds do not need the extension.
## Unlocked IDs are durable in the profile. Reconcile on every new Steam session.
const RETRY_SECONDS: float = 20.0
var account_id: int = 0
var offline_notice: bool = false
var _app_id: int = 0
var _api: Object
var _pending: Dictionary = {}
var _in_flight: Array[String] = []
var _wait: float = 0.0


func initialize() -> void:
	var expected: int = int(ProjectSettings.get_setting("wsf/steam/app_id", 0))
	if expected <= 0 or DisplayServer.get_name() == "headless":
		return
	if expected == 480 or not Engine.has_singleton("Steam") or not attach(Engine.get_singleton("Steam"), expected):
		offline_notice = true
		push_warning("Steam unavailable or AppID mismatch. Using the standalone profile.")


func attach(api: Object, expected: int) -> bool:
	for method: String in ["steamInitEx", "getAppID", "getSteamID", "run_callbacks",
			"getAchievement", "setAchievement", "storeStats"]:
		if not api.has_method(method):
			return false
	if not api.has_signal("user_stats_stored"):
		return false
	var result: Dictionary = api.call("steamInitEx", expected, false)
	if result.get("status", -1) != 0 or int(api.call("getAppID")) != expected:
		return false
	var user: int = int(api.call("getSteamID"))
	if user <= 0:
		return false
	_api = api
	_app_id = expected
	account_id = user
	api.connect("user_stats_stored", _stored)
	return true


func enqueue(id: String) -> void:
	if _api != null:
		_pending[id] = true


func pump(delta: float) -> void:
	if _api == null:
		return
	_api.call("run_callbacks")
	if _pending.is_empty():
		return
	_wait -= delta
	if _wait > 0.0 or int(_api.call("getSteamID")) != account_id:
		return
	_wait = RETRY_SECONDS
	_in_flight.clear()
	for id: String in _pending.keys():
		# Only query on first submission. After a failed StoreStats the client's
		# achievement flag can be true even though the server has not confirmed it.
		if _pending[id]:
			var remote: Dictionary = _api.call("getAchievement", id)
			if not remote.get("ret", false):
				continue
			if remote.get("achieved", false):
				_pending.erase(id)
				continue
		if _api.call("setAchievement", id):
			_pending[id] = false
			_in_flight.append(id)
	if not _in_flight.is_empty() and not _api.call("storeStats"):
		_in_flight.clear()
	if _pending.is_empty():
		_wait = 0.0


func _stored(app: int, result: int, _user: int = 0) -> void:
	if app != _app_id or int(_api.call("getSteamID")) != account_id:
		return
	if result == 1:
		for id: String in _in_flight:
			_pending.erase(id)
		_wait = 0.0
	_in_flight.clear()
