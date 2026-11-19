extends SceneTree
## W21 head-fit audit: CPU-skin the v3 infected meshes, take every vertex mostly weighted to head / jaw (incl. hats,
## hair), express it in head-bone space and fit the head capsule to it. Prints, per variant and pose, the vertex
## extents and how well the InfectedBody head row covers them (coverage %, overreach).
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
	var row: Array = []
	for r: Array in InfectedBody.ROWS:
		if r[0] == "head": row = r
	print("ROW head r=%.3f h=%.3f c=%.3f" % [row[2], row[3], row[4]])
	var all := PackedVector3Array()
	for v in 4:
		for c in [["idle", 0.4], ["chase", 0.3], ["attack", 0.5]]:
			var m: Node3D = (load("res://assets/infected/v3/infected_v3_%d.glb" % v) as PackedScene).instantiate(); root.add_child(m)
			var ap: AnimationPlayer = m.find_children("*", "AnimationPlayer", true, false)[0]
			ap.play(String(c[0])); ap.seek(ap.get_animation(String(c[0])).length * float(c[1]), true)
			var sk: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0]
			var pts := head_points(m, sk)
			var lo := Vector3.INF; var hi := -Vector3.INF; var rmax := 0.0
			var inside := 0; var cov_pad := 0
			var half: float = float(row[3]) * 0.5 - float(row[2])
			for p in pts:
				lo = lo.min(p); hi = hi.max(p); rmax = maxf(rmax, Vector2(p.x, p.z).length())
				var y := clampf(p.y, float(row[4]) - half, float(row[4]) + half)
				var d := p.distance_to(Vector3(0, y, 0))
				if d <= float(row[2]): inside += 1
				if d <= float(row[2]) + InfectedBody.PAD_HEAD: cov_pad += 1
			print("FIT v%d %s n=%d y=[%.3f..%.3f] x=[%.3f..%.3f] z=[%.3f..%.3f] rmax_xz=%.3f in_cap=%.0f%% in_padded=%.0f%%" % [v, c[0], pts.size(), lo.y, hi.y, lo.x, hi.x, lo.z, hi.z, rmax, 100.0 * inside / maxf(pts.size(), 1), 100.0 * cov_pad / maxf(pts.size(), 1)])
			all.append_array(pts)
			m.free()
	# ellipsoid fit: box centre, half extents, then the scale that encloses every vertex (and the 99th percentile)
	var lo := Vector3.INF; var hi := -Vector3.INF
	for p in all: lo = lo.min(p); hi = hi.max(p)
	var c := (lo + hi) * 0.5; var r := (hi - lo) * 0.5
	var ks: Array = []
	for p in all: ks.append(((p - c) / r).length())
	ks.sort()
	print("ELLIPSOID_HEAD centre=%s radii=%s k_max=%.3f k_p99=%.3f k_p95=%.3f" % [c, r, ks[-1], ks[int(ks.size() * 0.99)], ks[int(ks.size() * 0.95)]])
	var jall := PackedVector3Array()
	for v in 4:
		for cc in [["idle", 0.4], ["chase", 0.3], ["attack", 0.5], ["feed", 0.5], ["crawl", 0.4]]:
			var m: Node3D = (load("res://assets/infected/v3/infected_v3_%d.glb" % v) as PackedScene).instantiate(); root.add_child(m)
			var ap: AnimationPlayer = m.find_children("*", "AnimationPlayer", true, false)[0]
			ap.play(String(cc[0])); ap.seek(ap.get_animation(String(cc[0])).length * float(cc[1]), true)
			var sk: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0]
			jall.append_array(head_points(m, sk, "jaw")); m.free()
	var jl := Vector3.INF; var jh := -Vector3.INF
	for p in jall: jl = jl.min(p); jh = jh.max(p)
	var jc := (jl + jh) * 0.5; var jr := (jh - jl) * 0.5
	var jk: Array = []
	for p in jall: jk.append(((p - jc) / jr).length())
	jk.sort()
	print("ELLIPSOID_JAW n=%d centre=%s radii=%s k_max=%.3f k_p99=%.3f" % [jall.size(), jc, jr, jk[-1], jk[int(jk.size() * 0.99)]])
	quit(0)
