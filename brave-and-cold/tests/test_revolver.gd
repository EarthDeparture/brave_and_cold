extends SceneTree
## Exercise the revolver through the same live world, inventory and viewmodel as the Service 9.

var failures := 0
var checks := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print("PASS " if ok else "FAIL ", label)


func run() -> void:
	create_timer(180.0).timeout.connect(func() -> void: quit(2))
	SaveGame.pending = {}
	var game: Node3D = load("res://world/game_world.gd").new()
	root.add_child(game)
	while not game.built:
		await process_frame
	var player: Player = game.player
	player.frozen = true
	game.instant_bullets = false
	var inv: Inventory = game.inv
	var vm: Viewmodel = game.viewmodel
	var rid := RifleDB.REVOLVER
	game.dev._revolver_kit()
	check(inv.firearm_id() == rid and inv.sidearm_id() == rid and inv.count("ammo_357") == 36,
		"The Admin kit equips the revolver and gives its own ammunition")
	inv.add(RifleDB.PISTOL)
	inv.add("ammo_9mm", 12)
	inv.use("service_9")
	check(inv.sidearm_id() == RifleDB.PISTOL and inv.stacks().any(func(item: Dictionary) -> bool: return item.id == rid),
		"Equipping one sidearm puts the other in the backpack")
	inv.use(rid)
	game._update_viewmodel()
	vm.equip_weapon(rid)
	vm.raise_now("rifle")
	vm._equip = 1.0
	check(vm._rifle.revolver_motion != null and inv.firearm_loaded() == 0 and not RifleDB.ids().has(rid),
		"The new weapon has its own revolver model and starts empty")
	check(not RifleDB.fits(rid, RifleDB.PISTOL_MODERATOR) and not RifleDB.fits(rid, "muzzle_moderator")
		and not inv.attachment_change_reason(rid, "muzzle", RifleDB.PISTOL_MODERATOR, true).is_empty(),
		"Suppressors and other attachments are blocked at the compatibility and inventory layers")
	check(Inventory.weight_of("ammo_357") > Inventory.weight_of("ammo_9mm"), ".357 ammunition has a higher per-round carry weight")
	game._shoot()
	check(inv.count("ammo_9mm") == 12 and inv.count("ammo_357") == 36 and game.audio.last_report.is_empty(),
		"An empty chamber clicks and leaves both ammo pools alone")
	vm._fire_t = -1.0
	game._start_reload()
	game._reload_update(.56)
	vm._process(0.0)
	var motion := vm._rifle.revolver_motion
	check(game._reload_t > 0.0 and motion.yoke.rotation.z > 1.0 and inv.firearm_loaded() == 0,
		"The player can see the cylinder swing out before loading")
	game._reload_update(.85)
	check(inv.firearm_loaded() == 1, "Only the first visibly seated round has been committed")
	player.ui_open = true
	game._reload_update(.10)
	player.ui_open = false
	check(game._reload_t == 0.0 and inv.firearm_loaded() == 1 and inv.count("ammo_357") == 36,
		"Interrupting reload retains seated rounds without spending or duplicating ammunition")
	game._start_reload()
	game._reload_update(5.0)
	check(inv.firearm_loaded() == 6 and vm.revolver_reload_t < 0.0, "Completing reload fills six chambers and latches the cylinder")
	game._shoot()
	check(inv.firearm_loaded() == 5 and inv.count("ammo_357") == 35 and inv.count("ammo_9mm") == 12
		and inv.revolver_cylinder.chambers.count(RevolverCylinder.SPENT) == 1,
		"A shot leaves a spent case, uses one .357 round, and never uses 9 mm")
	check(game.audio.last_report.get("blast") == "revolver_357" and game.audio.last_report.layers[0].begins_with("blast_revolver_357_"),
		"The revolver uses its own unsuppressed report")
	var round_data: Dictionary = game.bullets.back()
	check(is_equal_approx((round_data.v as Vector3).length(), 390.0) and is_equal_approx(float(round_data.damage), 84.0),
		"The configured .357 ballistics reach the live projectile")
	vm._fire_t = -1.0
	game._start_reload()
	game._reload_update(.90)
	check(inv.firearm_loaded() == 5 and not inv.revolver_cylinder.chambers.has(RevolverCylinder.SPENT),
		"Partial reload ejects spent cases and preserves live rounds")
	game._reload_update(5.0)
	check(inv.firearm_loaded() == 6, "A partial reload tops off the one open chamber")

	if "revolver_capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await capture(game, vm, rid)
		game._reload_t = 0.0
		vm.revolver_reload_t = -1.0

	var saved := inv.state_of(rid)
	game.drop_item(rid, 1)
	var pickup: ItemPickup
	for node in get_nodes_in_group("pickups"):
		if node is ItemPickup and node.id == rid: pickup = node
	check(pickup != null and pickup.states[0] == saved, "Dropped weapon carries its exact cylinder state")
	if pickup != null:
		game.take_pickup(pickup)
		check(inv.state_of(rid) == saved, "Picking it back up preserves cylinder state")
	var chest := StorageChest.new()
	game.add_child(chest)
	game.chest_put(chest, rid, 1)
	game.chest_take(chest, rid, 1)
	check(inv.state_of(rid) == saved, "Storage transfer preserves cylinder state")
	inv.use(rid)
	var snapshot: Dictionary = game._save_data().duplicate(true)
	inv.set_firearm_loaded(0)
	game._apply_save(snapshot)
	check(game.inv.state_of(rid) == saved and game.inv.sidearm_id() == rid, "Save restore keeps the chambers and selected holster")
	inv = game.inv
	var spare := RevolverCylinder.normalize({}, 2)
	inv.add(rid, 1, [{"cylinder": spare}])
	check(inv.cycle_spare(rid) and inv.state_of(rid).cylinder == spare and inv.state_of(rid, 1) == saved,
		"Two copies keep independent cylinder contents")
	inv.revolver_cylinder = RevolverCylinder.normalize({"next": 0, "chambers": [0, 1, 0, 0, 0, 0]})
	var ammo_before := inv.count("ammo_357")
	game._shoot()
	check(inv.revolver_cylinder.next == 1 and inv.count("ammo_357") == ammo_before,
		"A dry pull indexes past an empty chamber without touching a live round")
	game._shoot()
	check(inv.revolver_cylinder.chambers[1] == RevolverCylinder.SPENT and inv.count("ammo_357") == ammo_before - 1,
		"The next pull fires the live chamber")
	print("REVOLVER_TEST checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func capture(game: Node3D, vm: Viewmodel, rid: String) -> void:
	root.size = Vector2i(1440, 900)
	game.hud.hide()
	game.player.aim_k = 0.0
	vm.freeze_t = 0.0
	vm.equip_weapon(rid)
	vm.raise_now("rifle")
	vm._equip = 1.0
	await shot("ready")
	game.inv.set_firearm_loaded(1)
	vm._fire_t = -1.0
	game._start_reload()
	# During the capture, sample the presentation directly so the reload frame remains stable.
	game._reload_t = 0.0
	vm.revolver_state = game.inv.revolver_cylinder
	vm.revolver_reload_rounds = 5
	vm.revolver_load_index = 1
	vm.revolver_reload_t = 1.20
	await shot("reload")
	vm.revolver_reload_t = -1.0
	vm.freeze_t = -1.0


func shot(tag: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path("res://../shots/revolver_" + tag + ".png")
	print("REVOLVER_CAPTURE ", tag, " ", root.get_texture().get_image().save_png(path))
