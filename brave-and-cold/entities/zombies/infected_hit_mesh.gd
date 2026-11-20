class_name InfectedHitMesh
extends RefCounted
## W21: where a v3 infected can be HIT is its own mesh. Every triangle of the body is given to the bone(s) that move it
## (any vertex weighted >= 0.3 to that bone: joint triangles go to both sides, no gaps when a knee bends), stored
## rigid in that bone's space (bind pose), and loaded as one trimesh per bone into a private physics space. At shot
## time the ray is taken into each bone's live space (only bones whose bounding sphere it passes) and cast against
## that trimesh: the zone is the part of the body the bullet actually meets - parka bulk, hood, hands, boots, the
## open jaw - with no shape filling the gap under the chin or between the arm and the coat.
## The head + jaw meshes are scaled 6 % about their centre: ~7 mm of forgiveness on the kill zone, nowhere else.
## (Replaces the W21 P1 capsules / ellipsoids and the convex-hull try: both filled concavities - the hull under the
## chin read neck shots as headshots, the capsules missed the parka.)
const ZONE := {"head": "head", "jaw": "head", "neck": "neck", "chest": "chest", "spine2": "chest", "shoulder.L": "chest",
	"shoulder.R": "chest", "spine1": "belly", "pelvis": "pelvis", "root": "pelvis", "upperarm.L": "arm", "upperarm.R": "arm",
	"forearm.L": "arm", "forearm.R": "arm", "hand.L": "arm", "hand.R": "arm", "thigh.L": "leg", "thigh.R": "leg",
	"shin.L": "leg", "shin.R": "leg", "foot.L": "leg", "foot.R": "leg", "toe.L": "leg", "toe.R": "leg"}
const SHARE_W := 0.3
const HEAD_GROW := 1.06
const SLOT := 20.0
const SEAM_TIE := 0.015          # metres between the per-bone bodies in the private space
static var _space := RID()
static var _rids: Array[RID] = []   # bodies + shapes, freed by shutdown()
static var _models := {}    # model path -> Array of [bone_name, centre (bone space), radius, slot offset, body RID]
static var _q: PhysicsRayQueryParameters3D
## The kill-zone seam (chin / throat / collar) is decided on the EXACTLY skinned mesh: per model, the head + jaw + neck
## triangles with their vertices' bones and weights; at shot time only the triangles near the ray are skinned.
static var _exact := {}     # model path -> {verts, vb (PackedInt32Array, 4 per vertex, skeleton ids), vw, bind: {bone: Transform3D},
							#  tris: PackedInt32Array (i0,i1,i2), tz: PackedStringArray zone, tc: PackedVector3Array centre in head space, tr: radius}
const EXACT_BONES := ["head", "jaw", "neck"]
const EXACT_CULL := 0.09    # m: how far a neck-skinned triangle's rigid head-space centre can sit from where it is drawn
const EXACT_JAW := 0.05     # m: the same for jaw-skinned ones (the open mouth)

## Build (once per model) the per-bone trimeshes from the glb's skinned mesh. Cheap to call again.
static func warm(model_path: String) -> bool:
	if _models.has(model_path): return not (_models[model_path] as Array).is_empty()
	_models[model_path] = []
	if not ResourceLoader.exists(model_path): return false
	if not _space.is_valid():
		_space = PhysicsServer3D.space_create()
		PhysicsServer3D.space_set_active(_space, true)
		var tree := Engine.get_main_loop() as SceneTree
		if tree and tree.root and not tree.root.tree_exiting.is_connected(shutdown):
			tree.root.tree_exiting.connect(shutdown)
		_q = PhysicsRayQueryParameters3D.new(); _q.hit_back_faces = true; _q.collide_with_areas = false
	var m: Node3D = (load(model_path) as PackedScene).instantiate()
	var sk: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0] if not m.find_children("*", "Skeleton3D", true, false).is_empty() else null
	if sk == null: m.free(); return false
	var per := {}   # bone -> PackedVector3Array (bone-space faces)
	var ex_v := PackedVector3Array(); var ex_b := PackedInt32Array(); var ex_w := PackedFloat32Array(); var ex_bind := {}
	var ex_t := PackedInt32Array(); var ex_z := PackedStringArray()
	var head_b := sk.find_bone("head")
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		if mi.skin == null or mi.mesh == null: continue
		var skin: Skin = mi.skin
		var bind_bone := PackedInt32Array(); var bind_xf: Array[Transform3D] = []
		for i in skin.get_bind_count():
			var bn := skin.get_bind_name(i)
			bind_bone.append(sk.find_bone(bn) if bn != "" else skin.get_bind_bone(i)); bind_xf.append(skin.get_bind_pose(i))
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bones = a[Mesh.ARRAY_BONES]; var wts = a[Mesh.ARRAY_WEIGHTS]; var idx = a[Mesh.ARRAY_INDEX]
			if bones == null or wts == null: continue
			var nper: int = int(bones.size()) / verts.size()
			var n_idx: int = idx.size() if idx != null else verts.size()
			var base := ex_v.size()
			for vi in verts.size():   # every vertex, 4 weights, skeleton bone ids (for exact skinning near the head)
				ex_v.append(verts[vi])
				for k in 4:
					if k < nper:
						var bi0: int = bones[vi * nper + k]
						ex_b.append(bind_bone[bi0]); ex_w.append(float(wts[vi * nper + k]))
						if bind_bone[bi0] >= 0 and not ex_bind.has(bind_bone[bi0]): ex_bind[bind_bone[bi0]] = bind_xf[bi0]
					else:
						ex_b.append(-1); ex_w.append(0.0)
			for f in range(0, n_idx, 3):
				var tri := [idx[f] if idx != null else f, idx[f + 1] if idx != null else f + 1, idx[f + 2] if idx != null else f + 2]
				# primary owner: the bone most of its vertices are dominated by (the part it IS); secondary owners: any
				# other bone weighted >= SHARE_W on one of its vertices (a seam copy that only fills gaps)
				var owners := {}; var votes := {}
				for vi: int in tri:
					var dom := -1; var dw := 0.0
					for k in nper:
						var bi: int = bones[vi * nper + k]; var w: float = wts[vi * nper + k]
						if w >= SHARE_W: owners[bi] = true
						if w > dw: dw = w; dom = bi
					votes[dom] = int(votes.get(dom, 0)) + 1
				var prim := -1; var pv := 0
				for bi: int in votes:
					if int(votes[bi]) > pv: pv = int(votes[bi]); prim = bi
				owners[prim] = true
				var pbn := sk.get_bone_name(bind_bone[prim]) if prim >= 0 and bind_bone[prim] >= 0 else ""
				if pbn in EXACT_BONES or (owners.keys().any(func(o) -> bool: return bind_bone[o] >= 0 and sk.get_bone_name(bind_bone[o]) in ["head", "jaw"])):
					ex_t.append_array([base + tri[0], base + tri[1], base + tri[2]]); ex_z.append(String(ZONE.get(pbn, "neck")))
				for bi: int in owners:
					var b := bind_bone[bi]
					if b < 0: continue
					var key := sk.get_bone_name(b) + ("" if bi == prim else "#2")
					if not per.has(key): per[key] = []
					for vi: int in tri: (per[key] as Array).append(bind_xf[bi] * verts[vi])
	var rows: Array = []
	var slot := 0
	for key: String in per:
		var pts: Array = per[key]
		if pts.size() < 9: continue
		var bn := key.get_slice("#", 0); var secondary := key.ends_with("#2")
		var lo := Vector3.INF; var hi := -Vector3.INF
		for p: Vector3 in pts: lo = lo.min(p); hi = hi.max(p)
		var c := (lo + hi) * 0.5
		var g := HEAD_GROW if ZONE.get(bn, "") == "head" else 1.0
		var fv := PackedVector3Array(); fv.resize(pts.size())
		var r := 0.0
		for i in pts.size():
			var p: Vector3 = c + ((pts[i] as Vector3) - c) * g
			fv[i] = p; r = maxf(r, p.distance_to(c))
		var off := Vector3(SLOT * float(slot % 8), SLOT * float(_models.size()), SLOT * float(slot / 8))
		slot += 1
		var shape := PhysicsServer3D.concave_polygon_shape_create()
		PhysicsServer3D.shape_set_data(shape, {"faces": fv, "backface_collision": true})
		var body := PhysicsServer3D.body_create()
		PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
		PhysicsServer3D.body_add_shape(body, shape)
		PhysicsServer3D.body_set_space(body, _space)
		_rids.append(body); _rids.append(shape)
		PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis(), off))
		rows.append([bn, c, r + 0.01, off, body, secondary])
	# exact-skin data for the head region: rigid head-space centres for culling
	var ex_c := PackedVector3Array(); var ex_r := PackedFloat32Array()
	var hb_bind: Transform3D = ex_bind.get(head_b, Transform3D())
	for t in range(0, ex_t.size(), 3):
		var a0 := hb_bind * ex_v[ex_t[t]]; var a1 := hb_bind * ex_v[ex_t[t + 1]]; var a2 := hb_bind * ex_v[ex_t[t + 2]]
		var cc := (a0 + a1 + a2) / 3.0
		ex_c.append(cc); ex_r.append(maxf(cc.distance_to(a0), maxf(cc.distance_to(a1), cc.distance_to(a2))))
	var hc := Vector3.ZERO; var nh := 0
	for i in ex_z.size():
		if ex_z[i] == "head": hc += ex_c[i]; nh += 1
	hc /= maxf(nh, 1)
	# per-triangle cull slack = how far its rigid head-space centre can drift from the skinned one: ~0 for head-only
	# skin (+ the 6 % grow), the jaw's travel for head/jaw skin, the full neck bend otherwise. Then clusters on a
	# 6 cm head-space grid, so a shot tests ~30 spheres instead of every triangle.
	var jaw_b := sk.find_bone("jaw")
	var cl_map := {}
	for i in ex_c.size():
		var slack := 0.0
		for k in 3:
			var vi: int = ex_t[i * 3 + k]
			for j in 4:
				var bb: int = ex_b[vi * 4 + j]; var ww: float = ex_w[vi * 4 + j]
				if ww <= 0.02 or bb == head_b: continue
				slack = maxf(slack, EXACT_JAW if bb == jaw_b else EXACT_CULL)
		ex_r[i] += slack + 0.012
		var key := Vector3i((ex_c[i] / 0.06).floor())
		if not cl_map.has(key): cl_map[key] = []
		(cl_map[key] as Array).append(i)
	var cl_c := PackedVector3Array(); var cl_r := PackedFloat32Array(); var cl_t: Array[PackedInt32Array] = []
	for key in cl_map:
		var ids: Array = cl_map[key]
		var cc := Vector3.ZERO
		for i: int in ids: cc += ex_c[i]
		cc /= ids.size()
		var rr := 0.0
		for i: int in ids: rr = maxf(rr, cc.distance_to(ex_c[i]) + ex_r[i])
		cl_c.append(cc); cl_r.append(rr); cl_t.append(PackedInt32Array(ids))
	_exact[model_path] = {"v": ex_v, "b": ex_b, "w": ex_w, "bind": ex_bind, "t": ex_t, "z": ex_z, "c": ex_c, "r": ex_r, "head": head_b, "hc": hc,
		"cc": cl_c, "cr": cl_r, "ct": cl_t}
	m.free()
	_models[model_path] = rows
	return not rows.is_empty()

## Nearest body part the ray (unit dir, world) meets within max_t: {t, point, zone, part, bone} or {}.
## bone_ids: per-row skeleton ids from bones_for().
## Frees the private physics space (hooked to root.tree_exiting; safe to call twice).
static func shutdown() -> void:
	for r in _rids:
		PhysicsServer3D.free_rid(r)   # bodies were appended before their shape
	_rids.clear()
	if _space.is_valid():
		PhysicsServer3D.free_rid(_space)
	_space = RID()
	_models.clear(); _exact.clear()


static func ray(sk: Skeleton3D, model_path: String, bone_ids: PackedInt32Array, from: Vector3, dir: Vector3, max_t: float) -> Dictionary:
	var rows: Array = _models.get(model_path, [])
	if rows.is_empty(): return {}
	var state := PhysicsServer3D.space_get_direct_state(_space)
	if state == null: return {}
	var best := {}; var bt := max_t; var best2 := {}; var bt2 := max_t
	var gt := sk.global_transform
	var ex := _exact_head(sk, model_path, from, dir, max_t)   # {} when the ray does not pass the head region
	var use_ex := not ex.has("skip")
	for i in rows.size():
		var b: int = bone_ids[i]
		if b < 0: continue
		var row: Array = rows[i]
		if use_ex and String(row[0]) in EXACT_BONES: continue   # decided exactly below
		var inv := (gt * sk.get_bone_global_pose(b)).affine_inverse()
		var o: Vector3 = inv * from
		var d: Vector3 = inv.basis * dir   # not unit: t along it stays the world distance
		var c: Vector3 = row[1]; var r: float = row[2]
		# the segment of the ray inside the bone's bounding sphere
		var oc := o - c
		var a := d.dot(d); var hb := oc.dot(d); var cc := oc.dot(oc) - r * r
		var disc := hb * hb - a * cc
		if disc < 0.0: continue
		var sq := sqrt(disc)
		var sec: bool = row[5]
		var ta := maxf((-hb - sq) / a, 0.0); var tb := minf((-hb + sq) / a, bt2 if sec else bt)
		if ta >= tb: continue
		var off: Vector3 = row[3]
		_q.from = o + d * ta + off; _q.to = o + d * tb + off
		var hit := state.intersect_ray(_q)
		if hit.is_empty(): continue
		var t := ta + ((hit.position as Vector3) - _q.from).length() / d.length()
		var bn := String(row[0])
		var h := {"t": t, "point": from + dir * t, "zone": String(ZONE.get(bn, "chest")), "part": bn, "bone": b}
		if sec:
			if t < bt2: bt2 = t; best2 = h
		elif t < bt:
			bt = t; best = h
	# a seam copy only wins where it fills a gap the owning parts leave (a bent knee / elbow / armpit), not on a tie
	if not best2.is_empty() and (best.is_empty() or bt2 < bt - SEAM_TIE): best = best2; bt = bt2
	if use_ex and ex.has("t") and float(ex.t) <= bt: return ex
	return best

## The head region, exactly skinned where the ray passes: {t, point, zone, part, bone}, {} (passes the region, no
## hit), or {"skip": true} (the ray is nowhere near the head - the rigid meshes decide alone).
static func _exact_head(sk: Skeleton3D, model_path: String, from: Vector3, dir: Vector3, max_t: float) -> Dictionary:
	var e: Dictionary = _exact.get(model_path, {})
	if e.is_empty(): return {"skip": true}
	var hb: int = e.head
	var hg := sk.global_transform * sk.get_bone_global_pose(hb)
	var inv := hg.affine_inverse()
	var o: Vector3 = inv * from; var d: Vector3 = inv.basis * dir
	var dl := d.length(); var du := d / dl
	var cs: PackedVector3Array = e.c; var rs: PackedFloat32Array = e.r
	# head-region bounding test: the ray within ~35 cm of the head-space origin
	var oc0 := o - Vector3(0, 0.08, 0)
	var tc0 := clampf(-oc0.dot(du), 0.0, max_t * dl)
	if (oc0 + du * tc0).length() > 0.35: return {"skip": true}
	var cand := PackedInt32Array()
	var ccs: PackedVector3Array = e.cc; var crs: PackedFloat32Array = e.cr; var cts: Array[PackedInt32Array] = e.ct
	for k in ccs.size():
		var wk := ccs[k] - o
		var tk := wk.dot(du)
		if tk < -crs[k] or (wk - du * tk).length() > crs[k]: continue
		for i in cts[k]:
			var w := cs[i] - o
			var tp := w.dot(du)
			if tp < -rs[i]: continue
			if (w - du * tp).length() <= rs[i]: cand.append(i)
	if cand.is_empty(): return {}
	# skin only the candidates' vertices
	var vv: PackedVector3Array = e.v; var vb: PackedInt32Array = e.b; var vw: PackedFloat32Array = e.w; var bind: Dictionary = e.bind
	var tris: PackedInt32Array = e.t; var zs: PackedStringArray = e.z
	var gt := sk.global_transform
	var mats := {}
	var cache := {}
	var best_t := max_t; var best_i := -1
	var hcw: Vector3 = hg * (e.hc as Vector3)
	for ci in cand:
		var grow := HEAD_GROW if zs[ci] == "head" else 1.0   # the kill zone's ~7 mm of forgiveness
		var pw: Array[Vector3] = []
		for k in 3:
			var vi: int = tris[ci * 3 + k]
			if cache.has(vi): pw.append(hcw + ((cache[vi] as Vector3) - hcw) * grow); continue
			var p := Vector3.ZERO; var tw := 0.0
			for j in 4:
				var b: int = vb[vi * 4 + j]; var w: float = vw[vi * 4 + j]
				if b < 0 or w <= 0.0: continue
				if not mats.has(b): mats[b] = gt * sk.get_bone_global_pose(b) * (bind[b] as Transform3D)
				p += (mats[b] as Transform3D) * vv[vi] * w; tw += w
			p /= maxf(tw, 1e-6); cache[vi] = p; pw.append(hcw + (p - hcw) * grow)
		var t := _tri(from, dir, pw[0], pw[1], pw[2])
		if t >= 0.0 and t < best_t: best_t = t; best_i = ci
	if best_i < 0: return {}
	var zn := zs[best_i]
	return {"t": best_t, "point": from + dir * best_t, "zone": zn, "part": "head" if zn == "head" else "neck", "bone": hb}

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

static func bones_for(sk: Skeleton3D, model_path: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	for row: Array in _models.get(model_path, []): out.append(sk.find_bone(String(row[0])))
	return out
