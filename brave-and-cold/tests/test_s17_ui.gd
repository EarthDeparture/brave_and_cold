extends SceneTree
## W25 S17: drying rack tops up to 4; the scroll selection survives a ticking timer; the selection follows the
## crosshair; desk papers fold into one reader; the TASKS tab; the freeze warning; the lookout garden.
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func run() -> void:
	create_timer(240).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	# ---- drying rack: one portion no longer locks the other shelves
	var inv := Inventory.new(); inv.add("knife"); inv.add("venison_cooked", 1)
	var rack := FoodPreservation.new()
	rack.begin(inv)
	check(rack.portions.size() == 1, "one portion on the rack")
	inv.add("trout_cooked", 2)
	check(rack.reason(inv) == "", "a part-loaded rack takes more food (%s)" % rack.reason(inv))
	rack.begin(inv)
	check(rack.portions.size() == 3 and inv.count("trout_cooked") == 0, "topped up to 3/4")
	inv.add("venison_cooked", 3); rack.begin(inv)
	check(rack.portions.size() == FoodPreservation.CAP and inv.count("venison_cooked") == 2, "never past 4 (2 left in the pack)")
	check(rack.reason(inv).contains("full"), "a full rack says so")
	SaveGame.pending = {}; seed(5)
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	w.out_path = ""; w.player.god = true
	# ---- selection key ignores ticking numbers
	check(w._cand_key({"text": "Cooking venison • 12 min left"}) == w._cand_key({"text": "Cooking venison • 11 min left"}), "a ticking timer keeps the same selection key")
	check(w._cand_key({"text": "Take firewood (5 left)"}) == w._cand_key({"text": "Take firewood (4 left)"}), "a changing count too")
	# ---- desk: papers fold into one, the lamp is where you look
	var stand: Vector3 = w.opening.home_point(Vector3(.95, 1.7, -0.2))
	w.player.frozen = true; w.player.sim_on = false; w.player.position = stand
	var lamp: Vector3 = w.fire_lookout.to_global(Vector3(0.68, FireLookout.DECK_Y + 1.12, -1.50))
	var desk: Vector3 = w.opening.home_point(Vector3(.95, .88, -1.35))
	for target in [desk, lamp]:
		var to: Vector3 = target - stand
		w.player.yaw = atan2(-to.x, -to.z); w.player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		await process_frame; w.player.position = stand; w._update_prompt()
		if target == desk:
			var reads := 0
			for a in w.hud.actions: reads += 1 if String(a).begins_with("Read ") else 0
			check(reads == 1 and String(w.hud.actions[0]).begins_with("Read papers"), "the desk shows ONE papers entry (%s)" % str(w.hud.actions))
		else:
			check(String(w.hud.actions[w.hud.action_sel]).begins_with("Switch desk lamp"), "looking at the lamp selects it (%s)" % str(w.hud.actions))
	# ---- tasks tab
	check(w.gear.task_rows().size() >= 2 and w.gear.tasks_open() >= 1, "the TASKS tab lists the work order (%d, %d open)" % [w.gear.task_rows().size(), w.gear.tasks_open()])
	# ---- freezing: pale wash grows toward death, icons quiet until the last seconds
	w.body.core = 33.0; var k33: float = w.hud.freeze_k()
	w.body.core = 29.0; var k29: float = w.hud.freeze_k()
	check(k33 > 0.1 and k29 > 0.8 and k29 > k33, "the freeze wash deepens toward death (%.2f at 33 C, %.2f at 29 C)" % [k33, k29])
	w.body.core = 37.0
	# ---- lookout garden
	check(w.lookout_garden != null and w.greenhouses.has(w.lookout_garden.greenhouse), "a tutorial greenhouse stands by the lookout path")
	if w.lookout_garden != null:
		var gh: Greenhouse = w.lookout_garden.greenhouse
		var d: float = Vector2(gh.global_position.x - w.fire_lookout.global_position.x, gh.global_position.z - w.fire_lookout.global_position.z).length()
		check(d > 15.0 and d < 90.0, "down the path a little from the lookout (%.0f m)" % d)
		check(w.lookout_garden.cabinet.count("radish_seeds") > 0 and w.lookout_garden.cabinet.count("compost") > 0, "its cabinet holds seeds and compost")
		check(Farming.status(gh.plots[LookoutGarden.DEMO_PLOT]).begins_with("radish"), "one bed already growing")
		var sv: Dictionary = w.lookout_garden.to_dict()
		w.lookout_garden.cabinet.load_dict({}); w.lookout_garden.restore(sv)
		check(w.lookout_garden.cabinet.count("radish_seeds") > 0, "the cabinet saves and restores")
	print("S17_TEST checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
