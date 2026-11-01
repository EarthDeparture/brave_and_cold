extends SceneTree
## Feeding + far-crowd look: a shot deer, two infected kneel at it (real AI walk-up), seen at 4 m and 12 m at noon;
## then the far ring (proxy colours) at 150 m. -> res://shots/infected_v3/feed_*.png, crowd_far.png
var w: Node3D
func _initialize() -> void: call_deferred("run")
func frames(n: int) -> void:
	for i in n: await process_frame
func run() -> void:
	root.size = Vector2i(1280, 720); SaveGame.pending = {}; seed(20261105)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/infected_v3"))
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	w.out_path = ""; w.player.god = true
	w.hud.visible = false; w.rifle_up = false
	if w.get("viewmodel") != null: w.viewmodel.hide()
	w.clock.hour = 12.0; w.weather.set_state(0, true); w.weather.locked = true
	w.sky_rig.apply_hour(12.0)
	var cb: Cabin = w.cabins[1]
	var p := cb.to_global(Vector3(0, 0, Cabin.HZ + 18.0))
	p.y = w._ground(p.x, p.z).y
	w.player.place(p.x + 30.0, p.z + 30.0)   # out of their sight
	w.pop.set_process(false)   # (it would park / re-home actors this far out)
	var dr: Deer = w._add_deer(p, 77)
	await frames(5)
	dr.hit(1000.0, p + Vector3(5, 0, 0))
	await frames(60)
	var zs: Array = []
	for i in 2:
		var q := p + Vector3(2.2 if i == 0 else -1.6, 0, 1.2 if i == 0 else -2.0)
		q.y = w._ground(q.x, q.z).y
		var z: Zombie = w._add_zombie(q, 9100 + i)
		zs.append(z)
	var ok := false
	for f in 1800:
		await process_frame
		if f % 120 == 0:
			var z0: Zombie = zs[0]
			print("INFFEED t=", f, " d=", snappedf(Vector2(z0.global_position.x - p.x, z0.global_position.z - p.z).length(), 0.01), " v=", snappedf(z0.speed_now, 0.01), " st=", z0.state, " feed=", z0._feed != null, " ing=", z0.feeding, " clip=", z0.clip, " sated=", z0._sated)
		ok = true
		for z in zs: ok = ok and z.feeding and z.clip == "feed"
		if ok and f > 60: break
	print("INFFEED feeding=", ok, " dists=", zs.map(func(z): return snappedf(Vector2(z.global_position.x - p.x, z.global_position.z - p.z).length(), 0.01)))
	await frames(40)
	var c := Camera3D.new(); c.fov = 50; root.add_child(c)
	for dist in [4.0, 12.0]:
		var cp := p + Vector3(dist * 0.8, 0, dist * 0.6)
		cp.y = w._ground(cp.x, cp.z).y + 1.6
		c.global_position = cp
		c.look_at(p + Vector3(0, 0.5, 0), Vector3.UP)
		c.make_current()
		await frames(20)
		root.get_texture().get_image().save_png("res://shots/infected_v3/feed_%02d.png" % int(dist))
	# far ring: the proxies (Population draws them 85-240 m from the player)
	w.pop.set_process(true)
	w.player.place(p.x, p.z)
	var dir0 := Vector3(1, 0, 0.3).normalized()
	for i in 40:   # a loose crowd 95-150 m out in one direction (the proxy ring)
		var q: Vector3 = w.player.position + dir0.rotated(Vector3.UP, randf_range(-0.12, 0.12)) * randf_range(95.0, 150.0)
		q.y = w._ground(q.x, q.z).y
		w.pop.add_virtual(q)
	for f in 1200:
		await process_frame
		if w.pop._mm.multimesh.visible_instance_count > 20: break
	c.global_position = w.player.position + Vector3(0, 0.2, 0)
	c.fov = 30
	var best := Vector3.ZERO
	var bn := -1
	for a in 16:   # look the way most proxies are
		var dir := Vector3(cos(a * TAU / 16.0), 0, sin(a * TAU / 16.0))
		var n := 0
		for i in w.pop._mm.multimesh.visible_instance_count:
			var t: Transform3D = w.pop._mm.multimesh.get_instance_transform(i)
			var to := t.origin - c.global_position; to.y = 0
			if to.normalized().dot(dir) > 0.97: n += 1
		if n > bn: bn = n; best = dir
	c.look_at(c.global_position + best * 100.0 + Vector3(0, -3.0, 0), Vector3.UP)
	c.make_current()
	await frames(20)
	root.get_texture().get_image().save_png("res://shots/infected_v3/crowd_far.png")
	print("INFFEED proxies ", w.pop._mm.multimesh.visible_instance_count, " in view ", bn)
	quit(0)
