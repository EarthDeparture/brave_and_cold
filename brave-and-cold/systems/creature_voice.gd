class_name CreatureVoice
extends Node3D
## Every sound ONE creature makes lives on this node, which is a child of the creature: it travels and turns with the
## model, so the 3D listener hears it from the body, not from where it stood when the sound began.
## Falloff is physical: `unit` is the distance (m) where the sound is at its set volume, 6 dB quieter per doubling beyond.
## Walls and hills between creature and listener muffle it (volume + low-pass), see GameAudio.occlusion().

const VOICES := 2

static var occlusion_fn: Callable = Callable()   # (Vector3) -> Vector2(extra_db, cutoff_hz); set by GameAudio

var head_h := 1.6
var kind := ""         # zombie | wolf | bear | deer: which CreatureClips folder this body draws recordings from
var last_clip := false  # the last say() used a recorded clip (tests, debug)
var occ_db := 0.0
var occ_cut := 5000.0
var _occ_t := 0.0
var _voices: Array[AudioStreamPlayer3D] = []
var _foot: AudioStreamPlayer3D
var _base := {}        # player -> volume before occlusion
var last_say := ""     # debug / tests
var voice_pitch := 1.0  # W21 P5d: this individual's voice (set by GameAudio from the body); every call it makes uses it
var breath_level := 0.0 # 0..1 target: the breathing loop (runner rasp); GameAudio sets it, _process fades to it
var breath_id := "rasp"
var _breath: AudioStreamPlayer3D
var _breath_k := 0.0
var say_count := 0
var step_count := 0


func _ready() -> void:
	name = "Voice"
	position = Vector3(0.0, head_h, 0.0)
	for i in VOICES:
		_voices.append(_mk())
	_foot = _mk()
	_foot.position = Vector3(0.0, -head_h + 0.05, 0.0)   # feet, not head
	_breath = _mk()
	_breath.unit_size = 3.0; _breath.max_distance = 40.0
	_occ_t = randf() * 0.3


func _mk() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.max_db = 6.0
	add_child(p)
	return p


func _play(p: AudioStreamPlayer3D, id: String, db: float, pitch: float, unit: float, maxd: float, clip: AudioStream = null) -> void:
	if clip != null:
		p.stream = clip
		p.pitch_scale = voice_pitch * lerpf(1.0, pitch, 0.3) * randf_range(0.98, 1.02)   # one voice per body; the call varies a little
	else:
		p.stream = Sfx.get_stream(id)
		p.pitch_scale = pitch * voice_pitch
	p.unit_size = unit
	p.max_distance = maxd
	_base[p] = db
	p.volume_db = db + occ_db
	p.attenuation_filter_cutoff_hz = occ_cut
	p.play()


## A call / grunt / roar. Cuts off the older of the two voice players if both are busy.
## `ev` is the recorded-clip event (idle alert attack hurt death howl growl roar snort); `id` is the procedural stand-in.
func say(id: String, db: float = 0.0, pitch: float = 1.0, unit: float = 5.0, maxd: float = 110.0, ev: String = "") -> void:
	var pick: AudioStreamPlayer3D = _voices[0]
	for v in _voices:
		if not v.playing:
			pick = v
			break
	var clip: AudioStream = CreatureClips.pick(kind, ev if ev != "" else id) if kind != "" else null
	last_clip = clip != null
	_play(pick, id, db, pitch, unit, maxd, clip)
	last_say = id
	say_count += 1


func step(id: String, db: float, pitch: float, unit: float = 3.0, maxd: float = 45.0) -> void:
	_play(_foot, id, db, pitch, unit, maxd)
	step_count += 1


## The breathing loop follows breath_level (fade 0.4 s in, 0.8 s out); the stream swaps only while silent.
func _breath_tick(delta: float) -> void:
	if _breath == null: return
	var want := clampf(breath_level, 0.0, 1.0)
	_breath_k = move_toward(_breath_k, want, delta * (2.5 if want > _breath_k else 1.25))
	if _breath_k <= 0.01:
		if _breath.playing: _breath.stop()
		return
	var st := Sfx.get_stream(breath_id)
	if _breath.stream != st and _breath_k < 0.05: _breath.stream = st
	if _breath.stream == null: _breath.stream = st
	_breath.pitch_scale = voice_pitch * (0.92 if breath_id == "rasp_winded" else 1.0)
	_breath.volume_db = linear_to_db(_breath_k) - 6.0 + occ_db
	_breath.attenuation_filter_cutoff_hz = occ_cut
	if not _breath.playing: _breath.play(randf() * 2.0)


func is_voiced() -> bool:
	for v in _voices:
		if v.playing:
			return true
	return false


func _process(delta: float) -> void:
	_breath_tick(delta)
	_occ_t -= delta
	if _occ_t > 0.0:
		return
	_occ_t = 0.3
	var tdb := 0.0
	var tcut := 5000.0
	if occlusion_fn.is_valid():
		var r: Vector2 = occlusion_fn.call(global_position)
		tdb = r.x
		tcut = r.y
	occ_db = lerpf(occ_db, tdb, 0.6)
	occ_cut = lerpf(occ_cut, tcut, 0.6)
	for p in _base.keys():
		if is_instance_valid(p):
			(p as AudioStreamPlayer3D).volume_db = float(_base[p]) + occ_db
			(p as AudioStreamPlayer3D).attenuation_filter_cutoff_hz = occ_cut
		else:
			_base.erase(p)
