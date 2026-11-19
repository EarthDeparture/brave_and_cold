extends SceneTree
## W21 P3: per-individual locomotion profiles - class shares (78 / 20 / 2 %), speed ranges, reaction delay, runner
## bursts and winding, determinism per seed, and a real chase: the slow ones lag, the runner closes.
var checks := 0
var failures := 0
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func _initialize() -> void: call_deferred("run")
func run() -> void:
	create_timer(300).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(20261119)
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null: break
	w.out_path = ""; w.player.god = true; w.clock.time_scale = 0.0
	var pp: Vector3 = w.fire_lookout.approach_point(40.0)
	for x in w.zombies.duplicate():
		if is_instance_valid(x): x.park() if x.has_method("park") else x.queue_free()
	w.pop.pool.clear()   # force a brand-new zombie (setup path, no activate)
	var z: Zombie = w._add_zombie(pp + Vector3(0, 0, -30), 1)
	check(z.hp_max >= Zombie.HP_MIN and z.hp_max <= Zombie.HP_MAX and absf(z.hp - z.hp_max) < 0.01, "a freshly made infected gets its own body pool too (hp %.0f / %.0f)" % [z.hp, z.hp_max])
	var ref := Zombie.new(); ref._roll_gait(1)
	check(absf(z.chase_top - ref.chase_top) < 0.0001 and absf(z.lean - ref.lean) < 0.0001, "and its own gait / posture profile (seeded by its id)")
	ref.free()
	z.set_process(false)
	var n := [0, 0, 0]; var bad_range := 0; var walk_lo := 9.0; var walk_hi := 0.0; var react_lo := 9.0; var react_hi := 0.0
	var runner_seed := -1
	for sd in 4000:
		z._roll_gait(sd)
		n[z.gait_class] += 1
		var lo: float = [1.4, 2.2, 3.2][z.gait_class]; var hi: float = [2.1, 2.8, 3.6][z.gait_class]
		if z.chase_top < lo or z.chase_top > hi: bad_range += 1
		walk_lo = minf(walk_lo, z.walk_speed); walk_hi = maxf(walk_hi, z.walk_speed)
		react_lo = minf(react_lo, z.react_s); react_hi = maxf(react_hi, z.react_s)
		if z.gait_class == Zombie.Gait.RUNNER and runner_seed < 0: runner_seed = sd
	print("GAIT shares shambler=%d lurcher=%d runner=%d of 4000" % n)
	check(n[2] >= 50 and n[2] <= 130, "runners about 2 %% (%.1f %%)" % (n[2] / 40.0))
	check(n[1] >= 680 and n[1] <= 920, "lurchers about 20 %% (%.1f %%)" % (n[1] / 40.0))
	check(bad_range == 0, "every class speed inside its range")
	check(walk_lo >= 0.55 and walk_hi <= 1.05 and walk_hi - walk_lo > 0.4, "walk speeds spread over 0.55-1.05 (%.2f-%.2f)" % [walk_lo, walk_hi])
	check(react_lo >= 0.2 and react_hi <= 1.5, "reaction delays 0.2-1.5 s")
	z._roll_gait(777); var a := [z.gait_class, z.chase_top, z.walk_speed]; z._roll_gait(778); z._roll_gait(777)
	check(a == [z.gait_class, z.chase_top, z.walk_speed], "the same seed gives the same individual")
	# runner bursts: sprint, wind (25 % slower), sprint again
	z._roll_gait(runner_seed); z.state = Zombie.State.CHASE
	var top: float = z.chase_top; var saw_wind := false; var saw_again := false
	for k in 30 * 30:   # 30 s at 30 Hz
		z._gait_tick(1.0 / 30.0)
		var v: float = z.chase_speed()
		if absf(v - top * 0.75) < 0.001: saw_wind = true
		elif saw_wind and absf(v - top) < 0.001: saw_again = true
	check(saw_wind and saw_again, "a runner sprints in bursts, winds 25 % slower, then bursts again")
	# a runner at full tilt plays the sprint clip (not the chase clip at x1.8); winded, it drops back to the chase clip
	z._roll_gait(runner_seed); z.state = Zombie.State.CHASE; z._wind_t = 0.0
	z.speed_now = z.chase_top; z._gait_speed = -1.0; z._once_t = 0.0
	z._animate_v3(1.0 / 30.0)
	check(z.clip == "sprint" and absf(z.anim.speed_scale - z.chase_top / Zombie.V3_SPEED["sprint"]) < 0.05, "a runner sprints with its own clip (%s x%.2f)" % [z.clip, z.anim.speed_scale])
	z.speed_now = z.chase_top * 0.75; z._animate_v3(1.0 / 30.0)
	check(z.clip == "chase", "winded, it falls back to the chase clip (%s)" % z.clip)
	# reaction: noticing does not move it for react_s
	z.set_process(true); z.state = Zombie.State.IDLE
	z.activate(pp + Vector3(0, 0, -12.0), 4242, 0); z.add_to_group("hostile")
	w.player.place(pp.x, pp.z)
	for f in 10: await process_frame
	var p0 := z.global_position
	z._target = w.player.position; z._set_state(Zombie.State.CHASE); z.awareness = 1.0; z._last_seen_t = 0.0
	var rs: float = z.react_s
	await create_timer(maxf(rs - 0.15, 0.05)).timeout
	var early := Vector2(z.global_position.x - p0.x, z.global_position.z - p0.z).length()
	check(early < 0.15, "it stands for its reaction delay (%.2f s) before setting off (moved %.2f m)" % [rs, early])
	for k in 6:
		await create_timer(0.5).timeout
		print("GAIT t=%.1f state=%d speed=%.2f clip=%s mcache=%.2f cold=%.2f react=%.2f yaw_err=%.2f" % [rs + 0.5 * k, z.state, z.speed_now, z.clip, z._mcache, z._cold_mult(), z._react_t, absf(wrapf(atan2(-(w.player.position.x - z.global_position.x), -(w.player.position.z - z.global_position.z)) - z.rotation.y, -PI, PI))])
	var expect: float = z.chase_speed() * z._mcache * z._cold_mult()
	check(z.speed_now >= expect * 0.85, "then it comes at its own chase speed x the snow (%.2f of %.2f m/s; class %d, top %.2f, snow x%.2f)" % [z.speed_now, expect, z.gait_class, z.chase_top, z._mcache])
	print("RESULT %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
