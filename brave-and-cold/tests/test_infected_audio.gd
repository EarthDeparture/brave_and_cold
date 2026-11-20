extends SceneTree
## W21 P5d: the infected's body sounds. Each one keeps its own voice; a limb snaps; the body lands with a thud once
## per fall (snow outdoors) - clip death and ragdoll death; a sprinting runner rasps, a winded one wheezes, and the
## breath fades when it stops. Plus the synth assets themselves (non-silent, the rasp loops seamlessly).
var checks := 0
var failures := 0
var w: Node3D
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func _initialize() -> void: call_deferred("run")

func peak(id: String) -> float:
	var st := Sfx.get_stream(id)
	var m := 0
	for i in range(0, st.data.size() - 1, 2): m = maxi(m, absi(st.data.decode_s16(i)))
	return m / 32000.0

func run() -> void:
	create_timer(300).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	Sfx.recorded_enabled = false
	for id in ["bonesnap", "bodyfall_snow", "bodyfall_wood", "rasp", "rasp_winded"]:
		check(peak(id) > 0.5, "%s is a real sound (peak %.2f)" % [id, peak(id)])
	var r := Sfx.get_stream("rasp")
	var a0 := absi(r.data.decode_s16(0)); var a1 := absi(r.data.decode_s16(r.data.size() - 2))
	check(r.loop_mode == AudioStreamWAV.LOOP_FORWARD and a0 < 400 and a1 < 400, "the rasp loops without a click (ends %d / %d)" % [a0, a1])
	Sfx.recorded_enabled = true
	SaveGame.pending = {}; seed(77)
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and w.audio != null: break
	w.out_path = ""; w.player.god = true; w.clock.time_scale = 0.0
	var pp: Vector3 = w.fire_lookout.approach_point(40.0)
	w.player.place(pp.x, pp.z)
	for x in w.zombies.duplicate():
		if is_instance_valid(x): x.park() if x.has_method("park") else x.queue_free()
	if w.pop != null: w.pop.set_process(false)
	# ---- voices
	var zs: Array = []
	for i in 4:
		var zp: Vector3 = pp + Vector3(float(i) * 2.0 - 3.0, 0, -9.0); zp.y = w._ground_y(zp.x, zp.z)
		var z: Zombie = w._add_zombie(zp, 8800 + i * 13)
		z.global_position = zp; z.state = Zombie.State.IDLE; z.awareness = 0.0
		zs.append(z)
	for f in 20: await process_frame
	var pitches := {}
	for z: Zombie in zs:
		var v: CreatureVoice = z.get_node_or_null("Voice")
		if v != null: pitches[snappedf(v.voice_pitch, 0.001)] = true
	check(pitches.size() >= 3, "each infected has its own voice (%d different pitches of 4: %s)" % [pitches.size(), str(pitches.keys())])
	var zr: Zombie = zs[0]
	var keep := zr.voice_pitch
	zr._init_life(8800)
	check(is_equal_approx(zr.voice_pitch, keep), "and keeps it (same seed, same voice)")
	# ---- limb snap + thud (clip death: ragdolls off)
	var snaps := [0]; var falls: Array = []
	var zl: Zombie = zs[1]
	zl.limb_broke.connect(func(_at: Vector3) -> void: snaps[0] += 1)
	zl.body_fell.connect(func(at: Vector3, hard: float) -> void: falls.append([at, hard]))
	zl.hit(400.0, w.player.position, "leg", {"part": "shin.L", "dir": Vector3(0, 0, -1)})
	check(snaps[0] == 1, "a leg breaking snaps (%d)" % snaps[0])
	Zombie.ragdolls_enabled = false
	zl.hit(500.0, w.player.position, "head", {"dir": Vector3(0, 0, -1)})
	var t0 := Time.get_ticks_msec()
	while falls.is_empty() and Time.get_ticks_msec() - t0 < 4000: await process_frame
	var ft := (Time.get_ticks_msec() - t0) / 1000.0
	for f in 60: await process_frame
	check(falls.size() == 1, "a clip death lands once (%d thuds, %.2f s after the shot)" % [falls.size(), ft])
	if not falls.is_empty():
		var g: float = w._ground_y((falls[0][0] as Vector3).x, (falls[0][0] as Vector3).z)
		check(not w.audio._hard_floor(falls[0][0]) and absf((falls[0][0] as Vector3).y - g) < 0.2, "on the snow, under the body (%.2f m from the ground)" % [(falls[0][0] as Vector3).y - g])
	# ---- ragdoll death lands once
	Zombie.ragdolls_enabled = true
	var falls2: Array = []
	var zd: Zombie = zs[2]
	zd.body_fell.connect(func(at: Vector3, hard: float) -> void: falls2.append([at, hard]))
	zd.hit(500.0, w.player.position, "head", {"dir": Vector3(0, 0, -1), "point": zd.global_position + Vector3(0, 1.6, 0)})
	t0 = Time.get_ticks_msec()
	while falls2.is_empty() and Time.get_ticks_msec() - t0 < 4000: await process_frame
	ft = (Time.get_ticks_msec() - t0) / 1000.0
	for f in 120: await process_frame
	check(zd._ragdoll != null or InfectedRagdoll.started_total > 0, "(it ragdolled)")
	check(falls2.size() == 1 and ft < 2.0, "a ragdoll lands with one thud, when it lands (%d, %.2f s)" % [falls2.size(), ft])
	# ---- the breath rules (GameAudio reads the body's state; the body held still so nothing else decides):
	# sprinting -> rasp, winded -> wheeze, a chaser close -> laboured breath, not chasing -> silence
	var zu: Zombie = zs[3]
	var zp3: Vector3 = pp + Vector3(0, 0, -20.0); zp3.y = w._ground_y(zp3.x, zp3.z); zu.global_position = zp3
	zu.set_process(false); zu.set_physics_process(false)
	zu.gait_class = Zombie.Gait.RUNNER
	var v3: CreatureVoice = zu.get_node("Voice")
	zu.state = Zombie.State.CHASE; zu.clip = "sprint"; zu._wind_t = 0.0
	for f in 40: await process_frame
	check(v3.breath_id == "rasp" and v3.breath_level >= 1.0 and v3._breath.playing, "a sprinting runner rasps (%s %.2f, playing %s)" % [v3.breath_id, v3.breath_level, v3._breath.playing])
	zu.clip = "chase"; zu._wind_t = 5.0
	for f in 40: await process_frame
	check(v3.breath_id == "rasp_winded" and v3.breath_level > 0.5 and v3._breath.playing, "winded, it wheezes (%s %.2f)" % [v3.breath_id, v3.breath_level])
	zu._wind_t = 0.0
	for f in 10: await process_frame
	check(v3.breath_level == 0.0, "a chaser 20 m off breathes unheard (%.2f)" % v3.breath_level)
	zu.global_position = pp + Vector3(0, 0, -8.0)
	for f in 10: await process_frame
	check(v3.breath_level > 0.2 and v3.breath_level < 0.5, "at 8 m its laboured breath is there, quiet (%.2f)" % v3.breath_level)
	zu.state = Zombie.State.IDLE
	for f in 90: await process_frame
	check(not v3._breath.playing, "and the breath stops when it stops chasing")
	print("RESULT %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
