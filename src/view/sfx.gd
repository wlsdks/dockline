class_name Sfx
extends Node
## All audio is synthesised here at start-up; the project ships no sound files.

const RATE := 32000

static var _bank := {}
static var _rng := RandomNumberGenerator.new()

var _pool3d: Array[AudioStreamPlayer3D] = []
var _pool: Array[AudioStreamPlayer] = []
var _i3 := 0
var _i := 0


func _ready() -> void:
	bank()
	for i in 28:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 9.0
		p.max_distance = 90.0
		p.attenuation_filter_cutoff_hz = 9000.0
		add_child(p)
		_pool3d.append(p)
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)


func at(id: String, pos: Vector3, db := 0.0, pitch := 1.0) -> void:
	var p := _pool3d[_i3]
	_i3 = (_i3 + 1) % _pool3d.size()
	p.stream = _bank[id]
	p.global_position = pos
	p.volume_db = db
	p.pitch_scale = pitch * randf_range(0.96, 1.04)
	p.play()


func ui(id: String, db := 0.0, pitch := 1.0) -> void:
	var p := _pool[_i]
	_i = (_i + 1) % _pool.size()
	p.stream = _bank[id]
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


static func _make(id: String, dur: float, f: Callable) -> void:
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / RATE
		var fade := minf(1.0, (n - i) / 200.0)
		data.encode_s16(i * 2, int(clampf(f.call(t) * fade, -1.0, 1.0) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	_bank[id] = s


static func _gun(id: String, dur: float, crack: float, body: float, thump: float, bright: float) -> void:
	var st := [0.0, 0.0]
	_make(id, dur, func(t):
		var n := _rng.randf_range(-1, 1)
		st[0] += (n - st[0]) * bright
		st[1] += (n - st[1]) * 0.07
		var v: float = n * exp(-t * 190.0) * crack
		v += st[0] * exp(-t * 26.0) * body
		v += st[1] * exp(-t * 8.0) * 1.1
		v += sin(TAU * (48.0 * t + 5.0 * (1.0 - exp(-t * 28.0)))) * exp(-t * 20.0) * thump
		return tanh(v * 1.6) * 0.85)


static func _clicks(id: String, dur: float, times: Array, freq: float) -> void:
	_make(id, dur, func(t):
		var v := 0.0
		for c in times:
			if t >= c:
				var d: float = t - c
				v += (sin(TAU * freq * d) * 0.35 + _rng.randf_range(-0.5, 0.5)) * exp(-d * 130.0)
				v += sin(TAU * freq * 0.37 * d) * exp(-d * 70.0) * 0.3
		return v * 0.7)


static func _tones(id: String, dur: float, notes: Array, decay: float) -> void:
	## notes: [start, frequency]
	_make(id, dur, func(t):
		var v := 0.0
		for n in notes:
			if t >= n[0]:
				var d: float = t - n[0]
				v += (sin(TAU * n[1] * d) + 0.3 * sin(TAU * n[1] * 2.0 * d)) * exp(-d * decay) * minf(1.0, d * 400.0)
		return v * 0.3)


static func bank() -> Dictionary:
	if not _bank.is_empty():
		return _bank
	_rng.seed = 3
	_gun("rifle", 0.5, 0.9, 1.1, 0.8, 0.45)
	_gun("smg", 0.32, 0.8, 0.9, 0.4, 0.6)
	_gun("pistol", 0.36, 1.0, 0.8, 0.5, 0.55)
	_gun("shotgun", 0.8, 1.0, 1.5, 1.2, 0.30)
	_clicks("pump", 0.34, [0.0, 0.03, 0.20, 0.225], 640.0)
	_clicks("bolt_open", 0.24, [0.0, 0.09, 0.105], 1150.0)
	_clicks("bolt_close", 0.22, [0.0, 0.075], 860.0)
	_clicks("hover", 0.04, [0.0], 2400.0)
	_tones("buy", 0.5, [[0.0, 660.0], [0.07, 880.0], [0.14, 1320.0]], 9.0)
	_tones("tick", 0.16, [[0.0, 520.0]], 26.0)
	_clicks("shell", 0.14, [0.0, 0.045], 1050.0)
	_gun("sniper", 1.1, 1.2, 1.5, 1.3, 0.35)
	var lp := [0.0]
	_make("explosion", 1.6, func(t):
		lp[0] += (_rng.randf_range(-1, 1) - lp[0]) * (0.25 * exp(-t * 3.0) + 0.02)
		return tanh((lp[0] * 4.0 * exp(-t * 2.6) + sin(TAU * 38.0 * t) * exp(-t * 5.0)) * 1.4) * 0.95)
	var sp := [0.0]
	# dry snow packing down: a soft crunch made of many tiny breaks
	_make("step_snow", 0.17, func(t):
		var grain := _rng.randf_range(-1, 1) * (1.0 if sin(t * 1900.0 + sin(t * 730.0) * 3.0) > 0.35 else 0.25)
		return grain * 0.42 * minf(t * 60.0, 1.0) * exp(-t * 20.0) + sin(t * 420.0) * 0.12 * exp(-t * 34.0))
	_make("step", 0.11, func(t):
		sp[0] += (_rng.randf_range(-1, 1) - sp[0]) * 0.16
		return (sp[0] * 1.6 + sin(TAU * 85.0 * t) * 0.4) * exp(-t * 48.0))
	var kn := [0.0]
	_make("knife", 0.22, func(t):
		kn[0] += (_rng.randf_range(-1, 1) - kn[0]) * (0.1 + t * 2.0)
		return kn[0] * sin(PI * t / 0.22) * 0.8)
	# throats: buzzing pulses through two broad resonances, with the pitch sagging
	for e in [["groan", 1.1, 78.0, 0.30, 0.5], ["snarl", 0.42, 118.0, 0.55, 1.0], ["zdie", 0.8, 104.0, 0.45, 0.8]]:
		var ph := [0.0, 0.0, 0.0]
		_make(e[0], e[1], func(t):
			var u: float = t / e[1]
			ph[0] += e[2] * (1.12 - 0.42 * u + 0.05 * sin(t * 31.0)) / RATE
			var buzz: float = 2.0 * fposmod(ph[0], 1.0) - 1.0
			buzz *= 0.7 + 0.3 * sin(TAU * 27.0 * t)
			buzz += _rng.randf_range(-1, 1) * e[3]
			ph[1] += (buzz - ph[1]) * 0.11
			ph[2] += (ph[1] - ph[2]) * 0.22
			return tanh((ph[2] * 1.9 + (ph[1] - ph[2]) * 1.6) * 1.5) * sin(PI * pow(u, 0.6)) * 0.8 * e[4])
	# the crusher: a long roar out of a very big chest, fists on concrete, feet, a drum
	var ro := [0.0, 0.0, 0.0, 0.0]
	_make("roar", 1.7, func(t):
		var u: float = t / 1.7
		var bend := 0.75 + 0.45 * sin(PI * minf(1.0, u * 1.25)) - 0.25 * u
		ro[0] += 61.0 * bend * (1.0 + 0.04 * sin(t * 43.0)) / RATE
		var buzz: float = (2.0 * fposmod(ro[0], 1.0) - 1.0) + 0.7 * (2.0 * fposmod(ro[0] * 1.51, 1.0) - 1.0)
		buzz *= 0.65 + 0.35 * sin(TAU * 21.0 * t + 2.0 * sin(t * 9.0))
		buzz += _rng.randf_range(-1, 1) * (0.5 + 0.5 * u)
		ro[1] += (buzz - ro[1]) * (0.07 + 0.06 * sin(PI * u))
		ro[2] += (ro[1] - ro[2]) * 0.2
		return tanh((ro[2] * 2.4 + (ro[1] - ro[2]) * 2.0 + sin(TAU * 41.0 * t) * 0.35) * 1.5) * minf(1.0, t * 14.0) * pow(1.0 - u, 0.55) * 0.95)
	var sl := [0.0, 0.0]
	_make("slam", 1.1, func(t):
		var n := _rng.randf_range(-1, 1)
		sl[0] += (n - sl[0]) * (0.5 * exp(-t * 18.0) + 0.03)
		sl[1] += (n - sl[1]) * 0.25
		var grit: float = sl[1] * (0.5 if _rng.randf() < 0.3 else 0.12) * exp(-t * 4.5)
		return tanh((sl[0] * 3.4 * exp(-t * 5.0) + grit + sin(TAU * (52.0 * t - 12.0 * t * t)) * exp(-t * 5.5) * 1.1) * 1.5) * 0.95)
	var fo := [0.0]
	_make("stomp", 0.34, func(t):
		fo[0] += (_rng.randf_range(-1, 1) - fo[0]) * 0.08
		return tanh((sin(TAU * (66.0 * t - 50.0 * t * t)) * 1.2 + fo[0] * 2.0) * 1.3) * exp(-t * 13.0) * 0.9)
	_make("drum", 0.5, func(t): return (sin(TAU * (58.0 * t + 1.6 * (1.0 - exp(-t * 34.0)))) + 0.25 * sin(TAU * 174.0 * t) * exp(-t * 22.0)) * exp(-t * 9.0) * 0.9)
	var cl := [0.0]
	_make("claw", 0.26, func(t):
		cl[0] += (_rng.randf_range(-1, 1) - cl[0]) * (0.22 - t * 0.5)
		return cl[0] * sin(PI * t / 0.26) * 1.1)
	_tones("wave", 1.5, [[0.0, 146.0], [0.02, 174.0], [0.38, 138.0], [0.40, 165.0]], 3.4)
	_clicks("mag_out", 0.16, [0.0, 0.05], 1250.0)
	_clicks("mag_in", 0.2, [0.0, 0.035], 880.0)
	_clicks("bolt", 0.25, [0.0, 0.1], 1900.0)
	_clicks("draw", 0.18, [0.0, 0.07], 1200.0)
	_clicks("scope", 0.08, [0.0], 2600.0)
	_clicks("empty", 0.07, [0.0], 3000.0)
	_clicks("bounce", 0.1, [0.0], 2200.0)
	_clicks("hit", 0.06, [0.0], 1700.0)
	_clicks("impact", 0.08, [0.0], 900.0)
	_clicks("impact_wood", 0.1, [0.0, 0.012], 420.0)
	_tones("impact_steel", 0.22, [[0.0, 1130.0], [0.0, 1710.0], [0.004, 2590.0]], 26.0)
	_tones("case", 0.14, [[0.0, 4200.0], [0.05, 5100.0]], 40.0)
	_tones("headshot", 0.4, [[0.0, 1560.0], [0.04, 2340.0]], 14.0)
	_tones("kill", 0.35, [[0.0, 620.0], [0.08, 930.0]], 14.0)
	_tones("beep", 0.12, [[0.0, 1250.0]], 22.0)
	_tones("keypad", 0.09, [[0.0, 1900.0]], 34.0)
	_tones("click", 0.08, [[0.0, 760.0]], 40.0)
	_tones("start", 0.7, [[0.0, 440.0], [0.14, 660.0]], 7.0)
	_tones("win", 1.6, [[0.0, 523.0], [0.16, 659.0], [0.32, 784.0], [0.5, 1047.0]], 4.0)
	_tones("lose", 1.6, [[0.0, 440.0], [0.22, 370.0], [0.46, 294.0]], 4.0)
	_make("hurt", 0.16, func(t): return sin(TAU * (150.0 - 300.0 * t) * t) * exp(-t * 22.0) * 0.9)
	return _bank
