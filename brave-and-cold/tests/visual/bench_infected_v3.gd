extends SceneTree
## Infected v3 crowd cost in the real world: 60 real Zombie nodes (AI + animation) around the player, chasing, in
## view; frame time v3 vs the old worker (use_v3 = false). 1920x1080, 300 warm frames each after 120 warmup.
var w: Node3D
func _initialize() -> void: call_deferred("run")
func frames(n: int) -> void:
	for i in n: await process_frame
func run() -> void:
	root.size = Vector2i(1920, 1080); SaveGame.pending = {}; seed(20261103)
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	w.out_path = ""; w.player.god = true; w.clock.hour = 12.0
	w.weather.set_state(0, true); w.weather.locked = true
	w.pop.set_process(false)
	for z in w.get("zombies"):
		if is_instance_valid(z): z.queue_free()
	var cb: Cabin = w.cabins[1]
	var p := cb.to_global(Vector3(0, 0, Cabin.HZ + 22.0))
	w.player.place(p.x, p.z)
	await frames(30)
	var cam: Camera3D = w.player.cam
	var fwd := -cam.global_basis.z; fwd.y = 0; fwd = fwd.normalized()
	# 0 = no infected (world baseline); v3; v3 without shadows; v3 with AI off (animation only); old worker
	for mode in ["none", "v3", "old"]:
		Zombie.use_v3 = mode != "old"
		Zombie.prof_on = true
		Zombie.prof_us = 0
		var zs: Array = []
		for i in (0 if mode == "none" else 60):
			var a := (float(i) / 60.0 - 0.5) * 1.6
			var r := 10.0 + float(i % 6) * 4.0
			var q: Vector3 = w.player.position + fwd.rotated(Vector3.UP, a) * r
			q.y = w._ground(q.x, q.z).y
			var z: Zombie = w._add_zombie(q, 9000 + i)
			z._target = w.player.position
			z._set_state(Zombie.State.CHASE)
			if mode == "v3_noshadow":
				for mi in z.find_children("*", "MeshInstance3D", true, false):
					(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if mode == "v3_noai":
				z.set_process(false)
			zs.append(z)
		await frames(120)
		var samples: Array[float] = []
		Zombie.prof_us = 0; Zombie.prof_sight_us = 0; Zombie.prof_move_us = 0; Zombie.prof_anim_us = 0; Zombie.prof_ticks = 0
		var last := Time.get_ticks_usec()
		for f in 300:
			if mode == "v3_noai":
				for z in zs: z._animate_v3(1.0 / 60.0)
			await process_frame
			var now := Time.get_ticks_usec()
			samples.append((now - last) / 1000.0)
			last = now
			if f % 30 == 0:   # keep them coming but out of reach (no grabs)
				for z in zs:
					if is_instance_valid(z) and z.global_position.distance_to(w.player.position) < 6.0:
						z.global_position += (z.global_position - w.player.position).normalized() * 12.0
		samples.sort()
		var vis := 0
		for z in zs:
			if is_instance_valid(z) and cam.is_position_in_frustum(z.global_position + Vector3.UP): vis += 1
		print("INFBENCH %s actors=%d visible=%d median_ms=%.2f p95_ms=%.2f max_ms=%.2f script_ms=%.2f sight_ms=%.2f move_ms=%.2f anim_ms=%.2f ai_ticks_per_frame=%.1f" % [mode, zs.size(), vis, samples[150], samples[285], samples[299], Zombie.prof_us / 300000.0, Zombie.prof_sight_us / 300000.0, Zombie.prof_move_us / 300000.0, Zombie.prof_anim_us / 300000.0, Zombie.prof_ticks / 300.0])
		for z in zs:
			if is_instance_valid(z):
				w.zombies.erase(z)
				z.queue_free()
		await frames(10)
	print("INFBENCH adapter=", RenderingServer.get_video_adapter_name())
	quit(0)
