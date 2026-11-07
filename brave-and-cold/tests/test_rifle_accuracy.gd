extends SceneTree
## W4 accuracy range: with the sights up, standing still, every rifle's shot cone keeps a 40 m shot on a deer's
## chest (~30 cm vital circle); from the hip it does not (TLD: aim to hit). Measured on GameWorld._shot_dir.
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func run() -> void:
	create_timer(300).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 2400:
		await process_frame
		if bool(w.get("built")): break
	w.set_process(false); w.player.set_physics_process(false); w.player.set_process(false)
	w.player._vel = Vector2.ZERO; w.player.crouching = false
	seed(4040)
	var worst_aim := 0.0
	for rid: String in WeaponPresentation.IDS:
		w.inv = Inventory.new(w.body); w.inv.add(rid)
		var fwd: Vector3 = -w.player.cam.global_transform.basis.z
		var within := 0; var n := 400
		w.player.aim_k = 1.0
		var miss_r := 0.0
		for i in n:
			var off: float = rad_to_deg((w._shot_dir() as Vector3).angle_to(fwd))
			miss_r = maxf(miss_r, tan(deg_to_rad(off)) * 40.0)
			if tan(deg_to_rad(off)) * 40.0 <= 0.15: within += 1
		worst_aim = maxf(worst_aim, miss_r)
		w.player.aim_k = 0.0
		var hip_in := 0
		for i in n:
			if tan((w._shot_dir() as Vector3).angle_to(fwd)) * 40.0 <= 0.15: hip_in += 1
		print("ACCURACY %-22s aimed %3d%% in 15 cm @40m (worst %.1f cm)  hip %3d%%" % [rid, within * 100 / n, miss_r * 100.0, hip_in * 100 / n])
		check(within == n, rid + ": every aimed shot lands within 15 cm at 40 m")
		check(hip_in < n * 0.5, rid + ": hip fire is not a sniper shot")
	print("RIFLE_ACCURACY_TEST failures=", failures, " worst_aimed_cm=", snappedf(worst_aim * 100.0, 0.1))
	quit(1 if failures else 0)
