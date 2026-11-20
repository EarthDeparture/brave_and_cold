extends SceneTree
## W21 P1: infected hit zones are the InfectedBody bone capsules posed from the live skeleton, and the damage model:
## the brain kills, a body hit never kills from full, broken legs crawl, a hatchet splits a skull only on a power
## swing or a downed / kneeling target.
var checks := 0
var failures := 0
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
func fresh(z: Zombie, w: Node3D, at: Vector3) -> void:
	z.activate(at, 4242, 0); z.set_process(false); z.add_to_group("hostile")
	z.anim.play("idle", 0.0); z.anim.seek(0.4, true)
func run() -> void:
	create_timer(300).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(20261119)
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null: break
	w.out_path = ""; w.player.god = true; w.clock.time_scale = 0.0
	var pp: Vector3 = w.fire_lookout.approach_point(40.0)
	var zp := pp + Vector3(0, 0, -4.0); zp.y = w._ground_y(zp.x, zp.z)
	for x in w.zombies.duplicate():
		if is_instance_valid(x) and x.global_position.distance_to(zp) < 120.0: x.park() if x.has_method("park") else x.queue_free()
	var z: Zombie = w._add_zombie(zp, 4242)
	for f in 5: await process_frame
	fresh(z, w, zp)
	check(z.v3 and z._skin != null, "v3 infected with a skeleton")
	# ---- zones in every clip, 3 frames each, from the front and the side
	var clips := ["idle", "shamble", "chase", "sprint", "attack", "bash", "feed", "crawl", "death", "dormant", "rise", "rise_back", "hit", "turn_l"]
	var head_ok := 0; var head_n := 0; var chest_ok := 0; var chest_n := 0; var missing := []
	var t_us := 0.0; var t_n := 0
	for c: String in clips:
		if not z.anim.has_animation(c): missing.append(c); continue
		var ln: float = z.anim.get_animation(c).length
		for fr in [0.15, 0.5, 0.85]:
			z.anim.play(c, 0.0); z.anim.seek(ln * fr, true); z.anim.advance(0.0)
			# limbs legitimately cover the head / chest from some sides (arms up in a bash, the head in front of the
			# chest when it lies or kneels): the zone must read right from at least one of 5 views, like a player
			# stepping round it. The point is that the capsules sit ON the posed body.
			# + straight down: standing over a crawler you see its back (the head is in front of the chest from the
			# front-above view, the arms beside it from the sides)
			var views: Array[Vector3] = [-z.global_basis.z, z.global_basis.x, -z.global_basis.x, z.global_basis.z, Vector3(0, 1, 0).lerp(-z.global_basis.z, 0.3).normalized(), Vector3.UP]
			for want: String in ["head", "chest"]:
				var hit_ok := false; var got := []
				for side: Vector3 in views:
					# chest: the spine2 joint (mid upper back / sternum), not the old capsule's middle - on a crawler that
					# sits at the base of the neck, under the lifted head from above
					var hc := row_mid(z, want) if want == "head" else z._skin.global_transform * z._skin.get_bone_global_pose(z._skin.find_bone("spine2")).origin
					var eye := hc + side * 3.0
					var t0 := Time.get_ticks_usec()
					var r := HitZones.ray(z, eye, (hc - eye).normalized(), 10.0)
					t_us += Time.get_ticks_usec() - t0; t_n += 1
					got.append(r.get("zone", "none"))
					if String(r.get("zone", "")) == want: hit_ok = true
				if want == "head":
					head_n += 1; head_ok += 1 if hit_ok else 0
				else:
					chest_n += 1; chest_ok += 1 if hit_ok else 0
				if not hit_ok: print("  %s miss %s @%.2f -> %s" % [want, c, fr, str(got)])
	check(missing.is_empty(), "every listed clip exists (%s missing)" % str(missing))
	check(head_ok == head_n, "the head is hittable on the posed head in every clip pose (%d / %d)" % [head_ok, head_n])
	check(chest_ok == chest_n, "the chest is hittable on the posed chest in every clip pose (%d / %d)" % [chest_ok, chest_n])
	# the mesh path (InfectedHitMesh): every one of these rays is aimed AT the head or chest - the worst case
	check(t_us / t_n < 1000.0, "mesh zone test per aimed ray %.1f us (< 1000)" % (t_us / t_n))
	# a ray just over the shoulder (0.3 m beside the head) misses: the head is no longer a 0.32 m ball
	z.anim.play("idle", 0.0); z.anim.seek(0.4, true)
	var hc2 := row_mid(z, "head")
	var off := hc2 + z.global_basis.x * 0.30
	var rm := HitZones.ray(z, off - z.global_basis.z * 3.0, z.global_basis.z, 10.0)
	check(String(rm.get("zone", "")) != "head", "30 cm beside the head is not a headshot (%s)" % rm.get("zone", "miss"))
	# ---- damage model
	fresh(z, w, zp)
	check(z.hp_max >= Zombie.HP_MIN and z.hp_max <= Zombie.HP_MAX, "body pool seeded in 160-220 (%.0f)" % z.hp_max)
	z.hit(125.0, pp, "chest", {})
	check(not z.is_dead(), "a rifle chest shot from full does not kill (hp %.0f)" % z.hp)
	fresh(z, w, zp); z.hit(9999.0, pp, "belly", {})
	check(not z.is_dead() and z.hp >= 1.0, "even a huge body hit from full leaves it standing")
	z.hit(125.0, pp, "chest", {})
	check(z.is_dead(), "the second rifle torso hit drops it")
	fresh(z, w, zp); z.hit(54.0, pp, "head", {})
	check(z.is_dead(), "any firearm to the head kills from full")
	fresh(z, w, zp); z.hit(40.0, pp, "head", {"melee": true})
	check(not z.is_dead() and z._stagger >= 0.99, "a normal hatchet chop to a standing head staggers but does not kill")
	fresh(z, w, zp); z.hit(60.0, pp, "head", {"melee": true, "power": true})
	check(z.is_dead(), "a power swing to the head kills")
	fresh(z, w, zp); z.feeding = true; z.hit(40.0, pp, "head", {"melee": true})
	check(z.is_dead(), "a kneeling (feeding) infected is finished by a normal chop to the head")
	fresh(z, w, zp); z.hit(54.0, pp, "chest", {"melee": true}); z.hit(54.0, pp, "chest", {"melee": true})
	check(not z.is_dead(), "two chest chops do not kill (pool %.0f)" % z.hp)
	# legs
	fresh(z, w, zp)
	z.hit(80.0, pp, "leg", {"part": "thigh.L"})
	check(z.legs_broken == 1 and not z.crawling, "one leg broken: it limps, does not crawl")
	z.hit(80.0, pp, "leg", {"part": "shin.R"})
	check(z.legs_broken == 2 and z.crawling, "both legs broken: it crawls")
	fresh(z, w, zp)
	z.hit(54.0, pp, "pelvis", {}); z.hit(54.0, pp, "pelvis", {}); z.hit(54.0, pp, "pelvis", {})
	check(z.legs_broken == 2 or z.is_dead(), "pelvis hits wreck both legs (broken %d, dead %s)" % [z.legs_broken, z.is_dead()])
	fresh(z, w, zp); z.hit(54.0, pp, "arm", {"part": "forearm.R"})
	check(z.arms_broken == 1, "an arm can break")
	fresh(z, w, zp); z.crawling = true; z.hit(40.0, pp, "head", {"melee": true})
	check(z.is_dead(), "a crawler is finished by a normal head chop")
	# ---- legacy callers (no zone): raw damage still kills (environment, debug)
	fresh(z, w, zp); z.hit(99999.0, pp)
	check(z.is_dead(), "zone-less legacy damage still kills")
	# ---- the bullet path: a shot at the head through the real trace
	fresh(z, w, zp); z.set_process(false)
	# aim at the head zone's own centre from in front and above (a random yaw + a drooping head put the chest in
	# front of a level shot from a fixed world direction)
	var hcb := InfectedBody.head_centre(z._skin, z._skin.find_bone("head"))
	var toward := Vector3(pp.x - hcb.x, 0.0, pp.z - hcb.z).normalized()   # from the open meadow side (no trunks)
	z.rotation.y = atan2(toward.x, toward.z) + PI; z._v3_advance(0.0)        # facing the shooter
	hcb = InfectedBody.head_centre(z._skin, z._skin.find_bone("head"))
	var eye3 := hcb + toward * 3.5 + Vector3(0.0, 1.0, 0.0)
	var tr := HitZones.trace(self, w.terrain, w.forest, eye3, (hcb - eye3).normalized(), 12.0, ["hostile"], [])
	check(tr.get("node") == z and String(tr.get("zone", "")) == "head" and tr.has("point"), "trace returns the infected, zone head and the hit point (%s)" % str(tr))
	# ---- the real melee path: aim at the head, chop (stagger) vs wound-up power swing (kill)
	if w.inv.count("axe") == 0: w.inv.add("axe")
	w.rifle_up = false
	var stand := zp + (-z.global_basis.z) * 1.35   # in front of it (it faces -Z)
	fresh(z, w, zp)
	w.player.place(stand.x, stand.z)
	for f in 3: await process_frame
	var aim := func() -> void:
		var hh := InfectedBody.head_centre(z._skin, z._skin.find_bone("head"))
		var to: Vector3 = hh - w.player.cam.global_position
		w.player.yaw = atan2(-to.x, -to.z); w.player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	aim.call()
	for f in 3: await process_frame
	aim.call()
	var pk: Dictionary = w._melee_pick_info(2.3)
	check(pk.get("node") == z and String(pk.get("zone", "")) == "head", "melee pick on the aimed head reads zone head (%s)" % pk.get("zone", "none"))
	w._attack_cd = 0.0; w.guard_sim = false; w.guard_t = 0.0
	w._attack()
	await create_timer(0.5).timeout
	check(not z.is_dead() and not w.last_swing_power, "a plain hatchet chop to the head does not kill a standing infected")
	fresh(z, w, zp); aim.call()
	w.player.stamina = 100.0
	w.guard_sim = true
	await create_timer(0.75).timeout
	check(w.guard_t >= w.POWER_WINDUP_S, "holding the guard winds up (%.2f s)" % w.guard_t)
	aim.call(); w._attack_cd = 0.0
	w._attack()
	var st_after: float = w.player.stamina
	w.guard_sim = false
	await create_timer(0.5).timeout
	check(w.last_swing_power and z.is_dead(), "a wound-up power swing to the head kills (power %s, last hit %s, hp %.0f)" % [w.last_swing_power, str(z.last_hit.get("zone", "")), z.hp])
	check(st_after <= 100.0 - w.POWER_STAMINA + 0.5, "the power swing cost stamina (%.0f)" % st_after)
	print("RESULT %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
