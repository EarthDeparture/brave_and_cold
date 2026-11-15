extends SceneTree
## W19n: Troy's airfield drop (31 fps toward the lookout hill, 60+ away) measured in the LIVE game: player
## simulated, infected garrison awake, his own settings (AA / preset). Per view: frame ms, CPU process ms,
## render CPU / GPU ms, draws, and GameWorld's labelled CPU sections. -> PROFAIR lines
var w: Node3D
func _initialize() -> void: call_deferred("run")
func run() -> void:
	create_timer(900).timeout.connect(func() -> void: print("PROFAIR timeout"); quit(2))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps = 0
	root.size = Vector2i(1920, 1080)
	SaveGame.pending = {}; seed(20261114)
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 1500:
		await process_frame
		if w.opening != null and bool(w.get("built")): break
	w.out_path = ""; w.player.god = true
	print("PROFAIR settings graphics=%s aa=%s msaa=%d ssaa=%d" % [Settings.graphics, Settings.aa, root.msaa_3d, root.screen_space_aa])
	var hg: Node3D = null
	for bi in w.outpost.interiors:
		if String(bi.building_id) == "hangar": hg = bi
	var lk: Vector3 = w.fire_lookout.global_position
	var d := Vector3(lk.x - hg.global_position.x, 0, lk.z - hg.global_position.z).normalized()
	var ex: Vector3 = hg.global_position + d * 26.0 + d.cross(Vector3.UP) * 10.0
	w.player.place(ex.x, ex.z)
	if OS.get_cmdline_user_args().has("snow"): w.weather.lock_state(Weather.S.SNOW)
	var vp := root.get_viewport_rid(); RenderingServer.viewport_set_measure_render_time(vp, true)
	for pass_i in 2:
		for vn: String in ["hill", "away"]:
			var tgt: Vector3 = lk + Vector3(0, 10, 0) if vn == "hill" else ex - d * 100.0
			var pp: Vector3 = w.player.global_position
			var dir: Vector3 = (tgt - (pp + Vector3(0, 1.7, 0))).normalized()
			w.player.yaw = atan2(-dir.x, -dir.z); w.player.pitch = asin(clampf(dir.y, -1, 1)) * 0.5
			for f in 90: await process_frame
			w.prof_on = true; w.prof = {}
			var fr := 0.0; var pr := 0.0; var g := 0.0; var c := 0.0; var n := 180
			var t0 := Time.get_ticks_usec()
			for f in n:
				await process_frame
				pr += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
				g += RenderingServer.viewport_get_measured_render_time_gpu(vp); c += RenderingServer.viewport_get_measured_render_time_cpu(vp)
			fr = (Time.get_ticks_usec() - t0) / 1000.0 / n
			w.prof_on = false
			var top: Array = []
			for k: String in w.prof: top.append([float(w.prof[k]) / n, k])
			top.sort(); top.reverse()
			var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			if pass_i == 1:
				print("PROFAIR %s frame=%.2f process=%.2f render_cpu=%.2f gpu=%.2f draws=%d zombies=%d top=%s" % [vn, fr, pr / n, c / n, g / n, draws, w.zombies.size(), str(top.slice(0, 40))])
	# CPU attribution facing away (GPU light): stop one subsystem's processing at a time
	if OS.get_cmdline_user_args().has("cpu"):
		var dir2: Vector3 = (ex - d * 100.0 - ex).normalized()
		w.player.yaw = atan2(-dir2.x, -dir2.z); w.player.pitch = 0.0
		var dl: Array = []
		for key: String in ["wolves", "bears", "deer"]:
			for an in w.get(key): dl.append("%s:%d" % [key[0], int((an as Node3D).global_position.distance_to(w.player.global_position))])
		print("PROFDIST ", dl)
		var vlist := ["base", "no_zombies", "no_animals", "no_snowfall", "no_world_process", "no_viewmodel", "no_hud", "base"]
		if OS.get_cmdline_user_args().has("animals"): vlist = ["base", "no_animals", "animals_anim_off", "no_wolves", "no_bears", "no_deer", "base", "no_animals"]
		for v: String in vlist:
			var off: Array = []
			var groups := {"no_zombies": ["zombies"], "no_animals": ["wolves", "bears", "deer"], "no_snowfall": ["snowfall"], "no_viewmodel": ["viewmodel"], "no_hud": ["hud"], "no_wolves": ["wolves"], "no_bears": ["bears"], "no_deer": ["deer"]}
			if v == "animals_anim_off":
				for key: String in ["wolves", "bears", "deer"]:
					for an in w.get(key):
						for ap in (an as Node).find_children("*", "AnimationPlayer", true, false):
							off.append([ap, (ap as Node).process_mode]); (ap as Node).process_mode = Node.PROCESS_MODE_DISABLED
			for key: String in groups.get(v, []):
				var val: Variant = w.get(key)
				var nodes: Array = val if val is Array else [val]
				for n in nodes:
					if n is Node and is_instance_valid(n): off.append([n, (n as Node).process_mode]); (n as Node).process_mode = Node.PROCESS_MODE_DISABLED
			if v == "no_world_process": w.set_process(false)
			for f in 60: await process_frame
			var t0 := Time.get_ticks_usec(); var n2 := 180
			var pr2 := 0.0; var ph := 0.0
			for f in n2:
				await process_frame
				pr2 += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0; ph += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
			print("PROFCPU %s frame=%.2f process=%.2f physics=%.2f" % [v, (Time.get_ticks_usec() - t0) / 1000.0 / n2, pr2 / n2, ph / n2])
			for o: Array in off: (o[0] as Node).process_mode = o[1]
			w.set_process(true)
	if OS.get_cmdline_user_args().has("children"):   # every GameWorld child (subtree) off in turn
		print("PROFCNT wolves=%d bears=%d deer=%d zombies=%d" % [w.wolves.size(), w.bears.size(), w.deer.size(), w.zombies.size()])
		var base_ms := 0.0
		var kids: Array = [null] + w.get_children()
		for c in kids:
			var pm := 0
			if c != null:
				pm = (c as Node).process_mode; (c as Node).process_mode = Node.PROCESS_MODE_DISABLED
			for f in 30: await process_frame
			var t0 := Time.get_ticks_usec()
			for f in 90: await process_frame
			var ms := (Time.get_ticks_usec() - t0) / 1000.0 / 90.0
			if c == null: base_ms = ms
			elif base_ms - ms > 0.25: print("PROFCHILD %s (%s) saves %.2f ms (%.2f)" % [(c as Node).name, (c as Node).get_class(), base_ms - ms, ms])
			if c != null: (c as Node).process_mode = pm
		print("PROFCHILD base %.2f" % base_ms)
	quit(0)
