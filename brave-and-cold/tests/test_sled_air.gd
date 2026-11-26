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
	var flew := false; var top := 0.0
	for f in frames:
		sm._process(1.0 / 60.0)
		if sm.airborne: flew = true
		if f % 20 == 0: await process_frame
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
	# 1 flat ground at speed: stays planted
	sm.speed = 14.0
	var r0 := await ride(sm, 60, 1.0)
	check(not r0.flew, "W25 S10: flat ground at speed stays planted (no chatter hops)")
	# 2 a 1.4 m kicker over 9 m at ~15 m/s: real air, a soft landing, still riding
	kicker(spot, 1.4, 9.0)
	sm.global_position = w._ground(spot.x - 30.0, spot.y); sm.heading = -PI * 0.5; sm.speed = 15.0; sm.lat = 0.0; sm._settle(0.0)
	var r1 := await ride(sm, 240, 1.0)
	print("AIR1 t %.2f s  h %.2f m  impact %.1f m/s  riding %s  cond %.0f" % [sm.last_air_s, sm.last_air_h, sm.last_impact, str(w.player.riding != null), sm.condition])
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
	print("SLED_AIR_TEST checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
