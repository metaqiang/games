extends Node

## Autoload: AudioManager
## Title and nine island soundtracks with independent volume and crossfades,
## polyphonic SFX with subtle pitch micro-variation, and real PC volume bus sliders.

const BGM_BASE: String = "res://assets/audio/bgm/isle_%d.mp3"
const SFX_BASE: String = "res://assets/audio/sfx/%s.mp3"
const SFX_KEYS: Array[String] = [
	"crumble", "deny", "pick", "skill", "step", "tap",
	"wave1", "wave2", "wave3", "wave4", "wave5", "win"
]

var _bgm_a: AudioStreamPlayer
var _bgm_b: AudioStreamPlayer
var _active_bgm: AudioStreamPlayer
var _current_island: int = -1
var _bgm_streams: Dictionary = {}
var _sfx_streams: Dictionary = {}
var _sfx_pool: Array[AudioStreamPlayer] = []
var _pool_cursor: int = 0
var _crossfade_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bgm_a = AudioStreamPlayer.new()
	_bgm_a.bus = &"BGM"
	add_child(_bgm_a)

	_bgm_b = AudioStreamPlayer.new()
	_bgm_b.bus = &"BGM"
	add_child(_bgm_b)
	_active_bgm = _bgm_a

	for _i in range(12):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.bus = &"SFX"
		add_child(p)
		_sfx_pool.append(p)

	for key in SFX_KEYS:
		var path: String = SFX_BASE % key
		if ResourceLoader.exists(path):
			_sfx_streams[key] = load(path)

	_sfx_streams["blast"] = preload("res://assets/audio/sfx/blast.wav")
	_sfx_streams["rewind"] = preload("res://assets/audio/sfx/rewind.wav")
	apply_volume_settings()
	GameData.settings_changed.connect(apply_volume_settings)


func _exit_tree() -> void:
	if _crossfade_tween != null and _crossfade_tween.is_valid():
		_crossfade_tween.kill()
	if _bgm_a != null:
		_bgm_a.stop()
		_bgm_a.stream = null
	if _bgm_b != null:
		_bgm_b.stop()
		_bgm_b.stream = null
	for p in _sfx_pool:
		if is_instance_valid(p):
			p.stop()
			p.stream = null
	_bgm_streams.clear()
	_sfx_streams.clear()


func apply_volume_settings() -> void:
	var master_idx: int = AudioServer.get_bus_index(&"Master")
	var bgm_idx: int = AudioServer.get_bus_index(&"BGM")
	var sfx_idx: int = AudioServer.get_bus_index(&"SFX")
	var master_lin: float = clampf(float(GameData.prefs["master_vol"]), 0.0, 1.0)
	var bgm_lin: float = clampf(float(GameData.prefs["bgm_vol"]), 0.0, 1.0) if bool(GameData.prefs["bgm_enabled"]) else 0.0
	var sfx_lin: float = clampf(float(GameData.prefs["sfx_vol"]), 0.0, 1.0) if bool(GameData.prefs["sfx_enabled"]) else 0.0

	if master_idx >= 0:
		AudioServer.set_bus_volume_db(master_idx, linear_to_db(maxf(0.0001, master_lin)))
		AudioServer.set_bus_mute(master_idx, master_lin <= 0.001)
	if bgm_idx >= 0:
		AudioServer.set_bus_volume_db(bgm_idx, linear_to_db(maxf(0.0001, bgm_lin)) - 2.0)
		AudioServer.set_bus_mute(bgm_idx, bgm_lin <= 0.001)
	if sfx_idx >= 0:
		AudioServer.set_bus_volume_db(sfx_idx, linear_to_db(maxf(0.0001, sfx_lin)))
		AudioServer.set_bus_mute(sfx_idx, sfx_lin <= 0.001)


const TITLE_TRACK: int = -2


func set_title_bgm() -> void:
	_play_score(TITLE_TRACK)


func set_island_bgm(island_idx: int) -> void:
	_play_score(int(GameData.get_island(island_idx).previous_id))


func _play_score(target: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if target == _current_island and _active_bgm.playing:
		return
	_current_island = target
	var stream: AudioStream = _get_bgm_stream(target)
	if stream == null:
		return

	var incoming: AudioStreamPlayer = _bgm_b if _active_bgm == _bgm_a else _bgm_a
	var outgoing: AudioStreamPlayer = _active_bgm
	_active_bgm = incoming

	if _crossfade_tween != null and _crossfade_tween.is_valid():
		_crossfade_tween.kill()

	incoming.stream = stream
	incoming.volume_db = -40.0
	incoming.play()

	_crossfade_tween = create_tween()
	_crossfade_tween.set_parallel(true)
	_crossfade_tween.tween_property(incoming, "volume_db", 0.0, 1.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if outgoing.playing:
		_crossfade_tween.tween_property(outgoing, "volume_db", -42.0, 1.05).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_crossfade_tween.chain().tween_callback(outgoing.stop)


func _get_bgm_stream(island_idx: int) -> AudioStream:
	if _bgm_streams.has(island_idx):
		return _bgm_streams[island_idx]
	var path: String = "res://assets/audio/bgm/moonport.mp3" if island_idx == TITLE_TRACK else BGM_BASE % island_idx
	if not ResourceLoader.exists(path):
		return null
	var st: AudioStream = load(path)
	if st is AudioStreamMP3:
		(st as AudioStreamMP3).loop = true
	_bgm_streams[island_idx] = st
	return st


func play_sfx(event_name: String, combo_index: int = 1) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not bool(GameData.prefs["sfx_enabled"]):
		return
	var key: String = event_name
	if event_name == "wave":
		key = "wave%d" % clampi(combo_index, 1, 5)
	elif event_name == "menu":
		key = "step"
	elif event_name == "drive":
		key = "tap"
	elif not _sfx_streams.has(key):
		key = "tap"
	if not _sfx_streams.has(key):
		return
	# Let the reversed drop finish on rapid undo. Never stack or chop its peak.
	if key == "rewind":
		for voice in _sfx_pool:
			if voice.playing and voice.stream == _sfx_streams[key]:
				return

	var player: AudioStreamPlayer = _sfx_pool[_pool_cursor]
	_pool_cursor = (_pool_cursor + 1) % _sfx_pool.size()
	player.stream = _sfx_streams[key]
	player.volume_db = -2.0 if key == "blast" else (-8.0 if key == "crumble" else 0.0)
	if key == "crumble":
		player.pitch_scale = 0.82
	elif key == "step" or key == "tap":
		player.pitch_scale = randf_range(0.96, 1.04)
	elif event_name == "wave":
		player.pitch_scale = 1.0 + clampf(float(combo_index - 1) * 0.035, 0.0, 0.21)
	else:
		player.pitch_scale = 1.0
	player.play()
