extends SceneTree
## W25 S4d perf gate for the shadowed cabin night-glow lights (rendered, minimised, 1080p Quality + SMAA): the hamlet
## at 23 h, clear, GPU ms with the glow lights shadowed vs unshadowed. Gate: <= +1.0 ms, hamlet night <= 15 ms.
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
	w.clock.hour = 23.0; w.sky_rig.apply_hour(23.0)
	var hc: Cabin = w.cabins[2]
	look(hc.to_global(Vector3(6.0, 0, 14.0)) + Vector3(0, 1.7, 0), hc.to_global(Vector3(-2.0, 1.8, 0)))
	for f in 120: await process_frame
	var on := await sample(150)
	for c in w.cabins: c.light.shadow_enabled = false
	for f in 60: await process_frame
	var off := await sample(150)
	for c in w.cabins: c.light.shadow_enabled = true
	print("PERFNIGHT hamlet | gpu shadowed %.2f unshadowed %.2f (%+.2f ms) | draws %d" % [on.gpu, off.gpu, on.gpu - off.gpu, on.draws])
	gate(on.gpu <= 15.0, "hamlet night <= 15 ms GPU (%.2f)" % on.gpu)
	gate(on.gpu - off.gpu <= 1.0, "shadowed glow lights cost <= 1.0 ms (%+.2f)" % (on.gpu - off.gpu))
	print("RESULT fails=%d" % fails)
	quit(1 if fails > 0 else 0)
