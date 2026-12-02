extends SceneTree
## Render the actual shared ground art in a neutral daylight inspection scene.
func _initialize() -> void: call_deferred("run")
func run() -> void:
	root.size = Vector2i(1920, 1080)
	var stage := Node3D.new(); root.add_child(stage)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(.18, .22, .24)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(.78, .85, 1)
	env.environment.ambient_light_energy = .65
	stage.add_child(env)
	var sun := DirectionalLight3D.new(); stage.add_child(sun)
	sun.rotation_degrees = Vector3(-55, -25, 0); sun.light_energy = 1.1; sun.shadow_enabled = true
	var plane := MeshInstance3D.new(); var mesh := PlaneMesh.new(); mesh.size = Vector2(24, 24); plane.mesh = mesh
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(.43, .47, .46); mat.roughness = 1
	plane.material_override = mat; stage.add_child(plane)
	var camera := Camera3D.new(); stage.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL; camera.size = 8.1
	camera.position = Vector3(0, 10, 7); camera.look_at(Vector3(0, 0, -.4)); camera.current = true
	var ids: Array = Inventory.ITEMS.keys()
	var pieces: Array[Node] = []
	DirAccess.make_dir_recursive_absolute("res://shots/ground-review")
	for page in ceili(float(ids.size()) / 30):
		for piece in pieces: piece.free()
		pieces.clear()
		for i in mini(30, ids.size() - page * 30):
			var id: String = ids[page * 30 + i]
			var position := Vector3(float(i % 6) * 1.7 - 4.25, .01, floorf(float(i) / 6) * 1.5 - 3)
			var pickup := ItemPickup.spawn(stage, id, 1, position)
			pickup.rotation.y = .25
			pieces.append(pickup)
			var label := Label3D.new(); label.text = String(Inventory.ITEMS[id].name)
			label.font_size = 34; label.pixel_size = .004; label.modulate = Color(.08, .09, .08)
			label.outline_size = 0; label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			stage.add_child(label); label.position = position + Vector3(0, .05, .58); pieces.append(label)
		for frame in 8: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://shots/ground-review/catalogue-%d.png" % (page + 1))
	print("GROUND_ITEM_CAPTURES_COMPLETE")
	if OS.get_cmdline_user_args().has("world"):
		stage.queue_free(); await process_frame
		await capture_world()
	quit()

func freeze(node: Node) -> void:
	node.set_process(false); node.set_physics_process(false)
	for child in node.get_children(): freeze(child)

func capture_world() -> void:
	SaveGame.pending = {}; seed(19)
	var world: Node3D = load("res://world/game_world.gd").new(); root.add_child(world)
	for frame in 2400:
		await process_frame
		if bool(world.get("built")): break
	world.player.god = true; world.out_path = ""
	var point: Vector2 = world.road.points[450]
	world.player.place(point.x, point.y)
	for frame in 12: await process_frame
	freeze(world)
	world.clock.hour = 12; world.sky_rig.apply_hour(12)
	world.weather.lock_state(Weather.S.CLEAR)
	world.inv.counts.clear(); world.inv.extra.clear()
	var ids := ["gas_can", "gas_can_empty", "clean_water", "empty_bottle", "beans", "venison_raw", "venison_cooked", "axe", "parka"]
	for id: String in ids:
		world.inv.add(id, 3 if id == "beans" else 1)
		world.drop_item(id, 3 if id == "beans" else 1)
		if world.inv.count(id) != 0:
			push_error("Real world could not place " + id)
			quit(1); return
	world.hud.hide(); world.viewmodel.hide()
	var center: Vector3 = world.player.position - Vector3.UP * world.player.eye_h
	world.player.cam.global_position = center + Vector3(2.5, 3.4, 3.5)
	world.player.cam.look_at(center + Vector3(0, .1, -.6))
	await create_timer(.5).timeout
	for frame in 5: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/ground-review/world-drops.png")
	print("REAL_WORLD_DROP_CAPTURE_COMPLETE ", ids.size())
