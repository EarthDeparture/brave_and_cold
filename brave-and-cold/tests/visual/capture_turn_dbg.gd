extends SceneTree
## R8 pivot check in game: each skinned animal stands and turns on the spot (yaw ramps up left, then right) with the
## real _animate clip pick + speed scaling. Logs how far a planted paw slides over the snow in world space (the
## number that matters) and saves a high 3/4 view every 0.2 s -> res://shots/turn/<kind>_NN.png.
var w: Node3D
func _initialize() -> void: call_deferred("run")
func frames(n: int) -> void:
	for i in n: await process_frame
func run() -> void:
	root.size = Vector2i(960, 540); SaveGame.pending = {}; seed(20261031)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/turn"))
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
	for kind in ["wolf"]:
		if kind == "doe": Deer.force_variant = "doe"
		var an: Node3D = w._add_deer(p, 970) if kind == "doe" else w._add_wolf(p, 971 if kind == "wolf" else 972, kind == "bear")
		an.set_process(false); an.global_position = p; an.rotation.y = 0.0
		var k := 1.6 if kind == "doe" else (1.7 if kind == "bear" else 1.0)
		c.global_position = p + Vector3(2.6, 3.4, 2.6) * k
		c.look_at(p + Vector3(0, 0.3 * k, 0), Vector3.UP)
		c.make_current()
		await frames(5)
		var skel: Skeleton3D = an.get("skel")
		var ap: AnimationPlayer = an.get("anim")
		ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		var tw: float = (an as Wolf).turn_w if an is Wolf else Deer.TURN_W
		var base := {}
		var paws := {}
		for b in ["fpaw.L", "fpaw.R", "hpaw.L", "hpaw.R"]:
			paws[b] = skel.find_bone(b)
		var anchor := {}
		var worst := {"L": 0.0, "X": 0.0, "R": 0.0}
		var worst_b := {"L": "", "X": "", "R": ""}
		var ph_last := ""
		var n := 0
		an.speed_now = 0.0
		for f in 360:
			var t := f / 60.0
			var rate := 0.0
			if t < 3.0: rate = tw * 2.4 * clampf(t / 0.5, 0.0, 1.0)          # left, ramping to the stand cap
			elif t < 5.0: rate = -tw * 1.5                                   # right, slower
			an.rotation.y += rate / 60.0
			an.call("_animate", 1.0 / 60.0)
			ap.advance(1.0 / 60.0)
			await process_frame
			var ph := "L" if t >= 1.0 and t < 3.0 else ("X" if t >= 3.0 and t < 3.8 else ("R" if t >= 3.8 and t < 5.0 else ""))
			if ph != ph_last: anchor.clear()
			ph_last = ph
			for b: String in paws:
				var wp := (skel.global_transform * skel.get_bone_global_pose(paws[b])).origin
				var gy: float = w._ground(wp.x, wp.z).y
				if f == 0: base[b] = wp.y - gy   # idle: every paw is down
				var down: bool = wp.y - gy < float(base[b]) + 0.004
				if down and ph != "":
					if anchor.has(b):
						var s := Vector2(wp.x - anchor[b].x, wp.z - anchor[b].z).length()
						if s > worst[ph]: worst[ph] = s; worst_b[ph] = "%s at %.2f s (%s x%.2f)" % [b, t, an.get("clip"), ap.speed_scale]
					else:
						anchor[b] = wp
				else:
					anchor.erase(b)
			if f % 12 == 0:
				root.get_texture().get_image().save_png("res://shots/turn/%s_%02d.png" % [kind, n]); n += 1
		for ph2 in ["L", "X", "R"]:
			print("TURNCAP %s %s turn_w %.2f worst planted slide %.3f m %s" % [kind, ph2, tw, worst[ph2], worst_b[ph2]])
		# straight-line gaits at steady speed: the node moves, planted paws must not slide over the snow
		var gaits: Array = {"wolf": [2.0], "doe": [1.0, 3.0, 8.0], "bear": [1.0, 2.5, 6.0]}[kind]
		an.rotation.y = 0.0
		for v: float in gaits:
			anchor.clear()
			var gw := 0.0
			var gb := ""
			for f in 150:
				var t := f / 60.0
				an.speed_now = v
				var fwd := Vector3(-sin(an.rotation.y), 0.0, -cos(an.rotation.y))
				var np: Vector3 = an.global_position + fwd * v / 60.0
				np.y = w._ground(np.x, np.z).y
				an.global_position = np
				an.call("_animate", 1.0 / 60.0)
				ap.advance(1.0 / 60.0)
				await process_frame
				for b: String in paws:
					var wp := (skel.global_transform * skel.get_bone_global_pose(paws[b])).origin
					var gy: float = w._ground(wp.x, wp.z).y
					var down: bool = wp.y - gy < float(base[b]) + 0.004
					if b == "fpaw.L" and t > 0.7 and t < 1.5:
						var lp := an.global_transform.affine_inverse() * wp
						print("GDBG %.3f h %.4f base %.4f down %s world %.3f %.3f local %.3f %.3f %.3f pitch %.3f roll %.3f mr %s" % [t, wp.y - gy, base[b], down, wp.x, wp.z, lp.x, lp.y, lp.z, an.get("slope_pitch"), an.get("lean"), str(an.get("_model_root").rotation)])
					if down and t > 0.7:
						if anchor.has(b):
							var s := Vector2(wp.x - anchor[b].x, wp.z - anchor[b].z).length()
							if s > gw: gw = s; gb = "%s (%s x%.2f)" % [b, an.get("clip"), ap.speed_scale]
						else:
							anchor[b] = wp
					else:
						anchor.erase(b)
			print("TURNCAP %s gait %.1f m/s worst planted slide %.3f m %s" % [kind, v, gw, gb])
		an.queue_free()
		await frames(2)
	quit(0)
