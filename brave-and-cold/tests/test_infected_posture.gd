extends SceneTree
## W21 P3: the posture layer leans / tilts / droops individuals over the clip without compounding; a dead arm hangs,
## a broken leg drags stiff, a crawler keeps its legs, and a group closes in spread out.
var checks := 0
var failures := 0
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func _initialize() -> void: call_deferred("run")
func bone_w(z: Zombie, n: String) -> Vector3:
	return z._skin.global_transform * z._skin.get_bone_global_pose(z._skin.find_bone(n)).origin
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
	var zp := pp + Vector3(0, 0, -6.0); zp.y = w._ground_y(zp.x, zp.z)
	var z: Zombie = w._add_zombie(zp, 9800)
	for f in 5: await process_frame
	z.set_process(false)
	var fwd := -z.global_basis.z.normalized()
	z.anim.play("idle", 0.0); z.anim.seek(0.5, true)
	z.lean = 0.0; z.head_droop = 0.0; z.head_tilt = 0.0; z.dangle_arm = -1
	z._v3_advance(0.0)
	var h0 := bone_w(z, "head")
	z.lean = deg_to_rad(14.0); z._v3_advance(0.0)
	var h1 := bone_w(z, "head")
	check((h1 - h0).dot(fwd) > 0.05, "a lean bends it FORWARD (head %.1f cm ahead)" % ((h1 - h0).dot(fwd) * 100.0))
	for k in 5: z._v3_advance(0.0)
	check(bone_w(z, "head").distance_to(h1) < 0.002, "the layer never compounds over repeated advances")
	# dead arm: hangs near its idle-clip pose even in the chase clip
	z.lean = 0.0
	z.anim.play("chase", 0.0); z.anim.seek(0.4, true); z.dangle_arm = -1; z._v3_advance(0.0)
	var hand_chase := bone_w(z, "hand.R")
	z.anim.play("idle", 0.0); z.anim.seek(0.5, true); z._v3_advance(0.0)
	var hand_idle := bone_w(z, "hand.R")
	z.anim.play("chase", 0.0); z.anim.seek(0.4, true); z.dangle_arm = 1; z._v3_advance(0.0)
	var hand_dead := bone_w(z, "hand.R")
	print("POSTURE hand chase->idle %.2f m, dead->idle %.2f m" % [hand_chase.distance_to(hand_idle), hand_dead.distance_to(hand_idle)])
	check(hand_dead.distance_to(hand_idle) < hand_chase.distance_to(hand_idle) * 0.6, "a dead arm hangs instead of reaching out with the chase")
	z.dangle_arm = -1
	# every layer at once, 2 s of advances in each upright clip: nothing may build up (a limping infected's pelvis once
	# compounded 6 deg a frame and spun it horizontal in the air)
	z.lean = deg_to_rad(14.0); z.head_droop = deg_to_rad(12.0); z.head_tilt = deg_to_rad(10.0); z.dangle_arm = 0
	z.legs_broken = 1; z.leg_hp[0] = 0.0
	var worst_tilt := 0.0; var worst_clip := ""
	for c: String in ["idle", "shamble", "chase", "hit", "attack", "bash", "turn_l", "turn_r"]:
		z.anim.play(c, 0.0); z.anim.seek(0.0, true)
		for k in 120: z._v3_advance(1.0 / 60.0)
		var pg: Transform3D = z._skin.global_transform * z._skin.get_bone_global_pose(z._skin.find_bone("head"))
		var hip: Vector3 = bone_w(z, "pelvis")
		var tilt := rad_to_deg((pg.origin - hip).normalized().angle_to(Vector3.UP))
		if tilt > worst_tilt: worst_tilt = tilt; worst_clip = c
	check(worst_tilt < 45.0, "with every layer on, the body stays upright in all clips (worst %.0f deg, %s)" % [worst_tilt, worst_clip])
	z.legs_broken = 0; z.leg_hp[0] = Zombie.LEG_HP; z.dangle_arm = -1
	# crawler keeps legs
	z._make_crawler(); z.anim.play("crawl", 0.0); z.anim.seek(0.3, true); z._v3_advance(0.016)
	var thl := z._skin.get_bone_pose_scale(z._skin.find_bone("thigh.L"))
	check(thl.x > 0.9, "a crawler keeps its legs (thigh scale %.3f)" % thl.x)
	# head zone follows the posture (zones read the same skeleton)
	z.activate(zp, 9801, 0); z.set_process(false); z.add_to_group("hostile"); z.head_droop = deg_to_rad(12.0); z.lean = deg_to_rad(14.0)
	z.anim.play("idle", 0.0); z.anim.seek(0.5, true); z._v3_advance(0.0)
	var hb := z._skin.find_bone("head")
	var hc: Vector3 = InfectedBody.head_centre(z._skin, hb)
	var r := HitZones.ray(z, hc + fwd * 3.0, -fwd, 10.0)
	check(String(r.get("zone", "")) == "head", "the head zone follows the leaning, drooping head")
	# arc: two infected at the same spot with opposite offsets aim at points either side of the player
	z.arc_off = 1.2
	var to_p := Vector2(pp.x - zp.x, pp.z - zp.z)
	w.player.place(pp.x, pp.z)
	z.set_process(true); z._set_state(Zombie.State.CHASE); z.awareness = 1.0
	for f in 6: await process_frame
	var tz: Vector3 = z._target
	var side := Vector2(-to_p.y, to_p.x).normalized()
	var lateral := Vector2(tz.x - w.player.position.x, tz.z - w.player.position.z).dot(side)
	check(absf(lateral) > 0.3, "at range it closes on a point beside the player, not on the player (%.2f m)" % lateral)
	# crowd: two chasers started on top of each other shoulder apart while they come
	var zb: Zombie = w._add_zombie(zp + Vector3(0.12, 0, 0), 9802)
	z.global_position = zp; zb.global_position = zp + Vector3(0.12, 0, 0)
	for q: Zombie in [z, zb]:
		q.set_process(true); q.arc_off = 0.0; q._react_t = 0.0; q.react_s = 0.0; q._set_state(Zombie.State.CHASE); q.awareness = 1.0
	await create_timer(2.0).timeout
	var sep := Vector2(z.global_position.x - zb.global_position.x, z.global_position.z - zb.global_position.z).length()
	check(sep > 0.45, "two chasers started 12 cm apart shoulder apart (%.2f m)" % sep)
	print("RESULT %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
