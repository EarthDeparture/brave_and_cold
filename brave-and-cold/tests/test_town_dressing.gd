extends SceneTree
## P6: the road town is dressed - poles with conductors along the hamlet-store stretch, wrecks, oil tank, mailboxes,
## fence - every prop inside the tree-free road corridor (no tree / cabin moves), solid props block walkers.
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func run() -> void:
	create_timer(300).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 2400:
		await process_frame
		if bool(w.get("built")): break
	var t = w.town
	check(t != null, "town dressing built")
	if t == null: quit(1); return
	var kinds := {}
	for p: Dictionary in t.props: kinds[p.kind] = int(kinds.get(p.kind, 0)) + 1
	print("TOWN_PROPS ", kinds)
	check(int(kinds.get("power_pole", 0)) >= 6 and t.find_child("PowerLines", true, false) != null, "power line with conductors along the town road")
	check(kinds.has("wreck_pickup") and kinds.has("wreck_sedan") and kinds.has("oil_tank"), "wrecks and the store's oil tank are placed")
	check(int(kinds.get("mailbox", 0)) == 3 and int(kinds.get("fence_rail", 0)) == 5, "hamlet road: mailboxes and fence")
	var inside := true
	for p: Dictionary in t.props:
		var v: Vector3 = p.pos
		var ok: bool = w.road.is_near(v.x, v.z, 12.5)
		var clear := true
		for k in 8:   # no trunk within 2.5 m (the store lot is cleared but off the corridor)
			var a2 := TAU * k / 8.0
			clear = clear and w.forest.trunks_on_segment(v.x, v.z, v.x + cos(a2) * 2.5, v.z + sin(a2) * 2.5) == 0
		if not (ok or clear): print("OUTSIDE ", p.kind, " ", v)
		inside = inside and (ok or clear)
	check(inside, "every prop stands in the road corridor or a cleared lot, clear of trunks")
	var bodies: int = t.find_children("*", "StaticBody3D", true, false).size()
	check(bodies >= int(kinds.get("power_pole", 0)) + 3, "poles, wrecks and tank block walkers (%d bodies)" % bodies)
	# W3 Zomboid search: every wreck has two seeded stashes, searchable, and they survive a save
	check(t.stashes.size() == 4, "4 searchable stashes on the 2 wrecks (%d)" % t.stashes.size())
	var c0: StorageChest = t.stashes[0][0]
	check(not c0.is_empty(), "a glovebox holds something on a new game")
	var t2 = load("res://world/town_dressing.gd").new(); w.add_child(t2)
	c0.contents.clear(); var d: Dictionary = t.to_dict()
	t2.build(w, d)
	var c1: StorageChest = t2.stashes[0][0]
	check(c1.is_empty(), "an emptied glovebox stays empty after save / load")
	check(Settings.recommended_graphics("NVIDIA GeForce GTX 1080 Ti") == "balanced" and Settings.recommended_graphics("NVIDIA GeForce RTX 4070") == "quality" and Settings.recommended_graphics("Intel(R) UHD Graphics 620") == "performance", "first-run graphics preset follows the GPU")
	print("TOWN_DRESSING_TEST failures=", failures)
	quit(1 if failures else 0)
