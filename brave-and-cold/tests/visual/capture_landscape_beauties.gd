extends SceneTree
## Native engine landscape photography. -- preview or -- final; no save writes.
const OUT := "res://shots/steam-landscapes-2026-11-27"
var world: Node3D
var records: Array[Dictionary] = []
var attributes := CameraAttributesPractical.new()

func _initialize() -> void: call_deferred("run")

func frames(count: int) -> void:
	for frame in count: await process_frame
	await RenderingServer.frame_post_draw

func ground(point: Vector3, lift := 1.7) -> Vector3:
	var height: float = world._ground_y(point.x, point.z)
	var ice: float = world.ice.ice_at(point.x, point.z)
	if not is_nan(ice): height = maxf(height, ice)
	return Vector3(point.x, height + lift, point.z)

func view(eye: Vector3, target: Vector3, fov: float) -> void:
	world.player.frozen = true; world.player.sim_on = false; world.player.sim_dir = Vector3.ZERO
	world.player.position = eye; world.player.rotation = Vector3.ZERO
	world.player._ready_ground = true; world.player._last_pos = eye; world.player.reset_jump()
	world.player.cam.position = Vector3.ZERO
	world.player.cam.look_at(target)
	world.player.yaw = world.player.cam.rotation.y; world.player.pitch = world.player.cam.rotation.x
	world.player.cam.fov = fov
	world.terrain.set_camera(world.player.cam)

func light(hour: float, aurora := 0.0, arc := -24.0) -> void:
	world.clock.hour = hour; world.clock.time_scale = 0
	world.weather.lock_state(Weather.S.CLEAR)
	world.ambient_life.force_aurora = aurora; world.ambient_life.force_arc = arc
	world.sky_rig.aurora = aurora
	world.sky_rig.apply_hour(hour); world.sky_rig.apply_shelter(0)
	attributes.exposure_multiplier = 1.15 if aurora > 0 else 1.0

func configure(id: String) -> Dictionary:
	var tower: Node3D = world.fire_lookout
	var origin: Vector3 = tower.global_position
	var path: Array = tower.site.path.points_world_xyz
	var cabin: Cabin = world.cabins[2]
	var eye := Vector3.ZERO
	var target := Vector3.ZERO
	var hour := 17.6
	var aurora := 0.0
	var arc := -24.0
	var fov := 60.0
	match id:
		"01-lookout-golden":
			var angle := 3 * TAU / 4 + .4
			eye = ground(origin + Vector3(cos(angle), 0, sin(angle)) * 65, 1.8)
			target = origin + Vector3(0, FireLookout.DECK_Y * .62, 0)
			target += (target - eye).normalized().cross(Vector3.UP) * 14
			fov = 59
		"02-trail-golden":
			var a: Array = path[75]; var b: Array = path[104]
			eye = ground(Vector3(a[0], 0, a[2]))
			target = ground(Vector3(b[0], 0, b[2]), 2.8)
			hour = 17.4; fov = 65
		"03-hamlet-dusk":
			eye = ground(cabin.to_global(Vector3(6, 0, 14)))
			target = cabin.to_global(Vector3(-2, 2.3, 0))
			hour = 17.55; fov = 65
		"04-valley-golden":
			eye = tower.to_global(Vector3(-3.7, FireLookout.DECK_Y + 1.9, 3.2))
			target = tower.to_global(Vector3(-3.7, FireLookout.DECK_Y - 5, 150))
			hour = 17.65; fov = 69
		"05-river-golden":
			var point: Vector2 = world.road.points[285]
			eye = ground(Vector3(point.x + 5, 0, point.y - 5), 2.0)
			target = ground(Vector3(point.x - 45, 0, point.y + 70), 10)
			hour = 17.5; fov = 66
		"06-lookout-blue-hour":
			var angle := 3 * TAU / 4 + .4
			eye = ground(origin + Vector3(cos(angle), 0, sin(angle)) * 48)
			target = origin + Vector3(0, FireLookout.DECK_Y * .65, 0)
			hour = 18.35; fov = 60
		"07-aurora-lookout":
			eye = ground(origin + Vector3(18, 0, 75))
			target = origin + Vector3(0, FireLookout.DECK_Y + 5, 0)
			hour = 22.5; aurora = 1; arc = -8; fov = 68
		"08-aurora-north":
			eye = tower.to_global(Vector3(0, FireLookout.DECK_Y + 1.7, -5.4))
			target = eye + Vector3(0, 45, -100)
			hour = 23; aurora = 1; arc = -10; fov = 75
		"09-aurora-lake":
			eye = ground(Vector3(12, 0, 844), 1.8)
			target = eye + Vector3(-15, 44, -140)
			hour = 22.3; aurora = 1; arc = -8; fov = 74
		"10-hamlet-afterglow":
			eye = ground(cabin.to_global(Vector3(6, 0, 14)))
			target = cabin.to_global(Vector3(-2, 3, 0))
			hour = 18.15; fov = 65
		"11-tower-aurora-crown", "12-tower-aurora-curtain", "13-tower-aurora-wide":
			var angle := 3 * TAU / 4 + .4
			eye = ground(origin + Vector3(cos(angle), 0, sin(angle)) * (72 if id == "13-tower-aurora-wide" else 65), 1.8)
			target = origin + Vector3(0, FireLookout.DECK_Y + 3, 0)
			target -= (target - eye).normalized().cross(Vector3.UP) * 17
			hour = 22.5; aurora = 1; fov = 65
			arc = 0 if id == "11-tower-aurora-crown" else (10 if id == "12-tower-aurora-curtain" else 5)
	light(hour, aurora, arc)
	view(eye, target, fov)
	world.hud.hide(); world.viewmodel.hide()
	return {"id": id, "hour": hour, "aurora": aurora, "aurora_arc": arc, "eye": [eye.x, eye.y, eye.z], "target": [target.x, target.y, target.z], "fov": fov}

func run() -> void:
	Engine.max_fps = 30
	var final := OS.get_cmdline_user_args().has("final")
	var size := Vector2i(3840, 2160) if final else Vector2i(1920, 1080)
	# Build at the review viewport size, then render masters at native 4K after
	# loading. This avoids rendering the loading world at 4K for over a minute.
	root.size = Vector2i(1920, 1080); root.content_scale_size = Vector2i(1920, 1080)
	Settings.graphics = "quality"; Settings.render_res = "native"; Settings.aa = "msaa4"
	SaveGame.pending = {}; seed(20261127)
	world = load("res://world/game_world.gd").new(); root.add_child(world)
	for frame in 2400:
		await process_frame
		if bool(world.get("built")): break
	if not world.built: push_error("World did not finish loading"); quit(1); return
	root.size = size; root.content_scale_size = size
	world.out_path = "beauty-no-autosave"; world._frames = 1000; world._autosave_t = -10000
	world.player.god = true; world.player.frozen = true
	world.clock.time_scale = 0
	world.hud.hide(); world.viewmodel.hide()
	Settings.graphics = "quality"; Settings.render_res = "native"; Settings.aa = "msaa4"
	Settings.apply_graphics(root)
	root.scaling_3d_scale = 1; root.msaa_3d = Viewport.MSAA_4X; root.use_taa = true
	RenderingServer.directional_shadow_atlas_set_size(4096, true)
	RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_HIGH, true)
	attributes.dof_blur_near_enabled = true
	attributes.dof_blur_near_distance = .8
	attributes.dof_blur_near_transition = 1.5
	attributes.dof_blur_far_enabled = false
	attributes.dof_blur_amount = .18
	world.player.cam.attributes = attributes
	world.ambient_life.voices_enabled = false
	var ids := ["01-lookout-golden", "02-trail-golden", "03-hamlet-dusk", "04-valley-golden", "05-river-golden", "06-lookout-blue-hour", "07-aurora-lookout", "08-aurora-north", "09-aurora-lake", "10-hamlet-afterglow"]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("shots="): ids = Array(arg.trim_prefix("shots=").split(","))
	var folder := OUT + ("/masters" if final else "/previews")
	DirAccess.make_dir_recursive_absolute(folder)
	if FileAccess.file_exists(folder + "/capture.json"):
		var previous: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder + "/capture.json"))
		if previous is Array:
			for record: Variant in previous:
				if record is Dictionary: records.append(record)
	for id: String in ids:
		var record := configure(id)
		await frames(80 if final else 45)
		world.hud.hide(); world.viewmodel.hide()
		await frames(4)
		var image := root.get_texture().get_image()
		if image.get_size() != size: push_error("Capture resolution mismatch"); quit(1); return
		if image.save_png(folder + "/" + id + ".png") != OK: quit(1); return
		record["resolution"] = [size.x, size.y]
		record["camera_exposure_multiplier"] = attributes.exposure_multiplier
		record["native_render_scale"] = root.scaling_3d_scale
		record["gpu"] = RenderingServer.get_video_adapter_name()
		record["path"] = id + ".png"
		record["quality"] = "Forward+; quality preset; native render resolution; 4x MSAA + converged TAA; 4096 shadows; high DOF, subtle near blur; game atmosphere/grade"
		for index in range(records.size() - 1, -1, -1):
			if records[index].get("id", "") == id: records.remove_at(index)
		records.append(record)
		FileAccess.open(folder + "/capture.json", FileAccess.WRITE).store_string(JSON.stringify(records, "\t"))
		print("BEAUTY_CAPTURE ", id, " ", size)
	quit()
