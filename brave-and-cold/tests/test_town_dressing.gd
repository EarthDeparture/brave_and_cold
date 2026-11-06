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
	print("TOWN_DRESSING_TEST failures=", failures)
	quit(1 if failures else 0)
