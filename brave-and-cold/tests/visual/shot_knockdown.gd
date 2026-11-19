extends SceneTree
## W21 P4 look check: an infected knocked down by two rifle hits to the chest, then getting up. Six frames from a
## fixed camera -> res://shots/review/w21/knockdown.png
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
	var zp := pp + Vector3(-3.0, 0, -6.0); zp.y = w._ground_y(zp.x, zp.z)
	var z: Zombie = w._add_zombie(zp, 4545)
	for f in 10: await process_frame
	z.state = Zombie.State.IDLE
	var cam := Camera3D.new(); cam.fov = 40.0; root.add_child(cam)
	var at := zp + Vector3(0, 0.6, 0)
	cam.global_position = zp + Vector3(3.2, 1.4, 2.4); cam.look_at(at); cam.current = true
	var fwd := -z.global_basis.z
	print("KDSHOT hp %.0f/%.0f kind %d state %d" % [z.hp, z.hp_max, z.kind, z.state])
	z.hit(40.0, pp, "chest", {"dir": -fwd, "part": "chest"}); z.knock_down()
	var tiles: Array[Image] = []
	for t in [0.25, 1.0, 1.2, 0.5, 0.6, 1.2]:
		await create_timer(t).timeout
		await RenderingServer.frame_post_draw
		var im := root.get_texture().get_image(); im.resize(800, 450); tiles.append(im)
		print("KDSHOT clip=%s knocked=%s" % [z.clip, z.knocked])
	var sheet := Image.create(1600, 1350, false, tiles[0].get_format())
	for i in 6: sheet.blit_rect(tiles[i], Rect2i(0, 0, 800, 450), Vector2i((i % 2) * 800, (i / 2) * 450))
	DirAccess.make_dir_recursive_absolute("res://shots/review/w21")
	sheet.save_png("res://shots/review/w21/knockdown.png")
	quit(0)
