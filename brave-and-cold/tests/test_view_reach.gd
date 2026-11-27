extends SceneTree
## W25 S16 (Troy: draw only as far as the fog lets you see): the camera's far plane follows the weather's fog - full
## on clear / cloudy days, closed where the fog is 99.5 % in light snow, snow and blizzard; off with the A/B switch.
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
	w.out_path = ""; w.player.god = true; w.clock.hour = 12.0; w.clock.time_scale = 0.0
	var fars := {}
	for s in [Weather.S.CLEAR, Weather.S.CLOUDY, Weather.S.FLURRY, Weather.S.SNOW, Weather.S.BLIZZARD]:
		w.weather.lock_state(s)
		for f in 4: await process_frame
		var rig: AtmosphereRig = w.sky_rig
		var env: Environment = rig.env
		var far: float = w.player.cam.far
		fars[s] = far
		# the fog at the far plane: exponential 1 - exp(-d far), depth mode closed at its end
		var fog_at := 1.0 - exp(-env.fog_density * far) if env.fog_mode == Environment.FOG_MODE_EXPONENTIAL else (1.0 if far >= env.fog_depth_end else pow(far / env.fog_depth_end, env.fog_depth_curve))
		print("REACH %s far=%.0f fog_at_far=%.4f mode=%d" % [Weather.NAMES[s], far, fog_at, env.fog_mode])
		check(far >= GameWorld_FAR_MIN() and (far >= 15999.0 or fog_at >= 0.99), "%s: nothing cut that the fog lets through (far %.0f m, fog %.1f %% there)" % [Weather.NAMES[s], far, fog_at * 100.0])
	check(fars[Weather.S.CLEAR] >= 15999.0, "a clear day keeps the full view (%.0f m)" % fars[Weather.S.CLEAR])
	check(fars[Weather.S.FLURRY] < 1000.0 and fars[Weather.S.SNOW] < 400.0 and fars[Weather.S.BLIZZARD] < 120.0, "light snow / snow / blizzard draw to %.0f / %.0f / %.0f m" % [fars[Weather.S.FLURRY], fars[Weather.S.SNOW], fars[Weather.S.BLIZZARD]])
	w.view_reach_enabled = false
	for f in 3: await process_frame
	check(w.player.cam.far >= 15999.0, "the A/B switch restores the full far plane")
	w.view_reach_enabled = true
	for f in 3: await process_frame
	check(w.player.cam.far < 120.0, "and back")
	print("VIEW_REACH_TEST checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
func GameWorld_FAR_MIN() -> float: return 60.0
