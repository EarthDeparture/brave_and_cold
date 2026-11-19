extends SceneTree
## W20 V0 look check: the graybox sled on the road (3rd person) and the rider's view at speed.
func _initialize() -> void: call_deferred("run")
func run() -> void:
	create_timer(200).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(20261118)
	root.size = Vector2i(1600, 900)
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 600:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null: break
	w.out_path = ""; w.player.god = true; w.clock.hour = 11.0; w.clock.time_scale = 0.0
	w.sky_rig.apply_hour(11.0)
	var pts: Array = w.road.points
	var i0 := int(pts.size() * 0.35)
	var p0: Vector2 = pts[i0]; var p1: Vector2 = pts[i0 + 3]
	var sm: Snowmobile = w.spawn_snowmobile(p0.x, p0.y, atan2(-(p1.x - p0.x), -(p1.y - p0.y)), 15.0)
	var side := Vector3(cos(sm.heading), 0, -sin(sm.heading))
	var eye: Vector3 = sm.global_position + side * 2.6 + Vector3(0, 1.7, 0) + Vector3(-sin(sm.heading), 0, -cos(sm.heading)) * 2.2
	w.player.place(eye.x, eye.z)
	for f in 60: await process_frame
	w.player.position.y = sm.global_position.y + 1.7
	var to: Vector3 = sm.global_position + Vector3.UP * 0.5 - w.player.position
	w.player.yaw = atan2(-to.x, -to.z); w.player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	for f in 40: await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://shots/review/w20")
	root.get_texture().get_image().save_png("res://shots/review/w20/sled_parked.png")
	# rear three-quarter
	var eye2: Vector3 = sm.global_position - side * 2.4 + Vector3(-sin(sm.heading), 0, -cos(sm.heading)) * -2.6
	w.player.place(eye2.x, eye2.z)
	for f in 30: await process_frame
	w.player.position.y = sm.global_position.y + 1.5
	var to2: Vector3 = sm.global_position + Vector3.UP * 0.5 - w.player.position
	w.player.yaw = atan2(-to2.x, -to2.z); w.player.pitch = atan2(to2.y, Vector2(to2.x, to2.z).length())
	for f in 30: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/review/w20/sled_rear.png")
	w._mount_vehicle(sm); w.player.yaw = sm.heading; w.player.pitch = -0.12
	sm._warm_s = 1.0; sm.try_start()
	for f in 40: await process_frame
	sm.sim_input = true; sm.sim_throttle = 1.0
	var ms: Array[float] = []; var t_prev := Time.get_ticks_usec()
	for f in 1500:
		var k: int = mini(i0 + 4 + int(sm.distance_m / 2.5) + 3, pts.size() - 1)
		var d: Vector2 = (pts[k] as Vector2) - Vector2(sm.global_position.x, sm.global_position.z)
		sm.sim_steer = clampf(angle_difference(sm.heading, atan2(-d.x, -d.y)) * 2.0, -1, 1)
		w.player.yaw = sm.heading
		await process_frame
		var now := Time.get_ticks_usec(); ms.append((now - t_prev) / 1000.0); t_prev = now
		if f == 359:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://shots/review/w20/sled_riding.png")
	ms.sort(); var hitch := 0
	for v in ms: hitch += 1 if v > 50.0 else 0
	print("DRIVE frames %d p50 %.1f p95 %.1f p99 %.1f max %.1f hitches>50ms %d dist %.0f m" % [ms.size(), ms[ms.size() / 2], ms[int(ms.size() * 0.95)], ms[int(ms.size() * 0.99)], ms[-1], hitch, sm.distance_m])
	# night, engine running, headlight on the road ahead
	sm.sim_throttle = 0.0
	for f in 120: await process_frame
	w.clock.hour = 22.5; w.sky_rig.apply_hour(22.5)
	w.player.yaw = sm.heading; w.player.pitch = -0.08
	for f in 90: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/review/w20/sled_night.png")
	print("SHOT speed %.1f surface %s" % [sm.speed, sm.last_surface])
	quit(0)
