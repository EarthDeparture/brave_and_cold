extends SceneTree
## W25 S14 (Troy): infected walked through the airfield buildings' walls. A walker pressed at every outpost
## interior's walls (all four sides, away from the doors) must stay outside.
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func run() -> void:
	create_timer(200).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(11)
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	w.out_path = ""; w.player.god = true
	check(w.outpost != null and not w.outpost.interiors.is_empty(), "the airfield has enterable buildings (%d)" % (w.outpost.interiors.size() if w.outpost != null else 0))
	var z: Zombie = w._add_zombie(w.player.position + Vector3(5, 0, 0), 4242)
	z.set_process(false); z.set_physics_process(false)
	var through := 0; var tried := 0; var pthrough := 0; var ptried := 0
	for b in w.outpost.interiors + w.outpost.blocks:
		var hx: float = b.get("hx"); var hz: float = b.get("hz")
		var ex := hx; var ez := hz   # the walls may stand past the floor's half size (the tents' sloped sides)
		var wl = b.get("_walls")
		if wl is Array:
			for r: Rect2 in wl:
				ex = maxf(ex, maxf(absf(r.position.x), absf(r.end.x))); ez = maxf(ez, maxf(absf(r.position.y), absf(r.end.y)))
		var doors: Dictionary = b.get("doors") if b.get("doors") is Dictionary else {}
		for side in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			for t in [-0.6, -0.25, 0.25, 0.6]:
				var loc := Vector2(side.x * (ex + 0.7) + absf(side.y) * t * hx, side.y * (ez + 0.7) + absf(side.x) * t * hz)
				var near_door := false
				for dn in doors:
					var c: Vector2 = doors[dn].c
					if c.distance_to(loc) < 3.0: near_door = true
				if near_door: continue
				var start: Vector3 = b.to_global(Vector3(loc.x, 0, loc.y)); start.y = w._ground_y(start.x, start.z)
				var inside: Vector3 = b.to_global(Vector3(loc.x * 0.2, 0, loc.y * 0.2))
				z.global_position = start; z._hx = 1e9
				tried += 1
				for f in 90:
					z._target = inside
					z.look_at(Vector3(inside.x, z.global_position.y + 0.001, inside.z), Vector3.UP)
					z._move(1.6, 1.0 / 30.0)
				var l: Vector2 = b.to_local_xz(z.global_position.x, z.global_position.z)
				if absf(l.x) < hx - 0.5 and absf(l.y) < hz - 0.5:
					through += 1
					print("THROUGH ", b.get("building_id"), b.get("block_id"), " side ", side, " t ", t, " -> local ", l, " hx ", hx, " hz ", hz)
				# the unseen crowd (noise drag, horde moves): stepped by Population._free_step, never by an actor
				var pv := Vector2(start.x, start.z); var goal := Vector2(inside.x, inside.z)
				for f in 40: pv = w.pop._free_step(pv, (goal - pv).limit_length(1.2))
				var pl: Vector2 = b.to_local_xz(pv.x, pv.y)
				ptried += 1
				if absf(pl.x) < hx - 0.5 and absf(pl.y) < hz - 0.5:
					pthrough += 1
					if pthrough < 12: print("PTHROUGH ", b.get("building_id"), b.get("block_id"), " ", b.get_class(), " hx ", hx, " hz ", hz, " centre_blocked=", w._blocked_at(b.global_position.x, b.global_position.z), " in_colliders=", w.colliders.has(b), " has_contains=", b.has_method("contains_xz"))
	check(tried > 20 and through == 0, "a walker pushed at the airfield walls never gets inside but by a door (%d / %d through)" % [through, tried])
	check(w.pop.blocked_at.is_valid() and ptried > 20 and pthrough == 0, "the unseen crowd (drag / horde steps) never ends up inside an airfield building (%d / %d)" % [pthrough, ptried])
	print("OUTPOST_WALLS_TEST checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
