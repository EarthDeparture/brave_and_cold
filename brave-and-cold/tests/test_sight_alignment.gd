extends SceneTree
## W21: aimed, do the modelled sights point where the round goes? Bullets leave along the camera axis; the player
## aims with the irons / dot. For each sidearm and an iron-sighted rifle, fully aimed: the sight line's error at 10 m
## (cm) held still, while tracking a walker (turning 0.4 rad/s), and 0.15 s after a 15 deg flick onto a target.
## (Before W21 the hip-fire mouse-lag sway also yawed the aimed gun up to 3 deg.)
var checks := 0
var failures := 0
var w: Node3D
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func _initialize() -> void: call_deferred("run")

## cm off at 10 m: where the sight line (model -Z through (0, aim height, 0)) meets the 10 m plane vs the camera axis.
func err_cm() -> float:
	var rf = w.viewmodel._rifle
	var rel: Transform3D = w.player.cam.global_transform.affine_inverse() * (rf as Node3D).global_transform
	var p: Vector3 = rel * Vector3(0, rf.aim_height(), 0)
	var d: Vector3 = (rel.basis * Vector3(0, 0, -1)).normalized()
	if d.z > -0.5: return 999.0
	var t := (-10.0 - p.z) / d.z
	var q := p + d * t
	return Vector2(q.x, q.y).length() * 100.0

func run() -> void:
	create_timer(300).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(3)
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null: break
	w.out_path = ""; w.player.god = true; w.clock.time_scale = 0.0; w.clock.hour = 12.0
	var pp: Vector3 = w.fire_lookout.approach_point(40.0)
	w.player.place(pp.x, pp.z)
	for gun in [RifleDB.PISTOL, RifleDB.REVOLVER, "brush_lever_rifle", "timber_bolt_carbine"]:
		w.inv.add(gun); w.inv.use(gun)
		w.rifle_up = true; w.aim_override = true
		w.player.yaw = 0.0; w.player.pitch = 0.0
		for f in 80: await process_frame
		var still := 0.0
		for f in 30:
			await process_frame; still = maxf(still, err_cm())
		var track := 0.0
		for f in 40:
			w.player.yaw += 0.4 / 60.0
			await process_frame
			if f > 10: track = maxf(track, err_cm())
		w.player.yaw += deg_to_rad(15.0)
		for f in 9: await process_frame
		var flick := err_cm()
		print("SIGHTLINE %-22s aim_k %.2f | still %.2f cm, tracking %.2f cm, 0.15 s after a flick %.2f cm (at 10 m)" % [gun, w.player.aim_k, still, track, flick])
		check(still <= 1.5, "%s: held still, the sights are on the shot line (%.2f cm at 10 m)" % [gun, still])
		check(track <= 2.5, "%s: tracking a walker, the sights stay on it (%.2f cm at 10 m)" % [gun, track])
		check(flick <= 4.0, "%s: 0.15 s after a flick the sights are already on it (%.2f cm at 10 m)" % [gun, flick])
		w.inv.remove(gun)
	print("RESULT %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
