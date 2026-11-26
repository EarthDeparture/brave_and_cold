extends SceneTree
## W25 S8 sled handling look: lean in a turn, the snow roost, the rider's leaned view. -> res://shots/review/sled/
var w: Node3D
var sm: Snowmobile
var cam: Camera3D
func _initialize() -> void: call_deferred("run")
func grab(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://shots/review/sled")
	root.get_texture().get_image().save_png("res://shots/review/sled/%s.png" % name)
	print("SHOT ", name, " speed %.1f lean %.2f lat %.2f roost %.2f surface %s" % [sm.speed, sm.lean, sm.lat, sm.roost, sm.last_surface])
func chase(back: float, side: float, up: float) -> void:
	var f := Vector3(-sin(sm.heading), 0, -cos(sm.heading)); var r := Vector3(cos(sm.heading), 0, -sin(sm.heading))
	cam.global_position = sm.global_position - f * back + r * side + Vector3.UP * up
	cam.look_at(sm.global_position + Vector3.UP * 0.8 + f * 1.0)
func run_for(frames: int, thr: float, steer: float, cb: Callable = Callable()) -> void:
	sm.sim_input = true; sm.sim_throttle = thr; sm.sim_steer = steer
	for f in frames:
		if cb.is_valid(): cb.call()
		await process_frame
func run() -> void:
	create_timer(240).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(20261118)
	root.size = Vector2i(1600, 900)
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	w.out_path = ""; w.player.god = true; w.clock.hour = 13.0; w.clock.time_scale = 0.0; w.hud.hide()
	w.weather.lock_state(Weather.S.CLEAR); w.weather.advance(240, 0); w.sky_rig.apply_hour(13.0)
	var pts: Array = w.road.points
	var i0 := 120
	var p0: Vector2 = pts[i0]; var p1: Vector2 = pts[i0 + 3]
	sm = w.spawn_snowmobile(p0.x, p0.y, atan2(-(p1.x - p0.x), -(p1.y - p0.y)), 15.0)
	w._mount_vehicle(sm); sm._warm_s = 1.0; sm.try_start()
	for f in 30: await process_frame
	w.player.yaw = sm.heading; w.player.pitch = -0.15
	sm.sim_input = true; sm.sim_steer = 0.0
	for f in 20: await process_frame
	await grab("00_rider_bars_rest")
	sm.sim_steer = 1.0
	for f in 30: await process_frame
	w.player.yaw = sm.heading; w.player.pitch = -0.15
	await grab("00b_rider_bars_left_lock")
	sm.sim_steer = 0.0
	print("BARS ", w.viewmodel.bars_dbg)
	cam = Camera3D.new(); cam.fov = 60.0; cam.far = 4000.0; root.add_child(cam); cam.make_current()
	# 1 road, full throttle along the road (follow the centreline)
	var follow := func() -> void:
		var k: int = mini(i0 + 4 + int(sm.distance_m / 2.5) + 4, pts.size() - 1)
		var d: Vector2 = (pts[k] as Vector2) - Vector2(sm.global_position.x, sm.global_position.z)
		sm.sim_steer = clampf(angle_difference(sm.heading, atan2(-d.x, -d.y)) * 2.0, -1, 1)
		chase(7.0, 2.0, 2.2)
	sm.sim_input = true; sm.sim_throttle = 1.0
	for f in 300:
		follow.call(); await process_frame
	await grab("01_road_speed_chase")
	# 2 off the road into open powder: a hard left carve, chase from behind-outside
	var off := Vector2.ZERO
	for a in range(0, 360, 20):
		for r in [60.0, 90.0, 130.0]:
			var q: Vector2 = p0 + Vector2(cos(deg_to_rad(a)), sin(deg_to_rad(a))) * float(r)
			if not w.road.is_near(q.x, q.y, 20.0) and w.forest.resolve_trunks(q.x, q.y, 25.0).distance_to(q) < 0.01 and (w.ice == null or is_nan(w.ice.ice_at(q.x, q.y))):
				off = q; break
		if off != Vector2.ZERO: break
	print("POWDER spot ", off)
	sm.global_position = w._ground(off.x, off.y); sm.speed = 0.0; sm.lat = 0.0
	await run_for(150, 1.0, 0.0, func() -> void: chase(7.0, -1.5, 2.0))
	await grab("02_powder_accel_chase")
	await run_for(40, 1.0, 1.0, func() -> void: chase(6.5, -3.5, 1.6))
	await grab("03_powder_carve_left")
	cam.global_position = sm.global_position + Vector3(cos(sm.heading), 0, -sin(sm.heading)) * -9.0 + Vector3.UP * 1.2
	cam.look_at(sm.global_position + Vector3.UP * 0.7)
	await grab("04_powder_carve_side")
	# 5 the rider's view mid-turn
	cam.clear_current(); w.player.get_viewport().get_camera_3d()
	w.player.cam.make_current()
	await run_for(30, 1.0, -1.0, func() -> void: w.player.yaw = sm.heading; w.player.pitch = -0.1)
	await grab("05_rider_view_right_turn")
	quit()
