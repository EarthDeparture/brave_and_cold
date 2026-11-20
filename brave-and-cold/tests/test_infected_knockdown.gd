extends SceneTree
## W21 P4: knockdowns - what knocks an infected off its feet, the ragdoll fall, the get-up (rise face down /
## rise_back face up) blending out of the lying pose without a pop, finishing it while it is down, and dying down.
var checks := 0
var failures := 0
var w: Node3D
var pp: Vector3
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func _initialize() -> void: call_deferred("run")
func bone_w(z: Zombie, n: String) -> Vector3:
	return z._skin.global_transform * z._skin.get_bone_global_pose(z._skin.find_bone(n)).origin
func fresh(z: Zombie, at: Vector3) -> void:
	z.activate(at, 4343, 0); z.add_to_group("hostile"); z.set_process(true)
	z.lean = 0.0; z.dangle_arm = -1
	z._target = w.player.position; z.state = Zombie.State.IDLE
func run() -> void:
	create_timer(400).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(20261119)
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null: break
	w.out_path = ""; w.player.god = true; w.clock.time_scale = 0.0
	pp = w.fire_lookout.approach_point(40.0)
	w.player.place(pp.x, pp.z)
	for x in w.zombies.duplicate():
		if is_instance_valid(x): x.park() if x.has_method("park") else x.queue_free()
	var zp := pp + Vector3(0, 0, -5.0); zp.y = w._ground_y(zp.x, zp.z)
	var z: Zombie = w._add_zombie(zp, 4343)
	for f in 5: await process_frame
	# ---- triggers
	fresh(z, zp); for f in 3: await process_frame
	z.hit(60.0, pp, "chest", {"dir": Vector3(0, 0, -1)})
	check(not z.knocked, "one heavy torso hit staggers, does not knock down")
	z.hit(60.0, pp, "chest", {"dir": Vector3(0, 0, -1)})
	check(z.knocked and z._ragdoll != null, "a second heavy torso hit within 2 s knocks it down")
	var t0 := Time.get_ticks_msec()
	while z.knocked and Time.get_ticks_msec() - t0 < 4000: await process_frame
	check(not z.knocked and z.clip in ["rise", "rise_back"], "it settles and starts to get up (%s, %.1f s down)" % [z.clip, (Time.get_ticks_msec() - t0) / 1000.0])
	await process_frame
	var lying_head := bone_w(z, "head")
	await process_frame; await process_frame
	check(bone_w(z, "head").distance_to(lying_head) < 0.2, "no pop out of the lying pose (head moved %.2f m in 2 frames)" % bone_w(z, "head").distance_to(lying_head))
	await create_timer(2.6).timeout
	var up := bone_w(z, "head").y - bone_w(z, "pelvis").y
	check(not z.clip in ["rise", "rise_back"] and up > 0.45 and not z.is_dead(), "and stands again (head %.2f m over the hips, clip %s)" % [up, z.clip])
	var hp_after := z.hp
	check(hp_after > 0.0 and z.knockdowns == 1, "knocked once, alive")
	# power swing to the body
	fresh(z, zp); for f in 3: await process_frame
	z.hit(60.0, pp, "chest", {"melee": true, "power": true, "dir": Vector3(0, 0, -1)})
	check(z.knocked, "a power swing to the body knocks it down")
	# finished while down
	await create_timer(0.5).timeout
	# while the body is still going down (simulator running) the shot meets the body where it lies
	if z._ragdoll != null and z._ragdoll.phase == "sim":
		var wp: Array[Transform3D] = z._ragdoll.world_poses()
		var hb := z._skin.find_bone("head")
		var tgt: Vector3 = wp[hb] * (InfectedHitMesh._data[z.hit_model].hc as Vector3)
		var stale := bone_w(z, "head")
		var eye := tgt + Vector3(0.4, 2.5, 0.5)
		var r := HitZones.ray(z, eye, (tgt - eye).normalized(), 6.0)
		check(String(r.get("zone", "")) == "head", "a shot at the falling body's head reads head (%s; the animated pose's head is %.2f m away)" % [r.get("zone", "none"), stale.distance_to(wp[hb].origin)])
	else:
		check(false, "the knockdown ragdoll is simulating 0.5 s in (%s)" % (z._ragdoll.phase if z._ragdoll != null else "none"))
	z.hit(40.0, pp, "head", {"melee": true})
	check(z.is_dead(), "a plain chop to the head finishes it while it is down")
	t0 = Time.get_ticks_msec()
	while z._ragdoll != null and z._ragdoll.phase != "done" and Time.get_ticks_msec() - t0 < 6000: await process_frame
	await process_frame
	check(z.is_dead() and not z.knocked and (z._ragdoll == null or z._ragdoll.phase == "done") and InfectedRagdoll.active.is_empty(), "the knockdown ragdoll finishes as its corpse")
	# leg break knocks down once, then it limps
	fresh(z, zp); for f in 3: await process_frame
	z.hit(80.0, pp, "leg", {"part": "shin.L"})
	check(z.knocked and z.legs_broken == 1, "a leg breaking under it knocks it down")
	t0 = Time.get_ticks_msec()
	while (z.knocked or z.clip in ["rise", "rise_back"]) and Time.get_ticks_msec() - t0 < 7000: await process_frame
	z.hit(10.0, pp, "leg", {"part": "shin.L"})
	check(not z.knocked, "it does not keep falling over on the broken leg")
	# far: no ragdoll, a long stagger instead
	var zf := pp + Vector3(0, 0, -45.0); zf.y = w._ground_y(zf.x, zf.z)
	fresh(z, zf); for f in 3: await process_frame
	z.knock_down()
	check(not z.knocked and z._stagger >= 1.5, "beyond 30 m a knockdown is a long stagger")
	print("RESULT %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
