extends SceneTree
## W20: audible footsteps have their own stride. At the old 0.6 m (shared with trampling) walking clicked ~5 / s and
## sprinting ~9 / s. Targets: walk ~1.8-2.9 / s, sprint ~2.3-3.7 / s, crouch slower; prints stay dense.
var checks := 0
var failures := 0
var steps := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func measure(w: Node3D, sprint: bool, crouch: bool, seconds: float, heading: float) -> Array:
	var p = w.player
	p.sim_sprint = sprint; p.sim_crouch = crouch; p.stamina = 100.0; p.exhausted = false
	p.sim_dir = Vector3(sin(heading), 0, cos(heading))
	for i in 20: await process_frame   # get up to speed
	steps = 0
	var t0 := Time.get_ticks_msec(); var d := 0.0; var last: Vector3 = p.position
	while Time.get_ticks_msec() - t0 < int(seconds * 1000.0):
		await process_frame
		d += Vector2(p.position.x - last.x, p.position.z - last.z).length(); last = p.position
	var el := float(Time.get_ticks_msec() - t0) / 1000.0
	p.sim_dir = Vector3.ZERO; p.sim_sprint = false; p.sim_crouch = false
	for i in 30: await process_frame
	return [steps, d, el]
func run() -> void:
	create_timer(170).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(20261118)
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 600:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null: break
	w.out_path = ""; w.player.god = true; w.clock.hour = 12.5
	var p = w.player
	p.stepped.connect(func(_t: int, _r: float) -> void: steps += 1)
	p.sim_on = true
	var pt: Vector3 = w.fire_lookout.approach_point(40.0); p.place(pt.x, pt.z)
	for i in 30: await process_frame
	var heading := 0.6 + PI
	for row in [["walk", false, false, 1.8, 2.9], ["sprint", true, false, 2.3, 3.7], ["crouch", false, true, 1.2, 2.4]]:
		p.place(pt.x, pt.z)
		for i in 10: await process_frame
		var r: Array = await measure(w, row[1], row[2], 8.0, heading)
		var rate: float = float(r[0]) / r[2]
		print("CADENCE %s steps=%d dist=%.1f m speed=%.2f m/s rate=%.2f /s stride=%.2f m" % [row[0], r[0], r[1], r[1] / r[2], rate, r[1] / maxf(float(r[0]), 0.001)])
		check(r[1] > 2.0, "%s actually moved (%.1f m)" % [row[0], r[1]])
		var stride: float = r[1] / maxf(float(r[0]), 0.001)
		var nominal: float = {"walk": 3.2, "sprint": 5.8, "crouch": 1.6}[row[0]] / stride
		check(nominal >= row[3] and nominal <= row[4], "%s cadence at nominal speed %.2f / s within %.1f-%.1f (stride %.2f m)" % [row[0], nominal, row[3], row[4], stride])
	# a short shuffle then stop must not click more than once
	steps = 0
	p.sim_dir = Vector3(1, 0, 0)
	for i in 4: await process_frame
	p.sim_dir = Vector3.ZERO
	for i in 30: await process_frame
	check(steps <= 1, "tiny shuffle makes at most one contact (%d)" % steps)
	print("RESULT %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
