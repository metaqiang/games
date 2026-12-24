extends Node

const AUDIO_DIR := "res://assets/audio/"

var _bgm_player: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}
var _pool_idx: int = 0
var _bgm_started: bool = false


func _ready() -> void:
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.name = "BgmPlayer"
	_bgm_player.volume_db = -9.0
	add_child(_bgm_player)

	for i in range(10):
		var p := AudioStreamPlayer.new()
		p.name = "SfxPlayer%d" % i
		p.volume_db = -3.5
		add_child(p)
		_sfx_pool.append(p)

	_preload_available_audio()


func _preload_available_audio() -> void:
	var names: Array[String] = [
		"bgm_keep_loop",
		"sfx_jump",
		"sfx_dash",
		"sfx_slash",
		"sfx_spin_slash",
		"sfx_parry",
		"sfx_hit_enemy",
		"sfx_enemy_defeat",
		"sfx_crate_smash",
		"sfx_heal",
		"sfx_card_pick",
		"sfx_boss_slam",
		"sfx_relic_pickup",
		"sfx_player_hurt",
		"sfx_shrine_unlock",
		"sfx_victory",
	]
	for key in names:
		var path: String = AUDIO_DIR + key + ".wav"
		if ResourceLoader.exists(path):
			var res: Resource = load(path)
			if res is AudioStream:
				_streams[key] = res


func start_bgm() -> void:
	if _bgm_started:
		return
	if not _streams.has("bgm_keep_loop"):
		return
	var stream: AudioStream = _streams["bgm_keep_loop"]
	if stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
	_bgm_player.stream = stream
	_bgm_player.play()
	_bgm_started = true


func play_sfx(key: String, pitch_jitter: float = 0.06, volume_offset_db: float = 0.0) -> void:
	if not _streams.has(key) or _sfx_pool.is_empty():
		return
	var player: AudioStreamPlayer = _sfx_pool[_pool_idx]
	_pool_idx = (_pool_idx + 1) % _sfx_pool.size()
	player.stream = _streams[key] as AudioStream
	player.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	player.volume_db = -3.0 + volume_offset_db
	player.play()


func has_loaded_audio() -> bool:
	return not _streams.is_empty()
