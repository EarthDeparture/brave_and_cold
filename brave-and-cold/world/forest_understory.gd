class_name ForestUnderstory
extends Node3D
## F1: the forest floor. A TLD forest is full of snow-capped boulders, deadfall, old stumps, buried brush and young
## spruce; ours was bare snow between identical trunks. Items are placed around the real trees with their own RNG
## (the tree scatter's rolls stay untouched: felled-tree saves keep their keys), chunked MultiMeshes with a short
## visibility range, and the solid ones (rocks, logs, stumps) block walkers through ForestScatter obstacles.
const BANK := "res://assets/environment_detail/understory/"
const KINDS := ["boulder_a", "boulder_b", "boulder_c", "deadfall_a", "deadfall_b", "stump_old", "brush_a", "brush_b"]
# chance per tree that something lies near it, and the mix (weights) - saplings use the tree meshes
const PER_TREE := 0.42   # (0.20 left the floor still bare in the trail views)
const MIX := {"boulder_a": 6, "boulder_b": 3, "boulder_c": 8, "deadfall_a": 7, "deadfall_b": 9, "stump_old": 6,
		"brush_a": 14, "brush_b": 12, "sapling": 18}
const SOLID_R := {"boulder_a": 0.85, "boulder_b": 1.35, "boulder_c": 0.5, "stump_old": 0.32}
const DEADFALL_LEN := {"deadfall_a": 6.5, "deadfall_b": 4.2}
const DEADFALL_R := {"deadfall_a": 0.2, "deadfall_b": 0.15}
const CHUNK := 64.0
const VIS_END := 95.0
const SAPLING_VIS_END := 140.0
var counts := {}
var record := false   # tests: keep "kind:x:z" of every placed item (MultiMesh transforms read back empty headless)
var recorded := PackedStringArray()
var forest: ForestScatter
var _rock_mat: ShaderMaterial   # boulders / outcrops: the navy rock ramp on
var _mat: ShaderMaterial      # W25: understory.gdshader (blue-violet TLD rock ramp over the vertex colours)


## W15: optional loading-screen slice (a coroutine that yields a frame once ~25 ms of work piled up).
var slice: Callable
func build(f: ForestScatter, t: Terrain3D, seed_value: int = 4242) -> void:
	forest = f
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://world/shaders/understory.gdshader")
	_rock_mat = _mat.duplicate() as ShaderMaterial; _rock_mat.set_shader_parameter("rock_k", 1.0)
	_rock_mat.set_shader_parameter("rock_alb", load("res://assets/environment_detail/textures/rock_facets_alb.png"))
	_rock_mat.set_shader_parameter("rock_nrm", load("res://assets/environment_detail/textures/rock_facets_nrm.png"))
	var meshes := {}
	for k in KINDS:
		meshes[k] = _load_mesh(BANK + k + ".glb")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var total := 0.0
	for k in MIX: total += float(MIX[k])
	var buckets := {}   # Vector2i chunk -> {kind: [Transform3D]}
	var src: Dictionary = forest.rng_trunks()   # W18: cleared roots stay in the order so later rolls do not shift
	var keys := src.keys()
	keys.sort()   # deterministic order (Dictionary order follows insertion, but be explicit)
	var ki := 0
	for ck in keys:
		ki += 1
		if slice.is_valid() and ki % 32 == 0: await slice.call()
		for tv: Vector3 in (src[ck] as Array):
			if rng.randf() > PER_TREE:
				continue
			var roll := rng.randf() * total
			var kind := "sapling"
			for k in MIX:
				roll -= float(MIX[k])
				if roll <= 0.0:
					kind = k
					break
			var ang := rng.randf() * TAU
			var dist := rng.randf_range(tv.z + 1.4, 6.0)
			var x := tv.x + cos(ang) * dist
			var z := tv.y + sin(ang) * dist
			var yaw := rng.randf() * TAU
			var sc := rng.randf_range(0.75, 1.3)
			if forest.exclude.is_valid() and forest.exclude.call(x, z):
				continue
			var h: float = t.data.get_height(Vector3(x, 0, z))
			if is_nan(h):
				continue
			var cut := forest.clear_zone.is_valid() and bool(forest.clear_zone.call(x, z))   # no RNG: checked again below after each kind's last roll
			var xf: Transform3D
			if kind.begins_with("deadfall"):
				var half: float = DEADFALL_LEN[kind] * 0.5 * sc
				var dx := Vector3(cos(yaw), 0, -sin(yaw)) * half
				var ha: float = t.data.get_height(Vector3(x, 0, z) - dx)
				var hb: float = t.data.get_height(Vector3(x, 0, z) + dx)
				if is_nan(ha) or is_nan(hb) or absf(ha - hb) > half * 1.2:
					continue
				if forest.exclude.is_valid() and (forest.exclude.call(x + dx.x, z + dx.z) or forest.exclude.call(x - dx.x, z - dx.z)):
					continue
				if cut:
					continue
				var pitch := atan2(hb - ha, half * 2.0)
				var b := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, pitch)
				xf = Transform3D(b * Basis.from_scale(Vector3(sc, 1.0, 1.0)), Vector3(x, minf(h, (ha + hb) * 0.5) - 0.05, z))
				var r: float = DEADFALL_R[kind] + 0.12
				for u in [-0.8, -0.4, 0.0, 0.4, 0.8]:   # the log blocks along its length
					forest.add_obstacle(x + dx.x * u, z + dx.z * u, r)
			elif kind == "sapling":
				var hm := rng.randf_range(1.3, 3.2)
				if cut:
					continue
				xf = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(hm * 1.1, hm, hm * 1.1)), Vector3(x, h - 0.25, z))
			else:
				if cut:
					continue
				xf = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(x, h, z))
				if SOLID_R.has(kind):
					forest.add_obstacle(x, z, float(SOLID_R[kind]) * sc)
			if record: recorded.append("%s:%.2f:%.2f" % [kind, x, z])
			var key := Vector2i(int(floor(x / CHUNK)), int(floor(z / CHUNK)))
			if not buckets.has(key): buckets[key] = {}
			if not buckets[key].has(kind): buckets[key][kind] = []
			buckets[key][kind].append(xf)
			counts[kind] = int(counts.get(kind, 0)) + 1
	for key in buckets:
		if slice.is_valid(): await slice.call()
		for kind in buckets[key]:
			var arr: Array = buckets[key][kind]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = forest.tree_mesh(int(abs(hash(key)) % 3)) if kind == "sapling" else meshes[kind]
			mm.instance_count = arr.size()
			for i in arr.size(): mm.set_instance_transform(i, arr[i])
			var inst := MultiMeshInstance3D.new()
			inst.multimesh = mm
			inst.material_override = forest.tree_mat() if kind == "sapling" else (_rock_mat if kind.begins_with("boulder") else _mat)
			inst.visibility_range_end = SAPLING_VIS_END if kind == "sapling" else VIS_END
			inst.visibility_range_end_margin = 10.0
			inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if kind.begins_with("brush") else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			add_child(inst)
	print("UNDERSTORY ", counts)


## Clear a walking line (the lookout access path is cut after the forest is built): hide items and drop solids
## within `radius` of the polyline (points: [x, y, z] arrays or Vector3).
func prune_polyline(points: Array, radius: float) -> int:
	var segs: Array[Vector4] = []
	for i in points.size() - 1:
		var a = points[i]; var b = points[i + 1]
		var ax: float = a.x if a is Vector3 else float(a[0]); var az: float = a.z if a is Vector3 else float(a[2])
		var bx: float = b.x if b is Vector3 else float(b[0]); var bz: float = b.z if b is Vector3 else float(b[2])
		segs.append(Vector4(ax, az, bx, bz))
	# only items inside the path's bounding box are tested (all 48k against every segment blocked the load 6 s)
	var lo := Vector2(INF, INF); var hi := Vector2(-INF, -INF)
	for sg in segs:
		lo = Vector2(minf(lo.x, minf(sg.x, sg.z)), minf(lo.y, minf(sg.y, sg.w)))
		hi = Vector2(maxf(hi.x, maxf(sg.x, sg.z)), maxf(hi.y, maxf(sg.y, sg.w)))
	var m := radius + 4.0
	var box := Rect2(lo - Vector2(m, m), hi - lo + Vector2(m, m) * 2.0)
	var near := func(x: float, z: float, r: float) -> bool:
		for sg in segs:
			var dx := sg.z - sg.x; var dz := sg.w - sg.y
			var l2 := maxf(dx * dx + dz * dz, 0.0001)
			var u := clampf(((x - sg.x) * dx + (z - sg.y) * dz) / l2, 0.0, 1.0)
			var qx := sg.x + dx * u - x; var qz := sg.y + dz * u - z
			if qx * qx + qz * qz < (radius + r) * (radius + r): return true
		return false
	var n := 0
	for c in get_children():
		if not (c is MultiMeshInstance3D): continue
		var mm := (c as MultiMeshInstance3D).multimesh
		for i in mm.instance_count:
			var xf := mm.get_instance_transform(i)
			var ext := xf.basis.get_scale().x * (3.2 if xf.basis.get_scale().x > 0.0 and mm.mesh.get_aabb().size.x > 3.0 else 0.6)
			if not box.has_point(Vector2(xf.origin.x, xf.origin.z)):
				continue
			if xf.basis.get_scale().y > 0.001 and near.call(xf.origin.x, xf.origin.z, ext):
				mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), xf.origin))
				n += 1
	for ck in forest._obst:
		var arr: Array = forest._obst[ck]
		for j in range(arr.size() - 1, -1, -1):
			var o: Vector3 = arr[j]
			if box.has_point(Vector2(o.x, o.y)) and near.call(o.x, o.y, o.z): arr.remove_at(j)
	print("UNDERSTORY pruned ", n, " off the path")
	return n


## W25: big snow-capped rock outcrops out in the open and on hillsides (TLD ref04 / tld_06: 2-5 m navy blocks with
## pillowed caps; the forest boulders above are knee-high lumps by the trees). Own RNG; clustered by a noise field,
## favouring 12-40 deg slopes; never on roads / buildings / ice, never in a tree's footprint. Solid to walkers.
const OUTCROPS := ["outcrop_a", "outcrop_b", "outcrop_c"]
const OUTCROP_R := {"outcrop_a": 1.6, "outcrop_b": 2.1, "outcrop_c": 1.4}   # footprint radius at scale 1 (m)
const OUTCROP_STEP := 34.0
const OUTCROP_VIS_END := 480.0   # S3c: 320 popped big rocks on the valley sides; +0.0x ms (perf_outcrops valley)
const OUTCROP_CHUNK := 128.0   # few instances: bigger buckets (64 m gave ~540 draws map-wide, ~20 in view)
var ice: IceField
var outcrops_placed := 0
var outcrops_hand := 0
var outcrop_sites := PackedVector2Array()   # scattered outcrop centres (tests: a headless MultiMesh reads back zero)
var _outcrop_mat: ShaderMaterial
var _outcrop_meshes := {}
## S3c: a hand-placed outcrop (POI dressing, e.g. the hamlet field the noise pass leaves bare). Same footprint rules
## as the scattered ones plus `keep_clear` (buildings placed after the forest pass: [Vector3(x, z, r)]).
func add_outcrop(t: Terrain3D, x: float, z: float, kind: String, sc: float, yaw: float, keep_clear: Array = []) -> bool:
	if _outcrop_mat == null or not _outcrop_meshes.has(kind): return false
	var r: float = OUTCROP_R[kind] * sc
	var found := false
	for tryi in 7:   # the spot itself, then six nudges 7 m out (a road / plot edge often clips the first pick)
		var px := x if tryi == 0 else x + cos(TAU * tryi / 6.0) * 7.0
		var pz := z if tryi == 0 else z + sin(TAU * tryi / 6.0) * 7.0
		var clear := true
		for kc: Vector3 in keep_clear:
			if Vector2(px - kc.x, pz - kc.y).length() < r + kc.z: clear = false; break
		if clear and _outcrop_ok(t, px, pz, r):
			x = px; z = pz; found = true; break
	if not found:
		print("UNDERSTORY hand outcrop skipped at %.0f, %.0f" % [x, z])
		return false
	var lo := INF
	for q in 6:
		var qa := TAU * q / 6.0
		lo = minf(lo, t.data.get_height(Vector3(x + cos(qa) * r, 0, z + sin(qa) * r)))
	if is_nan(lo): return false
	var mi := MeshInstance3D.new(); mi.mesh = _outcrop_meshes[kind]; mi.material_override = _outcrop_mat
	mi.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(x, lo - 0.15, z))
	mi.visibility_range_end = OUTCROP_VIS_END; mi.visibility_range_end_margin = 20.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(mi)
	for q in 3:
		var u := (float(q) - 1.0) * r * 0.55
		forest.add_obstacle(x + cos(yaw) * u, z - sin(yaw) * u, r * 0.75)
	outcrops_hand += 1
	return true
func build_outcrops(t: Terrain3D, half: float, seed_value: int = 6151) -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = seed_value
	var field := FastNoiseLite.new(); field.seed = seed_value; field.frequency = 0.006; field.fractal_octaves = 2
	var mat := _rock_mat.duplicate() as ShaderMaterial; mat.set_shader_parameter("normal_snow", 1.0)
	var meshes := {}
	for k in OUTCROPS: meshes[k] = _load_mesh(BANK + k + ".glb")
	_outcrop_mat = mat; _outcrop_meshes = meshes
	var buckets := {}
	var n := int(half * 2.0 / OUTCROP_STEP)
	for j in n:
		if slice.is_valid() and j % 4 == 0: await slice.call()
		for i in n:
			var x := -half + (float(i) + rng.randf()) * OUTCROP_STEP
			var z := -half + (float(j) + rng.randf()) * OUTCROP_STEP
			var roll := rng.randf(); var kroll := rng.randf(); var cl := rng.randi_range(1, 3)
			var nm: Vector3 = t.data.get_normal(Vector3(x, 0, z))
			if not nm.is_finite(): continue
			var slope_w := (1.0 - smoothstep(0.90, 0.98, nm.y)) * (1.0 - (1.0 - smoothstep(0.70, 0.80, nm.y)) * 0.6)   # 12-40 deg best
			var chance := (0.22 + 0.6 * slope_w) * smoothstep(-0.05, 0.35, field.get_noise_2d(x, z))
			if roll > chance: continue
			for c in cl:
				var a := rng.randf() * TAU; var d := 0.0 if c == 0 else rng.randf_range(3.0, 6.5)
				var kind: String = OUTCROPS[int(kroll * 3.0 + c) % 3]
				var sc := rng.randf_range(0.85, 1.5) * (1.0 if c == 0 else 0.7)   # TLD rocks dwarf the player
				var yaw := rng.randf() * TAU
				var px := x + cos(a) * d; var pz := z + sin(a) * d
				var r: float = OUTCROP_R[kind] * sc
				if not _outcrop_ok(t, px, pz, r): continue
				var lo := INF
				for q in 6:   # sit on the lowest ground under the footprint (no floating side on a slope)
					var qa := TAU * q / 6.0
					lo = minf(lo, t.data.get_height(Vector3(px + cos(qa) * r, 0, pz + sin(qa) * r)))
				if is_nan(lo): continue
				var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(px, lo - 0.15, pz))
				for q in 3:   # three circles along the long axis block walkers
					var u := (float(q) - 1.0) * r * 0.55
					forest.add_obstacle(px + cos(yaw) * u, pz - sin(yaw) * u, r * 0.75)
				if record: recorded.append("%s:%.2f:%.2f" % [kind, px, pz])
				var key := Vector2i(int(floor(px / OUTCROP_CHUNK)), int(floor(pz / OUTCROP_CHUNK)))
				if not buckets.has(key): buckets[key] = {}
				if not buckets[key].has(kind): buckets[key][kind] = []
				buckets[key][kind].append(xf)
				outcrop_sites.append(Vector2(px, pz))
				outcrops_placed += 1
	for key in buckets:
		for kind in buckets[key]:
			var arr: Array = buckets[key][kind]
			var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = meshes[kind]; mm.instance_count = arr.size()
			for i in arr.size(): mm.set_instance_transform(i, arr[i])
			var inst := MultiMeshInstance3D.new(); inst.multimesh = mm; inst.material_override = mat
			inst.visibility_range_end = OUTCROP_VIS_END; inst.visibility_range_end_margin = 20.0
			inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			add_child(inst)
	print("UNDERSTORY outcrops ", outcrops_placed)

func _outcrop_ok(t: Terrain3D, x: float, z: float, r: float) -> bool:
	if is_nan(t.data.get_height(Vector3(x, 0, z))): return false
	for q in 9:   # roads / buildings / ice kept 1.5 m clear of the footprint
		var qx := x; var qz := z
		if q > 0: qx += cos(TAU * q / 8.0) * (r + 1.5); qz += sin(TAU * q / 8.0) * (r + 1.5)
		if forest.exclude.is_valid() and bool(forest.exclude.call(qx, qz)): return false
		if forest.clear_zone.is_valid() and bool(forest.clear_zone.call(qx, qz)): return false
		if ice != null and not is_nan(ice.ice_at(qx, qz)): return false
	return forest.circles_in(Rect2(x - r, z - r, r * 2.0, r * 2.0)).is_empty()


func _load_mesh(path: String) -> Mesh:
	var scn := load(path) as PackedScene
	var root := scn.instantiate()
	var mi := root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var m := mi.mesh
	root.free()
	return m
