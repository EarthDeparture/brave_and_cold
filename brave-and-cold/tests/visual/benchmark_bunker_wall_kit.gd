extends "res://tests/visual/shot_bunker_wall_kit.gd"
## Paired in-game render cost of the decorative lining at a fixed B2 viewpoint.

func sample(label: String) -> Dictionary:
	for i in 35: await process_frame
	var gpu: Array[float] = []
	var cpu: Array[float] = []
	var draws: Array[float] = []
	for i in 80:
		await process_frame
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
		draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	gpu.sort(); cpu.sort(); draws.sort()
	return {"variant":label,"gpu_median_ms":gpu[gpu.size()/2],
		"render_cpu_median_ms":cpu[cpu.size()/2],"draws_median":draws[draws.size()/2]}

func run() -> void:
	root.disable_3d = true
	root.size = Vector2i(1920,1080)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	w = await build()
	w.out_path = ""
	w.hud.hide(); w.viewmodel.hide(); w.player.god = true; w.player.frozen = true
	w.clock.hour = 14; w.sky_rig.apply_hour(14); w.weather.lock_state(Weather.S.CLEAR)
	camera = Camera3D.new(); root.add_child(camera)
	camera.fov = 70; camera.far = 1000
	Settings.graphics = "quality"; Settings.render_res = "native"; Settings.aa = "msaa4"
	Settings.apply_graphics(root); root.use_taa = true; root.disable_3d = false
	camera.position = w.southridge_bunker.to_global(Vector3(8.5,-6.45,26))
	camera.look_at(w.southridge_bunker.to_global(Vector3(-3.1,-6.7,26)))
	camera.make_current(); w.player.position = camera.position; w.terrain.set_camera(camera)
	w.southridge_bunker.refresh_lights(camera.position-Vector3.UP*1.65)
	var kits: Array[Node3D] = []
	var active: Dictionary = {}
	for child in w.southridge_bunker.get_children():
		if child.name.begins_with("WallKit_"):
			kits.append(child)
			active[child] = child.visible
	w.southridge_bunker.set_process(false)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	for i in 100: await process_frame
	for label in ["without","with","with","without"]:
		for kit in kits: kit.visible = label == "with" and active[kit]
		print("BUNKER_WALL_KIT_PERF ",JSON.stringify(await sample(label)))
	print("BUNKER_WALL_KIT_PERF_DONE kits=",kits.size())
	quit()
