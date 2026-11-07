extends SceneTree
## Crash hunt (11-06 "visuals freeze after ~30 min, audio goes on" = D3D12 device removed / GPU TDR).
## Plays the world for N minutes: walks the road, sweeps the view, cycles hour and weather, HUD on.
## Every 15 s prints SOAK t, fps, video / texture / buffer memory, objects, nodes, draw calls -> leak check.
## -- mins=35
var w: Node3D
var mins := 35.0
var rng := RandomNumberGenerator.new()

func _initialize() -> void: call_deferred("run")

func mon(t: float) -> void:
	var P := Performance
	print("SOAK t=%d fps=%d vmem=%.1f tex=%.1f buf=%.1f obj=%d res=%d nodes=%d orphan=%d draws=%d prims=%d hour=%.1f wx=%d" % [
		int(t), int(P.get_monitor(P.TIME_FPS)),
		P.get_monitor(P.RENDER_VIDEO_MEM_USED) / 1048576.0, P.get_monitor(P.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		P.get_monitor(P.RENDER_BUFFER_MEM_USED) / 1048576.0, int(P.get_monitor(P.OBJECT_COUNT)),
		int(P.get_monitor(P.OBJECT_RESOURCE_COUNT)), int(P.get_monitor(P.OBJECT_NODE_COUNT)),
		int(P.get_monitor(P.OBJECT_ORPHAN_NODE_COUNT)), int(P.get_monitor(P.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(P.get_monitor(P.RENDER_TOTAL_PRIMITIVES_IN_FRAME)), float(w.clock.hour), int(w.weather.state)])

func run() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("mins="): mins = float(a.trim_prefix("mins="))
	rng.seed = 7741
	root.size = Vector2i(1600, 900); SaveGame.pending = {}
	Settings.load_all(); Settings.graphics = "quality"
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 1200:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	w.out_path = ""
	w.player.god = true
	print("SOAK driver=", RenderingServer.get_current_rendering_driver_name(), " adapter=", RenderingServer.get_video_adapter_name())
	var pts: Array = w.road.points
	var t0 := Time.get_ticks_msec()
	var next_mon := 0.0; var next_wx := 60.0; var next_hr := 90.0
	var idx := 0.0; var dir := 1.0
	while true:
		await process_frame
		var t := (Time.get_ticks_msec() - t0) / 1000.0
		if t > mins * 60.0: break
		var dt := get_root().get_process_delta_time() if false else 1.0 / maxf(Engine.get_frames_per_second(), 10.0)
		idx += dir * dt * 7.0 / 2.5   # ~7 m/s along ~2.5 m road spacing
		if idx >= pts.size() - 2: dir = -1.0
		if idx <= 1: dir = 1.0
		var i := int(idx); var f := idx - i
		var p: Vector2 = (pts[i] as Vector2).lerp(pts[i + 1], f) if pts[i] is Vector2 else Vector2(pts[i][0], pts[i][1])
		w.player.frozen = true; w.player.sim_on = false
		w.player.position = Vector3(p.x, w.player.ground_at(p.x, p.y) + Player.EYE, p.y)
		w.player._ready_ground = true; w.player._last_pos = w.player.position
		w.player.cam.rotation = Vector3(-0.08 + 0.1 * sin(t * 0.21), t * 0.35, 0)
		w.terrain.set_camera(w.player.cam)
		if t >= next_wx:
			next_wx += 120.0; w.weather.lock_state(rng.randi() % 5)
		if t >= next_hr:
			next_hr += 90.0; w.clock.hour = fmod(w.clock.hour + 3.7, 24.0)
		if t >= next_mon:
			next_mon += 15.0; mon(t)
	mon(mins * 60.0)
	print("SOAK done")
	quit(0)
