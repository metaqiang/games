extends Node
## One-shot desk sounds. The noise generator never consumes the market's RNG.

const RATE := 22050
const PEAKS := {
	"hover": 0.035, "click": 0.087, "paper": 0.112, "ticker": 0.073,
	"bell": 0.145, "loss": 0.154, "breaker": 0.162,
	"chime": 0.145, "jackpot": 0.17, "stamp": 0.153, "undo": 0.090, "wing": 0.088,
	"tally": 0.114, "shuffle": 0.113, "cash": 0.134, "sweep": 0.042,
	"epiphany": 0.125, "rewind_echo": 0.072, "moon_hum": 0.085,
	"leaf": 0.033,
}

var _noise := RandomNumberGenerator.new()
var _players: Dictionary[String, AudioStreamPlayer] = {}
var _quiet := false
var _next_hover := 0
var _next_click := 0
var _next_sweep := 0


func _ready() -> void:
	_noise.seed = 190729
	for id: String in PEAKS:
		var voice := AudioStreamPlayer.new()
		voice.name = id.capitalize()
		voice.bus = &"Master"
		voice.stream = _render(id)
		# Repeated actions replace only their own sound.
		voice.max_polyphony = 1
		add_child(voice)
		_players[id] = voice


func set_quiet(muted: bool) -> void:
	if muted == _quiet:
		return
	_quiet = muted
	if muted:
		for voice: AudioStreamPlayer in _players.values():
			voice.stop()


# Tighten or slacken the spring according to the actual change on the slip.
# Use the same sample, so rapid plays cannot build up additional voices.
func impression(changed_candles: int) -> void:
	if _quiet: return
	_players["stamp"].pitch_scale = 0.96 + 0.035*mini(changed_candles,5)


# A progressively firmer ratchet. Consecutive gains climb by semitones; losses drop dull.
func tally(i: int, step: int, count: int, streak_hits: int = 0) -> void:
	if _quiet: return
	var voice := _players["tally"]
	var progress := 4.0 * i / maxf(1.0, float(count - 1))
	if step > 0:
		var climb := pow(2.0, minf(float(maxi(streak_hits - 1, 0)), 7.0) / 12.0)
		voice.pitch_scale = clampf(0.96 * climb + 0.025 * progress, 0.94, 1.56)
		voice.volume_linear = 0.80 + 0.045 * progress + 0.08 * tanh(step / 6.0)
	elif step < 0:
		voice.pitch_scale = clampf(0.76 - 0.06 * tanh(absf(step) / 6.0), 0.64, 0.78)
		voice.volume_linear = 0.82 + 0.05 * tanh(absf(step) / 6.0)
	else:
		voice.pitch_scale = 0.92 + 0.03 * progress
		voice.volume_linear = 0.72
	voice.play()


func cue(id: String) -> void:
	if _quiet or not _players.has(id):
		return
	var voice := _players[id]
	# Don't rattle every key when a mouse sweeps across the whole chart.
	# The deliberate action always wins over a coincident pointer crossing.
	var now := Time.get_ticks_msec()
	if id in ["hover","leaf"]:
		if now < _next_hover or voice.playing:
			return
		_next_hover = now + 98
	else:
		if id == "sweep":
			if now < _next_sweep:
				return
			_next_sweep = now + 60
		elif id == "click":
			if now < _next_click:
				return
			_next_click = now + 55
		_next_hover = now + 105
	if id not in ["bell", "loss", "breaker", "epiphany", "rewind_echo", "moon_hum"]:
		voice.pitch_scale = _noise.randf_range(0.965, 1.035)
	voice.play()


func _render(id: String) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	match id:
		"leaf":
			# Only the leading edge flexes as a finger approaches the paper.
			samples.resize(int(RATE * .091))
			_sweep(samples,.0,.071,.13,.54,.68)
			_rustle(samples,.037,.032,.39)
		"hover":
			samples.resize(int(RATE * 0.035))
			_strike(samples, 0.0, 765, 0.004, 0.55)
			_rustle(samples, 0.0, 0.011, 0.89)
		"click":
			samples.resize(int(RATE * 0.106))
			# Key travel, typebar impact, spring return.
			_rustle(samples, 0.0, 0.009, 1.0)
			_strike(samples, 0.002, 720, 0.007, 0.66)
			_strike(samples, 0.014, 275, 0.012, 0.81)
			_rustle(samples, 0.014, 0.012, 1.3)
			_strike(samples, 0.052, 1430, 0.004, 0.43)
			_rustle(samples, 0.052, 0.008, 0.8)
		"paper":
			# Slide on felt, bending cardstock, then the other corner landing.
			samples.resize(int(RATE * 0.216))
			_sweep(samples, 0.0, 0.102, 0.17, 0.63, 1.1)
			_rustle(samples, 0.052, 0.026, 0.58)
			_strike(samples, 0.081, 356, 0.009, 0.70)
			_rustle(samples, 0.081, 0.011, 1.3)
			_strike(samples, 0.099, 199, 0.014, 0.54)
			_sweep(samples, 0.099, 0.089, 0.51, 0.12, 0.82)
		"undo":
			# Lift the corner first. Leave out the downward thud.
			samples.resize(int(RATE * 0.19))
			_strike(samples, 0.0, 420, 0.008, 0.41)
			_rustle(samples, 0.0, 0.017, 1.15)
			_sweep(samples, 0.008, 0.151, 0.62, 0.10, 1.25)
			_rustle(samples, 0.064, 0.026, 0.46)
		"stamp":
			# Keep the stamp, undo and wing samples used in the original score
			# byte-identical even after removing the earlier ambience pass.
			_noise.state = 4334495384860155560
			# Rubber hitting an oak desk and the handle bouncing back.
			samples.resize(int(RATE * 0.291))
			_sweep(samples, 0.0, 0.035, 0.09, 0.29, 0.97)
			_strike(samples, 0.028, 136, 0.033, 1.1)
			_strike(samples, 0.028, 259, 0.016, 0.85)
			_strike(samples, 0.029, 587, 0.006, 0.55)
			_rustle(samples, 0.028, 0.019, 1.45)
			_strike(samples, 0.111, 381, 0.013, 0.32)
			_rustle(samples, 0.111, 0.013, 0.85)
			_sweep(samples, 0.124, 0.113, 0.36, 0.12, 0.59)
		"wing":
			# Two unequal, soft beats of air with a dry feather edge.
			samples.resize(int(RATE * 0.47))
			_sweep(samples, 0.0, 0.231, 0.042, 0.17, 1.38)
			_sweep(samples, 0.102, 0.107, 0.39, 0.07, 0.4)
			_sweep(samples, 0.185, 0.266, 0.16, 0.03, 1.0)
			_rustle(samples, 0.225, 0.077, 0.123)
		"ticker":
			samples.resize(int(RATE * 0.072))
			_strike(samples, 0.0, 860, 0.005, 0.65)
			_rustle(samples, 0.0, 0.01, 0.84)
			_strike(samples, 0.018, 1621, 0.005, 0.42)
			_strike(samples, 0.018, 474, 0.008, 0.41)
			_rustle(samples, 0.018, 0.008, 0.76)
		"tally":
			# A steel tooth catches, the wheel seats and the spring rebounds.
			samples.resize(int(RATE * 0.096))
			_rustle(samples, 0.0, 0.007, 1.4)
			_strike(samples, 0.0, 1881, 0.004, 0.62)
			_strike(samples, 0.001, 723, 0.007, 0.77)
			_strike(samples, 0.009, 242, 0.013, 0.77)
			_rustle(samples, 0.013, 0.009, 1.05)
			_strike(samples, 0.022, 2817, 0.006, 0.33)
			_strike(samples, 0.023, 527, 0.009, 0.41)
		"sweep":
			# The edge of a card brushing the felt between two targets.
			samples.resize(int(RATE * 0.055))
			_sweep(samples, 0.0, 0.053, 0.59, 0.06, 1.0, 0.11)
			_strike(samples, 0.008, 417, 0.006, 0.18)
		"shuffle":
			# The corners fan out in quick succession, then settle together.
			samples.resize(int(RATE * 0.315))
			_sweep(samples, 0.0, 0.237, 0.08, 0.32, 0.51)
			for n in 5:
				var at := 0.003 + 0.031*n + 0.004*n*n
				_sweep(samples, at, 0.039, 0.61, 0.15, 0.95)
				_strike(samples, at, 538 - 47*n, 0.007, 0.65)
				_rustle(samples, at + 0.009, 0.009, 0.73)
			_strike(samples, 0.215, 196, 0.016, 0.52)
			_sweep(samples, 0.215, 0.097, 0.32, 0.05, 0.78)
		"cash":
			# Inharmonic coin rims scatter on the tray and bounce to a stop.
			samples.resize(int(RATE * 0.321))
			_strike(samples, 0.0, 305, 0.019, 0.67)
			for n in 4:
				var at: float = [0.0, 0.060, 0.096, 0.121][n]
				var hz: float = [1746.0, 2151.0, 1713.0, 2217.0][n]
				var force: float = [1.0, 0.83, 0.44, 0.24][n]
				_rustle(samples, at, 0.007, 1.15 * force)
				_strike(samples, at, hz, 0.025, 0.63 * force)
				_strike(samples, at, hz * 2.37, 0.019, 0.4 * force)
				_strike(samples, at + 0.005, hz * 1.054, 0.021, 0.28 * force)
				_strike(samples, at + 0.002, 742, 0.008, 0.45 * force)
		"bell":
			samples.resize(int(RATE * 1.58))
			# A single clapper. Slightly split shell modes beat as the brass decays.
			_rustle(samples, 0.0, 0.013, 0.7)
			_strike(samples, 0.001, 289, 0.018, 0.32)
			_strike(samples, 0.003, 972, 0.328, 0.69)
			_strike(samples, 0.003, 975.1, 0.283, 0.26)
			_strike(samples, 0.003, 2229, 0.119, 0.25)
			_strike(samples, 0.003, 3694, 0.036, 0.13)
		"chime","jackpot":
			samples.resize(int(RATE*1.28))
			for i in (4 if id=="jackpot" else 1):
				var hz: float = [659.25,830.61,987.77,1318.51][i]
				var when := 0.175+i*0.071
				_strike(samples,when,hz,0.23,0.92)
				_strike(samples,when,hz*2.008,0.09,0.21)
				_strike(samples,when,hz*3.99,0.043,0.14)
		"loss":
			samples.resize(int(RATE * 0.46))
			_rustle(samples, 0.0, 0.047, 0.24)
			_strike(samples, 0.0, 94, 0.065, 1.05)
			_strike(samples, 0.001, 153, 0.047, 0.68)
			_strike(samples, 0.004, 366, 0.019, 0.4)
			_strike(samples, 0.071, 109, 0.034, 0.31)
		"breaker":
			# Heavy electrical relay tripping open on forced stop-loss.
			samples.resize(int(RATE * 0.34))
			_rustle(samples, 0.0, 0.018, 1.55)
			_strike(samples, 0.0, 1480, 0.009, 0.85)
			_strike(samples, 0.003, 118, 0.048, 1.15)
			_strike(samples, 0.014, 620, 0.016, 0.62)
			_strike(samples, 0.022, 60, 0.095, 0.58)
			_rustle(samples, 0.026, 0.065, 0.34)
		"epiphany":
			# Quiet celestial fifth + ninth harmonic bloom (inspired by Braid & The Witness).
			samples.resize(int(RATE * 2.15))
			var freqs: Array[float] = [293.66, 440.0, 659.25, 880.0, 1174.66]
			for i in freqs.size():
				var at := 0.04 + i * 0.095
				_strike(samples, at, freqs[i], 0.48, 0.56 - i * 0.06)
				_strike(samples, at, freqs[i] * 2.002, 0.22, 0.14)
		"rewind_echo":
			# Reversed-envelope harmonic breath when folding time back with Z.
			samples.resize(int(RATE * 0.34))
			_swell(samples, 0.0, 0.28, 523.25, 0.48)
			_swell(samples, 0.03, 0.25, 392.0, 0.42)
			_swell(samples, 0.06, 0.22, 783.99, 0.22)
		"moon_hum":
			# Delicate glass-harp resonance when awakening the Title Moon thread.
			samples.resize(int(RATE * 1.15))
			_swell(samples, 0.0, 0.42, 440.0, 0.38)
			_strike(samples, 0.12, 659.25, 0.34, 0.44)
			_strike(samples, 0.24, 987.77, 0.28, 0.26)
	var peak := 0.0001
	for sample: float in samples:
		peak = maxf(peak, absf(sample))
	var gain: float = PEAKS[id] * 32767.0 / peak
	var pcm := PackedByteArray()
	pcm.resize(samples.size() * 2)
	for i in samples.size():
		pcm.encode_s16(2 * i, roundi(samples[i] * gain))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = pcm
	return wav


func _strike(out: PackedFloat32Array, delay: float, hz: float, decay: float, level: float) -> void:
	var start := int(delay * RATE)
	var count := mini(out.size() - start, int(decay * 7.0 * RATE))
	var damp := exp(-1.0 / (decay * RATE))
	var phase := TAU * hz / RATE
	for i in count:
		var edge := minf(1.0, mini(i, count - 1 - i) / 17.0)
		out[start + i] += sin(phase * i) * level * edge
		level *= damp


func _swell(out: PackedFloat32Array, delay: float, length_sec: float, hz: float, level: float) -> void:
	var start := int(delay * RATE)
	var count := mini(out.size() - start, int(length_sec * RATE))
	var phase := TAU * hz / RATE
	for i in count:
		var t := float(i) / maxf(1.0, float(count - 1))
		var env := pow(t, 2.2) * (1.0 - smoothstep(0.86, 1.0, t))
		out[start + i] += sin(phase * i) * level * env


func _rustle(out: PackedFloat32Array, delay: float, length_sec: float, level: float) -> void:
	_sweep(out, delay, length_sec, 0.52, 0.52, level, 0.18)


func _sweep(out: PackedFloat32Array, delay: float, length_sec: float, opening: float, closing: float, level: float, bass: float = 0.033) -> void:
	var start := int(delay * RATE)
	var count := mini(out.size() - start, int(length_sec * RATE))
	var last := 0.0
	var low := 0.0
	for i in count:
		var t := float(i) / (count - 1)
		last += lerpf(opening, closing, t) * (_noise.randf_range(-1.0, 1.0) - last)
		low += bass * (last - low)
		out[start + i] += (last - low) * sin(PI * t) * level
