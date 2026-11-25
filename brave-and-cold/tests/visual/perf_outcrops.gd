extends SceneTree
## W25 S3 perf gate for the rock outcrops (rendered, minimised, 1080p Quality + SMAA): open ground by the hamlet, the
## forest trail and a view over the nearest placed outcrop, outcrops on vs hidden -> GPU ms, draws, primitives.
## Gate: <= +0.6 ms GPU in every view.
var w: Node3D
var fails := 0
func _initialize() -> void: call_deferred("run")
func gate(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: fails += 1
func sample(n: int) -> Dictionary:
	var vp := root.get_viewport_rid(); var g := 0.0
	for f in 30: await process_frame
	for f in n:
		await process_frame
		g += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	return {"gpu": g / n, "draws": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"prims": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))}
func look(from: Vector3, to: Vector3) -> void:
	w.player.position = from
	var d := to - from
	w.player.yaw = atan2(-d.x, -d.z); w.player.pitch = atan2(d.y, Vector2(d.x, d.z).length())
func run() -> void:
	root.size = Vector2i(1920, 1080); SaveGame.pending = {}; seed(9)
	Settings.load_all(); Settings.graphics = "quality"
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 1500:
		await process_frame
		if w.opening != null and bool(w.get("built")) and w.pop != null: break
	w.out_path = ""; w.hud.hide(); w.player.god = true; w.player.frozen = true; w.player.sim_on = false
	w.clock.time_scale = 0.0; w.clock.hour = 12.0; w.weather.lock_state(Weather.S.CLEAR); w.sky_rig.apply_hour(12.0)
	root.msaa_3d = Viewport.MSAA_DISABLED; root.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	if w.pop != null: w.pop.set_process(false)
	for x in w.zombies.duplicate():
		if is_instance_valid(x): x.park() if x.has_method("park") else x.queue_free()
	var outs: Array = []
	var best := Vector3.INF
	for c in w.understory.get_children():
		var mmi := c as MultiMeshInstance3D
		if mmi == null or not (mmi.material_override is ShaderMaterial): continue
		var ns = (mmi.material_override as ShaderMaterial).get_shader_parameter("normal_snow")
		if ns == null or float(ns) < 0.5: continue
		outs.append(mmi)
	var boulders: Array = []   # S3b: the forest boulders (rock material, no normal snow) - their own on/off line
	for c in w.understory.get_children():
		var mmi := c as MultiMeshInstance3D
		if mmi != null and mmi.material_override == w.understory._rock_mat: boulders.append(mmi)
	gate(outs.size() > 0, "the outcrops are built (%d draws)" % outs.size())
	var hc: Cabin = w.cabins[2]
	var mp: Vector3 = hc.to_global(Vector3(10.0, 0, 22.0)); mp.y = w._ground_y(mp.x, mp.z) + 1.7
	var mq: Vector3 = hc.to_global(Vector3(30.0, 0, 60.0)); mq.y = w._ground_y(mq.x, mq.z) + 0.8
	for mmi: MultiMeshInstance3D in outs:
		for k in mmi.multimesh.instance_count:
			var o := mmi.multimesh.get_instance_transform(k).origin
			if o.distance_to(mp) < best.distance_to(mp): best = o
	var to := Vector3(best.x - mp.x, 0, best.z - mp.z).normalized()
	var oc := best - to * 12.0; oc.y = w._ground_y(oc.x, oc.z) + 1.7
	var path: Array = w.fire_lookout.site.path.points_world_xyz
	var a: Array = path[75]; var b: Array = path[104]
	var ta := Vector3(a[0], w._ground_y(a[0], a[2]) + 1.7, a[2]); var tb := Vector3(b[0], w._ground_y(b[0], b[2]) + 1.2, b[2])
	for v in [["open_ground", mp, mq], ["trail", ta, tb], ["outcrop", oc, best + Vector3(0, 1.2, 0)], ["valley", mp + Vector3(0, 8, 0), mq + (mq - mp) * 4.0]]:
		look(v[1], v[2])
		for f in 120: await process_frame
		for o: Node3D in outs: o.visible = true
		var on := await sample(150)
		for o: Node3D in outs: o.visible = false
		var off := await sample(150)
		for o: Node3D in outs: o.visible = true
		print("PERFROCK %-12s | gpu on %.2f off %.2f (%+.2f ms) | draws %d -> %d | prims %d -> %d" % [v[0], on.gpu, off.gpu, on.gpu - off.gpu, off.draws, on.draws, off.prims, on.prims])
		gate(on.gpu - off.gpu <= 0.6, "%s: outcrops cost <= 0.6 ms GPU (%+.2f)" % [v[0], on.gpu - off.gpu])
		for o: Node3D in boulders: o.visible = false
		var boff := await sample(150)
		for o: Node3D in boulders: o.visible = true
		var bon := await sample(150)
		print("PERFROCK %-12s boulders | gpu on %.2f off %.2f (%+.2f ms) | prims %d -> %d" % [v[0], bon.gpu, boff.gpu, bon.gpu - boff.gpu, boff.prims, bon.prims])
		gate(bon.gpu - boff.gpu <= 0.8, "%s: forest boulders cost <= 0.8 ms GPU (%+.2f)" % [v[0], bon.gpu - boff.gpu])
	print("RESULT fails=%d" % fails)
	quit(1 if fails > 0 else 0)
