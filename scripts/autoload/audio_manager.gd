extends Node
## Procedural audio synthesizer and bus controller for Music and SFX.

const SAMPLE_RATE: int = 22050
const SFX_POOL_SIZE: int = 6
const GUARD_FRAMES: int = 64

var _is_headless: bool = false
var _sfx_clips: Dictionary = {}
var _bgm_clips: Dictionary = {}
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _music_player: AudioStreamPlayer
var _current_world_idx: int = -1
var _music_looping: bool = false


func _ready() -> void:
	_is_headless = DisplayServer.get_name() == "headless"
	_build_players()
	if not _is_headless:
		_generate_sfx_clips()


## Applies Master, Music, and SFX linear volumes (0.0 .. 1.0) and mute flags.
func apply_volumes(
	master_lin: float,
	music_lin: float,
	sfx_lin: float,
	music_muted: bool,
	sfx_muted: bool
) -> void:
	_set_bus_state("Master", master_lin, false)
	_set_bus_state("Music", music_lin, music_muted)
	_set_bus_state("SFX", sfx_lin, sfx_muted)


## Plays a named SFX clip with optional pitch scaling (for match combos).
func play_sfx(clip_name: String, pitch_scale: float = 1.0) -> void:
	if _is_headless or _sfx_players.is_empty():
		return
	var stream: AudioStreamWAV = _sfx_clips.get(clip_name, null) as AudioStreamWAV
	if stream == null:
		return
	var player: AudioStreamPlayer = _sfx_players[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_players.size()
	player.stop()
	player.stream = stream
	player.pitch_scale = clampf(pitch_scale, 0.5, 2.5)
	player.play()


## Starts or switches the looping background track for the given world index (0..2).
func play_world_music(world_index: int) -> void:
	if _is_headless or _music_player == null:
		return
	var idx: int = clampi(world_index, 0, 2)
	if idx == _current_world_idx and _music_player.playing:
		return
	_current_world_idx = idx
	var stream: AudioStreamWAV = _get_or_build_bgm(idx)
	if stream == null:
		return
	_music_looping = true
	_music_player.stream = stream
	_music_player.play()


func _on_music_finished() -> void:
	if _music_looping and not _is_headless and _music_player != null and _music_player.stream != null:
		_music_player.call_deferred("play")


func _set_bus_state(bus_name: String, linear_val: float, muted: bool) -> void:
	var bus_idx: int = AudioServer.get_bus_index(bus_name)
	if bus_idx < 0:
		return
	var clamped: float = clampf(linear_val, 0.0, 1.0)
	var db: float = -80.0 if clamped <= 0.001 else linear_to_db(clamped)
	AudioServer.set_bus_volume_db(bus_idx, db)
	AudioServer.set_bus_mute(bus_idx, muted or clamped <= 0.001)


func _build_players() -> void:
	var sfx_bus: StringName = &"SFX" if AudioServer.get_bus_index("SFX") >= 0 else &"Master"
	var music_bus: StringName = &"Music" if AudioServer.get_bus_index("Music") >= 0 else &"Master"

	for i: int in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "SFXPlayer%d" % i
		p.bus = sfx_bus
		p.volume_db = -4.0
		add_child(p)
		_sfx_players.append(p)

	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	_music_player.bus = music_bus
	_music_player.volume_db = -8.0
	_music_player.finished.connect(_on_music_finished)
	add_child(_music_player)


func _generate_sfx_clips() -> void:
	_sfx_clips["swap"] = _synth_sweep(320.0, 510.0, 0.09, 0.28)
	_sfx_clips["invalid"] = _synth_sweep(210.0, 130.0, 0.14, 0.30)
	_sfx_clips["pop"] = _synth_pop()
	_sfx_clips["click"] = _synth_sweep(720.0, 620.0, 0.04, 0.22)
	_sfx_clips["win"] = _synth_sequence([523.25, 659.25, 783.99, 1046.5], 0.13, 0.30)
	_sfx_clips["lose"] = _synth_sequence([392.0, 349.23, 293.66], 0.16, 0.28)
	_sfx_clips["ice_break"] = _synth_sequence([1240.0, 1680.0, 2120.0], 0.045, 0.26)
	_sfx_clips["choco_melt"] = _synth_sweep(380.0, 150.0, 0.20, 0.32)
	_sfx_clips["cloud_poof"] = _synth_sweep(420.0, 740.0, 0.16, 0.24)
	_sfx_clips["special_spawn"] = _synth_sequence([659.25, 880.0, 1174.66, 1567.98], 0.055, 0.30)
	_sfx_clips["striped_blast"] = _synth_sweep(1380.0, 260.0, 0.24, 0.34)
	_sfx_clips["wrapped_boom"] = _synth_explosion()
	_sfx_clips["color_zap"] = _synth_sequence([587.33, 783.99, 987.77, 1318.51, 1760.0], 0.048, 0.30)
	_sfx_clips["mega_combo"] = _synth_sequence([261.63, 392.0, 523.25, 783.99, 1046.5, 1567.98], 0.055, 0.34)


func _get_or_build_bgm(world_index: int) -> AudioStreamWAV:
	var idx: int = clampi(world_index, 0, 2)
	if _bgm_clips.has(idx):
		return _bgm_clips[idx] as AudioStreamWAV
	var stream: AudioStreamWAV
	match idx:
		0:
			# 0: Frutalandia (sunny C-major pentatonic)
			stream = _synth_bgm_loop(
				[523.25, 659.25, 783.99, 659.25, 880.0, 783.99, 659.25, 587.33,
				 523.25, 659.25, 783.99, 1046.5, 880.0, 783.99, 659.25, 587.33],
				130.81,
				0.40
			)
		1:
			# 1: ChocoFizz (warm bouncy D-minor/dorian)
			stream = _synth_bgm_loop(
				[293.66, 349.23, 440.0, 523.25, 440.0, 392.0, 349.23, 329.63,
				 293.66, 440.0, 523.25, 587.33, 523.25, 440.0, 392.0, 349.23],
				146.83,
				0.38
			)
		_:
			# 2: Nube Dulce (dreamy F-major lullaby)
			stream = _synth_bgm_loop(
				[349.23, 440.0, 523.25, 659.25, 587.33, 523.25, 440.0, 392.0,
				 349.23, 523.25, 659.25, 698.46, 659.25, 523.25, 440.0, 392.0],
				174.61,
				0.46
			)
	_bgm_clips[idx] = stream
	return stream


func _synth_sweep(f0: float, f1: float, duration: float, amp: float) -> AudioStreamWAV:
	var count: int = int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(maxi(count - 1, 1))
		var freq: float = lerpf(f0, f1, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env: float = sin(t * PI) * (1.0 - t * 0.45)
		samples[i] = sin(phase) * env * amp
	return _pack_wav(samples, false)


func _synth_pop() -> AudioStreamWAV:
	var duration: float = 0.13
	var count: int = int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(480.0, 860.0, sqrt(t))
		phase += TAU * freq / float(SAMPLE_RATE)
		var env: float = exp(-t * 10.0) * minf(1.0, t * 25.0)
		samples[i] = (sin(phase) * 0.75 + sin(phase * 2.0) * 0.25) * env * 0.38
	return _pack_wav(samples, false)


func _synth_explosion() -> AudioStreamWAV:
	var duration: float = 0.34
	var count: int = int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(240.0, 48.0, sqrt(t))
		phase += TAU * freq / float(SAMPLE_RATE)
		var crunch: float = sin(float(i) * 1.37) * exp(-t * 14.0) * 0.25
		var env: float = exp(-t * 7.5) * minf(1.0, t * 40.0)
		samples[i] = clampf((sin(phase) * env + crunch) * 0.44, -0.95, 0.95)
	return _pack_wav(samples, false)


func _synth_sequence(notes: Array[float], step_sec: float, amp: float) -> AudioStreamWAV:
	var step_samples: int = int(step_sec * SAMPLE_RATE)
	var total: int = step_samples * notes.size()
	var samples := PackedFloat32Array()
	samples.resize(total)
	for n_idx: int in range(notes.size()):
		var freq: float = notes[n_idx]
		var offset: int = n_idx * step_samples
		for i: int in range(step_samples):
			var t: float = float(i) / float(step_samples)
			var env: float = exp(-t * 4.5) * minf(1.0, t * 22.0)
			var s: float = sin(TAU * freq * float(i) / float(SAMPLE_RATE))
			samples[offset + i] = s * env * amp
	return _pack_wav(samples, false)


func _synth_bgm_loop(notes: Array[float], bass_hz: float, step_sec: float) -> AudioStreamWAV:
	var step_samples: int = int(step_sec * SAMPLE_RATE)
	var total: int = step_samples * notes.size()
	var samples := PackedFloat32Array()
	samples.resize(total)
	var bass_phase: float = 0.0
	for n_idx: int in range(notes.size()):
		var freq: float = notes[n_idx]
		var offset: int = n_idx * step_samples
		var bar_bass: float = bass_hz if (n_idx % 8) < 4 else bass_hz * 1.12246
		for i: int in range(step_samples):
			var t: float = float(i) / float(step_samples)
			var env: float = exp(-t * 3.8) * minf(1.0, t * 30.0)
			var melody: float = (
				sin(TAU * freq * float(i) / float(SAMPLE_RATE)) * 0.75
				+ sin(TAU * freq * 2.0 * float(i) / float(SAMPLE_RATE)) * 0.15
			) * env * 0.14
			bass_phase += TAU * bar_bass / float(SAMPLE_RATE)
			var bass: float = sin(bass_phase) * 0.06
			samples[offset + i] = clampf(melody + bass, -0.95, 0.95)
	return _pack_wav(samples, true)


func _pack_wav(samples: PackedFloat32Array, _loop: bool) -> AudioStreamWAV:
	var n: int = samples.size()
	var fade_len: int = mini(64, n / 2)
	var bytes := PackedByteArray()
	bytes.resize((n + GUARD_FRAMES) * 2)
	for i: int in range(n):
		var env: float = 1.0
		if fade_len > 0:
			if i < fade_len:
				env = 0.5 - 0.5 * cos(PI * float(i) / float(fade_len))
			elif i >= n - fade_len:
				var rem: int = n - 1 - i
				env = 0.5 - 0.5 * cos(PI * float(rem) / float(fade_len))
		var s16: int = clampi(int(samples[i] * env * 32767.0), -32768, 32767)
		bytes.encode_s16(i * 2, s16)
	# Trailing silent guard frames prevent native resampler out-of-bounds reads on mobile ARM64
	for g: int in range(n, n + GUARD_FRAMES):
		bytes.encode_s16(g * 2, 0)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.loop_begin = 0
	wav.loop_end = 0
	return wav
