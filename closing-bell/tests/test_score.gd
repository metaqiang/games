extends SceneTree
## godot --headless --path game --script "$PWD/tests/test_score.gd"
## Drive the real score without a save file or display.
const Desk = preload("res://desk.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)

func _run() -> void:
	var d := Desk.new()
	var s := d.score
	s.playback_enabled = true
	root.add_child(s)
	_check(s.TITLE.loop and s.TITLE.bpm==90 and s.TITLE.bar_beats==3 and s.TITLE.beat_count==72, "title waltz")
	_check(s.stream.stream_count==3, "three synchronized parts")
	for i in 3:
		var stem := s.stream.get_sync_stream(i) as AudioStreamOggVorbis
		_check(stem.loop and stem.loop_offset==0. and is_equal_approx(stem.get_length(),160.), "desk loop %d"%i)
		_check(stem.bpm==96 and stem.bar_beats==4 and stem.beat_count==256, "desk grid %d"%i)
	for at: float in s.ENTRANCES:
		_check(at>=0 and at<s.BED.get_length() and is_zero_approx(fmod(at, 2.5)), "entry on downbeat")
	_check(d.game.start(2026), "deal")
	d.screen="trade"
	s.mix_desk(d,2.)
	var playback:=s.voice.get_stream_playback()
	var level:=s.level
	var groove:=s.groove
	_check(s.voice.playing and not s.title_voice.playing and s.pressure==0., "open on the acoustic part")
	d.game.used.append(0)
	d.stake=2
	s.mix_desk(d,2.)
	var two:=s.stream.get_sync_stream_volume(2)
	_check(s.groove>groove and two > -10., "card pulse and double exposure")
	d.stake=4
	s.mix_desk(d,2.)
	_check(s.stream.get_sync_stream_volume(2)>two+4., "fourfold risk")
	d.stake=1
	d.game.day=4
	s.mix_desk(d,2.)
	_check(s.pressure>.6, "audit stays tense at one times")
	d.reel=0.
	s.mix_desk(d,Desk.STRIKE)
	_check(s.level<.50*level, "duck before the bell")
	d.reel=-1.
	d.overlay="deck"
	s.mix_desk(d,2.)
	_check(s.pressure<.01 and s.groove<.16 and s.level<.65*level, "space for reading")
	d.overlay=""
	d.calm=true
	s.mix_desk(d,2.)
	_check(s.pressure<.01 and s.groove<groove, "quiet arrangement")
	d.music_on=false
	s.mix_desk(d,.1)
	_check(s.voice.stream_paused, "pause music")
	d.music_on=true
	s.mix_desk(d,.1)
	_check(s.voice.playing and s.voice.get_stream_playback()==playback, "keep the transport across actions and unmute")
	d.screen="title"
	s.mix_desk(d,.65)
	d.screen="trade"
	s.mix_desk(d,.65)
	_check(s.voice.playing and s._entrance==2, "rotate only on returning to the desk")
	# The dummy driver is asynchronous, even under --fixed-fps.
	var deadline:=Time.get_ticks_msec()+1200
	while s.voice.get_playback_position()<=s.ENTRANCES[1] and Time.get_ticks_msec()<deadline:
		OS.delay_msec(5)
		await process_frame
	_check(s.voice.get_playback_position()>s.ENTRANCES[1], "second entrance plays from the next phrase")
	s.silence()
	_check(not s.voice.has_stream_playback() and not s.title_voice.has_stream_playback(), "stop both players")
	s.free()
	d.foley.free()
	d.free()
	deadline=Time.get_ticks_msec()+220
	while Time.get_ticks_msec()<deadline:
		OS.delay_msec(5)
		await process_frame
	print("Score: ",checks," checks, ",failures," failures")
	quit(int(failures>0))
