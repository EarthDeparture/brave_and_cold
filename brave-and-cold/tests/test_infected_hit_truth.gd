extends SceneTree
## W21: the hit zones ARE the model. Each v3 variant is CPU-skinned in several poses into one trimesh per zone
## (triangles by their vertices' dominant bone) - the ground truth of what a bullet meets. Random rays are shot at
## the body from all round (and just past its silhouette) and the shot zones (InfectedHitMesh, the code the game uses)
## are compared with the truth: a ray that meets the mesh must register, on the same zone; a ray that misses the
## mesh should miss. InfectedHitMesh skins exactly, so what is left is the deliberate 6 % head grow (a ray grazing
## the chin / crown). History: P1 capsules 80 % same-zone, head 91 %, 30 % of misses read as hits; P5a rigid per-bone
## trimeshes 89.7 % / 96.3 % / 4.4 %.
var checks := 0
var failures := 0
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func _initialize() -> void: call_deferred("run")
const POSES := [["idle", 0.4], ["shamble", 0.6], ["chase", 0.3], ["sprint", 0.5], ["attack", 0.5], ["crawl", 0.4], ["feed", 0.5]]
func zone_of(bn: String) -> String: return String(InfectedHitMesh.ZONE.get(bn, "chest"))
func run() -> void:
	create_timer(600).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	var rng := RandomNumberGenerator.new(); rng.seed = 2026112001
	var old_mode := OS.get_cmdline_user_args().has("old")   # A/B: the W21 P1 capsule + ellipsoid zones
	var tot := {"hit_n": 0, "hit_reg": 0, "zone_ok": 0, "head_n": 0, "head_ok": 0, "nothead_n": 0, "false_head": 0, "miss_n": 0, "miss_hit": 0}
	var worst := {}
	var conf := {}
	var t_us := 0; var t_n := 0
	for v in 4:
		for pz in POSES:
			var m: Node3D = (load("res://assets/infected/v3/infected_v3_%d.glb" % v) as PackedScene).instantiate(); root.add_child(m)
			m.global_position = Vector3(v * 10.0, 0, 0)
			var ap: AnimationPlayer = m.find_children("*", "AnimationPlayer", true, false)[0]
			ap.play(String(pz[0])); ap.seek(ap.get_animation(String(pz[0])).length * float(pz[1]), true); ap.pause()
			var sk: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0]
			# ---- truth: skinned triangles, one StaticBody per zone
			var faces := HitTruth.faces(m, sk)
			var lo: Vector3 = faces["_lo"]; var hi: Vector3 = faces["_hi"]
			var bodies := HitTruth.bodies(root, faces)
			await physics_frame; await physics_frame
			var space := root.get_world_3d().direct_space_state
			var q := PhysicsRayQueryParameters3D.new(); q.collision_mask = HitTruth.LAYER; q.hit_back_faces = true
			var mpath := "res://assets/infected/v3/infected_v3_%d.glb" % v
			InfectedHitMesh.warm(mpath)
			var hids := InfectedHitMesh.bones_for(sk, mpath)
			var cids := InfectedBody.bone_ids(sk)
			var ctr := (lo + hi) * 0.5; var ext := (hi - lo) * 0.5
			var key := "v%d %s" % [v, pz[0]]
			var loc := {"hit_n": 0, "hit_reg": 0, "zone_ok": 0, "miss_n": 0, "miss_hit": 0}
			for k in 260:
				# aim at a random point of the body's box (most hit, some graze past); from 6 m, any heading, -15..45 deg up
				var tp := ctr + Vector3(rng.randf_range(-1, 1) * ext.x, rng.randf_range(-1, 1) * ext.y, rng.randf_range(-1, 1) * ext.z) * 0.9
				var yaw := rng.randf() * TAU; var el := deg_to_rad(rng.randf_range(-15.0, 45.0))
				var eye := tp + Vector3(sin(yaw) * cos(el), sin(el), cos(yaw) * cos(el)) * 6.0
				var dir := (tp - eye).normalized()
				q.from = eye; q.to = eye + dir * 12.0
				var tr := space.intersect_ray(q)
				var truth := "" if tr.is_empty() else String(bodies.get((tr.collider as Object).get_instance_id(), "?"))
				var t0 := Time.get_ticks_usec()
				var hz := InfectedBody.ray(sk, cids, eye, dir, 12.0) if old_mode else InfectedHitMesh.ray(sk, mpath, hids, eye, dir, 12.0)
				t_us += Time.get_ticks_usec() - t0; t_n += 1
				var got := String(hz.get("zone", ""))
				if truth != "" and got != truth: conf[truth + ">" + (got if got != "" else "miss")] = int(conf.get(truth + ">" + (got if got != "" else "miss"), 0)) + 1
				if truth != "":
					loc.hit_n += 1
					if got != "": loc.hit_reg += 1
					if got == truth: loc.zone_ok += 1
					if truth == "head":
						tot.head_n += 1; tot.head_ok += 1 if got == "head" else 0
					else:
						tot.nothead_n += 1; tot.false_head += 1 if got == "head" else 0
				else:
					loc.miss_n += 1
					if got != "": loc.miss_hit += 1
			for kk in loc: tot[kk] = int(tot.get(kk, 0)) + int(loc[kk])
			print("TRUTH %-14s mesh-hits %3d registered %5.1f%% same-zone %5.1f%% | grazing misses %3d read as hit %5.1f%%" % [key, loc.hit_n, 100.0 * loc.hit_reg / maxf(loc.hit_n, 1), 100.0 * loc.zone_ok / maxf(loc.hit_n, 1), loc.miss_n, 100.0 * loc.miss_hit / maxf(loc.miss_n, 1)])
			for sb in root.get_children():
				if sb is StaticBody3D: sb.queue_free()
			m.queue_free()
			await process_frame
	var ck := conf.keys(); ck.sort_custom(func(a, b) -> bool: return conf[a] > conf[b])
	var top := []
	for kk in ck.slice(0, 12): top.append("%s %d" % [kk, conf[kk]])
	print("TRUTH confusions (truth>shot): ", ", ".join(top))
	var hk := []
	for kk in ck: if String(kk).begins_with("head>") or String(kk).ends_with(">head"): hk.append("%s %d" % [kk, conf[kk]])
	print("TRUTH head confusions: ", ", ".join(hk))
	var reg := float(tot.hit_reg) / maxf(tot.hit_n, 1); var zok := float(tot.zone_ok) / maxf(tot.hit_n, 1)
	var hok := float(tot.head_ok) / maxf(tot.head_n, 1); var fh := float(tot.false_head) / maxf(tot.nothead_n, 1)
	var mh := float(tot.miss_hit) / maxf(tot.miss_n, 1)
	print("TRUTH total: registered %.1f%%, same zone %.1f%%, head->head %.1f%% (%d), body->head %.2f%%, misses->hit %.1f%%, %.1f us/ray" % [reg * 100, zok * 100, hok * 100, tot.head_n, fh * 100, mh * 100, float(t_us) / t_n])
	check(reg >= 0.995, "a ray that meets the mesh registers a hit (%.1f %%)" % (reg * 100))
	check(zok >= 0.98, "on the part it meets (%.1f %%)" % (zok * 100))
	check(hok >= 0.98, "a ray that meets the head reads head (%.1f %%)" % (hok * 100))
	check(fh <= 0.01, "a ray that meets the body almost never reads head (%.2f %%)" % (fh * 100))
	check(mh <= 0.02, "rays that pass the mesh miss (%.1f %% read as hits: the 6 %% head grow)" % (mh * 100))
	if not old_mode: check(float(t_us) / t_n < 900.0, "exact skinned test %.0f us per ray (< 900)" % (float(t_us) / t_n))
	print("RESULT %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
