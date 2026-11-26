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
	for c in ["idle", "shamble", "chase", "attack", "hit", "bash", "death", "dormant", "rise", "turn_l", "turn_r", "crawl", "feed"]:
		ok = ok and z.anim.has_animation(c)
	check(ok, "all 13 infected clips imported")
	var loops := true
	for c in Zombie.V3_LOOPS:
		loops = loops and z.anim.get_animation(c).loop_mode == Animation.LOOP_LINEAR
	check(loops and z.anim.get_animation("rise").loop_mode == Animation.LOOP_NONE, "cycles loop (crawl, turns, feed, dormant ...), one-shots hold")
	check(absf(z.anim.get_animation("shamble").length - 36.0 / 30.0) < 0.01, "clips run at the authored 30 fps (shamble %.3f s)" % z.anim.get_animation("shamble").length)
	var variants := {}
	for i in 8:
		var zi: Zombie = w._add_zombie(pp + Vector3(3 + i, 0, 0), 4500 + i)
		zi.set_process(false)
		variants[zi._model.scene_file_path] = true
	check(variants.size() >= 3, "spawns cover several wardrobe variants (%d)" % variants.size())
	var bones_ok := true
	for v in Zombie.V3_VARIANTS:
		var inst: Node3D = (load(Zombie.MODEL_V3 % v) as PackedScene).instantiate()
		var sk3: Skeleton3D = inst.find_children("*", "Skeleton3D", true, false)[0]
		if sk3.get_bone_count() != 24 or sk3.find_bone("neutral_bone") >= 0: bones_ok = false; print("  variant ", v, " bones ", sk3.get_bone_count())
		inst.free()
	check(bones_ok, "every variant is fully weighted: 24 bones, no exporter 'neutral_bone' (unweighted islands hang still)")
	# clip picks follow the state and the real travel speed
	z.speed_now = 0.0; z._gait_speed = -1.0; z._animate(0.1)
	check(z.clip == "idle", "standing still: idle (%s)" % z.clip)
	z.state = Zombie.State.INVESTIGATE; z.speed_now = 1.2; z._animate(0.3)
	check(z.clip == "shamble" and absf(z.anim.speed_scale - 1.2 / 0.78) < 0.02, "walking: shamble at travel / clip speed (x%.2f)" % z.anim.speed_scale)
	z.state = Zombie.State.CHASE; z.speed_now = 2.4; z._animate(0.3)
	check(z.clip == "chase" and absf(z.anim.speed_scale - 1.2) < 0.02, "chasing fast: chase (x%.2f)" % z.anim.speed_scale)
	z.speed_now = 0.1; z._animate(0.3)
	check(z.anim.speed_scale >= 0.15 - 0.001, "a crawl-slow wade never drops the playback under 0.15 (x%.2f)" % z.anim.speed_scale)
	# turning on the spot: steps round, capped so the boots can follow; walking turns capped too
	z.state = Zombie.State.IDLE; z.speed_now = 0.0; z._v3_last_yaw = z.rotation.y; z.turn_rate = 0.0
	var y0 := z.rotation.y
	for i in 12:
		z._face(z.global_position + Vector3(sin(y0), 0, cos(y0)) * 5.0, 1.0 / 30.0, 6.0)   # target straight behind
		z._animate(1.0 / 30.0)
	var turned := absf(wrapf(z.rotation.y - y0, -PI, PI))
	check(z.clip in ["turn_l", "turn_r"], "standing, turning: it steps round (%s, %.2f rad/s)" % [z.clip, z.turn_rate])
	check(turned <= Zombie.V3_TURN_W * 2.5 * 12.0 / 30.0 + 0.01 and turned > 0.2, "standing turn is capped to what the steps carry (%.2f rad in 0.4 s)" % turned)
	z.speed_now = 1.0; y0 = z.rotation.y
	z._face(z.global_position + Vector3(sin(y0), 0, cos(y0)) * 5.0, 0.1, 10.0)
	check(absf(wrapf(z.rotation.y - y0, -PI, PI)) <= Zombie.V3_YAW_WALK * 0.1 + 0.001, "a walking turn is capped (%.2f rad in 0.1 s)" % absf(wrapf(z.rotation.y - y0, -PI, PI)))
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
	# legless crawler drags itself through the crawl clip, model not tipped by hand
	var cr: Zombie = w._add_zombie(pp + Vector3(0, 0, -10), 4801)
	cr.set_process(false)
	cr._make_crawler(); cr.speed_now = 0.19; cr._animate(0.2)
	check(cr.clip == "crawl" and cr._model.rotation.length() < 0.001 and absf(cr.anim.speed_scale - 1.0) < 0.05, "a crawler drags itself by the arms (%s x%.2f)" % [cr.clip, cr.anim.speed_scale])
	# shadows only up close
	z.global_position = w.player.position + Vector3(10, 0, 0); z._process(1.0 / 60.0)
	var near_on := z._shadow_on
	z.global_position = w.player.position + Vector3(45, 0, 0); z._process(1.0 / 60.0)
	check(near_on and not z._shadow_on, "infected cast shadows inside %d m only" % int(Zombie.SHADOW_M))
	# death clip, corpse on the floor
	z.global_position = pp; z.hit(1000.0, w.player.position)
	for i in 120: z._process(1.0 / 60.0)
	# W25 S15: the death clip's hit, then onto its front (rise backwards), then the sleeper's lying pose
	for i in 120: z._process(1.0 / 60.0)
	check(z.is_dead() and z.clip == "dormant" and z._corpse_t < 0.0 and z._model.position.is_finite() and z._model.position.y <= Zombie.CORPSE_LIFT_MAX + 0.001, "dies: the hit, a fall onto its front, then lies like a sleeper (%s)" % z.clip)
	# far crowd: the proxy carries a parka mask (COLOR.a) and the shader re-tints it per instance
	var pm: Mesh = w.pop._mm.multimesh.mesh
	var cols: PackedColorArray = pm.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var masked := 0
	for c in cols:
		if c.a > 0.5: masked += 1
	check(bool(w.pop._pmat.get_shader_parameter("retint")) and masked > cols.size() / 5 and masked < cols.size(), "far proxy: parka mask on %d / %d verts, per-instance wardrobe colours on" % [masked, cols.size()])
	# the old worker path still works when v3 is off
	Zombie.use_v3 = false
	var o: Zombie = w._new_zombie(pp + Vector3(0, 0, -6), 4701)   # a fresh node (the pool is full of v3 since W23)
	Zombie.use_v3 = true
	o.set_process(false)
	check(not o.v3 and o._skin.get_bone_count() == 13, "use_v3 = false still spawns the old worker")
	# feeding: an idle infected smells a kill, shambles over, kneels to feed; distracted; leaves when it is gone
	var kill := Node3D.new()
	w.add_child(kill)
	var kp := pp + Vector3(-8, 0, 14)
	kp.y = w._ground(kp.x, kp.z).y
	kill.global_position = kp
	kill.add_to_group("carcasses")
	var f: Zombie = w._add_zombie(kp + Vector3(7, 0, 0), 4801)
	f.set_process(false)
	f.global_position.y = w._ground(f.global_position.x, f.global_position.z).y
	# (real frames: beyond 60 m the AI ticks on every 6th engine frame, which a bare loop never advances)
	for i in 2400:
		await process_frame
		f._process(1.0 / 60.0)
		if f.feeding: break
	var fd := Vector2(f.global_position.x - kp.x, f.global_position.z - kp.z).length()
	check(f.feeding and f.state == Zombie.State.IDLE and absf(fd - Zombie.FEED_REACH) < 0.35, "it smells a kill and kneels at it (%.2f m off)" % fd)
	for i in 40:
		await process_frame
		f._process(1.0 / 60.0)
	check(f.clip == "feed", "and feeds through the feed clip (%s)" % f.clip)
	f.on_noise(f.global_position + Vector3(9, 0, 0), 12.0, null)
	check(f.feeding, "a quiet noise 9 m off does not lift its head")
	for i in 1500:
		await process_frame
		f._process(1.0 / 60.0)
	check(not f.feeding and not Carcass.has_meat(kill), "it eats the meat (a 1-portion kill) and gets up again")
	f.on_noise(f.global_position + Vector3(2, 0, 0), 12.0, null)
	check(f.state == Zombie.State.INVESTIGATE, "fed and up, it hears normally again")
	print("INFECTED_V3_TEST checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
