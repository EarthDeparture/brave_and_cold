extends SceneTree
## Infected v3 in play: real Zombie nodes (AI + _animate_v3 + manual clip advance) shamble, chase the player, attack,
## get hit and die. Side camera, a frame every 0.25 s -> res://shots/infected_motion/NN.png; logs the clip timeline
## and the worst planted-boot slide over the snow (world space).
var w: Node3D
func _initialize() -> void: call_deferred("run")
func frames(n: int) -> void:
	for i in n: await process_frame
func run() -> void:
	root.size = Vector2i(1280, 720); SaveGame.pending = {}; seed(20261102)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/infected_motion"))
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	w.out_path = ""; w.player.god = true; w.clock.hour = 12.0
	w.weather.set_state(0, true); w.weather.locked = true
	w.hud.visible = false; w.rifle_up = false
	var cb: Cabin = w.cabins[1]
	var p := cb.to_global(Vector3(0, 0, Cabin.HZ + 16.0))
	p.y = w._ground(p.x, p.z).y
	var right := cb.global_basis.x
	var ppos := p + right * 14.0
	w.player.place(ppos.x, ppos.z)
	w.pop.set_process(false)
	var z: Zombie = w._add_zombie(p, 4401)
	z.set_process(false)
	print("INFMOT v3=", z.v3)
	var c := Camera3D.new(); c.fov = 55; root.add_child(c)
	var sk: Skeleton3D = z._skin
	var feet := [sk.find_bone("toe.L"), sk.find_bone("toe.R")] if sk != null else []
	var anchor := {}
	var hist := {}
	var worst := 0.0
	var worst_at := ""
	var n := 0
	var log := ""
	var dt := 1.0 / 60.0
	var last_clip := ""
	var clip_t := 0.0
	var worst_tr := 0.0
	for f in 600:
		var t := f / 60.0
		if t < 2.0:
			z.state = Zombie.State.IDLE
			z._target = z.global_position + right * 3.0
		elif t < 4.0 and z.state != Zombie.State.CHASE:
			z._target = w.player.position
			z._set_state(Zombie.State.CHASE)
			z.awareness = 1.0
		if f == 420:
			z.hit(40.0, w.player.position)
		if f == 500:
			z.hit(500.0, w.player.position)
		z._process(dt)
		await process_frame
		var mid: Vector3 = z.global_position
		c.global_position = mid - z.global_basis.x * 0.0 + (w.player.position - mid).cross(Vector3.UP).normalized() * 5.5 + Vector3(0, 1.3, 0)
		c.look_at(mid + Vector3(0, 0.9, 0), Vector3.UP)
		c.make_current()
		if z.clip != last_clip:
			last_clip = z.clip; clip_t = t; anchor.clear()
		if sk != null and not z.is_dead():
			for i in feet.size():
				var wp := (sk.global_transform * sk.get_bone_global_pose(feet[i])).origin
				var h: float = wp.y - float(w._ground(wp.x, wp.z).y)
				var hh: Array = hist.get(i, [])
				hh.append(h)
				if hh.size() > 40: hh.pop_front()
				hist[i] = hh
				var down: bool = hh.size() >= 30 and h < float(hh.min()) + 0.004 and z.clip in ["shamble", "chase"]
				if down:
					if anchor.has(i):
						var s := Vector2(wp.x - anchor[i].x, wp.z - anchor[i].z).length()
						if t - clip_t < 0.5:
							worst_tr = maxf(worst_tr, s)
						elif s > worst: worst = s; worst_at = "%s %.2fs x%.2f" % [z.clip, t, z.anim.speed_scale]
					else:
						anchor[i] = wp
				else:
					anchor.erase(i)
		if f % 15 == 0:
			log += "%.2f:%s(%.1f) " % [t, z.clip, z.speed_now]
			root.get_texture().get_image().save_png("res://shots/infected_motion/%02d.png" % n); n += 1
	print("INFMOT clips ", log)
	print("INFMOT worst planted boot slide %.3f m at %s (steady); %.3f m within 0.5 s of a clip change" % [worst, worst_at, worst_tr])
	quit(0)
