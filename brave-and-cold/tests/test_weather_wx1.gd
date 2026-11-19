extends SceneTree
## WX1: TLD weather reads. Cloudy is a grey dome (not blue sky with puffs); fog reaches ~95 % at each state's
## visibility (blizzard a whiteout under 20 m, the sky hidden too); visibility blends and saves; storm snow streaks.
var checks := 0
var failures := 0
var w: Node3D
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func run() -> void:
	create_timer(200).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 1200:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	var vis := []
	var sky := []
	for s in 5:
		w.clock.hour = 13.0
		w.weather.lock_state(s); w.weather.advance(240, 0); w.sky_rig.apply_hour(13.0)
		await process_frame
		var d: float = float(w.sky_rig.get("_base_fog")) if w.sky_rig.get("_base_fog") != null else w.env.fog_density   # W20f: indoors the env runs depth fog; the storm's density is the base
		vis.append(3.0 / d)
		sky.append(w.env.fog_sky_affect)
	print("  visibility m ", vis, "  sky fog ", sky)
	check(vis[0] > 2000.0 and vis[1] > 1500.0, "clear / cloudy keep the long view (%d / %d m)" % [int(vis[0]), int(vis[1])])
	check(vis[2] > 250.0 and vis[2] < 700.0 and vis[3] > 80.0 and vis[3] < 200.0, "light snow ~400 m, snowfall ~130 m (%d / %d)" % [int(vis[2]), int(vis[3])])
	check(vis[4] < 25.0 and sky[4] > 0.95, "blizzard: a whiteout under 25 m, the sky gone in it (%.0f m, sky %.2f)" % [vis[4], sky[4]])
	var wc := Weather.new(); wc.set_state(Weather.S.CLOUDY, true)
	check(wc.overcast >= 0.75 and wc.coverage >= 0.9, "cloudy is a closed grey deck (overcast %.2f)" % wc.overcast)
	# the whiteout closes in over the weather blend, not in a pop
	var wb := Weather.new(); wb.lock_state(Weather.S.CLEAR); wb.set_state(Weather.S.BLIZZARD)
	var mid := 0.0
	for i in 6: wb.advance(0.0, 300.0)
	mid = wb.visibility
	for i in 30: wb.advance(0.0, 300.0)
	check(mid < 1000.0 and mid > 25.0 and wb.visibility < 20.0, "visibility blends in (%.0f m half way, %.0f m at the end)" % [mid, wb.visibility])
	var wl := Weather.new(); wl.from_dict(wb.to_dict())
	check(absf(wl.visibility - wb.visibility) < 0.01, "saved and loaded mid-storm keeps the visibility")
	# storm snow streaks along the wind
	w.weather.lock_state(Weather.S.BLIZZARD); w.weather.advance(240, 0)
	for i in 3: await process_frame
	var sm = w.get("snowfall")
	var st := 0.0
	if sm != null and sm._winter_material != null: st = float(sm._winter_material.get_shader_parameter("streak"))
	check(st > 0.5, "blizzard snow is drawn as wind streaks (streak %.2f)" % st)
	print("WEATHER_WX1_TEST checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
