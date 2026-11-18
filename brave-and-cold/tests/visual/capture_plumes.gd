extends SceneTree
## W19s: roof / ridge plumes in a strong wind beside the outpost HQ, 3 stills a second apart (wisp=0: old puffs).
func _initialize() -> void: call_deferred("run")
func run() -> void:
	root.size = Vector2i(1600, 900); SaveGame.pending = {}; seed(20261115)
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 1500:
		await process_frame
		if w.opening != null and bool(w.get("built")): break
	w.out_path = ""; w.hud.hide(); w.player.god = true
	var hg: Node3D = null
	for bi in w.outpost.interiors:
		if String(bi.building_id) == "hq": hg = bi
	w.clock.hour = 12.0; w.weather.lock_state(Weather.S.SNOW); w.weather.advance(240, 0); w.sky_rig.apply_hour(12.0)
	w.drift_features.force_wind = 14.0
	var e: Vector3 = hg.to_global(Vector3(-4.0, 0.0, 26.0)); e.y = w.player.ground_at(e.x, e.z) + 1.7
	var t: Vector3 = hg.to_global(Vector3(0.0, 3.5, 0.0))
	w.player.frozen = true; w.player.sim_on = false; w.player.position = e; w.player._ready_ground = true
	w.player.cam.position = Vector3.ZERO; w.player.cam.look_at(t); w.player.yaw = w.player.cam.rotation.y; w.player.pitch = w.player.cam.rotation.x
	var tag := "wisp0" if OS.get_cmdline_user_args().has("wisp=0") else "wisp1"
	for k in 3:
		for f in 120 if k == 0 else 60: await process_frame
		root.get_texture().get_image().save_png("res://shots/review/plumes_%s_%d.png" % [tag, k])
	print("PLUMES ", tag, " roofs emitting=", w.drift_features._roofs.filter(func(x): return x.emitting).size(), " ridges=", w.drift_features.ridges.size()); quit(0)
