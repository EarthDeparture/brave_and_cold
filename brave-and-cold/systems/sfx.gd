class_name Sfx
extends RefCounted
## Procedural sound synthesis (no audio assets yet). Streams are built once and cached.
## Placeholder quality: good enough to carry gameplay feedback, NOT final audio.

const RATE := 22050
static var _cache: Dictionary = {}


static func get_stream(id: String) -> AudioStreamWAV:
	if _cache.has(id):
		return _cache[id]
	var s: AudioStreamWAV = _recorded(id)
	if s != null:
		_cache[id] = s
		return s
	match id:
		"wind": s = _wav(_wind(), true)
		"fire": s = _wav(_fire(), true)
		"gunshot": s = _wav(_gunshot())
		"thud": s = _wav(_thud())
		"groan": s = _wav(_groan())
		"howl": s = _wav(_howl())
		"grunt": s = _wav(_grunt())
		"zdeath": s = _wav(_zdeath())
		"yelp": s = _wav(_yelp())
		"roar": s = _wav(_roar())
		"snort": s = _wav(_snort())
		"growl": s = _wav(_growl())
		"chop": s = _wav(_chop())
		"crash": s = _wav(_crash())
		"rustle": s = _wav(_rustle())
		"slice": s = _wav(_slice())
		"glass": s = _wav(_glass())
		"hammer": s = _wav(_hammer())
		"headcrack": s = _wav(_headcrack())
		"fleshhit": s = _wav(_fleshhit())
		"bonesnap": s = _wav(_bonesnap())
		"bodyfall_snow": s = _wav(_bodyfall(false))
		"bodyfall_wood": s = _wav(_bodyfall(true))
		"rasp": s = _wav(_rasp(false), true)
		"rasp_winded": s = _wav(_rasp(true), true)
		_:
			if id.begins_with("step"):
				s = _wav(_step(int(id.substr(4, 1)), int(id.substr(5, 1))))
			else:
				push_warning("Sfx: unknown " + id)
				s = _wav(PackedFloat32Array([0.0]))
	_cache[id] = s
	return s


const REC_DIR := "res://assets/audio/sfx/"
const REC_LOOPS := ["wind", "fire"]
static var recorded_enabled := true


## A recorded replacement (res://assets/audio/sfx/<id>.wav, mono 16-bit, level-matched by tools/audio/sonniss_import.py), or null.
static func _recorded(id: String) -> AudioStreamWAV:
	if not recorded_enabled:
		return null
	var path := REC_DIR + id + ".wav"
	var w: AudioStreamWAV = null
	if ResourceLoader.exists(path):
		w = load(path) as AudioStreamWAV
	elif FileAccess.file_exists(path):
		w = AudioStreamWAV.load_from_file(path)
	if w == null:
		return null
	w = w.duplicate() as AudioStreamWAV
	if id in REC_LOOPS:
		var frames := int(round(w.get_length() * float(w.mix_rate)))   # imported clips are QOA-compressed: data.size() is not the frame count
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = frames
	return w


static func _wav(d: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	var b := PackedByteArray()
	b.resize(d.size() * 2)
	for i in range(d.size()):
		b.encode_s16(i * 2, int(clampf(d[i], -1.0, 1.0) * 32000.0))
	w.data = b
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = d.size()
	return w


static func _buf(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * RATE))
	return b


static func _norm(s: PackedFloat32Array, peak: float) -> void:
	var m := 0.0001
	for v in s:
		m = maxf(m, absf(v))
	var k := peak / m
	for i in range(s.size()):
		s[i] *= k


## Crossfade the tail into the head so the buffer loops without a click.
static func _make_loop(s: PackedFloat32Array, fade: int) -> PackedFloat32Array:
	var n := s.size() - fade
	var o := PackedFloat32Array()
	o.resize(n)
	for i in range(n):
		o[i] = s[i]
	for i in range(fade):
		var t := float(i) / float(fade)
		o[i] = s[i] * t + s[n + i] * (1.0 - t)
	return o


static func _wind() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var fade := int(0.8 * RATE)
	var s := _buf(8.0 + 0.8)
	var n := s.size() - fade
	var y1 := 0.0
	var y2 := 0.0
	var h1 := 0.0
	var h2 := 0.0
	var bp_lo := 0.0
	for i in range(s.size()):
		var t := float(i) / float(n)
		var x := rng.randf_range(-1.0, 1.0)
		y1 += 0.035 * (x - y1)
		y2 += 0.035 * (y1 - y2)
		h1 += 0.22 * (x - h1)
		bp_lo += 0.06 * (h1 - bp_lo)
		h2 = h1 - bp_lo  # band-ish hiss
		var gust := 0.55 + 0.3 * sin(TAU * t * 2.0) + 0.15 * sin(TAU * t * 5.0 + 1.3)
		s[i] = (y2 * 9.0 + h2 * 1.4 * (0.4 + 0.6 * gust)) * gust
	var o := _make_loop(s, fade)
	_norm(o, 0.7)
	return o


static func _fire() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var fade := int(0.6 * RATE)
	var rum := _buf(5.0 + 0.6)
	var y := 0.0
	for i in range(rum.size()):
		y += 0.04 * (rng.randf_range(-1.0, 1.0) - y)
		rum[i] = y
	var o := _make_loop(rum, fade)
	_norm(o, 0.22)
	var n := o.size()
	for e in range(75):
		var pos := rng.randi() % n
		var amp := rng.randf_range(0.15, 0.9)
		var decay := rng.randf_range(18.0, 70.0)
		var lp := 0.0
		var a := rng.randf_range(0.3, 0.9)
		for j in range(400):
			lp += a * (rng.randf_range(-1.0, 1.0) - lp)
			o[(pos + j) % n] += lp * amp * exp(-float(j) / decay) * 0.6
	_norm(o, 0.8)
	return o


static func _step(set_id: int, variant: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 100 + set_id * 10 + variant
	var dur := 0.26 + 0.05 * set_id
	var s := _buf(dur)
	var a: float = [0.55, 0.3, 0.14][clampi(set_id, 0, 2)]
	var y := 0.0
	var crackle: float = [0.012, 0.007, 0.003][clampi(set_id, 0, 2)]
	var imp := 0.0
	for i in range(s.size()):
		var t := float(i) / float(s.size())
		var env := pow(1.0 - t, 2.2) * minf(1.0, float(i) / 60.0)
		y += a * (rng.randf_range(-1.0, 1.0) - y)
		if rng.randf() < crackle:
			imp = rng.randf_range(0.5, 1.0)
		imp *= 0.96
		var thump := sin(TAU * (55.0 - 25.0 * t) * float(i) / RATE) * exp(-t * 9.0) * (0.3 + 0.25 * set_id)
		s[i] = (y * 1.4 + imp * 0.9 * rng.randf_range(-1.0, 1.0) + thump) * env
	_norm(s, 0.75)
	return s


static func _gunshot() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var s := _buf(2.2)
	var lp1 := 0.0
	var lp2 := 0.0
	var ph := 0.0
	for i in range(s.size()):
		var t := float(i) / RATE
		var x := rng.randf_range(-1.0, 1.0)
		lp1 += 0.12 * (x - lp1)
		lp2 += 0.03 * (x - lp2)
		ph += TAU * (40.0 + 90.0 * exp(-t / 0.04)) / RATE
		var crack := x * exp(-t / 0.006) * 1.0
		var boom := lp1 * exp(-t / 0.09) * 2.6
		var thump := sin(ph) * exp(-t / 0.14) * 1.1
		var tail := lp2 * exp(-t / 0.7) * 5.0 * minf(1.0, t * 12.0)
		s[i] = crack + boom + thump + tail
	_norm(s, 0.95)
	return s


## Window smashing: sharp hiss burst then falling glass tinkles.
static func _glass() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 51
	var s := _buf(0.95)
	var lp := 0.0
	var rf := 3000.0
	var ra := 0.0
	var rph := 0.0
	for i in range(s.size()):
		var t := float(i) / RATE
		var x := rng.randf_range(-1.0, 1.0)
		lp += 0.12 * (x - lp)
		var hp := x - lp
		if rng.randf() < 0.004 * exp(-t / 0.35):
			rf = rng.randf_range(2400.0, 6800.0)
			ra = rng.randf_range(0.3, 0.75)
			rph = 0.0
		rph += TAU * rf / RATE
		ra *= 0.9986
		s[i] = hp * exp(-t / 0.07) * 1.1 + sin(rph) * ra * 0.55 + lp * exp(-t / 0.03) * 0.6
	_norm(s, 0.85)
	return s


## Hammering nails: three sharp taps with a metallic ring.
static func _hammer() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 53
	var s := _buf(0.6)
	var lp := 0.0
	for i in range(s.size()):
		var t := float(i) / RATE
		var k := mini(int(t / 0.19), 2)
		var lt := t - float(k) * 0.19
		var x := rng.randf_range(-1.0, 1.0)
		lp += 0.3 * (x - lp)
		s[i] = (x - lp) * exp(-lt / 0.004) * 0.9 + sin(TAU * 1250.0 * lt) * exp(-lt / 0.025) * 0.7 + sin(TAU * 150.0 * lt) * exp(-lt / 0.05) * 0.8
	_norm(s, 0.85)
	return s


## W21 headshot: a hard bony crack (bright click + brief bandpassed burst) over a dull wet knock and a short spatter.
static func _headcrack() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new(); rng.seed = 77
	var s := _buf(0.42)
	var hp_prev := 0.0; var lp := 0.0; var bp := 0.0; var ph := 0.0
	for i in range(s.size()):
		var t := float(i) / RATE
		var n := rng.randf_range(-1.0, 1.0)
		var hp := n - hp_prev; hp_prev = n                          # crude high-pass: the crack
		lp += 0.08 * (n - lp)                                      # low noise: the wet knock
		bp += 0.35 * (hp - bp)
		ph += TAU * (95.0 + 140.0 * exp(-t / 0.02)) / RATE
		var crack := bp * exp(-t / 0.012) * 2.2
		var knock := sin(ph) * exp(-t / 0.05) * 0.9 + lp * exp(-t / 0.06) * 2.0
		var spatter := 0.0
		if t > 0.05: spatter = n * 0.25 * exp(-(t - 0.05) / 0.09) * (0.5 + 0.5 * sin(t * 340.0))
		s[i] = crack + knock + spatter
	_norm(s, 0.95)
	return s


## W21 body hit: a wet slap - a thump through a padded coat with a short squelch.
static func _fleshhit() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new(); rng.seed = 78
	var s := _buf(0.26)
	var lp := 0.0; var mp := 0.0; var ph := 0.0
	for i in range(s.size()):
		var t := float(i) / RATE
		var n := rng.randf_range(-1.0, 1.0)
		lp += 0.12 * (n - lp); mp += 0.45 * (n - mp)
		ph += TAU * (70.0 + 90.0 * exp(-t / 0.03)) / RATE
		s[i] = sin(ph) * exp(-t / 0.06) + lp * exp(-t / 0.035) * 1.6 + (mp - lp) * exp(-t / 0.018) * 0.7
	_norm(s, 0.85)
	return s


## W21 P5d: a limb giving way inside a sleeve - a dry crack, a splintering crackle, a muffled knock.
static func _bonesnap() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new(); rng.seed = 79
	var s := _buf(0.3)
	var hp_prev := 0.0; var bp := 0.0; var lp := 0.0; var ph := 0.0
	var clicks := []
	for k in 7: clicks.append(0.004 + rng.randf() * 0.045)
	for i in range(s.size()):
		var t := float(i) / RATE
		var n := rng.randf_range(-1.0, 1.0)
		var hp := n - hp_prev; hp_prev = n
		bp += 0.5 * (hp - bp); lp += 0.1 * (n - lp)
		ph += TAU * (180.0 + 120.0 * exp(-t / 0.01)) / RATE
		var v := bp * exp(-t / 0.004) * 2.5                    # the snap
		for c: float in clicks:                                 # splinters
			var dt := t - c
			if dt >= 0.0 and dt < 0.004: v += bp * exp(-dt / 0.0012) * rng.randf_range(0.6, 1.4)
		v += sin(ph) * exp(-t / 0.035) * 0.6 + lp * exp(-t / 0.05) * 1.2   # through the coat
		s[i] = v
	_norm(s, 0.9)
	return s


## W21 P5d: a body hitting the ground. Snow: a soft heavy whump with a crunch of crust. Wood: a hollow board thud.
static func _bodyfall(wood: bool) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new(); rng.seed = 80 if wood else 81
	var dur := 0.55
	var s := _buf(dur)
	var lp := 0.0; var lp2 := 0.0; var ph := 0.0; var ph2 := 0.0; var ph3 := 0.0; var hp_prev := 0.0
	for i in range(s.size()):
		var t := float(i) / RATE
		var n := rng.randf_range(-1.0, 1.0)
		lp += 0.06 * (n - lp); lp2 += 0.3 * (n - lp2)
		var hp := n - hp_prev; hp_prev = n
		# the second, smaller impact: the limbs / head land 70-110 ms after the torso
		var t2 := t - (0.09 if wood else 0.11)
		var e2 := exp(-t2 / 0.05) * 0.45 if t2 > 0.0 else 0.0
		if wood:
			ph += TAU * (70.0 + 50.0 * exp(-t / 0.02)) / RATE
			ph2 += TAU * 212.0 / RATE; ph3 += TAU * 397.0 / RATE
			var e := exp(-t / 0.07)
			s[i] = sin(ph) * e * 1.1 + (sin(ph2) * 0.45 + sin(ph3) * 0.25) * exp(-t / 0.11) + hp * exp(-t / 0.003) * 0.5 \
				+ (sin(ph) * 0.7 + lp2 * 0.6) * e2
		else:
			ph += TAU * (58.0 + 40.0 * exp(-t / 0.04)) / RATE
			var crunch := (lp2 - lp) * exp(-t / 0.07) * (0.6 + 0.4 * rng.randf())
			s[i] = sin(ph) * exp(-t / 0.11) * 0.9 + lp * exp(-t / 0.09) * 2.2 + crunch * 1.4 + (lp * 2.0 + crunch) * e2
	_norm(s, 0.9)
	return s


## W21 P5d: the runner's rasp - torn, wet breathing through a ruined throat, three cycles a loop (~70 / min).
## winded: deeper, slower and wetter (the spell after a sprint).
static func _rasp(winded: bool) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new(); rng.seed = 82 if winded else 83
	var cyc := 1.05 if winded else 0.82
	var dur := cyc * 3.0
	var s := _buf(dur)
	# breath noise through two vocal-tract resonances (state-variable band-pass), then the throat: a rattling
	# low tone gated by the breath. Inhale: higher, tighter (a pulled wheeze). Exhale: lower, wetter.
	var l1 := 0.0; var bb1 := 0.0; var l2 := 0.0; var bb2 := 0.0; var lp := 0.0; var ph := 0.0
	for i in range(s.size()):
		var t := float(i) / RATE
		var u := fmod(t, cyc) / cyc
		var k := int(t / cyc)
		var jit := 0.92 + 0.16 * float((k * 7 + 3) % 5) / 4.0
		var inh := u < 0.36
		var ex := u > 0.42 and u < 0.92
		var e := 0.0
		if inh: e = sin(PI * u / 0.36)
		elif ex: e = pow(sin(PI * (u - 0.42) / 0.5), 0.8)
		var fc1 := (1650.0 if inh else 520.0) * jit * (0.85 if winded else 1.0)
		var fc2 := (720.0 if inh else 1150.0) * jit
		var f1 := 2.0 * sin(PI * fc1 / RATE); var f2 := 2.0 * sin(PI * fc2 / RATE)
		var n := rng.randf_range(-1.0, 1.0)
		var h1 := n - l1 - 0.45 * bb1; bb1 += f1 * h1; l1 += f1 * bb1
		var h2 := n - l2 - 0.7 * bb2; bb2 += f2 * h2; l2 += f2 * bb2
		var breath := bb1 * (0.9 if inh else 0.5) + bb2 * (0.45 if inh else 0.8)
		ph += TAU * ((150.0 + 40.0 * u) if inh else (95.0 - 20.0 * u)) * jit * (0.85 if winded else 1.0) / RATE
		var rattle := 0.5 + 0.5 * sin(TAU * ((46.0 if not winded else 33.0) if inh else (28.0 + 9.0 * sin(TAU * 3.0 * t))) * t)
		var throat := (sin(ph) + 0.5 * sin(ph * 2.0) + 0.25 * sin(ph * 3.0)) * (0.14 if inh else 0.22)
		var v := (breath * (0.7 + 0.3 * rattle) + throat * rattle) * e
		lp += 0.55 * (v - lp)                                   # soften the top (~3.5 kHz)
		s[i] = lp
	_norm(s, 0.8)
	return s   # silent at both ends of every cycle: loops without a seam


static func _thud() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var s := _buf(0.32)
	var lp := 0.0
	var ph := 0.0
	for i in range(s.size()):
		var t := float(i) / RATE
		lp += 0.2 * (rng.randf_range(-1.0, 1.0) - lp)
		ph += TAU * (60.0 + 70.0 * exp(-t / 0.05)) / RATE
		s[i] = sin(ph) * exp(-t / 0.07) + lp * exp(-t / 0.025) * 1.2
	_norm(s, 0.85)
	return s


static func _chop() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var s := _buf(0.28)
	var lp := 0.0
	var ph := 0.0
	for i in range(s.size()):
		var t := float(i) / RATE
		lp += 0.45 * (rng.randf_range(-1.0, 1.0) - lp)
		ph += TAU * (190.0 + 120.0 * exp(-t / 0.02)) / RATE
		s[i] = lp * exp(-t / 0.012) * 1.1 + sin(ph) * exp(-t / 0.06) * 0.8
	_norm(s, 0.85)
	return s


## Tree going over: wood crack impulses, then a swelling low rumble of branches.
static func _crash() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 43
	var s := _buf(1.5)
	var lp := 0.0
	var lp2 := 0.0
	var imp := 0.0
	for i in range(s.size()):
		var t := float(i) / RATE
		var x := rng.randf_range(-1.0, 1.0)
		lp += 0.5 * (x - lp)
		lp2 += 0.05 * (x - lp2)
		if rng.randf() < 0.004 * exp(-t / 0.6):
			imp = rng.randf_range(0.5, 1.0)
		imp *= 0.93
		var swell := sin(PI * clampf(t / 1.4, 0.0, 1.0))
		s[i] = imp * rng.randf_range(-1.0, 1.0) * 0.9 + lp2 * swell * 5.0 + lp * swell * exp(-t / 0.5) * 0.2
	_norm(s, 0.8)
	return s


## Dry plants / cloth / leather: band-passed noise with a ragged envelope.
static func _rustle() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 47
	var s := _buf(0.6)
	var y1 := 0.0
	var y2 := 0.0
	for i in range(s.size()):
		var t := float(i) / RATE
		var x := rng.randf_range(-1.0, 1.0)
		y1 += 0.25 * (x - y1)
		y2 += 0.05 * (x - y2)
		var env := (0.55 + 0.45 * sin(TAU * 14.0 * t + sin(TAU * 3.0 * t) * 2.0)) * sin(PI * clampf(t / 0.6, 0.0, 1.0))
		s[i] = (y1 - y2) * env * 3.0
	_norm(s, 0.5)
	return s


## Knife through hide and meat: short swish plus a wet low click.
static func _slice() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 53
	var s := _buf(0.4)
	var lp := 0.0
	var wet := 0.0
	for i in range(s.size()):
		var t := float(i) / RATE
		var x := rng.randf_range(-1.0, 1.0)
		lp += 0.3 * (x - lp)
		wet += 0.08 * (x - wet)
		var swish := (x - lp) * exp(-t / 0.1) * 0.5
		var click := wet * exp(-pow((t - 0.13) / 0.02, 2.0)) * 3.0
		s[i] = swish + click
	_norm(s, 0.6)
	return s


static func _groan() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var dur := 1.9
	var s := _buf(dur)
	var ph := 0.0
	var breath := 0.0
	for i in range(s.size()):
		var t := float(i) / RATE
		var f0 := 78.0 - 22.0 * (t / dur) + 5.0 * sin(TAU * 6.0 * t)
		ph += TAU * f0 / RATE
		var v := 0.0
		for k in range(1, 15):
			var fk := f0 * k
			var w := exp(-pow((fk - 520.0) / 260.0, 2.0)) + 0.55 * exp(-pow((fk - 1250.0) / 380.0, 2.0)) + 0.06
			v += sin(ph * k) * w / pow(float(k), 0.5)
		breath += 0.25 * (rng.randf_range(-1.0, 1.0) - breath)
		var rasp := 0.6 + 0.4 * sin(TAU * 27.0 * t)
		var env := pow(sin(PI * t / dur), 0.7) * (0.85 + 0.15 * sin(TAU * 2.3 * t))
		s[i] = (v * 0.35 + breath * 0.9 * rasp) * env
	_norm(s, 0.85)
	return s


static func _growl() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var dur := 1.3
	var s := _buf(dur)
	var ph := 0.0
	var br := 0.0
	for i in range(s.size()):
		var t := float(i) / RATE
		ph += TAU * (95.0 + 10.0 * sin(TAU * 4.0 * t)) / RATE
		br += 0.35 * (rng.randf_range(-1.0, 1.0) - br)
		var rasp := 0.5 + 0.5 * sin(TAU * 38.0 * t)
		var v := sin(ph) + 0.6 * sin(ph * 2.0) + 0.4 * sin(ph * 3.0)
		var env := pow(sin(PI * t / dur), 0.6)
		s[i] = (v * 0.4 * rasp + br * 0.7) * env
	_norm(s, 0.8)
	return s


static func _howl() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var dur := 3.6
	var s := _buf(dur)
	var ph := 0.0
	var br := 0.0
	for i in range(s.size()):
		var t := float(i) / RATE
		var u := t / dur
		var f := 330.0 + 230.0 * pow(sin(PI * minf(u * 1.25, 1.0) * 0.5 + 0.0), 1.5) - 90.0 * maxf(0.0, u - 0.7) / 0.3
		f += (3.0 + 9.0 * u) * sin(TAU * 5.4 * t)
		ph += TAU * f / RATE
		br += 0.3 * (rng.randf_range(-1.0, 1.0) - br)
		var v := sin(ph) + 0.35 * sin(ph * 2.0) + 0.14 * sin(ph * 3.0)
		var env := pow(sin(PI * u), 0.55)
		s[i] = (v * 0.5 + br * 0.08) * env
	_norm(s, 0.8)
	return s


## Shared vocal synth: harmonic series shaped by one formant, f0 glides a -> b, plus breath noise, asymmetric envelope.
static func _vocal(seed_v: int, dur: float, fa: float, fb: float, formant: float, breath: float, rasp_hz: float, attack: float) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var s := _buf(dur)
	var ph := 0.0
	var br := 0.0
	for i in range(s.size()):
		var t := float(i) / RATE
		var u := t / dur
		var f0 := lerpf(fa, fb, u) + 3.0 * sin(TAU * 6.0 * t)
		ph += TAU * f0 / RATE
		var v := 0.0
		for k in range(1, 13):
			var fk := f0 * float(k)
			var w := exp(-pow((fk - formant) / (formant * 0.5), 2.0)) + 0.05
			v += sin(ph * float(k)) * w / pow(float(k), 0.45)
		br += 0.3 * (rng.randf_range(-1.0, 1.0) - br)
		var rasp := 1.0 - 0.5 * (0.5 + 0.5 * sin(TAU * rasp_hz * t))
		var env := minf(1.0, u / attack) * pow(maxf(0.0, 1.0 - u), 0.8)
		s[i] = (v * 0.3 + br * breath * rasp) * env
	_norm(s, 0.85)
	return s


static func _grunt() -> PackedFloat32Array:
	return _vocal(61, 0.5, 95.0, 60.0, 480.0, 0.7, 31.0, 0.08)


static func _zdeath() -> PackedFloat32Array:
	return _vocal(62, 1.5, 105.0, 32.0, 420.0, 0.8, 22.0, 0.05)


static func _yelp() -> PackedFloat32Array:
	return _vocal(63, 0.45, 760.0, 430.0, 1500.0, 0.12, 14.0, 0.04)


static func _roar() -> PackedFloat32Array:
	return _vocal(64, 1.7, 78.0, 58.0, 380.0, 0.95, 36.0, 0.12)


## Deer alarm: a short breathy blow through the nose.
static func _snort() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 65
	var s := _buf(0.4)
	var y1 := 0.0
	var y2 := 0.0
	for i in range(s.size()):
		var t := float(i) / RATE
		var x := rng.randf_range(-1.0, 1.0)
		y1 += 0.35 * (x - y1)
		y2 += 0.06 * (x - y2)
		s[i] = (y1 - y2) * exp(-t / 0.09) * minf(1.0, t / 0.02) * 2.0
	_norm(s, 0.7)
	return s
