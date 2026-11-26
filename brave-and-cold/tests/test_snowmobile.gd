extends SceneTree
## W20 V0 snowmobile: controller on the real terrain / road / forest. Road speed, off-road limits, steering,
## tree crash (thrown, damage, never inside a trunk), mount / dismount, fuel burn, out of fuel.
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func drive(sm: Snowmobile, seconds: float, thr: float, steer := 0.0, follow: Array = []) -> void:
	sm.sim_input = true; sm.sim_throttle = thr; sm.sim_steer = steer; sm.sim_brake = 0.0
	var t := 0.0; var wp := 0
	while t < seconds:
		if not follow.is_empty() and wp < follow.size():
			var target: Vector2 = follow[wp]
			var d := target - Vector2(sm.global_position.x, sm.global_position.z)
			if d.length() < maxf(6.0, absf(sm.speed) * 0.9): wp += 1
			else:
				var want := atan2(-d.x, -d.y)
				sm.sim_steer = clampf(angle_difference(sm.heading, want) * 2.0, -1.0, 1.0)
		sm._process(1.0 / 60.0); t += 1.0 / 60.0
		if t > 0.0 and int(t * 60.0) % 30 == 0: await process_frame
	sm.sim_throttle = 0.0; sm.sim_steer = 0.0
func run() -> void:
	create_timer(170).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(20261118)
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 600:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null: break
	w.out_path = ""; w.player.god = true; w.clock.hour = 11.0
	# a straight-ish stretch of road: 40 consecutive points (~ 40 * STEP m) far from the town
	var pts: Array = w.road.points
	var start := -1
	for i in range(0, pts.size() - 60, 7):
		var a: Vector2 = pts[i]; var b: Vector2 = pts[i + 40]
		if a.distance_to(b) > 0.9 * a.distance_to(pts[i + 20]) * 2.0 and (w.stores.is_empty() or a.distance_to(Vector2(w.stores[0].global_position.x, w.stores[0].global_position.z)) > 250.0):
			start = i; break
	check(start >= 0, "found a straight road stretch")
	var p0: Vector2 = pts[start]; var p1: Vector2 = pts[start + 3]
	var sm: Snowmobile = w.spawn_snowmobile(p0.x, p0.y, atan2(-(p1.x - p0.x), -(p1.y - p0.y)), 15.0)
	w.player.place(p0.x + 1.2, p0.y + 1.2)
	for i in 10: await process_frame
	# mount
	check(sm.can_mount(w.player), "the player can reach the seat")
	w._mount_vehicle(sm)
	check(w.player.riding == sm and not sm.engine_on, "W20e: mounting seats the player; the engine stays off until started")
	w.clock.hour = 12.0
	var cold := sm.start_chance()
	check(cold > 0.2 and cold < 1.0, "a cold engine may need several pulls (%.2f per pull)" % cold)
	sm._warm_s = 1.0   # warm: first pull
	var noise0: float = w.noise_bus.last_radius; w.noise_bus.last_radius = 0.0
	check(sm.try_start() and w.noise_bus.last_radius >= 60.0, "a start attempt is loud (%.0f m)" % w.noise_bus.last_radius)
	await drive(sm, 0.5, 0.0)
	check(sm.engine_on, "a warm engine catches on the first pull")
	check(sm._shot.stream == null or (sm._shot.playing and not sm._idle_lo.playing), "W20f: while the warm-up clip plays the loop is silent (one engine voice)")
	await drive(sm, 0.2, 1.0)
	check(not sm._shot.playing and (sm._idle_lo.stream == null or sm._idle_lo.playing), "W20f: throttle cuts the warm-up clip and the running loop takes over")
	await drive(sm, 4.0, 0.0)
	await drive(sm, 6.0, 0.0)
	check(sm._idle_lo.stream == null or sm._idle_lo.playing, "after the warm-up clip the recorded idle loop carries the sound")
	var idle_pitch: float = sm._idle_lo.pitch_scale
	check(w.player.position.distance_to(sm.to_global(Snowmobile.SEAT_EYE)) < 0.05, "the eye sits on the seat")
	# road speed
	var follow: Array = []
	for i in range(start + 1, mini(start + 160, pts.size())):   # contiguous points only (the list joins several roads)
		if (pts[i] as Vector2).distance_to(pts[i - 1]) > 8.0: break
		if i > start + 2: follow.append(pts[i])
	print("SLED follow points %d" % follow.size())
	var fuel0 := sm.fuel_l; var d0 := sm.distance_m
	await drive(sm, 9.0, 1.0, 0.0, follow)
	print("SLED flights on the road ", sm.flights, " bottomed ", sm.bottomed)
	print("SLED road speed %.2f m/s surface %s dist %.0f m crashes %d hit %s at %s" % [sm.speed, sm.last_surface, sm.distance_m - d0, sm.crashes, sm.last_hit, str(sm.global_position)])
	check(sm.speed > 14.0 and sm.speed <= Snowmobile.MAX_ROAD + 0.01, "W25 S8: on the road it runs fast, 14-20 m/s (%.1f)" % sm.speed)
	check(sm.roost > 0.2 and sm._spray.emitting, "W25 S8: the track throws a snow roost at speed (%.2f)" % sm.roost)
	check(sm._idle_lo.stream == null or (sm._idle_lo.pitch_scale > idle_pitch + 0.08 and sm._idle_lo.pitch_scale <= Snowmobile.PITCH_MAX + 0.001), "W20f: the revs lift the pitch only a little, close to the recording (%.2f -> %.2f)" % [idle_pitch, sm._idle_lo.pitch_scale])
	var db_free: float = sm._idle_lo.volume_db
	w.hud.radio_heading = "PERSONAL WALKIE • FIELD DISPATCH • test"
	for i in 30:
		sm._process(1.0 / 60.0); w.hud.radio_heading = "PERSONAL WALKIE • FIELD DISPATCH • test"
	check(sm._idle_lo.stream == null or sm._idle_lo.volume_db < db_free - 10.0, "W20f: the engine ducks under a radio message (%.1f -> %.1f dB)" % [db_free, sm._idle_lo.volume_db])
	w.hud.radio_heading = ""
	for i in 120: sm._process(1.0 / 60.0)
	check(w.player.position.distance_to(sm.to_global(Snowmobile.SEAT_EYE)) < 0.05, "the rider travels with the sled")
	var used := fuel0 - sm.fuel_l; var km := (sm.distance_m - d0) / 1000.0
	check(used > 0.0 and used / maxf(km, 0.01) < 0.6, "fuel burns gently: %.3f L over %.2f km" % [used, km])
	# coast to a stop
	await drive(sm, 8.0, 0.0)
	check(absf(sm.speed) < 0.5, "it coasts to a stop with no throttle (%.2f)" % sm.speed)
	# steering
	sm.global_position = w._ground(p0.x, p0.y); sm.heading = atan2(-(p1.x - p0.x), -(p1.y - p0.y)); sm._settle(0.0)   # back on the open road (the coast-down may end by the trees)
	sm.speed = 0.0; sm.lat = 0.0
	var h0 := sm.heading
	await drive(sm, 2.0, 0.5, 1.0)
	check(absf(angle_difference(h0, sm.heading)) > 0.4, "A/D steers (%.2f rad)" % absf(angle_difference(h0, sm.heading)))
	check(sm.lean > 0.03, "W25 S8: it leans into a left turn (%.2f rad)" % sm.lean)
	# agility: from 10 m/s, full lock for 1.5 s turns well past a quarter circle (the old sled managed ~0.8 rad)
	sm.speed = 10.0; sm.lat = 0.0; var h1 := sm.heading
	await drive(sm, 1.5, 1.0, -1.0)
	check(absf(angle_difference(h1, sm.heading)) > 1.4, "W25 S8: quick to turn at speed (%.2f rad in 1.5 s on %s, air %s, %.1f m/s)" % [absf(angle_difference(h1, sm.heading)), sm.last_surface, str(sm.airborne), sm.speed])
	await drive(sm, 6.0, 0.0)
	# off-road surfaces are slower than the road
	var off := Vector3(p0.x, 0, p0.y) + Vector3(60, 0, 0)
	sm.global_position = w._ground(off.x, off.z); sm.speed = 0.0
	var vmax := sm.surface_max()
	check(not w.road.is_near(off.x, off.z, 4.0) and vmax <= Snowmobile.MAX_TRACK, "off the road the snow limits it (%s, %.0f m/s)" % [sm.last_surface, vmax])
	# tree crash: aim at a real trunk from 14 m at speed
	var trunk := Vector3.INF
	for arr: Array in w.forest._trunks.values():
		for t: Vector3 in arr:
			if Vector2(t.x, t.y).distance_to(Vector2(w.player.position.x, w.player.position.z)) < 400 and t.z > 0.15:
				trunk = t; break
		if trunk.is_finite(): break
	check(trunk.is_finite(), "found a trunk to hit")
	var app := Vector2(trunk.x, trunk.y) + Vector2(6, 0)
	w._mount_vehicle(sm)
	sm.global_position = w._ground(app.x, app.y); sm.heading = atan2(-(trunk.x - app.x), -(trunk.y - app.y)); sm.speed = 11.0; sm.condition = 100.0
	var hp0: float = w.player.health; var c0 := sm.crashes
	w.player.god = false
	await drive(sm, 3.0, 1.0)
	w.player.god = true
	var dmin := Vector2(sm.global_position.x, sm.global_position.z).distance_to(Vector2(trunk.x, trunk.y))
	check(dmin >= trunk.z + Snowmobile.RADIUS - 0.05, "never inside the trunk (%.2f m)" % dmin)
	check(sm.crashes > c0 and sm.condition < 100.0 and w.player.riding == null and w.player.health < hp0, "a fast tree hit throws the rider, hurts and damages the sled")
	check(sm.engine_on, "W20e: a crash throws the rider but leaves the engine running")
	# headlight at night is a lure; off by the rider = no lure
	var lures := [0]
	w.noise_bus.light.connect(func(_p: Vector3, _r: float, src: Object) -> void: if src == sm: lures[0] += 1)
	w.clock.hour = 23.0; w.sky_rig.apply_hour(23.0)
	await drive(sm, 1.2, 0.0)
	check(sm._head.visible and lures[0] > 0, "running at night, the headlight shines and draws infected (%d lures)" % lures[0])
	sm.headlight_on = false; lures[0] = 0
	await drive(sm, 1.2, 0.0)
	check(not sm._head.visible and lures[0] == 0, "headlight off: dark and no light lure (the engine is still heard)")
	sm.headlight_on = true
	sm.stop_engine()
	await drive(sm, 1.0, 0.0)
	check(not sm.engine_on and not sm._head.visible and not sm._idle_lo.playing, "shutting off: lights out, the idle fades away")
	# out of fuel
	w._mount_vehicle(sm); sm.fuel_l = 0.0008; sm._warm_s = 1.0; sm.try_start()   # (idle burn alone empties it if the sled sits against the trunk)
	await drive(sm, 0.5, 0.0)
	await drive(sm, 3.0, 1.0)
	check(not sm.engine_on and sm.fuel_l == 0.0 and not sm.try_start(), "running dry stops the engine and it won't restart")
	sm.dismount()
	check(w.player.riding == null and w.player.position.distance_to(sm.global_position) < 3.0, "getting off puts the player beside the sled (%s, %.2f m)" % [str(w.player.riding), w.player.position.distance_to(sm.global_position)])
	var sd: Dictionary = JSON.parse_string(JSON.stringify(w._save_data()))
	var mine: Dictionary = {}
	for v: Dictionary in sd.vehicles:
		if absf(float(v.x) - sm.global_position.x) < .01: mine = v
	check(not mine.is_empty() and absf(float(mine.condition) - sm.condition) < .01 and absf(float(mine.fuel) - sm.fuel_l) < .01, "the parked sled is saved with place, fuel and condition")
	print("RESULT %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
