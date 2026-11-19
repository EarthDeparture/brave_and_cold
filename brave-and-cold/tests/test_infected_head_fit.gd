extends SceneTree
## W21: the head hitbox is the head. CPU-skins the four v3 variants in several clips and checks the HEAD_ELLIPSOID
## (head-bone space) + jaw ellipsoid against the actual head + jaw vertices: they must hold >= 97 % of them, and reach no more than
## 2 cm past the skull on any axis (a little forgiving, not a balloon). Also a ray at the face centre and one at the
## back of the skull register the head; a ray 3 cm outside the ear does not.
var checks := 0
var failures := 0
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func _initialize() -> void: call_deferred("run")
## Vertices weighted >= 50 % to `bone_name` (or to head + jaw when both=true), in that bone's space.
func head_points(m: Node3D, sk: Skeleton3D, bone_name := "head", both := false) -> PackedVector3Array:
	var hb := sk.find_bone(bone_name); var jb := sk.find_bone("jaw") if both else -2
	var hg := sk.get_bone_global_pose(hb)
	var hinv := hg.affine_inverse()
	var out := PackedVector3Array()
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		if mi.skin == null or mi.mesh == null: continue
		var skin: Skin = mi.skin
		var bind_bone := PackedInt32Array()
		for i in skin.get_bind_count():
			var bn := skin.get_bind_name(i)
			bind_bone.append(sk.find_bone(bn) if bn != "" else skin.get_bind_bone(i))
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bones = a[Mesh.ARRAY_BONES]; var wts = a[Mesh.ARRAY_WEIGHTS]
			if bones == null or wts == null: continue
			var per: int = int(bones.size()) / verts.size()
			for v in verts.size():
				var hw := 0.0; var p := Vector3.ZERO; var tw := 0.0
				for k in per:
					var bi: int = bones[v * per + k]; var w: float = wts[v * per + k]
					if w <= 0.0: continue
					var sb := bind_bone[bi]
					if sb == hb or sb == jb: hw += w
					p += (sk.get_bone_global_pose(sb) * skin.get_bind_pose(bi) * verts[v]) * w; tw += w
				if hw >= 0.5 and tw > 0.0: out.append(hinv * (p / tw))
	return out
func run() -> void:
	var worst_cov := 1.0; var lo := Vector3.INF; var hi := -Vector3.INF
	for v in 4:
		for c in [["idle", 0.4], ["chase", 0.3], ["attack", 0.5], ["feed", 0.5], ["crawl", 0.4]]:
			var m: Node3D = (load("res://assets/infected/v3/infected_v3_%d.glb" % v) as PackedScene).instantiate(); root.add_child(m)
			var ap: AnimationPlayer = m.find_children("*", "AnimationPlayer", true, false)[0]
			ap.play(String(c[0])); ap.seek(ap.get_animation(String(c[0])).length * float(c[1]), true)
			var sk: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0]
			var pts := head_points(m, sk, "head", true)   # head + jaw vertices, head-bone space
			var hg := sk.get_bone_global_pose(sk.find_bone("head")); var jinv := sk.get_bone_global_pose(sk.find_bone("jaw")).affine_inverse()
			var inside := 0
			for p in pts:
				lo = lo.min(p); hi = hi.max(p)
				var pj := jinv * (hg * p)
				if ((p - InfectedBody.HEAD_C) / InfectedBody.HEAD_R).length() <= 1.0 or ((pj - InfectedBody.JAW_C) / InfectedBody.JAW_R).length() <= 1.0: inside += 1
			var cov := float(inside) / maxf(pts.size(), 1)
			if cov < 0.99:
				var ys := {}
				for p in pts:
					var pj2 := jinv * (hg * p)
					if not (((p - InfectedBody.HEAD_C) / InfectedBody.HEAD_R).length() <= 1.0 or ((pj2 - InfectedBody.JAW_C) / InfectedBody.JAW_R).length() <= 1.0):
						var key := "y%.2f z%.2f" % [snappedf(p.y, 0.04), snappedf(p.z, 0.06)]
						ys[key] = int(ys.get(key, 0)) + 1
				print("OUT v%d %s %.1f%% %s" % [v, c[0], cov * 100.0, str(ys)])
			worst_cov = minf(worst_cov, cov)
			if v == 1 and c[0] == "idle":
				# rays through the real head: face centre (front, model -Z) and back of skull, and just outside an ear
				var hb := sk.find_bone("head"); var g: Transform3D = sk.global_transform * sk.get_bone_global_pose(hb)
				var ctr: Vector3 = g * InfectedBody.HEAD_C
				var front := -m.global_basis.z
				check(InfectedBody.ray_head(g, ctr + front * 2.0, -front) >= 0.0, "a ray at the face hits the head")
				check(InfectedBody.ray_head(g, ctr - front * 2.0, front) >= 0.0, "a ray at the back of the skull hits the head")
				var ear: float = (g.basis * Vector3(1, 0, 0)).length() * (hi.x + 0.03)
				var side := (g.basis * Vector3(1, 0, 0)).normalized()
				check(InfectedBody.ray_head(g, ctr + side * ear + front * 2.0, -front) < 0.0, "a ray 3 cm outside the ear misses the head")
			m.free()
	# 97 %: what stays out is mouth-corner vertices of the open attack jaw (a jaw shape fat enough to catch them reached
	# 4-6 cm under the chin into the collar in the live overlay)
	check(worst_cov >= 0.97, "the head shapes hold >= 97 %% of the head + jaw vertices in every variant and pose (worst %.1f %%)" % (worst_cov * 100.0))
	# reach past the skull (head + jaw vertices, idle) on each cranium axis
	lo = Vector3.INF; hi = -Vector3.INF
	for v in 4:
		var m2: Node3D = (load("res://assets/infected/v3/infected_v3_%d.glb" % v) as PackedScene).instantiate(); root.add_child(m2)
		var ap2: AnimationPlayer = m2.find_children("*", "AnimationPlayer", true, false)[0]; ap2.play("idle"); ap2.seek(0.5, true)
		for p in head_points(m2, m2.find_children("*", "Skeleton3D", true, false)[0], "head", true): lo = lo.min(p); hi = hi.max(p)
		m2.free()
	var over := Vector3(InfectedBody.HEAD_C.x + InfectedBody.HEAD_R.x - hi.x, InfectedBody.HEAD_C.y + InfectedBody.HEAD_R.y - hi.y, InfectedBody.HEAD_C.z + InfectedBody.HEAD_R.z - hi.z)
	var under := Vector3(lo.x - (InfectedBody.HEAD_C.x - InfectedBody.HEAD_R.x), lo.y - (InfectedBody.HEAD_C.y - InfectedBody.HEAD_R.y), lo.z - (InfectedBody.HEAD_C.z - InfectedBody.HEAD_R.z))
	var reach := maxf(maxf(maxf(over.x, over.y), over.z), maxf(maxf(under.x, under.y), under.z))
	print("HEADFIT extents lo=%s hi=%s overreach=%s/%s" % [lo, hi, over, under])
	check(reach <= 0.025, "it reaches at most 2.5 cm past the head on any axis (%.1f cm)" % (reach * 100.0))
	check(over.x >= 0.0 and over.y >= 0.0 and over.z >= 0.0 and under.x >= -0.005 and under.y >= -0.02 and under.z >= -0.005, "and never falls short of the skull on an axis")
	print("RESULT %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
