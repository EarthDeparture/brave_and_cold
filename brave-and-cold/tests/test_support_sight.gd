extends SceneTree
## W25 S14 (Troy: on some rifles the support hand blocked the sight): aimed, the support hand's fingers / thumb (and a
## mitten's bag) stay out of the sight picture on every long gun, the correction costs nothing at the hip, and the
## search runs once per gun, not every frame.
var failures := 0
var p: Player
var vm: Viewmodel
func _initialize() -> void: call_deferred("run")
func check(label: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func step(n := 3) -> void:
	for i in n: vm._process(0.0)
func run() -> void:
	create_timer(240).timeout.connect(func() -> void: quit(2))
	p = Player.new(); root.add_child(p); p.set_process(false); p.set_physics_process(false)
	p.cam = Camera3D.new(); p.add_child(p.cam); p.cam.fov = 70; p.cam.current = true
	vm = Viewmodel.new(); vm.detail_enabled = true; vm.player = p; p.cam.add_child(vm); vm.set_process(false)
	vm.mode = "rifle"; vm._cur = "rifle"; vm._equip = 1.0; vm.freeze_t = 0.0
	var worst := -1.0; var worst_id := ""
	var hip_ok := true
	for rid: String in WeaponPresentation.IDS:
		if rid in RifleDB.SIDEARMS: continue
		vm.equip_weapon(rid); vm.weapon_id = rid; vm.mode = "rifle"; vm._cur = "rifle"
		vm._fire_t = -1.0; vm.freeze_t = 0.0
		for mitts in ["", "full", "trigger"]:   # bare, fur mitten (one bag), hunter's mitt
			vm.glove_item = {"": "", "full": "wolf_mitts", "trigger": "hide_mitts"}[mitts]
			vm._clear_key = ""   # search again for this hand shell
			p.aim_k = 0.0; step()
			var hip_t := vm._left.transform
			vm._process(0.0)
			hip_ok = hip_ok and vm._left.transform.origin.distance_to(hip_t.origin) < 0.001
			p.aim_k = 1.0; step(4)
			var before := vm._clear_fix
			var v := vm._over_wood(vm._left, vm._clear_sec)
			print("SIGHT %-24s %-4s fix=(%5.1f deg, %.3f m) over=%.4f ok=%s mitten=%s" % [rid, mitts if mitts != "" else "bare", vm._clear_fix.x, vm._clear_fix.y, v, vm._clear_ok, (vm._left.mitten != null and vm._left.mitten.visible) or (vm._left.trigger_mitt != null and vm._left.trigger_mitt.visible)])
			if v > worst: worst = v; worst_id = rid
			if v > 0.012:
				vm.dbg["tips"] = true; vm._over_wood(vm._left, vm._clear_sec); vm.dbg.erase("tips")
			step(2)
			if vm._clear_fix != before: hip_ok = false
	# live (no freeze): the search is spread over frames - the worst frame stays cheap
	vm.freeze_t = -1.0; p.aim_k = 1.0; vm._clear_key = ""; vm._process(0.0); vm._clear_wait = 1.0
	var worst_ms := 0.0; var frames := 0; var most := 0
	while frames < 60:
		var s0 := vm.sight_clear_steps
		var t0 := Time.get_ticks_usec(); vm._process(0.0); frames += 1
		worst_ms = maxf(worst_ms, float(Time.get_ticks_usec() - t0) / 1000.0)
		most = maxi(most, vm.sight_clear_steps - s0 if vm.sight_clear_steps >= s0 else vm.sight_clear_steps)
		if vm._clear_done and vm._clear_queue.is_empty(): break
	# the cost is asserted structurally (tries per frame); the time is reported (it swings with machine load)
	print("SIGHT_SEARCH worst frame ", snappedf(worst_ms, 0.1), " ms over ", frames, " frames (", vm.sight_clear_steps, " tries)")
	check("The live search finishes within a second, at most %d tries a frame (%d)" % [Viewmodel.CLEAR_TRIES_PER_FRAME, most], vm._clear_done and frames < 60 and most <= Viewmodel.CLEAR_TRIES_PER_FRAME)
	check("Aimed, the support hand stays out of the sight picture on every long gun (worst %.4f on %s, <= 0.012)" % [worst, worst_id], worst <= 0.012)
	check("At the hip the sight correction leaves the hand alone; a found fix is kept", hip_ok)
	print("SIGHT_RESULT ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
