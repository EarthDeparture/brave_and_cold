extends SceneTree
var w: Node3D
var capture_cam:Camera3D
func _initialize() -> void: call_deferred("run")
func frames(count: int) -> void:
	for frame in count: await process_frame
	await RenderingServer.frame_post_draw
func camera(eye: Vector3, target: Vector3) -> void:
	w.player.position = eye; w.player._ready_ground = true
	w.player.cam.position = Vector3.ZERO; w.player.cam.look_at(target); w.player.cam.fov = 53
	w.player.yaw = w.player.cam.rotation.y; w.player.pitch = w.player.cam.rotation.x
	capture_cam.global_position=eye;capture_cam.look_at(target);capture_cam.make_current()
	w.terrain.set_camera(capture_cam)
func run() -> void:
	Engine.max_fps = 60; root.size = Vector2i(1920,1080); root.disable_3d = true
	SaveGame.pending = {}; seed(20261127)
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for frame in 3000:
		await process_frame
		if bool(w.get("built")): break
	if not w.built: quit(2); return
	w.out_path = ""; w._frames = 1000; w._autosave_t = -10000
	w.player.frozen = true; w.player.sim_on = false; w.player.god = true
	w.clock.time_scale = 0; w.clock.hour = 14; w.weather.lock_state(Weather.S.CLEAR)
	w.sky_rig.apply_hour(14); w.hud.hide(); w.viewmodel.hide()
	Settings.graphics = "quality"; Settings.render_res = "native"; Settings.aa = "msaa4"; Settings.apply_graphics(root)
	root.use_taa = true
	capture_cam=Camera3D.new();root.add_child(capture_cam);capture_cam.fov=53;capture_cam.far=4000
	root.disable_3d = false
	var point: Vector2 = w.outpost.world_xz(230,70)
	var origin: Vector3 = w._ground(point.x,point.y)
	print("VISUAL_ORIGIN ",origin," ACCESS ",w.medical_center.access)
	for i in 3:
		var zombie: Zombie = w._add_zombie(origin + Vector3((i-1)*1.8,0,0),90200+i)
		zombie.rotation.y = -.45
		var outfit: String = ["soldier","medic",""][i]
		var profile := MilitaryLoot.profile(zombie.position,outfit); profile.pack = i == 0
		zombie.set_meta("military_profile",profile); zombie.set_outfit(outfit); zombie.refresh_military_pack()
		zombie.anim.play("idle"); zombie.anim.advance(.1); zombie.set_process(false); zombie.set_physics_process(false)
	camera(origin + Vector3(4,2.1,6.8), origin + Vector3(0,1.1,0))
	DirAccess.make_dir_recursive_absolute("res://shots/military")
	await frames(120)
	root.get_texture().get_image().save_png("res://shots/military/airbase-uniforms.png")
	w.inv.counts.clear(); w.inv.extra.clear(); w.inv.add("military_backpack"); w.inv.use("military_backpack")
	for id: String in ["military_boots","military_parka","military_trousers","fever_tablets","outbreak_treatment","restorative_broth","matches","knife","bandage","antibiotics","antiseptic","cooking_pot","potato","carrot","reishi","clean_water","beans","tea_reishi","tea_birch","tinder","cordage","nails","rag","toque","sewing_kit","whetstone","flashlight","rose_hips","kale","beet","shallot","veg_soup","ammo","ammo_9mm"]:
		w.inv.add(id)
	w.gear.open(); await frames(5)
	root.get_texture().get_image().save_png("res://shots/military/inventory-first.png")
	w.gear._pscroll = 4; await frames(5)
	root.get_texture().get_image().save_png("res://shots/military/inventory-scrolled.png")
	w.gear.close()
	var i := 0
	for id: String in ["military_backpack","military_boots","military_parka","military_trousers","fever_tablets","outbreak_treatment","restorative_broth"]:
		var p: Vector3 = origin + Vector3((i%4-1.5)*1.0,0,3.0+(i/4)*1.3)
		p.y = w._ground_y(p.x,p.z)
		ItemPickup.spawn(w,id,1,p); i += 1
	camera(origin + Vector3(1.1,2.5,5.8),origin + Vector3(.3,0,3.5))
	await frames(50)
	root.get_texture().get_image().save_png("res://shots/military/ground-equipment.png")
	if OS.get_cmdline_user_args().has("ground_only"):
		print("MILITARY_GROUND_VISUAL complete");quit();return
	var corpse:Zombie=w._add_zombie(origin+Vector3(0,0,13),912991)
	var carrier:=MilitaryLoot.profile(corpse.position,"soldier");carrier.pack=true
	corpse.set_meta("military_profile",carrier);corpse.set_outfit("soldier");corpse.hp=0;corpse._die()
	corpse.set_meta("corpse_loot",{"military_backpack":1,"ammo":6,"military_boots":1});corpse.refresh_military_pack()
	w.player.position=corpse.position+Vector3.UP*w.player.eye_h
	w.gear._pscroll=0;w.gear.open();await frames(12)
	root.get_texture().get_image().save_png("res://shots/military/corpse-nearby.png")
	w.gear.close()
	var hospital:HillsideMedical=w.medical_center
	camera(hospital.to_global(Vector3(34,17,39)),hospital.to_global(Vector3(0,4.8,0)))
	await frames(90)
	root.get_texture().get_image().save_png("res://shots/military/hospital-exterior.png")
	camera(hospital.to_global(Vector3(18,10,-24)),hospital.to_global(Vector3(0,5,0)))
	await frames(50)
	root.get_texture().get_image().save_png("res://shots/military/hospital-entrance.png")
	camera(hospital.to_global(Vector3(-8,4.85,0)),hospital.to_global(Vector3(8,4.85,0)))
	await frames(50)
	root.get_texture().get_image().save_png("res://shots/military/hospital-interior.png")
	print("MILITARY_VISUAL screenshots=8")
	quit()
