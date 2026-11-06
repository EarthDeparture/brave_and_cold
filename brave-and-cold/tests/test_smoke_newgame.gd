extends SceneTree
## P3 smoke: the real player path. Main menu -> New Game -> world builds with the story on -> D1 work order
## listed -> two tasks done -> save -> back to the menu -> Continue -> same day, time, story and task progress.
## (11-01: the story silently went missing on a real New Game and 80+ tests did not notice.) Test save slot only.
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func wait_world(max_frames := 3000) -> Node:
	for f in max_frames:
		await process_frame
		var w := current_scene
		if w != null and w.get("opening") != null and bool(w.get("built")) and w.get("hud") != null: return w
	return null
func wait_menu() -> Node:
	for f in 600:
		await process_frame
		if current_scene != null and current_scene.has_method("_continue"): return current_scene
	return null
func run() -> void:
	create_timer(560).timeout.connect(func() -> void: push_error("smoke timeout"); quit(2))
	SaveGame.delete()
	change_scene_to_file("res://ui/main_menu.tscn")
	var menu := await wait_menu()
	check(menu != null, "main menu boots")
	if menu == null: quit(1); return
	var t0 := Time.get_ticks_msec()
	menu._new_game_now()
	var w := await wait_world()
	check(w != null, "New Game builds the world (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))
	if w == null: quit(1); return
	var op: LookoutOpening = w.opening
	check(w.clock.day == 1 and op != null and op.shift != null and op.state.enabled, "story is on: lookout assignment + shift work on day 1")
	var p0: Vector2i = op.shift.progress()
	var next0: String = op.shift.next_task_title()
	print("SMOKE order ", p0, " next=", next0, " hour=", w.clock.hour, " day=", w.clock.day)
	check(p0.y > 0 and next0 != "" and not next0.begins_with("All listed"), "day 1 work order has open tasks")
	op.shift.take_readings()
	check(op.shift.progress().x == p0.x, "a reading before the 06:30 window does not count (D1 starts 05:30)")
	var gs: float = w.clock.advance((7.0 - w.clock.hour) * 3600.0 / w.clock.time_scale); op.advance(gs)
	op.shift.take_readings(); op.shift.sight()
	var p1: Vector2i = op.shift.progress()
	print("SMOKE after readings at %.2f h: %s" % [w.clock.hour, str(p1)])
	check(p1.x == p0.x + 1, "morning weather readings complete the first work-order task")
	check(op.shift.next_task_title() != next0, "the work order moves on to the next task")
	var hour: float = w.clock.hour; var total: float = w.clock.total_game_s
	var pos: Vector3 = w.player.position
	check(w.save_game() and SaveGame.path() == SaveGame.TEST_PATH, "save writes the test slot")
	var saved := SaveGame.read()
	check(String(saved.get("mode", "")) == "story" and saved.has("opening"), "save records story mode and the lookout block")
	change_scene_to_file("res://ui/main_menu.tscn")
	menu = await wait_menu()
	check(menu != null, "back to the main menu")
	if menu == null: quit(1); return
	menu._continue()
	w = await wait_world()
	check(w != null, "Continue rebuilds the world from the save")
	if w == null: quit(1); return
	op = w.opening
	check(op != null and op.state.enabled, "story survives save -> continue")
	check(w.clock.day == 1 and absf(w.clock.total_game_s - total) < 120.0 and absf(w.clock.hour - hour) < 0.1, "clock restored (%.0f s vs %.0f s)" % [w.clock.total_game_s, total])
	check(op.shift.progress() == p1, "work-order progress restored (%s vs %s)" % [str(op.shift.progress()), str(p1)])
	check(w.player.position.distance_to(pos) < 2.0, "player restored where they saved")
	SaveGame.delete()
	print("SMOKE_NEWGAME_TEST checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
