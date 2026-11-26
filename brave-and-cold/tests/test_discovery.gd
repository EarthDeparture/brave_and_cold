extends SceneTree
## W25 S11: the valley's named places show their card once, with the discovery stinger.
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func run() -> void:
	create_timer(200).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(3)
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	w.out_path = ""; w.player.god = true
	var lms: Array = w._world_landmarks()
	var ids := lms.map(func(l: Dictionary) -> String: return String(l.id))
	print("LANDMARKS ", ids)
	check(ids.has("hamlet") and ids.has("store") and ids.has("lookout"), "the hamlet, the store and the lookout are named places")
	check(ResourceLoader.exists(w.hud.STINGER), "the stinger is imported")
	var hm: Dictionary = lms[ids.find("hamlet")]
	w.discovered.erase("hamlet")
	var p0: int = w.hud.stinger_plays
	w.player.place(hm.pos.x, hm.pos.y); for f in 20: await process_frame
	w._tick_discover(0.0, true)
	check(w.hud.place_card_name() == String(hm.name) and w.hud.stinger_plays == p0 + 1, "reaching the hamlet shows its card and plays the stinger (%s, %d)" % [w.hud.place_card_name(), w.hud.stinger_plays - p0])
	w._tick_discover(0.0, true)
	check(w.hud.stinger_plays == p0 + 1, "only the first time")
	print("DISCOVERY_TEST checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
