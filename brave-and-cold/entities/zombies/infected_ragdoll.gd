class_name InfectedRagdoll
extends RefCounted
## W21 P2: a near infected dies as a Jolt ragdoll on its own local world patch, then freezes into a static pose.
## Phases (one per frame so no single frame pays for all of it):
##   kill frame  : -> "grids" (nothing paid yet)
##   grids       : world grids sampled (floor + walls, ~3.8 ms)          -> "build"
##   (grids / build / start each run for ONE body per frame: a burst of deaths queues up a frame or two)
##   +1          : patch + PhysicalBones built (~1.6 ms + 0.5 ms)          -> "start"
##   +2          : lift / wall-exempt, simulation on, momentum + impulse   -> "sim"
##   sim         : damping ramp, settle check (all < 0.05 m/s for 0.5 s), 4 s cap, patch-escape guard
##   freeze      : bone poses written from the bodies, node moved onto the pelvis, bodies + patch freed.
## Body shots let the death clip lead for the pending frames and blend into physics over BLEND_S; a headshot is
## physics at once with no momentum: it buckles where it stood.
const MAX_ACTIVE := 4
const NEAR_M := 30.0
const FREEZE_S := 4.0
const SETTLE_V := 0.05
const SETTLE_HOLD_S := 0.5
const BLEND_S := 0.2
const STAIRS_RANGE := 0.6     # floor spread on the open patch cells above this: stairs / ledges -> authored death
static var active: Array = []   # simulating controllers, oldest first
static var started_total := 0   # tests / perf views
static var fallback_total := 0
static var _grids_frame := -1
static var _build_frame := -1   # W21 P6: one ragdoll build and one start per frame (4 deaths in a frame was an 11 ms spike)
static var _start_frame := -1
static var rescued_total := 0   # bodies found under the floor and put back (should stay 0; tests watch it)

var z: Node3D
var phase := "build"
var grids: Array = []
var patch: StaticBody3D
var sim: PhysicalBoneSimulator3D
var ids: PackedInt32Array
var t := 0.0
var calm := 0.0
var head := false
var centre := Vector3.ZERO
var _frames := 0
## W21 P4 knockdown: the same ragdoll, but on settle it hands the pose to the infected to get up (rise / rise_back)
## instead of freezing a corpse. A death while it is down flips knock off and the ragdoll finishes as a corpse.
var knock := false
const KNOCK_MIN_S := 0.8
const KNOCK_MAX_S := 2.2
var _land: Array = []        # W21 P5d: [pelvis, chest] physical bones, watched for the moment the body lands
var _land_vy := PackedFloat32Array([0.0, 0.0])
var _land_y := PackedFloat32Array([NAN, NAN])
var _chest_fwd := Vector3.ZERO   # the chest bone's local axis that points out of the chest (face-up test)

## Whether this death may ragdoll at all (cheap checks). The patch check (stairs) comes a frame later.
static func eligible(zz: Node3D, player_pos: Vector3) -> bool:
	if not bool(zz.get("v3")) or not (zz.get("_skin") is Skeleton3D): return false
	if zz.global_position.distance_to(player_pos) > NEAR_M: return false
	if float(zz.get("_vault_t")) >= 0.0 or zz.get("_climb") != null: return false   # vaulting / on the lookout
	return true

static func begin(zz: Node3D, knocked := false) -> InfectedRagdoll:
	var r := InfectedRagdoll.new(); r.z = zz; r.knock = knocked
	var sk: Skeleton3D = zz.get("_skin")
	r.ids = InfectedBody.bone_ids(sk)
	var fwd_sk: Vector3 = sk.global_transform.basis.inverse() * (-(zz as Node3D).global_basis.z)   # model forward, skeleton space
	r._chest_fwd = (sk.get_bone_global_pose(r.ids[3]).basis.inverse() * fwd_sk).normalized()
	r.head = String((zz.get("last_hit") as Dictionary).get("zone", "")) == "head"
	r.centre = (sk.global_transform * sk.get_bone_global_pose(r.ids[0])).origin   # pelvis
	r.phase = "grids"   # sampled in step(), one body per frame (W21 P6: 4 kills in one frame sampled 4 x 3.8 ms at once)
	return r

## One step per frame from the infected's DEAD tick. Returns false when it fell back (caller plays the clip).
func step(delta: float) -> bool:
	match phase:
		"grids":
			var fr0 := Engine.get_process_frames()
			if fr0 == _grids_frame: return true
			_grids_frame = fr0
			grids = InfectedBody.world_grids(z, centre)
			phase = "build"
		"build":
			var fr := Engine.get_process_frames()
			if fr == _build_frame: return true   # another body built this frame: next frame (the death clip leads)
			_build_frame = fr
			if float(patch_range()) > STAIRS_RANGE:
				fallback_total += 1; phase = "done"; return false
			patch = InfectedBody.build_patch_grid(centre, grids[0], grids[1], grids[2])
			z.get_parent().add_child(patch)
			sim = InfectedBody.build_ragdoll(z.get("_skin"))
			sim.influence = 1.0 if head else 0.0
			phase = "start"
		"start":
			var fr2 := Engine.get_process_frames()
			if fr2 == _start_frame: return true
			_start_frame = fr2
			while active.size() >= MAX_ACTIVE: (active[0] as InfectedRagdoll).freeze()
			InfectedBody.start(sim, z.get("_model"), z.get("_skin"), ids)
			_kick(true)
			active.append(self); started_total += 1
			for row in [0, 3]:
				var pbn := InfectedBody.pb_name(String(InfectedBody.ROWS[row][0]))
				_land.append(sim.get_node_or_null(pbn))
			phase = "sim"
		"sim":
			t += delta
			if not head: sim.influence = clampf(t / BLEND_S, 0.0, 1.0)
			InfectedBody.damp_ramp(sim, t)
			_landing(delta)
			var v := InfectedBody.max_speed(sim)
			calm = calm + delta if v < SETTLE_V else 0.0
			_frames += 1
			if _frames % 4 == 0: _rescue()
			if knock:
				if (calm >= SETTLE_HOLD_S and t >= KNOCK_MIN_S) or t >= KNOCK_MAX_S or _escaping(): freeze()
			elif calm >= SETTLE_HOLD_S or t >= FREEZE_S or _escaping(): freeze()
	return true

## The thud: the first time the pelvis or the chest stops falling (was coming down > 1.2 m/s, now near still) within
## 45 cm of the floor patch -> z.body_fell, once per fall.
func _landing(delta: float) -> void:
	if bool(z.get("_fell")) or delta <= 0.0: return
	for i in _land.size():
		var pb = _land[i]
		if pb == null or not is_instance_valid(pb): continue
		var p: Vector3 = (pb as PhysicalBone3D).global_position
		# (PhysicalBone3D.linear_velocity is the set-up value, not the simulated one: difference the positions)
		var vy: float = 0.0 if is_nan(_land_y[i]) else (p.y - _land_y[i]) / delta
		_land_y[i] = p.y
		if _land_vy[i] < -1.2 and vy > _land_vy[i] * 0.35 and p.y - floor_at(p.x, p.z) < 0.45:
			z.set("_fell", true)
			z.emit_signal("body_fell", Vector3(p.x, floor_at(p.x, p.z), p.z), clampf(-_land_vy[i] / 4.0, 0.3, 1.0))
			return
		_land_vy[i] = vy

func patch_range() -> float:
	var d: PackedFloat32Array = grids[0]; var b: PackedByteArray = grids[1]
	# only the cells a body can reach matter: the whole patch on a hillside reads as a "range" too, so measure the
	# spread against a plane fitted through the corners (a slope is not a stair)
	var n := InfectedBody.patch_n()
	var c00: float = d[0]; var c10: float = d[n - 1]; var c01: float = d[(n - 1) * n]
	var worst := 0.0
	for iz in n:
		for ix in n:
			var k := iz * n + ix
			if b[k] == 1: continue
			var plane: float = c00 + (c10 - c00) * float(ix) / float(n - 1) + (c01 - c00) * float(iz) / float(n - 1)
			worst = maxf(worst, absf(d[k] - plane))
	return worst

func _kick(momentum := true) -> void:
	var lh: Dictionary = z.get("last_hit")
	var dir: Vector3 = lh.get("dir", Vector3.ZERO)
	var fwd: Vector3 = -(z as Node3D).global_basis.z.normalized()
	var spd: float = float(z.get("death_speed"))
	if momentum:
		for pb: PhysicalBone3D in sim.get_children():
			pb.linear_velocity = Vector3(0, -0.3, 0) if head else fwd * spd * 0.9   # a chaser pitches on
	if dir.length() < 0.1: return
	var part := String(lh.get("part", ""))
	var target: PhysicalBone3D = sim.get_node_or_null(InfectedBody.pb_name(InfectedBody.row_for_part(part))) if part != "" else null
	if target == null: target = sim.get_node_or_null("PB_chest")
	if target == null: return
	# real bullets barely move a body; the drama is the collapse. Small, calibre-scaled, at the part that was hit.
	var dmg := float(lh.get("dmg", 60.0))
	var imp: float = (9.0 if bool(lh.get("power", false)) else 5.0) if bool(lh.get("melee", false)) else clampf(dmg * 0.06, 2.5, 8.0)
	if head: imp *= 0.5
	var at: Vector3 = lh.get("point", target.global_position)
	target.apply_impulse(dir.normalized() * imp, at - target.global_position)

## Patch floor under (x, z): bilinear on the sampled grid (the heightmap's own surface).
func floor_at(x: float, zz: float) -> float:
	var n := InfectedBody.patch_n(); var o := InfectedBody.patch_origin(centre)
	var fx: float = clampf((x - o.x) / InfectedBody.PATCH_STEP, 0.0, n - 1.001); var fz: float = clampf((zz - o.y) / InfectedBody.PATCH_STEP, 0.0, n - 1.001)
	var ix := int(fx); var iz := int(fz); var ax := fx - ix; var az := fz - iz
	var d: PackedFloat32Array = grids[0]
	return lerpf(lerpf(d[iz * n + ix], d[iz * n + ix + 1], ax), lerpf(d[(iz + 1) * n + ix], d[(iz + 1) * n + ix + 1], ax), az)

## Safety net: a body whose centre got under the heightfield (it is one-sided: once under, it stays under) is put
## back on top and stilled. Logged in rescued_total; tests require it to stay rare.
func _rescue() -> void:
	for pb: PhysicalBone3D in sim.get_children():
		var cs: CollisionShape3D = pb.get_child(0)
		var r: float = (cs.shape as CapsuleShape3D).radius
		var p := pb.global_position
		var f := floor_at(p.x, p.z)
		if p.y < f - 0.02:
			pb.global_position = Vector3(p.x, f + r + 0.01, p.z); pb.linear_velocity = Vector3.ZERO; pb.angular_velocity = Vector3.ZERO
			rescued_total += 1

func _escaping() -> bool:
	for pb: PhysicalBone3D in sim.get_children():
		var p := pb.global_position
		if absf(p.x - centre.x) > InfectedBody.PATCH_HALF - 0.25 or absf(p.z - centre.z) > InfectedBody.PATCH_HALF - 0.25: return true
		if p.y < centre.y - 3.0: return true
	return false

## Write the simulated pose into the skeleton as a static pose, move the node onto the body, free physics.
func freeze() -> void:
	if phase == "done": return
	phase = "done"
	active.erase(self)
	if sim == null or not is_instance_valid(sim): _free_patch(); return
	var sk: Skeleton3D = z.get("_skin")
	var world := world_poses()
	var by_bone := {}
	for pb: PhysicalBone3D in sim.get_children(): by_bone[sk.find_bone(pb.bone_name)] = pb
	var order := _order(sk)
	# move the infected onto the body (prompts, feeders, the search action all use the node position)
	var pel: Vector3 = (by_bone[ids[0]] as PhysicalBone3D).global_position if by_bone.has(ids[0]) else (z as Node3D).global_position
	var floor_y: float = z.call("_corpse_floor", pel) if z.has_method("_corpse_floor") else pel.y
	sim.physical_bones_stop_simulation()
	(z as Node3D).global_position = Vector3(pel.x, floor_y, pel.z)
	var face_up := false
	if knock or z.has_method("settle_corpse_pose"):   # W25 S15: a corpse eases into the same lying poses
		# turn the node so the get-up clip's lying body lines up with this one: face down -> forward = toward the head;
		# face up -> forward = toward the feet (rise_back lies with the head behind the hips)
		var chest_w: Transform3D = world[ids[3]]
		face_up = (chest_w.basis * _chest_fwd).y > 0.0
		var hd: Vector3 = world[ids[5]].origin - world[ids[0]].origin
		var a := Vector2(hd.x, hd.z).normalized() * (-1.0 if face_up else 1.0)
		if a.length() > 0.1: (z as Node3D).rotation.y = atan2(-a.x, -a.y)
	var model: Node3D = z.get("_model")
	model.position = Vector3.ZERO
	var gt2 := sk.global_transform
	var inv := gt2.affine_inverse()
	for b in order:
		var par := sk.get_bone_parent(b)
		var local: Transform3D = (inv * world[par]).affine_inverse() * (inv * world[b]) if par >= 0 else inv * world[b]
		sk.set_bone_pose_position(b, local.origin)
		sk.set_bone_pose_rotation(b, local.basis.get_rotation_quaternion())
		sk.set_bone_pose_scale(b, local.basis.get_scale())
	_dispose_sim()
	_free_patch()
	if knock and z.has_method("begin_getup"): z.call("begin_getup", face_up)
	elif not knock and z.has_method("settle_corpse_pose"): z.call("settle_corpse_pose", face_up)

## Every bone's world transform as the body lies NOW (the physical bones; the rest follow their parents). While the
## simulator runs, Skeleton3D.get_bone_global_pose still returns the last animated pose - shots at a body that is
## going down use this instead (HitZones -> InfectedHitMesh.ray).
func world_poses() -> Array[Transform3D]:
	var sk: Skeleton3D = z.get("_skin")
	var bones := sk.get_bone_count()
	var world: Array[Transform3D] = []; world.resize(bones)
	var gt := sk.global_transform
	var by_bone := {}
	for pb: PhysicalBone3D in sim.get_children(): by_bone[sk.find_bone(pb.bone_name)] = pb
	for b in _order(sk):
		if by_bone.has(b):
			var pb: PhysicalBone3D = by_bone[b]
			world[b] = pb.global_transform * pb.body_offset.affine_inverse()
		else:
			var par := sk.get_bone_parent(b)
			world[b] = (world[par] if par >= 0 else gt) * sk.get_bone_pose(b)
	return world

func _free_patch() -> void:
	if patch != null and is_instance_valid(patch): patch.queue_free()
	patch = null

## Abandon (pool reuse / park / free): drop physics without writing a pose.
func cancel() -> void:
	active.erase(self)
	phase = "done"
	if sim != null and is_instance_valid(sim): sim.physical_bones_stop_simulation()
	_dispose_sim()
	_free_patch()

## Off the skeleton at once: a modifier left in the tree until the queued free still writes its (stale) pose over
## the skeleton for the rest of the frame - a reused infected's hit zones then sat on a lying body.
func _dispose_sim() -> void:
	if sim != null and is_instance_valid(sim):
		sim.active = false
		if sim.get_parent() != null: sim.get_parent().remove_child(sim)
		sim.queue_free()
	sim = null

static func _order(sk: Skeleton3D) -> PackedInt32Array:
	var out := PackedInt32Array()
	var stack: Array = []
	for b in sk.get_bone_count():
		if sk.get_bone_parent(b) < 0: stack.append(b)
	while not stack.is_empty():
		var b: int = stack.pop_back(); out.append(b)
		for c in sk.get_bone_children(b): stack.append(c)
	return out
