class_name SoundManager
extends Node
## Zero-asset procedural audio synthesizer using AudioStreamWAV PCM buffers.
## Provides pitched engine hum, boost jet loop, ball impacts, jump whoosh,
## boost pad chime, goal horn + cheer burst, and UI click sounds.

const SAMPLE_RATE := 22050

var _engine_player: AudioStreamPlayer
var _boost_player: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_index: int = 0

var _wav_jump: AudioStreamWAV
var _wav_dodge: AudioStreamWAV
var _wav_ball_hit: AudioStreamWAV
var _wav_pad: AudioStreamWAV
var _wav_goal: AudioStreamWAV
var _wav_click: AudioStreamWAV
var _wav_chant: AudioStreamWAV


func _ready() -> void:
	_wav_jump = _synth_sweep(170.0, 420.0, 0.16, 0.45, false)
	_wav_dodge = _synth_sweep(220.0, 620.0, 0.22, 0.50, true)
	_wav_ball_hit = _synth_thump(150.0, 48.0, 0.19, 0.72)
	_wav_pad = _synth_chime(560.0, 980.0, 0.24, 0.38)
	_wav_goal = _synth_goal_horn(1.15)
	_wav_click = _synth_sweep(640.0, 420.0, 0.045, 0.22, false)
	_wav_chant = _synth_crowd_chant(1.1)

	_engine_player = AudioStreamPlayer.new()
	_engine_player.stream = _synth_engine_loop()
	_engine_player.volume_db = -30.0
	add_child(_engine_player)
	_engine_player.play()

	_boost_player = AudioStreamPlayer.new()
	_boost_player.stream = _synth_boost_loop()
	_boost_player.volume_db = -80.0
	add_child(_boost_player)
	_boost_player.play()

	for i in range(6):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_sfx_players.append(p)


func update_car_audio(speed_ratio: float, boosting: bool, paused: bool) -> void:
	var eng_gain: float = GameSettings.get_bus_gain("engine")
	var sfx_gain: float = GameSettings.get_bus_gain("sfx")
	if paused:
		_engine_player.volume_db = -80.0
		_boost_player.volume_db = -80.0
		return

	var t: float = clampf(speed_ratio, 0.0, 1.35)
	_engine_player.pitch_scale = lerpf(0.75, 2.05, t)
	var eng_vol: float = lerpf(0.08, 0.32, clampf(t, 0.0, 1.0)) * eng_gain
	_engine_player.volume_db = linear_to_db(maxf(eng_vol, 0.0001))

	var target_boost_db: float = linear_to_db(maxf(0.30 * sfx_gain, 0.0001)) if boosting else -80.0
	_boost_player.volume_db = lerpf(_boost_player.volume_db, target_boost_db, 0.25)


func play_jump() -> void:
	_play_wav(_wav_jump, "sfx", 0.75, randf_range(0.95, 1.08))


func play_dodge() -> void:
	_play_wav(_wav_dodge, "sfx", 0.85, randf_range(0.92, 1.06))


func play_ball_hit(hit_speed: float) -> void:
	var power: float = clampf(hit_speed / 30.0, 0.3, 1.15)
	_play_wav(_wav_ball_hit, "sfx", power * 0.9, lerpf(0.82, 1.28, clampf(hit_speed / 42.0, 0.0, 1.0)))


func play_boost_pad() -> void:
	_play_wav(_wav_pad, "sfx", 0.72, randf_range(0.98, 1.06))


func play_goal() -> void:
	_play_wav(_wav_goal, "crowd", 0.95, 1.0)


func play_click() -> void:
	_play_wav(_wav_click, "sfx", 0.45, 1.0)


func play_crowd_chant() -> void:
	_play_wav(_wav_chant, "crowd", 0.65, randf_range(0.95, 1.08))


func _play_wav(wav: AudioStreamWAV, channel: String, gain_mult: float, pitch: float) -> void:
	if wav == null or _sfx_players.is_empty():
		return
	var g: float = GameSettings.get_bus_gain(channel) * gain_mult
	if g <= 0.005:
		return
	var p: AudioStreamPlayer = _sfx_players[_sfx_index]
	_sfx_index = (_sfx_index + 1) % _sfx_players.size()
	p.stream = wav
	p.pitch_scale = pitch
	p.volume_db = linear_to_db(maxf(g, 0.0001))
	p.play()


func _make_wav(samples: PackedByteArray, loop: bool = false) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = samples
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav


func _push_sample(buf: PackedByteArray, idx: int, val: float) -> void:
	# Godot 4 AudioStreamWAV FORMAT_8_BITS uses signed 8-bit PCM (-128..127)
	var s: int = clampi(int(roundf(clampf(val, -1.0, 1.0) * 127.0)), -128, 127)
	buf[idx] = s & 0xFF


func _synth_engine_loop() -> AudioStreamWAV:
	var n: int = int(SAMPLE_RATE * 0.25)
	var buf := PackedByteArray()
	buf.resize(n)
	var freq: float = 72.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var v: float = sin(TAU * freq * t) * 0.55 + sin(TAU * freq * 2.0 * t) * 0.25 + sin(TAU * freq * 3.0 * t) * 0.14
		_push_sample(buf, i, v * 0.55)
	return _make_wav(buf, true)


func _synth_boost_loop() -> AudioStreamWAV:
	var n: int = int(SAMPLE_RATE * 0.5)
	var buf := PackedByteArray()
	buf.resize(n)
	var lp: float = 0.0
	for i in range(n):
		var noise: float = randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.22)
		var roar: float = sin(TAU * 115.0 * float(i) / float(SAMPLE_RATE)) * 0.18
		_push_sample(buf, i, (lp * 0.8 + roar) * 0.72)
	return _make_wav(buf, true)


func _synth_sweep(f0: float, f1: float, dur: float, amp: float, add_noise: bool) -> AudioStreamWAV:
	var n: int = maxi(int(SAMPLE_RATE * dur), 128)
	var buf := PackedByteArray()
	buf.resize(n)
	var phase: float = 0.0
	for i in range(n):
		var u: float = float(i) / float(n)
		var f: float = lerpf(f0, f1, u)
		phase += TAU * f / float(SAMPLE_RATE)
		var env: float = (1.0 - u) * minf(u * 14.0, 1.0)
		var s: float = sin(phase)
		if add_noise:
			s = s * 0.65 + randf_range(-1.0, 1.0) * 0.35
		_push_sample(buf, i, s * env * amp)
	return _make_wav(buf, false)


func _synth_thump(f0: float, f1: float, dur: float, amp: float) -> AudioStreamWAV:
	var n: int = maxi(int(SAMPLE_RATE * dur), 128)
	var buf := PackedByteArray()
	buf.resize(n)
	var phase: float = 0.0
	for i in range(n):
		var u: float = float(i) / float(n)
		var f: float = lerpf(f0, f1, pow(u, 0.45))
		phase += TAU * f / float(SAMPLE_RATE)
		var env: float = exp(-u * 9.0)
		var body: float = sin(phase) * 0.8 + randf_range(-1.0, 1.0) * exp(-u * 28.0) * 0.35
		_push_sample(buf, i, body * env * amp)
	return _make_wav(buf, false)


func _synth_chime(f0: float, f1: float, dur: float, amp: float) -> AudioStreamWAV:
	var n: int = maxi(int(SAMPLE_RATE * dur), 128)
	var buf := PackedByteArray()
	buf.resize(n)
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = float(i) / float(n)
		var env: float = (1.0 - u) * minf(u * 20.0, 1.0)
		var s: float = sin(TAU * f0 * t) * 0.5 + sin(TAU * f1 * t) * 0.5
		_push_sample(buf, i, s * env * amp)
	return _make_wav(buf, false)


func _synth_goal_horn(dur: float) -> AudioStreamWAV:
	var n: int = maxi(int(SAMPLE_RATE * dur), 256)
	var buf := PackedByteArray()
	buf.resize(n)
	var lp: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = float(i) / float(n)
		var horn_env: float = clampf(minf(u * 12.0, (1.0 - u) * 3.5), 0.0, 1.0)
		var horn: float = sin(TAU * 130.8 * t) * 0.38 + sin(TAU * 164.8 * t) * 0.28 + sin(TAU * 196.0 * t) * 0.24
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.16)
		var crowd: float = lp * 0.48 * clampf(sin(u * PI) * 1.3, 0.0, 1.0)
		_push_sample(buf, i, (horn * horn_env * 0.72 + crowd) * 0.8)
	return _make_wav(buf, false)


func _synth_crowd_chant(dur: float) -> AudioStreamWAV:
	var n: int = maxi(int(SAMPLE_RATE * dur), 256)
	var buf := PackedByteArray()
	buf.resize(n)
	var lp: float = 0.0
	for i in range(n):
		var u: float = float(i) / float(n)
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.14)
		# Rhythmic two-beat stadium chant swell ("Let's go! *clap*")
		var beat: float = 0.45 + 0.55 * absf(sin(u * TAU * 2.0))
		var env: float = clampf(sin(u * PI) * 1.4, 0.0, 1.0)
		_push_sample(buf, i, lp * beat * env * 0.58)
	return _make_wav(buf, false)
