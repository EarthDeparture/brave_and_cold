extends SceneTree
## F1 forest floor: understory (boulders, deadfall, stumps, brush, saplings) around the trees, solids block walkers
## but are never chop targets or sight blockers, the lookout path stays clear; stands have clearings and groves.
var checks := 0
var failures := 0
var w: Node3D
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func run() -> void:
	create_timer(200).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 1200:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	var u: ForestUnderstory = w.understory
	var total := 0
	for k in u.counts: total += int(u.counts[k])
	check(u != null and total > 20000 and u.counts.size() == 9, "understory placed: %d items of %d kinds" % [total, u.counts.size()])
	# W25: the open / hillside rock outcrops: placed, solid, and kept off roads, buildings and ice
	check(u.outcrops_placed > 300, "rock outcrops placed in the open (%d)" % u.outcrops_placed)
	var bad := 0; var solid := 0; var n_out := 0
	var n_inst := 0
	for c in u.get_children():
		var mmi := c as MultiMeshInstance3D
		if mmi == null or not (mmi.material_override is ShaderMaterial): continue
		var ns = (mmi.material_override as ShaderMaterial).get_shader_parameter("normal_snow")
		if ns == null or float(ns) < 0.5: continue
		n_inst += mmi.multimesh.instance_count
	# centres from the placement record (a headless MultiMesh reads its transforms back as zero)
	for oc: Vector2 in u.outcrop_sites:
		n_out += 1
		if w.forest.exclude.is_valid() and bool(w.forest.exclude.call(oc.x, oc.y)): bad += 1; print("BAD outcrop excluded at ", oc)
		if w.ice != null and not is_nan(w.ice.ice_at(oc.x, oc.y)): bad += 1; print("BAD outcrop on ice at ", oc)
		var q: Vector2 = w.forest.resolve_trunks(oc.x, oc.y, 0.35)
		if q.distance_to(oc) > 0.5: solid += 1
	check(n_out == u.outcrops_placed and n_inst == u.outcrops_placed and bad == 0, "outcrops drawn %d, none on roads / buildings / ice (%d bad)" % [n_out, bad])
	check(solid == n_out, "every outcrop blocks walkers (%d / %d)" % [solid, n_out])
	check(w.forest.clearing_skipped > 5000 and w.forest.grove_added > 5000, "stands broken by clearings (%d) and tight groves (%d)" % [w.forest.clearing_skipped, w.forest.grove_added])
	# a solid: walking into it pushes you out; it is not a tree to chop and does not block sight
	var o := Vector3.ZERO
	for ck in w.forest._obst:
		if not (w.forest._obst[ck] as Array).is_empty():
			o = w.forest._obst[ck][0]; break
	var q: Vector2 = w.forest.resolve_trunks(o.x, o.y, 0.35)
	check(Vector2(q.x - o.x, q.y - o.y).length() >= o.z + 0.34, "a rock / log pushes a walker out (%.2f m)" % Vector2(q.x - o.x, q.y - o.y).length())
	var nt: Dictionary = w.forest.nearest_tree(Vector3(o.x, 0, o.y), Vector3.FORWARD, 0.2, false)
	check(nt.is_empty() or Vector2(nt.x - o.x, nt.z - o.y).length() > 0.05, "it is never offered as a tree to chop")
	check(w.forest.trunks_on_segment(o.x - 0.1, o.y - 3.0, o.x + 0.1, o.y + 3.0) <= 2, "it does not count as a sight-blocking trunk")
	# the lookout access path is clear of solids
	var pts: Array = w.fire_lookout.site.path.points_world_xyz
	var blocked := 0
	for i in range(0, pts.size(), 2):
		var p: Array = pts[i]
		var r: Vector2 = w.forest.resolve_trunks(float(p[0]), float(p[2]), 0.35)
		if Vector2(r.x - float(p[0]), r.y - float(p[2])).length() > 0.01: blocked += 1
	check(blocked == 0, "the lookout path is walkable end to end (%d blocked points)" % blocked)
	print("FOREST_F1_TEST checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
