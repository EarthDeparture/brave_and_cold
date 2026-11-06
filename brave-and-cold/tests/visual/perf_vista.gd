extends SceneTree
## P4 perf probe: frame time from the lookout deck looking over the valley (far crowns + ridges + terrain shader).
var w: Node3D
func _initialize() -> void: call_deferred("run")
func run() -> void:
	root.size = Vector2i(1600, 900); SaveGame.pending = {}
	Settings.load_all(); Settings.graphics = "quality"   # reviews compare on the Quality preset (tests no longer read the player's settings)
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 1500:
		await process_frame
		if w.opening != null and bool(w.get("built")): break
	w.out_path = ""
	var lo: Vector3 = w.fire_lookout.global_position
	w.player.frozen = true; w.player.sim_on = false
	w.player.position = lo + Vector3(0, FireLookout.DECK_Y + 0.2, 2.2)
	w.player._ready_ground = true
	for yaw in [0.0, 1.57, 3.14, 4.71]:
		w.player.cam.rotation = Vector3(-0.08, yaw, 0); w.player.yaw = yaw; w.terrain.set_camera(w.player.cam)
		for f in 60: await process_frame
		var t0 := Time.get_ticks_usec()
		for f in 180: await process_frame
		print("PERF yaw=%.2f ms/frame=%.2f" % [yaw, float(Time.get_ticks_usec() - t0) / 180000.0])
	quit()
