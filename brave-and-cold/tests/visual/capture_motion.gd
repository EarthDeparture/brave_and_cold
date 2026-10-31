extends SceneTree
## R7 motion check: each skinned animal ramps 0 -> run -> 0 over 6 s in game (real AnimationPlayer cross-fades and
## speed scaling, as _animate drives them), side view, a frame every 0.2 s -> res://shots/motion/<kind>_NN.png.
## Also logs the largest per-frame jump of a fore paw (m) - a pop shows up as a spike there.
var w: Node3D
func _initialize() -> void: call_deferred("run")
func frames(n: int) -> void:
	for i in n: await process_frame
func run() -> void:
	root.size = Vector2i(960, 540); SaveGame.pending = {}; seed(20261031)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/motion"))
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	w.out_path = ""; w.player.god = true; w.clock.hour = 11.0
	w.weather.set_state(0, true); w.weather.locked = true
	w.hud.visible = false; w.rifle_up = false
	var cb: Cabin = w.cabins[1]
	var p := cb.to_global(Vector3(0, 0, Cabin.HZ + 16.0))
	p.y = w._ground(p.x, p.z).y
	w.player.place(p.x + 40.0, p.z + 40.0)
	var c := Camera3D.new(); c.fov = 40; root.add_child(c)
	for kind in ["wolf", "doe", "bear"]:
		if kind == "doe": Deer.force_variant = "doe"
		var an: Node3D = w._add_deer(p, 970) if kind == "doe" else w._add_wolf(p, 971 if kind == "wolf" else 972, kind == "bear")
		an.set_process(false); an.global_position = p; an.rotation.y = cb.rotation.y + PI * 0.5
		var vmax := 9.0 if kind == "doe" else (8.0 if kind == "wolf" else 6.4)
		var k := 1.6 if kind == "doe" else (1.7 if kind == "bear" else 1.0)
		c.global_position = p + an.global_basis.x * 4.6 * k + Vector3(0, 0.6 * k, 0)
		c.look_at(p + Vector3(0, 0.55 * k, 0), Vector3.UP)
		c.make_current()
		await frames(5)
		var skel: Skeleton3D = an.get("skel")
		var ap: AnimationPlayer = an.get("anim")
		ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL   # fixed 1/60 steps: a
		# screenshot stall must not show up as a 'pop' (real frame delta was feeding the player)
		var paw := skel.find_bone("fpaw.L")
		var last := Vector3.ZERO
		var worst := 0.0
		var worst_t := 0.0
		var n := 0
		for f in 360:
			var t := f / 60.0
			var u := t / 3.0 if t < 3.0 else (6.0 - t) / 3.0
			an.speed_now = vmax * clampf(u * 1.15, 0.0, 1.0)
			an.call("_animate", 1.0 / 60.0)
			ap.advance(1.0 / 60.0)
			await process_frame
			var pp := (skel.global_transform * skel.get_bone_global_pose(paw)).origin - an.global_position
			if f > 0:
				var j := (pp - last).length()
				if j > worst: worst = j; worst_t = t
			last = pp
			if f % 12 == 0:
				root.get_texture().get_image().save_png("res://shots/motion/%s_%02d.png" % [kind, n]); n += 1
		print("MOTION %s worst paw step %.3f m at %.2f s (%s)" % [kind, worst, worst_t, an.get("clip")])
		an.queue_free()
		await frames(2)
	quit(0)
