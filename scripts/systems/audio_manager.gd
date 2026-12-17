extends Node
## Audio (autoload "Audio")
## Plays sound effects and music. Every sound is synthesised in code at runtime,
## so the game never fails because of a missing audio file.
## To replace a sound, drop a file named <id>.ogg / .wav / .mp3 into
## res://assets/audio/ (e.g. "tag.ogg", "music_menu.ogg") — it is used automatically.

const RATE := 22050

var _cache: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _music: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _music_id := ""
var _pending_music: Dictionary = {}
var _mutex := Mutex.new()
var _voice: AudioStreamPlayer
var _voice_queue: Array[String] = []
var _voice_last: Dictionary = {}
var voice_log: Array[String] = []   # ids played, newest last (used by tests)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_bus("Music")
	_ensure_bus("SFX")
	_ensure_bus("Voice")
	_voice = AudioStreamPlayer.new()
	_voice.bus = "Voice"
	add_child(_voice)
	_voice.finished.connect(_next_voice)
	for i in 16:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	add_child(_music)
	_ambience = AudioStreamPlayer.new()
	_ambience.bus = "SFX"
	add_child(_ambience)


func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) != -1:
		return
	AudioServer.add_bus()
	var idx := AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, "Master")


# ---------------------------------------------------------------- public API
func get_stream(id: String) -> AudioStream:
	if _cache.has(id):
		return _cache[id]
	var s: AudioStream = _load_override(id)
	if s == null:
		s = _synth(id)
	_cache[id] = s
	return s


func play(id: String, volume_db := 0.0, pitch := 1.0) -> void:
	var s := get_stream(id)
	if s == null:
		return
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = s
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


## Plays a sound with simple distance attenuation relative to the active camera.
func play_at(id: String, pos: Vector3, volume_db := 0.0, max_dist := 32.0) -> void:
	var vp := get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp else null
	if cam == null:
		play(id, volume_db)
		return
	var d := cam.global_position.distance_to(pos)
	if d > max_dist:
		return
	var att := 1.0 - d / max_dist
	play(id, volume_db + linear_to_db(maxf(att * att, 0.001)), randf_range(0.94, 1.06))


## Music tracks are generated on a worker thread so they never freeze the game.
func play_music(id: String) -> void:
	if _music_id == id and _music.playing:
		return
	_music_id = id
	var key := "music_" + id
	if _cache.has(key):
		_start_music(_cache[key])
		return
	var override := _load_override(key)
	if override != null:
		_cache[key] = override
		_start_music(override)
		return
	if _pending_music.has(key):
		return
	_pending_music[key] = true
	WorkerThreadPool.add_task(_music_worker.bind(key, id))


## Looping background ambience (e.g. rain).
func play_ambience(id: String) -> void:
	var s := get_stream(id)
	if s == null:
		return
	_ambience.stream = s
	_ambience.volume_db = -10.0
	_ambience.play()


func stop_ambience() -> void:
	_ambience.stop()


func stop_music() -> void:
	_music_id = ""
	_music.stop()


func _music_worker(key: String, id: String) -> void:
	var s := _synth(key)
	_on_music_ready.call_deferred(key, id, s)


func _on_music_ready(key: String, id: String, s: AudioStream) -> void:
	_pending_music.erase(key)
	_cache[key] = s
	if _music_id == id:
		_start_music(s)


func _start_music(s: AudioStream) -> void:
	if s == null:
		return
	_music.stream = s
	_music.volume_db = -30.0
	_music.play()
	var t := create_tween()
	t.tween_property(_music, "volume_db", -3.0, 1.2)


func _load_override(id: String) -> AudioStream:
	for ext in ["ogg", "wav", "mp3"]:
		var path := "res://assets/audio/%s.%s" % [id, ext]
		if ResourceLoader.exists(path):
			var res = load(path)
			if res is AudioStream:
				return res
	return null


# ---------------------------------------------------------------- synthesis
func _synth(id: String) -> AudioStream:
	match id:
		"click": return _wav(_lowpass(_blip(1250.0, 900.0, 0.045, 0.32, "square"), 0.35))
		"hover": return _wav(_blip(1650.0, 1800.0, 0.03, 0.14, "sine"))
		"step": return _wav(_lowpass(_noise_burst(0.075, 0.42, 0.18), 0.4))
		"jump": return _wav(_mix(_sweep_noise(0.2, 0.22, 0.05, 0.35), _blip(220.0, 480.0, 0.14, 0.22, "sine"), 0.0))
		"land": return _wav(_mix(_lowpass(_noise_burst(0.14, 0.55, 0.06), 0.3), _blip(110.0, 45.0, 0.16, 0.55, "sine"), 0.0))
		"shoot_blaster": return _wav(_echo(_mix(_fm(1500.0, 280.0, 0.12, 0.34, 2.0, 1.5), _noise_burst(0.02, 0.4, 0.6), 0.0), 0.075, 0.28, 2))
		"shoot_scatter": return _wav(_echo(_mix(_lowpass(_noise_burst(0.26, 0.7, 0.3), 0.25), _blip(140.0, 42.0, 0.22, 0.6, "sine"), 0.0), 0.11, 0.3, 2))
		"shoot_rail": return _wav(_echo(_mix(_mix(_blip(300.0, 2600.0, 0.09, 0.18, "saw"), _fm(2600.0, 160.0, 0.38, 0.3, 0.5, 3.0), 0.08), _blip(80.0, 38.0, 0.35, 0.45, "sine"), 0.08), 0.14, 0.3, 3))
		"shoot_nova": return _wav(_echo(_mix(_blip(180.0, 60.0, 0.2, 0.6, "sine"), _sweep_noise(0.18, 0.35, 0.4, 0.05), 0.0), 0.1, 0.25, 2))
		"nova_boom": return _wav(_echo(_lowpass(_mix(_mix(_noise_burst(0.9, 0.95, 0.04), _blip(95.0, 28.0, 0.8, 0.8, "sine"), 0.0), _fm(600.0, 90.0, 0.35, 0.35, 1.5, 4.0), 0.0), 0.22), 0.16, 0.32, 3))
		"shoot_arc": return _wav(_mix(_fm(900.0, 700.0, 0.09, 0.22, 7.3, 6.0), _lowpass(_noise_burst(0.07, 0.3, 0.9), 0.7), 0.0))
		"reload": return _wav(_mix(_mix(_lowpass(_noise_burst(0.04, 0.5, 0.5), 0.5), _blip(720.0, 640.0, 0.04, 0.25, "square"), 0.0), _blip(980.0, 920.0, 0.05, 0.28, "square"), 0.22))
		"hit": return _wav(_mix(_blip(2500.0, 2300.0, 0.04, 0.24, "triangle"), _blip(3600.0, 3600.0, 0.03, 0.1, "sine"), 0.01))
		"hurt": return _wav(_lowpass(_mix(_blip(170.0, 70.0, 0.18, 0.55, "saw"), _noise_burst(0.12, 0.35, 0.1), 0.0), 0.15))
		"tag": return _wav(_echo(_sparkle([1318.5, 1760.0, 2093.0, 2637.0], 0.045, 0.24), 0.09, 0.3, 3))
		"miss": return _wav(_blip(520.0, 360.0, 0.08, 0.18, "triangle"))
		"tagged": return _wav(_echo(_lowpass(_blip(900.0, 150.0, 0.45, 0.42, "saw"), 0.3), 0.12, 0.3, 2))
		"respawn": return _wav(_echo(_blip(300.0, 900.0, 0.3, 0.28, "sine"), 0.1, 0.25, 2))
		"pickup": return _wav(_echo(_chime([659.25, 987.77, 1318.5], 0.07, 0.3), 0.09, 0.3, 2))
		"capture": return _wav(_echo(_chime([523.25, 659.25, 783.99, 1046.5], 0.09, 0.32), 0.12, 0.32, 3))
		"zone_lost": return _wav(_echo(_chime([659.25, 523.25, 392.0], 0.1, 0.28), 0.12, 0.25, 2))
		"objective": return _wav(_echo(_chime([587.33, 880.0, 1174.66], 0.08, 0.32), 0.1, 0.3, 2))
		"rain": return _wav(_lowpass(_noise_loop(4.0, 0.22), 0.35), true)
		"thunder": return _wav(_lowpass(_mix(_noise_burst(1.8, 0.9, 0.03), _blip(60.0, 30.0, 1.5, 0.5, "sine"), 0.0), 0.12))
		"beep": return _wav(_lowpass(_blip(880.0, 880.0, 0.14, 0.3, "square"), 0.4))
		"go": return _wav(_echo(_lowpass(_blip(1320.0, 1320.0, 0.36, 0.32, "square"), 0.4), 0.12, 0.3, 2))
		"win": return _wav(_echo(_chime([523.25, 659.25, 783.99, 1046.5, 1318.5], 0.13, 0.34), 0.15, 0.35, 3))
		"lose": return _wav(_echo(_chime([392.0, 349.23, 311.13, 261.63], 0.18, 0.32), 0.15, 0.3, 3))
		"music_menu": return _music_track(96.0, [[57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62]], false)
		"music_game": return _music_track(124.0, [[50, 53, 57], [46, 50, 53], [53, 57, 60], [48, 52, 55]], true)
	return null


## Seamless noise loop (rain hiss with random drops).
func _noise_loop(dur: float, vol: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = randf_range(-1.0, 1.0) * vol
	for k in int(dur * 40.0):
		var start := randi() % n
		var f := randf_range(1500.0, 3500.0)
		for j in int(0.01 * RATE):
			out[(start + j) % n] += sin(TAU * f * j / RATE) * exp(-j / (0.002 * RATE)) * 0.25
	return out


# ---- richer building blocks
func _lowpass(x: PackedFloat32Array, k: float) -> PackedFloat32Array:
	var y := 0.0
	var out := PackedFloat32Array()
	out.resize(x.size())
	for i in x.size():
		y += (x[i] - y) * k
		out[i] = y
	return out


## Feedback echo: adds `repeats` fading copies `delay` seconds apart.
func _echo(x: PackedFloat32Array, delay: float, feedback: float, repeats: int) -> PackedFloat32Array:
	var d := int(delay * RATE)
	var out := PackedFloat32Array()
	out.resize(x.size() + d * repeats)
	for i in x.size():
		out[i] = x[i]
	var g := feedback
	for r in range(1, repeats + 1):
		var off := d * r
		for i in x.size():
			out[i + off] += x[i] * g
		g *= feedback
	return _lowpass(out, 0.6)


## FM "laser": carrier sweeps f0->f1, modulated at ratio * carrier with index.
func _fm(f0: float, f1: float, dur: float, vol: float, ratio: float, index: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var pc := 0.0
	var pm := 0.0
	for i in n:
		var k := float(i) / n
		var f := lerpf(f0, f1, pow(k, 0.6))
		pm += f * ratio / RATE
		pc += f / RATE
		var env := minf(1.0, float(i) / (0.002 * RATE)) * pow(1.0 - k, 1.6)
		out[i] = sin(TAU * pc + index * (1.0 - k) * sin(TAU * pm)) * env * vol
	return out


## Band-passed noise sweep (whoosh).
func _sweep_noise(dur: float, vol: float, k0: float, k1: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	var y2 := 0.0
	for i in n:
		var t := float(i) / n
		var k := lerpf(k0, k1, t)
		y += (randf_range(-1.0, 1.0) - y) * k
		y2 += (y - y2) * k * 0.5
		out[i] = (y - y2) * vol * 4.0 * sin(PI * t)
	return out


## Bell-like notes with a bright partial.
func _chime(freqs: Array, note_dur: float, vol: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for idx in freqs.size():
		var d := note_dur * (4.0 if idx == freqs.size() - 1 else 1.0)
		var n := int(d * RATE)
		var seg := PackedFloat32Array()
		seg.resize(n)
		var f: float = freqs[idx]
		for i in n:
			var t := float(i) / RATE
			var env := minf(1.0, t / 0.003) * exp(-t * (3.0 if idx == freqs.size() - 1 else 9.0))
			seg[i] = (sin(TAU * f * t) * 0.7 + sin(TAU * f * 2.01 * t) * 0.22 + sin(TAU * f * 3.0 * t) * 0.08) * env * vol
		out.append_array(seg)
	return out


## Quick glittering arpeggio (tag-out).
func _sparkle(freqs: Array, step: float, vol: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int((step * freqs.size() + 0.25) * RATE))
	for idx in freqs.size():
		var start := int(idx * step * RATE)
		var f: float = freqs[idx]
		var n := int(0.22 * RATE)
		for i in n:
			if start + i >= out.size():
				break
			var t := float(i) / RATE
			out[start + i] += sin(TAU * f * t) * exp(-t * 18.0) * vol
	return _mix(out, _noise_burst(0.06, 0.25, 0.7), 0.0)


func _osc(wave: String, ph: float) -> float:
	var f := ph - floorf(ph)
	match wave:
		"square": return 1.0 if f < 0.5 else -1.0
		"saw": return 2.0 * f - 1.0
		"triangle": return 4.0 * absf(f - 0.5) - 1.0
	return sin(TAU * f)


func _blip(f0: float, f1: float, dur: float, vol: float, wave: String) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var k := float(i) / n
		ph += lerpf(f0, f1, k) / RATE
		var env := minf(1.0, float(i) / (0.004 * RATE)) * pow(1.0 - k, 2.0)
		out[i] = _osc(wave, ph) * env * vol
	return out


func _noise_burst(dur: float, vol: float, smooth: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	for i in n:
		var k := float(i) / n
		y += (randf_range(-1.0, 1.0) - y) * smooth
		out[i] = y * vol * 3.0 * pow(1.0 - k, 3.0)
	return out


func _notes(freqs: Array, note_dur: float, vol: float, wave: String) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for idx in freqs.size():
		var d := note_dur * (3.0 if idx == freqs.size() - 1 else 1.0)
		out.append_array(_blip(freqs[idx], freqs[idx], d, vol, wave))
	return out


func _mix(a: PackedFloat32Array, b: PackedFloat32Array, b_offset: float) -> PackedFloat32Array:
	var off := int(b_offset * RATE)
	var n := maxi(a.size(), b.size() + off)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var v := 0.0
		if i < a.size():
			v += a[i]
		if i - off >= 0 and i - off < b.size():
			v += b[i - off]
		out[i] = v
	return out


func _wav(samples: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


func _midi(n: float) -> float:
	return 440.0 * pow(2.0, (n - 69.0) / 12.0)


## Simple procedural synth-pop loop: pad chords, arpeggio, bass and drums.
func _music_track(bpm: float, chords: Array, energetic: bool) -> AudioStreamWAV:
	var beat := 60.0 / bpm
	var bars := chords.size()
	var n := int(bars * 4 * beat * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var freqs: Array = []
	for c in chords:
		freqs.append([_midi(c[0]), _midi(c[1]), _midi(c[2]), _midi(c[0] - 24)])
	var ph := [0.0, 0.0, 0.0, 0.0, 0.0]
	var lp := 0.0
	var hat_lp := 0.0
	var pad_lp := 0.0
	var seed_v := 12345
	for i in n:
		var t := float(i) / RATE
		var b := t / beat
		var ci := int(b / 4.0) % bars
		var f: Array = freqs[ci]
		var s := 0.0
		# Pad: 3 voices, each a triangle + slightly detuned saw, low-passed,
		# with "sidechain" pumping on every beat for a modern feel.
		var pump := 0.55 + 0.45 * minf(1.0, (b - floorf(b)) * 3.0)
		var pad := 0.0
		for v in 3:
			ph[v] += f[v] / RATE
			pad += _osc("triangle", ph[v]) * 0.05 + _osc("saw", ph[v] * 1.004) * 0.018
		pad_lp += (pad - pad_lp) * 0.12
		s += pad_lp * pump
		# Arpeggio on 16th notes
		var step16 := int(b * 4.0)
		var arp_f: float = f[step16 % 3] * 2.0
		ph[3] += arp_f / RATE
		var in16 := b * 4.0 - floorf(b * 4.0)
		s += _osc("square", ph[3]) * 0.03 * pow(1.0 - in16, 3.0)
		# Bass on 8th notes
		var in8 := b * 2.0 - floorf(b * 2.0)
		ph[4] += f[3] / RATE
		var bass := _osc("saw", ph[4]) * 0.16 * (1.0 - in8 * 0.7)
		lp += (bass - lp) * 0.08
		s += lp
		# Kick on every beat
		var in_beat := b - floorf(b)
		var kt := in_beat * beat
		if kt < 0.16:
			s += sin(TAU * (45.0 * kt + 400.0 * (1.0 - exp(-kt * 30.0)) / 30.0)) * 0.32 * (1.0 - kt / 0.16)
		# Hi-hat on off-beats, snare on 2 and 4 (game track only)
		seed_v = (seed_v * 1103515245 + 12345) & 0x7fffffff
		var white := float(seed_v) / 1073741824.0 - 1.0
		if in8 > 0.5 or energetic:
			var hk := fmod(b * 2.0, 1.0)
			hat_lp += (white - hat_lp) * 0.6
			s += (white - hat_lp) * 0.05 * pow(1.0 - hk, 8.0)
		if energetic:
			var beat_i := int(b) % 4
			if (beat_i == 1 or beat_i == 3) and kt < 0.18:
				s += white * 0.12 * (1.0 - kt / 0.18)
		out[i] = s
	# Light stereo-less "room": short echo folded back into the loop.
	var d := int(beat * 0.75 * RATE)
	for i in n:
		out[i] += out[(i - d + n) % n] * 0.18
	return _wav(out, true)


# ---------------------------------------------------------------- announcer
## Plays a pre-recorded announcer line (assets/audio/voice/<lang>/<id>.wav).
## Lines never overlap: they queue (max 2) unless `urgent` interrupts.
func voice(id: String, urgent := false) -> void:
	if not bool(Settings.data.audio.get("announcer", true)):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_voice_last.get(id, -99.0)) < 3.0:
		return
	_voice_last[id] = now
	if urgent:
		_voice_queue.clear()
		_play_voice(id)
	elif _voice.playing:
		if _voice_queue.size() < 2 and not id in _voice_queue:
			_voice_queue.append(id)
	else:
		_play_voice(id)


func voice_stream(id: String) -> AudioStream:
	var lang := "ru" if String(Settings.data.gameplay.get("language", "en")) == "ru" else "en"
	var key := "voice_%s_%s" % [lang, id]
	if _cache.has(key):
		return _cache[key]
	var path := "res://assets/audio/voice/%s/%s.wav" % [lang, id]
	var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
	_cache[key] = s
	return s


func _play_voice(id: String) -> void:
	var s := voice_stream(id)
	if s == null:
		return
	voice_log.append(id)
	if voice_log.size() > 50:
		voice_log.pop_front()
	_voice.stream = s
	_voice.play()


func _next_voice() -> void:
	if not _voice_queue.is_empty():
		_play_voice(_voice_queue.pop_front())
