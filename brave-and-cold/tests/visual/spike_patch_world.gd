extends SceneTree
## W21 P0 / S2 + S3 in the real world: an infected killed beside a cabin wall. The patch samples the zombie's own
## _corpse_floor (terrain + lifts + cabin floor) and a blocked probe built from the same resolve() calls it walks with.
## Reports real build cost and checks the settled body against the actor floor and the cabin's resolve().
var checks := 0
var failures := 0
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func _initialize() -> void: call_deferred("run")
func run() -> void:
	create_timer(240).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(20261119)
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null: break
	w.out_path = ""; w.player.god = true; w.clock.time_scale = 0.0
	var cb: Node3D = w.cabins[0]
	# walk out from the cabin centre along its local +X until resolve() stops pushing: that's the outer wall face
	var c: Vector3 = cb.global_position; var ax: Vector3 = cb.global_basis.x.normalized()
	var face := c
	for k in 200:
		var p := c + ax * (k * 0.05)
		var q: Vector2 = cb.resolve(p.x, p.z, 0.02)
		if q.distance_to(Vector2(p.x, p.z)) > 0.001: face = p
	var zp := face + ax * 0.55
	zp.y = w._ground_y(zp.x, zp.z)
	for x in w.zombies.duplicate():
		if is_instance_valid(x) and x.global_position.distance_to(zp) < 60.0: x.park() if x.has_method("park") else x.queue_free()
	var z = w._add_zombie(zp, 777)
	for f in 20: await process_frame
	z.global_position = zp; z.rotation.y = atan2(ax.x, ax.z)   # faces -Z: turn so -Z points back at the wall (-ax)
	for f in 10: await process_frame
	z.set_process(false); z.set_physics_process(false)
	var near: Array = []
	for c2 in z.cabins:
		if c2.has_method("resolve") and absf(c2.position.x - zp.x) < 12.0 and absf(c2.position.z - zp.z) < 12.0: near.append(c2)
	print("WORLD cabins_total=%d near=%d zombie_cabins=%d" % [w.cabins.size(), near.size(), z.cabins.size()])
	var blocked := func(p: Vector3) -> bool:
		var r := InfectedBody.BLOCK_PROBE_R
		if z.forest != null:
			var qt: Vector2 = z.forest.resolve_trunks(p.x, p.z, r)
			if qt.distance_to(Vector2(p.x, p.z)) > 0.001: return true
		for c2 in near:
			if absf(c2.position.x - p.x) >= 9.0 or absf(c2.position.z - p.z) >= 9.0: continue
			var q2: Vector2 = c2.resolve(p.x, p.z, r)
			if q2.distance_to(Vector2(p.x, p.z)) > 0.001: return true
		return false
	# _corpse_floor walks all ~127 structures per call (61 us); the patch pre-filters them once to the ones in reach
	var nearf: Array = []
	for c3 in z.cabins:
		if absf(c3.position.x - zp.x) < 9.0 + InfectedBody.PATCH_HALF and absf(c3.position.z - zp.z) < 9.0 + InfectedBody.PATCH_HALF: nearf.append(c3)
	print("WORLD floor_structures_near=%d" % nearf.size())
	var floor_fn := func(p: Vector3) -> float:
		var h: float = z.terrain.data.get_height(Vector3(p.x, 0, p.z))
		if is_nan(h): return z.global_position.y
		h = RoadNet.lift(IceField.lift(h, p.x, p.z), p.x, p.z, z.global_position.y)
		for c4 in nearf:
			if absf(c4.position.x - p.x) < 9 and absf(c4.position.z - p.z) < 9:
				var fh: float = c4.floor_at(p.x, p.z, h)
				if not is_nan(fh): return fh
		return h
	var tq := Time.get_ticks_usec(); var mism := 0
	for k in 729:
		var pp := zp + Vector3(k % 27 * 0.2 - 2.6, 0, k / 27 * 0.2 - 2.6)
		if absf(float(floor_fn.call(pp)) - z._corpse_floor(pp)) > 0.001: mism += 1
	print("WORLD fast_floor_mismatch=%d" % mism)
	var tt := [Time.get_ticks_usec()]
	for k in 729: z.terrain.data.get_height(Vector3(zp.x + k % 27 * 0.2, 0, zp.z + k / 27 * 0.2))
	tt.append(Time.get_ticks_usec())
	for k in 729: IceField.lift(0.0, zp.x + k % 27 * 0.2, zp.z + k / 27 * 0.2)
	tt.append(Time.get_ticks_usec())
	for k in 729: RoadNet.lift(0.0, zp.x + k % 27 * 0.2, zp.z + k / 27 * 0.2, z.global_position.y)
	tt.append(Time.get_ticks_usec())
	for k in 729: cb.floor_at(zp.x + k % 27 * 0.2, zp.z + k / 27 * 0.2, 0.0)
	tt.append(Time.get_ticks_usec())
	print("WORLD prof_ms terrain=%.2f ice=%.2f road=%.2f cabin_floor=%.2f" % [(tt[1] - tt[0]) / 1000.0, (tt[2] - tt[1]) / 1000.0, (tt[3] - tt[2]) / 1000.0, (tt[4] - tt[3]) / 1000.0])
	check(mism == 0, "pre-filtered patch floor equals _corpse_floor everywhere on the patch")
	var tf := Time.get_ticks_usec()
	for k in 729: floor_fn.call(zp + Vector3(k % 27 * 0.2, 0, k / 27 * 0.2))
	var tb := Time.get_ticks_usec()
	for k in 729: blocked.call(zp + Vector3(k % 27 * 0.2, 0, k / 27 * 0.2))
	var te := Time.get_ticks_usec()
	print("WORLD floor_729_ms=%.2f blocked_729_ms=%.2f" % [(tb - tf) / 1000.0, (te - tb) / 1000.0])
	var t0 := Time.get_ticks_usec()
	var gr: Array = InfectedBody.world_grids(z, z.global_position)
	var tg := Time.get_ticks_usec()
	var tg2 := Time.get_ticks_usec(); for k in 5: InfectedBody.world_grids(z, z.global_position)
	var grids_avg := (Time.get_ticks_usec() - tg2) / 5000.0
	print("WORLD grids_ms_avg5=%.2f" % grids_avg)
	tg = Time.get_ticks_usec()
	var patch := InfectedBody.build_patch_grid(z.global_position, gr[0], gr[1], gr[2])
	var build_ms := (Time.get_ticks_usec() - tg) / 1000.0
	print("WORLD build_ms=%.2f" % build_ms)
	# the fast grids must equal the per-sample truth
	var n := InfectedBody.patch_n(); var o := InfectedBody.patch_origin(z.global_position)
	var fl_bad := 0; var bl_bad := 0
	for k in n * n:
		var pp := Vector3(o.x + (k % n) * InfectedBody.PATCH_STEP, z.global_position.y, o.y + (k / n) * InfectedBody.PATCH_STEP)
		if absf(float(gr[0][k]) - z._corpse_floor(pp)) > 0.001: fl_bad += 1
		if (gr[1][k] == 1) != bool(blocked.call(pp)): bl_bad += 1
	check(fl_bad == 0, "fast floor grid == _corpse_floor on every sample (%d differ)" % fl_bad)
	check(bl_bad == 0, "fast blocked grid == resolve() probes on every sample (%d differ)" % bl_bad)
	root.add_child(patch)
	print("WORLD grids_ms=%.2f boxes=%d floor_range=%.2f wall_dist=%.2f" % [grids_avg, int(patch.get_meta("boxes")), float(patch.get_meta("floor_range")), Vector2(zp.x - face.x, zp.z - face.z).length()])
	check(int(patch.get_meta("boxes")) >= 1, "the cabin wall became at least one box")
	var sk: Skeleton3D = z._skin
	var ids := InfectedBody.bone_ids(sk)
	var sim := InfectedBody.build_ragdoll(sk)
	await physics_frame; await physics_frame
	var st := InfectedBody.start(sim, z._model, sk, ids)
	await physics_frame
	for pb: PhysicalBone3D in sim.get_children():
		pb.linear_velocity = -ax * 1.4
		if pb.name == "PB_chest": pb.apply_central_impulse(-ax * 12.0)   # shot in the chest, thrown back at the wall
	for f in 300:
		await physics_frame
		InfectedBody.damp_ramp(sim, f / 60.0)
	var in_wall := 0; var sink := 0.0
	for pb: PhysicalBone3D in sim.get_children():
		var cs: CollisionShape3D = pb.get_child(0); var cap: CapsuleShape3D = cs.shape
		var g: Transform3D = pb.global_transform * cs.transform; var half: float = cap.height * 0.5 - cap.radius
		for e: Vector3 in [g * Vector3(0, -half, 0), g.origin, g * Vector3(0, half, 0)]:
			var qq: Vector2 = cb.resolve(e.x, e.z, 0.01)
			if qq.distance_to(Vector2(e.x, e.z)) > 0.001 and pb.collision_mask & InfectedBody.WALL_LAYER != 0: in_wall += 1
			sink = maxf(sink, z._corpse_floor(e) - (e.y - cap.radius))
	print("WORLD lift=%.3f exempt=%d in_wall=%d sink_cm=%.1f max_v=%.2f" % [float(st.lift), int(st.wall_exempt), in_wall, sink * 100.0, InfectedBody.max_speed(sim)])
	# the game splits it over two frames: grids on the kill frame, boxes + ragdoll start on the next
	check(grids_avg < 4.5, "grid sampling under 4.5 ms (%.2f)" % grids_avg)
	check(build_ms < 2.5, "patch build under 2.5 ms (%.2f)" % build_ms)
	check(in_wall == 0, "no wall-colliding body part ends inside the cabin wall (%d)" % in_wall)
	check(sink < 0.06, "nothing sinks into the actor floor (%.1f cm)" % (sink * 100.0))
	print("RESULT %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
