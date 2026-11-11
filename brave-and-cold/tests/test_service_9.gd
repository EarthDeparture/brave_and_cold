extends SceneTree
## Regression through the item spawner, the live firing path, and the sampled reload poses.

var failures := 0
var checks := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print("PASS " if ok else "FAIL ", label)


func frames(n: int) -> void:
	for i in n: await process_frame


func capture(name: String) -> void:
	await frames(3)
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path("res://../shots/service_9_" + name + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, "capture " + name)


func run() -> void:
	create_timer(150.0).timeout.connect(func() -> void: print("FAIL Service 9 timeout"); quit(2))
	SaveGame.pending = {}
	var w: Node3D = load("res://world/game_world.gd").new()
	root.add_child(w)
	for i in 1400:
		if w.opening != null and w.hud != null and w.pop != null and w.viewmodel != null: break
		await process_frame
	if w.viewmodel == null or w.fire_lookout == null:
		check(false, "world and viewmodel loaded")
		quit(1)
		return
	w.out_path = ""
	w.player.position = w.fire_lookout.to_global(Vector3(-2.0, FireLookout.DECK_Y + w.player.eye_h, 2.8))
	await frames(5)
	var spawner := ItemSpawner.new()
	spawner.world = w
	spawner.player = w.player
	w.add_child(spawner)
	spawner.give(RifleDB.PISTOL, 1)
	spawner.give(RifleDB.PISTOL_MODERATOR, 1)
	w.inv.add("ammo", 20)
	var iv: Inventory = w.inv
	iv.use(RifleDB.PISTOL)
	w.gear_hands(true)
	var vm: Viewmodel = w.viewmodel
	await create_timer(0.65).timeout
	check(iv.count("rifle") == 0 and iv.firearm_id() == RifleDB.PISTOL, "admin pistol equips without a rifle")
	check(vm._rifle.pistol_motion != null and iv.firearm_loaded() == 0, "pistol art loaded and magazine starts empty")
	vm.freeze_t = 0.0
	w.player.aim_k = 1.0
	vm._process(0.0)
	var gun_space := vm._rifle.global_transform.affine_inverse()
	var sk := vm._right.skeleton
	var thumb := gun_space * (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("thumb_03")).origin)
	var index := gun_space * (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("index_03")).origin)
	check(maxf(thumb.y, index.y) + 0.009 < vm._rifle.aim_height(), "thumb and indexed finger clear the sights")
	vm.freeze_t = -1.0
	w.player.aim_k = 0.0
	w._shoot()
	check(iv.count("ammo") == 20 and w.audio.last_report.is_empty(), "rifle ammo cannot fire the pistol")
	check(RifleDB.fits(RifleDB.PISTOL, RifleDB.PISTOL_MODERATOR) and not RifleDB.fits(RifleDB.PISTOL, "muzzle_moderator"), "pistol and rifle suppressor mounts are distinct")
	spawner.give("ammo_9mm", 25)
	vm._fire_t = -1.0
	w._start_reload()
	check(vm._weapon_clip == "reload_empty" and w._reload_t > 0.0, "empty reload starts the pistol animation")
	var art := vm._rifle
	art.pistol_empty = true
	art.sample("reload_empty", 0.0)
	var seated := art.socket_transform("MagazineHand").origin
	art.sample("reload_empty", ServicePistolMotion.OUT_S)
	check(art.socket_transform("MagazineHand").origin.distance_to(seated) > 0.09, "magazine withdraws from the grip")
	var slide_rear := art.pistol_motion.slide.position
	art.sample("reload_empty", ServicePistolMotion.EMPTY_S)
	check(slide_rear.distance_to(art.pistol_motion.slide.position) > 0.028, "slide drops at the end of the empty reload")
	w._reload_update(3.0)
	vm.cancel_weapon_clip()
	check(iv.firearm_loaded() == 10 and iv.count("ammo_9mm") == 25, "reload seats a 10-round magazine from 9 mm supply")
	w._shoot()
	check(iv.firearm_loaded() == 9 and iv.count("ammo_9mm") == 24 and iv.count("ammo") == 20, "open shot spends one 9 mm round")
	check(w.audio.last_report.get("blast") == "pistol" and w.audio.last_report.get("layers", [])[0].begins_with("blast_pistol_"), "open shot uses the pistol report")
	var velocity: Vector3 = w.bullets.back()["v"]
	check(is_equal_approx(velocity.length(), 305.0), "pistol bullet uses sidearm velocity")
	vm._fire_t = -1.0
	w._start_reload()
	check(vm._weapon_clip == "reload_tactical", "partial magazine selects the tactical animation")
	w.gear_hands(false)
	w._reload_update(3.0)
	check(iv.firearm_loaded() == 9 and vm._weapon_clip == "", "lowering cancels reload without changing rounds")
	w.gear_hands(true)
	check(iv.fit_attachment(RifleDB.PISTOL, "muzzle", RifleDB.PISTOL_MODERATOR) == "", "fitted the supplied pistol suppressor")
	await frames(10)
	iv.set_firearm_loaded(1)
	w._shoot()
	check(iv.firearm_loaded() == 0 and w.audio.last_report.get("layers") == ["suppressed/pistol"] and w._flash_mult(RifleDB.PISTOL) == 0.0, "suppressed last round uses the recording and empties the magazine")
	art.pistol_empty = true
	art.sample("idle", 0.0)
	var locked := art.pistol_motion.slide.position
	art.pistol_empty = false
	art.sample("idle", 0.0)
	check(locked.distance_to(art.pistol_motion.slide.position) > 0.028, "empty slide remains locked back")
	var saved := iv.state_of(RifleDB.PISTOL)
	var copy := Inventory.new()
	copy.add(RifleDB.PISTOL, 1, [saved])
	check(copy.state_of(RifleDB.PISTOL) == saved, "the portable item state preserves muzzle fit and loaded rounds")

	if "service_9_capture" in OS.get_cmdline_user_args():
		w.player.frozen = true
		w.clock.hour = 12.0
		vm.freeze_t = 0.0
		vm._fire_t = -1.0
		vm._equip = 1.0
		iv.set_firearm_loaded(8)
		w.aim_override = false
		w.player.aim_k = 0.0
		await capture("ready")
		w.aim_override = true
		w.player.aim_k = 1.0
		await capture("aim")
		w.aim_override = false
		w.player.aim_k = 0.0
		iv.add("work_gloves", 1)
		iv.use("work_gloves")
		vm.play_weapon_clip("reload_tactical")
		vm._weapon_clip_t = 1.41
		await capture("reload")
	vm.cancel_weapon_clip()
	iv.set_firearm_loaded(3)
	var carried := iv.state_of(RifleDB.PISTOL)
	w.drop_item(RifleDB.PISTOL, 1)
	var pickup: ItemPickup
	for node in get_nodes_in_group("pickups"):
		if node is ItemPickup and node.id == RifleDB.PISTOL:
			pickup = node
			break
	check(pickup != null and pickup.states == [carried] and not w.rifle_up, "dropping preserves pistol state and lowers the weapon")
	if pickup != null:
		w.take_pickup(pickup)
		check(iv.state_of(RifleDB.PISTOL) == carried, "recovering the dropped pistol restores its loaded rounds and suppressor")
	w.queue_free()
	await frames(2)
	print("SERVICE_9_TEST checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
