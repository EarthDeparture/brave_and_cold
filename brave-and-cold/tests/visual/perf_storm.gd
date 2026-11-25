extends SceneTree
## W25 S4c perf gate for the blizzard (rendered, minimised, 1080p Quality + SMAA): trail + open ground in a locked
## blizzard, GPU ms with the S4c snowfall (9000 flakes, fog-free) vs the old count (6500). Gate: blizzard trail <= 16 ms
## and the extra flakes <= +0.8 ms.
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
	w.weather.lock_state(Weather.S.BLIZZARD); w.weather.advance(1, 0)
	for f in 60: await process_frame
	var hc: Cabin = w.cabins[2]
	var mp: Vector3 = hc.to_global(Vector3(10.0, 0, 22.0)); mp.y = w._ground_y(mp.x, mp.z) + 1.7
	var mq: Vector3 = hc.to_global(Vector3(30.0, 0, 60.0)); mq.y = w._ground_y(mq.x, mq.z) + 0.8
	var path: Array = w.fire_lookout.site.path.points_world_xyz
	var a: Array = path[75]; var b: Array = path[104]
	var ta := Vector3(a[0], w._ground_y(a[0], a[2]) + 1.7, a[2]); var tb := Vector3(b[0], w._ground_y(b[0], b[2]) + 1.2, b[2])
	var sf = w.snowfall
	for v in [["trail", ta, tb], ["open_ground", mp, mq]]:
		look(v[1], v[2])
		for f in 120: await process_frame
		var now := await sample(150)
		sf.amount = 6500; sf.set_process(false); sf.amount_ratio = 1.0
		for f in 90: await process_frame
		var old := await sample(150)
		sf.amount = 9000; sf.set_process(true)
		for f in 90: await process_frame
		print("PERFSTORM %-12s | gpu S4c %.2f  old flakes %.2f (%+.2f ms) | draws %d prims %d" % [v[0], now.gpu, old.gpu, now.gpu - old.gpu, now.draws, now.prims])
		gate(now.gpu <= 16.0, "%s: blizzard <= 16 ms GPU (%.2f)" % [v[0], now.gpu])
		gate(now.gpu - old.gpu <= 0.8, "%s: the extra storm flakes cost <= 0.8 ms (%+.2f)" % [v[0], now.gpu - old.gpu])
	print("RESULT fails=%d" % fails)
	quit(1 if fails > 0 else 0)
