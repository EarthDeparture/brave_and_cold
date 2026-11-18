extends SceneTree
## Exercise the real scene reload and normal save entry point without touching a player's save.

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _ready_world() -> Node3D:
	while current_scene == null or not bool(current_scene.get("built")) or not current_scene.player._ready_ground:
		await process_frame
	return current_scene as Node3D


func run() -> void:
	create_timer(210).timeout.connect(func() -> void: quit(2))
	SaveGame.admin_checkpoint = {}
	SaveGame.pending = {}
	change_scene_to_file("res://world/game_world.tscn")
	var game := await _ready_world()
	Settings.dev_menu = true
	var admin: DevMenu = game.dev
	admin.open()
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	tab.pressed = true
	root.push_input(tab)
	check(admin.is_mouse_look() and not game.player.admin_cursor and not game.gear.is_open, "Tab switches Admin to mouse-look without opening Gear")
	root.push_input(tab)
	check(not admin.is_mouse_look() and game.player.admin_cursor, "Tab returns to menu controls")
	var inv: Inventory = game.inv
	var spawner := admin.spawner
	var hangar: OutpostHQ = game.outpost.hangar
	var p: Vector3 = hangar.to_global(Vector3(4.1, 1.30, 6.45))
	game.player.position = p + Vector3.UP * game.player.eye_h
	game.player.reset_jump()
	check("Walk surface" in AdminProbe.inspect(game), "Inspection includes the walk surface and game prompt")
	check(game.save_game(), "Writes a baseline to the isolated test save")
	var baseline := FileAccess.get_file_as_string(SaveGame.path())
	var before := inv.count("beans")
	admin._show_tab("ITEMS")
	spawner.select_item("beans")
	check(inv.count("beans") == before, "Selecting an item has no spawn side effect")
	spawner.set_qty(2)
	spawner._spawn.pressed.emit()
	check(inv.count("beans") == before + 2, "Spawn button adds the selected quantity")
	spawner._search.text = "service 9"
	check(spawner.matches().has("ammo_9mm"), "Search includes the firearm's ammunition")
	check(admin._begin_session(), "Begins a test session on an elevated surface")
	var saved_beans := inv.count("beans")
	spawner.at_feet = true
	spawner.give("beans", 1)
	var dropped := get_nodes_in_group("pickups").back() as ItemPickup
	check(dropped != null and absf(dropped.global_position.y - p.y) < .02, "Spawn at feet uses the hangar deck")
	var stock: Dictionary = SaveGame.admin_checkpoint.inv.counts
	inv.add("beans", 100)
	check(int(stock.get("beans", 0)) == saved_beans, "Checkpoint inventory is independent from the live test")
	check(not game.save_game() and not SaveGame.write({"would_overwrite": true}), "Both save entry points reject test writes")
	check(FileAccess.get_file_as_string(SaveGame.path()) == baseline, "Test actions preserve the saved bytes")
	admin._toggle_clock(true)
	var elapsed: float = game.clock.total_game_s
	await create_timer(.25).timeout
	check(is_equal_approx(elapsed, game.clock.total_game_s), "Freeze clock stops actual elapsed story time")
	admin._reset_overrides()
	admin._prepare_setup("Service 9 reload • bare muzzle")
	check(inv.firearm_id() == RifleDB.PISTOL and inv.firearm_loaded() == 0 and inv.state_of(RifleDB.PISTOL).fit.get("muzzle", "") == "",
		"Bare Service 9 setup equips an empty pistol")
	admin._prepare_setup("Service 9 reload • suppressed")
	check(inv.firearm_loaded() == 0 and inv.state_of(RifleDB.PISTOL).fit.get("muzzle", "") == RifleDB.PISTOL_MODERATOR,
		"Suppressed Service 9 setup fits the correct part")
	admin._prepare_setup("Northwind boarding drill")
	check(not hangar.boarding._active and not hangar.boarding._knocked_down.has(true), "Hangar setup resets the training targets")
	admin._prepare_setup("Lookout battery recovery")
	var state: LookoutAssignment = game.opening_state
	check(not state.grid_alive() and state.repair_stage == 2 and is_zero_approx(state.battery_wh), "Battery setup starts at 0% with the transfer ready to verify")
	game.opening.verify_relay()
	state.advance_to(state.last_s + 1800.0, 0.0)
	check(state.repair_stage == 3 and state.battery_wh > 0.0, "Verification allows the depleted reserve to charge")
	admin._restore_session(false)
	game = await _ready_world()
	check(game.inv.count("beans") == saved_beans and not game.save_game(), "Restore recovers checkpoint inventory and keeps test mode active")
	check(absf(game.player.position.y - game.player.eye_h - p.y) < .08, "Restore returns the player to the elevated deck")
	(game.dev as DevMenu)._restore_session(true)
	game = await _ready_world()
	check(SaveGame.admin_checkpoint.is_empty() and FileAccess.get_file_as_string(SaveGame.path()) == baseline,
		"Restore and end reenables saves without writing over the original file")
	check(game.save_game(), "Normal save works after ending the test")
	print("ADMIN_TEST failures=", failures)
	quit(1 if failures else 0)
