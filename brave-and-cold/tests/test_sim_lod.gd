extends SceneTree
## PF5 (W19o): animals think every frame near the player and in a chase, every 4th / 12th frame far away (with
## the summed delta, animation stepped by hand) - 11 animals 1+ km off cost 3.5 ms a frame before.
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func frames(n: int) -> void:
	for i in n: await process_frame
func run() -> void:
	create_timer(200).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(20261115)
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 600:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null: break
	w.out_path = ""; w.player.god = true
	var pp: Vector3 = w.player.global_position
	for key: String in ["wolves", "deer"]:
		var an: Node3D = w.get(key)[0]
		an.global_position = pp + Vector3(900, 0, 0)
		await frames(3)
		var t0: int = an.sim_ticks
		await frames(48)
		var far_n: int = an.sim_ticks - t0
		check(far_n >= 3 and far_n <= 6, "%s 900 m off: %d AI steps in 48 frames (every 12th)" % [key, far_n])
		check(an.anim == null or an.anim.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL, "%s far: animation stepped by hand" % key)
		an.global_position = pp + Vector3(250, 0, 0)
		await frames(3); t0 = an.sim_ticks; await frames(48)
		var mid_n: int = an.sim_ticks - t0
		check(mid_n >= 10 and mid_n <= 14, "%s 250 m off: %d AI steps in 48 frames (every 4th)" % [key, mid_n])
		an.global_position = pp + Vector3(40, 0, 0)
		await frames(3); t0 = an.sim_ticks; await frames(48)
		var near_n: int = an.sim_ticks - t0
		check(near_n >= 47, "%s 40 m off: thinks every frame (%d of 48)" % [key, near_n])
		check(an.anim == null or an.anim.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE, "%s near: animation runs normally" % key)
	print("RESULT %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
