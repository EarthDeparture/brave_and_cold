extends SceneTree
## W25 S17 review: the tutorial greenhouse by the lookout path (outside / inside + its prompt list), the TASKS tab,
## the desk papers reader. -> res://shots/s17/*.png
var w: Node3D
func _initialize() -> void: call_deferred("run")
func frames(n: int) -> void:
	for i in n: await process_frame
func shot(id: String) -> void:
	await frames(12); await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/s17/%s.png" % id); print("S17_SHOT ", id)
func look_from(eye: Vector3, at: Vector3) -> void:
	w.player.frozen = true; w.player.sim_on = false; w.player.position = eye; w.player._ready_ground = true
	var to := at - eye
	w.player.yaw = atan2(-to.x, -to.z); w.player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
func run() -> void:
	create_timer(300).timeout.connect(func() -> void: quit(2))
	root.size = Vector2i(1600, 900); SaveGame.pending = {}; seed(17)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/s17"))
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	w.out_path = ""; w.player.god = true; w.clock.hour = 12.5; w.clock.time_scale = 0.0
	w.weather.lock_state(1)
	var lg: LookoutGarden = w.lookout_garden
	if lg != null:
		var gh := lg.greenhouse
		var pp: Array = w.lookout_garden_plan.path
		var path_eye := Vector3(float(pp[0]), 0, float(pp[1])); path_eye.y = w._ground_y(path_eye.x, path_eye.z) + 1.7
		var away: Vector3 = (path_eye - gh.global_position); away.y = 0; away = away.normalized()
		var eye2 := path_eye + away * 6.0 + away.cross(Vector3.UP) * 5.0; eye2.y = w._ground_y(eye2.x, eye2.z) + 1.7
		look_from(eye2, gh.global_position + Vector3(0, 1.2, 0)); await shot("garden_from_path")
		var inside: Vector3 = gh.to_global(Vector3(0.0, Greenhouse.FT + 1.65, 1.6))
		look_from(inside, gh.to_global(Vector3(-1.0, Greenhouse.SOIL_Y, 0.6))); await shot("garden_inside_beds")
		print("S17_PLOTS ", gh.plots.map(func(q: Dictionary) -> String: return Farming.status(q)))
		var front: Vector3 = gh.to_global(Vector3(0.2, 1.65, Greenhouse.HZ + 1.9)); front.y = w._ground_y(front.x, front.z) + 1.7
		look_from(front, lg.cabinet.center_world()); await frames(4); w._update_prompt()
		print("S17_GARDEN_ACTIONS ", w.hud.actions)
		await shot("garden_cabinet")
		look_from(inside, lg.card.global_position); await frames(4); w._update_prompt()
		print("S17_CARD_ACTIONS ", w.hud.actions)
	# the TASKS tab
	w.player.frozen = false
	w.gear.open(); await frames(4)
	w.gear._set_tasks(); await frames(6)
	await shot("tasks_tab")
	print("S17_TASKS ", w.gear.task_rows().size(), " open ", w.gear.tasks_open())
	w.gear.close(); await frames(4)
	# the desk papers reader
	var pages: Array = []
	for it: Dictionary in w.opening.actions():
		if String(it.text).begins_with("Read "): pages.append([String(it.text).trim_prefix("Read ").split(" • ")[0], it.act])
	w.reading.open_pages(pages, w.player, w.hud); await frames(4)
	await shot("papers_reader")
	w.reading.show_page(1); await shot("papers_reader_p2")
	w.reading.close()
	quit(0)
