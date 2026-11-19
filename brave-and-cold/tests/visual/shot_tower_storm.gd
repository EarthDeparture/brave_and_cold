extends SceneTree
## W20f look check: from inside the lookout room and a cabin, the storm outside must stay visible through the glass
## (it used to vanish behind the indoor dust haze and pop back at the door). Args: tag=<suffix> state=<0..4>.
func _initialize() -> void: call_deferred("run")
func shot(w: Node3D, eye: Vector3, at: Vector3, name: String) -> void:
	w.player.position = eye; w.player._ready_ground = true
	var p: Node3D = w.player
	p.cam.global_position = eye; p.cam.look_at(at); p.yaw = p.cam.rotation.y; p.pitch = p.cam.rotation.x
	for f in 150: await process_frame   # indoor fade settles (2 / s) + particles stream in
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/review/w20/" + name + ".png")
func run() -> void:
	create_timer(220).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	var tag := ""; var state := 3
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("tag="): tag = a.substr(4)
		if a.begins_with("state="): state = int(a.substr(6))
	SaveGame.pending = {}; seed(20261119); root.size = Vector2i(1600, 900)
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 700:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null: break
	w.out_path = ""; w.player.god = true; w.clock.hour = 13.0; w.clock.time_scale = 0.0
	w.weather.lock_state(state); w.weather.set_state(state, true)
	w.player.frozen = true
	DirAccess.make_dir_recursive_absolute("res://shots/review/w20")
	var t: FireLookout = w.fire_lookout
	var eye := t.to_global(Vector3(-1.2, FireLookout.DECK_Y + 1.7, -0.8))
	await shot(w, eye, t.to_global(Vector3(-6.0, FireLookout.DECK_Y - 2.0, -40.0)), "tower_in" + tag)
	await shot(w, t.to_global(Vector3(0.0, FireLookout.DECK_Y + 1.7, 3.6)), t.to_global(Vector3(0.0, FireLookout.DECK_Y - 4.0, 60.0)), "tower_deck" + tag)
	var hc: Cabin = w.cabins[0]
	await shot(w, hc.to_global(Vector3(-0.8, Cabin.FLOOR_LOCAL_Y + 1.7, -0.3)), hc.to_global(Vector3(Cabin.HX + 20.0, 2.6, -0.3)), "cabin_win" + tag)
	print("SHOT indoor_k %.2f haze %s" % [w._indoor_k, str(w._room_haze != null and w._room_haze.visible)])
	quit(0)
