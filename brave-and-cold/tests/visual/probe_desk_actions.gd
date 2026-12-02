extends SceneTree
## W25 S17: what the prompt list holds at the lookout desk (Troy: scrolling forever to find the lamp).
func _initialize() -> void: call_deferred("run")
func run() -> void:
	create_timer(200).timeout.connect(func() -> void: quit(2))
	SaveGame.pending = {}; seed(5)
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	w.out_path = ""; w.player.god = true
	var lk: Node3D = w.fire_lookout
	var lamp: Node3D = lk.get_node_or_null("LookoutDeskLamp")
	var desk: Vector3 = w.opening.home_point(Vector3(.95, .88, -1.35))
	var stand: Vector3 = w.opening.home_point(Vector3(.95, 1.7, -0.2))
	w.player.frozen = true; w.player.sim_on = false; w.player.position = stand; w.player._ready_ground = true
	for target in [["desk", desk], ["lamp", lamp.global_position if lamp != null else desk], ["panel", w.opening.home_point(Vector3(0, 1.15, -2.08))]]:
		var to: Vector3 = target[1] - stand
		w.player.yaw = atan2(-to.x, -to.z); w.player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		for f in 3: await process_frame
		w.player.position = stand; w._update_prompt()
		print("PROBE look=", target[0], " n=", w.hud.actions.size(), " sel=", w.hud.action_sel)
		for a in w.hud.actions: print("   ", a)
	quit(0)
