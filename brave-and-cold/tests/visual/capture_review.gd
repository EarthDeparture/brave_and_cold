extends SceneTree
## R1 whole-game critical review vs The Long Dark: one fixed set of player-eye views across sky / light / weather,
## terrain + trees + snow, the town, interiors, an infected up close with the HUD, the gear screen.
## -> res://shots/review/<id>.png (1600x900). "-- only=<id>" for one shot.
var w: Node3D
var only := ""
var staged: Zombie
const OUT := "res://shots/review/"

func _initialize() -> void: call_deferred("run")

func frames(n: int) -> void:
	for i in n: await process_frame
	await RenderingServer.frame_post_draw

var probe := false
func view(eye: Vector3, target: Vector3, fov := 70.0) -> void:
	w.player.frozen = true
	w.player.sim_on = false
	w.player.position = eye
	w.player._ready_ground = true
	w.player._last_pos = eye
	w.player.cam.position = Vector3.ZERO
	w.player.cam.look_at(target)
	w.player.yaw = w.player.cam.rotation.y
	w.player.pitch = w.player.cam.rotation.x
	w.player.cam.fov = fov
	w.terrain.set_camera(w.player.cam)

func setup_time(hour: float, state: int, hud := false) -> void:
	w.clock.hour = hour
	w.weather.lock_state(state)
	w.weather.advance(240, 0)
	w.sky_rig.apply_hour(hour)
	w.player.god = true
	w.hud.show_monitor = false
	w.hud.show_dev = false
	if hud: w.hud.show()
	else: w.hud.hide()
	w.rifle_up = false
	if staged != null and is_instance_valid(staged):
		w.zombies.erase(staged); staged.queue_free(); staged = null

func eye_at(p: Vector3) -> Vector3:
	return Vector3(p.x, w.player.ground_at(p.x, p.z) + Player.EYE, p.z)

func shot(id: String) -> void:
	await frames(40)
	root.get_texture().get_image().save_png(OUT + id + ".png")
	print("REVIEW_CAPTURE ", id)
	if probe:
		var cam: Camera3D = root.get_viewport().get_camera_3d()
		for sp: Vector2 in [Vector2(150, 300), Vector2(300, 250), Vector2(500, 300), Vector2(700, 300), Vector2(900, 330), Vector2(1200, 330)]:
			var o := cam.project_ray_origin(sp); var dn := cam.project_ray_normal(sp)
			var t := 1.0
			while t < 6000.0:
				var q := o + dn * t
				var gh: float = w.terrain.data.get_height(q)
				if not is_nan(gh) and q.y < gh:
					var nrm: Vector3 = w.terrain.data.get_normal(q)
					print("PROBE ", id, " ", sp, " dist ", snappedf(t, 1), " at ", q.snapped(Vector3.ONE), " slope ", snappedf(rad_to_deg(acos(clampf(nrm.y, -1, 1))), 0.1))
					break
				t += maxf(1.0, t * 0.01)
			if t >= 6000.0: print("PROBE miss ", sp, " o ", o, " dn ", dn, " h0 ", w.terrain.data.get_height(o + dn * 300.0))

func valley_dir(o: Vector3) -> Vector3:
	var best := Vector3.FORWARD; var lo := INF
	for i in 24:
		var a := float(i) * TAU / 24.0
		var d := Vector3(cos(a), 0, sin(a))
		var s := 0.0
		for r in [250.0, 500.0, 800.0]:
			var q: Vector3 = o + d * r
			s += w.player.ground_at(q.x, q.z)
		if s < lo: lo = s; best = d
	return best

## only=a,b*,c: exact ids and prefix wildcards, mixed; a block guarded by want("x*") also runs for only=x_sub.
func want(id: String) -> bool:
	if only == "": return true
	for it: String in only.split(","):
		if it == id or (it.ends_with("*") and id.begins_with(it.trim_suffix("*"))) or (id.ends_with("*") and it.begins_with(id.trim_suffix("*"))):
			return true
	return false

func run() -> void:
	create_timer(400).timeout.connect(func() -> void: push_error("review capture timeout"); quit(2))
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("only="): only = a.trim_prefix("only=")
		if a == "probe": probe = true
	root.size = Vector2i(1600, 900); SaveGame.pending = {}; seed(20261029)
	Settings.load_all(); Settings.graphics = "quality"   # reviews compare on the Quality preset (tests no longer read the player's settings)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 1200:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	w.out_path = ""
	await frames(30)
	var lo: Vector3 = w.fire_lookout.global_position
	var vd := valley_dir(lo)
	var deck_eye: Vector3 = lo + vd * 2.2 + Vector3(0, FireLookout.DECK_Y + Player.EYE, 0)
	var deck_tgt: Vector3 = deck_eye + vd * 100.0 + Vector3(0, -9.0, 0)
	for v in [["vista_noon", 12.5, Weather.S.CLEAR], ["vista_dusk", 17.9, Weather.S.CLEAR], ["vista_overcast", 13.0, Weather.S.CLOUDY],
			["vista_snow", 13.0, Weather.S.SNOW], ["vista_night", 23.5, Weather.S.CLEAR], ["vista_dawn", 7.2, Weather.S.CLEAR]]:
		if not want(v[0]): continue
		setup_time(v[1], v[2]); view(deck_eye, deck_tgt, 65); await shot(v[0])
	var path: Array = w.fire_lookout.site.path.points_world_xyz
	var a: Array = path[75]; var b: Array = path[104]
	var t_eye := eye_at(Vector3(a[0], 0, a[2]))
	var t_tgt := t_eye + (Vector3(b[0], 0, b[2]) - Vector3(a[0], 0, a[2])).normalized() * 15.0 + Vector3(0, -1.6, 0)
	for v in [["trail_day", 11.0, Weather.S.CLEAR], ["trail_flurry", 14.7, Weather.S.FLURRY], ["trail_blizzard", 14.7, Weather.S.BLIZZARD], ["trail_dusk", 17.6, Weather.S.CLOUDY], ["trail_overcast", 12.5, Weather.S.CLOUDY]]:
		if not want(v[0]): continue
		setup_time(v[1], v[2]); view(t_eye, t_tgt, 70); await shot(v[0])
	if want("forest_side"):
		var c: Array = path[120]; var d: Array = path[124]
		var fe := eye_at(Vector3(c[0], 0, c[2]))
		var fwd := (Vector3(d[0], 0, d[2]) - Vector3(c[0], 0, c[2])).normalized()
		setup_time(10.5, Weather.S.CLEAR); view(fe, fe + fwd.cross(Vector3.UP) * 20.0 + Vector3(0, 0.5, 0), 70); await shot("forest_side")
	if want("forest_up"):
		var c2: Array = path[120]
		var fe2 := eye_at(Vector3(c2[0], 0, c2[2]))
		setup_time(10.5, Weather.S.CLEAR); view(fe2, fe2 + Vector3(4, 12, 3), 75); await shot("forest_up")
	if want("town") and not w.stores.is_empty():
		var store: Store = w.stores[0]
		setup_time(14.5, Weather.S.CLOUDY)
		view(eye_at(store.to_global(Vector3(-4.5, 0, 12.5))), store.to_global(Vector3(0, 1.6, 0)), 70); await shot("town")
	if want("hamlet"):
		var cb: Cabin = w.cabins[2]
		setup_time(15.5, Weather.S.CLEAR)
		view(eye_at(cb.to_global(Vector3(6.0, 0, 14.0))), cb.to_global(Vector3(-2.0, 1.8, 0)), 70); await shot("hamlet")
	if want("store_inside") and not w.stores.is_empty():
		var st: Store = w.stores[0]
		setup_time(13.0, Weather.S.CLOUDY)
		var e: Vector3 = st.to_global(Vector3(0.0, 0.0, Store.HZ - 1.0)); e.y = st.global_position.y + Store.FLOOR_LOCAL_Y + Player.EYE if "FLOOR_LOCAL_Y" in st else w.player.ground_at(e.x, e.z) + Player.EYE + 0.3
		view(e, st.to_global(Vector3(0.0, 1.2, -Store.HZ)), 72); await shot("store_inside")
		if probe:
			for sl in st.find_children("*", "StoreLights", true, false): print("STORE_LIGHTS mode=", sl.get("mode"), " level=", sl.get("level"))
			print("STORE_IL total=", st.interior.light_energy_total(), " fill=", st.interior._fill.light_energy, " spots=", st.interior._spots.map(func(x): return snappedf(x.light_energy, 0.01)))
			var envp: Environment = null
			for we in root.find_children("*", "WorldEnvironment", true, false): envp = (we as WorldEnvironment).environment
			for L in root.find_children("*", "Light3D", true, false):
				var lt := L as Light3D
				if lt.is_visible_in_tree() and lt.light_energy > 0.01 and (lt is DirectionalLight3D or lt.global_position.distance_to(st.global_position) < 15.0):
					print("STORE_LIGHT ", lt.get_path(), " e=", snappedf(lt.light_energy, 0.01), " sh=", lt.shadow_enabled, " ", lt.get_class())
			print("STORE_ENV ambient=", envp.ambient_light_energy, " ssao_la=", envp.ssao_light_affect, " indoor=", w._indoor_k)
	if want("stairtop"):   # W17: the top walkway between the deck and the last flight
		var fl: FireLookout = w.fire_lookout
		var dy := FireLookout.DECK_Y
		setup_time(12.0, Weather.S.CLEAR)
		for v in [["stairtop_deck", Vector3(2.2, dy + Player.EYE, 2.7), Vector3(6.2, dy + 0.5, 2.5)],
				["stairtop_back", Vector3(5.8, dy + Player.EYE, 2.0), Vector3(1.5, dy + 0.7, 3.0)],
				["stairtop_out", Vector3(9.5, dy + 3.5, 7.5), Vector3(4.6, dy + 0.4, 2.4)],
				["stairtop_down", Vector3(4.7, dy + 5.5, 4.0), Vector3(4.8, dy, 2.2)],
				["stairtop_exit", Vector3(4.0, dy + Player.EYE, 2.7), Vector3(5.9, dy - 0.6, 1.2)]]:
			view(fl.to_global(v[1]), fl.to_global(v[2]), 70); await shot(v[0])
	if (want("outpost*") or want("radar_from_lookout")) and w.outpost != null:   # W18 O1 graybox outpost
		var op: Outpost = w.outpost
		var ow := func(sv: float, dv: float, up: float) -> Vector3:
			var q: Vector2 = op.world_xz(sv, dv)
			return Vector3(q.x, w.player.ground_at(q.x, q.y) + up, q.y)
		var tail: PackedVector2Array = op.tracks[0]["points"]
		var ti := tail.size() - 4
		for v in [["outpost_strip", ow.call(-12.0, -4.0, Player.EYE), ow.call(300.0, 10.0, 2.0), 62.0, 12.5, Weather.S.CLOUDY],
				["outpost_apron", ow.call(236.0, 4.0, Player.EYE), ow.call(282.0, 104.0, 4.0), 70.0, 13.5, Weather.S.CLEAR],
				["outpost_aerial", ow.call(150.0, -150.0, 85.0), ow.call(250.0, 70.0, 0.0), 60.0, 14.0, Weather.S.CLEAR],
				["outpost_treeline", Vector3(tail[ti].x, w.player.ground_at(tail[ti].x, tail[ti].y) + Player.EYE, tail[ti].y), ow.call(300.0, 90.0, 5.0), 70.0, 15.5, Weather.S.FLURRY],
				["outpost_compound", ow.call(140.0, 60.0, Player.EYE), ow.call(170.0, 104.0, 2.0), 70.0, 16.8, Weather.S.CLOUDY],
				["outpost_hangar", ow.call(250.0, 62.0, Player.EYE), ow.call(270.0, 100.0, 4.5), 70.0, 13.0, Weather.S.CLOUDY],
				["outpost_hq", ow.call(296.0, 80.0, Player.EYE), ow.call(300.0, 103.0, 2.2), 72.0, 11.5, Weather.S.CLEAR],
				["outpost_atc", ow.call(318.0, 14.0, Player.EYE), ow.call(303.0, 33.0, 7.0), 70.0, 15.0, Weather.S.CLOUDY],
				["outpost_med", ow.call(190.0, 92.0, Player.EYE), ow.call(164.0, 103.0, 2.0), 72.0, 12.0, Weather.S.FLURRY],
				["outpost_yard", ow.call(312.0, 92.0, Player.EYE), ow.call(330.0, 113.0, 2.0), 72.0, 14.5, Weather.S.CLEAR],
				["outpost_gate", ow.call(392.0, 62.0, Player.EYE), ow.call(366.0, 58.0, 1.8), 70.0, 16.0, Weather.S.CLOUDY],
				["outpost_wreck", ow.call(34.0, -4.0, Player.EYE), ow.call(50.0, 17.0, 1.0), 68.0, 12.0, Weather.S.CLOUDY],
				["outpost_convoy", ow.call(378.0, 30.0, Player.EYE), ow.call(394.0, 44.0, 1.4), 70.0, 15.0, Weather.S.CLEAR],
				["outpost_grader", ow.call(222.0, 8.0, Player.EYE), ow.call(232.0, -4.0, 1.2), 66.0, 13.0, Weather.S.FLURRY],
				["outpost_night", ow.call(320.0, 60.0, Player.EYE), Vector3(op.site["radar"]["pos"][0], w.player.ground_at(op.site["radar"]["pos"][0], op.site["radar"]["pos"][1]) + 30.0, op.site["radar"]["pos"][1]), 45.0, 22.5, Weather.S.CLEAR],
				["radar_from_lookout", lo + (Vector3(op.site["radar"]["pos"][0], 0, op.site["radar"]["pos"][1]) - Vector3(lo.x, 0, lo.z)).normalized() * 5.6 + Vector3(0, FireLookout.DECK_Y + Player.EYE, 0), Vector3(op.site["radar"]["pos"][0], w.player.ground_at(op.site["radar"]["pos"][0], op.site["radar"]["pos"][1]) + 14.0, op.site["radar"]["pos"][1]), 22.0, 12.5, Weather.S.CLEAR],
				["outpost_radar_night", lo + (Vector3(op.site["radar"]["pos"][0], 0, op.site["radar"]["pos"][1]) - Vector3(lo.x, 0, lo.z)).normalized() * 5.6 + Vector3(0, FireLookout.DECK_Y + Player.EYE, 0), Vector3(op.site["radar"]["pos"][0], w.player.ground_at(op.site["radar"]["pos"][0], op.site["radar"]["pos"][1]) + 14.0, op.site["radar"]["pos"][1]), 22.0, 22.5, Weather.S.CLEAR]]:
			if not want(v[0]): continue
			op.beacon_force = v[0] == "outpost_night" or v[0] == "outpost_radar_night"
			setup_time(v[4], v[5]); view(v[1], v[2], v[3]); await shot(v[0])
			if op.beacon != null and v[0].ends_with("night"):
				var cam3: Camera3D = root.get_viewport().get_camera_3d()
				print("BEACON ", v[0], " on_screen=", not cam3.is_position_behind(op.beacon.global_position), " px=", cam3.unproject_position(op.beacon.global_position), " vis=", op.beacon.visible)
	if want("hq*") and w.outpost != null and w.outpost.hq != null:   # W18 O4b: inside Camp Northwind HQ
		var hq: OutpostHQ = w.outpost.hq
		for dn: String in hq.doors: hq.doors[dn].open = true; hq._pose_door(dn)
		var fy := hq.floor_y - hq.global_position.y
		for v in [["hq_ops", Vector3(3.5, fy + Player.EYE, 4.5), Vector3(-2.0, fy + 0.9, -6.5), 13.0, Weather.S.CLEAR],
				["hq_map", Vector3(3.6, fy + Player.EYE, -3.6), Vector3(3.6, fy + 1.7, -7.0), 13.0, Weather.S.CLOUDY],
				["hq_office", Vector3(-8.2, fy + Player.EYE, -3.6), Vector3(-11.5, fy + 0.6, 3.0), 15.0, Weather.S.CLOUDY],
				["hq_stores", Vector3(7.8, fy + Player.EYE, -3.6), Vector3(11.0, fy + 0.8, 4.5), 11.0, Weather.S.CLEAR],
				["hq_door", Vector3(0.0, fy + Player.EYE, -2.0), Vector3(0.0, fy + 1.0, 9.0), 16.5, Weather.S.FLURRY],
				["hq_night", Vector3(3.5, fy + Player.EYE, 4.5), Vector3(-2.0, fy + 0.9, -6.5), 23.0, Weather.S.CLEAR],
				["hq_storm", Vector3(3.5, fy + Player.EYE, 4.5), Vector3(-2.0, fy + 0.9, -6.5), 13.0, Weather.S.BLIZZARD]]:
			if not want(v[0]): continue
			setup_time(v[3], v[4]); view(hq.to_global(v[1]), hq.to_global(v[2]), 72.0); await frames(120); await shot(v[0])
	if want("hangar*") and w.outpost != null:   # W18 O4c: inside the hangar
		var hg: OutpostHQ = null
		for bi: OutpostHQ in w.outpost.interiors:
			if bi.building_id == "hangar": hg = bi
		if hg != null:
			var hy := hg.floor_y - hg.global_position.y
			for v in [["hangar_in", Vector3(1.0, hy + Player.EYE, 13.0), Vector3(-3.0, hy + 1.5, -6.0), 12.5, Weather.S.CLEAR],
					["hangar_bench", Vector3(-7.0, hy + Player.EYE, 3.0), Vector3(-12.0, hy + 1.0, 6.5), 14.0, Weather.S.CLOUDY],
					["hangar_back", Vector3(4.0, hy + Player.EYE, 6.0), Vector3(-6.0, hy + 3.0, -14.0), 15.5, Weather.S.CLEAR],
					["hangar_gap", Vector3(1.0, hy + Player.EYE, 24.0), Vector3(1.0, hy + 1.6, 10.0), 16.5, Weather.S.FLURRY],
					["hangar_hole", Vector3(-3.0, hy + Player.EYE, -8.0), Vector3(-6.9, hy + 3.8, -15.0), 11.0, Weather.S.CLEAR]]:
				if not want(v[0]): continue
				setup_time(v[3], v[4]); view(hg.to_global(v[1]), hg.to_global(v[2]), 72.0); await frames(120); await shot(v[0])
	if want("atc*") and w.outpost != null and w.outpost.tower != null:   # W19d: control tower
		var tw: OutpostTower = w.outpost.tower
		var ft := float(tw.m.floor_top)
		for v in [["atc_stair", Vector3(9.0, Player.EYE, 6.5), Vector3(4.5, 4.0, 0.0), 13.5, Weather.S.CLOUDY],
				["atc_catwalk", Vector3(3.9, ft + Player.EYE, -3.6), Vector3(3.6, ft + 0.8, 3.5), 14.0, Weather.S.CLOUDY],
				["atc_cab", Vector3(1.6, ft + Player.EYE, 1.8), Vector3(-1.8, ft + 0.9, -3.0), 12.0, Weather.S.CLEAR],
				["atc_view", Vector3(0.0, ft + Player.EYE, 1.0), Vector3(0.0, ft - 6.0, 30.0), 15.0, Weather.S.CLEAR]]:
			if not want(v[0]): continue
			setup_time(v[3], v[4]); view(tw.to_global(v[1]), tw.to_global(v[2]), 72.0); await frames(120); await shot(v[0])
	if want("tent*") and w.outpost != null:   # W19c: field-hospital tents
		for bi: OutpostHQ in w.outpost.interiors:
			if not bi.building_id.begins_with("med"): continue
			var ty := bi.floor_y - bi.global_position.y
			var vs: Array = []
			if bi.building_id == "med1":
				vs = [["tent_ward", Vector3(0.4, ty + Player.EYE, 6.0), Vector3(-0.6, ty + 0.7, -5.0), 13.0, Weather.S.CLOUDY],
					["tent_ward_night", Vector3(0.4, ty + Player.EYE, 6.0), Vector3(-0.6, ty + 0.7, -5.0), 22.5, Weather.S.CLEAR],
					["tent_out", Vector3(2.5, Player.EYE + 0.1, 15.0), Vector3(0.0, 1.4, 0.0), 14.0, Weather.S.CLOUDY]]
			else:
				vs = [["tent_or", Vector3(2.8, ty + Player.EYE, 5.5), Vector3(-0.2, ty + 0.6, -2.0), 11.5, Weather.S.CLEAR]]
			for v in vs:
				if not want(v[0]): continue
				setup_time(v[3], v[4]); view(bi.to_global(v[1]), bi.to_global(v[2]), 72.0); await frames(120); await shot(v[0])
	if want("bar*") and w.outpost != null:   # W18 O4d: barracks A
		var br: OutpostHQ = null
		for bi: OutpostHQ in w.outpost.interiors:
			if bi.building_id == "bar1": br = bi
		if br != null:
			for dn: String in br.doors: br.doors[dn].open = true; br._pose_door(dn)
			var by := br.floor_y - br.global_position.y
			for v in [["bar_in", Vector3(7.5, by + Player.EYE, 2.6), Vector3(-3.0, by + 0.9, -2.5), 13.0, Weather.S.CLOUDY, false],
					["bar_stove", Vector3(-3.0, by + Player.EYE, 2.0), Vector3(0.0, by + 0.6, -2.6), 18.5, Weather.S.SNOW, true],
					["bar_out", Vector3(6.0, 1.6, 14.0), Vector3(0.0, 1.5, 0.0), 15.0, Weather.S.FLURRY, true]]:
				if not want(v[0]): continue
				br.stove.fire.fuel_s = 3600.0 if v[5] else 0.0
				setup_time(v[3], v[4]); view(br.to_global(v[1]), br.to_global(v[2]), 72.0); await frames(120); await shot(v[0])
	if want("veh*"):   # W19i: the vehicle kit in place - town wrecks and the outpost convoy
		var td: Node = w.get("town")
		var shots_v: Array = []
		if td != null:
			for pr: Dictionary in td.props:
				if String(pr.kind) in ["wreck_pickup", "wreck_sedan"] and shots_v.size() < 2:
					var pp: Vector3 = pr.pos; var yw: float = pr.yaw
					var side := Basis(Vector3.UP, yw) * Vector3(2.0, 0, 6.5) + Basis(Vector3.UP, yw) * Vector3(4.5, 0, 0)
					shots_v.append(["veh_" + String(pr.kind), pp + side + Vector3(0, 1.7, 0), pp + Vector3(0, 0.9, 0), 13.5, Weather.S.CLOUDY])
		if w.outpost != null:
			var cm: Node3D = w.outpost.get_node_or_null("Model_convoy")
			if cm != null:
				shots_v.append(["veh_convoy", cm.to_global(Vector3(-1.0, 1.7, 9.0)), cm.to_global(Vector3(0.5, 1.2, 0.0)), 15.5, Weather.S.CLEAR])
				shots_v.append(["veh_deuce_close", cm.to_global(Vector3(0.5, 1.6, 4.2)), cm.to_global(Vector3(-3.0, 1.3, 0.0)), 11.0, Weather.S.CLOUDY])
			var wm3: Node3D = w.outpost.get_node_or_null("Model_wreck")
			if wm3 != null:
				shots_v.append(["veh_plane", wm3.to_global(Vector3(7.0, 2.2, -7.5)), wm3.to_global(Vector3(0.0, 0.8, 0.0)), 14.5, Weather.S.CLOUDY])
				shots_v.append(["veh_plane_side", wm3.to_global(Vector3(-3.0, 1.7, 6.5)), wm3.to_global(Vector3(-1.0, 0.9, 0.0)), 16.5, Weather.S.CLEAR])
			var gm2: Node3D = w.outpost.get_node_or_null("Model_grader")
			if gm2 != null:
				shots_v.append(["veh_grader", gm2.to_global(Vector3(6.5, 1.8, 6.0)), gm2.to_global(Vector3(0.0, 1.2, 0.0)), 12.0, Weather.S.CLOUDY])
		for v in shots_v:
			if not want(v[0]): continue
			setup_time(v[3], v[4]); view(v[1], v[2], 70.0); await frames(120); await shot(v[0])
	if want("gar*") and w.outpost != null:   # W19j: motor pool
		var gr: OutpostHQ = null
		for bi: OutpostHQ in w.outpost.interiors:
			if bi.building_id == "garage": gr = bi
		if gr != null:
			var gy := gr.floor_y - gr.global_position.y
			for v in [["gar_in", Vector3(5.5, gy + Player.EYE, 5.6), Vector3(-4.0, gy + 1.0, -2.0), 11.0, Weather.S.CLEAR],
					["gar_bench", Vector3(1.5, gy + Player.EYE, -2.5), Vector3(-2.0, gy + 1.1, -6.8), 14.0, Weather.S.CLOUDY],
					["gar_out", Vector3(2.0, 1.7, 16.0), Vector3(0.0, 2.0, 0.0), 13.0, Weather.S.CLOUDY]]:
				if not want(v[0]): continue
				setup_time(v[3], v[4]); view(gr.to_global(v[1]), gr.to_global(v[2]), 72.0); await frames(120); await shot(v[0])
	if want("b2*") and w.outpost != null:   # W19h: barracks B
		var b2: OutpostHQ = null
		for bi: OutpostHQ in w.outpost.interiors:
			if bi.building_id == "bar2": b2 = bi
		if b2 != null:
			for dn: String in b2.doors: b2.doors[dn].open = true; b2._pose_door(dn)
			var y2 := b2.floor_y - b2.global_position.y
			for v in [["b2_rec", Vector3(5.6, y2 + Player.EYE, 3.2), Vector3(8.6, y2 + 0.7, -1.6), 10.5, Weather.S.CLEAR, false],
					["b2_nco", Vector3(-5.6, y2 + Player.EYE, 2.4), Vector3(-8.4, y2 + 0.6, -2.2), 15.0, Weather.S.CLOUDY, false],
					["b2_bunks", Vector3(-4.6, y2 + Player.EYE, 2.6), Vector3(3.5, y2 + 0.8, -2.5), 9.5, Weather.S.CLEAR, false],
					["b2_night", Vector3(3.2, y2 + Player.EYE, 2.6), Vector3(0.0, y2 + 0.5, -2.6), 22.0, Weather.S.CLEAR, true]]:
				if not want(v[0]): continue
				b2.stove.fire.fuel_s = 3600.0 if v[5] else 0.0
				setup_time(v[3], v[4]); view(b2.to_global(v[1]), b2.to_global(v[2]), 72.0); await frames(120); await shot(v[0])
	if want("mess*") and w.outpost != null:   # W19e: mess hall
		var ms: OutpostHQ = null
		for bi: OutpostHQ in w.outpost.interiors:
			if bi.building_id == "mess": ms = bi
		if ms != null:
			for dn: String in ms.doors: ms.doors[dn].open = true; ms._pose_door(dn)
			var my := ms.floor_y - ms.global_position.y
			for v in [["mess_in", Vector3(-3.0, my + Player.EYE, 6.2), Vector3(-0.5, my + 1.0, -2.4), 13.0, Weather.S.CLOUDY, false],
					["mess_line", Vector3(4.6, my + Player.EYE, 1.2), Vector3(-3.0, my + 0.9, -2.2), 11.0, Weather.S.CLEAR, false],
					["mess_kitchen", Vector3(5.4, my + Player.EYE, -3.0), Vector3(-4.0, my + 0.9, -6.0), 12.0, Weather.S.CLOUDY, false],
					["mess_night", Vector3(1.5, my + Player.EYE, 1.0), Vector3(6.5, my + 0.6, 5.5), 21.5, Weather.S.CLEAR, true],
					["mess_out", Vector3(-3.0, 1.6, 17.0), Vector3(0.0, 1.5, 0.0), 14.0, Weather.S.FLURRY, true]]:
				if not want(v[0]): continue
				ms.stove.fire.fuel_s = 3600.0 if v[5] else 0.0
				setup_time(v[3], v[4]); view(ms.to_global(v[1]), ms.to_global(v[2]), 72.0); await frames(120); await shot(v[0])
	if want("garrison") and w.outpost != null:   # W18 O5: soldier / medic infected in front of the HQ
		var op2: Outpost = w.outpost
		setup_time(12.5, Weather.S.CLOUDY)
		var zs: Array = []
		for k in 4:
			var q2 := op2.world_xz(298.0 + 2.2 * k, 86.0 if k != 3 else 88.0)
			var zq: Zombie = w.pop.acquire(Vector3(q2.x, w.player.ground_at(q2.x, q2.y), q2.y), 900 + k, 0)
			zq.set_outfit("medic" if k == 2 else "soldier")
			zq.rotation.y = op2.front_yaw("-d") + PI + 0.4 * (k - 1.5)
			zs.append(zq)
		var e2 := op2.world_xz(301.0, 79.5)
		var t2 := op2.world_xz(301.5, 87.0)
		view(Vector3(e2.x, w.player.ground_at(e2.x, e2.y) + Player.EYE, e2.y), Vector3(t2.x, w.player.ground_at(t2.x, t2.y) + 1.1, t2.y), 60.0)
		await frames(6); await shot("garrison")
	if want("lookout_inside"):
		setup_time(17.8, Weather.S.FLURRY)
		view(w.opening.home_point(Vector3(.40, Player.EYE, .25)), w.opening.home_point(Vector3(-1.45, .70, 1.05)), 72); await shot("lookout_inside")
	if want("backdrop*") and w.outpost != null:   # W18 R1: the valley past the tile edge, behind the camp
		setup_time(13.0, Weather.S.CLOUDY)
		var op4: Outpost = w.outpost
		var c4 := op4.world_xz(240.0, 70.0)
		var g4 := func(q: Vector2, up: float) -> Vector3: return Vector3(q.x, w.player.ground_at(q.x, q.y) + up, q.y)
		for v in [["backdrop_sw", g4.call(c4, Player.EYE), Vector3(-1500, 230, -1500), 70.0],
				["backdrop_w", g4.call(c4, Player.EYE), Vector3(-1700, 220, -700), 70.0],
				["backdrop_s", g4.call(c4, Player.EYE), Vector3(-700, 220, -1700), 70.0],
				["backdrop_air", g4.call(c4 + Vector2(350, 300), 160.0), Vector3(-1150, 190, -1150), 62.0],
				["backdrop_knoll", g4.call(op4.radar_pos() + Vector2(-30, 10), Player.EYE + 2.0), Vector3(-1600, 230, -1400), 66.0]]:
			view(v[1], v[2], v[3]); await frames(4); await shot(v[0])
	if want("place_card") and w.outpost != null:   # W18 O6: the location card, seen from inside the gate
		setup_time(15.5, Weather.S.CLOUDY, true)
		var op3: Outpost = w.outpost
		var e3 := op3.world_xz(262.0, 34.0)
		var t3 := op3.world_xz(240.0, 70.0)
		w.player.position = Vector3(e3.x, w.player.ground_at(e3.x, e3.y), e3.y)
		view(Vector3(e3.x, w.player.ground_at(e3.x, e3.y) + Player.EYE, e3.y), Vector3(t3.x, w.player.ground_at(t3.x, t3.y) + 3.0, t3.y), 70)
		w.hud.place_card("Camp Northwind", "Airfield  •  abandoned")
		await frames(150); await shot("place_card")
	if want("lookout_spotter") and w.outpost != null:   # W18 O6: the window that faces the red light
		setup_time(13.0, Weather.S.CLOUDY)
		var fl2: FireLookout = w.fire_lookout
		var rp: Vector2 = w.outpost.radar_pos()
		var dl: Vector3 = fl2.to_local(Vector3(rp.x, fl2.global_position.y, rp.y))
		var dir2 := Vector2(dl.x, dl.z).normalized()
		view(w.opening.home_point(Vector3(-dir2.x * 0.6, Player.EYE, -dir2.y * 0.6)), w.opening.home_point(Vector3(dir2.x * 2.4, 0.85, dir2.y * 2.4)), 68)
		await frames(4); await shot("lookout_spotter")
		var scp: Vector3 = w.opening.spotter_card.global_position
		var inn: Vector3 = w.opening.spotter_card.global_basis.z
		view(scp + inn * 1.3 + Vector3(0.25, 0.3, 0.0), scp, 55)
		await frames(4); await shot("lookout_spotter_near")
	if want("cabin_night"):
		var cn: Cabin = w.cabins[1]
		setup_time(22.0, Weather.S.SNOW)
		cn.fire.set_fuel(7200.0); cn.refresh_fire()
		view(cn.to_global(Vector3(1.8, Cabin.FLOOR_LOCAL_Y + Player.EYE, 1.9)), cn.to_global(Vector3(-1.5, Cabin.FLOOR_LOCAL_Y + 0.6, -1.2)), 72); await shot("cabin_night")
	if want("cabin_moon"):   # W10: clear night, no fire - moonlight through the windows only
		var cm: Cabin = w.cabins[1]
		setup_time(23.0, Weather.S.CLEAR)
		cm.fire.set_fuel(0.0); cm.refresh_fire()
		# look at the floor inside the first window: the moon pool must be there
		var win: Opening = null
		for o: Opening in cm.openings:
			if o.kind == "window": win = o; break
		if win != null:
			var inward: Vector3 = -(win.transform.basis.z).normalized()
			var pool: Vector3 = win.position + inward * 2.2; pool.y = Cabin.FLOOR_LOCAL_Y
			var eye: Vector3 = win.position + inward * 4.2; eye.y = Cabin.FLOOR_LOCAL_Y + Player.EYE
			view(cm.to_global(eye), cm.to_global(pool), 72)
		else:
			view(cm.to_global(Vector3(1.8, Cabin.FLOOR_LOCAL_Y + Player.EYE, 1.9)), cm.to_global(Vector3(-1.5, Cabin.FLOOR_LOCAL_Y + 0.6, -1.2)), 72)
		await shot("cabin_moon")
		if probe:
			for sp: SpotLight3D in cm.interior._spots: print("MOONPROBE spot e=", snappedf(sp.light_energy, 0.01), " vis=", sp.visible, " col=", sp.light_color, " sh=", sp.shadow_enabled)
	if want("threat_hud"):
		setup_time(15.0, Weather.S.CLOUDY, true)
		var p0: Array = path[165]; var p1: Array = path[175]
		var ee := eye_at(Vector3(p0[0], 0, p0[2]))
		var hd := Vector3(p1[0] - p0[0], 0, p1[2] - p0[2]).normalized()
		var zp: Vector3 = ee + hd * 7.0 + hd.cross(Vector3.UP) * 1.0
		var clr: Vector2 = w.forest.resolve_trunks(zp.x, zp.z, .8); zp.x = clr.x; zp.z = clr.y
		zp.y = w.player.ground_at(zp.x, zp.z)
		staged = w._new_zombie(zp, 71927)
		await frames(10)
		staged.set_process(false); staged.set_physics_process(false)
		staged.global_position = zp
		staged.rotation.y = atan2(hd.x, hd.z)   # facing the player
		w.rifle_up = true
		view(ee, zp + Vector3.UP * 1.3, 70); await shot("threat_hud")
		w.rifle_up = false; w.hud.hide()
		var ce := zp - hd * 3.2 + Vector3(0, Player.EYE + w.player.ground_at(zp.x, zp.z) - zp.y, 0)
		view(ce, zp + Vector3.UP * 1.45, 55)
		staged.set_process(true); staged.set_physics_process(true)   # let it see you and come on: the gait is live
		for i in 50:
			await process_frame
			view(ce, staged.global_position + Vector3.UP * 1.45, 55)
		await shot("zombie_close")
		if probe:
			var gp: Vector3 = staged.global_position
			print("ZPROBE pos=", gp, " ground=", w.player.ground_at(gp.x, gp.z))
			var dc := staged.get_node_or_null("ContactShadow") as Decal
			print("ZPROBE decal=", dc, " gxf=", dc.global_transform if dc else null, " vis=", dc.is_visible_in_tree() if dc else null, " size=", dc.size if dc else null)
			for sk: Skeleton3D in staged.find_children("*", "Skeleton3D", true, false):
				for bi in sk.get_bone_count():
					var bn := sk.get_bone_name(bi).to_lower()
					if bn.contains("foot") or bn.contains("toe") or bn.contains("ankle"):
						var bp := sk.global_transform * sk.get_bone_global_pose(bi).origin
						print("ZPROBE bone ", sk.get_bone_name(bi), " y=", snappedf(bp.y, 0.01), " above_ground=", snappedf(bp.y - w.player.ground_at(bp.x, bp.z), 0.01))
		staged.set_process(false); staged.set_physics_process(false)
		setup_time(22.5, Weather.S.CLEAR)
		staged = w._new_zombie(zp, 71928); await frames(10); staged.set_process(false); staged.set_physics_process(false); staged.global_position = zp; staged.rotation.y = atan2(hd.x, hd.z)
		view(ee, zp + Vector3.UP * 1.3, 70); await shot("zombie_night")
	for car in ["wreck_pickup", "wreck_sedan"]:
		if not want("car_" + car.trim_prefix("wreck_")) or w.get("town") == null: continue
		var cn: Node3D = (w.town as Node).find_child(car, true, false)
		if cn == null: continue
		setup_time(13.0, Weather.S.CLOUDY)
		var side := cn.global_transform.basis.z.normalized(); var fwd := cn.global_transform.basis.x.normalized()
		var e := eye_at(cn.global_position + side * 6.5 + fwd * 3.0)   # outside the drift skirt
		view(e, cn.global_position + Vector3(0, 0.8, 0), 62); await shot("car_" + car.trim_prefix("wreck_"))
	if (want("clinic_inside")) and w.collapse != null and w.collapse.clinic != null:
		var cl: Clinic = w.collapse.clinic
		setup_time(13.0, Weather.S.CLOUDY, want("clinic_inside"))
		Settings.show_fps = true
		if want("clinic_inside"):
			view(cl.to_global(Vector3(0.2, Clinic.FLOOR_LOCAL_Y + Player.EYE, 3.3)), cl.to_global(Vector3(-1.6, Clinic.FLOOR_LOCAL_Y + 0.9, -2.0)), 78); await shot("clinic_inside")
			print("FPS_OVERLAY '", w.hud._fps_text, "' show=", Settings.show_fps, " hide_ui=", w.hud.hide_ui)
		Settings.show_fps = false
	if want("birch_far") or want("birch_near"):
		# W8: nearest winter birch to the lookout trail, seen from 70 m and 14 m (far LOD read as a white pole)
		# eye on the open trail, birch 35-60 m off it (inside the stand the view was a spruce bough)
		var bp := Vector3.INF; var be := Vector3.ZERO; var bd := INF
		var trail: Array = w.fire_lookout.site.path.points_world_xyz
		for key: Vector3i in w.forest._mms:
			if key.z != 7: continue
			var mm: MultiMesh = w.forest._mms[key][0]
			for i in mm.instance_count:
				var o := mm.get_instance_transform(i).origin
				for k in range(0, w.road.points.size(), 4):
					var rp: Vector2 = w.road.points[k]
					var dd := Vector2(o.x, o.z).distance_to(rp)
					if dd > 30.0 and dd < 110.0 and absf(dd - 55.0) < absf(bd - 55.0): bd = dd; bp = o; be = Vector3(rp.x, 0, rp.y)
		print("BIRCH_VIEW d=", bd, " at ", bp)
		if bp != Vector3.INF:
			setup_time(11.0, Weather.S.CLOUDY)
			if want("birch_far"):
				view(eye_at(be), bp + Vector3(0, 6, 0), 50); await shot("birch_far")
			if want("birch_near"):
				view(eye_at(be.lerp(bp, 0.72)), bp + Vector3(0, 7, 0), 60); await shot("birch_near")
	if want("gear"):
		setup_time(13.0, Weather.S.CLOUDY, true)
		view(t_eye, t_tgt, 70)
		var had9: bool = w.inv.count("service_9") > 0
		if not had9: w.inv.add("service_9", 1)   # show the holster slot filled
		w._ensure_gear(); w.gear.open()
		await shot("gear")
		w.gear.close()
		if not had9: w.inv.remove("service_9", 1)
	quit(0)
