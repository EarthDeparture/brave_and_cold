extends SceneTree
## W18 R1 perf probe: frame time standing in Camp Northwind, four headings (run windowed; pass backdrop=0 to compare).
var w: Node3D
func _initialize() -> void: call_deferred("run")
func run() -> void:
	root.size = Vector2i(1600, 900); SaveGame.pending = {}
	Settings.load_all(); Settings.graphics = "quality"
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 1500:
		await process_frame
		if w.opening != null and bool(w.get("built")): break
	w.out_path = ""
	var c: Vector2 = w.outpost.world_xz(240.0, 70.0)
	w.player.frozen = true; w.player.sim_on = false
	w.player.position = Vector3(c.x, w.player.ground_at(c.x, c.y) + 0.1, c.y)
	w.player._ready_ground = true
	var tot := 0.0
	for yaw in [0.0, 1.57, 3.14, 4.71]:
		w.player.cam.rotation = Vector3(-0.02, yaw, 0); w.player.yaw = yaw; w.terrain.set_camera(w.player.cam)
		for f in 60: await process_frame
		var t0 := Time.get_ticks_usec()
		for f in 180: await process_frame
		var ms := float(Time.get_ticks_usec() - t0) / 180000.0
		tot += ms
		print("PERF_OUTPOST yaw=%.2f ms/frame=%.2f" % [yaw, ms])
	print("PERF_OUTPOST mean=%.2f" % (tot / 4.0))
	quit()
