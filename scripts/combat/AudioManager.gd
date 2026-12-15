class_name AudioManager
extends Node

## Gerador procedural de efeitos sonoros em GDScript puro (AudioStreamWAV 16-bit em memória).
## Zero arquivos externos necessários: funciona imediatamente ao abrir no Godot 4.3+.

const SAMPLE_RATE: int = 22050
const POOL_SIZE: int = 10

var muted: bool = false
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var _streams: Dictionary = {}


func _ready() -> void:
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.volume_db = -6.0
		add_child(p)
		_players.append(p)

	_prebuild_sounds()


func _prebuild_sounds() -> void:
	_streams["buy"] = _build_dual_tone(520.0, 880.0, 0.08, 780.0, 1180.0, 0.09, 0.28)
	_streams["sell"] = _build_dual_tone(720.0, 480.0, 0.09, 980.0, 1280.0, 0.08, 0.25)
	_streams["reroll"] = _build_sweep(280.0, 560.0, 0.08, "tri", 0.22)
	_streams["place"] = _build_sweep(190.0, 310.0, 0.07, "tri", 0.26)
	_streams["star_up"] = _build_fanfare([440.0, 554.37, 659.25, 880.0], 0.085, 0.34)
	_streams["combat_start"] = _build_engine_rev(0.42, 0.36)
	_streams["hit"] = _build_impact(210.0, 75.0, 0.075, 0.24, 0.25)
	_streams["ability"] = _build_sweep(340.0, 960.0, 0.19, "saw", 0.24)
	_streams["explosion"] = _build_impact(130.0, 32.0, 0.28, 0.42, 0.65)
	_streams["win"] = _build_fanfare([523.25, 659.25, 783.99, 1046.5], 0.095, 0.32)
	_streams["lose"] = _build_fanfare([349.23, 293.66, 220.0], 0.13, 0.28)


func play(kind: String) -> void:
	if muted or not _streams.has(kind):
		return
	var p: AudioStreamPlayer = _players[_next_player]
	_next_player = (_next_player + 1) % POOL_SIZE
	p.stream = _streams[kind]
	p.pitch_scale = randf_range(0.95, 1.05) if kind in ["hit", "ability", "explosion"] else 1.0
	p.play()


func _make_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v: int = clampi(int(samples[i] * 32767.0), -32768, 32767)
		bytes.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	return wav


func _osc(phase: float, wave_type: String) -> float:
	var p: float = fposmod(phase, 1.0)
	match wave_type:
		"saw":
			return 2.0 * p - 1.0
		"tri":
			return 1.0 - 4.0 * absf(p - 0.5)
		"square":
			return 1.0 if p < 0.5 else -1.0
		_:
			return sin(p * TAU)


func _build_sweep(f0: float, f1: float, dur: float, wave: String, gain: float) -> AudioStreamWAV:
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var ph: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(n)
		var freq: float = lerpf(f0, f1, t)
		ph += freq / float(SAMPLE_RATE)
		var env: float = minf(1.0, t * 18.0) * pow(1.0 - t, 1.4)
		buf[i] = _osc(ph, wave) * env * gain
	return _make_wav(buf)


func _build_dual_tone(f0a: float, f1a: float, da: float, f0b: float, f1b: float, db: float, gain: float) -> AudioStreamWAV:
	var na: int = int(SAMPLE_RATE * da)
	var nb: int = int(SAMPLE_RATE * db)
	var buf := PackedFloat32Array()
	buf.resize(na + nb)
	var ph: float = 0.0
	for i in range(na):
		var t: float = float(i) / float(na)
		ph += lerpf(f0a, f1a, t) / float(SAMPLE_RATE)
		var env: float = minf(1.0, t * 16.0) * (1.0 - t * 0.7)
		buf[i] = _osc(ph, "tri") * env * gain
	for i in range(nb):
		var t: float = float(i) / float(nb)
		ph += lerpf(f0b, f1b, t) / float(SAMPLE_RATE)
		var env: float = minf(1.0, t * 16.0) * pow(1.0 - t, 1.3)
		buf[na + i] = _osc(ph, "sine") * env * gain
	return _make_wav(buf)


func _build_impact(f0: float, f1: float, dur: float, gain: float, noise_mix: float) -> AudioStreamWAV:
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var ph: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(n)
		var freq: float = lerpf(f0, f1, pow(t, 0.5))
		ph += freq / float(SAMPLE_RATE)
		var env: float = pow(1.0 - t, 1.8)
		var tone: float = _osc(ph, "saw") * (1.0 - noise_mix)
		var noise: float = randf_range(-1.0, 1.0) * noise_mix
		buf[i] = (tone + noise) * env * gain
	return _make_wav(buf)


func _build_engine_rev(dur: float, gain: float) -> AudioStreamWAV:
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var ph1: float = 0.0
	var ph2: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(n)
		# Acelerada V8 subindo de 68 Hz até 220 Hz + harmônico + bipe verde
		var freq: float = lerpf(68.0, 220.0, pow(t, 0.75))
		ph1 += freq / float(SAMPLE_RATE)
		ph2 += (freq * 1.5) / float(SAMPLE_RATE)
		var env: float = minf(1.0, t * 10.0) * pow(1.0 - t, 0.8)
		var v8: float = (_osc(ph1, "saw") * 0.65 + _osc(ph2, "square") * 0.25)
		var beep: float = sin(t * TAU * 880.0 * dur) * (0.45 if t < 0.22 else 0.0)
		buf[i] = clampf((v8 * 0.8 + beep) * env * gain, -0.95, 0.95)
	return _make_wav(buf)


func _build_fanfare(notes: Array, note_dur: float, gain: float) -> AudioStreamWAV:
	var per: int = int(SAMPLE_RATE * note_dur)
	var buf := PackedFloat32Array()
	buf.resize(per * notes.size())
	for idx in range(notes.size()):
		var freq: float = float(notes[idx])
		var ph: float = 0.0
		for i in range(per):
			var t: float = float(i) / float(per)
			ph += freq / float(SAMPLE_RATE)
			var env: float = minf(1.0, t * 20.0) * pow(1.0 - t, 1.2)
			buf[idx * per + i] = (_osc(ph, "tri") * 0.75 + _osc(ph * 2.0, "sine") * 0.25) * env * gain
	return _make_wav(buf)
