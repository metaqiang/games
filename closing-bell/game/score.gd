extends Node
## Only crossing between the title and the desk changes the music.
## Both desk stems share one clock, including during menus and settlements.
const TITLE = preload("res://audio/opening-bell.ogg")
const BED = preload("res://audio/ticker-room.ogg")
const RHYTHM = preload("res://audio/fast-tape.ogg")
const CROSSFADE := 0.5
var stream := AudioStreamSynchronized.new()
var voice := AudioStreamPlayer.new()
var title_voice := AudioStreamPlayer.new()
var playback_enabled := DisplayServer.get_name()!="headless"
var title_mix := 1.0
var groove := 0.22
var level := 0.0

func _ready() -> void:
	stream.stream_count=2
	stream.set_sync_stream(0,BED)
	stream.set_sync_stream(1,RHYTHM)
	stream.set_sync_stream_volume(1,linear_to_db(groove))
	voice.stream=stream
	title_voice.stream=TITLE
	for player: AudioStreamPlayer in [voice,title_voice]:
		player.bus=&"Master"
		add_child(player)

func _play_at(player: AudioStreamPlayer, gain: float) -> void:
	if gain<=0.0:
		if player.has_stream_playback(): player.stop()
		return
	player.volume_linear=gain
	if player.stream_paused:
		player.stream_paused=false
	elif not player.playing:
		player.play()

func mix_desk(d: Node2D,dt: float) -> void:
	if not playback_enabled: return
	if d.muted or not d.music_on or d.leaving:
		level=0.0
		voice.stream_paused=true
		title_voice.stream_paused=true
		return
	# On startup or after navigating while muted, start only the visible scene.
	var target := 1.0 if d.screen=="title" else 0.0
	title_mix=target if level==0.0 else move_toward(title_mix,target,dt/CROSSFADE)
	var rhythm := 0.2
	var gain := 0.29
	match d.screen:
		"title":
			gain=0.25
		"trade":
			rhythm = 0.46+0.24*d.game.used.size()+0.085*(d.game.act-1)
			if d.game.signed_contract: rhythm+=0.19
			if d.stake==2: rhythm+=0.28
			if d.selected>=0: rhythm+=0.10
			gain=0.32
			if d.reel>=0: gain=0.15
		"reward":
			rhythm=1.12
			gain=0.345
		"lost":
			gain=0.145
			rhythm=0.08
		"won":
			gain=0.39
			rhythm=1.22
	if d.overlay!="":
		gain*=0.59
		rhythm*=0.58
	groove=lerpf(groove,rhythm,1-exp(-dt*4.6))
	level=lerpf(level,gain,1-exp(-dt*(14 if gain<level else 3.2)))
	stream.set_sync_stream_volume(1,linear_to_db(groove))
	_play_at(voice,level*(1.0-title_mix))
	_play_at(title_voice,level*title_mix)

func silence() -> void:
	voice.stop()
	title_voice.stop()

func _exit_tree() -> void:
	silence()
