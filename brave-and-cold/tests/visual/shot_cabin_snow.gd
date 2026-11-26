extends SceneTree
## W25 S9 cabin winter look: roof cap, eave lip, icicles, wall drifts. -> res://shots/review/cabin_snow/
var w: Node3D
func _initialize() -> void: call_deferred("run")
func look(from: Vector3, to: Vector3) -> void:
	w.player.position = from
	var d := (to - from)
	w.player.yaw = atan2(-d.x, -d.z); w.player.pitch = atan2(d.y, Vector2(d.x, d.z).length())
func grab(name: String) -> void:
	for f in 30: await process_frame
	await RenderingServer.frame_post_draw
	var sub := "nodrift/" if OS.get_cmdline_user_args().has("drifts=0") else ""
	DirAccess.make_dir_recursive_absolute("res://shots/review/cabin_snow/" + sub)
	root.get_texture().get_image().save_png("res://shots/review/cabin_snow/%s%s.png" % [sub, name])
	print("SHOT ", name)
func gp(cb: Node3D, x: float, z: float, up: float) -> Vector3:
	var p: Vector3 = cb.to_global(Vector3(x, 0, z)); p.y = w._ground_y(p.x, p.z) + up; return p
func run() -> void:
	root.size = Vector2i(1600, 900); SaveGame.pending = {}; seed(9)
	Settings.load_all(); Settings.graphics = "quality"
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 1500:
		await process_frame
		if w.opening != null and bool(w.get("built")) and w.pop != null: break
	w.out_path = ""; w.player.god = true; w.clock.time_scale = 0.0; w.hud.hide(); w.viewmodel.visible = false
	w.player.frozen = true; w.player.sim_on = false
	w.weather.lock_state(Weather.S.CLOUDY); w.weather.advance(240, 0)
	w.clock.hour = 12.0; w.sky_rig.apply_hour(12.0)
	var cb: Cabin = w.cabins[2]
	look(gp(cb, 9.0, 12.0, 1.7), cb.to_global(Vector3(0, 2.6, 0))); await grab("01_front_three_quarter")
	look(gp(cb, -13.0, 2.0, 1.7), cb.to_global(Vector3(0, 2.4, 0))); await grab("02_gable_side")
	look(gp(cb, 2.0, 5.6, 1.7), cb.to_global(Vector3(1.5, 2.6, 3.25))); await grab("03_eave_icicles")
	look(gp(cb, -6.5, -6.0, 1.7), cb.to_global(Vector3(-3.3, 0.2, -2.8))); await grab("04_back_corner_drift")
	look(gp(cb, 16.0, -14.0, 9.0), cb.to_global(Vector3(0, 3.0, 0))); await grab("05_roof_from_above")
	# W25 S10: the other buildings' baked caps
	var others: Array = []
	if not w.stores.is_empty(): others.append(["08_store", w.stores[0], 14.0])
	if not w.huts.is_empty(): others.append(["09_hut", w.huts[0], 10.0])
	for ob in w.outbuildings: others.append(["10_" + str(ob.kind if "kind" in ob else "shed"), ob, 7.0])
	for o in others:
		var n3: Node3D = o[1]; var dist: float = o[2]
		look(gp(n3, dist * 0.7, dist, 1.7), n3.to_global(Vector3(0, 2.2, 0))); await grab(o[0])
	var lk: Node3D = w.fire_lookout
	look(lk.to_global(Vector3(18.0, 16.0, 22.0)), lk.to_global(Vector3(0, 7.0, 0))); await grab("11_lookout")
	w.weather.lock_state(Weather.S.CLEAR); w.weather.advance(240, 0); w.clock.hour = 15.5; w.sky_rig.apply_hour(15.5)
	look(gp(cb, 9.0, 12.0, 1.7), cb.to_global(Vector3(0, 2.6, 0))); await grab("06_front_clear_sun")
	w.clock.hour = 22.5; w.sky_rig.apply_hour(22.5)
	look(gp(cb, 9.0, 12.0, 1.7), cb.to_global(Vector3(0, 2.6, 0))); await grab("07_front_night")
	quit()
