extends SceneTree
## Sight picture check: each sidearm / rifle aimed (ADS) at an infected's head 8 m out, held still. The bullet leaves
## along the camera axis (screen centre, cyan tick marks). Where do the modelled sights point? A sight that sits off
## the centre makes every aimed shot land off what the player is aiming at.
## -> res://shots/review/w21/sights.png
var w: Node3D
func _initialize() -> void: call_deferred("run")
func aim_at(p: Vector3) -> void:
	var to: Vector3 = p - w.player.cam.global_position
	w.player.yaw = atan2(-to.x, -to.z); w.player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
func run() -> void:
	create_timer(400).timeout.connect(func() -> void: quit(2))
	SaveGame.pending = {}; seed(5)
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null: break
	w.out_path = ""; w.player.god = true; w.clock.time_scale = 0.0; w.clock.hour = 12.0
	w.weather.set_state(0, true); w.weather.locked = true
	var pp: Vector3 = w.fire_lookout.approach_point(40.0)
	w.player.place(pp.x, pp.z)
	for x in w.zombies.duplicate():
		if is_instance_valid(x): x.park() if x.has_method("park") else x.queue_free()
	var zp: Vector3 = pp + Vector3(0, 0, -8.0); zp.y = w._ground_y(zp.x, zp.z)
	var z: Zombie = w._add_zombie(zp, 4242)
	z.global_position = zp; z.rotation.y = atan2(zp.x - pp.x, zp.z - pp.z)
	z.state = Zombie.State.IDLE; z.awareness = 0.0; z.set_physics_process(false)
	for f in 20: await process_frame
	z.set_process(false)
	var hb := z._skin.find_bone("head")
	InfectedHitMesh.warm(z.hit_model)
	var head: Vector3 = z._skin.global_transform * z._skin.get_bone_global_pose(hb) * (InfectedHitMesh._data[z.hit_model].hc as Vector3)
	var tiles: Array[Image] = []
	for gun in [RifleDB.PISTOL, RifleDB.REVOLVER, "compact_patrol_rifle", "ranger_box_rifle", "brush_lever_rifle"]:
		w.inv.add(gun); w.inv.use(gun); w.inv.add(RifleDB.ammo_id(gun), 20)
		w.rifle_up = true; w.aim_override = true
		for f in 90:
			aim_at(head); await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		var sz := img.get_size()
		var c := sz / 2
		var r := Rect2i(c - Vector2i(260, 150), Vector2i(520, 300))
		var t := img.get_region(r)
		var cc := Vector2i(260, 150)
		for k in range(6, 26):   # cyan ticks pointing at the exact centre (the bullet line)
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				t.set_pixelv(cc + d * k, Color(0, 1, 1))
		t.set_pixelv(cc, Color(0, 1, 1))
		tiles.append(t)
		print("SIGHT %s aim_k %.2f fov %.1f firearm %s" % [gun, w.player.aim_k, w.player.cam.fov, w.inv.firearm_id()])
		w.inv.remove(gun)
	var sheet := Image.create(520 * 2, 300 * 3, false, tiles[0].get_format())
	for i in tiles.size(): sheet.blit_rect(tiles[i], Rect2i(0, 0, 520, 300), Vector2i((i % 2) * 520, (i / 2) * 300))
	DirAccess.make_dir_recursive_absolute("res://shots/review/w21")
	sheet.save_png("res://shots/review/w21/sights.png")
	quit(0)
