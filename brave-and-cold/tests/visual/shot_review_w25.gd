extends SceneTree
## W25 state-of-the-game review sheet (rendered, 1080p, Quality): what the player sees most.
## -> res://shots/review/w25/<name>.png
var w: Node3D
func _initialize() -> void: call_deferred("run")
func look(from: Vector3, to: Vector3) -> void:
	w.player.position = from
	var d := (to - from)
	w.player.yaw = atan2(-d.x, -d.z); w.player.pitch = atan2(d.y, Vector2(d.x, d.z).length())
func grab(name: String) -> void:
	for f in 40: await process_frame
	await RenderingServer.frame_post_draw
	var sub := "nograde/" if OS.get_cmdline_user_args().has("nograde") else ""
	DirAccess.make_dir_recursive_absolute("res://shots/review/w25/" + sub)
	root.get_texture().get_image().save_png("res://shots/review/w25/%s%s.png" % [sub, name])
	print("SHOT ", name)
func run() -> void:
	root.size = Vector2i(1920, 1080); SaveGame.pending = {}; seed(9)
	Settings.load_all(); Settings.graphics = "quality"
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 1500:
		await process_frame
		if w.opening != null and bool(w.get("built")) and w.pop != null: break
	DirAccess.make_dir_recursive_absolute("res://shots/review/w25")
	w.out_path = ""; w.player.god = true; w.clock.time_scale = 0.0; w.hud.hide(); w.viewmodel.visible = false
	w.player.frozen = true; w.player.sim_on = false
	w.weather.lock_state(Weather.S.CLOUDY); w.weather.advance(240, 0)
	var path: Array = w.fire_lookout.site.path.points_world_xyz
	var a: Array = path[75]; var b: Array = path[104]
	var ta := Vector3(a[0], w._ground_y(a[0], a[2]) + 1.7, a[2]); var tb := Vector3(b[0], w._ground_y(b[0], b[2]) + 1.2, b[2])
	# 1 trail, cloudy noon
	w.clock.hour = 12.0; w.sky_rig.apply_hour(12.0)
	look(ta, tb); await grab("01_trail_noon")
	# 2 trail clear afternoon
	w.weather.lock_state(Weather.S.CLEAR); w.weather.advance(240, 0); w.clock.hour = 16.0; w.sky_rig.apply_hour(16.0)
	look(ta, tb); await grab("02_trail_clear_16h")
	# 19 / 20 clear sunset (refs tld_20 / tld_25: orange painted sky, warm-lit snow, dark blue-black trunks)
	var hc0: Cabin = w.cabins[2]
	w.clock.hour = 17.6; w.sky_rig.apply_hour(17.6)
	look(ta, tb); await grab("19_trail_sunset")
	look(hc0.to_global(Vector3(6.0, 0, 14.0)) + Vector3(0, 1.7, 0), hc0.to_global(Vector3(-2.0, 1.8, 0))); await grab("20_hamlet_sunset")
	w.clock.hour = 18.25; w.sky_rig.apply_hour(18.25)
	look(hc0.to_global(Vector3(6.0, 0, 14.0)) + Vector3(0, 1.7, 0), hc0.to_global(Vector3(-2.0, 1.8, 0))); await grab("21_hamlet_afterglow")
	# 22 / 23 the horizon, clear noon: from the hamlet field and from the fire lookout deck (TLD refs tld_11 / 12 / 18 /
	# 20: big snow-capped ranges and peaks behind every wide view)
	w.clock.hour = 12.5; w.sky_rig.apply_hour(12.5)
	var hz0: Vector3 = hc0.to_global(Vector3(10.0, 0, 22.0)); hz0.y = w._ground_y(hz0.x, hz0.z) + 1.7
	var hz1: Vector3 = hc0.to_global(Vector3(30.0, 0, 60.0)); hz1.y = hz0.y + 4.0
	look(hz0, hz0 + (hz1 - hz0).normalized() * 100.0 + Vector3(0, 6.0, 0)); await grab("22_horizon_field")
	var lk: Node3D = w.fire_lookout
	var deck: Vector3 = lk.to_global(Vector3(-2.0, FireLookout.DECK_Y + 1.7, 2.9))
	look(deck, lk.to_global(Vector3(-2.0, FireLookout.DECK_Y - 2.0, 80.0))); await grab("23_horizon_lookout")
	# 3 infected at 7 m, noon
	w.clock.hour = 12.0; w.sky_rig.apply_hour(12.0)
	var zp := ta + (tb - ta).normalized() * 7.0; zp.y = w._ground_y(zp.x, zp.z)
	var z: Zombie = w._add_zombie(zp, 777)
	z.global_position = zp; z.rotation.y = atan2(zp.x - ta.x, zp.z - ta.z); z.set_physics_process(false)
	for f in 30: await process_frame
	z.set_process(false)
	look(ta, zp + Vector3(0, 1.3, 0)); await grab("03_infected_7m_noon")
	# 4 same at dusk
	w.clock.hour = 17.6; w.sky_rig.apply_hour(17.6)
	look(ta, zp + Vector3(0, 1.3, 0)); await grab("04_infected_7m_dusk")
	z.queue_free(); w.zombies.erase(z)
	# 5 town street
	var rp: Vector2 = w.road.points[190]; var rq: Vector2 = w.road.points[200]
	w.clock.hour = 13.0; w.sky_rig.apply_hour(13.0)
	look(Vector3(rp.x, w._ground_y(rp.x, rp.y) + 1.7, rp.y), Vector3(rq.x, w._ground_y(rq.x, rq.y) + 1.5, rq.y)); await grab("05_road_town")
	# 6 cabin inside, day
	var hc: Cabin = w.cabins[2]
	look(hc.to_global(Vector3(1.0, Cabin.FLOOR_LOCAL_Y + 1.7, 1.0)), hc.to_global(Vector3(-1.5, Cabin.FLOOR_LOCAL_Y + 0.6, -1.2))); await grab("06_cabin_day")
	# 7 night outside a cabin
	w.clock.hour = 23.0; w.sky_rig.apply_hour(23.0)
	look(hc.to_global(Vector3(6.0, 0, 14.0)) + Vector3(0, 1.7, 0), hc.to_global(Vector3(-2.0, 1.8, 0))); await grab("07_hamlet_night")
	# 18 clear moonlit night in the forest (ref tld_24: snow v ~.07, silhouettes, stars)
	look(ta, tb); await grab("18_trail_night")
	# 10 the hamlet cabins by day, the night view's framing (exterior timber vs TLD ref06's warm brown cabin)
	w.clock.hour = 12.0; w.sky_rig.apply_hour(12.0)
	look(hc.to_global(Vector3(6.0, 0, 14.0)) + Vector3(0, 1.7, 0), hc.to_global(Vector3(-2.0, 1.8, 0))); await grab("10_hamlet_day")
	# 9 open ground by the hamlet, noon: the field a TLD player crosses (grass, drifts, rocks)
	w.clock.hour = 12.0; w.sky_rig.apply_hour(12.0)
	var mp: Vector3 = hc.to_global(Vector3(10.0, 0, 22.0)); mp.y = w._ground_y(mp.x, mp.z) + 1.7
	var mq: Vector3 = hc.to_global(Vector3(30.0, 0, 60.0)); mq.y = w._ground_y(mq.x, mq.z) + 0.8
	if w.grass != null: w.grass.warm(mp)
	look(mp, mq); await grab("09_open_ground_noon")
	# 11 rocks lookdev: the understory boulders (in-game material) on open snow in the open-ground light, 4-7 m
	if w.understory != null:
		var bank := ["boulder_a", "boulder_b", "boulder_c"]
		var fwd := (mq - mp); fwd.y = 0; fwd = fwd.normalized(); var side := fwd.cross(Vector3.UP)
		for i in 3:
			var n := (load(ForestUnderstory.BANK + bank[i] + ".glb") as PackedScene).instantiate() as Node3D
			root.add_child(n)
			var bp: Vector3 = mp + fwd * (4.5 + i * 1.2) + side * (float(i) - 1.0) * 2.2; bp.y = w._ground_y(bp.x, bp.z)
			n.global_position = bp; n.rotation.y = float(i) * 1.7
			for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false): mi.material_override = w.understory._rock_mat
		look(mp, mp + fwd * 6.0 + Vector3(0, -1.2, 0)); await grab("11_rocks_lookdev")
		# 12 the outcrops (in-game material, normal-snow caps) 10-20 m out on the open ground
		var om := w.understory._rock_mat.duplicate() as ShaderMaterial; om.set_shader_parameter("normal_snow", 1.0)
		for i in 3:
			var n := (load(ForestUnderstory.BANK + ForestUnderstory.OUTCROPS[i] + ".glb") as PackedScene).instantiate() as Node3D
			root.add_child(n)
			var bp: Vector3 = mp + fwd * (8.0 + i * 3.0) + side * (float(i) - 1.0) * 6.0; bp.y = w._ground_y(bp.x, bp.z) - 0.15
			n.global_position = bp; n.rotation.y = float(i) * 2.3
			for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false): mi.material_override = om
		look(mp, mp + fwd * 10.0 + Vector3(0, -0.4, 0)); await grab("12_outcrops_lookdev")
		# 13 the nearest placed outcrop to the hamlet, seen from 12 m (what the world pass actually puts down)
		var best := Vector3.INF
		for c in w.understory.get_children():
			var mmi := c as MultiMeshInstance3D
			if mmi == null or not (mmi.material_override is ShaderMaterial): continue
			var ns = (mmi.material_override as ShaderMaterial).get_shader_parameter("normal_snow")
			if ns == null or float(ns) < 0.5: continue
			for k in mmi.multimesh.instance_count:
				var o := mmi.multimesh.get_instance_transform(k).origin
				if o.distance_to(mp) < best.distance_to(mp): best = o
		if best.is_finite():
			var to := Vector3(best.x - mp.x, 0, best.z - mp.z).normalized()
			var cam := best - to * 9.0; cam.y = w._ground_y(cam.x, cam.z) + 1.7
			look(cam, best + Vector3(0, 1.2, 0)); await grab("13_placed_outcrop")
			print("OUTCROP nearest the hamlet %.0f m" % best.distance_to(mp))
	# 14 / 15 snowing (TLD's signature grey-out: refs tld_14/15/16/23 - neutral grey sky, dim grey snow)
	w.weather.lock_state(Weather.S.SNOW); w.weather.advance(600, 0); w.clock.hour = 12.0; w.sky_rig.apply_hour(12.0)
	look(ta, tb); await grab("14_trail_snowing")
	look(hc.to_global(Vector3(6.0, 0, 14.0)) + Vector3(0, 1.7, 0), hc.to_global(Vector3(-2.0, 1.8, 0))); await grab("15_hamlet_snowing")
	# 16 / 17 blizzard (refs tld_19 / tld_23: bright whiteout v .67-.73, near things dark, nothing past ~40-60 m)
	# + a row of dark posts at 8 / 15 / 25 / 40 / 60 / 90 m on the open ground (read the fog wall by eye)
	w.weather.lock_state(Weather.S.BLIZZARD); w.weather.advance(600, 0)
	look(ta, tb); await grab("16_trail_blizzard")
	var fwd2 := (mq - mp); fwd2.y = 0; fwd2 = fwd2.normalized(); var side2 := fwd2.cross(Vector3.UP)
	var posts: Array = []
	var pm := StandardMaterial3D.new(); pm.albedo_color = Color(0.06, 0.06, 0.07)
	for dd: float in [8.0, 15.0, 25.0, 40.0, 60.0, 90.0]:
		var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.5 + dd * 0.02, 4.0, 0.5); mi.mesh = bm
		mi.material_override = pm; root.add_child(mi)
		var pp: Vector3 = mp + fwd2 * dd + side2 * (dd * 0.18 - 6.0); pp.y = w._ground_y(pp.x, pp.z) + 2.0
		mi.global_position = pp; posts.append([dd, pp])
	look(mp, mq); await grab("17_open_blizzard")
	print("BLIZZENV vis %.1f fog mode %d end %.1f curve %.2f light %s energy %.2f" % [w.weather.visibility, w.env.fog_mode, w.env.fog_depth_end, w.env.fog_depth_curve, str(w.env.fog_light_color), w.env.fog_light_energy])
	for c in root.get_children(): if c is MeshInstance3D and c.material_override == pm: c.queue_free()
	w.weather.lock_state(Weather.S.CLOUDY); w.weather.advance(600, 0)
	# 8 gear screen + HUD
	w.clock.hour = 12.0; w.sky_rig.apply_hour(12.0); w.hud.show()
	look(ta, tb)
	w.gear.open(); await grab("08_gear_screen")
	quit(0)
