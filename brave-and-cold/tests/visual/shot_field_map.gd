extends SceneTree
## Real-world integration: input dispatch, actual overlay geometry and save compatibility.
var failures := 0

func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1

func press(code: Key) -> void:
	var event := InputEventKey.new(); event.keycode = code; event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event = InputEventKey.new(); event.keycode = code; event.pressed = false
	Input.parse_input_event(event)
	await process_frame

func run() -> void:
	create_timer(180).timeout.connect(func() -> void: print("FAIL world map timeout"); quit(2))
	root.size = Vector2i(1920, 1080)
	SaveGame.pending = {}; seed(9)
	var world: Node3D = load("res://world/game_world.gd").new()
	root.add_child(world)
	for frame in 2400:
		await process_frame
		if bool(world.get("built")): break
	world.out_path = ""
	world.player.god = true
	check(world.built, "world finished building with the map installed")
	await press(KEY_M)
	check(world.field_map.is_open and paused, "real M input opens the player map")
	var map: FieldMap = world.field_map
	check(map.canvas.road.size() > 100 and map.canvas.trail.size() > 2, "map reads the actual road and lookout trail")
	check(map.canvas.player_position == Vector2(world.player.position.x, world.player.position.z), "map marker matches actual player coordinates")
	map.set_destination(Vector2(100, 200))
	var state: Dictionary = world._save_data()
	check(state.has("field_map") and state.field_map.destination == [100.0, 200.0], "world save includes the destination")
	if DisplayServer.get_name() != "headless":
		for frame in 8: await process_frame
		check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(map._column.get_global_rect()), "first-open layout fits without a window resize")
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute("res://shots/map-review")
		root.get_texture().get_image().save_png("res://shots/map-review/world-map.png")
	await press(KEY_ESCAPE)
	check(not paused and not map.is_open and not world.pause_menu.visible, "Escape closes the map without opening Pause")
	await press(KEY_TAB)
	check(world.gear.is_open, "normal inventory shortcut still works")
	await press(KEY_M)
	check(map.is_open and world.gear.is_open and not world.gear.visible, "real M input suspends inventory")
	await press(KEY_M)
	check(world.gear.is_open and world.gear.visible and world.player.ui_open, "real M input restores inventory ownership")
	world.gear.close()
	await press(KEY_ESCAPE)
	check(world.pause_menu.visible and paused, "normal Pause shortcut still works")
	world.pause_menu.resume()
	print("WORLD_FIELD_MAP failures=%d" % failures)
	quit(1 if failures else 0)
