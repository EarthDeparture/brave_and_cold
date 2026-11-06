extends SceneTree
## P1: TLD empty view. With a hatchet only in the pack, nothing is in the hands; an attack raises the hatchet
## and swings at once; it lowers again when idle. The rifle keeps its own raise. The hatchet head is forged steel.
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func freeze(node: Node) -> void:
	node.set_process(false); node.set_physics_process(false)
	for child: Node in node.get_children(): freeze(child)
func run() -> void:
	create_timer(240).timeout.connect(func() -> void: quit(2))
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for frame in 600:
		await process_frame
		if w.opening != null and w.gear != null: break
	freeze(w)
	var vm: Viewmodel = w.viewmodel
	w.rifle_up = false
	if w.inv.count("axe") == 0: w.inv.add("axe")
	w.melee_up_t = 0.0; w._update_viewmodel()
	check(vm.mode == "none", "idle with a hatchet in the pack: empty view (mode %s)" % vm.mode)
	vm._cur = vm.mode; vm._equip = 1.0; vm._process(0.0)
	check(not vm._axe.visible and not vm._right.visible and not vm._left.visible and not vm._sl_r.visible, "empty view shows no tool, hands or sleeves")
	w._attack_cd = 0.0; w._attack()
	check(vm.mode == "axe" and vm._cur == "axe" and vm._swing_t >= 0.0 and w.melee_up_t > 5.0, "attack raises the hatchet and swings on the same press")
	vm._process(0.016)
	check(vm._axe.visible and vm._right.visible and vm._equip < 1.0, "hatchet rises from below while swinging")
	w.melee_up_t = 0.0; w._update_viewmodel()
	check(vm.mode == "none", "hatchet lowers again when idle")
	w.inv.remove("axe", w.inv.count("axe")); w.melee_up_t = 0.0; w._update_viewmodel()
	check(vm.mode == "none", "no tool: empty view, not idle fists")
	w._attack_cd = 0.0; w._attack()
	check(vm.mode == "fists" and vm._cur == "fists", "unarmed attack raises the fists")
	if w.inv.count("rifle") == 0: w.inv.add("rifle")
	w.rifle_up = true; w._update_viewmodel()
	check(vm.mode == "rifle", "rifle up keeps the rifle")
	var head := false
	for i in vm._axe.mesh.get_surface_count():
		var m := vm._axe.get_surface_override_material(i)
		head = head or (m is ShaderMaterial and m.resource_name == "vm_axe_head")
	check(head, "hatchet head uses the forged-steel material (not the blue glossy block)")
	print("VIEWMODEL_P1_TEST failures=", failures)
	quit(1 if failures else 0)
