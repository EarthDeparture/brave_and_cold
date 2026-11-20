class_name HitTruth
extends RefCounted
## Test helper: the ground truth of what a bullet meets on a v3 infected - its mesh CPU-skinned in the current pose,
## triangles grouped by zone (their vertices' dominant bone), as world-space face lists, and static trimesh bodies
## on layer 21 to raycast against.
const LAYER := 1 << 30   # (layer 21 is taken in the game world)
static func zone_of(bn: String) -> String: return String(InfectedHitMesh.ZONE.get(bn, "chest"))

## {zone: PackedVector3Array faces (world)}, plus "_lo" / "_hi" bounds.
static func faces(m: Node3D, sk: Skeleton3D) -> Dictionary:
	var lo := Vector3.INF; var hi := -Vector3.INF
	var faces := {}   # zone -> PackedVector3Array
	var gt := sk.global_transform
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		if mi.skin == null or mi.mesh == null: continue
		var skin: Skin = mi.skin
		var bind_bone := PackedInt32Array()
		for i in skin.get_bind_count():
			var bn := skin.get_bind_name(i)
			bind_bone.append(sk.find_bone(bn) if bn != "" else skin.get_bind_bone(i))
		var pose := []
		for b in sk.get_bone_count(): pose.append(sk.get_bone_global_pose(b))
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bones = a[Mesh.ARRAY_BONES]; var wts = a[Mesh.ARRAY_WEIGHTS]
			var idx = a[Mesh.ARRAY_INDEX]
			var nper: int = int(bones.size()) / verts.size()
			var wp := PackedVector3Array(); wp.resize(verts.size())
			var dom := PackedInt32Array(); dom.resize(verts.size())
			for vi in verts.size():
				var p := Vector3.ZERO; var tw := 0.0; var best := -1; var bw := 0.0
				for k in nper:
					var bi: int = bones[vi * nper + k]; var w: float = wts[vi * nper + k]
					if w <= 0.0: continue
					p += ((pose[bind_bone[bi]] as Transform3D) * skin.get_bind_pose(bi) * verts[vi]) * w; tw += w
					if w > bw: bw = w; best = bind_bone[bi]
				wp[vi] = gt * (p / maxf(tw, 1e-6)); dom[vi] = best
				lo = lo.min(wp[vi]); hi = hi.max(wp[vi])
			var n_idx: int = idx.size() if idx != null else verts.size()
			for f in range(0, n_idx, 3):
				var i0: int = idx[f] if idx != null else f
				var i1: int = idx[f + 1] if idx != null else f + 1
				var i2: int = idx[f + 2] if idx != null else f + 2
				var zs := [zone_of(sk.get_bone_name(dom[i0])), zone_of(sk.get_bone_name(dom[i1])), zone_of(sk.get_bone_name(dom[i2]))]
				var zn: String = zs[0] if zs[0] == zs[1] or zs[0] == zs[2] else zs[1]
				if not faces.has(zn): faces[zn] = PackedVector3Array()
				var arr: PackedVector3Array = faces[zn]; arr.append(wp[i0]); arr.append(wp[i1]); arr.append(wp[i2]); faces[zn] = arr
	faces["_lo"] = lo; faces["_hi"] = hi
	return faces

## Static trimesh bodies (layer 21) for faces(); returns {instance_id: zone}. Caller frees them (name "HitTruth").
static func bodies(parent: Node, fz: Dictionary) -> Dictionary:
	var out := {}
	for zn in fz:
		if String(zn).begins_with("_"): continue
		var sb := StaticBody3D.new(); sb.collision_layer = HitTruth.LAYER; sb.collision_mask = 0; sb.name = "HitTruth"
		var cs := CollisionShape3D.new(); var sh := ConcavePolygonShape3D.new(); sh.backface_collision = true; sh.set_faces(fz[zn]); cs.shape = sh
		sb.add_child(cs); parent.add_child(sb); out[sb.get_instance_id()] = zn
	return out
