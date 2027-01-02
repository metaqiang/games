extends Node
## Only crossing between the title and desk changes the performance.
## All three desk parts keep running on one clock, even under the CRT.
const TITLE = preload("res://audio/opening-bell.ogg")
const BED = preload("res://audio/ticker-room.ogg")
const RHYTHM = preload("res://audio/fast-tape.ogg")
const MARGIN = preload("res://audio/margin-call.ogg")
const CROSSFADE := 0.5
# Downbeats with different lead instruments. Rotate only on a fresh entrance,
# never on a new night, a mute toggle, or a visit to the map. No game RNG.
const ENTRANCES := [10.0, 60.0, 100.0, 40.0, 120.0, 0.0]
var stream := AudioStreamSynchronized.new()
var voice := AudioStreamPlayer.new()
var title_voice := AudioStreamPlayer.new()
var playback_enabled := DisplayServer.get_name()!="headless"
var title_mix := 1.0
var groove := 0.0
var pressure := 0.0
var level := 0.0
var _entrance := 0

func _ready() -> void:
	stream.stream_count=3
	stream.set_sync_stream(0,BED)
	stream.set_sync_stream(1,RHYTHM)
	stream.set_sync_stream(2,MARGIN)
	stream.set_sync_stream_volume(1,-80.)
	stream.set_sync_stream_volume(2,-80.)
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
		if player==voice:
			player.play(ENTRANCES[_entrance])
			_entrance=(_entrance+1)%ENTRANCES.size()
		else:
			player.play()

func mix_desk(d: Node2D,dt: float) -> void:
	if not playback_enabled: return
	if d.muted or not d.music_on or d.leaving:
		level=0.0
		voice.stream_paused=true
		title_voice.stream_paused=true
		return
	var target := 1.0 if d.screen=="title" else 0.0
	title_mix=target if level==0.0 else move_toward(title_mix,target,dt/CROSSFADE)
	var rhythm := 0.0
	var tension := 0.0
	var gain := 0.40
	match d.screen:
		"trade":
			rhythm=0.42+0.17*d.game.plays()+0.055*(d.game.act-1)
			if d.game.signed_contract: rhythm+=0.18
			if d.selected>=0: rhythm+=0.08
			# Follow only known stakes and audit nights. Never telegraph
			# whether the player will profit, bust, or meet the target.
			if d.stake==2: tension=0.42
			elif d.stake==4: tension=0.90
			if d.game.day%4==0: tension+=0.64
			if d.game.signed_contract: tension+=0.18
			tension=minf(tension,1.0)
			gain=0.445
			if d.reel>=0:
				gain=0.14
				rhythm=0.0
				tension=0.0
		"reward":
			rhythm=0.19 if d.game.needs_route() else 0.78
		"lost":
			gain=0.22
			tension=0.28
		"won":
			gain=0.47
			rhythm=0.97
	if d.calm:
		tension=0.0
		rhythm*=0.55
	if d.overlay!="":
		gain*=0.59
		rhythm*=0.18
		tension=0.0
	groove=lerpf(groove,rhythm,1-exp(-dt*3.4))
	pressure=lerpf(pressure,tension,1-exp(-dt*2.3))
	level=lerpf(level,gain,1-exp(-dt*(17 if gain<level else 3.2)))
	stream.set_sync_stream_volume(1,linear_to_db(maxf(.0001,groove)))
	stream.set_sync_stream_volume(2,linear_to_db(maxf(.0001,pressure)))
	_play_at(voice,level*(1.0-title_mix))
	_play_at(title_voice,level*title_mix)

func silence() -> void:
	voice.stop()
	title_voice.stop()

func _exit_tree() -> void:
	silence()
