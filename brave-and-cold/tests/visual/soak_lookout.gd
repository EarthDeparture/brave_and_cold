extends SceneTree
## Troy 11-06: visuals freeze (audio + footsteps go on) after ~30 min, walking round the fire lookout.
## Real-time, rendered, unfrozen world: tower room -> stairs -> compound gate (open, through, close) -> trail
## outward ~300 m -> back -> gate -> stairs up -> repeat, for mins= minutes. Every 15 s: fps, worst frame,
## video/texture/buffer memory, objects, nodes, draws. Gate prompt checked on the leaf both ways.
var w: Node3D
var mins := 35.0
var failed := ""
var t0 := 0
var next_mon := 0.0
var worst_ms := 0.0
var _last_us := 0
var laps := 0
var gate_checks := 0
var gate_fail := 0

func _initialize() -> void: call_deferred("run")

func now() -> float: return (Time.get_ticks_msec() - t0) / 1000.0

func mon() -> void:
	var P := Performance
	print("LSOAK t=%d lap=%d fps=%d worst_ms=%.0f vmem=%.1f tex=%.1f buf=%.1f obj=%d res=%d nodes=%d orphan=%d draws=%d prims=%d hour=%.1f wx=%d pos=%s" % [
		int(now()), laps, int(P.get_monitor(P.TIME_FPS)), worst_ms,
		P.get_monitor(P.RENDER_VIDEO_MEM_USED) / 1048576.0, P.get_monitor(P.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		P.get_monitor(P.RENDER_BUFFER_MEM_USED) / 1048576.0, int(P.get_monitor(P.OBJECT_COUNT)),
		int(P.get_monitor(P.OBJECT_RESOURCE_COUNT)), int(P.get_monitor(P.OBJECT_NODE_COUNT)),
		int(P.get_monitor(P.OBJECT_ORPHAN_NODE_COUNT)), int(P.get_monitor(P.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(P.get_monitor(P.RENDER_TOTAL_PRIMITIVES_IN_FRAME)), float(w.clock.hour), int(w.weather.state),
		str(w.player.position.snapped(Vector3.ONE))])
	worst_ms = 0.0

func frame() -> void:
	await process_frame
	var us := Time.get_ticks_usec()
	if _last_us > 0: worst_ms = maxf(worst_ms, (us - _last_us) / 1000.0)
	_last_us = us
	if now() >= next_mon:
		next_mon += 15.0; mon()

func walk(target: Vector3, max_s := 40.0) -> bool:
	var t_end := now() + max_s
	while now() < t_end:
		var d := Vector2(target.x - w.player.position.x, target.z - w.player.position.z)
		if d.length() < 0.3:
			w.player.sim_dir = Vector3.ZERO; return true
		var dir := d.normalized()
		w.player.sim_dir = Vector3(dir.x, 0, dir.y)
		w.player.yaw = atan2(-dir.x, -dir.y); w.player.pitch = -0.08
		w.player.rotation.y = w.player.yaw; w.player.cam.rotation.x = w.player.pitch
		await frame()
	failed = "blocked at %s -> %s" % [w.player.position, target]
	print("LSOAK_STUCK ", failed)
	w.player.sim_dir = Vector3.ZERO
	# unstick: hop to the target (the crash hunt goes on; the stuck spot is reported)
	w.player.position = Vector3(target.x, w.player.ground_at(target.x, target.z) + 0.1, target.z) if target.y < 250 else target
	return false

func chain(route: Array) -> void:
	for p: Vector3 in route: await walk(p)

## Use the gate the way the player does: the prompt must be on the leaf and within reach.
func use_gate(prefix: String) -> void:
	var b: RefugeBoundary = w.opening.boundary
	for entry: Dictionary in w.opening.actions():
		if not String(entry.text).begins_with(prefix): continue
		gate_checks += 1
		var leaf_mid := b.to_global(b.ground_local(lerpf(.4, b.leaf_end(b.gate_k).x, .7), lerpf(7.0, b.leaf_end(b.gate_k).y, .7)))
		var ep: Vector3 = entry.pos
		var on_leaf := Vector2(ep.x, ep.z).distance_to(Vector2(leaf_mid.x, leaf_mid.z)) < 0.15
		var reach: float = w.player.position.distance_to(ep)
		if not on_leaf or reach > 2.6:
			gate_fail += 1; print("LSOAK_GATE_BAD ", prefix, " on_leaf=", on_leaf, " reach=", reach)
		var e: Dictionary = entry.duplicate(); e.auto = true
		w._act_begin(e)
		for i in 240:
			await frame()
			if w._act.is_empty(): break
		for i in 90:   # let the leaf swing (1.25 s)
			await frame()
		print("LSOAK_GATE ", prefix, " open=", b.gate_open, " k=%.2f" % b.gate_k, " blocked=", b.gate_blocked)
		return
	gate_fail += 1; print("LSOAK_GATE_MISSING ", prefix)

func run() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("mins="): mins = float(a.trim_prefix("mins="))
	root.size = Vector2i(1600, 900); SaveGame.pending = {}; seed(20261107)
	Settings.load_all(); Settings.graphics = "quality"
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 1200:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	w.out_path = ""
	w.player.god = true; w.player.sim_on = true; w.player.sim_dir = Vector3.ZERO
	print("LSOAK driver=", RenderingServer.get_current_rendering_driver_name())
	t0 = Time.get_ticks_msec()
	var tower: FireLookout = w.fire_lookout
	var stairs: Array = [tower.to_global(Vector3(0,0,2.8)), tower.to_global(Vector3(3.45,0,2.3)), tower.to_global(Vector3(4.45,0,2.1)), tower.to_global(Vector3(5.80,0,2.1))]
	for flight in range(FireLookout.FLIGHT_COUNT - 1, -1, -1):
		var z: float = 2.1 if flight % 2 == 0 else -2.1
		stairs.append(tower.to_global(Vector3(FireLookout.STAIR_LANES[flight % 2], 0, z)))
		if flight > 0: stairs.append(tower.to_global(Vector3(FireLookout.STAIR_LANES[(flight - 1) % 2], 0, z)))
	var path: Array = []
	for row: Array in tower.site.path.points_world_xyz: path.append(Vector3(row[0], row[1], row[2]))
	if path[0].distance_to(tower.global_position) > path[-1].distance_to(tower.global_position): path.reverse()
	var b: RefugeBoundary = w.opening.boundary
	var out_n := mini(path.size(), 140)
	while now() < mins * 60.0:
		laps += 1
		if not tower.door_open: tower.toggle_door()
		await chain(stairs)
		await walk(b.to_global(Vector3(1.9, 0, 5.2)))
		if not b.gate_open: await use_gate("Open compound gate")
		if b.gate_k < 0.9: gate_fail += 1; print("LSOAK_GATE_BAD opened from inside but swung toward us k=", b.gate_k)
		await walk(b.to_global(Vector3(1.9, 0, 8.8)))
		await walk(b.to_global(Vector3(2.1, 0, 10.2)))
		await use_gate("Close compound gate")
		var start := 0; var best := INF
		for i in path.size():
			var d: float = Vector2(path[i].x, path[i].z).distance_squared_to(Vector2(w.player.position.x, w.player.position.z))
			if d < best: best = d; start = i
		var outward: Array = path.slice(start, out_n)
		await chain(outward)
		outward.reverse()
		await chain(outward)
		await walk(b.to_global(Vector3(2.3, 0, 8.0)))
		await use_gate("Open compound gate")   # from the trail side: swings in, away from us
		if b.gate_k > -0.9: gate_fail += 1; print("LSOAK_GATE_BAD opened from outside but swung toward us k=", b.gate_k)
		await walk(b.to_global(Vector3(1.9, 0, 5.2)))
		await walk(b.to_global(Vector3(2.1, 0, 3.8)))
		await use_gate("Close compound gate")
		var up: Array = stairs.duplicate(); up.reverse()
		await chain(up)
		await walk(tower.to_global(Vector3(.65, 0, .05)))
		print("LSOAK_LAP ", laps, " t=", int(now()))
	mon()
	print("LSOAK done laps=", laps, " gate_checks=", gate_checks, " gate_fail=", gate_fail)
	quit(0)
