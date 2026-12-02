extends "res://tests/visual/shot_bunker_rooms.gd"
## Fixed room/corridor cameras for comparing the authored wall kit in-engine.

func run() -> void:
	stage = "wallkit_entry_fix"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/bunker-rooms/" + stage))
	root.disable_3d = true
	root.size = Vector2i(1920, 1080)
	Engine.max_fps = 60
	w = await build()
	w.out_path = ""
	w.hud.hide()
	w.viewmodel.hide()
	w.player.god = true
	w.clock.hour = 14
	w.sky_rig.apply_hour(14)
	w.weather.lock_state(Weather.S.CLEAR)
	camera = Camera3D.new()
	root.add_child(camera)
	camera.fov = 70
	camera.far = 1000
	Settings.graphics = "quality"
	Settings.render_res = "native"
	Settings.aa = "msaa4"
	Settings.apply_graphics(root)
	root.use_taa = true
	root.disable_3d = false
	await shot("room_from_bed", Vector3(-1.1, -6.55, 23.9), Vector3(2.3, -6.8, 21.2))
	await shot("room_to_door", Vector3(3.1, -6.55, 21.0), Vector3(1.0, -6.8, 25.0))
	await shot("corridor_west", Vector3(-2.7, -6.45, 26.0), Vector3(7.0, -6.7, 26.0))
	await shot("corridor_east", Vector3(7.7, -6.45, 26.0), Vector3(-3.1, -6.7, 26.0))
	await shot("b1_corridor", Vector3(7.7, -2.45, 26.0), Vector3(-3.1, -2.7, 26.0))
	await shot("b3_corridor", Vector3(7.7, -10.45, 26.0), Vector3(-3.1, -10.7, 26.0))
	await shot("corridor_end", Vector3(6.0, -6.45, 26.0), Vector3(8.5, -6.5, 26.0))
	await shot("stairwell", Vector3(-7.2, -2.1, 29.0), Vector3(-8.0, -7.0, 23.0))
	for floor_y in [-4.0, -8.0, -12.0]:
		var floor_id := "b%d" % int(-floor_y / 4.0)
		await shot(floor_id + "_entry_from_stairs", Vector3(-5.0, floor_y + 1.65, 26.85), Vector3(-1.0, floor_y + 1.5, 26.0))
		await shot(floor_id + "_entry_from_corridor", Vector3(-2.2, floor_y + 1.65, 26.0), Vector3(-6.0, floor_y + 1.5, 27.2))
	var file := FileAccess.open("res://shots/bunker-rooms/" + stage + "/views.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(records, "  "))
	file.close()
	print("WALL_KIT_CAPTURE_COMPLETE ", records.size())
	quit()
