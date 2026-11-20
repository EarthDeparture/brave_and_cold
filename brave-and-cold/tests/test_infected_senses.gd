extends SceneTree
## W22 senses and spawning:
##  - weather on their eyes (a whiteout ~13 m) and wind burying sound (blizzard: a footstep carries < half as far)
##  - hearing places a sound roughly (error ~15 % of the distance, a repeat narrows it), the edge of a sound's reach
##    is only sometimes noticed
##  - a chase pulls the idle ones round it along (15 m, not through walls) - they come to look, they do not chase
##  - no infected (or far proxy) starts inside a building; one that drifted in is walked out
var checks := 0
var failures := 0
var w: Node3D
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func _initialize() -> void: call_deferred("run")

func still(z: Zombie, at: Vector3, face: Vector3) -> void:
	z.set_process(false); z.set_physics_process(false)
	z.global_position = at
	z.rotation.y = atan2(-(face.x - at.x), -(face.z - at.z))
	z.state = Zombie.State.IDLE; z.awareness = 0.0; z.suspicious = false; z.feeding = false
	z._heard_t = -99.0; z._target = at

func run() -> void:
	create_timer(300).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(31)
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null: break
	w.out_path = ""; w.player.god = true; w.clock.time_scale = 0.0; w.clock.hour = 12.0
	w.weather.set_state(0, true); w.weather.locked = true
	# ---- spawning: nothing inside a building (the quiet opening holds the map empty: scatter the full population)
	if w.pop.count_virtual() < 100: w._populate(700, Vector2(w.player.position.x, w.player.position.z))
	var inside := 0; var total := 0
	for k in w.pop.cells:
		for v: Vector3 in (w.pop.cells[k] as PackedVector3Array):
			total += 1
			if bool(w.pop.blocked_at.call(v.x, v.z)): inside += 1
	check(total > 100 and inside == 0, "no virtual infected inside a building footprint (%d of %d)" % [inside, total])
	# ---- the unseen drift: they move (slowly, coherently), the count holds, none walks into a building
	var n0: int = w.pop.count_virtual()
	var sample0 := {}
	var ring := 0
	var pw: Vector3 = w.player.position
	for k in w.pop.cells:
		for v: Vector3 in (w.pop.cells[k] as PackedVector3Array):
			sample0[Vector2i(int(v.x * 10), int(v.z * 10))] = true
			var dv := Vector2(v.x - pw.x, v.z - pw.z).length()
			if dv > Population.SPAWN_R + 10.0 and dv < Population.WANDER_R: ring += 1
	var t_us := 0
	for it in 20:
		var t0 := Time.get_ticks_usec()
		w.pop._wander_step(3.0)
		t_us = maxi(t_us, Time.get_ticks_usec() - t0)
	var still_n := 0; var inside2 := 0
	for k in w.pop.cells:
		for v: Vector3 in (w.pop.cells[k] as PackedVector3Array):
			if sample0.has(Vector2i(int(v.x * 10), int(v.z * 10))): still_n += 1
			if bool(w.pop.blocked_at.call(v.x, v.z)): inside2 += 1
	print("SENSES wander: %d moves, %d of %d unmoved after 60 s, worst step %.2f ms" % [w.pop.wandered_total, still_n, n0, t_us / 1000.0])
	check(w.pop.count_virtual() == n0, "the drift keeps every one (%d -> %d)" % [n0, w.pop.count_virtual()])
	check(n0 - still_n >= ring * 0.8 and inside2 == 0, "those 95-700 m off drift (%d moved, %d in that ring), none into a building (%d)" % [n0 - still_n, ring, inside2])
	check(t_us < 2500, "one drift step costs < 2.5 ms (%.2f)" % (t_us / 1000.0))
	var cb: Node3D = w.cabins[1]
	var c0: Vector3 = cb.global_position
	var out: Vector3 = w.pop._unblock(c0)
	check(bool(w.pop.blocked_at.call(c0.x, c0.z)) and not bool(w.pop.blocked_at.call(out.x, out.z)) and out.distance_to(c0) <= 12.5, "one drifted into a cabin is walked out (%.1f m)" % Vector2(out.x - c0.x, out.z - c0.z).length())
	# ---- set up
	var pp: Vector3 = w.fire_lookout.approach_point(40.0)
	w.player.place(pp.x, pp.z)
	for x in w.zombies.duplicate():
		if is_instance_valid(x): x.park() if x.has_method("park") else x.queue_free()
	w.pop.enabled = false
	var zs: Array = []
	for i in 5:
		var zp: Vector3 = pp + Vector3(0, 0, -10.0); zp.y = w._ground_y(zp.x, zp.z)
		zs.append(w._add_zombie(zp, 6600 + i))
	for f in 10: await process_frame
	w.player.place(pp.x, pp.z)
	for f in 3: await process_frame
	var eye: Vector3 = w.player.position
	print("SENSES player at %s (asked %s)" % [eye, pp])
	pp = Vector3(eye.x, pp.y, eye.z)
	var za: Zombie = zs[0]
	# ---- weather on sight
	var at15: Vector3 = pp + Vector3(0, 0, -15.0); at15.y = w._ground_y(at15.x, at15.z)
	still(za, at15, eye)
	Zombie.sight_vis = 1.0; Zombie.player_lit = false
	var k_clear := za._sight_k()
	Zombie.sight_vis = 0.45
	var k_white := za._sight_k()
	var at6: Vector3 = pp + Vector3(0, 0, -6.0); at6.y = w._ground_y(at6.x, at6.z)
	still(za, at6, eye)
	var k_white6 := za._sight_k()
	Zombie.sight_vis = 1.0
	check(k_clear > 0.0 and k_white == 0.0 and k_white6 > 0.0, "a whiteout shortens their eyes: 15 m seen in the clear (%.2f), not in a whiteout (%.2f); 6 m still is (%.2f)" % [k_clear, k_white, k_white6])
	# ---- wind on hearing (a walking step, 8 m) at 6 m
	still(za, at6, pp + Vector3(0, 0, -20))   # facing away: hearing only
	w.noise_bus.wind_mask = 0.0
	w.noise_bus.emit_noise(eye, NoiseBus.RADIUS_WALK, w.player)
	var heard_calm := za.state == Zombie.State.INVESTIGATE
	still(za, at6, pp + Vector3(0, 0, -20))
	w.noise_bus.wind_mask = 0.55
	w.noise_bus.emit_noise(eye, NoiseBus.RADIUS_WALK, w.player)
	var heard_storm := za.state == Zombie.State.INVESTIGATE
	still(za, pp + Vector3(0, 0, -40), eye)
	w.noise_bus.emit_noise(eye, NoiseBus.RADIUS_GUNSHOT, w.player)
	var heard_shot := za.state != Zombie.State.IDLE
	w.noise_bus.wind_mask = 0.0
	check(heard_calm and not heard_storm, "a footstep 6 m off is heard in still air (%s), not under a blizzard's wind (%s)" % [heard_calm, heard_storm])
	check(heard_shot, "a gunshot still carries 40 m in the storm")
	# ---- hearing places a sound roughly
	var at30: Vector3 = pp + Vector3(0, 0, -30.0); at30.y = w._ground_y(at30.x, at30.z)
	var errs := 0.0; var n := 0
	for t in 60:
		still(za, at30, pp + Vector3(0, 0, -60))
		za.on_noise(eye, 45.0, w.player)
		if za.state == Zombie.State.INVESTIGATE: errs += Vector2(za._target.x - eye.x, za._target.z - eye.z).length(); n += 1
	var e30 := errs / maxf(n, 1)
	errs = 0.0; n = 0
	for t in 60:
		still(za, at6, pp + Vector3(0, 0, -60))
		za.on_noise(eye, 45.0, w.player)
		if za.state == Zombie.State.INVESTIGATE: errs += Vector2(za._target.x - eye.x, za._target.z - eye.z).length(); n += 1
	var e6 := errs / maxf(n, 1)
	check(e30 > 1.5 and e30 < 4.5 and e6 < 1.0, "a sound is placed roughly: %.1f m off from 30 m, %.2f m from 6 m" % [e30, e6])
	still(za, at30, pp + Vector3(0, 0, -60))
	za.on_noise(eye, 45.0, w.player)
	var first := Vector2(za._target.x - eye.x, za._target.z - eye.z).length()
	var second := 0.0
	for t in 20:
		za.on_noise(eye, 45.0, w.player)
		second += Vector2(za._target.x - eye.x, za._target.z - eye.z).length() / 20.0
	check(second < e30 * 0.6, "a repeated sound narrows the guess (%.1f m vs %.1f m)" % [second, e30])
	var noticed := 0
	var at_edge: Vector3 = pp + Vector3(0, 0, -17.0); at_edge.y = w._ground_y(at_edge.x, at_edge.z)
	for t in 80:
		still(za, at_edge, pp + Vector3(0, 0, -60))
		za.on_noise(eye, 18.0, w.player)
		if za.state == Zombie.State.INVESTIGATE: noticed += 1
	check(noticed > 20 and noticed < 70, "at the edge of a run's reach it is only sometimes noticed (%d / 80)" % noticed)
	# ---- the herd: one spots you and goes, the idle ones round it come to look
	var zb: Zombie = zs[1]; var zc: Zombie = zs[2]; var zd: Zombie = zs[3]
	still(za, at15, eye)
	still(zb, at15 + Vector3(8.0, 0, -4.0), pp + Vector3(0, 0, -60))
	still(zc, at15 + Vector3(-26.0, 0, -8.0), pp + Vector3(0, 0, -60))
	still(zd, c0, c0 + Vector3(0, 0, -5))   # inside a cabin
	za._target = eye; za._rouse_t = -99.0
	za._rouse_near()
	var bt := Vector2(zb._target.x - eye.x, zb._target.z - eye.z).length()
	check(zb.state == Zombie.State.INVESTIGATE and bt < 4.0, "one turning to chase pulls a near idle one along (%s, it looks %.1f m from you)" % [Zombie.State.keys()[zb.state], bt])
	check(zb.state != Zombie.State.CHASE, "it comes to look, it does not know where you are")
	check(zc.state == Zombie.State.IDLE, "one 27 m off is not pulled in")
	check(zd.state == Zombie.State.IDLE, "one behind a cabin's walls is not pulled in")
	za._rouse_near()
	check(za.roused_n == 0, "and it does not keep calling (once per 8 s)")
	# ================= W22b
	var fz: Node3D = w.forest
	# ---- open snow at noon: seen out to ~25 m (no trunks between), not at 29 m
	var clear_dir := Vector3.ZERO
	for i in 24:
		var dv := Vector3(cos(TAU * i / 24.0), 0, sin(TAU * i / 24.0))
		var far: Vector3 = eye + dv * 30.0
		if fz == null or int(fz.trunks_on_segment(eye.x, eye.z, far.x, far.z)) == 0: clear_dir = dv; break
	var p24: Vector3 = eye + clear_dir * 24.0; p24.y = w._ground_y(p24.x, p24.z)
	var p29: Vector3 = eye + clear_dir * 29.0; p29.y = w._ground_y(p29.x, p29.z)
	still(za, p24, eye); var k24 := za._sight_k()
	still(za, p29, eye); var k29 := za._sight_k()
	check(clear_dir != Vector3.ZERO and k24 > 0.0 and k29 == 0.0, "open snow at noon: seen at 24 m (%.2f), not at 29 m (%.2f)" % [k24, k29])
	# ---- up is hard to see
	var p5: Vector3 = eye + clear_dir * 5.0; p5.y = w._ground_y(p5.x, p5.z)
	var p18: Vector3 = eye + clear_dir * 18.0; p18.y = w._ground_y(p18.x, p18.z)
	still(za, p18, eye); var flat18 := za._sight_k()
	var py0: float = w.player.position.y
	w.player.position.y = py0 + 8.0
	still(za, p5, w.player.position); var up5 := za._sight_k()
	still(za, p18, w.player.position); var up18 := za._sight_k()
	w.player.position.y = py0
	check(up5 == 0.0 and up18 > 0.0 and up18 < flat18, "8 m up: unseen from 5 m below (%.2f), seen less from 18 m (%.2f vs %.2f on the level)" % [up5, up18, flat18])
	# ---- wind carries sound downwind
	var tsave = w.noise_bus.terrain
	w.noise_bus.terrain = null
	var pdn: Vector3 = eye + Vector3(34, 0, 0); pdn.y = w._ground_y(pdn.x, pdn.z)
	var pup: Vector3 = eye + Vector3(-34, 0, 0); pup.y = w._ground_y(pup.x, pup.z)
	still(za, pdn, pdn + Vector3(10, 0, 0)); still(zb, pup, pup + Vector3(-10, 0, 0))
	w.noise_bus.wind_mask = 0.0; w.noise_bus.wind_dir = Vector2(1, 0); w.noise_bus.wind_k = 0.3
	w.noise_bus.emit_noise(eye, 45.0, w.player)
	var down_heard := za.state == Zombie.State.INVESTIGATE; var up_heard := zb.state == Zombie.State.INVESTIGATE
	w.noise_bus.wind_k = 0.0
	check(down_heard and not up_heard, "an axe blow carries 34 m downwind (%s), not upwind (%s)" % [down_heard, up_heard])
	w.noise_bus.terrain = tsave
	# ---- a ridge between shades a loud sound
	var lk: Vector3 = w.fire_lookout.global_position
	var lg: float = w._ground_y(lk.x, lk.z)
	var pa := Vector3.INF; var pb2 := Vector3.INF
	for i in 36:
		var dv := Vector3(cos(TAU * i / 36.0), 0, sin(TAU * i / 36.0))
		var a3: Vector3 = lk + dv * 55.0; a3.y = w._ground_y(a3.x, a3.z) + 1.7
		var b3: Vector3 = lk - dv * 55.0; b3.y = w._ground_y(b3.x, b3.z)
		if w.noise_bus.terrain_blocks(a3, b3 + Vector3(0, 1.6, 0)): pa = a3; pb2 = b3; break
	check(pa != Vector3.INF, "found a line across the lookout hill that the hill blocks (top %.0f m)" % lg)
	if pa != Vector3.INF:
		still(za, pb2, pb2 + (pb2 - pa))
		w.noise_bus.wind_k = 0.0; w.noise_bus.wind_mask = 0.0
		w.noise_bus.emit_noise(pa, 150.0, null)   # 110 m < 150, shaded 82 m: not heard
		var over_hill := za.state != Zombie.State.IDLE
		var t2 = w.noise_bus.terrain; w.noise_bus.terrain = null
		still(za, pb2, pb2 + (pb2 - pa))
		w.noise_bus.emit_noise(pa, 150.0, null)
		var flat := za.state != Zombie.State.IDLE
		w.noise_bus.terrain = t2
		check(flat and not over_hill, "a gunshot 110 m off over the hill is shaded (%s), the same with no hill is heard (%s)" % [over_hill, flat])
	# ---- the stir passes through a crowd in a wave
	var far_eye: Vector3 = eye + clear_dir * -45.0
	var o: Vector3 = eye + clear_dir * 60.0
	var side := Vector3(-clear_dir.z, 0, clear_dir.x)
	var q0 := o; var q1: Vector3 = o + side * 12.0; var q2: Vector3 = o + side * 20.0 + clear_dir * 4.0
	for q in [q0, q1, q2]: q.y = w._ground_y(q.x, q.z)
	q0.y = w._ground_y(q0.x, q0.z); q1.y = w._ground_y(q1.x, q1.z); q2.y = w._ground_y(q2.x, q2.z)
	still(za, q0, o + clear_dir * 20.0); still(zb, q1, o + clear_dir * 20.0); still(zc, q2, o + clear_dir * 20.0)
	za._target = o + clear_dir * 30.0; za._rouse_t = -99.0; zb._rouse_t = -99.0
	za._rouse_near()
	var c_now := zc.state
	print("SENSES relay: za roused %d, zb state %s relay_t %.2f hops %d, zb-zc %.1f m" % [za.roused_n, Zombie.State.keys()[zb.state], zb._relay_t, zb._relay_hops, zb.global_position.distance_to(zc.global_position)])
	zb.set_process(true)
	await create_timer(2.4).timeout
	zb.set_process(false)
	print("SENSES relay after: zb state %s relay_t %.2f roused %d, zb-zc %.1f m" % [Zombie.State.keys()[zb.state], zb._relay_t, zb.roused_n, zb.global_position.distance_to(zc.global_position)])
	check(zb.state == Zombie.State.INVESTIGATE and c_now == Zombie.State.IDLE and zc.state == Zombie.State.INVESTIGATE and zc._relay_hops == 2, "the stir passes on: 12 m pulled at once, 20 m (9 m from it) a beat later (%s, then %s, hops %d)" % [Zombie.State.keys()[c_now], Zombie.State.keys()[zc.state], zc._relay_hops])
	# ---- the unseen drift gathers on roads / at buildings
	var pp2: Vector3 = w.player.position
	var md := func() -> float:
		var tot2 := 0.0; var n2 := 0
		for k in w.pop.cells:
			for v: Vector3 in (w.pop.cells[k] as PackedVector3Array):
				var dv2 := Vector2(v.x - pp2.x, v.z - pp2.z).length()
				if dv2 < 120.0 or dv2 > 650.0: continue
				tot2 += (w.pop._attract_at(v.x, v.z) as Vector3).z; n2 += 1
		return tot2 / maxf(n2, 1)
	w.pop.enabled = false
	var m0: float = md.call()
	for it in 400: w.pop._wander_step(3.0)
	var m1: float = md.call()
	check(m1 < m0 * 0.8, "over ~20 min the unseen gather toward roads / buildings (mean %.0f m -> %.0f m)" % [m0, m1])
	print("RESULT %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
