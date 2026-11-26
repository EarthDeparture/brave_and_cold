extends SceneTree
## W25 S7 road review: the baked switchback route after benching. Measures the drivable grade / bend radius on the
## final ground and grabs driver-eye + aerial views of the climb. -> res://shots/review/road/<name>.png
var w: Node3D
func _initialize() -> void: call_deferred("run")
func gy(p: Vector2) -> float: return w._ground_y(p.x, p.y)
func look(from: Vector3, to: Vector3) -> void:
	w.player.position = from
	var d := (to - from)
	w.player.yaw = atan2(-d.x, -d.z); w.player.pitch = atan2(d.y, Vector2(d.x, d.z).length())
func grab(name: String) -> void:
	for f in 40: await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://shots/review/road")
	root.get_texture().get_image().save_png("res://shots/review/road/%s.png" % name)
	print("SHOT ", name)
func drive(i: int, name: String, ahead := 14) -> void:
	var P: Array[Vector2] = w.road.points
	var a: Vector2 = P[i]; var b: Vector2 = P[mini(i + ahead, P.size() - 1)]
	look(Vector3(a.x, gy(a) + 1.9, a.y), Vector3(b.x, gy(b) + 1.2, b.y)); await grab(name)
func aerial(i: int, name: String, back := 70.0, up := 55.0) -> void:
	var P: Array[Vector2] = w.road.points
	var c: Vector2 = P[i]
	var dir := (P[mini(i + 8, P.size() - 1)] - P[maxi(i - 8, 0)]).normalized()
	var side := Vector2(-dir.y, dir.x)
	var e := c - side * back
	look(Vector3(e.x, gy(c) + up, e.y), Vector3(c.x, gy(c), c.y)); await grab(name)
func run() -> void:
	root.size = Vector2i(1600, 900); SaveGame.pending = {}; seed(9)
	Settings.load_all(); Settings.graphics = "quality"
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 1500:
		await process_frame
		if w.opening != null and bool(w.get("built")) and w.pop != null: break
	w.out_path = ""; w.player.god = true; w.clock.time_scale = 0.0; w.hud.hide(); w.viewmodel.visible = false
	w.player.frozen = true; w.player.sim_on = false
	w.weather.lock_state(Weather.S.CLEAR); w.weather.advance(240, 0)
	w.clock.hour = 13.0; w.sky_rig.apply_hour(13.0)
	# measured on the final ground (what the sled drives): grade over 20 m, bend radius over +-10 m
	var P: Array[Vector2] = w.road.points
	var dist: Array[float] = [0.0]
	for i in range(1, P.size()): dist.append(dist[-1] + P[i].distance_to(P[i - 1]))
	var gs: Array[float] = []; var over10 := 0.0; var over14 := 0.0; var gmax := 0.0; var imax := 0
	var j := 0
	for i in P.size():
		while j < P.size() - 1 and dist[j] - dist[i] < 20.0: j += 1
		if dist[j] - dist[i] < 19.0: break
		var g := absf(gy(P[j]) - gy(P[i])) / (dist[j] - dist[i])
		gs.append(g)
		if g > 0.10: over10 += 2.5
		if g > 0.14: over14 += 2.5
		if g > gmax: gmax = g; imax = i
	var sorted := gs.duplicate(); sorted.sort()
	print("ROAD_REVIEW len %.0f m  grade p50 %.1f%% p90 %.1f%% max %.1f%% at %d %s  >10%%: %.0f m  >14%%: %.0f m  bench cut %.1f fill %.1f" % [
		dist[-1], sorted[sorted.size() / 2] * 100.0, sorted[int(sorted.size() * 0.9)] * 100.0, gmax * 100.0, imax, P[imax], over10, over14,
		w.road.bench_cut_max, w.road.bench_fill_max])
	# worst stretches by 100 m windows
	for k in range(0, gs.size() - 40, 40):
		var m := 0.0
		for q in range(k, k + 40): m = maxf(m, gs[q])
		if m > 0.13: print("ROAD_STEEP idx ", k, "-", k + 40, " ", P[k], " max %.1f%%" % (m * 100.0))
	await drive(380, "01_valley_bend")
	await drive(800, "02_first_climb")
	await drive(1090, "03_hairpin_approach", 10)
	await aerial(1105, "04_hairpin_aerial")
	await drive(1400, "05_hairpin2_approach", 10)
	await aerial(1404, "06_hairpin2_aerial")
	await aerial(1714, "07_hairpin3_aerial")
	await drive(1990, "08_east_switchback", 10)
	await aerial(2050, "09_east_switchbacks_aerial", 110.0, 90.0)
	await aerial(1337, "13_radar_track_crossing", 40.0, 30.0)
	await drive(imax, "10_steepest")
	await aerial(imax, "11_steepest_aerial")
	var hi: Vector2 = P[1600]
	look(Vector3(hi.x, gy(hi) + 220.0, hi.y + 160.0), Vector3(hi.x, gy(hi) - 40.0, hi.y - 120.0)); await grab("12_climb_overview")
	quit()
