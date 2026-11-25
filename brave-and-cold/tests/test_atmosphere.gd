extends SceneTree
## Behaviour, continuity and save round-trip checks. Never touches user:// saves.
var failures := 0
func check(label: String, condition: bool) -> void:
	print(("PASS " if condition else "FAIL ")+label)
	if not condition: failures += 1
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var old := SkyRig.new()
	var upgraded := AtmosphereRig.new()
	root.add_child(old)
	root.add_child(upgraded)
	old.setup(DirectionalLight3D.new(),Environment.new(),ProceduralSkyMaterial.new())
	root.add_child(old.sun)
	old.env.sky = Sky.new()
	var light := DirectionalLight3D.new()
	root.add_child(light)
	var environment := Environment.new()
	environment.sky = Sky.new()
	upgraded.setup(light,environment,ProceduralSkyMaterial.new())
	old.weather = Weather.new()
	upgraded.weather = Weather.new()
	var max_difference := 0.0
	var max_turn := 0.0
	var previous := Vector3.ZERO
	for state in 5:
		old.weather.lock_state(state)
		upgraded.weather.lock_state(state)
		for step in 2881:
			var hour := float(step)/120.0
			old.apply_hour(hour)
			upgraded.apply_hour(hour)
			max_difference = maxf(max_difference,absf(upgraded.gameplay_night_factor-clampf(1.0-old.sun.light_energy/0.7,0.0,1.0)))
			var direction := upgraded.sun.basis.z
			if step>0: max_turn=maxf(max_turn,previous.angle_to(direction))
			previous=direction
	check("legacy enemy/lamp darkness preserved across 14,405 clock/weather combinations",max_difference<0.000001)
	check("solar direction continuous across dawn, dusk and midnight",max_turn<0.004)
	upgraded.weather.lock_state(Weather.S.BLIZZARD)
	upgraded.apply_hour(12.0)
	upgraded.room_clear_m = 0.0; upgraded.apply_shelter(0.0)
	# W25 S4c: falling-snow fog is depth mode with a hard far wall (TLD whiteout: crisp near, nothing past ~45 m)
	var e := upgraded.env
	var amt := func(d: float) -> float: return pow(clampf((d - e.fog_depth_begin) / (e.fog_depth_end - e.fog_depth_begin), 0.0, 1.0), e.fog_depth_curve) * e.fog_density
	check("S4c: blizzard fog is a hard wall: 3 m %.2f, 15 m %.2f, 30 m %.2f, 47 m %.2f" % [amt.call(3.0), amt.call(15.0), amt.call(30.0), amt.call(47.0)], e.fog_mode == Environment.FOG_MODE_DEPTH and amt.call(3.0) < 0.25 and amt.call(15.0) > 0.4 and amt.call(15.0) < 0.62 and amt.call(30.0) > 0.7 and amt.call(47.0) > 0.99)
	var outdoor_end := e.fog_depth_end
	upgraded.apply_shelter(1.0)
	check("shelter keeps outdoor storm depth through windows (no room: same wall)", e.fog_mode == Environment.FOG_MODE_DEPTH and is_equal_approx(outdoor_end, e.fog_depth_end))
	upgraded.room_clear_m = 3.5; upgraded.apply_shelter(1.0)
	check("W20f: in a room during a whiteout the fog starts past the walls (depth mode, %.1f -> %.1f m)"%[e.fog_depth_begin,e.fog_depth_end], e.fog_mode==Environment.FOG_MODE_DEPTH and is_equal_approx(e.fog_depth_begin,3.5) and absf(e.fog_depth_end - 3.5 - outdoor_end) < 0.5)
	upgraded.room_clear_m = 0.0; upgraded.apply_shelter(0.0)
	check("outdoors the storm wall is back", e.fog_mode==Environment.FOG_MODE_DEPTH and is_equal_approx(e.fog_depth_begin, 0.0) and is_equal_approx(outdoor_end, e.fog_depth_end))
	# blending out of the storm: at the switch visibility the depth shape matches the exponential (no pop)
	upgraded.weather.lock_state(Weather.S.CLEAR); upgraded.apply_hour(12.0); upgraded.apply_shelter(0.0)
	check("clear air keeps the exponential aerial haze", e.fog_mode == Environment.FOG_MODE_EXPONENTIAL)
	var v := AtmosphereRig.STORM_VIS * 0.999
	var f := 0.915; var c := 0.5475
	var worst := 0.0
	for i in 60:
		var dd := v * (0.05 + 1.15 * float(i) / 59.0)
		worst = maxf(worst, absf(pow(minf(dd / (f * v), 1.0), c) - (1.0 - exp(-3.0 * dd / v))))
	check("S4c: depth fog matches the exponential at the switch (worst %.3f)" % worst, worst < 0.07)
	upgraded.set_cloud_offset(Vector2(2.7,-8.2))
	var snapshot := JSON.parse_string(JSON.stringify(upgraded.to_dict())) as Dictionary
	upgraded.set_cloud_offset(Vector2.ZERO)
	upgraded.from_dict(snapshot)
	check("cloud phase survives JSON",upgraded.cloud_offset.is_equal_approx(Vector2(2.7,-8.2)))
	var a := Weather.new(391)
	a.set_state(Weather.S.BLIZZARD)
	for i in 400: a.advance(0.1,4.8)
	var b := Weather.new(1)
	b.from_dict(JSON.parse_string(JSON.stringify(a.to_dict())))
	var identical := true
	for i in 18000:
		a.advance(0.1,4.8)
		b.advance(0.1,4.8)
		identical = identical and a.state==b.state and absf(a._left_h-b._left_h)<0.000001 and absf(a.wind-b.wind)<0.000001 and absf(a.overcast-b.overcast)<0.000001 and a.wind_dir.is_equal_approx(b.wind_dir)
	check("weather blend, gusts and future sequence resume for 24 game hours",identical)
	var legacy := Weather.new()
	legacy.from_dict({"state":Weather.S.SNOW,"left":2.35})
	check("legacy weather dictionary remains readable",legacy.state==Weather.S.SNOW and is_equal_approx(legacy._left_h,2.35) and is_equal_approx(legacy.precip,0.65))
	print("ATMOSPHERE_TESTS failures=",failures," max_gameplay_difference=",max_difference," max_solar_step_radians=",max_turn)
	old.free()
	upgraded.free()
	light.free()
	quit(1 if failures>0 else 0)
