extends SceneTree
## W21 P2 look check: four infected killed in the meadow below the lookout (two headshots, two running chest
## shots), frozen ragdolls seen from the player's eye, and one close three-quarter. -> res://shots/review/w21/
func _initialize() -> void: call_deferred("run")
func row_mid(z: Zombie, name: String) -> Vector3:
	var ids := InfectedBody.bone_ids(z._skin)
	for i in InfectedBody.ROWS.size():
		if String(InfectedBody.ROWS[i][0]) == name:
			var sg := InfectedBody.segment(z._skin, ids[i], InfectedBody.ROWS[i])
			return (sg[0] + sg[1]) * 0.5
	return Vector3.INF
func look(w: Node3D, at: Vector3) -> void:
	var to: Vector3 = at - w.player.cam.global_position
	w.player.yaw = atan2(-to.x, -to.z); w.player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
func run() -> void:
	create_timer(200).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(20261119)
	root.size = Vector2i(1600, 900)
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 600:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null: break
	w.out_path = ""; w.player.god = true; w.clock.hour = 11.5; w.clock.time_scale = 0.0
	w.sky_rig.apply_hour(11.5); w.weather.set_state(0, true); w.weather.locked = true
	var pp: Vector3 = w.fire_lookout.approach_point(40.0)
	w.player.place(pp.x, pp.z)
	for x in w.zombies.duplicate():
		if is_instance_valid(x): x.park() if x.has_method("park") else x.queue_free()
	var zs: Array = []
	for i in 4:
		var p := pp + Vector3(-3.0 + i * 2.0, 0, -6.0 - (i % 2) * 1.5); p.y = w._ground_y(p.x, p.z)
		var z: Zombie = w._add_zombie(p, 9500 + i); z.global_position = p; z.rotation.y = PI * 0.1 * i
		zs.append(z)
	for f in 20: await process_frame
	for i in 4:
		var z: Zombie = zs[i]; z.set_physics_process(false)
		if i % 2 == 0:
			var hc := row_mid(z, "head")
			z.hit(54.0, w.player.position, "head", {"point": hc, "dir": (hc - w.player.cam.global_position).normalized(), "part": "head"})
		else:
			z.speed_now = 2.2
			z.hit(125.0, w.player.position, "chest", {}); z.hit(125.0, w.player.position, "chest", {"dir": z.global_basis.z, "part": "chest"})
		for f in 6: await process_frame
	await create_timer(4.5).timeout
	look(w, pp + Vector3(0, -0.6, -7.0))
	for f in 20: await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://shots/review/w21")
	root.get_texture().get_image().save_png("res://shots/review/w21/ragdoll_eye.png")
	var tiles: Array[Image] = []
	for i in 4:
		var z: Zombie = zs[i]
		var pel := row_mid(z, "pelvis")
		var eye := pel + Vector3(1.6, 0.0, 1.6)
		w.player.place(eye.x, eye.z)
		for f in 8: await process_frame
		look(w, pel)
		for f in 8: await process_frame
		await RenderingServer.frame_post_draw
		var im := root.get_texture().get_image(); im.resize(800, 450); tiles.append(im)
	var sheet := Image.create(1600, 900, false, tiles[0].get_format())
	for i in 4: sheet.blit_rect(tiles[i], Rect2i(0, 0, 800, 450), Vector2i((i % 2) * 800, (i / 2) * 450))
	sheet.save_png("res://shots/review/w21/ragdoll_close.png")
	print("SHOT done rescued=%d" % InfectedRagdoll.rescued_total)
	quit(0)
