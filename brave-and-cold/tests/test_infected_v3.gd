extends SceneTree
## Infected v3: skinned winter civilians with authored clips replace the old worker for every spawn; the clip picked
## follows the AI state; playback follows travel; sleepers lie face down and get up; shadows only up close.
var checks := 0
var failures := 0
var w: Node3D
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func frames(n: int) -> void:
	for i in n: await process_frame

func run() -> void:
	create_timer(240).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(20261104)
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and w.world_events != null: break
	w.out_path = ""; w.player.god = true
	w.pop.set_process(false)
	var pp: Vector3 = w.player.global_position + Vector3(50, 0, 50)
	pp.y = w._ground(pp.x, pp.z).y
	var z: Zombie = w._add_zombie(pp, 4401)
	z.set_process(false)
	check(z.v3 and z.anim != null and z._skin != null and z._skin.get_bone_count() == 24, "pooled infected are the v3 civilians (24 bones, clips)")
	var ok := true
	for c in ["idle", "shamble", "chase", "attack", "hit", "bash", "death", "dormant", "rise"]:
		ok = ok and z.anim.has_animation(c)
	check(ok, "all 9 infected clips imported")
	check(absf(z.anim.get_animation("shamble").length - 36.0 / 30.0) < 0.01, "clips run at the authored 30 fps (shamble %.3f s)" % z.anim.get_animation("shamble").length)
	var variants := {}
	for i in 8:
		var zi: Zombie = w._add_zombie(pp + Vector3(3 + i, 0, 0), 4500 + i)
		zi.set_process(false)
		variants[zi._model.scene_file_path] = true
	check(variants.size() >= 3, "spawns cover several wardrobe variants (%d)" % variants.size())
	# clip picks follow the state and the real travel speed
	z.speed_now = 0.0; z._gait_speed = -1.0; z._animate(0.1)
	check(z.clip == "idle", "standing still: idle (%s)" % z.clip)
	z.state = Zombie.State.INVESTIGATE; z.speed_now = 1.2; z._animate(0.3)
	check(z.clip == "shamble" and absf(z.anim.speed_scale - 1.2 / 0.78) < 0.02, "walking: shamble at travel / clip speed (x%.2f)" % z.anim.speed_scale)
	z.state = Zombie.State.CHASE; z.speed_now = 2.4; z._animate(0.3)
	check(z.clip == "chase" and absf(z.anim.speed_scale - 1.2) < 0.02, "chasing fast: chase (x%.2f)" % z.anim.speed_scale)
	z.speed_now = 0.1; z._animate(0.3)
	check(z.anim.speed_scale >= 0.15 - 0.001, "a crawl-slow wade never drops the playback under 0.15 (x%.2f)" % z.anim.speed_scale)
	z.hit(10.0, w.player.position)
	check(z.clip == "hit", "a hit plays the stagger (%s)" % z.clip)
	# sleeper: face down, rises without turning
	var s: Zombie = w._add_zombie(pp + Vector3(0, 0, 6), 4601)
	s.set_process(false)
	s.activate(pp + Vector3(0, 0, 6), 4601, Zombie.Kind.SLEEPER)
	check(s.state == Zombie.State.SLEEP and s.clip == "dormant" and s._model.rotation.length() < 0.001, "a sleeper lies face down through its clip (model not tipped by hand)")
	var yaw := s.rotation.y
	s._target = s.global_position + Vector3(5, 0, 5)
	s._wake()
	for i in 30: s._process(1.0 / 60.0)
	check(s.clip == "rise" and absf(wrapf(s.rotation.y - yaw, -PI, PI)) < 0.001, "woken, it gets up (rise) without sweeping round on the ground")
	for i in 150: s._process(1.0 / 60.0)
	check(s.clip != "rise" and s.state != Zombie.State.SLEEP, "after 1.8 s it is up and moving on (%s)" % s.clip)
	# shadows only up close
	z.global_position = w.player.position + Vector3(10, 0, 0); z._process(1.0 / 60.0)
	var near_on := z._shadow_on
	z.global_position = w.player.position + Vector3(45, 0, 0); z._process(1.0 / 60.0)
	check(near_on and not z._shadow_on, "infected cast shadows inside %d m only" % int(Zombie.SHADOW_M))
	# death clip, corpse on the floor
	z.global_position = pp; z.hit(1000.0, w.player.position)
	for i in 120: z._process(1.0 / 60.0)
	check(z.is_dead() and z.clip == "death" and z._model.position.is_finite(), "dies through the death clip and settles")
	# the old worker path still works when v3 is off
	Zombie.use_v3 = false
	var o: Zombie = w._add_zombie(pp + Vector3(0, 0, -6), 4701)
	Zombie.use_v3 = true
	o.set_process(false)
	check(not o.v3 and o._skin.get_bone_count() == 13, "use_v3 = false still spawns the old worker")
	print("INFECTED_V3_TEST checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
