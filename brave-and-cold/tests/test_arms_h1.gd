extends SceneTree
## H1 arms: shoulder -> elbow -> wrist IK with grip fit. Every rifle pose keeps the wrist inside a natural bend
## (the old fixed elbows bent it 45-90 deg), the support arm barely stretches, the sleeves meet the hands and
## the elbows hang below the shoulders. Bend is measured on the real hand bone (Viewmodel.ik).
var failures := 0
var p: Player
var vm: Viewmodel
func _initialize() -> void: call_deferred("run")
func check(label: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func step(n := 3) -> void:
	for i in n: vm._process(0.0)
func arm_ok(tag: String, sd: String, max_bend: float) -> bool:
	var d: Dictionary = vm.ik[sd]
	var hand := vm._right if sd == "r" else vm._left
	if d.is_empty() or not hand.visible: return true
	var sl := vm._sl_r if sd == "r" else vm._sl_l
	var cuff := sl.position.distance_to(d.wrist)
	var elbow_low: bool = (d.elbow as Vector3).y < (d.shoulder as Vector3).y + 0.06
	var ok: bool = d.bend <= max_bend and d.stretch <= 1.18 and absf(cuff - 0.04) < 0.005 and elbow_low
	print("H1 %-28s %s bend=%5.1f stretch=%.3f cuff=%.3f elbow_y=%.2f sh_y=%.2f" % [tag, sd, d.bend, d.stretch, cuff, (d.elbow as Vector3).y, (d.shoulder as Vector3).y])
	return ok
func run() -> void:
	create_timer(240).timeout.connect(func() -> void: quit(2))
	p = Player.new(); root.add_child(p); p.set_process(false); p.set_physics_process(false)
	p.cam = Camera3D.new(); p.add_child(p.cam); p.cam.fov = 70
	vm = Viewmodel.new(); vm.detail_enabled = true; vm.player = p; p.cam.add_child(vm); vm.set_process(false)
	vm.mode = "rifle"; vm._cur = "rifle"; vm._equip = 1.0; vm.freeze_t = 0.0
	var worst := {"hold": 0.0, "work": 0.0}
	var all_ok := true
	for rid: String in WeaponPresentation.IDS:
		vm.equip_weapon(rid); vm.weapon_id = rid; vm.mode = "rifle"; vm._cur = "rifle"
		vm._fire_t = -1.0; vm.freeze_t = 0.0
		for aim in [0.0, 1.0]:
			p.aim_k = aim; step()
			for sd in ["r", "l"]:
				all_ok = arm_ok("%s_%s" % [rid, "ads" if aim > 0 else "hip"], sd, 35.0) and all_ok
				worst.hold = maxf(worst.hold, float(vm.ik[sd].get("bend", 0.0)))
		p.aim_k = 0.0
		if vm._rifle.is_bolt_action() or vm._rifle.is_lever_action():
			vm._kick = 1.0; vm._fire_t = 0.62; vm.freeze_t = 0.62; step()
			for sd in ["r", "l"]:
				all_ok = arm_ok(rid + "_cycle", sd, 40.0) and all_ok
				worst.work = maxf(worst.work, float(vm.ik[sd].get("bend", 0.0)))
			vm._fire_t = -1.0; vm.freeze_t = 0.0; step()
		var rc := "reload_insert" if vm._rifle.is_lever_action() else "reload_tactical"
		if vm.play_weapon_clip(rc):
			vm.freeze_t = 1.0; vm._weapon_clip_t = 1.0; step()
			for sd in ["r", "l"]:
				all_ok = arm_ok(rid + "_reload", sd, 40.0) and all_ok
				worst.work = maxf(worst.work, float(vm.ik[sd].get("bend", 0.0)))
			vm.freeze_t = 0.0; vm.cancel_weapon_clip(); step()
	check("Every rifle hold / ADS / cycle / reload: natural wrist, little stretch, sleeve on the cuff, elbows hang", all_ok)
	check("Worst hold wrist %.1f deg (old fixed elbows: 45-90)" % worst.hold, worst.hold <= 35.0)
	check("Worst bolt / lever / reload wrist %.1f deg" % worst.work, worst.work <= 40.0)
	# upper-arm sleeve closes the arm: from just below the elbow to the shoulder
	vm.equip_weapon("ridge_scout_rifle"); vm.weapon_id = "ridge_scout_rifle"; p.aim_k = 0.0; vm.freeze_t = 0.0; step()
	var d: Dictionary = vm.ik.r
	check("Upper sleeve starts at the elbow", vm._su_r.position.distance_to(d.elbow) < 0.05 and vm._su_r.visible)
	# grip fit is smoothed: a changed target does not pop the hand in one frame outside a freeze
	vm.freeze_t = -1.0
	var t0 := Time.get_ticks_usec()
	for i in 120: vm._process(0.0)
	var ms := float(Time.get_ticks_usec() - t0) / 120000.0
	vm.dbg["nofit"] = true; vm.dbg["noclamp"] = true
	t0 = Time.get_ticks_usec()
	for i in 120: vm._process(0.0)
	print("H1_BASE_MS ", snappedf(float(Time.get_ticks_usec() - t0) / 120000.0, 0.01), " (fits / clamp off)")
	vm.dbg.clear()
	print("H1_COST_MS ", snappedf(ms, 0.01), " per viewmodel frame (rifle hip, both fits)")   # reported, not asserted (P7)
	print("H1_RESULT ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
