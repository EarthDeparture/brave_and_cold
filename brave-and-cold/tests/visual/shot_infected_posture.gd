extends SceneTree
## W21 P3 look check: four infected shuffling toward the camera - plain, heavy lean + droop + tilt, a dead arm, a
## broken leg (limp). -> res://shots/review/w21/posture.png
func _initialize() -> void: call_deferred("run")
func run() -> void:
	create_timer(200).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(20261119)
	root.size = Vector2i(1600, 900)
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 600:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null: break
	w.out_path = ""; w.player.god = true; w.clock.hour = 12.0; w.clock.time_scale = 0.0
	w.sky_rig.apply_hour(12.0); w.weather.set_state(0, true); w.weather.locked = true
	var pp: Vector3 = w.fire_lookout.approach_point(40.0)
	w.player.place(pp.x, pp.z)
	for x in w.zombies.duplicate():
		if is_instance_valid(x): x.park() if x.has_method("park") else x.queue_free()
	var zs: Array = []
	for i in 4:
		var p := pp + Vector3(-6.0 + i * 1.4, 0, -9.0); p.y = w._ground_y(p.x, p.z)
		var z: Zombie = w._add_zombie(p, 9900 + i); z.global_position = p; z.rotation.y = 0.0
		zs.append(z)
	for f in 5: await process_frame
	for i in 4:
		var z: Zombie = zs[i]
		z.lean = 0.0; z.head_tilt = 0.0; z.head_droop = 0.0; z.dangle_arm = -1
		match i:
			1: z.lean = deg_to_rad(14.0); z.head_droop = deg_to_rad(12.0); z.head_tilt = deg_to_rad(10.0)
			2: z.dangle_arm = 1; z.lean = deg_to_rad(6.0)
			3: z.hit(80.0, pp, "leg", {"part": "thigh.L"}); z.lean = deg_to_rad(4.0)
		z.awareness = 0.6; z.suspicious = false; z._target = w.player.position; z._set_state(Zombie.State.INVESTIGATE)
	var cam := Camera3D.new(); cam.fov = 45.0; root.add_child(cam)
	var tiles: Array[Image] = []
	for k in 2:
		await create_timer(1.6 + k * 0.9).timeout
		var mid: Vector3 = (zs[0].global_position + zs[3].global_position) * 0.5
		cam.global_position = mid + Vector3(0.3, 1.4, 5.6); cam.look_at(mid + Vector3(0, 1.0, 0)); cam.current = true
		await process_frame
		await RenderingServer.frame_post_draw
		var im := root.get_texture().get_image(); im.resize(1600, 900); tiles.append(im)
	var sheet := Image.create(1600, 1800, false, tiles[0].get_format())
	for i in 2: sheet.blit_rect(tiles[i], Rect2i(0, 0, 1600, 900), Vector2i(0, i * 900))
	DirAccess.make_dir_recursive_absolute("res://shots/review/w21")
	sheet.save_png("res://shots/review/w21/posture.png")
	quit(0)
