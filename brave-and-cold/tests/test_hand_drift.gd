extends SceneTree
## W19m: Troy's growing brown bar across the pistol / hatchet. The hand rig's bone pose SCALE was never reset
## (pose() resets position + rotation only) while align_forearm / the finger IK write whole global poses every
## frame: float error compounded into the forearm bone's scale and the skinned cuff stretched into a long spindle
## that kept growing. Run the viewmodel for minutes of frames per tool and check the bones stay unit scale.
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func frames(n: int) -> void:
	for i in n: await process_frame
func worst(vm) -> Array:
	var w := 0.0; var who := ""
	for rig in [vm._right, vm._left]:
		var sk: Skeleton3D = rig.skeleton
		for b in sk.get_bone_count():
			var s: Vector3 = sk.get_bone_pose_scale(b)
			var r0: Vector3 = rig.rest_scales[b]
			var d := maxf(maxf(absf(s.x - r0.x), absf(s.y - r0.y)), absf(s.z - r0.z))
			if not s.is_finite(): d = INF
			if d > w: w = d; who = "%s %s %s" % [rig.name, sk.get_bone_name(b), str(s)]
	return [w, who]
func run() -> void:
	create_timer(300).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(20261114)
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 600:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null: break
	w.out_path = ""; w.player.god = true; w.clock.hour = 12.5
	var pt: Vector3 = w.fire_lookout.approach_point(14.0); w.player.place(pt.x, pt.z)
	var vm = w.viewmodel
	for id: String in [RifleDB.PISTOL, "axe", "timber_bolt_carbine"]:
		w.inv.add(id); w.inv.use(id); w.rifle_up = true
		await frames(40)
		for i in 6000:   # ~100 s of play at 60 fps, driven directly
			vm._process(1.0 / 60.0)
		var r: Array = worst(vm)
		check(float(r[0]) < 0.001, "%s: hand bones keep their rest scale after 6000 frames (worst %.5f: %s)" % [id, float(r[0]), String(r[1])])
	print("RESULT %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
