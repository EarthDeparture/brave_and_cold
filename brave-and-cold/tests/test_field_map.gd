extends SceneTree
## Blank-scene interaction tests; -- capture also renders representative window sizes.
var checks := 0
var failures := 0

class MapHost extends Node:
	var built := true
	var player := Player.new()
	var hud := Hud.new()
	var gear: GearScreen
	var viewmodel := Node3D.new()
	var reading: Node = null
	var gunsmith: Node = null
	var dev: CanvasLayer = null
	var field_map: FieldMap
	var pause_menu: PauseMenu
	var road: RoadNet
	var fire_lookout: FireLookout
	var discovered := {"lookout": 1}
	var _sl_on := false
	var _lmb_held := true
	var body := BodyTemperature.new()
	var inv := Inventory.new(body)
	var needs := Needs.new()
	var clock := GameClock.new()
	func _world_landmarks() -> Array:
		return [{"id": "lookout", "name": "Mont Brûlé Lookout", "pos": Vector2(528, -764)},
			{"id": "hamlet", "name": "Petit-Cap", "pos": Vector2(-690, 190)},
			{"id": "store", "name": "Gagnon General Store", "pos": Vector2(-640, 210)}]

func _initialize() -> void: call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print(("PASS " if ok else "FAIL ") + label)

func key(map: FieldMap, code: Key) -> void:
	var event := InputEventKey.new(); event.keycode = code; event.pressed = true
	map._input(event)

func run() -> void:
	root.size = Vector2i(1600, 900)
	var host := MapHost.new(); root.add_child(host)
	host.player.position = Vector3(528, 20, -764)
	host.gear = GearScreen.new(); host.add_child(host.gear)
	host.gear.setup(host, host.inv, host.player, host.needs, host.body, host.clock, host.hud)
	host.pause_menu = PauseMenu.new(); host.add_child(host.pause_menu)
	var map := FieldMap.new(); host.field_map = map; host.add_child(map); map.setup(host)
	check(not map.visible and not paused, "map starts closed")
	var original_mouse := Input.mouse_mode
	var original_3d := root.disable_3d
	key(map, KEY_M)
	for frame in 6: await process_frame
	check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(map._column.get_global_rect()), "first-open layout fits before any window resize")
	check(map.is_open and map.visible and paused and host.player.ui_open, "M opens a paused map")
	check(root.disable_3d, "covered world does not render behind the map")
	check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and not host._lmb_held, "opening releases the mouse and clears held attack")
	check(not host.hud.visible and not host.viewmodel.visible, "map hides HUD and held geometry")
	check(map.canvas.places.size() == 3 and map.canvas.places[0].visited and not map.canvas.places[1].visited, "printed and discovered places stay distinct")
	var canvas := map.canvas
	for point in [Vector2(-1024, -1024), Vector2(1024, 1024), Vector2(528, -764)]:
		check(canvas.screen_to_world(canvas.world_to_screen(point)).distance_to(point) < 0.01, "world/screen round trip %s" % point)
	check(canvas.world_to_screen(Vector2(0, -500)).y < canvas.world_to_screen(Vector2(0, 500)).y, "north is up")
	var click_point := canvas.world_to_screen(Vector2(100, 200))
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT; click.position = click_point; click.pressed = true
	canvas._gui_input(click)
	click.pressed = false; canvas._gui_input(click)
	check(canvas.destination.distance_to(Vector2(100, 200)) < 0.01, "map click places a destination through GUI input")
	var repeat := InputEventKey.new(); repeat.keycode = KEY_M; repeat.pressed = true; repeat.echo = true
	map._input(repeat)
	check(map.is_open, "held M does not repeatedly toggle the map")
	canvas.zoom_at(4.0, canvas.size * 0.5)
	var anchor := canvas.size * 0.53
	var before := canvas.screen_to_world(anchor)
	canvas.zoom_at(1.25, anchor)
	check(before.distance_to(canvas.screen_to_world(anchor)) < 0.01, "cursor-centred zoom preserves the map point")
	canvas.zoom_at(100, canvas.size * 0.5)
	check(canvas.zoom == 6, "zoom has a bounded maximum")
	canvas.center = Vector2(100000, -100000); canvas._clamp_center()
	check(canvas.bounds.has_point(canvas.center), "panning cannot lose the valley")
	canvas.fit_valley()
	check(canvas.zoom == 1 and canvas.center == Vector2.ZERO, "Fit valley resets zoom and pan")
	canvas.locate_player()
	check(canvas.zoom >= 2, "Find me zooms towards the player")
	map.set_destination(Vector2(400, -600))
	check(map.to_dict().destination == [400.0, -600.0] and canvas.destination == Vector2(400, -600), "destination serializes in world metres")
	map.restore({"destination": ["bad", 1]})
	check(map.to_dict().is_empty(), "malformed destination is ignored")
	map.restore({"destination": [99999, 0]})
	check(map.to_dict().is_empty(), "out-of-bounds destination is ignored")
	map.set_destination(Vector2(400, -600))
	var saved := JSON.parse_string(JSON.stringify(map.to_dict())) as Dictionary
	map.clear_destination(); map.restore(saved); map._refresh()
	check(canvas.destination == Vector2(400, -600), "destination survives a JSON save round trip")
	map.set_destination(Vector2(5000, 5000))
	check(canvas.destination == Vector2(400, -600), "clicks outside the playable map cannot set a pin")
	key(map, KEY_ESCAPE)
	check(not map.is_open and not paused and not host.player.ui_open and Input.mouse_mode == original_mouse, "Escape restores play and mouse ownership")
	check(root.disable_3d == original_3d, "closing restores the previous 3D rendering policy")
	check(host.hud.visible and host.viewmodel.visible, "closing restores previously visible UI and geometry")
	host.gear.open(); key(map, KEY_M)
	check(map.is_open and host.gear.is_open and not host.gear.visible, "map suspends an open inventory")
	key(map, KEY_M)
	check(host.gear.visible and host.gear.is_open and host.player.ui_open, "M returns to the suspended inventory")
	host.gear.close(); map.open(); key(map, KEY_TAB)
	check(host.gear.is_open and not map.is_open and not paused, "Tab switches from the map to inventory")
	host.gear.close()
	host.player.dead = true; key(map, KEY_M)
	check(not map.is_open, "map does not steal M from the death screen")
	host.player.dead = false; host.player.struggling = true; map.open()
	check(not map.is_open, "map is unavailable during a struggle")
	host.player.struggling = false; host._sl_on = true; map.open()
	check(not map.is_open, "map is unavailable while asleep")
	host._sl_on = false; host.player.ui_open = true; map.open()
	check(not map.is_open, "map respects other modal owners")
	host.player.ui_open = false
	var sled := Snowmobile.new(); host.player.riding = sled
	sled.throttle = 1; sled.preload_in = 1; sled._preload_t = 0.4
	map.open()
	check(sled.throttle == 0 and sled.preload_in == 0 and sled._preload_t == 0 and paused, "snowmobile throttle and stored suspension jump clear before pausing")
	map.close(); host.player.riding = null; sled.free()
	map.open(); host.pause_menu._quit()
	check(host.pause_menu._quit_confirm.visible and not map.visible and paused, "OS quit confirmation covers the map")
	key(map, KEY_M)
	check(map.is_open, "hidden map cannot consume quit-prompt keys")
	host.pause_menu._cancel_quit()
	check(map.visible and map.is_open and paused, "cancel quit restores the paused map")
	map.close()
	check(not paused and not host.player.ui_open, "closing after quit cancellation restores gameplay")
	map.open(); map.canvas.fit_valley()
	for dimensions: Vector2i in [Vector2i(1024, 768), Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(3840, 2160)]:
		root.size = dimensions
		for frame in 6: await process_frame
		check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(map._column.get_global_rect()) and map.canvas.size.y >= 180, "layout fits %s" % dimensions)
		if OS.get_cmdline_user_args().has("capture"):
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute("res://shots/map-review")
			root.get_texture().get_image().save_png("res://shots/map-review/map-%dx%d.png" % [dimensions.x, dimensions.y])
	map.close()
	var actor := host.player; var overlay := host.hud; var model := host.viewmodel
	host.queue_free(); await process_frame
	actor.free(); overlay.free(); model.free()
	print("FIELD_MAP_TEST checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
