extends SceneTree
## W25 S2a perf gate for GrassTufts (rendered, minimised, 1080p Quality + SMAA): open ground by the hamlet and the
## forest trail, grass on vs hidden -> GPU ms, draws, primitives; plus the CPU cost of building a chunk.
## Gate: <= +0.8 ms GPU in either view, a chunk build <= 2.5 ms (2 per frame max while streaming).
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
	gate(w.grass != null, "the grass is built")
	if w.grass == null: quit(1); return
	var hc: Cabin = w.cabins[2]
	var mp: Vector3 = hc.to_global(Vector3(10.0, 0, 22.0)); mp.y = w._ground_y(mp.x, mp.z) + 1.7
	var mq: Vector3 = hc.to_global(Vector3(30.0, 0, 60.0)); mq.y = w._ground_y(mq.x, mq.z) + 0.8
	var path: Array = w.fire_lookout.site.path.points_world_xyz
	var a: Array = path[75]; var b: Array = path[104]
	var ta := Vector3(a[0], w._ground_y(a[0], a[2]) + 1.7, a[2]); var tb := Vector3(b[0], w._ground_y(b[0], b[2]) + 1.2, b[2])
	for v in [["open_ground", mp, mq], ["trail", ta, tb]]:
		look(v[1], v[2]); w.grass.warm(v[1])
		for f in 120: await process_frame
		w.grass.visible = true
		var on := await sample(150)
		w.grass.visible = false
		var off := await sample(150)
		w.grass.visible = true
		print("PERFGRASS %-12s tufts %d chunks %d | gpu on %.2f off %.2f (%+.2f ms) | draws %d -> %d | prims %d -> %d" % [v[0], w.grass.tufts_live, w.grass._chunks.size(), on.gpu, off.gpu, on.gpu - off.gpu, off.draws, on.draws, off.prims, on.prims])
		gate(on.gpu - off.gpu <= 0.8, "%s: grass costs <= 0.8 ms GPU (%+.2f)" % [v[0], on.gpu - off.gpu])
	var worst := 0.0; var tot := 0.0
	for i in 20:
		var t0 := Time.get_ticks_usec()
		var mi: MultiMeshInstance3D = w.grass._build_chunk(Vector2i(floori(mp.x / 16.0) - 2 + i % 5, floori(mp.z / 16.0) - 2 + i / 5))
		var us := float(Time.get_ticks_usec() - t0); worst = maxf(worst, us); tot += us
		mi.queue_free()
	print("PERFGRASS chunk build: %.2f ms mean, %.2f ms worst" % [tot / 20000.0, worst / 1000.0])
	gate(worst <= 2500.0, "a chunk builds in <= 2.5 ms (worst %.2f)" % (worst / 1000.0))
	print("RESULT fails=%d" % fails)
	quit(1 if fails > 0 else 0)
