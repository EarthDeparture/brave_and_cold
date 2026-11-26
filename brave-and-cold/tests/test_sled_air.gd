extends SceneTree
## W25 S10: the sled leaves the ground off a lip at speed, flies an arc, lands (soft = rides on; a big drop hurts / throws).
var checks := 0
var failures := 0
var w: Node3D
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
## A kicker along +X from o: ramp up `h` over `ramp` m, then a sharp lip back to the old ground; 7 m wide.
func kicker(o: Vector2, h: float, ramp: float) -> void:
	var d: Terrain3DData = w.terrain.data
	for x in range(-2, int(ramp) + 2):
		for z in range(-4, 5):
			var p := Vector3(o.x + x, 0, o.y + z)
			var base: float = d.get_height(p)
			var add := h * clampf(float(x) / ramp, 0.0, 1.0) if x <= int(ramp) else 0.0
			if add > 0.0: d.set_height(p, base + add)
	d.update_maps(Terrain3DRegion.TYPE_HEIGHT, true, false)
func ride(sm: Snowmobile, frames: int, thr: float) -> Dictionary:
	sm.sim_input = true; sm.sim_throttle = thr; sm.sim_steer = 0.0
	var flew := false; var top := 0.0; var was := false; var landed_f := -1
	for f in frames:
		sm._process(1.0 / 60.0)
		if sm.airborne: flew = true
		if flew and not sm.airborne and landed_f < 0: landed_f = f
		if landed_f >= 0 and f - landed_f > 25: break   # landed and rode on: stop before the tree line
		if sm.airborne != was or (sm.airborne and f % 10 == 0): print("  air %s pitch %.2f rate %.2f vy %.2f thr %.1f" % [str(sm.airborne), sm._pitch, sm.pitch_rate, sm.vy, sm.throttle])
		was = sm.airborne
		if f % 20 == 0: await process_frame
	sm.sim_brake = 0.0
	return {"flew": flew}
func run() -> void:
	create_timer(240).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(5)
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	w.out_path = ""; w.player.god = true
	# a flat open spot: 80 m along +X clear of trees, road and water
	var spot := Vector2.INF
	for r in range(60, 900, 11):
		for a in range(0, 360, 7):
			var q := Vector2(cos(deg_to_rad(a)), sin(deg_to_rad(a))) * r
			var ok := true; var h0: float = w._ground_y(q.x, q.y)
			for k in range(-50, 31, 5):
				var s := q + Vector2(k, 0)
				if w.road.is_near(s.x, s.y, 12.0) or w.forest.resolve_trunks(s.x, s.y, 2.2).distance_to(s) > 0.01 or (w.ice != null and not is_nan(w.ice.ice_at(s.x, s.y))) or absf(w._ground_y(s.x, s.y) - h0) > 3.0:
					ok = false; break
			if ok: spot = q; break
		if spot != Vector2.INF: break
	check(spot != Vector2.INF, "found an open flat run (%s)" % str(spot))
	if spot == Vector2.INF: quit(1); return
	var sm: Snowmobile = w.spawn_snowmobile(spot.x - 45.0, spot.y, -PI * 0.5, 10.0)   # heading -PI/2 faces +X
	w._mount_vehicle(sm); sm._warm_s = 1.0; sm.try_start()
	sm.set_process(false)   # stepped by hand below (its own _process would double-step it on every awaited frame)
	# 1 flat ground at speed: stays planted
	sm.speed = 14.0
	var r0 := await ride(sm, 60, 1.0)
	check(not r0.flew, "W25 S10: flat ground at speed stays planted (no chatter hops)")
	# 2 a 1.4 m kicker over 9 m at ~15 m/s: real air, a soft landing, still riding
	kicker(spot, 1.4, 9.0)
	sm.global_position = w._ground(spot.x - 30.0, spot.y); sm.heading = -PI * 0.5; sm.speed = 15.0; sm.lat = 0.0; sm._settle(0.0)
	var r1 := await ride(sm, 240, 1.0)
	if DisplayServer.get_name() != "headless":
		# review frame: replay the jump with a side camera and grab the top of the arc
		sm.global_position = w._ground(spot.x - 30.0, spot.y); sm.heading = -PI * 0.5; sm.speed = 15.0; sm.lat = 0.0; sm._settle(0.0)
		var cam := Camera3D.new(); root.add_child(cam); cam.make_current(); cam.fov = 55.0
		w.hud.hide(); root.size = Vector2i(1600, 900); w.clock.time_scale = 0.0; w.clock.hour = 12.5; w.sky_rig.apply_hour(12.5)
		sm.sim_input = true; sm.sim_throttle = 1.0
		var shot := false
		for f in 240:
			sm._process(1.0 / 60.0)
			cam.global_position = Vector3(sm.global_position.x - 4.0, w._ground_y(sm.global_position.x, sm.global_position.z + 11.0) + 1.6, sm.global_position.z + 11.0)
			cam.look_at(sm.global_position + Vector3(0, 0.6, 0))
			await process_frame
			if sm.airborne and sm.vy < 0.3 and not shot:
				await RenderingServer.frame_post_draw
				DirAccess.make_dir_recursive_absolute("res://shots/review/sled")
				root.get_texture().get_image().save_png("res://shots/review/sled/06_jump_apex.png"); shot = true
		cam.queue_free(); w.player.cam.make_current()
	print("AIR1 t %.2f s  h %.2f m  impact %.1f m/s  riding %s  cond %.0f  crashes %d hit %s  hard %d" % [sm.last_air_s, sm.last_air_h, sm.last_impact, str(w.player.riding != null), sm.condition, sm.crashes, sm.last_hit, sm.landings_hard])
	check(r1.flew and sm.last_air_s > 0.35 and sm.last_air_h > 0.3, "it gets air off a lip at speed (%.2f s, %.2f m)" % [sm.last_air_s, sm.last_air_h])
	check(w.player.riding == sm and not sm.airborne, "a modest jump lands and rides on")
	check(w.player.position.distance_to(sm.to_global(Snowmobile.SEAT_EYE)) < 0.3, "the rider flies with the sled")
	# 3 off a 3.5 m lip at 20 m/s: a big hit (damage; hurt or thrown)
	var spot2 := spot + Vector2(0, 0)
	kicker(spot2 + Vector2(0, 0), 2.1, 9.0)   # stacks: 3.5 m lip
	w._mount_vehicle(sm)
	sm.global_position = w._ground(spot.x - 40.0, spot.y); sm.heading = -PI * 0.5; sm.speed = 20.0; sm.lat = 0.0; sm._settle(0.0); sm.condition = 100.0
	var c0 := sm.condition
	await ride(sm, 300, 1.0)
	print("AIR2 t %.2f s  h %.2f m  impact %.1f m/s  hard %d  cond %.0f  riding %s" % [sm.last_air_s, sm.last_air_h, sm.last_impact, sm.landings_hard, sm.condition, str(w.player.riding != null)])
	check(sm.last_air_s > 0.6, "a big lip at full speed is a long flight (%.2f s)" % sm.last_air_s)
	# 4 W25 S11 preload: Space held then let go on flat ground at speed pops the sled off the snow
	w._mount_vehicle(sm)
	sm.global_position = w._ground(spot.x - 40.0, spot.y + 20.0); sm.heading = -PI * 0.5; sm.speed = 12.0; sm.condition = 100.0; sm._settle(0.0)
	sm.sim_input = true; sm.sim_throttle = 0.6; sm.sim_preload = 1.0
	for f in 40: sm._process(1.0 / 60.0)
	sm.sim_preload = 0.0
	var top := 0.0; var y0: float = sm._g_prev
	for f in 60:
		sm._process(1.0 / 60.0); top = maxf(top, sm._hull_y + Snowmobile.G / Snowmobile.K_SPRING - sm._g_prev)
	check(top > 0.05, "W25 S11: a pre-loaded pop lifts the sled (%.2f m)" % top)
	# 5 W25 S11 (Troy): on the lake the sled rides the ice sheet, not the lake bed under it
	var lake := Vector2.INF
	for r in range(40, 900, 13):
		for a in range(0, 360, 11):
			var q := Vector2(cos(deg_to_rad(a)), sin(deg_to_rad(a))) * r
			if not is_nan(w.ice.ice_at(q.x, q.y)) and not w.road.is_near(q.x, q.y, 20.0) and w.terrain.data.get_height(Vector3(q.x, 0, q.y)) < w._ground_y(q.x, q.y) - 0.5:
				lake = q; break
		if lake != Vector2.INF: break
	check(lake != Vector2.INF, "found open lake ice over a deeper bed (%s)" % str(lake))
	if lake != Vector2.INF:
		sm.global_position = Vector3(lake.x, w._ground_y(lake.x, lake.y), lake.y); sm.speed = 8.0; sm._settle(0.0)
		sm.sim_throttle = 1.0; sm.sim_preload = 0.0
		var worst := 0.0; var on_ice := 0
		for f in 120:
			sm._process(1.0 / 60.0)
			var gx: float = w._ground_y(sm.global_position.x, sm.global_position.z)
			if not is_nan(w.ice.ice_at(sm.global_position.x, sm.global_position.z)):
				worst = maxf(worst, gx - sm.global_position.y); on_ice += int(sm.last_surface == "ice")
		check(worst < 0.12 and on_ice > 30, "the sled rides on top of the ice (deepest %.2f m below it, %d frames on ice)" % [worst, on_ice])
		# W25 S12: ice is glare-slick - braking from 12 m/s it skates on far longer than on snow
		var brake_run := func(at: Vector2) -> float:
			sm.global_position = Vector3(at.x, w._ground_y(at.x, at.y), at.y); sm.speed = 12.0; sm.lat = 0.0; sm._settle(0.0)
			sm.sim_throttle = 0.0; sm.sim_brake = 1.0
			var d0 := sm.distance_m
			for f in 60: sm._process(1.0 / 60.0)
			sm.sim_brake = 0.0
			return sm.speed
		var v_ice: float = brake_run.call(lake)
		var v_snow: float = brake_run.call(spot + Vector2(-40.0, 0.0))
		check(v_ice > 7.0 and v_snow < 4.0, "W25 S12: 1 s on the brakes from 12 m/s: ice %.1f m/s left, snow %.1f" % [v_ice, v_snow])
		# W25 S13: full throttle + full lock on ice spins it round (the tail kicks out), the travel lags behind
		sm.global_position = Vector3(lake.x, w._ground_y(lake.x, lake.y), lake.y); sm.speed = 10.0; sm.lat = 0.0; sm.yaw_rate = 0.0; sm._settle(0.0)
		var h0 := sm.heading; var p0 := sm.global_position
		sm.sim_throttle = 1.0; sm.sim_steer = 1.0
		var on_i := 0
		for f in 90:
			sm._process(1.0 / 60.0); on_i += int(sm.last_surface == "ice")
		sm.sim_steer = 0.0
		var travel := Vector2(sm.global_position.x - p0.x, sm.global_position.z - p0.z)
		var turned := absf(angle_difference(h0, sm.heading))
		print("ICE_SPIN turned %.2f rad, lat %.1f, speed %.1f, frames on ice %d" % [turned, sm.lat, sm.speed, on_i])
		check(turned > 2.4 and on_i > 60, "W25 S13: full throttle + lock on ice spins it round (%.2f rad in 1.5 s)" % turned)
		check(absf(sm.lat) > 2.0, "and it slides while it spins (lat %.1f m/s)" % sm.lat)
		# 6 no fishing hole on the road, even where the road runs over the ice
		var ri := -1
		for i in range(0, w.road.points.size(), 3):
			var rp: Vector2 = w.road.points[i]
			if not is_nan(w.ice.ice_at(rp.x, rp.y)): ri = i; break
		if ri >= 0:
			var rp2: Vector2 = w.road.points[ri]
			check(not w.can_chop_hole(rp2.x, rp2.y) and not w.can_chop_hole(rp2.x + 4.0, rp2.y), "W25 S11: no fishing hole on the ice road")
		if w.player.riding != null: sm.dismount()
		check(w.can_chop_hole(lake.x, lake.y), "open lake ice still takes a hole")
	print("SLED_AIR_TEST checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
