extends SceneTree
## W21 P0 / S2 + S3 spike: a ragdoll's world is one local HeightMapShape3D patch per corpse, sampled from the same
## floor / resolve functions the infected walk on. Here the floor is analytic (bumps + a 12 deg tilt) and a wall runs
## along x = WALL_X. Bodies die 0.4-0.9 m in front of the wall, thrown at it. Pass: nothing ends inside the wall,
## nothing sinks into the floor, nothing escapes its patch, build cost per patch small.
const WALL_X := 0.0
const WALL_T := 0.24
var checks := 0
var failures := 0
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func _initialize() -> void: call_deferred("run")
func floor_h(p: Vector3) -> float: return 0.12 * sin(p.x * 1.7) * cos(p.z * 1.1) + tan(deg_to_rad(12.0)) * p.z * 0.5
## like resolve(x, z, r=PATCH_STEP): a probe within one step of the wall is pushed -> the ramp ends AT the wall face
func blocked(p: Vector3) -> bool: return p.x >= WALL_X - InfectedBody.BLOCK_PROBE_R and p.x <= WALL_X + WALL_T + InfectedBody.BLOCK_PROBE_R
func run() -> void:
	create_timer(120).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	var bodies := []
	var build_us := 0.0
	var clips := ["chase", "shamble", "idle", "attack"]
	for i in 8:
		var z := -6.0 + i * 1.7
		var x := WALL_X - 0.4 - 0.07 * i      # in front of the wall (on its -X side), facing it (+X)
		var m: Node3D = (load("res://assets/infected/v3/infected_v3_%d.glb" % (i % 4)) as PackedScene).instantiate()
		root.add_child(m); m.global_position = Vector3(x, floor_h(Vector3(x, 0, z)), z); m.rotation.y = -PI * 0.5   # -Z faces +X
		var ap: AnimationPlayer = m.find_children("*", "AnimationPlayer", true, false)[0]
		ap.play(clips[i % 4]); ap.seek(0.3 + 0.1 * i, true); ap.pause()
		var sk: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0]
		var t0 := Time.get_ticks_usec()
		var patch := InfectedBody.build_patch(m.global_position, floor_h, blocked)
		build_us += Time.get_ticks_usec() - t0
		root.add_child(patch)
		bodies.append([m, sk, InfectedBody.build_ragdoll(sk), InfectedBody.bone_ids(sk), patch])
	await process_frame
	await physics_frame
	await physics_frame
	# probe the patch itself: does the shape sit where the samples say? (scale / centring / row order)
	var sp := root.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.new(); q.collision_mask = InfectedBody.PATCH_LAYER
	var perr := 0.0
	for pt: Vector3 in [Vector3(-1.0, 0, -6.0), Vector3(-2.1, 0, -5.3), Vector3(-0.5, 0, -4.4), Vector3(-1.7, 0, -7.9), Vector3(-0.6, 0, -3.2)]:
		q.from = pt + Vector3(0, 5, 0); q.to = pt - Vector3(0, 5, 0)
		var hit := sp.intersect_ray(q)
		var e: float = (hit.position.y - floor_h(pt)) if not hit.is_empty() else 99.0
		perr = maxf(perr, absf(e)); print("PATCH probe %s hit=%s err_cm=%.1f" % [pt, not hit.is_empty(), e * 100.0])
	check(perr < 0.02, "patch surface matches the sampled floor within 2 cm (%.1f cm)" % (perr * 100.0))
	for b in bodies:
		for r in InfectedBody.ROWS.size():
			var sg := InfectedBody.segment(b[1], b[3][r], InfectedBody.ROWS[r])
			for e: Vector3 in [sg[0], sg[1]]:
				if e.x + float(sg[2]) > WALL_X + 0.02: print("PATCH start_in_wall %s %s x=%.2f" % [b[0].name, InfectedBody.ROWS[r][0], e.x + float(sg[2])])
	var exempt := 0
	for b in bodies: exempt += int(InfectedBody.start(b[2], b[0], b[1], b[3]).wall_exempt)
	print("PATCH wall_exempt_limbs=%d" % exempt)
	await physics_frame
	for i in bodies.size():
		for pb: PhysicalBone3D in (bodies[i][2] as PhysicalBoneSimulator3D).get_children():
			pb.linear_velocity = Vector3(1.0 + 0.6 * (i % 3), 0, 0)   # stumbling into the wall
			if pb.name == "PB_chest": pb.apply_central_impulse(Vector3(10.0, 0, 0))
	for f in 300:
		await physics_frame
		for b in bodies: InfectedBody.damp_ramp(b[2], f / 60.0)
	var worst_wall := 0.0; var worst_floor := 0.0; var escaped := 0; var max_v := 0.0
	for b in bodies:
		var c: Vector3 = (b[0] as Node3D).global_position
		for pb: PhysicalBone3D in (b[2] as PhysicalBoneSimulator3D).get_children():
			max_v = maxf(max_v, pb.linear_velocity.length())
			var cs: CollisionShape3D = pb.get_child(0); var cap: CapsuleShape3D = cs.shape
			var g: Transform3D = pb.global_transform * cs.transform
			var half: float = cap.height * 0.5 - cap.radius
			for e: Vector3 in [g * Vector3(0, -half, 0), g * Vector3(0, half, 0)]:
				worst_wall = maxf(worst_wall, (e.x + cap.radius) - WALL_X)      # how far the capsule reaches into the wall
				if (e.x + cap.radius) - WALL_X > 0.08: print("PATCH wall %s %s at %s" % [b[0].name, pb.name, e])
				var sink: float = floor_h(e) - (e.y - cap.radius)
				if sink > 0.05: print("PATCH sink %s %s at %s %.1f cm" % [b[0].name, pb.name, e, sink * 100.0])
				worst_floor = maxf(worst_floor, sink)  # sink below the true floor
				if absf(e.x - c.x) > InfectedBody.PATCH_HALF - 0.2 or absf(e.z - c.z) > InfectedBody.PATCH_HALF - 0.2: escaped += 1
	print("PATCH build_ms_avg=%.2f samples=%d wall_reach_cm=%.1f floor_sink_cm=%.1f escaped=%d max_v=%.2f range=%.2f boxes=%d" % [build_us / 1000.0 / bodies.size(), int(pow(InfectedBody.PATCH_HALF * 2.0 / InfectedBody.PATCH_STEP + 1.0, 2.0)), worst_wall * 100.0, worst_floor * 100.0, escaped, max_v, float(bodies[0][4].get_meta("floor_range")), int(bodies[0][4].get_meta("boxes"))])
	# the gap check: at least one body should end up against the wall (box face on the real face, not 10 cm proud)
	var closest := -INF
	for b in bodies:
		for pb: PhysicalBone3D in (b[2] as PhysicalBoneSimulator3D).get_children():
			if pb.collision_mask & InfectedBody.WALL_LAYER == 0: continue
			var cs: CollisionShape3D = pb.get_child(0); var cap: CapsuleShape3D = cs.shape
			var g: Transform3D = pb.global_transform * cs.transform; var half: float = cap.height * 0.5 - cap.radius
			for e: Vector3 in [g * Vector3(0, -half, 0), g * Vector3(0, half, 0)]: closest = maxf(closest, e.x + cap.radius - WALL_X)
	print("PATCH closest_to_wall_cm=%.1f" % (closest * 100.0))
	check(closest > -0.04, "bodies rest against the real wall face (closest %.1f cm)" % (closest * 100.0))
	check(worst_wall < 0.08, "no capsule reaches more than 8 cm into the wall (%.1f cm)" % (worst_wall * 100.0))
	check(worst_floor < 0.05, "no capsule sinks more than 5 cm into the floor (%.1f cm)" % (worst_floor * 100.0))
	check(escaped == 0, "every body stays on its patch (%d ends off)" % escaped)
	check(max_v < 0.3, "settled after 5 s (max %.2f m/s)" % max_v)
	check(build_us / 1000.0 / bodies.size() < 4.0, "patch build under 4 ms")
	print("RESULT %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
