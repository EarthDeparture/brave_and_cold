extends SceneTree
## R7 distance read: wolf, doe, stag and bear side by side in OPEN snow (no cabins / outhouse in the line of sight),
## camera at eye height 25 / 50 / 80 m away by day, 50 m at low sun and 50 m overcast. -> res://shots/open/
var w: Node3D
func _initialize() -> void: call_deferred("run")
func frames(n: int) -> void:
	for i in n: await process_frame
func shot(c: Camera3D, id: String) -> void:
	c.make_current(); await frames(25)
	root.get_texture().get_image().save_png("res://shots/open/" + id + ".png"); print("OPEN_CAPTURE ", id)
func run() -> void:
	root.size = Vector2i(1600, 900); SaveGame.pending = {}; seed(20261031)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/open"))
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	w.out_path = ""; w.player.god = true; w.clock.hour = 11.0
	w.weather.set_state(0, true); w.weather.locked = true
	w.hud.visible = false; w.rifle_up = false
	# find open flat ground: a spot with no trunk within 25 m and no building within 120 m, gentle slope
	var base: Vector3 = w.player.global_position
	var best := Vector3.INF
	for i in 1500:
		var a := float(i) * 2.399
		var r := 30.0 + float(i) * 0.5
		var x := base.x + cos(a) * r
		var z := base.z + sin(a) * r
		# the first run walked off the map into the edge wall: stay well inside, with room for an 80 m camera
		if absf(x) > 780.0 or absf(z) > 820.0: continue
		if w.forest != null and w.forest.trunks_on_segment(x - 8.0, z, x + 8.0, z) + w.forest.trunks_on_segment(x, z - 8.0, x, z + 10.0) > 0: continue
		var far := true
		for b in w.cabins:
			if (b as Node3D).global_position.distance_to(Vector3(x, 0, z) + Vector3(0, (b as Node3D).global_position.y, 0)) < 60.0: far = false
		if not far: continue
		var h0: float = w._ground(x, z).y
		if absf(w._ground(x + 10.0, z).y - h0) > 1.5 or absf(w._ground(x - 50.0, z).y - h0) > 6.0: continue
		if w.forest != null and w.forest.trunks_on_segment(x - 52.0, z + 1.0, x, z + 1.0) > 0: continue   # clear line to the camera
		best = Vector3(x, h0, z); break
	if best == Vector3.INF:
		print("OPEN no open spot found"); quit(1); return
	print("OPEN spot ", best)
	w.player.place(best.x + 150.0, best.z + 150.0)
	var row := [["wolf", -3.0], ["doe", -0.6], ["stag", 2.2], ["bear", 5.4]]
	for e in row:
		var p := best + Vector3(0, 0, float(e[1]))
		p.y = w._ground(p.x, p.z).y
		var n: Node3D
		if e[0] == "doe" or e[0] == "stag":
			Deer.force_variant = e[0]; n = w._add_deer(p, 980)
		else: n = w._add_wolf(p, 981 if e[0] == "wolf" else 982, e[0] == "bear")
		n.set_process(false); n.global_position = p; n.rotation.y = 0.0   # facing -Z... side-on to a camera on -X
		var ap: AnimationPlayer = n.get("anim")
		ap.play("idle", 0.0); ap.seek(0.4, true); ap.pause()
	var c := Camera3D.new(); c.fov = 55; root.add_child(c)
	var mid := best + Vector3(0, 0, 1.2)
	for d in [25.0, 50.0]:
		var cp := mid + Vector3(-d, 0, 0)
		cp.y = w._ground(cp.x, cp.z).y + 1.7
		c.global_position = cp; c.look_at(mid + Vector3(0, 0.7, 0), Vector3.UP)
		await shot(c, "day_%dm" % int(d))
	w.clock.hour = 17.6; await frames(30)
	var ce := mid + Vector3(-50, 0, 0); ce.y = w._ground(ce.x, ce.z).y + 1.7
	c.global_position = ce; c.look_at(mid + Vector3(0, 0.7, 0), Vector3.UP)
	await shot(c, "lowsun_50m")
	w.clock.hour = 12.0; w.weather.set_state(1, true); await frames(30)
	await shot(c, "overcast_50m")
	# bear close-up in game light (eye, toes)
	w.weather.set_state(0, true); w.clock.hour = 11.0; await frames(20)
	var bp := best + Vector3(0, 0, 5.4)
	c.fov = 35
	c.global_position = bp + Vector3(-1.6, 0.95, -1.4); c.look_at(bp + Vector3(0, 0.85, -0.9), Vector3.UP)
	await shot(c, "bear_face")
	c.global_position = bp + Vector3(-1.0, 0.35, -1.6); c.look_at(bp + Vector3(-0.19, 0.05, -0.5), Vector3.UP)
	await shot(c, "bear_paw")
	quit(0)
