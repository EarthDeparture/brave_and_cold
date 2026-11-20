extends SceneTree
## W21 end-to-end shooting: the REAL player shot path (camera, aimed rifle, _shot_dir spread, ballistic bullet,
## HitZones.trace, hit()) against live infected at several ranges and states, aimed at the head centre, the chest,
## the belly, a thigh. Reports registration per aim point; asserts the head reads head and the body reads body.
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
func aim_at(p: Vector3) -> void:
	var to: Vector3 = p - w.player.cam.global_position
	w.player.yaw = atan2(-to.x, -to.z); w.player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
func target(z: Zombie, what: String) -> Vector3:
	match what:
		"head": return InfectedBody.head_centre(z._skin, z._skin.find_bone("head"))
		"chest": return row_mid(z, "chest")
		"belly": return row_mid(z, "spine1")
		"thigh": return row_mid(z, "thigh.L")
	return Vector3.INF
func run() -> void:
	create_timer(500).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(20261120)
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null: break
	w.out_path = ""; w.player.god = true; w.clock.time_scale = 0.0; w.clock.hour = 12.0
	w.weather.set_state(0, true); w.weather.locked = true
	var pp: Vector3 = w.fire_lookout.approach_point(40.0)
	w.player.place(pp.x, pp.z)
	for x in w.zombies.duplicate():
		if is_instance_valid(x): x.park() if x.has_method("park") else x.queue_free()
	w.inv.add("ranger_box_rifle"); w.inv.use("ranger_box_rifle"); w.inv.add("ammo", 200)
	w.rifle_up = true; w.aim_override = true; w.instant_bullets = true
	for f in 60: await process_frame
	print("SHOOT aim_k %.2f rifle %s" % [w.player.aim_k, w.inv.firearm_id()])
	Zombie.ragdolls_enabled = false
	var stats := {}
	var n_mesh := 0; var n_reg := 0; var n_same := 0; var n_head := 0; var n_head_ok := 0; var n_false_head := 0
	for dist in [6.0, 15.0, 30.0]:
		for mode in ["idle", "walk"]:
			for what in ["head", "chest", "belly", "thigh"]:
				var key := "%s@%dm %s" % [what, int(dist), mode]
				var got := {}
				for k in 6:
					var zp: Vector3 = pp + Vector3(0.0, 0.0, -dist); zp.y = w._ground_y(zp.x, zp.z)
					var z: Zombie = w._add_zombie(zp, 7000 + k)
					z.global_position = zp; z.rotation.y = 0.0 if k % 2 == 0 else PI * 0.15   # facing the player (-Z faces away... see below)
					z.rotation.y = atan2(zp.x - pp.x, zp.z - pp.z)   # its -Z toward the player
					z.state = Zombie.State.IDLE; z.awareness = 0.0; z.set_physics_process(false)
					if mode == "walk":
						z._target = w.player.position; z.speed_now = z.walk_speed; z.state = Zombie.State.INVESTIGATE; z.suspicious = false
					for f in 8 + k: await process_frame
					w._attack_cd = 0.0; w.last_shot = {}
					aim_at(target(z, what)); await process_frame
					aim_at(target(z, what)); await process_frame
					var tp := target(z, what)
					var cerr := rad_to_deg((-w.player.cam.global_basis.z).angle_to(tp - w.player.cam.global_position))
					if cerr > 0.3: print("SHOOT cam off target by %.2f deg (pitch %.3f)" % [cerr, w.player.pitch])
					# truth: the mesh in this exact pose, along the camera's aim (pose held still from here to the shot:
					# the physics frame the truth bodies need would otherwise let it step / bob in between)
					z.set_process(false)
					var fz := HitTruth.faces(z._model, z._skin)
					var tb := HitTruth.bodies(root, fz)
					await physics_frame
					var q := PhysicsRayQueryParameters3D.new(); q.collision_mask = HitTruth.LAYER; q.hit_back_faces = true
					w._attack()   # truth along the bullet's real launch line (spread + zero tilt), not the crosshair
					q.from = w.last_bullet[0]; q.to = q.from + (w.last_bullet[1] as Vector3) * (dist + 5.0)
					var tr := root.get_world_3d().direct_space_state.intersect_ray(q)
					var truth := "miss" if tr.is_empty() else String(tb.get((tr.collider as Object).get_instance_id(), "?"))
					if truth == "?": print("SHOOT ?? collider %s %s layer %d" % [tr.collider, (tr.collider as Node).get_path() if tr.collider is Node else "", (tr.collider as CollisionObject3D).collision_layer if tr.collider is CollisionObject3D else -1])
					for id in tb: (instance_from_id(id) as Node).free()
					var zone := String(w.last_shot.get("zone", "miss" if not w.last_shot.get("hit", false) else "?"))
					if not w.last_shot.get("hit", false) and w.last_shot.has("t"): zone = "world"
					got[zone] = int(got.get(zone, 0)) + 1
					if truth != "miss":
						n_mesh += 1
						if zone in ["head", "neck", "chest", "belly", "pelvis", "arm", "leg"]: n_reg += 1
						if zone == truth: n_same += 1
						if truth == "head":
							n_head += 1; n_head_ok += 1 if zone == "head" else 0
						elif zone == "head": n_false_head += 1
					if zone != truth: print("SHOOT   %s: truth %s, shot %s part %s  (truth at %.3f m, shot at %.3f m)" % [key, truth, zone, w.last_shot.get("part", ""), (tr.position - q.from).length() if not tr.is_empty() else -1.0, float(w.last_shot.get("t", -1.0))])
					z.queue_free(); w.zombies.erase(z)
					await process_frame
				stats[key] = got
				print("SHOOT %-22s %s" % [key, str(got)])
	print("SHOOT mesh-on-crosshair %d: registered %d, same zone %d, head %d/%d, body read as head %d" % [n_mesh, n_reg, n_same, n_head_ok, n_head, n_false_head])
	check(n_reg >= n_mesh * 0.97, "when the crosshair is on the infected's mesh, the real shot registers (%d / %d)" % [n_reg, n_mesh])
	check(n_head_ok >= n_head * 0.95, "crosshair on its head: the shot reads head (%d / %d)" % [n_head_ok, n_head])
	check(n_false_head <= maxi(2, int((n_mesh - n_head) * 0.03)), "crosshair on its body: almost never a headshot (%d)" % n_false_head)
	check(n_same >= n_mesh * 0.92, "and on the part under the crosshair (a walker moves between the shot and the truth frame) (%d / %d)" % [n_same, n_mesh])
	print("RESULT %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
