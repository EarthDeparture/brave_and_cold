extends SceneTree
## W21 P0 / S1 + S4 spike: Jolt ragdoll on the v3 infected rig. Flat ground and a 25 deg slope; N bodies dropped from
## a chase pose with a bullet impulse. Reports settle time, worst penetration, max speed (explosion check), build ms and
## physics cost per ragdoll; with "shots" it saves stills of the settled poses (skin stretch check).
var bodies: Array = []   # [model, skeleton, sim, ids]
func _initialize() -> void: call_deferred("run")
func ground(pos: Vector3, rot_x: float, size: Vector3) -> void:
	var sb := StaticBody3D.new(); sb.collision_layer = 1 << 3; root.add_child(sb)
	var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = size; cs.shape = bs; sb.add_child(cs)
	sb.global_transform = Transform3D(Basis(Vector3.RIGHT, rot_x), pos)
	var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = size; mi.mesh = bm; sb.add_child(mi)
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.85, 0.87, 0.9); mi.material_override = m
func spawn(pos: Vector3, yaw: float, clip: String, t: float) -> Array:
	var m: Node3D = (load("res://assets/infected/v3/infected_v3_%d.glb" % (bodies.size() % 4)) as PackedScene).instantiate()
	root.add_child(m); m.global_position = pos; m.rotation.y = yaw
	var ap: AnimationPlayer = m.find_children("*", "AnimationPlayer", true, false)[0]
	ap.play(clip); ap.seek(t, true); ap.pause()
	var sk: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0]
	var t0 := Time.get_ticks_usec()
	var sim := InfectedBody.build_ragdoll(sk)
	var build_ms := (Time.get_ticks_usec() - t0) / 1000.0
	var b := [m, sk, sim, InfectedBody.bone_ids(sk), build_ms, ap]
	bodies.append(b); return b
## Signed bend of child about the parent's local X (deg): the hinge check. Knees in a walk cycle should read one sign,
## elbows the other way round if the rig is consistent.
func bend(sk: Skeleton3D, parent: String, child: String) -> float:
	var pg := sk.get_bone_global_pose(sk.find_bone(parent)); var cg := sk.get_bone_global_pose(sk.find_bone(child))
	var a := pg.basis.y.normalized(); var b := cg.basis.y.normalized()
	return rad_to_deg(atan2(a.cross(b).dot(pg.basis.x.normalized()), a.dot(b)))
func bends(sk: Skeleton3D) -> String:
	return "knee %.0f/%.0f elbow %.0f/%.0f" % [bend(sk, "thigh.L", "shin.L"), bend(sk, "thigh.R", "shin.R"), bend(sk, "upperarm.L", "forearm.L"), bend(sk, "upperarm.R", "forearm.R")]
func pbend(sim: PhysicalBoneSimulator3D, parent: String, child: String) -> float:
	var pg: Transform3D = (sim.get_node(InfectedBody.pb_name(parent)) as Node3D).global_transform; var cg: Transform3D = (sim.get_node(InfectedBody.pb_name(child)) as Node3D).global_transform
	var a := pg.basis.y.normalized(); var b := cg.basis.y.normalized()
	return rad_to_deg(atan2(a.cross(b).dot(pg.basis.x.normalized()), a.dot(b)))
func pbends(sim: PhysicalBoneSimulator3D) -> String:
	return "PB knee %.0f/%.0f elbow %.0f/%.0f" % [pbend(sim, "thigh.L", "shin.L"), pbend(sim, "thigh.R", "shin.R"), pbend(sim, "upperarm.L", "forearm.L"), pbend(sim, "upperarm.R", "forearm.R")]
func run() -> void:
	create_timer(120).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	var shots := OS.get_cmdline_user_args().has("shots")
	var n := 8
	var ramp := not OS.get_cmdline_user_args().has("noramp")
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("n="): n = int(a.substr(2))
	ground(Vector3(0, -0.5, 0), 0.0, Vector3(60, 1, 20))
	var slope := deg_to_rad(25.0)
	# slope: lower top edge meets the flat top edge at (z=-10, y=0), rises toward -Z
	var nrm := Vector3(0, cos(slope), sin(slope))
	var top_c := Vector3(0, sin(slope) * 8.0, -10.0 - cos(slope) * 8.0)
	ground(top_c - nrm * 0.5, slope, Vector3(60, 1, 16))
	if shots:
		var cam := Camera3D.new(); root.add_child(cam); cam.position = Vector3(0, 3.2, 6.5); cam.look_at(Vector3(0, 0.3, -2)); cam.current = true
		var sun := DirectionalLight3D.new(); root.add_child(sun); sun.rotation = Vector3(-0.9, 0.5, 0); sun.shadow_enabled = true
		var we := WorldEnvironment.new(); var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color(0.5, 0.55, 0.62)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.7, 0.72, 0.76); env.ambient_light_energy = 0.6; we.environment = env; root.add_child(we)
	# baseline frame cost, nothing simulating
	for f in 30: await physics_frame
	var base := 0.0
	var tb := Time.get_ticks_usec()
	for f in 120: await physics_frame
	base = (Time.get_ticks_usec() - tb) / 120.0
	var clips := ["chase", "shamble", "idle", "attack"]
	for i in n:
		var flat := i % 2 == 0
		var x := -7.0 + i * 2.0
		var b := spawn(Vector3(x, 0.0 if flat else 0.0, 0.0 if flat else -12.0 - 0.0), PI * (i % 3) * 0.5, clips[i % clips.size()], 0.3 + 0.1 * i)
		if not flat:   # stand it on the slope surface, 4 m up
			(b[0] as Node3D).global_position = Vector3(x, tan(slope) * 4.0 + 0.01, -14.0)
	await process_frame
	await physics_frame
	var lifts := []
	for b in bodies:
		var lf := InfectedBody.start_lift(b[1], b[3], (b[0] as Node3D).get_world_3d().direct_space_state) if ramp else 0.0
		(b[0] as Node3D).global_position.y += lf; lifts.append(snappedf(lf, 0.001))
	print("SPIKE lifts ", lifts)
	for i in bodies.size(): print("SPIKE pose%d %s" % [i, bends(bodies[i][1])])
	await process_frame
	var build := 0.0
	for b in bodies: build += float(b[4])
	# start: bullets / momentum
	for i in bodies.size():
		var b: Array = bodies[i]
		var sim: PhysicalBoneSimulator3D = b[2]
		sim.physical_bones_start_simulation()
	await physics_frame
	for i in bodies.size():
		var sim: PhysicalBoneSimulator3D = bodies[i][2]
		var fwd: Vector3 = -(bodies[i][0] as Node3D).global_basis.z
		for pb: PhysicalBone3D in sim.get_children():
			pb.linear_velocity = fwd * (2.0 if i % 4 == 0 else 0.6)   # a chaser pitches forward
			if pb.name == ("PB_head" if i % 2 == 0 else "PB_chest"):
				pb.apply_central_impulse(-fwd * (6.0 if i % 2 == 0 else 14.0))   # headshot / rifle chest from the front
	# run 6 s, measure
	var max_v := 0.0; var settle := []; settle.resize(bodies.size()); settle.fill(-1.0)
	var calm := []; calm.resize(bodies.size()); calm.fill(0.0)
	var sim_cost := 0.0; var frames := 0; var meas := 0.0
	var ts := Time.get_ticks_usec()
	for f in 360:
		await physics_frame; frames += 1
		var tm := Time.get_ticks_usec()
		for i in bodies.size():
			if ramp: InfectedBody.damp_ramp(bodies[i][2], f / 60.0)
			var mv := InfectedBody.max_speed(bodies[i][2])
			max_v = maxf(max_v, mv)
			if settle[i] < 0.0:
				calm[i] = calm[i] + 1.0 / 60.0 if mv < 0.05 else 0.0
				if calm[i] >= 0.5: settle[i] = f / 60.0
		meas += Time.get_ticks_usec() - tm
	sim_cost = (Time.get_ticks_usec() - ts - meas) / frames
	var finals := []
	for i in bodies.size():
		var mv := 0.0
		for pb: PhysicalBone3D in (bodies[i][2] as PhysicalBoneSimulator3D).get_children(): mv = maxf(mv, pb.linear_velocity.length())
		finals.append(snappedf(mv, 0.001))
	print("SPIKE final_speeds ", finals)
	var hinge_bad := 0
	for i in bodies.size():
		var fast := ""; var fv := 0.0
		for pb: PhysicalBone3D in (bodies[i][2] as PhysicalBoneSimulator3D).get_children():
			if pb.linear_velocity.length() > fv: fv = pb.linear_velocity.length(); fast = pb.name
		var sk: Skeleton3D = bodies[i][1]
		var hp: Vector3 = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("head"))).origin
		var ph: Vector3 = ((bodies[i][2] as Node).get_node("PB_head") as Node3D).global_position
		var sm: PhysicalBoneSimulator3D = bodies[i][2]
		for k in [["thigh.L", "shin.L", -146.0, 9.0], ["thigh.R", "shin.R", -146.0, 9.0], ["upperarm.L", "forearm.L", -9.0, 151.0], ["upperarm.R", "forearm.R", -9.0, 151.0]]:
			var v := pbend(sm, k[0], k[1])
			if v < k[2] or v > k[3]: hinge_bad += 1; print("SPIKE HINGE_OUT body%d %s %.0f" % [i, k[1], v])
		print("SPIKE end%d sk[%s] %s fastest=%s head_sk_y=%.2f head_pb_y=%.2f" % [i, bends(sk), pbends(bodies[i][2]), fast, hp.y, ph.y])
	# penetration: lowest capsule point vs the box surfaces (flat y=0; slope plane)
	var worst := 1.0; var worst_at := ""
	for i in bodies.size():
		var b: Array = bodies[i]
		for r in InfectedBody.ROWS.size():
			var s := InfectedBody.segment(b[1], b[3][r], InfectedBody.ROWS[r])
			for p: Vector3 in [s[0], s[1]]:
				var d_flat: float = p.y - s[2]
				var on_slope: bool = p.z < -10.0
				var d: float = (p - Vector3(0, 0, -10)).dot(nrm) - s[2] if on_slope else d_flat
				if d < worst: worst = d; worst_at = "%d:%s z=%.2f" % [i, String(InfectedBody.ROWS[r][0]), p.z]
	print("SPIKE ragdolls=%d build_ms_avg=%.2f base_frame_ms=%.3f sim_frame_ms=%.3f per_ragdoll_ms=%.3f max_speed=%.2f worst_penetration_cm=%.1f settle_s=%s" % [bodies.size(), build / bodies.size(), base / 1000.0, sim_cost / 1000.0, (sim_cost - base) / 1000.0 / bodies.size(), max_v, -worst * 100.0, str(settle)])
	print("SPIKE worst_at ", worst_at, " hinge_out=", hinge_bad)
	if shots:
		for f in 5: await process_frame
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute("res://shots/review/w21")
		root.get_texture().get_image().save_png("res://shots/review/w21/spike_ragdoll.png")
		# close-ups: each body from its side, 2 m off, looking at the pelvis body -> one contact sheet
		var cam: Camera3D = root.get_viewport().get_camera_3d()
		var tiles: Array[Image] = []
		for i in mini(bodies.size(), 8):
			var pel: Vector3 = ((bodies[i][2] as Node).get_node("PB_pelvis") as Node3D).global_position
			cam.global_position = pel + Vector3(0.7, 1.05, 1.05); cam.look_at(pel + Vector3(0, 0.05, 0))
			cam.fov = 55.0
			for f in 3: await process_frame
			await RenderingServer.frame_post_draw
			var im := root.get_texture().get_image(); im.resize(540, 324); tiles.append(im)
		var sheet := Image.create(1080, 324 * 4, false, tiles[0].get_format())
		for i in tiles.size(): sheet.blit_rect(tiles[i], Rect2i(0, 0, 540, 324), Vector2i((i % 2) * 540, (i / 2) * 324))
		sheet.save_png("res://shots/review/w21/spike_ragdoll_close.png")
	quit(0)
