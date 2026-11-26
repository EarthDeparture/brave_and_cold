extends SceneTree
## W20e: fuel sources (wreck siphon, store drum, Northwind fuel farm) and Mara's crew sled at the logging junction.
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func find(fp: FuelPoints, prefix: String) -> Dictionary:
	for pt: Dictionary in fp.points:
		if String(pt.id).begins_with(prefix): return pt
	return {}
func run() -> void:
	create_timer(170).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(20261119)
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 700:
		await process_frame
		if w.opening != null and w.hud != null and w.fuel_points != null: break
	w.out_path = ""; w.player.god = true
	var fp: FuelPoints = w.fuel_points
	var wreck := find(fp, "wreck"); var drum := find(fp, "store_drum"); var avgas := find(fp, "farm0"); var diesel := find(fp, "farm1")
	check(not wreck.is_empty() and not drum.is_empty() and not avgas.is_empty() and not diesel.is_empty(), "wrecks, Rowan's drum and the three farm tanks are fuel points (%d)" % fp.points.size())
	check(fp._drum != null, "the store drum is built beside the oil tank")
	# siphon needs a hose and a can
	w.player.place(wreck.pos.x, wreck.pos.z); for i in 5: await process_frame
	var a: Dictionary = fp._action(wreck)
	check(not a.has("hold") and String(a.text).contains("empty fuel can"), "no can: the wreck prompt says why")
	w.inv.add("gas_can_empty", 1)
	a = fp._action(wreck)
	check(not a.has("hold") and String(a.text).contains("siphon hose"), "no hose: you cannot siphon")
	w.inv.add("siphon_hose", 1)
	a = fp._action(wreck)
	var l0: float = wreck.litres
	check(a.has("hold") and float(a.hold) >= 5.0, "with a can and a hose, siphoning is a slow hold")
	a.act.call()
	check(w.inv.count("gas_can") == 1 and w.inv.count("gas_can_empty") == 0 and float(wreck.litres) == l0 - 5.0, "siphoning fills one 5 L can from a finite tank")
	check(String(fp._action(diesel).text).contains("gasoline"), "diesel is refused for the sled")
	check(String(fp._action(find(fp, "farm2")).text).contains("kerosene"), "Jet A-1 is refused for the sled")
	# Mara's crew sled
	var cs: Snowmobile = fp.crew_sled
	check(cs != null and cs.owner_note == "mara" and cs.locked() and is_equal_approx(cs.fuel_l, 3.0), "Mara's crew sled waits at the junction with 3 L, locked during the working day")
	var t := Vector2(w.fire_lookout.global_position.x, w.fire_lookout.global_position.z)
	check(not w.road.is_near(cs.global_position.x, cs.global_position.z, 4.0) and w.road.is_near(cs.global_position.x, cs.global_position.z, 12.0), "it sits on the pull-off, off the running surface")
	w.player.place(cs.global_position.x + 1.0, cs.global_position.z + 1.0); for i in 5: await process_frame
	check(not cs.can_mount(w.player) and cs.near(w.player), "before 17:10 it cannot be taken (player %s sled %s)" % [str(w.player.global_position), str(cs.global_position)])
	w.story_skip_to(1, 17.5)
	check(not cs.locked() and cs.can_mount(w.player), "after the crew leaves on foot, it is anyone's")
	# pour the can in
	var f0 := cs.fuel_l
	var cands: Array = []
	w._vehicle_extras(cs, cs.global_position + Vector3.UP * 0.8, cands)
	var pour: Dictionary = {}; var box: Dictionary = {}
	for c: Dictionary in cands:
		if String(c.text).begins_with("Pour"): pour = c
		if String(c.text).begins_with("Empty the rack"): box = c
	check(not pour.is_empty() and not box.is_empty(), "beside the sled: pour fuel and the rack box are offered")
	pour.act.call()
	check(is_equal_approx(cs.fuel_l, f0 + 5.0) and w.inv.count("gas_can_empty") == 1, "a can adds 5 L and gives the empty can back")
	box.act.call()
	check(cs.cargo.is_empty() and w.inv.count("gas_can_empty") == 2 and w.inv.count("siphon_hose") == 2, "the rack box holds an empty can and a hose")
	var sd: Dictionary = JSON.parse_string(JSON.stringify(w._save_data()))
	var saved_mara := false
	for v: Dictionary in sd.vehicles: saved_mara = saved_mara or String(v.owner) == "mara"
	check(saved_mara and absf(float(sd.fuel.litres[String(wreck.id)]) - float(wreck.litres)) < .01, "fuel left in each source and the crew sled survive saving")
	print("RESULT %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
