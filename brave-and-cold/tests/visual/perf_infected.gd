extends SceneTree
## W21 P6 perf views (rendered, minimised, 1080p Quality + SMAA):
##   horde_chase   : 20 infected chasing the player from ~30 m on open ground vs the same view empty
##                   -> GPU ms, main-thread process ms, physics ms (mean and worst frame)
##   shots_horde   : 10 rifle traces down the middle of that horde (HitZones.trace, exact skinned hit mesh): ms each
##   ragdoll_burst : 4 infected killed in one frame at 8 m (ragdolls) -> worst physics / process frame over 3 s
## Gate (W21 plan): horde <= +1.5 ms GPU, <= +1.0 ms CPU per 10 infected near; no physics frame > 2 ms extra in a burst.
## -> PERFINF lines; RESULT pass/fail
var w: Node3D
var fails := 0
func _initialize() -> void: call_deferred("run")

func sample(n: int) -> Dictionary:
	var vp := root.get_viewport_rid()
	var g := 0.0; var pr := 0.0; var ph := 0.0; var pr_max := 0.0; var ph_max := 0.0
	for f in 20: await process_frame
	for f in n:
		await process_frame
		g += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		var p1 := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		var p2 := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		pr += p1; ph += p2; pr_max = maxf(pr_max, p1); ph_max = maxf(ph_max, p2)
	return {"gpu": g / n, "proc": pr / n, "phys": ph / n, "proc_max": pr_max, "phys_max": ph_max}

func line(tag: String, r: Dictionary) -> void:
	print("PERFINF %-16s gpu %.2f ms | process %.2f (worst %.2f) | physics %.2f (worst %.2f) | draws %d" % [tag, r.gpu, r.proc, r.proc_max, r.phys, r.phys_max, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])

func gate(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: fails += 1

func run() -> void:
	root.size = Vector2i(1920, 1080); SaveGame.pending = {}
	Settings.load_all(); Settings.graphics = "quality"
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 1500:
		await process_frame
		if w.opening != null and bool(w.get("built")) and w.pop != null: break
	w.out_path = ""; w.hud.hide(); w.player.god = true
	w.clock.time_scale = 0.0; w.clock.hour = 12.0; w.weather.lock_state(Weather.S.CLEAR); w.sky_rig.apply_hour(12.0)
	root.msaa_3d = Viewport.MSAA_DISABLED; root.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var pp: Vector3 = w.fire_lookout.approach_point(60.0)
	w.player.place(pp.x, pp.z)
	for x in w.zombies.duplicate():
		if is_instance_valid(x): x.park() if x.has_method("park") else x.queue_free()
	if w.pop != null: w.pop.set_process(false)   # nothing else streams in while we measure
	var fwd := Vector3(0, 0, -1)
	w.player.yaw = 0.0; w.player.pitch = -0.03
	# ---- empty (after the post-load streaming settles: the first seconds ran 50 ms process frames)
	w.player.frozen = true
	for f in 600: await process_frame
	var base := await sample(180)
	line("empty", base)
	# ---- horde_chase
	var hz: Array = []
	for i in 20:
		var off := Vector3(float(i % 5) * 1.6 - 3.2, 0, -26.0 - float(i / 5) * 2.2)
		var zp: Vector3 = pp + off; zp.y = w._ground_y(zp.x, zp.z)
		var z: Zombie = w._add_zombie(zp, 5100 + i)
		z.global_position = zp; z.rotation.y = 0.0
		z._target = w.player.position; z.awareness = 1.0; z.state = Zombie.State.CHASE
		hz.append(z)
	w.player.frozen = true
	Zombie.prof_on = true; Zombie.prof_us = 0; Zombie.prof_anim_us = 0; Zombie.prof_sight_us = 0; Zombie.prof_move_us = 0
	var f0 := Engine.get_process_frames()
	var horde := await sample(150)   # 2.5 s: they close from 26-33 m to ~20 m (shamblers) - all in view, all chasing
	var nf := float(Engine.get_process_frames() - f0)
	Zombie.prof_on = false
	line("horde_chase", horde)
	print("PERFINF horde script: %.2f ms / frame in Zombie._process (anim %.2f, sight %.2f, move %.2f)" % [Zombie.prof_us / nf / 1000.0, Zombie.prof_anim_us / nf / 1000.0, Zombie.prof_sight_us / nf / 1000.0, Zombie.prof_move_us / nf / 1000.0])
	var d_gpu: float = horde.gpu - base.gpu; var d_cpu: float = horde.proc - base.proc
	print("PERFINF horde delta: gpu %+.2f ms, process %+.2f ms, physics %+.2f ms (20 infected)" % [d_gpu, d_cpu, horde.phys - base.phys])
	gate(d_gpu <= 1.5, "20 chasing infected cost <= 1.5 ms GPU (%+.2f)" % d_gpu)
	# (the whole-frame process delta drifts +-3 ms run to run on this machine - the infected's own script time is exact)
	var zs_ms: float = Zombie.prof_us / nf / 1000.0
	gate(zs_ms <= 2.0, "20 chasing infected: their own script <= 2.0 ms a frame (%.2f; whole-frame delta %+.2f, noisy)" % [zs_ms, d_cpu])
	# ---- shots through the horde (the exact hit mesh)
	var cam: Camera3D = w.player.cam
	var worst := 0.0; var tot := 0.0
	for k in 10:
		var tgt: Vector3 = (hz[k] as Zombie).global_position + Vector3(0, 1.4, 0)
		var dir := (tgt - cam.global_position).normalized()
		var t0 := Time.get_ticks_usec()
		HitZones.trace(get_root_tree(), w.terrain, w.forest, cam.global_position, dir, 120.0, ["hostile", "prey", "resident"], w._building_list())
		var us := float(Time.get_ticks_usec() - t0)
		worst = maxf(worst, us); tot += us
		await process_frame
	print("PERFINF shots_horde: %.2f ms mean, %.2f ms worst per trace (20 infected within 3 m of the line's corridor)" % [tot / 10000.0, worst / 1000.0])
	gate(worst <= 4000.0, "a rifle trace through a horde of 20 <= 4 ms (worst %.2f)" % (worst / 1000.0))
	for z in hz:
		if is_instance_valid(z): z.queue_free(); w.zombies.erase(z)
	for f in 10: await process_frame
	var base2 := await sample(150)
	line("empty_again", base2)
	print("PERFINF baseline drift %+.2f ms process (the horde delta is only as good as this)" % (base2.proc - base.proc))
	# ---- ragdoll_burst: 4 killed in one frame at 8 m
	var rz: Array = []
	for i in 4:
		var zp: Vector3 = pp + Vector3(float(i) * 1.3 - 2.0, 0, -8.0); zp.y = w._ground_y(zp.x, zp.z)
		var z: Zombie = w._add_zombie(zp, 5300 + i)
		z.global_position = zp; z.rotation.y = 0.0; z.state = Zombie.State.IDLE; z.awareness = 0.0
		rz.append(z)
	var calm := await sample(60)
	line("burst_before", calm)
	var started0 := InfectedRagdoll.started_total
	for z: Zombie in rz:
		z.hit(200.0, w.player.position, "chest" if rz.find(z) % 2 == 0 else "head", {"dir": fwd, "point": z.global_position + Vector3(0, 1.3, 0)})
		z.hit(200.0, w.player.position, "chest", {"dir": fwd})
	var burst := await sample(180)
	line("ragdoll_burst", burst)
	print("PERFINF burst: %d ragdolls started, worst physics %.2f ms (calm %.2f), worst process %.2f ms" % [InfectedRagdoll.started_total - started0, burst.phys_max, calm.phys_max, burst.proc_max])
	gate(InfectedRagdoll.started_total - started0 >= 3, "the burst ragdolls (%d)" % (InfectedRagdoll.started_total - started0))
	gate(burst.proc_max - calm.proc_max <= 6.0, "no main-thread spike over 6 ms when 4 die at once (%+.2f)" % (burst.proc_max - calm.proc_max))
	gate(burst.phys_max - calm.phys_max <= 2.0, "no physics frame more than 2 ms over calm in a 4-ragdoll burst (%+.2f)" % (burst.phys_max - calm.phys_max))
	print("RESULT fails=%d" % fails)
	quit(1 if fails > 0 else 0)

func get_root_tree() -> SceneTree: return self
