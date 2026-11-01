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
	for mode in [true, false, true]:
		Zombie.use_v3 = mode
		var zs: Array = []
		for i in 60:
			var a := (float(i) / 60.0 - 0.5) * 1.6
			var r := 10.0 + float(i % 6) * 4.0
			var q: Vector3 = w.player.position + fwd.rotated(Vector3.UP, a) * r
			q.y = w._ground(q.x, q.z).y
			var z: Zombie = w._add_zombie(q, 9000 + i)
			z._target = w.player.position
			z._set_state(Zombie.State.CHASE)
			zs.append(z)
		await frames(120)
		var samples: Array[float] = []
		var last := Time.get_ticks_usec()
		for f in 300:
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
		print("INFBENCH v3=%s actors=60 visible=%d median_ms=%.2f p95_ms=%.2f max_ms=%.2f" % [str(mode), vis, samples[150], samples[285], samples[299]])
		for z in zs:
			if is_instance_valid(z):
				w.zombies.erase(z)
				z.queue_free()
		await frames(10)
	print("INFBENCH adapter=", RenderingServer.get_video_adapter_name())
	quit(0)
