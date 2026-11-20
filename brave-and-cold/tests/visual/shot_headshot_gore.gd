extends SceneTree
## W21 P5 look check: a real aimed rifle headshot on an infected at 6 m, then a body shot on another - frames of the
## exit mist, the wounds, the snow behind and the pool under the corpses. -> res://shots/review/w21/gore.png
func _initialize() -> void: call_deferred("run")
func grab(tiles: Array[Image]) -> void:
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image(); im.resize(800, 450); tiles.append(im)
func zz_count(z: Zombie) -> int:
	var n := 0
	for c in z._skin.get_children():
		if c is BoneAttachment3D: n += c.get_child_count()
	return n
func run() -> void:
	create_timer(200).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(20261120)
	root.size = Vector2i(1600, 900)
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 600:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null: break
	w.out_path = ""; w.player.god = true; w.clock.hour = 12.0; w.clock.time_scale = 0.0
	w.sky_rig.apply_hour(12.0); w.weather.set_state(0, true); w.weather.locked = true
	# on the open road (no trunks between): player on the road, infected 6 m along it
	var pts: Array = w.road.points
	var i0 := int(pts.size() * 0.35)
	var a2: Vector2 = pts[i0]; var b2: Vector2 = pts[i0 + 2]
	var along := Vector3(b2.x - a2.x, 0, b2.y - a2.y).normalized()
	var pp := Vector3(a2.x, 0, a2.y); pp.y = w._ground_y(pp.x, pp.z)
	w.player.place(pp.x, pp.z)
	for x in w.zombies.duplicate():
		if is_instance_valid(x): x.park() if x.has_method("park") else x.queue_free()
	w.inv.add("compact_patrol_rifle"); w.inv.use("compact_patrol_rifle"); w.inv.add("ammo", 50)   # iron sights: see it unmagnified
	w.rifle_up = true; w.aim_override = true; w.instant_bullets = true
	var zs: Array = []
	for i in 2:
		var side := Vector3(-along.z, 0, along.x)
		var zp: Vector3 = pp + along * 6.0 + side * (-1.2 + i * 2.4); zp.y = w._ground_y(zp.x, zp.z)
		var z: Zombie = w._add_zombie(zp, 8100 + i); z.global_position = zp; z.rotation.y = atan2(zp.x - pp.x, zp.z - pp.z)
		z.state = Zombie.State.IDLE; z.awareness = 0.0
		zs.append(z)
	for f in 40: await process_frame
	var tiles: Array[Image] = []
	var aim := func(p: Vector3) -> void:
		var to: Vector3 = p - w.player.cam.global_position
		w.player.yaw = atan2(-to.x, -to.z); w.player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	var z0: Zombie = zs[0]
	aim.call(InfectedBody.head_centre(z0._skin, z0._skin.find_bone("head"))); await process_frame
	aim.call(InfectedBody.head_centre(z0._skin, z0._skin.find_bone("head"))); await process_frame
	w._attack_cd = 0.0; w._attack()
	print("GORE shot 1: ", w.last_shot)
	for t in [0.03, 0.12]:
		await create_timer(t).timeout
		await grab(tiles)
	# a body shot on the other (two, so it goes down)
	var z1: Zombie = zs[1]
	# the sternum: the spine2 joint (the old chest capsule's middle sits at the base of the neck, under a hunched head)
	var sternum := func() -> Vector3: return z1._skin.global_transform * z1._skin.get_bone_global_pose(z1._skin.find_bone("spine2")).origin
	aim.call(sternum.call()); await process_frame; aim.call(sternum.call()); await process_frame
	w._attack_cd = 0.0; w._attack()
	print("GORE shot 2: ", w.last_shot)
	await create_timer(0.06).timeout
	await grab(tiles)
	await create_timer(0.6).timeout
	w._attack_cd = 0.0; aim.call(sternum.call()); await process_frame; aim.call(sternum.call()); await process_frame; w._attack()
	print("GORE shot 3: ", w.last_shot)
	await create_timer(5.0).timeout
	aim.call(z0.global_position + Vector3(0, 0.2, 0)); await process_frame; await process_frame
	await grab(tiles)
	# close: walk up beside the corpses, weapon down, and look
	w.rifle_up = false; w.aim_override = false
	for at in [z0, z1]:
		var zz: Zombie = at
		var c: Vector3 = zz._skin.global_transform * zz._skin.get_bone_global_pose(zz._skin.find_bone("head" if zz == z0 else "chest")).origin
		w.player.place(c.x + 0.8, c.z + 0.9)
		for f in 10: await process_frame
		aim.call(c + Vector3(0, 0.1, 0)); await process_frame; aim.call(c + Vector3(0, 0.1, 0))
		for f in 3: await process_frame
		await grab(tiles)
	# the wounds, up close (own camera)
	var cam := Camera3D.new(); cam.fov = 40.0; root.add_child(cam)
	for at in [z0, z1]:
		var zz: Zombie = at
		var hb := zz._skin.global_transform * zz._skin.get_bone_global_pose(zz._skin.find_bone("head"))
		var c := hb.origin + hb.basis.y.normalized() * 0.09
		for v in [Vector3(0.45, 0.35, 0.0), Vector3(-0.3, 0.4, 0.3)]:
			cam.global_position = c + v; cam.look_at(c); cam.current = true
			for f in 3: await process_frame
			await RenderingServer.frame_post_draw
			var im := root.get_texture().get_image(); im.resize(800, 450); tiles.append(im)
	print("GORE wounds z0=%d z1=%d" % [zz_count(z0), zz_count(z1)])
	var sheet := Image.create(1600, 450 * ((tiles.size() + 1) / 2), false, tiles[0].get_format())
	for i in tiles.size(): sheet.blit_rect(tiles[i], Rect2i(0, 0, 800, 450), Vector2i((i % 2) * 800, (i / 2) * 450))
	DirAccess.make_dir_recursive_absolute("res://shots/review/w21")
	sheet.save_png("res://shots/review/w21/gore.png")
	quit(0)
