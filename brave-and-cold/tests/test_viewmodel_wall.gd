extends SceneTree
## W19l: the held weapon near a wall / a zombie. The old pullback ray pushed the whole viewmodel up to 0.55 m back
## toward the eye (the pistol sits 0.40 m out): it swelled to fill the screen, slid behind the near plane and popped
## back as the ray hit and missed - Troy's "pistol / hands moving around and growing". Now: a wall lowers and tucks
## the weapon (small retreat), anything that moves (infected, animals) is ignored.
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func frames(n: int) -> void:
	for i in n: await process_frame
func run() -> void:
	create_timer(170).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(20261114)
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 600:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null: break
	w.out_path = ""; w.player.god = true; w.clock.hour = 12.5
	var pt: Vector3 = w.fire_lookout.approach_point(14.0); w.player.place(pt.x, pt.z)
	var vm = w.viewmodel; var cam: Camera3D = w.player.cam
	for id: String in [RifleDB.PISTOL, "timber_bolt_carbine"]:
		w.inv.add(id); w.inv.use(id); w.rifle_up = true; w.aim_override = false
		await frames(60)
		var free_z: float = cam.to_local(vm._rifle.global_position).z
		var free_hand: float = cam.to_local(vm._right.global_position).z
		# a wall 0.45 m ahead of the eye (the player's collision radius is 0.35)
		var wall := StaticBody3D.new(); var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(4, 4, 0.2)
		cs.shape = bx; wall.add_child(cs); root.add_child(wall)
		wall.global_transform = Transform3D(cam.global_basis, cam.global_position - cam.global_basis.z * 0.55)
		await frames(50)
		var wz: float = cam.to_local(vm._rifle.global_position).z
		var hz: float = cam.to_local(vm._right.global_position).z
		var mn := 1e9; var mx := -1e9
		for i in 40:   # steady: no pumping while the wall stays put
			await process_frame
			var z: float = cam.to_local(vm._rifle.global_position).z; mn = minf(mn, z); mx = maxf(mx, z)
		check(wz < -0.2 and hz < -0.15, "%s at a wall stays well in front of the eye (gun z %.2f, hand z %.2f; free %.2f / %.2f)" % [id, wz, hz, free_z, free_hand])
		check(absf(free_z) / maxf(absf(wz), 0.01) < 1.45, "%s at a wall grows at most ~1.4x on screen (%.2fx)" % [id, absf(free_z) / maxf(absf(wz), 0.01)])
		check(mx - mn < 0.004, "%s at a wall holds still (z range %.4f)" % [id, mx - mn])
		check(float(vm._push) > 0.5, "%s at a wall is lowered / tucked (push %.2f)" % [id, float(vm._push)])
		wall.queue_free(); await frames(50)
		check(absf(cam.to_local(vm._rifle.global_position).z - free_z) < 0.01, "%s comes back up when the wall is gone" % id)
		# something that moves in front (an infected in your face) must not shove the gun back
		var body := CharacterBody3D.new(); var cs2 := CollisionShape3D.new(); var cap := CapsuleShape3D.new(); cap.radius = 0.3
		cs2.shape = cap; body.add_child(cs2); root.add_child(body)
		body.global_position = cam.global_position - cam.global_basis.z * 0.6
		await frames(40)
		check(absf(cam.to_local(vm._rifle.global_position).z - free_z) < 0.01 and float(vm._push) < 0.05, "%s ignores a moving body in its face (push %.2f)" % [id, float(vm._push)])
		body.queue_free(); await frames(10)
	print("RESULT %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
