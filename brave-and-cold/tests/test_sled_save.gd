extends SceneTree
## W25 S10 (Troy): quit while riding, load: "Interrupted" on every sled action. The save must leave a rideable sled.
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func boot(pending: Dictionary) -> Node3D:
	SaveGame.pending = pending
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	for f in 30: await process_frame
	return w
func run() -> void:
	create_timer(300).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	seed(77)
	var w: Node3D = await boot({})
	w.out_path = ""; w.player.god = true
	var pts: Array = w.road.points
	var p0: Vector2 = pts[60]; var p1: Vector2 = pts[63]
	var sm: Snowmobile = w.spawn_snowmobile(p0.x, p0.y, atan2(-(p1.x - p0.x), -(p1.y - p0.y)), 10.0)
	w.player.place(p0.x + 1.5, p0.y); for f in 20: await process_frame
	w._mount_vehicle(sm); sm._warm_s = 1.0; sm.try_start()
	sm.sim_input = true; sm.sim_throttle = 1.0
	for f in 120: await process_frame
	sm.sim_throttle = 0.0
	for f in 240: await process_frame
	sm.sim_input = false
	check(w.player.riding == sm, "riding before the save")
	var data: Dictionary = w._save_data()
	print("SAVE player ", data["player"], " vehicles ", data.get("vehicles", []).size())
	w.queue_free(); for f in 5: await process_frame
	var w2: Node3D = await boot(data)
	w2.out_path = ""; w2.player.god = true
	var mine: Snowmobile = null
	for v in w2.get_tree().get_nodes_in_group("vehicles"):
		if v is Snowmobile and (v as Snowmobile).owner_note == "": mine = v
	check(mine != null, "the ridden sled is back")
	if mine == null: quit(1); return
	var hp0: float = w2.player.health; var pos0: Vector3 = w2.player.position
	for f in 120: await process_frame
	print("LOAD player ", w2.player.position, " sled ", mine.global_position, " riding ", w2.player.riding, " airborne ", w2.player.airborne, " hp ", hp0, " -> ", w2.player.health, " moved ", pos0.distance_to(w2.player.position))
	check(w2.player.riding == null or w2.player.riding == mine, "the player is either on it or beside it")
	check(not w2.player.airborne, "the player stands on the ground after loading")
	check(w2.player.health >= hp0 - 0.01, "nothing drains health while standing there (an action would be interrupted)")
	if w2.player.riding == null:
		check(mine.near(w2.player) or w2.player.position.distance_to(mine.global_position) < 4.0, "the player wakes beside the sled")
		w2.player.place(mine.global_position.x + 1.3, mine.global_position.z); for f in 30: await process_frame
		check(mine.can_mount(w2.player), "it can be mounted (%s, %.2f m)" % [str(w2.player.position), w2.player.position.distance_to(mine.global_position)])
	# a slow drain (starving / cold / bleeding) must not interrupt a held action; a hit still does
	w2.player.god = false
	var c := {"hold": 0.6, "auto": true, "act": func() -> void: w2._mount_vehicle(mine)}
	w2._act_begin(c)
	for f in 60:
		w2.player.hurt(0.03, "test drain"); await process_frame
	check(w2.player.riding == mine, "W25 S10: mounting completes while hp drains slowly (%s)" % str(w2.player.riding))
	if w2.player.riding != null: mine.dismount()
	w2.player.place(mine.global_position.x + 1.3, mine.global_position.z); for f in 30: await process_frame
	w2._act_begin(c.duplicate())
	for f in 10: await process_frame
	w2.player.hurt(5.0, "test hit")
	for f in 40: await process_frame
	check(w2.player.riding == null, "a hit during the hold interrupts it")
	print("SLED_SAVE_TEST checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
