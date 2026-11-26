class_name InfectedBody
extends RefCounted
## W21: the single bone-capsule table of an infected (v3 rig, 24 bones, model faces -Z, bone +Y along its length).
## It drives hit zones (posed from the live skeleton at shot time), the ragdoll (PhysicalBone3D bodies built from the
## same rows) and wound placement, so the part you hit, the wound and the part that flies are always the same part.
## Row: [body name, bone, capsule radius, capsule height (with caps), centre along bone +Y, horizontal (capsule across
## X instead of along the bone), mass kg, zone, joint, joint params]
##   joint "cone": [swing_deg, twist_deg]   joint "hinge": [lower_deg, upper_deg] ANATOMICAL bend of the bone about its
##   parent's X (see bend()): knee flexion is negative on this rig, elbow flexion positive (measured, W21 spike).
const ROWS := [
	["pelvis", "pelvis", 0.140, 0.38, 0.05, true, 11.0, "pelvis", "root", []],
	["spine1", "spine1", 0.130, 0.34, 0.07, true, 7.0, "belly", "cone", [18.0, 10.0]],
	["spine2", "spine2", 0.135, 0.36, 0.065, true, 7.0, "chest", "cone", [18.0, 10.0]],
	["chest", "chest", 0.150, 0.40, 0.07, true, 12.0, "chest", "cone", [15.0, 10.0]],
	["neck", "neck", 0.055, 0.14, 0.05, false, 1.5, "neck", "cone", [30.0, 25.0]],
	["head", "head", 0.125, 0.30, 0.065, false, 5.0, "head", "cone", [35.0, 30.0]],   # physics body; shots use HEAD_ELLIPSOID
	["upperarm.L", "upperarm.L", 0.055, 0.34, 0.155, false, 2.2, "arm", "cone", [80.0, 40.0]],
	["upperarm.R", "upperarm.R", 0.055, 0.34, 0.155, false, 2.2, "arm", "cone", [80.0, 40.0]],
	["forearm.L", "forearm.L", 0.045, 0.44, 0.21, false, 1.6, "arm", "hinge", [-3.0, 145.0]],
	["forearm.R", "forearm.R", 0.045, 0.44, 0.21, false, 1.6, "arm", "hinge", [-3.0, 145.0]],
	["thigh.L", "thigh.L", 0.078, 0.46, 0.21, false, 8.0, "leg", "cone", [60.0, 20.0]],
	["thigh.R", "thigh.R", 0.078, 0.46, 0.21, false, 8.0, "leg", "cone", [60.0, 20.0]],
	["shin.L", "shin.L", 0.062, 0.50, 0.22, false, 4.5, "leg", "hinge", [-140.0, 3.0]],
	["shin.R", "shin.R", 0.062, 0.50, 0.22, false, 4.5, "leg", "hinge", [-140.0, 3.0]],
]
const RAGDOLL_LAYER := 1 << 4      # physics layer 5: ragdoll bodies
const WORLD_MASK := (1 << 2) | (1 << 3)   # layers 3 (terrain patch) and 4 (building / trunk colliders)

## Capsule segment of a row in WORLD space from the live skeleton: [a, b, radius].
static func segment(sk: Skeleton3D, bone_id: int, row: Array) -> Array:
	return segment_in(sk.global_transform, sk, bone_id, row)

static func segment_in(gt: Transform3D, sk: Skeleton3D, bone_id: int, row: Array) -> Array:
	var g: Transform3D = gt * sk.get_bone_global_pose(bone_id)
	var half: float = maxf(float(row[3]) * 0.5 - float(row[2]), 0.0)
	var c: Vector3 = g * Vector3(0.0, float(row[4]), 0.0)
	var ax: Vector3 = (g.basis.x if bool(row[5]) else g.basis.y).normalized()
	return [c - ax * half, c + ax * half, float(row[2]) * g.basis.get_scale().x]

## Legacy damage multipliers per zone, for callers that still multiply (HUD / animals path / logs). The infected's own
## hit() applies its zone rules instead (head kill, body pool, limb breaks).
const ZONE_MULT := {"head": 2.5, "neck": 1.6, "chest": 1.0, "belly": 0.9, "pelvis": 0.8, "arm": 0.5, "leg": 0.6}
## Forgiveness added to every capsule radius (a click on the body must hit; the head gets less: it is the kill zone).
const PAD := 0.05
const PAD_HEAD := 0.0   # the head is not padded: HEAD_ELLIPSOID is fitted to the mesh with its own small margin
## Shots at the head test two ellipsoids fitted to the CPU-skinned v3 mesh (all four variants; idle / chase / attack /
## feed / crawl - tests/visual/measure_head_fit.gd): the cranium on the head bone and the jaw on the jaw bone (it hangs
## open when feeding / crawling). Box centre and half extents of the >= 50 %-weighted vertices, scaled to hold ~99 % of
## them: ~1-2 cm past the skin on the axes is the whole forgiveness. The old capsule (r 0.105 on the bone axis) held
## only 52 % of the head - the face and the back of the skull were outside it.
## (cranium y extended 1.5 cm down: the skull base, where head / neck / jaw weights blend, is still the head)
const HEAD_C := Vector3(0.0, 0.0898, 0.0116)
const HEAD_R := Vector3(0.1083 * 1.12, 0.1113 * 1.12 + 0.015, 0.1292 * 1.12)
const JAW_C := Vector3(0.0, 0.0739, 0.0203)
const JAW_R := Vector3(0.1011, 0.0577, 0.0834) * 1.12   # 1.25 reached 4-6 cm under the chin into the collar (live overlay)

## Nearest hit of a ray against the capsules: {row, bone, t, point, zone, name} or {}. An origin inside a capsule
## counts as t = 0 (point blank, the muzzle in its chest).
static func ray(sk: Skeleton3D, ids: PackedInt32Array, from: Vector3, dir: Vector3, max_t: float, padded := true) -> Dictionary:
	var best := {}; var bt := max_t
	var gt := sk.global_transform
	# whole-body early out: no capsule of a 1.8 m body reaches more than ~1.3 m from the spine2 bone (feet)
	var core: Vector3 = gt * sk.get_bone_global_pose(ids[2]).origin if ids[2] >= 0 else gt.origin
	var oc := from - core
	var tc: float = clampf(-oc.dot(dir), 0.0, max_t)
	if (oc + dir * tc).length() > 1.5 * gt.basis.get_scale().x: return best
	for i in ROWS.size():
		if ids[i] < 0: continue
		var t := -1.0
		if String(ROWS[i][7]) == "head":
			t = ray_head(gt * sk.get_bone_global_pose(ids[i]), from, dir)
			if ids.size() > ROWS.size() and ids[ROWS.size()] >= 0:   # + the jaw
				var tj := ray_ellipsoid(gt * sk.get_bone_global_pose(ids[ROWS.size()]), JAW_C, JAW_R, from, dir)
				if tj >= 0.0 and (t < 0.0 or tj < t): t = tj
		else:
			var s := segment_in(gt, sk, ids[i], ROWS[i])
			if padded: s[2] = float(s[2]) + PAD
			t = ray_capsule(from, dir, s[0], s[1], s[2])
			if t < 0.0 and _inside(from, s[0], s[1], s[2]): t = 0.0
		if t >= 0.0 and t < bt:
			bt = t; best = {"row": i, "bone": ids[i], "t": t, "point": from + dir * t, "zone": String(ROWS[i][7]), "name": String(ROWS[i][0])}
	return best

## Ray (unit dir) vs capsule: distance or -1. Closest-approach of the ray to the segment, then sphere intersection.
## Ray (unit dir, world) vs the head ellipsoid on head-bone transform g: world distance or -1 (0 when inside).
## The map world -> unit-sphere space is linear, so the ray parameter t is the world distance.
static func ray_head(g: Transform3D, from: Vector3, dir: Vector3) -> float:
	return ray_ellipsoid(g, HEAD_C, HEAD_R, from, dir)

static func ray_ellipsoid(g: Transform3D, cen: Vector3, rad: Vector3, from: Vector3, dir: Vector3) -> float:
	var inv := g.affine_inverse()
	var o := (inv * from - cen) / rad
	var d := (inv.basis * dir) / rad
	var a := d.dot(d); var b := o.dot(d); var c := o.dot(o) - 1.0
	if c <= 0.0: return 0.0
	var h := b * b - a * c
	if h < 0.0: return -1.0
	var t := (-b - sqrt(h)) / a
	return t if t >= 0.0 else -1.0

## World centre of the head ellipsoid (aim helpers, tests).
static func head_centre(sk: Skeleton3D, head_bone: int) -> Vector3:
	return sk.global_transform * sk.get_bone_global_pose(head_bone) * HEAD_C

static func _inside(p: Vector3, a: Vector3, b: Vector3, r: float) -> bool:
	var ab := b - a
	var k: float = clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
	return (p - (a + ab * k)).length() <= r

static func ray_capsule(o: Vector3, d: Vector3, a: Vector3, b: Vector3, r: float) -> float:
	var ba := b - a; var oa := o - a
	var baba := ba.dot(ba); var bard := ba.dot(d); var baoa := ba.dot(oa); var rdoa := d.dot(oa); var oaoa := oa.dot(oa)
	var aa := baba - bard * bard
	var bb := baba * rdoa - baoa * bard
	var cc := baba * oaoa - baoa * baoa - r * r * baba
	var h := bb * bb - aa * cc
	if aa > 1e-9 and h >= 0.0:
		var t := (-bb - sqrt(h)) / aa
		var y := baoa + t * bard
		if y > 0.0 and y < baba and t >= 0.0: return t
	# caps
	for cap: Vector3 in [a, b]:
		var oc := o - cap
		var b2 := oc.dot(d); var c2 := oc.dot(oc) - r * r
		var h2 := b2 * b2 - c2
		if h2 >= 0.0:
			var t2 := -b2 - sqrt(h2)
			if t2 >= 0.0:
				var y2 := baoa + t2 * bard
				if (cap == a and y2 <= 0.0) or (cap == b and y2 >= baba): return t2
	return -1.0

## Signed bend (deg) of a bone about its parent's local X, from skeleton-space poses (the hinge reference).
static func bend(sk: Skeleton3D, parent: int, child: int) -> float:
	if parent < 0 or child < 0: return 0.0
	var pg := sk.get_bone_global_pose(parent); var cg := sk.get_bone_global_pose(child)
	var a := pg.basis.y.normalized(); var b := cg.basis.y.normalized()
	return rad_to_deg(atan2(a.cross(b).dot(pg.basis.x.normalized()), a.dot(b)))

## The ragdoll row a hit part (a hull bone name) belongs to: hands ride the forearm, boots the shin, the jaw the head.
static func row_for_part(part: String) -> String:
	var side := part.get_slice(".", 1)
	match part.get_slice(".", 0):
		"hand", "forearm": return "forearm." + side
		"foot", "toe", "shin": return "shin." + side
		"shoulder", "upperarm": return "upperarm." + side
		"jaw", "head": return "head"
		"root": return "pelvis"
	return part

## Node names cannot hold "." (Godot swaps it for "_"), so name the bodies explicitly.
static func pb_name(row_name: String) -> String: return "PB_" + row_name.replace(".", "_")

static func bone_ids(sk: Skeleton3D) -> PackedInt32Array:
	var out := PackedInt32Array()
	for r: Array in ROWS: out.append(sk.find_bone(String(r[1])))
	out.append(sk.find_bone("jaw"))   # extra slot after the rows: the jaw half of the head zone
	return out

## Build the ragdoll under the skeleton (PhysicalBoneSimulator3D + one PhysicalBone3D per row). Not simulating yet.
static func build_ragdoll(sk: Skeleton3D) -> PhysicalBoneSimulator3D:
	var sim := PhysicalBoneSimulator3D.new(); sim.name = "Ragdoll"; sk.add_child(sim)
	for r: Array in ROWS:
		var pb := PhysicalBone3D.new(); pb.name = pb_name(String(r[0])); pb.bone_name = String(r[1])
		var c: float = r[4]
		pb.body_offset = Transform3D(Basis(), Vector3(0.0, c, 0.0))
		pb.mass = float(r[6]); pb.friction = 0.9; pb.bounce = 0.0
		pb.linear_damp = 0.4; pb.angular_damp = 3.0
		pb.collision_layer = RAGDOLL_LAYER; pb.collision_mask = WORLD_MASK
		var cs := CollisionShape3D.new(); var cap := CapsuleShape3D.new(); cap.radius = float(r[2]); cap.height = float(r[3])
		cs.shape = cap
		if bool(r[5]): cs.rotation = Vector3(0.0, 0.0, PI * 0.5)
		pb.add_child(cs)
		match String(r[8]):
			"cone":
				pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
				pb.set("joint_constraints/swing_span", float(r[9][0]))
				pb.set("joint_constraints/twist_span", float(r[9][1]))
				pb.set("joint_constraints/softness", 0.8)
				pb.set("joint_constraints/relaxation", 1.0)
			"hinge":
				# The joint's zero is the pose the ragdoll is built in (the death pose, a bent knee), and its angle runs
				# opposite to bend(); so map the anatomical range into joint space around the current bend m0:
				# j = -(m - m0)  ->  j in [m0 - hi, m0 - lo]
				pb.joint_type = PhysicalBone3D.JOINT_TYPE_HINGE
				var bid: int = sk.find_bone(String(r[1]))
				var m0: float = bend(sk, sk.get_bone_parent(bid), bid) if bid >= 0 else 0.0
				pb.set("joint_constraints/angular_limit_enabled", true)
				pb.set("joint_constraints/angular_limit_lower", m0 - float(r[9][1]))
				pb.set("joint_constraints/angular_limit_upper", m0 - float(r[9][0]))
				pb.set("joint_constraints/angular_limit_softness", 0.9)
				pb.joint_rotation = Vector3(0.0, PI * 0.5, 0.0)   # hinge axis (joint Z) onto the bone's lateral X
			_:
				pb.joint_type = PhysicalBone3D.JOINT_TYPE_NONE
		pb.joint_offset = Transform3D(Basis.from_euler(pb.joint_rotation), Vector3(0.0, -c, 0.0))
		sim.add_child(pb)
	return sim

## Settling: a fresh ragdoll is lively (low damping) so the fall reads; after SETTLE_RAMP_S the damping ramps up so a
## body on a slope stops creeping instead of sliding for seconds. Call every physics frame with seconds since start.
const SETTLE_RAMP_S := 1.2
const SETTLE_FULL_S := 2.4
static func damp_ramp(sim: PhysicalBoneSimulator3D, t: float) -> void:
	if t < SETTLE_RAMP_S: return
	var k: float = clampf((t - SETTLE_RAMP_S) / (SETTLE_FULL_S - SETTLE_RAMP_S), 0.0, 1.0)
	for pb: PhysicalBone3D in sim.get_children():
		pb.linear_damp = lerpf(0.4, 5.0, k); pb.angular_damp = lerpf(3.0, 10.0, k)

## Largest linear speed over the bodies (settle check).
static func max_speed(sim: PhysicalBoneSimulator3D) -> float:
	var mv := 0.0
	for pb: PhysicalBone3D in sim.get_children(): mv = maxf(mv, pb.linear_velocity.length())
	return mv

## Lift needed (m) so no capsule starts inside the world: a body posed on a slope has its uphill shin in the ground,
## and Jolt then grinds it out for seconds (the creep). Casts down at both ends of every capsule against WORLD_MASK.
static func start_lift(sk: Skeleton3D, ids: PackedInt32Array, space: PhysicsDirectSpaceState3D) -> float:
	var lift := 0.0
	var q := PhysicsRayQueryParameters3D.new(); q.collision_mask = WORLD_MASK
	for i in ROWS.size():
		if ids[i] < 0: continue
		var sg := segment(sk, ids[i], ROWS[i])
		for p: Vector3 in [sg[0], sg[1]]:
			q.from = p + Vector3(0, 1.0, 0); q.to = p - Vector3(0, 1.0, 0)
			var hit := space.intersect_ray(q)
			if hit.is_empty(): continue
			# vertical clearance needed for a sphere of radius r on a surface with normal n
			var n: Vector3 = hit.normal
			var need: float = (float(sg[2]) - (p - (hit.position as Vector3)).dot(n)) / maxf(n.y, 0.3)
			lift = maxf(lift, need)
	return minf(lift, 0.5)

## W21 S2/S3: the world a ragdoll can touch. Terrain3D collision is off and buildings have no colliders (actors use
## floor_at / resolve), so each simulating corpse gets ONE local StaticBody3D: a HeightMapShape3D sampled from the same
## floor the living infected walk on (terrain + road / ice lifts + cabin floors) plus solid boxes for blocked cells
## (walls, trunks: where resolve() pushes a probe), merged into rectangles. Walls must be solid boxes - raising the
## heightfield into a steep ramp let limbs wedge UNDER the ramp face (spike: 23 cm sinks). The patch never moves.
const PATCH_HALF := 2.6     # m: half size (a body travels ~1-2 m in a fall)
const PATCH_STEP := 0.2     # m between samples
const WALL_H := 1.7         # m a wall box stands above the floor
const BLOCK_PROBE_R := 0.05 # m: resolve() radius for the blocked test (wall face to within half a cell)
const PATCH_LAYER := 1 << 2 # physics layer 3 ("Terrain"): the floor heightmap
const WALL_LAYER := 1 << 3  # physics layer 4: the wall boxes (a limb that starts inside one ignores this layer)
## floor_fn: Callable(Vector3) -> float, blocked_fn: Callable(Vector3) -> bool. Returns the StaticBody3D (caller adds
## it); metadata "floor_range" = floor spread over the open cells (stairs / ledge fallback), "boxes" = wall box count.
static func patch_n() -> int: return int(round(PATCH_HALF * 2.0 / PATCH_STEP)) + 1
static func patch_origin(center: Vector3) -> Vector2:
	return Vector2(snappedf(center.x, PATCH_STEP) - PATCH_HALF, snappedf(center.z, PATCH_STEP) - PATCH_HALF)

## Generic form: per-sample callables (tests, odd places). The game uses world_grids() + build_patch_grid().
static func build_patch(center: Vector3, floor_fn: Callable, blocked_fn: Callable) -> StaticBody3D:
	var n := patch_n(); var o := patch_origin(center)
	var data := PackedFloat32Array(); data.resize(n * n)
	var blk := PackedByteArray(); blk.resize(n * n)
	for iz in n:
		for ix in n:
			var p := Vector3(o.x + ix * PATCH_STEP, center.y, o.y + iz * PATCH_STEP)
			var h: float = floor_fn.call(p)
			data[iz * n + ix] = center.y if is_nan(h) else h
			if bool(blocked_fn.call(p)): blk[iz * n + ix] = 1
	return build_patch_grid(center, data, blk, blocked_fn)

## heights / blk: n x n row-major (x fastest) from patch_origin(center). blocked_fn only refines wall faces.
static func build_patch_grid(center: Vector3, data: PackedFloat32Array, blk: PackedByteArray, blocked_fn: Callable) -> StaticBody3D:
	var n := patch_n(); var o := patch_origin(center)
	var x0: float = o.x; var z0: float = o.y
	var lo := INF; var hi := -INF
	for k in n * n:
		if blk[k] == 0: lo = minf(lo, data[k]); hi = maxf(hi, data[k])
	var sb := StaticBody3D.new(); sb.name = "RagdollPatch"; sb.collision_layer = PATCH_LAYER; sb.collision_mask = 0
	sb.physics_material_override = PhysicsMaterial.new(); sb.physics_material_override.friction = 0.9
	var shape := HeightMapShape3D.new(); shape.map_width = n; shape.map_depth = n; shape.map_data = data
	var cs := CollisionShape3D.new(); cs.shape = shape
	# heightmap is centred on its node, one unit per sample -> scale x / z by the step
	cs.transform = Transform3D(Basis.from_scale(Vector3(PATCH_STEP, 1.0, PATCH_STEP)), Vector3(x0 + PATCH_HALF, 0.0, z0 + PATCH_HALF))
	sb.add_child(cs)
	# greedy rectangles over the blocked cells: extend a row run, then grow it down while the next rows match
	var used := PackedByteArray(); used.resize(n * n)
	var boxes := 0
	var walls := StaticBody3D.new(); walls.name = "Walls"; walls.collision_layer = WALL_LAYER; walls.collision_mask = 0
	walls.physics_material_override = sb.physics_material_override
	sb.add_child(walls)
	for iz in n:
		for ix in n:
			if blk[iz * n + ix] == 0 or used[iz * n + ix] == 1: continue
			var w := 1
			while ix + w < n and blk[iz * n + ix + w] == 1 and used[iz * n + ix + w] == 0: w += 1
			var d := 1
			while iz + d < n:
				var ok := true
				for k in w:
					if blk[(iz + d) * n + ix + k] == 0 or used[(iz + d) * n + ix + k] == 1: ok = false; break
				if not ok: break
				d += 1
			var fmin := INF; var fmax := -INF
			for jz in d:
				for k in w:
					used[(iz + jz) * n + ix + k] = 1
					fmin = minf(fmin, data[(iz + jz) * n + ix + k]); fmax = maxf(fmax, data[(iz + jz) * n + ix + k])
			var bot: float = fmin - 0.4; var top: float = fmax + WALL_H
			# cell edges are +-STEP/2 off the true face (a 10 cm gap or overlap); bisect each face between the last open
			# sample and the first blocked one along the box mid-line, then undo the probe's dilation
			var xa: float = x0 + ix * PATCH_STEP; var xb: float = x0 + (ix + w - 1) * PATCH_STEP
			var za: float = z0 + iz * PATCH_STEP; var zb: float = z0 + (iz + d - 1) * PATCH_STEP
			var mz: float = (za + zb) * 0.5; var mx: float = (xa + xb) * 0.5; var y: float = (fmin + fmax) * 0.5
			var lx: float = _face(blocked_fn, Vector3(xa - PATCH_STEP, y, mz), Vector3(xa, y, mz)) if ix > 0 else xa - PATCH_STEP * 0.5
			var rx: float = _face(blocked_fn, Vector3(xb + PATCH_STEP, y, mz), Vector3(xb, y, mz)) if ix + w < n else xb + PATCH_STEP * 0.5
			var lz: float = _face(blocked_fn, Vector3(mx, y, za - PATCH_STEP), Vector3(mx, y, za), true) if iz > 0 else za - PATCH_STEP * 0.5
			var rz: float = _face(blocked_fn, Vector3(mx, y, zb + PATCH_STEP), Vector3(mx, y, zb), true) if iz + d < n else zb + PATCH_STEP * 0.5
			var bx := CollisionShape3D.new(); var bs := BoxShape3D.new()
			bs.size = Vector3(maxf(rx - lx, 0.04), top - bot, maxf(rz - lz, 0.04)); bx.shape = bs
			bx.position = Vector3((lx + rx) * 0.5, (top + bot) * 0.5, (lz + rz) * 0.5)
			walls.add_child(bx); boxes += 1
	sb.set_meta("floor_range", (hi - lo) if hi >= lo else 0.0)
	sb.set_meta("boxes", boxes)
	return sb

## Start the ragdoll: lift it clear of the floor, and let any limb whose capsule already pokes into a wall (a clawing
## arm through a door frame) ignore the wall boxes - otherwise Jolt shoves it out the FAR side (spike: 66 cm through).
## Needs the patch in the tree for one physics frame. Returns {"lift": m, "wall_exempt": count}.
static func start(sim: PhysicalBoneSimulator3D, model: Node3D, sk: Skeleton3D, ids: PackedInt32Array) -> Dictionary:
	var space := model.get_world_3d().direct_space_state
	var lift := start_lift(sk, ids, space)
	model.global_position.y += lift
	var exempt := 0
	var q := PhysicsShapeQueryParameters3D.new(); q.collision_mask = WALL_LAYER
	for i in ROWS.size():
		if ids[i] < 0: continue
		var pb: PhysicalBone3D = sim.get_node_or_null(pb_name(String(ROWS[i][0])))
		if pb == null: continue
		var sg := segment(sk, ids[i], ROWS[i])
		var cap := CapsuleShape3D.new(); cap.radius = float(sg[2]); cap.height = maxf((sg[1] - sg[0]).length() + 2.0 * float(sg[2]), 2.0 * float(sg[2]) + 0.001)
		var up: Vector3 = (sg[1] - sg[0]).normalized() if (sg[1] - sg[0]).length() > 1e-4 else Vector3.UP
		var bx: Vector3 = up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
		q.shape = cap; q.transform = Transform3D(Basis(bx, up, bx.cross(up)), (sg[0] + sg[1]) * 0.5 + Vector3(0, lift, 0))
		if not space.intersect_shape(q, 1).is_empty():
			pb.collision_mask = WORLD_MASK & ~WALL_LAYER; exempt += 1
	sim.physical_bones_start_simulation()
	return {"lift": lift, "wall_exempt": exempt}

## Bisect the wall face between an open point and a blocked one (5 steps: 6 mm), return the coordinate (x, or z when
## along_z), moved back by the probe radius so the box face sits on the real wall face.
static func _face(blocked_fn: Callable, open_p: Vector3, block_p: Vector3, along_z: bool = false) -> float:
	var a := open_p; var b := block_p
	for k in 5:
		var m := (a + b) * 0.5
		if bool(blocked_fn.call(m)): b = m
		else: a = m
	var f: Vector3 = (a + b) * 0.5
	var dir: Vector3 = (block_p - open_p).normalized()
	f += dir * BLOCK_PROBE_R
	return f.z if along_z else f.x

## The infected's own floor and obstacles as patch grids, fast: terrain per sample, ice lift per sample, road decks
## rasterised (WalkSurface.raster), structure floors only for the structures in reach (_corpse_floor walks all ~127 per
## call), trunks / understory solids rasterised from circles, structure walls by resolve() only inside their 9 m box.
## Must give exactly _corpse_floor() (test_ragdoll_world checks). Returns [heights, blk, blocked_fn, near_structures].
static func world_grids(z: Node3D, center: Vector3) -> Array:
	var n := patch_n(); var o := patch_origin(center)
	var reach := Rect2(o.x - 0.5, o.y - 0.5, PATCH_HALF * 2.0 + 1.0, PATCH_HALF * 2.0 + 1.0)
	var foot: float = z.global_position.y
	var terrain = z.get("terrain")
	var data := PackedFloat32Array(); data.resize(n * n)
	var near: Array = []
	for cb in z.get("cabins"):
		var rb := Zombie.bound_of(cb) + 5.0 + PATCH_HALF + 0.5
		if absf(cb.global_position.x - center.x) < rb and absf(cb.global_position.z - center.z) < rb: near.append(cb)
	var road: PackedFloat32Array = PackedFloat32Array()
	if is_instance_valid(RoadNet.current): road = RoadNet.current.walk_surface.raster(o.x, o.y, PATCH_STEP, n, foot)
	for iz in n:
		for ix in n:
			var x: float = o.x + ix * PATCH_STEP; var zz: float = o.y + iz * PATCH_STEP
			var h: float = foot
			if terrain != null and terrain.data != null:
				h = terrain.data.get_height(Vector3(x, 0, zz))
				if is_nan(h): h = foot
				else:
					h = IceField.lift(h, x, zz)
					if not road.is_empty():
						var top: float = road[iz * n + ix]
						if not is_nan(top) and (is_nan(h) or top > h): h = top
					for cb in near:
						if absf(cb.position.x - x) < 9 and absf(cb.position.z - zz) < 9:
							var fh: float = cb.floor_at(x, zz, h)
							if not is_nan(fh): h = fh; break
			data[iz * n + ix] = h
	var circles: Array = []
	var forest = z.get("forest")
	if forest != null and forest.has_method("circles_in"): circles = forest.circles_in(reach)
	var blk := PackedByteArray(); blk.resize(n * n)
	for c: Vector3 in circles:
		var rr: float = c.z + BLOCK_PROBE_R
		for iz in range(maxi(0, ceili((c.y - rr - o.y) / PATCH_STEP)), mini(n - 1, floori((c.y + rr - o.y) / PATCH_STEP)) + 1):
			for ix in range(maxi(0, ceili((c.x - rr - o.x) / PATCH_STEP)), mini(n - 1, floori((c.x + rr - o.x) / PATCH_STEP)) + 1):
				if Vector2(o.x + ix * PATCH_STEP - c.x, o.y + iz * PATCH_STEP - c.y).length() < rr: blk[iz * n + ix] = 1
	# walls: one wide probe per 5 x 5 block first - if nothing is within reach of the block centre, the block is open
	# (most of a patch is open ground: ~30 probes instead of 729)
	const B := 5
	var reach_r: float = (B - 1) * 0.5 * PATCH_STEP * sqrt(2.0) + BLOCK_PROBE_R + 0.01
	for cb in near:
		if not cb.has_method("resolve"): continue
		for bz in range(0, n, B):
			for bx in range(0, n, B):
				var ex: int = mini(bx + B, n) - 1; var ez: int = mini(bz + B, n) - 1
				var cx: float = o.x + (bx + ex) * 0.5 * PATCH_STEP; var cz: float = o.y + (bz + ez) * 0.5 * PATCH_STEP
				if absf(cb.position.x - cx) >= 9.0 + reach_r or absf(cb.position.z - cz) >= 9.0 + reach_r: continue
				var q0: Vector2 = cb.resolve(cx, cz, reach_r)
				if absf(q0.x - cx) + absf(q0.y - cz) <= 0.0005: continue
				for iz in range(bz, ez + 1):
					var zz: float = o.y + iz * PATCH_STEP
					if absf(cb.position.z - zz) >= 9.0: continue
					for ix in range(bx, ex + 1):
						var x: float = o.x + ix * PATCH_STEP
						if blk[iz * n + ix] == 1 or absf(cb.position.x - x) >= 9.0: continue
						var q: Vector2 = cb.resolve(x, zz, BLOCK_PROBE_R)
						if absf(q.x - x) + absf(q.y - zz) > 0.0005: blk[iz * n + ix] = 1
	var blocked_fn := func(p: Vector3) -> bool:
		for c: Vector3 in circles:
			if Vector2(p.x - c.x, p.z - c.y).length() < c.z + BLOCK_PROBE_R: return true
		for cb in near:
			if not cb.has_method("resolve") or absf(cb.position.x - p.x) >= 9.0 or absf(cb.position.z - p.z) >= 9.0: continue
			var q: Vector2 = cb.resolve(p.x, p.z, BLOCK_PROBE_R)
			if absf(q.x - p.x) + absf(q.y - p.z) > 0.0005: return true
		return false
	return [data, blk, blocked_fn, near]
