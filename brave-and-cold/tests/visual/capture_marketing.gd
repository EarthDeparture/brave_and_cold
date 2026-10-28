extends SceneTree
## Marketing-only capture harness. Normal world processing; no player save writes.
## Fixed-step movie output is engine footage, not a real-time performance measurement.
const FPS := 30
var w: Node3D
var out := "res://shots/marketing-2026-10-26/pilot"
var mode := "pilot"
var selected := "all"
var notes: Array[Dictionary] = []
var staged: Zombie
var walk_target := Vector3.ZERO
var native_frames := false

func _initialize() -> void: call_deferred("run")

func wait_frames(count: int) -> void:
	for i in count: await process_frame
	await RenderingServer.frame_post_draw

func view(eye: Vector3, target: Vector3, fov := 70.0) -> void:
	w.player.frozen = true
	w.player.sim_on = false
	w.player.sim_dir = Vector3.ZERO
	w.player.position = eye
	w.player.rotation = Vector3.ZERO
	w.player._ready_ground = true
	w.player._last_pos = eye
	w.player.reset_jump()
	w.player.cam.position = Vector3.ZERO
	w.player.cam.look_at(target)
	w.player.yaw = w.player.cam.rotation.y
	w.player.pitch = w.player.cam.rotation.x
	w.player.cam.fov = fov
	w.terrain.set_camera(w.player.cam)

func setup_time(hour: float, state: int) -> void:
	w.clock.day = 1
	w.clock.hour = hour
	w.clock.total_game_s = maxf(0, (hour - LookoutAssignment.START_HOUR) * 3600)
	w.clock.time_scale = GameClock.OPENING_TIME_SCALE
	w.opening_state.last_s = w.clock.total_game_s
	w.opening_state.align_calendar(1, hour, w.clock.total_game_s, true)
	w.weather.lock_state(state)
	w.weather.advance(120, 0)
	w.sky_rig.apply_hour(hour)
	w.sky_rig.apply_shelter(0)
	w.player.god = true
	w.needs.calories = 2100
	w.needs.water = 90
	w.needs.fatigue = 0
	w.body.core = 37
	w.player.health = 100
	w.hud.show_monitor = false
	w.hud.show_dev = false
	w.hud.hide()
	w.viewmodel.show()
	w.rifle_up = false
	if w.inv.count("axe") > 0: w.inv.remove("axe", w.inv.count("axe"))
	if w.inv.count("work_gloves") == 0: w.inv.add("work_gloves")
	w.inv.extra["hands"] = "work_gloves"
	w.opening.state.receiver_on = false
	w.opening.fire.set_fuel(7200)
	w.opening.update_presentation()
	if staged != null and is_instance_valid(staged):
		w.zombies.erase(staged)
		staged.queue_free()
		staged = null

func setup_shot(id: String) -> Dictionary:
	setup_time(14.5, Weather.S.CLEAR)
	var note: Dictionary = {"id": id, "capture_type": "staged in-engine gameplay", "camera": "player eye", "fps": FPS}
	match id:
		"hero", "hero_early", "library_hero":
			setup_time(18.15 if id != "hero_early" else 17.65, Weather.S.CLEAR)
			var origin: Vector3 = w.fire_lookout.global_position
			var angle := 3 * TAU / 4 + .4
			var radius := 48.0 if id != "library_hero" else 95.0
			var eye := origin + Vector3(cos(angle) * radius, 0, sin(angle) * radius)
			eye.y = w.player.ground_at(eye.x, eye.z) + Player.EYE
			var target := origin + Vector3(0, FireLookout.DECK_Y * .58, 0)
			view(eye, target, 59 if id != "library_hero" else 56)
			w.viewmodel.hide()
			note.capture_type = "in-engine establishing view"
			note.camera = "ground-level establishing camera, no actor movement"
		"shelter":
			setup_time(17.8, Weather.S.FLURRY)
			var eye: Vector3 = w.opening.home_point(Vector3(.40, Player.EYE, .25))
			var target: Vector3 = w.opening.home_point(Vector3(-1.45, .70, 1.05))
			view(eye, target)
			w.inv.add("wood", 2)
			note.action = "actual stove fuel interaction through the game's ActionRunner"
		"trail":
			setup_time(14.7, Weather.S.FLURRY)
			var path: Array = w.fire_lookout.site.path.points_world_xyz
			var a: Array = path[75]
			var b: Array = path[104]
			var eye := Vector3(a[0], w.player.ground_at(a[0], a[2]) + Player.EYE, a[2])
			walk_target = Vector3(b[0], w.player.ground_at(b[0], b[2]) + Player.EYE, b[2])
			view(eye, eye + Vector3(walk_target.x - eye.x, -.10, walk_target.z - eye.z).normalized() * 15)
			note.action = "normal Player movement via existing simulation-input API"
		"maintenance":
			setup_time(13.0, Weather.S.CLOUDY)
			var relay: Node3D = w.opening.relay
			view(relay.to_global(Vector3(.35, Player.EYE, 1.80)), relay.to_global(Vector3(0, 1.13, .5)))
			w.opening_state.repair_stage = 0
			note.action = "actual cabinet inspection through the game's ActionRunner"
		"town":
			var store: Store = w.stores[0]
			var eye: Vector3 = store.to_global(Vector3(-4.5, 0, 12.5))
			eye.y = w.player.ground_at(eye.x, eye.z) + Player.EYE
			view(eye, store.to_global(Vector3(0, 1.6, 0)))
		"desk":
			setup_time(17.8, Weather.S.FLURRY)
			view(w.opening.home_point(Vector3(.15, Player.EYE, .40)), w.opening.home_point(Vector3(1.65, 1.0, -1.25)))
			w.opening.state.receiver_on = true
			w.opening.update_presentation()
			note.action = "desk receiver powered; carried receiver on charging dock"
		"wildlife":
			setup_time(14.8, Weather.S.CLEAR)
			var point := Vector3.ZERO
			var eye := Vector3.ZERO
			var best_score := -INF
			for deer: Deer in w.deer.slice(maxi(0, w.deer.size() - 6)):
				for index in 24:
					var angle := float(index) * TAU / 24
					var candidate: Vector3 = deer.global_position + Vector3(cos(angle) * 17, 0, sin(angle) * 17)
					candidate.y = w.player.ground_at(candidate.x, candidate.z) + Player.EYE
					var ray: Vector3 = deer.global_position + Vector3.UP * 1.1 - candidate
					if HitZones.world_block(w.terrain, w.forest, candidate, ray.normalized(), ray.length()) < ray.length() - .5: continue
					var tree: Dictionary = w.forest.nearest_tree(candidate, ray.normalized(), 8, false)
					var clearance: float = float(tree.get("d", 8.0))
					var score: float = clearance - absf(candidate.y - deer.global_position.y - Player.EYE)
					if score > best_score:
						best_score = score; point = deer.global_position; eye = candidate
			view(eye, point + Vector3.UP * 1.1, 58)
			note.action = "existing naturally spawned deer; no animal repositioning"
		"threat":
			setup_time(15.0, Weather.S.CLOUDY)
			var path: Array = w.fire_lookout.site.path.points_world_xyz
			var a: Array = path[165]
			var b: Array = path[175]
			var eye := Vector3(a[0], w.player.ground_at(a[0], a[2]) + Player.EYE, a[2])
			var heading := Vector3(b[0] - a[0], 0, b[2] - a[2]).normalized()
			var point := eye + heading * 9.5 + heading.cross(Vector3.UP) * 1.4
			var clear: Vector2 = w.forest.resolve_trunks(point.x, point.z, .8)
			point.x = clear.x; point.z = clear.y
			point.y = w.player.ground_at(point.x, point.z)
			view(eye, point + Vector3.UP * 1.05)
			staged = w._new_zombie(point, 71926)
			staged.rotation.y = atan2(heading.x, heading.z)
			var cue := eye + Vector3.LEFT
			w.audio.play_at("hammer", cue, -8, 1, 4, 35)
			w.noise_bus.emit_noise(cue, 35, null)
			note.action = "one staged anonymous infected reacting to an offscreen impact through normal NoiseBus and AI; no named story outcome"
		_:
			push_error("Unknown marketing shot: " + id)
	note.eye = [w.player.position.x, w.player.position.y, w.player.position.z]
	note.hour = w.clock.hour
	note.seed = w.opening_state.seed_value
	return note

func film(id: String, note: Dictionary) -> void:
	var frames := FPS * (6 if id in ["hero", "town", "wildlife", "threat"] else 7)
	if native_frames: DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out + "/frames/" + id))
	note["first_movie_frame"] = Engine.get_frames_drawn()
	note["frame_count"] = frames
	note["start_position"] = [w.player.position.x, w.player.position.y, w.player.position.z]
	var wood_before: int = w.inv.count("wood")
	for index in frames:
		if id == "trail":
			w.player.frozen = false
			w.player.sim_on = true
			var direction: Vector3 = walk_target - w.player.position
			direction.y = 0
			w.player.sim_dir = direction.normalized()
			w.player.yaw = lerp_angle(w.player.yaw, atan2(-direction.x, -direction.z), .04)
			w.player.pitch = -.055
		if index == FPS and id in ["shelter", "maintenance"]:
			var entries: Array = w.opening.actions()
			for entry: Dictionary in entries:
				if (id == "shelter" and entry.get("tag", "") == "stoke") or (id == "maintenance" and String(entry.get("text", "")) == "Inspect transfer cabinet"):
					entry["auto"] = true
					w._act_begin(entry)
					break
		await process_frame
		await RenderingServer.frame_post_draw
		if native_frames:
			var image := root.get_texture().get_image()
			if image.get_size() != Vector2i(1920, 1080): push_error("Native frame resolution changed"); quit(1)
			image.save_jpg(out + "/frames/" + id + "/%04d.jpg" % index, .98)
		if index == FPS * 4:
			root.get_texture().get_image().save_png(out + "/" + id + "-action.png")
	w.player.sim_dir = Vector3.ZERO
	w.player.frozen = true
	note["last_movie_frame"] = Engine.get_frames_drawn()
	note["end_position"] = [w.player.position.x, w.player.position.y, w.player.position.z]
	if id == "shelter":
		note["wood_consumed"] = wood_before - int(w.inv.count("wood"))
		if note.wood_consumed != 1: push_error("Stove capture did not consume one log"); quit(1)
	if id == "maintenance":
		note["repair_stage_after"] = w.opening_state.repair_stage
		if note.repair_stage_after != 1: push_error("Cabinet inspection did not complete"); quit(1)
	print("MARKETING_FILM ", JSON.stringify(note))

func wide_still() -> void:
	setup_shot("library_hero")
	await wait_frames(20)
	var wide := SubViewport.new()
	wide.size = Vector2i(3840, 1240)
	wide.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	wide.world_3d = root.world_3d
	wide.msaa_3d = Viewport.MSAA_4X
	wide.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	root.add_child(wide)
	var camera := Camera3D.new()
	wide.add_child(camera)
	camera.global_transform = w.player.cam.global_transform
	camera.fov = w.player.cam.fov
	camera.far = w.player.cam.far
	camera.current = true
	await wait_frames(12)
	var image := wide.get_texture().get_image()
	if image.get_size() != Vector2i(3840, 1240): push_error("Wide capture resolution incorrect"); quit(1)
	image.save_png(out + "/library_hero.png")
	wide.queue_free()
	print("MARKETING_WIDE_STILL 3840x1240")

func take_still(id: String) -> void:
	await wait_frames(36)
	var path := out + "/" + id + ".png"
	var result := root.get_texture().get_image().save_png(path)
	if result != OK: push_error("Could not save " + path); quit(1)
	print("MARKETING_STILL ", id)

func run() -> void:
	create_timer(180).timeout.connect(func() -> void: push_error("Marketing capture timeout"); quit(2))
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("capture_out="): out = arg.trim_prefix("capture_out=")
		if arg.begins_with("capture_mode="): mode = arg.trim_prefix("capture_mode=")
		if arg.begins_with("shot="): selected = arg.trim_prefix("shot=")
		if arg == "native_frames=1": native_frames = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = Vector2i(1920, 1080)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	root.msaa_3d = Viewport.MSAA_4X
	root.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	SaveGame.pending = {}
	seed(20261026)
	w = load("res://world/game_world.gd").new()
	root.add_child(w)
	for i in 700:
		await process_frame
		if w.built: break
	if not w.built: push_error("World build failed"); quit(1); return
	w.out_path = "marketing-no-autosave"
	w._frames = 1000
	w._autosave_t = -10000
	w.player.sim_on = false
	w.player.frozen = true
	w.hud.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var ids: Array = ["hero", "shelter", "trail", "maintenance", "town", "desk", "wildlife", "threat"] if selected == "all" else [selected]
	for id: String in ids:
		if id == "library_hero":
			root.size = Vector2i(3840, 1240)
			root.content_scale_size = Vector2i(3840, 1240)
			DisplayServer.window_set_size(Vector2i(3840, 1240))
		var note := setup_shot(id)
		await take_still(id)
		if mode == "movie": await film(id, note)
		notes.append(note)
	if native_frames and selected == "all": await wide_still()
	var receipt := {"date": "2026-10-26", "gpu": RenderingServer.get_video_adapter_name(), "renderer": "Forward+ D3D12", "resolution": [1920, 1080], "antialiasing": "4x MSAA and FXAA capture settings", "native_frames": native_frames, "mode": mode, "notes": notes, "save_policy": "Fresh in-memory state; autosave disabled; no player save read or written", "limitations": "Controlled scenes, hidden HUD, configured weather/time/gear, god mode, and fixed timestep. Normal world, animation and AI processing. Not unassisted play or a real-time performance benchmark. Source JPEG frames at native resolution are authoritative video images; AVI is used for audio only."}
	var file := FileAccess.open(out + "/capture.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(receipt, "  "))
	file.close()
	w.queue_free()
	await process_frame
	SaveGame.pending = {}
	print("MARKETING_CAPTURE_COMPLETE")
	quit()
