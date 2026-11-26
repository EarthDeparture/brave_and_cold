extends SceneTree
## W21 P2: near deaths are Jolt ragdolls on a local world patch that freeze into a static pose.
var checks := 0
var failures := 0
var w: Node3D
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func _initialize() -> void: call_deferred("run")
func row_mid(z: Zombie, name: String) -> Vector3:
	var ids := InfectedBody.bone_ids(z._skin)
	for i in InfectedBody.ROWS.size():
		if String(InfectedBody.ROWS[i][0]) == name:
			var sg := InfectedBody.segment(z._skin, ids[i], InfectedBody.ROWS[i])
			return (sg[0] + sg[1]) * 0.5
	return Vector3.INF
## lowest capsule surface vs the actor floor, over the frozen skeleton pose (negative = sunk)
func clearance(z: Zombie) -> float:
	var ids := InfectedBody.bone_ids(z._skin); var worst := INF
	for i in InfectedBody.ROWS.size():
		var sg := InfectedBody.segment(z._skin, ids[i], InfectedBody.ROWS[i])
		for p: Vector3 in [sg[0], (sg[0] + sg[1]) * 0.5, sg[1]]:
			worst = minf(worst, (p.y - float(sg[2])) - z._corpse_floor(p))
	return worst
func until_done(z: Zombie, max_s: float) -> float:
	var t0 := Time.get_ticks_msec()
	while z._ragdoll != null and z._ragdoll.phase != "done" and Time.get_ticks_msec() - t0 < int(max_s * 1000.0): await process_frame
	return (Time.get_ticks_msec() - t0) / 1000.0
func spawn(at: Vector3, id: int, yaw: float) -> Zombie:
	var z: Zombie = w._add_zombie(at, id)
	z.global_position = at; z.rotation.y = yaw
	return z
func run() -> void:
	create_timer(400).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(20261119)
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null: break
	w.out_path = ""; w.player.god = true; w.clock.time_scale = 0.0
	w.weather.set_state(0, true); w.weather.locked = true
	var pp: Vector3 = w.fire_lookout.approach_point(40.0)
	w.player.place(pp.x, pp.z)
	for x in w.zombies.duplicate():
		if is_instance_valid(x): x.park() if x.has_method("park") else x.queue_free()
	for f in 5: await process_frame
	# ---- 1. headshot: buckles where it stood
	var zp := pp + Vector3(0, 0, -5.0); zp.y = w._ground_y(zp.x, zp.z)
	var z := spawn(zp, 9001, 0.0)
	for f in 10: await process_frame
	z.set_physics_process(false)
	var start_xz := Vector2(z.global_position.x, z.global_position.z)
	var hc := row_mid(z, "head")
	z.hit(54.0, w.player.position, "head", {"point": hc, "dir": (hc - w.player.cam.global_position).normalized(), "part": "head"})
	check(z.is_dead() and z._ragdoll != null, "a near headshot death ragdolls")
	for f in 3: await process_frame
	check(z._ragdoll != null and z._ragdoll.phase == "sim" and z._ragdoll.sim != null and z._ragdoll.sim.is_simulating_physics(), "simulating by the third frame")
	var took := await until_done(z, 6.0)
	check(z._ragdoll.phase == "done" and took < 4.6, "settled and froze in %.2f s (cap 4 s)" % took)
	await process_frame
	var left := []
	for ch in z._skin.get_children(): left.append("%s:%s:%s" % [ch.name, ch.get_class(), ch.is_queued_for_deletion()])
	var sims := 0
	for ch in z._skin.get_children(): sims += 1 if ch is PhysicalBoneSimulator3D else 0
	check(sims == 0, "no simulator left on the skeleton %s" % str(left))
	check(w.find_children("RagdollPatch", "StaticBody3D", true, false).is_empty(), "the world patch was freed")
	# W25 S15: the corpse then eases most of the way into the dormant lying pose (CORPSE_EASE_S) - measure after it
	var ease_t0 := Time.get_ticks_msec()
	while z._corpse_t >= 0.0 and Time.get_ticks_msec() - ease_t0 < 3000: await process_frame
	check(z._corpse_t < 0.0 and (z.clip == "dormant" or z.clip == "rise_back"), "the corpse eased toward the lying pose (%s)" % z.clip)
	var hh := row_mid(z, "head")
	check(hh.y - z._corpse_floor(hh) < 0.55, "the frozen pose lies on the ground (head %.2f m up)" % (hh.y - z._corpse_floor(hh)))
	# W25 S15: the eased corpse lies like a sleeper - the trunk on the snow (hands may sink in, as a sleeper's do), not
	# in it and not floating over it. (The padded hit capsules dip into the snow under a sleeper too: not the measure.)
	var core_lo := INF; var core_hi := -INF
	for nm in ["pelvis", "chest", "head"]:
		var bi: int = z._skin.find_bone(nm)
		var bp: Vector3 = z._skin.global_transform * z._skin.get_bone_global_pose(bi).origin
		core_lo = minf(core_lo, bp.y - z._corpse_floor(bp)); core_hi = maxf(core_hi, bp.y - z._corpse_floor(bp))
	check(core_lo > Zombie.CORPSE_CORE_H - 0.02 and core_hi < 0.45, "the corpse's trunk lies on the snow (pelvis / chest / head %.2f .. %.2f m up)" % [core_lo, core_hi])
	var pel := row_mid(z, "pelvis")
	check(Vector2(pel.x - z.global_position.x, pel.z - z.global_position.z).length() < 0.35, "the node sits on the body (search / prompts)")
	var moved := Vector2(pel.x, pel.z).distance_to(start_xz)
	check(moved < 1.2, "a headshot buckles where it stood (pelvis moved %.2f m)" % moved)
	# frames later the pose holds (nothing re-animates a frozen corpse)
	for f in 30: await process_frame
	check(row_mid(z, "head").distance_to(hh) < 0.01, "the frozen pose holds")
	# ---- 2. running chaser shot in the chest: pitches forward
	var zp2 := pp + Vector3(4.0, 0, -6.0); zp2.y = w._ground_y(zp2.x, zp2.z)
	var z2 := spawn(zp2, 9002, PI)   # faces +Z (toward the player side)
	for f in 10: await process_frame
	z2.set_physics_process(false)
	z2.speed_now = 2.2
	var fwd2 := -z2.global_basis.z.normalized()
	var s2 := row_mid(z2, "pelvis")
	z2.hit(125.0, w.player.position, "chest", {}); z2.hit(125.0, w.player.position, "chest", {"dir": fwd2 * -1.0, "point": row_mid(z2, "chest"), "part": "chest"})
	check(z2.is_dead() and z2._ragdoll != null, "body-shot death ragdolls too")
	var last_pb := {}
	var tq := Time.get_ticks_msec()
	while z2._ragdoll != null and z2._ragdoll.phase != "done" and Time.get_ticks_msec() - tq < 6000:
		if z2._ragdoll.sim != null and z2._ragdoll.phase == "sim":
			for pb: PhysicalBone3D in z2._ragdoll.sim.get_children(): last_pb[String(pb.name)] = pb.global_position
		await process_frame
	print("RAGDOLL z2 t=%.2f calm=%.2f" % [z2._ragdoll.t, z2._ragdoll.calm])
	var ids2 := InfectedBody.bone_ids(z2._skin)
	for i in InfectedBody.ROWS.size():
		var sg := InfectedBody.segment(z2._skin, ids2[i], InfectedBody.ROWS[i])
		var nm := InfectedBody.pb_name(String(InfectedBody.ROWS[i][0]))
		var mid: Vector3 = (sg[0] + sg[1]) * 0.5
		var lowp: float = minf(sg[0].y, sg[1].y) - float(sg[2]) - z2._corpse_floor(mid)
		print("RAGDOLL z2 %s frozen_vs_body=%.3f clear=%.3f" % [nm, mid.distance_to(last_pb.get(nm, Vector3.INF)), lowp])
	var e2 := row_mid(z2, "pelvis")
	var fall := (e2 - s2).dot(fwd2)
	check(fall > 0.25, "a running chaser pitches forward on its momentum (%.2f m)" % fall)
	check(clearance(z2) > -0.05, "no sink (%.1f cm)" % (clearance(z2) * 100.0))
	# ---- 2b. five more runners at different speeds / headings: the worst sink and how far they travel
	var worst_sink := INF; var worst_at := ""
	var nrun := 5
	for ua: String in OS.get_cmdline_user_args():
		if ua.begins_with("runners="): nrun = int(ua.substr(8))
	for k in nrun:
		var pk := pp + Vector3(-5.0 + (k % 5) * 2.5, 0, -10.0 - (k / 5) * 3.0); pk.y = w._ground_y(pk.x, pk.z)
		var zk := spawn(pk, 9300 + k, k * 1.3)
		for f in 8: await process_frame
		zk.set_physics_process(false); zk.speed_now = 1.4 + 0.45 * (k % 5)
		zk.hit(125.0, w.player.position, "chest", {}); zk.hit(125.0, w.player.position, ["chest", "belly", "head", "leg", "neck"][k % 5], {"dir": zk.global_basis.z, "part": ["chest", "spine1", "head", "thigh.L", "neck"][k % 5]})
		await until_done(zk, 6.0)
		if not zk.is_dead():
			print("RAGDOLL runner %d was knocked down, not killed (leg): it is getting up - no corpse to measure" % k)
			continue
		var ck := clearance(zk)
		if ck < -0.05:
			if zk._ragdoll != null: print("RAGDOLL sink runner %d t=%.2f calm=%.2f centre=%s node=%s grid_floor_range=%.2f" % [k, zk._ragdoll.t, zk._ragdoll.calm, zk._ragdoll.centre, zk.global_position, zk._ragdoll.patch_range()])
			else: print("RAGDOLL sink runner %d (authored death, no ragdoll) node=%s" % [k, zk.global_position])
			var idk := InfectedBody.bone_ids(zk._skin)
			for i in InfectedBody.ROWS.size():
				var sg := InfectedBody.segment(zk._skin, idk[i], InfectedBody.ROWS[i])
				for pq: Vector3 in [sg[0], sg[1]]:
					var cl2: float = (pq.y - float(sg[2])) - zk._corpse_floor(pq)
					if cl2 < -0.05: print("RAGDOLL   %s at %s clear=%.2f floor=%.2f terrain=%.2f" % [InfectedBody.ROWS[i][0], pq, cl2, zk._corpse_floor(pq), w.terrain.data.get_height(pq)])
		if ck < worst_sink: worst_sink = ck; worst_at = "runner %d" % k
	check(worst_sink > -0.05, "five runners: none sinks (worst %.1f cm, %s)" % [worst_sink * 100.0, worst_at])
	# ---- 3. inside a cabin, thrown at a wall: stays inside, on the floor
	var cb: Node3D = w.cabins[0]
	var c: Vector3 = cb.global_position; var ax: Vector3 = cb.global_basis.x.normalized()
	var inside := c
	for k in 80:   # walk from the centre toward +X until just before the first wall
		var p := c + ax * (k * 0.05)
		var q: Vector2 = cb.resolve(p.x, p.z, 0.35)
		if q.distance_to(Vector2(p.x, p.z)) > 0.001: break
		inside = p
	inside.y = cb.floor_at(inside.x, inside.z, w._ground_y(inside.x, inside.z))
	w.player.place(c.x - ax.x * 1.0, c.z - ax.z * 1.0)
	var z3 := spawn(inside, 9003, atan2(-ax.x, -ax.z) + PI)   # back to the wall
	for f in 10: await process_frame
	z3.set_physics_process(false); z3.global_position = inside
	z3.hit(125.0, w.player.position, "chest", {}); z3.hit(125.0, w.player.position, "chest", {"dir": ax, "point": row_mid(z3, "chest"), "part": "chest"})
	var r3 := z3._ragdoll
	if r3 != null: await until_done(z3, 6.0)
	var bad3 := 0
	var ids := InfectedBody.bone_ids(z3._skin)
	for i in InfectedBody.ROWS.size():
		var sg := InfectedBody.segment(z3._skin, ids[i], InfectedBody.ROWS[i])
		for p: Vector3 in [sg[0], sg[1]]:
			var q: Vector2 = cb.resolve(p.x, p.z, 0.0)
			if q.distance_to(Vector2(p.x, p.z)) > 0.002: bad3 += 1
	check(r3 != null, "a death inside the cabin ragdolls (floor is flat, not stairs)")
	check(bad3 <= 2, "the body ends against, not through, the cabin wall (%d capsule ends in a wall)" % bad3)
	check(clearance(z3) > -0.05, "on the cabin floor, not through it (%.1f cm)" % (clearance(z3) * 100.0))
	# ---- 4. eligibility: far, or on the lookout -> authored clip
	var zf := spawn(pp + Vector3(0, 0, -45.0), 9004, 0.0)
	for f in 5: await process_frame
	zf.set_physics_process(false)
	zf.hit(54.0, w.player.position, "head", {})
	check(zf.is_dead() and zf._ragdoll == null, "beyond 30 m the authored death clip plays")
	# ---- 5. budget: six die at once, never more than 4 simulate
	w.player.place(pp.x, pp.z)
	var many: Array = []
	for i in 6:
		var p6 := pp + Vector3(-6.0 + i * 2.2, 0, -8.0); p6.y = w._ground_y(p6.x, p6.z)
		many.append(spawn(p6, 9100 + i, 0.0))
	for f in 10: await process_frame
	for m in many: m.set_physics_process(false)
	for m in many: m.hit(54.0, w.player.position, "head", {})
	var peak := 0
	var t0 := Time.get_ticks_msec(); var phys_worst := 0.0
	while Time.get_ticks_msec() - t0 < 6000:
		await process_frame
		peak = maxi(peak, InfectedRagdoll.active.size())
		phys_worst = maxf(phys_worst, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	check(peak <= InfectedRagdoll.MAX_ACTIVE, "never more than %d simulating (peak %d)" % [InfectedRagdoll.MAX_ACTIVE, peak])
	var all_done := true
	for m in many: all_done = all_done and (m._ragdoll == null or m._ragdoll.phase == "done")
	check(all_done, "all six froze")
	print("RAGDOLL physics_frame_worst_ms=%.2f (headless, includes the world)" % phys_worst)
	# ---- 6. leak: 25 deaths and reuses of one pooled body
	var n0 := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var zl := spawn(zp, 9200, 0.0)
	for k in 25:
		zl.activate(zp, 9200 + k, 0); zl.add_to_group("hostile"); zl.set_physics_process(false)
		await process_frame
		zl.hit(54.0, w.player.position, "head", {})
		for f in (3 if k % 2 == 0 else 40): await process_frame   # half cancelled mid-sim by reuse, half frozen
	await until_done(zl, 6.0)
	for f in 5: await process_frame
	var n1 := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	check(n1 - n0 < 40.0, "25 deaths / reuses leak no nodes (%+d)" % int(n1 - n0))
	check(InfectedRagdoll.active.size() == 0, "nothing left simulating")
	print("RAGDOLL started=%d fallback=%d rescued=%d" % [InfectedRagdoll.started_total, InfectedRagdoll.fallback_total, InfectedRagdoll.rescued_total])
	check(InfectedRagdoll.rescued_total <= 2, "under-floor rescues stay rare (%d)" % InfectedRagdoll.rescued_total)
	print("RESULT %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
