extends SceneTree
## W25 S15 (Troy: a dead infected should lie like a dormant one before it gets up). Four bodies from close:
## a dormant sleeper, a near headshot (ragdoll), a near running chest shot (ragdoll), a far kill (authored death
## clip, no ragdoll past InfectedRagdoll.NEAR_M) -> res://shots/review/corpse/sheet.png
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
	create_timer(240).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(20261127)
	root.size = Vector2i(1600, 900)
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	w.out_path = ""; w.player.god = true; w.clock.hour = 11.5; w.clock.time_scale = 0.0
	w.sky_rig.apply_hour(11.5); w.weather.set_state(0, true); w.weather.locked = true
	w.hud.hide()
	var rp: Vector2 = w.road.points[150]; var rq: Vector2 = w.road.points[152]
	var along := Vector3(rq.x - rp.x, 0, rq.y - rp.y).normalized(); var across := Vector3(-along.z, 0, along.x)
	var pp := Vector3(rp.x, 0, rp.y)
	w.player.place(pp.x, pp.z)
	for x in w.zombies.duplicate():
		if is_instance_valid(x): x.park() if x.has_method("park") else x.queue_free()
	var zs: Array = []
	var spots := [along * -6.0, along * 0.0 + across * 0.5, along * 6.0, along * 40.0]
	for i in 4:
		var p: Vector3 = pp + spots[i] + (across * 3.0 if i == 1 else Vector3.ZERO); p.y = w._ground_y(p.x, p.z)
		var z: Zombie = w._add_zombie(p, 9600 + i)
		if i == 0: z.activate(p, 9600, Zombie.Kind.SLEEPER)
		z.global_position = p; z.rotation.y = 0.6 * i
		zs.append(z)
	for f in 20: await process_frame
	zs[0].set_process(false)   # keep the sleeper dormant (the shots would rouse it)
	for i in range(1, 4):
		var z: Zombie = zs[i]; z.set_physics_process(false)
		if i == 2: z.speed_now = 2.2
		var hc := row_mid(z, "head" if i != 2 else "chest")
		var zone := "head" if i != 2 else "chest"
		z.hit(150.0, w.player.position, zone, {"point": hc, "dir": (hc - w.player.cam.global_position).normalized(), "part": zone})
		if z.state != Zombie.State.DEAD: z.hit(400.0, w.player.position, zone, {"point": hc, "dir": (hc - w.player.cam.global_position).normalized(), "part": zone})
		for f in 6: await process_frame
	await create_timer(6.0).timeout
	var tiles: Array[Image] = []
	for i in 4:
		var z: Zombie = zs[i]
		var pel := row_mid(z, "pelvis")
		var eye := pel + Vector3(1.7, 0.0, 1.7)
		w.player.place(eye.x, eye.z)
		for f in 8: await process_frame
		look(w, pel)
		for f in 8: await process_frame
		await RenderingServer.frame_post_draw
		var im := root.get_texture().get_image(); im.resize(800, 450); tiles.append(im)
		print("CORPSE ", i, " state=", z.state, " clip=", z.clip, " ragdoll=", z._ragdoll != null, " pel_y=", snappedf(pel.y - w._ground_y(pel.x, pel.z), 0.01), " model_y=", snappedf(z._model.position.y, 0.01), " node_y=", snappedf(z.global_position.y - w._ground_y(z.global_position.x, z.global_position.z), 0.01), " root=", z._skin.get_bone_pose_rotation(0).get_euler(), " model_rot=", z._model.rotation, " cur=", z.anim.current_animation, " ct=", z._corpse_t)
	var sheet := Image.create(1600, 900, false, tiles[0].get_format())
	for i in 4: sheet.blit_rect(tiles[i], Rect2i(0, 0, 800, 450), Vector2i((i % 2) * 800, (i / 2) * 450))
	DirAccess.make_dir_recursive_absolute("res://shots/review/corpse")
	sheet.save_png("res://shots/review/corpse/sheet.png")
	# the authored fall, frame by frame (ragdolls off): hit, knees, onto the front, flat
	var was: bool = Zombie.ragdolls_enabled
	Zombie.ragdolls_enabled = false
	var fp: Vector3 = pp + across * 4.0 + along * 14.0; fp.y = w._ground_y(fp.x, fp.z)
	var fz: Zombie = w._add_zombie(fp, 9700); fz.global_position = fp; fz.set_physics_process(false)
	var eye2 := fp + across * -4.5 + along * -1.0
	w.player.place(eye2.x, eye2.z)
	fz.look_at(Vector3(eye2.x, fp.y, eye2.z), Vector3.UP); fz.rotate_y(PI)
	for f in 20: await process_frame
	look(w, fp + Vector3(0, 0.7, 0))
	for f in 5: await process_frame
	var hc2 := row_mid(fz, "chest")
	fz.hit(500.0, w.player.position, "chest", {"point": hc2, "dir": (hc2 - w.player.cam.global_position).normalized(), "part": "chest"})
	if fz.state != Zombie.State.DEAD: fz.hit(500.0, w.player.position, "chest", {"point": hc2, "dir": (hc2 - w.player.cam.global_position).normalized(), "part": "chest"})
	if fz.state != Zombie.State.DEAD: fz._die()
	print("FALL dead=", fz.state == Zombie.State.DEAD, " ragdoll=", fz._ragdoll != null)
	var ftiles: Array[Image] = []
	var t0 := Time.get_ticks_msec()
	for at in [0.15, 0.45, 0.8, 1.2, 1.7, 3.0]:
		while Time.get_ticks_msec() - t0 < int(at * 1000.0): await process_frame
		await RenderingServer.frame_post_draw
		var im2 := root.get_texture().get_image(); im2.resize(533, 300); ftiles.append(im2)
	Zombie.ragdolls_enabled = was
	var fs := Image.create(1599, 600, false, ftiles[0].get_format())
	for i in 6: fs.blit_rect(ftiles[i], Rect2i(0, 0, 533, 300), Vector2i((i % 3) * 533, (i / 3) * 300))
	fs.save_png("res://shots/review/corpse/fall.png")
	quit(0)
