class_name AmbientLife
extends Node3D
## Alive L1: signs of life that carry information (the TLD way - signs, not crowds).
##  * Ravens circle over every carcass / body within 300 m - visible from far, they mark a kill. With nobody near
##    for a while they land and peck; the player closing in, or a shot / loud noise near them, scatters them with
##    calls and wingbeats. They roost at night. Daytime flyovers of 1-3 birds.
##    W25 S15 (Troy: a squawk on every shot was maddening): a shot only puts up birds that are DOWN - landed on a kill,
##    or perched on a pole's crossarm near the road - and only within earshot of the shot; the call comes from where
##    they are. Ravens already wheeling over a kill climb away silently. A fresh infected body draws none for a while.
##  * Aurora: about one clear night in four (deterministic per night), late evening to pre-dawn. Drawn in the sky
##    shader (AtmosphereRig.aurora) and tints the moonlight / ambient a little green.
##  * Distant voices: wolf howls at night come FROM where real packs are (a lead and 1-2 answers), owls at dusk and
##    in the night, a raven's call by day. None while a wolf is hunting you close by.
## One MultiMesh per flock (1 draw call); wings flap / fold in the vertex shader.

const AMB := "res://assets/audio/ambient/"
const FLOCK_R := 300.0
const LEAVE_R := 360.0
const MAX_FLOCKS := 3
const SCARE_R := 25.0          # player this close to a landed flock -> up they go
const LAND_CLEAR_R := 45.0     # nobody within this for QUIET_S -> they come down
const QUIET_S := 40.0
const MIN_AGE_S := 240.0       # game seconds before the first birds find a kill
const ROOST_NIGHT := 0.7
const PERCH_Y := 0.16          # body centre over the snow when standing
const SIGNAL_S := 60.0         # a flock over a kill this long is a sign wolves / bears follow (Wolf.raven_kills)
const PECK_PORTION_H := 2.0    # game hours for 5 ravens to strip one meat portion
const WOLF_SCARE_R := 12.0
const SHOT_FLUSH_R := 140.0    # a gunshot puts up landed / perched birds this close to it (no further)
const BODY_MIN_S := 150.0      # a freshly killed infected draws ravens only after this long (real seconds dead)
const PERCH_NEAR := 35.0       # perched ravens are placed this far from you at least...
const PERCH_FAR := 120.0       # ...and at most
const PERCH_FLUSH_R := 18.0    # walking this close puts them up

const BIRD_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 albedo : source_color = vec3(0.020, 0.020, 0.026);
varying vec3 lp;
varying float wingv;
void vertex() {
	lp = VERTEX;
	wingv = COLOR.b;
	vec4 c = INSTANCE_CUSTOM;            // x phase, y flap amount, z wing fold, w peck
	float side = COLOR.g * 2.0 - 1.0;
	if (COLOR.b > 0.5) {
		float span = COLOR.r;
		float a = sin(TIME * 20.0 + c.x) * 0.95 * c.y + 0.10 * (1.0 - c.z);   // ~3.2 Hz wingbeat, glide dihedral
		a *= 1.0 + 0.7 * smoothstep(0.45, 1.0, span);                      // the hand bends more than the arm
		float ad = abs(VERTEX.x - side * 0.05) * mix(1.0, 0.075, c.z);
		VERTEX.z += c.z * span * 0.16;
		VERTEX.x = side * 0.05 + side * ad * cos(a);
		VERTEX.y += ad * sin(a) + c.z * 0.045;
		NORMAL = normalize(vec3(-side * sin(a), cos(a), 0.0));
	}
	float legs = step(1.5, c.w);
	float peck = c.w - 2.0 * legs;
	if (COLOR.b > 0.25 && COLOR.b < 0.75) { VERTEX.y = mix(-0.05, VERTEX.y, max(c.z, legs)); }   // legs: tucked in flight, down to land / take off
	if (COLOR.a > 0.5) { VERTEX.y -= peck * 0.10; VERTEX.z -= peck * 0.03; }
}
void fragment() {
	// Raven plumage: near-black with a blue-violet gloss that breaks up over the feather tracts (scalloped
	// contour feathers on the body, long vanes along the wing), so a close bird is not a flat cut-out.
	float body_f = sin(lp.z * 210.0 + sin(lp.x * 95.0) * 2.4) * sin(lp.x * 140.0 + lp.y * 120.0);
	float wing_f = sin(lp.z * 150.0 + lp.x * 18.0) * 0.8 + sin(abs(lp.x) * 60.0) * 0.4;
	float f = mix(body_f, wing_f, wingv) * 0.5 + 0.5;
	f = mix(f, 0.5 + 0.2 * sin(lp.x * 70.0), step(0.14, lp.z) * (1.0 - wingv));   // tail: plain long rectrices
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = albedo * (0.92 + 0.16 * f) + vec3(0.003, 0.004, 0.010) * fres;
	ROUGHNESS = mix(0.34, 0.55, f);
	SPECULAR = 0.45;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}
"""

var world: Node
var flocks: Array = []
var aurora := 0.0
var force_aurora := -1.0       # tests / captures: >= 0 overrides the schedule
var force_arc := NAN           # tests / captures: fixes the arc position
var aurora_arc := -30.0        # see winter_sky.gdshader: -30 low in the north .. 0 overhead
var radio_static := Vector2.ZERO   # (desk, walkie) static levels 0..1 (tests / debug)
var _static_desk: AudioStreamPlayer3D
var _static_walkie: AudioStreamPlayer
var _outdoor_voices: Array[AudioStreamPlayer3D] = []
var _static_said_night := -999
const STATIC_MIN := 0.3        # aurora strength at which dead receivers start to hiss
var voices_enabled := true
var heard: Array = []          # [{kind, pos, dist, real}] last voices played (tests / debug)
var rng := RandomNumberGenerator.new()
var _mesh: ArrayMesh
var _mat: ShaderMaterial
var _streams: Dictionary = {}
var _pending: Array = []       # [time_s, name, pos, db, dist]
var _t := 0.0
var _scan_t := 0.0
var _howl_t := 90.0
var _owl_t := 45.0
var _call_t := 80.0
var _fly_t := 120.0
var _perch_t := 45.0
var aurora_seen := 0.0   # W25 S17: aurora x how much of its light the weather lets through (night darkness, AI)


func setup(w: Node) -> void:
	world = w
	rng.seed = 90210
	_mesh = bird_mesh()
	_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = BIRD_SHADER
	_mat.shader = sh
	var nb = w.get("noise_bus")
	if nb != null:
		(nb as NoiseBus).noise.connect(_on_noise)


# ------------------------------------------------------------------ aurora schedule
## W25 S17 (Troy): about every second night, and always the first night of a run (day 1's evening) - the
## opening's set piece. Deterministic per night (saves / tests agree).
static func aurora_night(d: int) -> bool:
	if d <= 1: return true
	return posmod(hash(d * 7919 + 31), 2) == 0


func aurora_target() -> float:
	if force_aurora >= 0.0:
		return force_aurora
	var clock: GameClock = world.get("clock")
	var weather: Weather = world.get("weather")
	if clock == null:
		return 0.0
	var h := clock.hour
	var nd := clock.day if h >= 12.0 else clock.day - 1
	if not aurora_night(nd):
		return 0.0
	# W25 S17: the weather no longer switches it off (it is far above the cloud): the sky and light veil it instead
	# (AtmosphereRig.aurora_veil). `aurora` is its own strength - what the electrics feel; `aurora_seen` the light.
	return smoothstep(20.0, 22.5, h) if h >= 12.0 else 1.0 - smoothstep(3.0, 5.5, h)


## Darkness from the sun's elevation (same sun path as AtmosphereRig): 0 day .. 1 full night. The legacy
## gameplay_night_factor peaks at dusk (~0.8) and sits ~0.64 at midnight, so it can't gate roosting / voices.
## The arc climbs from the northern horizon toward the zenith as the night's display peaks (~00:30) and sinks
## again before dawn. Strong nights (half of them) put it overhead; weak ones keep it low in the north.
func arc_at() -> float:
	var clock: GameClock = world.get("clock") if world != null else null
	if clock == null:
		return -30.0
	var h := clock.hour
	var x := fposmod(h - 20.0, 24.0)
	var nd := clock.day if h >= 12.0 else clock.day - 1
	var strong := posmod(hash(nd * 131 + 7), 2) == 0
	var reach := 33.0 if strong else 16.0
	return -32.0 + reach * exp(-pow((x - 4.5) / 1.7, 2.0)) + 3.0 * sin(_t * 0.011)


func _static_stream() -> AudioStream:
	var s := _stream("aurora_static")
	if s is AudioStreamWAV and (s as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_DISABLED:
		var w := (s as AudioStreamWAV).duplicate() as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = w.data.size() / 2   # 16-bit mono frames
		_streams["aurora_static"] = w
		return w
	return s


## TLD: on an aurora night dead radios come alive. A switched-on desk receiver, or the carried walkie, that is
## not playing a broadcast hisses with aurora static, swelling with the display.
func _aurora_radio(dt: float) -> void:
	var op = world.get("opening")
	var k := clampf((aurora - STATIC_MIN) / (1.0 - STATIC_MIN), 0.0, 1.0)
	var desk_on := false
	var walkie_on := false
	if op != null and k > 0.0 and is_instance_valid(op):
		var st = op.get("state")
		var spk = op.get("speaker")
		var wk = op.get("walkie")
		if st != null:
			desk_on = bool(st.receiver_on) and spk != null and not (spk as AudioStreamPlayer3D).playing
			walkie_on = bool(st.walkie_carried) and bool(st.walkie_ready()) and wk != null and not (wk as AudioStreamPlayer).playing
		if desk_on:
			if _static_desk == null:
				_static_desk = AudioStreamPlayer3D.new()
				_static_desk.stream = _static_stream()
				_static_desk.unit_size = 3.0
				_static_desk.max_distance = 30.0
				add_child(_static_desk)
			_static_desk.global_position = (spk as Node3D).global_position
			if not _static_desk.playing:
				_static_desk.play()
				var nd := (world.get("clock") as GameClock).day if world.get("clock") != null else 0
				if nd != _static_said_night and world.has_method("_say") and _player_pos().distance_to(_static_desk.global_position) < 12.0:
					_static_said_night = nd
					world.call("_say", "The dead receiver hisses and swells - the aurora is up.")
			_static_desk.volume_db = lerpf(-24.0, -9.0, k) + 3.0 * sin(_t * 0.4)
		if walkie_on:
			if _static_walkie == null:
				_static_walkie = AudioStreamPlayer.new()
				_static_walkie.stream = _static_stream()
				add_child(_static_walkie)
			if not _static_walkie.playing:
				_static_walkie.play()
			_static_walkie.volume_db = lerpf(-34.0, -22.0, k) + 2.0 * sin(_t * 0.5 + 1.0)
	if not desk_on and _static_desk != null and _static_desk.playing:
		_static_desk.stop()
	if not walkie_on and _static_walkie != null and _static_walkie.playing:
		_static_walkie.stop()
	radio_static = Vector2(k if desk_on else 0.0, k if walkie_on else 0.0)


func _night() -> float:
	var clock: GameClock = world.get("clock")
	if clock == null:
		return 0.0
	var elev := sin(PI * (fposmod(clock.hour, 24.0) - 6.0) / 12.0) * 42.0
	return 1.0 - smoothstep(-6.0, 4.0, elev)


func _player_pos() -> Vector3:
	var p = world.get("player")
	return (p as Node3D).global_position if p != null else Vector3.ZERO


func _ground(x: float, z: float) -> float:
	return float(world.call("_ground_y", x, z)) if world.has_method("_ground_y") else 0.0


func _process(delta: float) -> void:
	if world == null:
		return
	_t += delta
	var target := aurora_target()
	aurora = move_toward(aurora, target, delta * (4.0 if force_aurora >= 0.0 else 1.0 / 60.0))
	var sr = world.get("sky_rig")
	aurora_seen = aurora * ((sr as AtmosphereRig).aurora_veil() if sr is AtmosphereRig else 1.0)
	if sr is AtmosphereRig:
		(sr as AtmosphereRig).aurora = aurora
		(sr as AtmosphereRig).material.set_shader_parameter("aurora_time", _t)
		aurora_arc = arc_at() if is_nan(force_arc) else force_arc
		(sr as AtmosphereRig).material.set_shader_parameter("aurora_arc", aurora_arc)
	var signs: Array = []
	for f in flocks:
		if f.kind == "kill" and f.age > SIGNAL_S and is_instance_valid(f.target) and _night() < ROOST_NIGHT:
			signs.append(f.target)
	Wolf.raven_kills = signs
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = 2.0
		_scan()
	_perch_tick(delta)
	for f in flocks.duplicate():
		_update_flock(f, delta)
	var inside_bunker := _listener_inside_bunker()
	if inside_bunker:
		_pending.clear() # outside calls must not queue up and play after leaving
	_fade_outdoor_voices(delta, inside_bunker)
	if voices_enabled and not inside_bunker:
		_voices(delta)
	_aurora_radio(delta)
	_flush_pending()


# ------------------------------------------------------------------ flocks
func _bodies() -> Array:
	var out: Array = []
	for g in ["carcasses", "bodies"]:
		for n in get_tree().get_nodes_in_group(g):
			if n is Node3D and not n.is_queued_for_deletion():
				out.append(n)
	return out


func _scan() -> void:
	var pp := _player_pos()
	for f in flocks.duplicate():   # out of range -> gone (out of sight)
		if f.kind == "kill" and Vector2(f.center.x - pp.x, f.center.z - pp.z).length() > LEAVE_R:
			_free_flock(f)
	if _night() > ROOST_NIGHT:
		return
	var tracked := {}
	for f in flocks:
		if f.kind == "kill" and is_instance_valid(f.target):
			tracked[f.target.get_instance_id()] = true
	var cands: Array = []
	for n: Node3D in _bodies():
		if tracked.has(n.get_instance_id()):
			continue
		if Carcass.age_s(n) < MIN_AGE_S and n.is_in_group("carcasses"):
			continue
		if not n.is_in_group("carcasses") and n.get("_dead_t") != null and float(n.get("_dead_t")) < BODY_MIN_S:
			continue   # a body you just dropped: no ravens out of nowhere a second later
		var d := Vector2(n.global_position.x - pp.x, n.global_position.z - pp.z).length()
		if d > FLOCK_R:
			continue
		if world.has_method("room_at") and world.call("room_at", n.global_position) != null:
			continue   # indoors: no birds
		cands.append([0 if n.is_in_group("carcasses") else 1, d, n])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var kills := 0
	for f in flocks:
		if f.kind == "kill": kills += 1
	for c in cands:
		if kills >= MAX_FLOCKS:
			break
		_new_kill_flock(c[2])
		kills += 1


func _make_mm(n: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _mesh
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _mat
	add_child(mi)
	mi.global_transform = Transform3D.IDENTITY
	return mi


func _new_kill_flock(n: Node3D) -> Dictionary:
	var h := absi(hash(n.get_instance_id()))
	var count := (3 + h % 5) if n.is_in_group("carcasses") else (2 + h % 3)
	var c := n.global_position
	var f := {"kind": "kill", "target": n, "center": c, "state": "circle", "ts": 0.0, "quiet": 0.0, "age": 0.0,
		"base_h": 24.0 + float(h % 9), "dir": 1.0 if h % 2 == 0 else -1.0, "birds": [], "mi": _make_mm(count)}
	for i in count:
		var b := {"theta": rng.randf() * TAU, "r": rng.randf_range(9.0, 21.0), "dh": rng.randf_range(-5.0, 6.0),
			"spd": rng.randf_range(8.5, 11.0), "phase": rng.randf() * TAU, "amp": 0.15, "fold": 0.0, "peck": 0.0,
			"flap_t": rng.randf_range(0.0, 4.0), "pos": c + Vector3(0, 30, 0), "fwd": Vector3.FORWARD, "bank": 0.0,
			"land": Vector3.ZERO, "vel": Vector3.ZERO, "hop_t": rng.randf_range(1.0, 4.0), "yaw": rng.randf() * TAU,
			"legs": 0.0, "legs_t": 0.0, "pitch": 0.0, "hop_ph": 0.0, "flick": 0.0}
		f.birds.append(b)
	flocks.append(f)
	return f


func _new_flyover() -> void:
	var pp := _player_pos()
	var a := rng.randf() * TAU
	var dir := Vector3(cos(a), 0, sin(a))
	var side := Vector3(-dir.z, 0, dir.x) * rng.randf_range(-70.0, 70.0)
	var start := pp - dir * 260.0 + side
	start.y = _ground(pp.x, pp.z) + rng.randf_range(35.0, 60.0)
	var count := rng.randi_range(1, 3)
	var f := {"kind": "fly", "state": "fly", "ts": 0.0, "center": start, "dir3": dir, "called": false,
		"birds": [], "mi": _make_mm(count)}
	for i in count:
		var off := Vector3(rng.randf_range(-6, 6), rng.randf_range(-3, 3), rng.randf_range(-8, 8))
		f.birds.append({"pos": start + off, "fwd": dir, "phase": rng.randf() * TAU, "amp": 0.6, "fold": 0.0,
			"peck": 0.0, "flap_t": rng.randf_range(0, 3), "bank": 0.0, "spd": rng.randf_range(11.0, 13.0)})
	flocks.append(f)


func _free_flock(f: Dictionary) -> void:
	if is_instance_valid(f.mi):
		f.mi.queue_free()
	flocks.erase(f)


func scatter(f: Dictionary, from: Vector3) -> void:
	if f.kind != "kill" or f.state == "scatter":
		return
	var low: bool = f.state == "ground" or f.state == "land"
	f.state = "scatter"
	f.ts = 0.0
	f.quiet = 0.0
	for b in f.birds:
		var away: Vector3 = b.pos - from
		away.y = 0.0
		away = away.normalized() if away.length() > 0.1 else Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()
		b.vel = (away + Vector3(rng.randf_range(-0.4, 0.4), 0.9, rng.randf_range(-0.4, 0.4))).normalized() * rng.randf_range(7.0, 10.0)
		b.fold = 0.0
		b.peck = 0.0
		b.amp = 1.0
		if low:   # take-off: a jump on the legs, nose up, heavy first beats
			b.legs = 1.0
			b.legs_t = 0.45
			b.pitch = 0.55
			b.vel = (away * 0.35 + Vector3(0, 1, 0)).normalized() * 6.0
	var c: Vector3 = f.center + Vector3(0, 2 if low else f.base_h, 0)
	if low:
		_play("wings_%d" % rng.randi_range(0, 1), c, -4.0, 6.0, 90.0)
	_play("raven_%d" % rng.randi_range(0, 3), c, 2.0, 18.0, 420.0, rng.randf_range(0.94, 1.08))
	if rng.randf() < 0.6:
		_pending.append([_t + rng.randf_range(0.8, 2.0), "raven_%d" % rng.randi_range(0, 3), c + Vector3(rng.randf_range(-8, 8), 6, rng.randf_range(-8, 8)), 0.0, 0.0])


## W25 S15: by day now and then 1-3 ravens sit on a road pole's crossarm 35-120 m from you - the TLD "something is
## watching" beat. They sit quiet (turn about, shuffle a wing); you walking up, or a shot within earshot, puts them
## up with wingbeats and a call FROM the pole. Never at night or in a storm; one perch at a time.
func _perch_tick(dt: float) -> void:
	_perch_t -= dt
	if _perch_t > 0.0: return
	_perch_t = rng.randf_range(70.0, 200.0)
	if _night() > 0.3: return
	var weather: Weather = world.get("weather")
	if weather != null and (weather.precip > 0.6 or weather.wind > 14.0): return
	for f in flocks:
		if f.kind == "perch": return
	var road = world.get("road")
	if road == null or not ("pole_frames" in road) or (road.pole_frames as Array).is_empty(): return
	var pp := _player_pos()
	var cands: Array = []
	for pb: Transform3D in road.pole_frames:
		var d := Vector2(pb.origin.x - pp.x, pb.origin.z - pp.z).length()
		if d > PERCH_NEAR and d < PERCH_FAR: cands.append(pb)
	if cands.is_empty(): return
	_new_perch(cands[rng.randi() % cands.size()])

func _new_perch(pb: Transform3D) -> Dictionary:
	var count := rng.randi_range(1, 3)
	var slots := [-0.95, -0.5, 0.45, 0.9]
	var arm_y := RoadNet.POLE_H - 0.9 + 0.06 + PERCH_Y
	var f := {"kind": "perch", "state": "perch", "ts": 0.0, "center": pb * Vector3(0, arm_y, 0), "birds": [], "mi": _make_mm(count)}
	for i in count:
		var sx: float = slots.pop_at(rng.randi() % slots.size())
		var face: float = 1.0 if rng.randf() < 0.5 else -1.0
		f.birds.append({"pos": pb * Vector3(sx, arm_y, 0), "fwd": (pb.basis.z * face).normalized(), "phase": rng.randf() * TAU,
			"amp": 0.0, "fold": 1.0, "peck": 0.0, "flap_t": 0.0, "bank": 0.0, "legs": 1.0, "pitch": 0.0, "flick": 0.0,
			"turn_t": rng.randf_range(3.0, 9.0), "vel": Vector3.ZERO, "spd": 10.0})
	flocks.append(f)
	_write_mm(f)
	return f

func flush_perch(f: Dictionary, from: Vector3) -> void:
	if f.state != "perch": return
	f.state = "leave"; f.ts = 0.0
	for b in f.birds:
		var away: Vector3 = b.pos - from; away.y = 0.0
		away = away.normalized() if away.length() > 0.1 else Vector3(1, 0, 0)
		b.vel = (away + Vector3(rng.randf_range(-0.5, 0.5), 0.35, rng.randf_range(-0.5, 0.5))).normalized() * rng.randf_range(7.0, 9.5)
		b.fold = 0.0; b.amp = 1.0; b.legs = 0.0; b.pitch = 0.3
	_play("wings_%d" % rng.randi_range(0, 1), f.center, -6.0, 6.0, 90.0)
	_play("raven_%d" % rng.randi_range(0, 3), f.center, 0.0, 16.0, 380.0, rng.randf_range(0.94, 1.08))
	if f.birds.size() > 1 and rng.randf() < 0.5:
		_pending.append([_t + rng.randf_range(0.7, 1.6), "raven_%d" % rng.randi_range(0, 3), f.center + Vector3(rng.randf_range(-6, 6), 4, rng.randf_range(-6, 6)), -2.0, 0.0])

func _update_perch(f: Dictionary, dt: float, pp: Vector3, night: float) -> void:
	f.ts += dt
	var pd: float = Vector2(f.center.x - pp.x, f.center.z - pp.z).length()
	if f.state == "perch":
		if pd > 260.0 or night > 0.3:
			_free_flock(f); return   # out of sight / gone to roost
		if pd < PERCH_FLUSH_R:
			flush_perch(f, pp)
		elif f.ts > 360.0:   # had enough: off without a fuss
			f.state = "leave"; f.ts = 0.0
			for b in f.birds:
				b.vel = Vector3(rng.randf_range(-1, 1), 0.3, rng.randf_range(-1, 1)).normalized() * 8.0
				b.fold = 0.0; b.amp = 0.8; b.legs = 0.0
		else:
			for b in f.birds:
				b.turn_t -= dt
				if b.turn_t <= 0.0:   # a sitting raven looks about: turns on the arm, now and then shuffles its wings
					b.turn_t = rng.randf_range(4.0, 12.0)
					if rng.randf() < 0.6: b.fwd = -(b.fwd as Vector3)
					else: b.flick = 0.35
				b.flick = maxf(0.0, float(b.flick) - dt)
				b.amp = 0.5 if float(b.flick) > 0.0 else 0.0
				b.fold = 0.5 if float(b.flick) > 0.0 else 1.0
	if f.state == "leave":
		for b in f.birds:
			b.pos += b.vel * dt
			b.vel.y = move_toward(b.vel.y, 0.6, dt)
			b.pitch = move_toward(float(b.pitch), 0.0, dt)
			b.fwd = (b.vel as Vector3).normalized()
			_flap_cycle(b, dt, 0.4)
		if f.ts > 14.0:
			_free_flock(f); return
	_write_mm(f)

func _on_noise(pos: Vector3, radius: float, _source: Object) -> void:
	var shot := radius >= 60.0
	for f in flocks.duplicate():
		var d: float = Vector2(f.center.x - pos.x, f.center.z - pos.z).length()
		if f.kind == "perch":
			if f.state == "perch" and d < (minf(radius, SHOT_FLUSH_R) if shot else radius * 0.5):
				flush_perch(f, pos)
			continue
		if f.kind != "kill":
			continue
		if d < (minf(radius, SHOT_FLUSH_R) if shot else radius + 15.0):
			f.quiet = 0.0
			if f.state == "ground" or f.state == "land":
				scatter(f, pos)   # on the kill: up they go, calling
			elif shot and f.state == "circle":
				f.base_h = maxf(f.base_h, 44.0)   # already in the air: they only climb, without a sound


func _update_flock(f: Dictionary, dt: float) -> void:
	f.ts += dt
	var pp := _player_pos()
	var night := _night()
	var mi: MultiMeshInstance3D = f.mi
	if not is_instance_valid(mi):
		flocks.erase(f)
		return
	if f.kind == "perch":
		_update_perch(f, dt, pp, night)
		return
	if f.kind == "fly":
		for b in f.birds:
			b.pos += f.dir3 * b.spd * dt
			b.fwd = f.dir3
			_flap_cycle(b, dt, 0.35)
		if not f.called and f.ts > 18.0 and rng.randf() < 0.5:
			f.called = true
			_play("raven_%d" % rng.randi_range(0, 3), f.birds[0].pos, 0.0, 18.0, 420.0, rng.randf_range(0.95, 1.06))
		elif not f.called and f.ts > 18.0:
			f.called = true
		if f.ts > 48.0:
			_free_flock(f)
			return
		_write_mm(f)
		return
	# kill flock
	f.age += dt
	var tgt = f.target
	var gone: bool = not is_instance_valid(tgt) or (tgt as Node).is_queued_for_deletion() or not ((tgt as Node).is_in_group("carcasses") or (tgt as Node).is_in_group("bodies"))
	if gone and f.state != "leave":
		f.state = "leave"
		f.ts = 0.0
		for b in f.birds:
			b.vel = Vector3(rng.randf_range(-1, 1), 0.5, rng.randf_range(-1, 1)).normalized() * 10.0
			b.fold = 0.0
			b.amp = 0.8
	mi.visible = night < ROOST_NIGHT
	if not mi.visible:
		if f.state != "circle":
			f.state = "circle"
			for b in f.birds: b.fold = 0.0; b.peck = 0.0
		return
	var pd: float = Vector2(f.center.x - pp.x, f.center.z - pp.z).length()
	if pd < LAND_CLEAR_R:
		f.quiet = 0.0
	else:
		f.quiet += dt
	match f.state:
		"circle":
			if _wolf_at(f.center, 15.0) != Vector3.INF and pd >= SCARE_R:
				f.base_h = move_toward(f.base_h, 11.0, dt * 3.0)   # wolves on the kill: they wait, low, for scraps
				f.quiet = 0.0
			elif pd < SCARE_R:
				f.base_h = maxf(f.base_h, 42.0)   # you are at their kill: they wheel high and wait
			elif f.base_h > 30.0 and pd > LAND_CLEAR_R:
				f.base_h = move_toward(f.base_h, 28.0, dt * 0.5)
			for b in f.birds:
				_circle(f, b, dt)
			if f.ts > 25.0 and f.quiet > QUIET_S and night < 0.3:
				f.state = "land"
				f.ts = 0.0
				for b in f.birds:
					var a := rng.randf() * TAU
					var r := rng.randf_range(1.0, 3.2)
					var lx: float = f.center.x + cos(a) * r
					var lz: float = f.center.z + sin(a) * r
					b.land = Vector3(lx, _ground(lx, lz) + PERCH_Y, lz)
		"land":
			var wolf_l := _wolf_at(f.center, 15.0)
			if pd < SCARE_R:
				scatter(f, pp)
			elif wolf_l != Vector3.INF:
				scatter(f, wolf_l)
			else:
				var all_down := true
				for b in f.birds:
					var to: Vector3 = b.land - b.pos
					var d := to.length()
					if d > 0.15:
						all_down = false
						var near := d < 4.0
						var step := minf(d, ((1.8 + d * 0.5) if near else (5.0 + minf(d, 30.0) * 0.25)) * dt)
						b.pos += to / d * step
						var flat := Vector3(to.x, 0, to.z)
						if flat.length() > 0.3:
							b.fwd = flat.normalized()
							b.yaw = atan2(flat.z, flat.x)
						b.amp = move_toward(b.amp, 1.0 if near else (0.9 if d < 6.0 else 0.3), dt * 3.0)
						b.fold = 0.0
						b.legs = 1.0 if near else 0.0          # legs swing down for the last metres
						b.pitch = 0.65 * (1.0 - d / 4.0) if near else 0.0   # flare: nose up, wings braking
					else:
						b.pos = b.land
						b.amp = 0.0
						b.pitch = 0.0
						b.legs = 1.0
						b.fold = move_toward(b.fold, 1.0, dt * 3.0)
					b.bank = 0.0
				if all_down:
					f.state = "ground"
					f.ts = 0.0
		"ground":
			var wolf_near := _wolf_at(f.center, WOLF_SCARE_R)
			if pd < SCARE_R:
				scatter(f, pp)
			elif wolf_near != Vector3.INF:
				scatter(f, wolf_near)   # the wolves have come: the ravens give way
			else:
				_peck(f, dt)
				f.sq_t = float(f.get("sq_t", rng.randf_range(5.0, 12.0))) - dt
				if f.sq_t <= 0.0:
					f.sq_t = rng.randf_range(6.0, 15.0)
					if rng.randf() < 0.4: tug(f)
					else: squabble(f)
				for b in f.birds:
					b.legs = 1.0
					b.pitch = 0.0
					if _tug_step(f, b, dt):
						b.fwd = Vector3(cos(b.yaw), 0, sin(b.yaw))
						continue
					b.hop_t -= dt
					b.flick = maxf(0.0, float(b.flick) - dt)
					if b.hop_t <= 0.0:   # move round the carcass to a new spot
						b.hop_t = rng.randf_range(2.0, 6.0)
						var a := rng.randf() * TAU
						var r := rng.randf_range(1.0, 3.2)
						var lx: float = f.center.x + cos(a) * r
						var lz: float = f.center.z + sin(a) * r
						b.land = Vector3(lx, _ground(lx, lz) + PERCH_Y, lz)
					var to: Vector3 = b.land - b.pos
					to.y = 0.0
					var dist := to.length()
					if dist > 0.05:   # a raven on the ground hops: two-footed bounds, ~3 a second, wings flicked
						b.hop_ph += dt * 3.2
						b.pos += to / dist * minf(dist, dt * 1.2)
						b.yaw = atan2(to.z, to.x)
						b.pos.y = b.land.y + absf(sin(float(b.hop_ph) * PI)) * 0.07
						b.amp = 0.3
						b.fold = 0.7
						b.peck = 0.0
					else:
						b.pos.y = b.land.y
						b.hop_ph = 0.0
						var sq: bool = float(b.flick) > 0.0
						b.amp = 0.6 if sq else 0.0                 # squabbling: wings half open
						b.fold = 0.5 if sq else 1.0
						b.peck = 0.0 if sq else (maxf(0.0, sin(f.ts * 6.0 + b.phase)) if fmod(f.ts + b.phase, 5.0) < 2.5 else 0.0)
					b.fwd = Vector3(cos(b.yaw), 0, sin(b.yaw))
				if rng.randf() < dt * 0.02:
					_play("raven_%d" % rng.randi_range(0, 3), f.center + Vector3(0, 0.5, 0), -4.0, 12.0, 300.0)
		"scatter":
			for b in f.birds:
				b.pos += b.vel * dt
				if float(b.get("legs_t", 0.0)) > 0.0:
					b.legs_t -= dt
					if b.legs_t <= 0.0:   # off the ground: legs tucked, level off and fly away
						b.legs = 0.0
						var away: Vector3 = b.vel
						away.y = 0.0
						away = away.normalized() if away.length() > 0.1 else Vector3(1, 0, 0)
						b.vel = (away + Vector3(0, 0.8, 0)).normalized() * rng.randf_range(7.0, 10.0)
				else:
					b.vel.y = move_toward(b.vel.y, 0.0, dt * 1.2)
				b.pitch = move_toward(float(b.get("pitch", 0.0)), 0.0, dt * 1.2)
				b.fwd = b.vel.normalized()
				b.amp = 1.0
				b.fold = 0.0
				b.peck = 0.0
			if f.ts > 5.0:
				f.state = "circle"
				f.ts = 0.0
				f.base_h = 44.0
				for b in f.birds:   # rejoin the wheel from where each bird is
					var rel: Vector3 = b.pos - f.center
					b.theta = atan2(rel.z, rel.x)
		"leave":
			for b in f.birds:
				b.pos += b.vel * dt
				b.fwd = b.vel.normalized()
				_flap_cycle(b, dt, 0.4)
			if f.ts > 14.0:
				_free_flock(f)
				return
	_write_mm(f)


## Two ravens fall out over the meat: one lunges at its neighbour with wings half open and a harsh call, the
## other hops back.
func squabble(f: Dictionary) -> void:
	if f.birds.size() < 2:
		return
	var a: Dictionary = f.birds[rng.randi() % f.birds.size()]
	var b: Dictionary = {}
	var bd := 1e9
	for o in f.birds:
		if o == a: continue
		var dd: float = (o.pos - a.pos).length()
		if dd < bd:
			bd = dd
			b = o
	var dir: Vector3 = b.pos - a.pos
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.05 else Vector3(1, 0, 0)
	var ap: Vector3 = a.pos + dir * 0.35
	var bp: Vector3 = b.pos + dir * 0.5
	a.land = Vector3(ap.x, _ground(ap.x, ap.z) + PERCH_Y, ap.z)
	b.land = Vector3(bp.x, _ground(bp.x, bp.z) + PERCH_Y, bp.z)
	a.flick = 0.8
	b.flick = 0.6
	a.hop_t = maxf(a.hop_t, 1.5)
	b.hop_t = maxf(b.hop_t, 1.5)
	a.yaw = atan2(dir.z, dir.x)
	b.yaw = atan2(-dir.z, -dir.x)
	f.squabbles = int(f.get("squabbles", 0)) + 1
	_play("raven_%d" % rng.randi_range(0, 3), a.pos + Vector3(0, 0.3, 0), -5.0, 10.0, 260.0, rng.randf_range(1.05, 1.18))


## A6 raven tug-of-war: two birds face each other over the meat, both gripping, pulling back in turn with wings
## half spread; then the loser lets go and hops back and the winner springs ~2 m up with the scrap. Visual only.
func tug(f: Dictionary) -> void:
	if f.birds.size() < 2:
		return
	var a: Dictionary = f.birds[rng.randi() % f.birds.size()]
	var b: Dictionary = a
	while b == a: b = f.birds[rng.randi() % f.birds.size()]
	var ax := rng.randf() * TAU
	var dir := Vector3(cos(ax), 0, sin(ax))
	for pair in [[a, 1.0], [b, -1.0]]:
		var bird: Dictionary = pair[0]
		var s: float = pair[1]
		var p: Vector3 = f.center - dir * s * 0.27
		bird.land = Vector3(p.x, _ground(p.x, p.z) + PERCH_Y, p.z)
		bird.pos = Vector3(bird.pos.x, bird.land.y, bird.pos.z)
		bird.tug_c = p
		bird.tug_dir = dir * s     # facing the meat / the other bird
		bird.tug_t = rng.randf_range(2.4, 4.0)
		bird.tug_s = 0.0 if s > 0.0 else PI   # opposite phase: one pulls while the other leans in
		bird.hop_t = 99.0
	var win: Dictionary = a if rng.randf() < 0.5 else b
	win.tug_win = true
	(b if win == a else a).tug_win = false
	f.tugs = int(f.get("tugs", 0)) + 1
	_play("raven_%d" % rng.randi_range(0, 3), f.center + Vector3(0, 0.3, 0), -5.0, 10.0, 260.0, rng.randf_range(1.1, 1.25))


## Drives a bird that is tugging / jumping with its scrap. True while it owns the bird this frame.
func _tug_step(f: Dictionary, b: Dictionary, dt: float) -> bool:
	if float(b.get("jump_t", 0.0)) > 0.0:   # the winner's spring with the scrap
		b.jump_t -= dt
		var k := 1.0 - float(b.jump_t) / 0.9
		b.pos = Vector3(b.pos.x, b.land.y + sin(PI * clampf(k, 0.0, 1.0)) * 2.0, b.pos.z)
		b.amp = 1.0; b.fold = 0.0; b.peck = 0.0; b.legs = 1.0 if k < 0.3 or k > 0.8 else 0.0
		if b.jump_t <= 0.0:
			b.pos.y = b.land.y; b.hop_t = rng.randf_range(1.0, 3.0)
		return true
	if float(b.get("tug_t", 0.0)) <= 0.0:
		return false
	b.tug_t -= dt
	var d: Vector3 = b.tug_dir
	b.yaw = atan2(d.z, d.x)
	var pull := sin(f.ts * 4.2 + float(b.tug_s))   # > 0: hauling back
	var c: Vector3 = b.tug_c
	var p := c - d * maxf(0.0, pull) * 0.09
	b.pos = Vector3(p.x, b.land.y, p.z)
	b.amp = 0.5 + 0.25 * maxf(0.0, pull)     # wings half spread, bracing
	b.fold = 0.45
	b.peck = 0.85                             # head down, bill on the meat
	b.pitch = -0.12 * maxf(0.0, pull)         # leaning back as it hauls
	if b.tug_t <= 0.0:
		b.peck = 0.0
		if bool(b.get("tug_win", false)):
			b.jump_t = 0.9
		else:   # lets go and hops back
			var back: Vector3 = c - d * 0.6
			b.land = Vector3(back.x, _ground(back.x, back.z) + PERCH_Y, back.z)
			b.hop_t = rng.randf_range(1.5, 3.0)
			b.flick = 0.5
	return true


func _wolf_at(c: Vector3, r: float) -> Vector3:
	for w in _wolves():
		if (w as Node3D).global_position.distance_to(c) < r:
			return (w as Node3D).global_position
	return Vector3.INF


## Landed ravens strip the kill: PECK_PORTION_H game hours per portion for 5 birds, never the last portion.
func _peck(f: Dictionary, dt: float) -> void:
	var n: Node = f.target
	if not is_instance_valid(n) or not n.is_in_group("carcasses") or not Carcass.has_meat(n):
		return
	var sp := Carcass.species_of(n)
	if not Carcass.SPECIES.has(sp):
		return
	var clock: GameClock = world.get("clock")
	var scale := clock.time_scale if clock != null else 48.0
	var full := int(Carcass.SPECIES[sp].meat_n)
	var s := Carcass.scavenged(n) + dt * scale / 3600.0 / PECK_PORTION_H * float(f.birds.size()) / 5.0
	n.set_meta("scavenged", minf(s, float(full - 1)))


func _circle(f: Dictionary, b: Dictionary, dt: float) -> void:
	b.theta += f.dir * b.spd / b.r * dt
	var tgt: Vector3 = f.center + Vector3(cos(b.theta) * b.r, f.base_h + b.dh + sin(_t * 0.3 + b.phase) * 3.0, sin(b.theta) * b.r)
	var to: Vector3 = tgt - b.pos
	if to.length() > 2.0:   # (re)joining the wheel: fly there
		b.pos += to.limit_length((b.spd + 3.0) * dt)
		b.fwd = to.normalized()
		b.amp = 0.9
		b.bank = 0.0
		return
	b.pos = tgt
	b.fwd = Vector3(-sin(b.theta), 0, cos(b.theta)) * f.dir
	b.bank = -f.dir * atan(b.spd * b.spd / (b.r * 9.8)) * 0.8
	b.fold = 0.0
	b.peck = 0.0
	b.legs = 0.0
	b.pitch = 0.0
	_flap_cycle(b, dt, 0.12)


func _flap_cycle(b: Dictionary, dt: float, glide: float) -> void:
	b.flap_t -= dt
	if b.flap_t < -1.6:
		b.flap_t = rng.randf_range(2.0, 6.0)   # ravens: a few beats, then a long glide
	b.amp = move_toward(b.amp, 1.0 if b.flap_t < 0.0 else glide, dt * 3.0)


func _write_mm(f: Dictionary) -> void:
	var mm: MultiMesh = (f.mi as MultiMeshInstance3D).multimesh
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for i in f.birds.size():
		var b: Dictionary = f.birds[i]
		var fw: Vector3 = b.fwd
		if fw.length() < 0.01:
			fw = Vector3.FORWARD
		var up := Vector3.UP if absf(fw.normalized().y) < 0.98 else Vector3.RIGHT
		var basis := Basis.looking_at(fw.normalized(), up) * Basis(Vector3(0, 0, 1), b.bank)
		var pitch := float(b.get("pitch", 0.0))
		if float(b.fold) > 0.01:   # perched: body tilts nose-up, less so while pecking
			pitch += float(b.fold) * (0.55 - 0.25 * float(b.peck))
		if absf(pitch) > 0.001:
			basis = basis * Basis(Vector3(1, 0, 0), pitch)
		mm.set_instance_transform(i, Transform3D(basis, b.pos))
		mm.set_instance_custom_data(i, Color(b.phase, b.amp, b.fold, float(b.peck) + (2.0 if float(b.get("legs", 0.0)) > 0.5 else 0.0)))
		lo = lo.min(b.pos)
		hi = hi.max(b.pos)
	mm.custom_aabb = AABB(lo - Vector3(1, 1, 1), hi - lo + Vector3(2, 2, 2))


# ------------------------------------------------------------------ voices
func _stream(name: String) -> AudioStream:
	if not _streams.has(name):
		_streams[name] = load(AMB + name + ".wav")
	return _streams[name]


func _listener_inside_bunker() -> bool:
	if world == null: return false
	var bunker = world.get("southridge_bunker")
	return bunker != null and bunker.has_method("contains_room") and bool(bunker.call("contains_room", _player_pos()))


func _fade_outdoor_voices(delta: float, muted: bool) -> void:
	for v in _outdoor_voices.duplicate():   # untyped: a typed loop variable errors on a freed player before the check
		if not is_instance_valid(v):
			_outdoor_voices.erase(v)
			continue
		var p := v as AudioStreamPlayer3D
		if not p.playing:
			_outdoor_voices.erase(p)
			continue
		if muted:
			p.volume_db = move_toward(p.volume_db, -80.0, delta * 180.0)
			if p.volume_db <= -70.0:
				p.stop()
				p.queue_free()
				_outdoor_voices.erase(p)


func _play(name: String, pos: Vector3, db: float, unit: float, maxd: float, pitch := 1.0) -> void:
	if _listener_inside_bunker(): return
	var p := AudioStreamPlayer3D.new()
	p.stream = _stream(name)
	p.volume_db = db
	p.unit_size = unit
	p.max_distance = maxd
	p.pitch_scale = pitch
	p.finished.connect(p.queue_free)
	add_child(p)
	_outdoor_voices.append(p)
	p.global_position = pos
	p.play()
	_log(name, pos, pos.distance_to(_player_pos()), true)


## A voice far beyond the audio range: placed 100 m out in its true direction, level set by the real distance
## (the clip itself carries the air absorption and the forest's reverb).
func _play_far(name: String, dir: Vector3, dist: float, db: float, real := false) -> void:
	if _listener_inside_bunker(): return
	var pp := _player_pos()
	dir.y = 0.0
	dir = dir.normalized()
	var p := AudioStreamPlayer3D.new()
	p.stream = _stream(name)
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	p.volume_db = db - 20.0 * log(maxf(dist, 100.0) / 100.0) / log(10.0)
	p.pitch_scale = rng.randf_range(0.95, 1.05)
	p.finished.connect(p.queue_free)
	add_child(p)
	_outdoor_voices.append(p)
	p.global_position = pp + dir * 100.0 + Vector3(0, 6, 0)
	p.play()
	_log(name, pp + dir * dist, dist, real)


func _log(name: String, pos: Vector3, dist: float, real: bool) -> void:
	heard.append({"kind": name.get_slice("_", 0), "name": name, "pos": pos, "dist": dist, "real": real})
	if heard.size() > 40:
		heard.pop_front()


func _flush_pending() -> void:
	for e in _pending.duplicate():
		if _t < float(e[0]):
			continue
		_pending.erase(e)
		if float(e[4]) > 0.0:
			_play_far(e[1], e[2], e[4], e[3], bool(e[5]) if e.size() > 5 else false)
		else:
			_play(e[1], e[2], e[3], 18.0, 420.0, rng.randf_range(0.95, 1.06))


func _wolves() -> Array:
	var out: Array = []
	var ws = world.get("wolves")
	if ws == null:
		return out
	for w in ws:
		if is_instance_valid(w) and not w.dead:
			out.append(w)
	return out


func _hunted() -> bool:
	var pp := _player_pos()
	for w in _wolves():
		if w.state == Wolf.State.CHASE and w.global_position.distance_to(pp) < 150.0:
			return true
	return false


func _voices(dt: float) -> void:
	var night := _night()
	var weather: Weather = world.get("weather")
	var wind := weather.wind if weather != null else 3.0
	var precip := weather.precip if weather != null else 0.0
	_howl_t -= dt
	_owl_t -= dt
	_call_t -= dt
	_fly_t -= dt
	if _howl_t <= 0.0:
		_howl_t = rng.randf_range(180.0, 420.0)
		if night > 0.8 and wind < 16.0 and not _hunted():
			howl_chorus()
	if _owl_t <= 0.0:
		_owl_t = rng.randf_range(70.0, 200.0)
		if night > 0.4 and wind < 10.0 and precip < 0.5:
			owl_call()
	if _call_t <= 0.0:
		_call_t = rng.randf_range(100.0, 260.0)
		if night < 0.3 and precip < 0.7:
			var a := rng.randf() * TAU
			_play_far("raven_%d" % rng.randi_range(0, 3), Vector3(cos(a), 0, sin(a)), rng.randf_range(120.0, 280.0), -8.0)
	if _fly_t <= 0.0:
		_fly_t = rng.randf_range(160.0, 420.0)
		if night < 0.3 and precip < 0.5 and wind < 14.0:
			_new_flyover()


## A lead howl and 1-2 answers. The lead comes from a real wolf 150-1200 m away when there is one (so a howl tells
## you where a pack is), the answers from other wolves or from beyond the map.
func howl_chorus() -> void:
	var pp := _player_pos()
	var far: Array = []
	for w in _wolves():
		var d: float = w.global_position.distance_to(pp)
		if d > 150.0 and d < 1200.0:
			far.append(w)
	for i in range(far.size() - 1, 0, -1):   # own RNG (Array.shuffle would draw on the global stream)
		var j := rng.randi_range(0, i)
		var tmp = far[i]; far[i] = far[j]; far[j] = tmp
	var lead_dir: Vector3
	var lead_d: float
	var real := false
	if far.size() > 0:
		lead_dir = far[0].global_position - pp
		lead_d = lead_dir.length()
		real = true
	else:
		var a := rng.randf() * TAU
		lead_dir = Vector3(cos(a), 0, sin(a))
		lead_d = rng.randf_range(450.0, 1100.0)
	_play_far("howl_far_%d" % rng.randi_range(0, 3), lead_dir, lead_d, -3.0, real)
	var t := _t
	for i in rng.randi_range(1, 2):
		t += rng.randf_range(3.0, 9.0)
		var dir: Vector3
		var d: float
		var r2 := false
		if far.size() > i:
			dir = far[i].global_position - pp
			d = dir.length()
			r2 = true
		else:
			dir = lead_dir.rotated(Vector3.UP, deg_to_rad(rng.randf_range(60.0, 160.0)) * (1.0 if rng.randf() < 0.5 else -1.0))
			d = rng.randf_range(400.0, 1200.0)
		_pending.append([t, "howl_far_%d" % rng.randi_range(0, 3), dir, -3.0, d, r2])


func owl_call() -> void:
	var a := rng.randf() * TAU
	var dir := Vector3(cos(a), 0, sin(a))
	var d := rng.randf_range(70.0, 220.0)
	var first := rng.randi_range(0, 1)
	_play_far("owl_%d" % first, dir, d, -4.0)
	if rng.randf() < 0.35:   # the pair duets: the other answers from nearby
		_pending.append([_t + rng.randf_range(2.5, 5.0), "owl_%d" % (1 - first), dir.rotated(Vector3.UP, rng.randf_range(-0.6, 0.6)), -5.0, d * rng.randf_range(0.8, 1.3), false])


# ------------------------------------------------------------------ the bird
## Raven, ~0.6 m long, 1.2 m span, forward = -Z. COLOR: r span 0..1, g side (0 left / 1 right / .5 body),
## b wing flag, a head flag (the vertex shader flaps / folds wings and dips the head).
static func bird_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# tail end .. breast .. neck .. head; then a heavy raven bill, deep at the base, hooked down at the tip
	var rings := [[0.18, 0.035, 0.0, 0.0], [0.11, 0.070, 0.0, 0.0], [0.03, 0.088, 0.0, 0.0], [-0.06, 0.092, 0.006, 0.0],
		[-0.14, 0.072, 0.016, 0.0], [-0.19, 0.060, 0.030, 1.0], [-0.25, 0.057, 0.034, 1.0], [-0.30, 0.040, 0.030, 1.0],
		[-0.335, 0.026, 0.022, 1.0], [-0.38, 0.018, 0.014, 1.0], [-0.425, 0.009, 0.004, 1.0], [-0.445, 0.002, -0.006, 1.0]]
	var sides := 10
	var pts: Array = []
	for r in rings:
		var ring: Array = []
		for k in sides:
			var a := TAU * k / sides
			ring.append(Vector3(cos(a) * r[1], sin(a) * r[1] * 0.95 + r[2], r[0]))
		pts.append(ring)
	for i in rings.size() - 1:
		var head: float = rings[i + 1][3]
		for k in sides:
			var a0: Vector3 = pts[i][k]
			var a1: Vector3 = pts[i][(k + 1) % sides]
			var b0: Vector3 = pts[i + 1][k]
			var b1: Vector3 = pts[i + 1][(k + 1) % sides]
			for v in [a0, b0, a1, a1, b0, b1]:
				var c := Vector3(0, rings[i][2], v.z)
				st.set_normal((v - c).normalized())
				st.set_color(Color(0, 0.5, 0, head if (v.z < -0.17) else 0.0))
				st.add_vertex(v)
	var tail := [Vector3(-0.03, 0, 0.14), Vector3(0.03, 0, 0.14), Vector3(0.075, -0.005, 0.37), Vector3(0.0, -0.004, 0.40), Vector3(-0.075, -0.005, 0.37)]
	for tri in [[0, 1, 2], [0, 2, 3], [0, 3, 4]]:
		for j in tri:
			st.set_normal(Vector3.UP)
			st.set_color(Color(0, 0.5, 0, 0))
			st.add_vertex(tail[j])
	# legs (COLOR.b 0.5): two thin dark strips under the body, only out when perched
	for lx in [-0.035, 0.035]:
		var leg := [Vector3(lx - 0.008, -0.06, 0.0), Vector3(lx + 0.008, -0.06, 0.0), Vector3(lx + 0.006, -0.17, -0.01), Vector3(lx - 0.006, -0.17, -0.01),
			Vector3(lx - 0.02, -0.17, -0.05), Vector3(lx + 0.02, -0.17, -0.05)]
		for tri in [[0, 1, 2], [0, 2, 3], [3, 2, 5], [3, 5, 4]]:
			for j in tri:
				st.set_normal(Vector3.FORWARD)
				st.set_color(Color(0, 0.5, 0.5, 0))
				st.add_vertex(leg[j])
	# wing: leading / trailing edge pairs at 4 span stations (x, z_lead, z_trail, y)
	var stn := [[0.05, -0.09, 0.12, 0.02], [0.25, -0.12, 0.15, 0.03], [0.45, -0.08, 0.12, 0.025], [0.62, 0.00, 0.07, 0.02]]
	for side in [-1.0, 1.0]:
		var g := 0.0 if side < 0.0 else 1.0
		for i in stn.size() - 1:
			var s0: Array = stn[i]
			var s1: Array = stn[i + 1]
			var l0 := Vector3(side * s0[0], s0[3] + 0.006, s0[1])
			var t0 := Vector3(side * s0[0], s0[3], s0[2])
			var l1 := Vector3(side * s1[0], s1[3] + 0.006, s1[1])
			var t1 := Vector3(side * s1[0], s1[3], s1[2])
			for v in [l0, t0, l1, l1, t0, t1]:
				st.set_normal(Vector3.UP)
				st.set_color(Color(absf(v.x) / 0.62, g, 1.0, 0.0))
				st.add_vertex(v)
		# primaries: three splayed "fingers" off the tip, the raven's signature in silhouette
		for k in 3:
			var z0 := 0.0 + k * 0.03
			var a := Vector3(side * 0.56, 0.02, z0)
			var b := Vector3(side * 0.56, 0.02, z0 + 0.025)
			var tip := Vector3(side * (0.70 - k * 0.025), 0.02, z0 + 0.03 + k * 0.02)
			for v in [a, b, tip]:
				st.set_normal(Vector3.UP)
				st.set_color(Color(1.0, g, 1.0, 0.0))
				st.add_vertex(v)
	return st.commit()
