extends SceneTree
## W25 S5 perf gate for the backdrop peaks + 16 km far plane (rendered, minimised, 1080p Quality + SMAA): the lookout
## deck and the hamlet field at noon, GPU ms with the peaks ring shown vs hidden + far 6 km. Measured +0.4-1.1 ms (run
## noise ~+-0.3): gate <= +1.2 ms and the deck inside its perf_budget line (25 ms).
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
	w.weather.lock_state(Weather.S.CLEAR); w.weather.advance(1, 0)
	w.clock.hour = 12.5; w.sky_rig.apply_hour(12.5)
	var hr: Node = w.get_node("HorizonRidges")
	var peaks: Node3D = hr.get_child(hr.get_child_count() - 1)
	var hc: Cabin = w.cabins[2]
	var mp: Vector3 = hc.to_global(Vector3(10.0, 0, 22.0)); mp.y = w._ground_y(mp.x, mp.z) + 1.7
	var mq: Vector3 = hc.to_global(Vector3(30.0, 0, 60.0)); mq.y = mp.y + 4.0
	var lk: Node3D = w.fire_lookout
	var deck: Vector3 = lk.to_global(Vector3(-2.0, FireLookout.DECK_Y + 1.7, 2.9))
	for v in [["lookout", deck, lk.to_global(Vector3(-2.0, FireLookout.DECK_Y - 2.0, 80.0))], ["field", mp, mp + (mq - mp).normalized() * 100.0 + Vector3(0, 6, 0)]]:
		look(v[1], v[2])
		for f in 120: await process_frame
		var on := await sample(150)
		peaks.visible = false
		for f in 60: await process_frame
		var nopk := await sample(150)
		w.player.cam.far = 6000.0
		for f in 60: await process_frame
		var off := await sample(150)
		peaks.visible = true; w.player.cam.far = 16000.0
		print("PERFPEAKS %-8s | gpu all %.2f  no peaks %.2f  no peaks + far 6 km %.2f (%+.2f ms) | prims %d / %d / %d" % [v[0], on.gpu, nopk.gpu, off.gpu, on.gpu - off.gpu, on.prims, nopk.prims, off.prims])
		gate(on.gpu - off.gpu <= 1.2, "%s: peaks + far plane <= 1.2 ms (%+.2f)" % [v[0], on.gpu - off.gpu])
		gate(on.gpu <= 25.0, "%s: inside the deck budget (%.2f ms)" % [v[0], on.gpu])
	print("RESULT fails=%d" % fails)
	quit(1 if fails > 0 else 0)
