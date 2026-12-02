extends "res://tests/visual/shot_bunker_rooms.gd"

func run() -> void:
	stage = "stair_review"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/bunker-rooms/" + stage))
	root.disable_3d = true
	root.size = Vector2i(1600,900)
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
	await shot("b2_portal",Vector3(-6.4,-6.4,29.5),Vector3(-3.1,-6.5,28.2))
	await shot("b2_stair",Vector3(-7.4,-6.3,29.1),Vector3(-5.7,-5.5,24.2))
	await shot("entry",Vector3(0,1.7,12.8),Vector3(-2.9,1.3,21.8))
	await shot("entry_landing",Vector3(-3.1,1.65,20.0),Vector3(-4.0,1.4,28.2))
	await shot("entry_portal",Vector3(-3.0,1.65,26.4),Vector3(-5.1,1.4,28.2))
	await shot("b2_connector",Vector3(-3.0,-6.4,27.4),Vector3(-5.1,-6.5,28.2))
	print("BUNKER_STAIR_REVIEW_COMPLETE ",records.size())
	quit()
