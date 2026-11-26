extends SceneTree
## W25 S14 (Troy: on some rifles the support hand blocks the sight): every long gun aimed (ADS) and at the hip,
## full frame, clear noon. -> res://shots/review/ads/<id>_ads.png / _hip.png
var w: Node3D
func _initialize() -> void: call_deferred("run")
func run() -> void:
	create_timer(500).timeout.connect(func() -> void: quit(2))
	root.size = Vector2i(1280, 720)
	SaveGame.pending = {}; seed(5)
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	w.out_path = ""; w.player.god = true; w.clock.time_scale = 0.0; w.clock.hour = 12.0; w.sky_rig.apply_hour(12.0)
	w.weather.set_state(0, true); w.weather.locked = true
	w.hud.hide()
	var rp: Vector2 = w.road.points[150]; var rq: Vector2 = w.road.points[170]
	w.player.place(rp.x, rp.y)
	for f in 30: await process_frame
	w.player.yaw = atan2(-(rq.x - rp.x), -(rq.y - rp.y)); w.player.pitch = 0.0
	DirAccess.make_dir_recursive_absolute("res://shots/review/ads")
	var only := ""
	for a: String in OS.get_cmdline_user_args(): if a.begins_with("gun="): only = a.substr(4)
	for gun: String in RifleDB.ids():
		if gun in RifleDB.SIDEARMS or (only != "" and not (gun in only.split(","))): continue
		w.inv.add(gun); w.inv.use(gun); w.inv.add(RifleDB.ammo_id(gun), 20)
		w.rifle_up = true; w.aim_override = true
		for f in 80: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://shots/review/ads/%s_ads.png" % gun)
		w.viewmodel.dbg["tips"] = true; w.viewmodel._over_wood(w.viewmodel._left, w.viewmodel._clear_sec); w.viewmodel.dbg.erase("tips")
		print("ADS ", gun, " clear_steps=", w.viewmodel.sight_clear_steps, " ok=", w.viewmodel._clear_ok, " fix=", w.viewmodel._clear_fix, " fit=", w.viewmodel._fit["l"])
		if OS.get_cmdline_user_args().has("split"):   # which hand is which: left hidden, then right hidden
			w.viewmodel.dbg["hideL"] = true
			for f in 3: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://shots/review/ads/%s_ads_noL.png" % gun)
			w.viewmodel.dbg.erase("hideL")
		w.aim_override = false
		for f in 50: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://shots/review/ads/%s_hip.png" % gun)
		print("ADS ", gun, " optic ", RifleDB.optic_for(gun, w.inv.fitted.get(gun, RifleDB.factory(gun))).get("type", "?"))
		if OS.get_cmdline_user_args().has("variants"):
			w.aim_override = true
			for r: float in [-45.0, -15.0, 15.0, 45.0]:
				w.viewmodel.dbg = {"roll": r}
				for f in 40: await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://shots/review/ads/%s_v_roll%d.png" % [gun, int(r)])
			w.viewmodel.dbg = {}
		w.inv.remove(gun); w.rifle_up = false
		for f in 20: await process_frame
	quit(0)
