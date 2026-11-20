class_name InfectedHitMesh
extends RefCounted
## W21: where a v3 infected can be HIT is its own mesh, skinned exactly like the GPU draws it - no proxy shape.
## Per model (once): every vertex with its 4 bones / weights and its position in each of those bones' spaces, every
## triangle with its zone (the majority of its vertices' dominant bones - the same rule the truth tests use) and a
## culling sphere carried rigidly by its primary bone, grown by how far that triangle can drift from rigid in any clip
## pose (measured offline, data/infected_hit_slack.json; a quick in-game sample when the cache is stale) + a margin
## for the posture layer / ragdolls. At shot time: the ray is taken into each bone's live space, culled against
## per-bone clusters, the surviving triangles are sorted by their earliest possible t and only those are skinned and
## tested (Moller-Trumbore) until none can beat the nearest hit.
## No forgiveness anywhere: the head is exactly the drawn head (the 6 % grow read as 1-2 cm outside it on the GPU test).
## (Replaces W21 P1 capsules / ellipsoids, the convex-hull try, and the P5a rigid per-bone trimeshes: a rigid
## shoulder sat 2-3 cm proud of the skinned collar on a hunched walker and ate shots at its face.)
const ZONE := {"head": "head", "jaw": "head", "neck": "neck", "chest": "chest", "spine2": "chest", "shoulder.L": "chest",
	"shoulder.R": "chest", "spine1": "belly", "pelvis": "pelvis", "root": "pelvis", "upperarm.L": "arm", "upperarm.R": "arm",
	"forearm.L": "arm", "forearm.R": "arm", "hand.L": "arm", "hand.R": "arm", "thigh.L": "leg", "thigh.R": "leg",
	"shin.L": "leg", "shin.R": "leg", "foot.L": "leg", "foot.R": "leg", "toe.L": "leg", "toe.R": "leg"}
const HEAD_GROW := 1.0           # W21: exact (was 1.06 = ~1-2 cm of headshot outside the drawn head; GPU perimeter test)
const CELL := 0.07                # m: cluster grid in bone space
const SLACK_K := 1.25             # measured clip drift x this ...
const SLACK_MARGIN := 0.025       # ... + this (posture layer, get-up blends, ragdoll poses are not clips)
const SLACK_CACHE := "res://data/infected_hit_slack.json"
const QUICK_FRAMES := 2           # per clip, when the offline cache does not match the model
static var _data := {}            # model path -> Dictionary (see warm)
static var _slack_cache = null

## Build (once per model). Cheap to call again. false when the model has no skinned mesh.
static func warm(model_path: String) -> bool:
	if _data.has(model_path): return not (_data[model_path] as Dictionary).is_empty()
	_data[model_path] = {}
	var m: Node3D = (load(model_path) as PackedScene).instantiate()
	var sks := m.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty(): m.free(); return false
	var sk: Skeleton3D = sks[0]
	var nb := sk.get_bone_count()
	var names := PackedStringArray()
	for b in nb: names.append(sk.get_bone_name(b))
	var vv := PackedVector3Array()           # mesh-space vertex
	var vb := PackedInt32Array()             # 4 per vertex: skeleton bone (-1 none)
	var vw := PackedFloat32Array()           # 4 per vertex: normalised weight
	var vp := PackedVector3Array()           # 4 per vertex: the vertex in that bone's space (bind * v)
	var bind := {}                           # skeleton bone -> bind Transform3D
	var tri := PackedInt32Array()
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		if mi.skin == null or mi.mesh == null: continue
		var skin: Skin = mi.skin
		var bind_bone := PackedInt32Array(); var bind_xf: Array[Transform3D] = []
		for i in skin.get_bind_count():
			var bn := skin.get_bind_name(i)
			bind_bone.append(sk.find_bone(bn) if bn != "" else skin.get_bind_bone(i)); bind_xf.append(skin.get_bind_pose(i))
			if bind_bone[i] >= 0 and not bind.has(bind_bone[i]): bind[bind_bone[i]] = bind_xf[i]
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bones = a[Mesh.ARRAY_BONES]; var wts = a[Mesh.ARRAY_WEIGHTS]; var idx = a[Mesh.ARRAY_INDEX]
			if bones == null or wts == null: continue
			var nper: int = int(bones.size()) / verts.size()
			var base := vv.size()
			for vi in verts.size():
				vv.append(verts[vi])
				var tw := 0.0
				for k in mini(nper, 4): tw += float(wts[vi * nper + k])
				for k in 4:
					var bi0: int = int(bones[vi * nper + k]) if k < nper else -1
					var w0: float = float(wts[vi * nper + k]) if k < nper else 0.0
					if bi0 < 0 or w0 <= 0.0 or bind_bone[bi0] < 0:
						vb.append(-1); vw.append(0.0); vp.append(Vector3.ZERO)
					else:
						vb.append(bind_bone[bi0]); vw.append(w0 / maxf(tw, 1e-6)); vp.append(bind_xf[bi0] * verts[vi])
			var n_idx: int = idx.size() if idx != null else verts.size()
			for f in n_idx:
				tri.append(base + (int(idx[f]) if idx != null else f))
	if tri.is_empty(): m.free(); return false
	var nt := tri.size() / 3
	# per vertex: dominant bone; per triangle: zone / part (truth rule) and primary bone (cull space)
	var dom := PackedInt32Array(); dom.resize(vv.size())
	for vi in vv.size():
		var best := -1; var bw := 0.0
		for k in 4:
			if vw[vi * 4 + k] > bw: bw = vw[vi * 4 + k]; best = vb[vi * 4 + k]
		dom[vi] = best
	var tz := PackedStringArray(); var tpart := PackedStringArray(); var tprim := PackedInt32Array()
	tz.resize(nt); tpart.resize(nt); tprim.resize(nt)
	for t in nt:
		var d0 := dom[tri[t * 3]]; var d1 := dom[tri[t * 3 + 1]]; var d2 := dom[tri[t * 3 + 2]]
		var z0 := zone_of(names[d0]); var z1 := zone_of(names[d1]); var z2 := zone_of(names[d2])
		var zn := z0 if (z0 == z1 or z0 == z2) else z1
		tz[t] = zn
		tpart[t] = names[d0] if z0 == zn else (names[d1] if z1 == zn else names[d2])
		tprim[t] = d0 if (d0 == d1 or d0 == d2) else d1
	var head_b := sk.find_bone("head")
	var hc := Vector3.ZERO; var nh := 0   # head-space centre of the head-zone triangles (grow pivot)
	var hbind: Transform3D = bind.get(head_b, Transform3D())
	for t in nt:
		if tz[t] != "head": continue
		hc += hbind * vv[tri[t * 3]]; nh += 1
	hc /= maxf(nh, 1)
	# drift slack: offline cache when it matches this mesh, else a quick in-game sample
	var slack := _cached_slack(model_path, vv.size(), nt)
	if slack.is_empty():
		push_warning("InfectedHitMesh: no slack cache for %s - sampling %d frames per clip" % [model_path, QUICK_FRAMES])
		slack = compute_slack(m, sk, vv, vb, vw, vp, bind, tri, tprim, QUICK_FRAMES)
	# culling spheres in the primary bone's space, clustered per bone
	var per_bone := {}   # bone -> {cell: Array of tri}
	var tc := PackedVector3Array(); tc.resize(nt); var tr := PackedFloat32Array(); tr.resize(nt)
	# rigid triangles (every vertex weighted only to the primary bone) are exact in that bone's space in ANY pose -
	# posture layer and ragdolls included: tested there directly, no skinning, no margin (head ones pre-grown)
	var rig := PackedByteArray(); rig.resize(nt); var rv := PackedVector3Array(); rv.resize(nt * 3)
	var hc_mesh := hbind.affine_inverse() * hc
	for t in nt:
		var p := tprim[t]
		var bx: Transform3D = bind.get(p, Transform3D())
		var a0 := bx * vv[tri[t * 3]]; var a1 := bx * vv[tri[t * 3 + 1]]; var a2 := bx * vv[tri[t * 3 + 2]]
		var c := (a0 + a1 + a2) / 3.0
		var r := maxf(c.distance_to(a0), maxf(c.distance_to(a1), c.distance_to(a2)))
		var rigid := true
		for k in 3:
			var vi: int = tri[t * 3 + k]; var wp := 0.0
			for j in 4:
				if vb[vi * 4 + j] == p: wp += vw[vi * 4 + j]
			if wp < 0.999: rigid = false
		if rigid:
			rig[t] = 1
			var g := HEAD_GROW if tz[t] == "head" else 1.0
			var hcp := bx * hc_mesh
			rv[t * 3] = hcp + (a0 - hcp) * g; rv[t * 3 + 1] = hcp + (a1 - hcp) * g; rv[t * 3 + 2] = hcp + (a2 - hcp) * g
			c = (rv[t * 3] + rv[t * 3 + 1] + rv[t * 3 + 2]) / 3.0
			r = maxf(c.distance_to(rv[t * 3]), maxf(c.distance_to(rv[t * 3 + 1]), c.distance_to(rv[t * 3 + 2]))) + 0.001
		else:
			r += slack[t] * SLACK_K + SLACK_MARGIN
			if tz[t] == "head":   # the grow moves it (HEAD_GROW - 1) x its distance from the head centre
				var hm := (hbind * vv[tri[t * 3]] + hbind * vv[tri[t * 3 + 1]] + hbind * vv[tri[t * 3 + 2]]) / 3.0
				r += (HEAD_GROW - 1.0) * (hm.distance_to(hc) + r) + 0.003
		tc[t] = c; tr[t] = r
		if not per_bone.has(p): per_bone[p] = {}
		var cells: Dictionary = per_bone[p]
		var key := Vector3i((c / CELL).floor())
		if not cells.has(key): cells[key] = []
		(cells[key] as Array).append(t)
	var rows: Array = []   # [bone, sphere c, sphere r, cluster c, cluster r, cluster tris]
	for p: int in per_bone:
		var cl_c := PackedVector3Array(); var cl_r := PackedFloat32Array(); var cl_t: Array[PackedInt32Array] = []
		var lo := Vector3.INF; var hi := -Vector3.INF
		for key in per_bone[p]:
			var ids: Array = per_bone[p][key]
			var cc := Vector3.ZERO
			for t: int in ids: cc += tc[t]
			cc /= ids.size()
			var rr := 0.0
			for t: int in ids: rr = maxf(rr, cc.distance_to(tc[t]) + tr[t])
			cl_c.append(cc); cl_r.append(rr); cl_t.append(PackedInt32Array(ids))
			lo = lo.min(cc - Vector3.ONE * rr); hi = hi.max(cc + Vector3.ONE * rr)
		var sc := (lo + hi) * 0.5; var sr := 0.0
		for k in cl_c.size(): sr = maxf(sr, sc.distance_to(cl_c[k]) + cl_r[k])
		rows.append([p, sc, sr, cl_c, cl_r, cl_t])
	_data[model_path] = {"names": names, "v": vv, "vb": vb, "vw": vw, "vp": vp, "t": tri, "tz": tz, "tpart": tpart,
		"tc": tc, "tr": tr, "rig": rig, "rv": rv, "rows": rows, "pelvis": sk.find_bone("pelvis"), "head": head_b, "hc": hc, "nb": nb}
	m.free()
	return true

static func zone_of(bn: String) -> String: return String(ZONE.get(bn, "chest"))

## Live skeleton ids for the model's bones (same rig, but looked up by name).
static func bones_for(sk: Skeleton3D, model_path: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	var e: Dictionary = _data.get(model_path, {})
	for bn in (e.get("names", PackedStringArray()) as PackedStringArray): out.append(sk.find_bone(bn))
	return out

## Nearest part of the skinned mesh the ray (unit dir, world) meets within max_t: {t, point, zone, part, bone} or {}.
## world: optional per-skeleton-bone world transforms that override the skeleton's pose (a simulating ragdoll).
static func ray(sk: Skeleton3D, model_path: String, bone_ids: PackedInt32Array, from: Vector3, dir: Vector3, max_t: float,
		world: Array[Transform3D] = []) -> Dictionary:
	var e: Dictionary = _data.get(model_path, {})
	if e.is_empty(): return {}
	var gt := sk.global_transform
	var nb: int = e.nb
	# whole body first (one bone): the ray must pass within 1.3 m of the pelvis - standing, lying or crawling, no part
	# of the body reaches further. A near-miss in a crowd then costs ~5 us, not 25 bone transforms.
	var pel: int = e.get("pelvis", -1)
	if pel >= 0 and pel < bone_ids.size() and bone_ids[pel] >= 0:
		var pc: Vector3 = world[bone_ids[pel]].origin if bone_ids[pel] < world.size() else gt * sk.get_bone_global_pose(bone_ids[pel]).origin
		var w0 := pc - from
		var t0 := clampf(w0.dot(dir), 0.0, max_t)
		if (w0 - dir * t0).length_squared() > 1.69: return {}
	var G: Array[Transform3D] = []; G.resize(nb)
	var have := PackedByteArray(); have.resize(nb)
	var tc: PackedVector3Array = e.tc; var tr: PackedFloat32Array = e.tr
	var rows: Array = e.rows
	var cl: Array[Vector3] = []          # (earliest t, row, cluster) of every cluster the ray passes
	var ro: Array[Vector3] = []; var rd: Array[Vector3] = []; var rl := PackedFloat32Array()   # per row: ray in bone space
	ro.resize(rows.size()); rd.resize(rows.size()); rl.resize(rows.size())
	for ri in rows.size():
		var row: Array = rows[ri]
		var p: int = row[0]
		var lb := bone_ids[p] if p < bone_ids.size() else -1
		if lb < 0: continue
		var g := world[lb] if lb < world.size() else gt * sk.get_bone_global_pose(lb)
		G[p] = g; have[p] = 1
		var inv := g.affine_inverse()
		var o: Vector3 = inv * from; var d: Vector3 = inv.basis * dir
		var dl := d.length(); var du := d / dl
		var tmax := max_t * dl
		var w0: Vector3 = (row[1] as Vector3) - o
		var t0 := w0.dot(du); var r0: float = row[2]
		if t0 < -r0 or t0 > tmax + r0 or (w0 - du * t0).length_squared() > r0 * r0: continue
		ro[ri] = o; rd[ri] = du; rl[ri] = dl
		var cc: PackedVector3Array = row[3]; var cr: PackedFloat32Array = row[4]
		for k in cc.size():
			var wk := cc[k] - o
			var tk := wk.dot(du); var rk := cr[k]
			if tk < -rk or tk > tmax + rk or (wk - du * tk).length_squared() > rk * rk: continue
			cl.append(Vector3((tk - rk) / dl, ri, k))
	if cl.is_empty(): return {}
	cl.sort()
	var vb: PackedInt32Array = e.vb; var vw: PackedFloat32Array = e.vw
	var vp: PackedVector3Array = e.vp; var tri: PackedInt32Array = e.t; var tz: PackedStringArray = e.tz
	var rig: PackedByteArray = e.rig; var rv: PackedVector3Array = e.rv
	var cache := {}
	var head_b: int = e.head
	var hcw := Vector3.INF
	var best_t := max_t; var best := -1
	for cv in cl:
		if cv.x > best_t: break   # every triangle of this (and every later) cluster starts beyond the nearest hit
		var ri := int(cv.y)
		var o: Vector3 = ro[ri]; var du: Vector3 = rd[ri]; var dl: float = rl[ri]
		var ctl: Array = (rows[ri] as Array)[5]
		var tl: PackedInt32Array = ctl[int(cv.z)]
		for t in tl:
			var w := tc[t] - o
			var tp := w.dot(du); var rt := tr[t]
			if (tp - rt) / dl > best_t or tp < -rt or (w - du * tp).length_squared() > rt * rt: continue
			if rig[t]:
				var tb := _tri(o, du, rv[t * 3], rv[t * 3 + 1], rv[t * 3 + 2])
				if tb >= 0.0 and tb / dl < best_t: best_t = tb / dl; best = t
				continue
			var pw: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
			for k in 3:
				var vi: int = tri[t * 3 + k]
				if cache.has(vi): pw[k] = cache[vi]; continue
				var s := Vector3.ZERO
				for j in 4:
					var b: int = vb[vi * 4 + j]
					if b < 0: continue
					if not have[b]:
						var lb2 := bone_ids[b] if b < bone_ids.size() else -1
						G[b] = (world[lb2] if lb2 < world.size() else gt * sk.get_bone_global_pose(lb2)) if lb2 >= 0 else gt; have[b] = 1
					s += (G[b] * vp[vi * 4 + j]) * vw[vi * 4 + j]
				cache[vi] = s; pw[k] = s
			if tz[t] == "head" and head_b >= 0:
				if hcw == Vector3.INF:
					if not have[head_b]:
						G[head_b] = world[bone_ids[head_b]] if bone_ids[head_b] < world.size() else gt * sk.get_bone_global_pose(bone_ids[head_b]); have[head_b] = 1
					hcw = G[head_b] * (e.hc as Vector3)
				for k in 3: pw[k] = hcw + (pw[k] - hcw) * HEAD_GROW
			var th := _tri(from, dir, pw[0], pw[1], pw[2])
			if th >= 0.0 and th < best_t: best_t = th; best = t
	if best < 0: return {}
	var part := String((e.tpart as PackedStringArray)[best])
	return {"t": best_t, "point": from + dir * best_t, "zone": tz[best], "part": part, "bone": sk.find_bone(part)}

## Moller-Trumbore, both faces: distance along d (unit) or -1.
static func _tri(o: Vector3, d: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var e1 := b - a; var e2 := c - a
	var pv := d.cross(e2); var det := e1.dot(pv)
	if absf(det) < 1e-10: return -1.0
	var inv := 1.0 / det
	var tv := o - a
	var u := tv.dot(pv) * inv
	if u < 0.0 or u > 1.0: return -1.0
	var qv := tv.cross(e1)
	var v := d.dot(qv) * inv
	if v < 0.0 or u + v > 1.0: return -1.0
	var t := e2.dot(qv) * inv
	return t if t >= 0.0 else -1.0

## Per triangle: the most any of its vertices sits away from where its primary bone would carry it rigidly, over
## every clip of the model's AnimationPlayer sampled at `frames` points (poses composed from the tracks; no tree).
static func compute_slack(m: Node3D, sk: Skeleton3D, vv: PackedVector3Array, vb: PackedInt32Array, vw: PackedFloat32Array,
		vp: PackedVector3Array, bind: Dictionary, tri: PackedInt32Array, tprim: PackedInt32Array, frames: int) -> PackedFloat32Array:
	var nt := tri.size() / 3
	var out := PackedFloat32Array(); out.resize(nt)
	var nb := sk.get_bone_count()
	var rest: Array[Transform3D] = []; var par := PackedInt32Array()
	for b in nb: rest.append(sk.get_bone_rest(b)); par.append(sk.get_bone_parent(b))
	# rigid positions in each triangle's primary bone space
	var rp := PackedVector3Array(); rp.resize(nt * 3)
	for t in nt:
		var bx: Transform3D = bind.get(tprim[t], Transform3D())
		for k in 3: rp[t * 3 + k] = bx * vv[tri[t * 3 + k]]
	var aps := m.find_children("*", "AnimationPlayer", true, false)
	if aps.is_empty(): return out
	var ap: AnimationPlayer = aps[0]
	for an in ap.get_animation_list():
		var anim := ap.get_animation(an)
		var tracks := []   # [type, track, bone]
		for ti in anim.get_track_count():
			var bname := String(anim.track_get_path(ti).get_concatenated_subnames())
			var b := sk.find_bone(bname)
			if b < 0: continue
			var ty := anim.track_get_type(ti)
			if ty in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]: tracks.append([ty, ti, b])
		if tracks.is_empty(): continue
		for fi in frames:
			var at := anim.length * (float(fi) + 0.5) / float(frames)
			var pos: Array[Vector3] = []; var rot: Array[Quaternion] = []; var scl: Array[Vector3] = []
			for b in nb: pos.append(rest[b].origin); rot.append(rest[b].basis.get_rotation_quaternion()); scl.append(rest[b].basis.get_scale())
			for tk: Array in tracks:
				match int(tk[0]):
					Animation.TYPE_POSITION_3D: pos[tk[2]] = anim.position_track_interpolate(tk[1], at)
					Animation.TYPE_ROTATION_3D: rot[tk[2]] = anim.rotation_track_interpolate(tk[1], at)
					Animation.TYPE_SCALE_3D: scl[tk[2]] = anim.scale_track_interpolate(tk[1], at)
			var G: Array[Transform3D] = []; G.resize(nb)
			for b in nb:   # parents come first in these rigs
				var loc := Transform3D(Basis(rot[b]).scaled(scl[b]), pos[b])
				G[b] = G[par[b]] * loc if par[b] >= 0 else loc
			var S := PackedVector3Array(); S.resize(vv.size())
			for vi in vv.size():
				var s := Vector3.ZERO
				for j in 4:
					var b: int = vb[vi * 4 + j]
					if b >= 0: s += (G[b] * vp[vi * 4 + j]) * vw[vi * 4 + j]
				S[vi] = s
			for t in nt:
				var g: Transform3D = G[tprim[t]]
				var dv := 0.0
				for k in 3: dv = maxf(dv, S[tri[t * 3 + k]].distance_to(g * rp[t * 3 + k]))
				if dv > out[t]: out[t] = dv
	return out

static func _cached_slack(model_path: String, nv: int, nt: int) -> PackedFloat32Array:
	if _slack_cache == null:
		_slack_cache = {}
		if FileAccess.file_exists(SLACK_CACHE):
			var j = JSON.parse_string(FileAccess.get_file_as_string(SLACK_CACHE))
			if j is Dictionary: _slack_cache = j
	var rec = (_slack_cache as Dictionary).get(model_path)
	if not (rec is Dictionary) or int(rec.get("verts", -1)) != nv or int(rec.get("tris", -1)) != nt: return PackedFloat32Array()
	var mm: Array = rec.get("slack_mm", [])
	if mm.size() != nt: return PackedFloat32Array()
	var out := PackedFloat32Array(); out.resize(nt)
	for t in nt: out[t] = float(mm[t]) * 0.001
	return out

## Offline: the slack cache record for one model (tests/visual/gen_hit_slack.gd writes data/infected_hit_slack.json).
static func slack_record(model_path: String, frames: int) -> Dictionary:
	_data.erase(model_path)
	_slack_cache = {}   # no cache: warm() takes the quick sample, measured properly below
	if not warm(model_path): return {}
	var e: Dictionary = _data[model_path]
	var m2: Node3D = (load(model_path) as PackedScene).instantiate()
	var sk2: Skeleton3D = m2.find_children("*", "Skeleton3D", true, false)[0]
	var tri: PackedInt32Array = e.t
	var nt := tri.size() / 3
	# primary bones again (by part dominance as in warm)
	var tprim := PackedInt32Array(); tprim.resize(nt)
	var vb: PackedInt32Array = e.vb; var vw: PackedFloat32Array = e.vw
	var dom := PackedInt32Array(); dom.resize((e.v as PackedVector3Array).size())
	for vi in dom.size():
		var best := -1; var bw := 0.0
		for k in 4:
			if vw[vi * 4 + k] > bw: bw = vw[vi * 4 + k]; best = vb[vi * 4 + k]
		dom[vi] = best
	for t in nt:
		var d0 := dom[tri[t * 3]]; var d1 := dom[tri[t * 3 + 1]]
		tprim[t] = d0 if (d0 == d1 or d0 == dom[tri[t * 3 + 2]]) else d1
	var bind := {}
	for mi: MeshInstance3D in m2.find_children("*", "MeshInstance3D", true, false):
		if mi.skin == null: continue
		for i in mi.skin.get_bind_count():
			var b := sk2.find_bone(mi.skin.get_bind_name(i))
			if b >= 0 and not bind.has(b): bind[b] = mi.skin.get_bind_pose(i)
	var sl := compute_slack(m2, sk2, e.v, vb, vw, e.vp, bind, tri, tprim, frames)
	m2.free()
	var mm := []
	for t in nt: mm.append(int(ceil(sl[t] * 1000.0)))
	_data.erase(model_path); _slack_cache = null
	return {"verts": (e.v as PackedVector3Array).size(), "tris": nt, "frames": frames, "slack_mm": mm}

static func shutdown() -> void:   # (nothing server-side any more; kept for callers)
	_data.clear()
