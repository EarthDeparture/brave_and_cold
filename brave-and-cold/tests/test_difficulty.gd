extends SceneTree
## W24 difficulty: Play (normal) is the game exactly as tuned; Are You Dead Yet? (hardcore) turns the knobs:
## colder faster, hungrier, stormier, more / bigger hordes, more runners, sharper senses, and death deletes the save.
var checks := 0
var failures := 0
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func _initialize() -> void: call_deferred("run")

## Game seconds until a lightly dressed body at -15 C, still, no wind, falls to shivering (36 C).
func time_to_shiver() -> float:
	var b := BodyTemperature.new()
	b.warmth = 0.45; b.windproof = 0.0; b.waterproof = 0.0
	var t := 0.0
	while b.core > BodyTemperature.SHIVER and t < 48.0 * 3600.0:
		b.update(10.0, -15.0, 0.0, false, 0.0, 0, 0.0, false)
		t += 10.0
	return t

func run() -> void:
	create_timer(400).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	# ---- Play is the identity
	Difficulty.level = Difficulty.NORMAL
	var ident := true
	for kn in ["cold_loss", "wind_chill", "cal_burn", "thirst", "fatigue", "rest_recover", "storm_weight", "frostbite", "pop_count", "notice", "sight", "hearing", "grab_dmg", "struggle", "drift_speed", "loot", "ammo", "decay", "wolves"]:
		if Difficulty.k(kn) != 1.0: ident = false; print("  normal %s = %s" % [kn, Difficulty.k(kn)])
	check(ident and Difficulty.k("night_c") == 0.0 and Difficulty.k("runner_p") == Zombie.RUNNER_P and Difficulty.k("bite_infect") == 0.30 and Difficulty.k("refill") == 0.0, "Play: every knob is today's value")
	check(Difficulty.title() == "Play" and not Difficulty.permadeath(), "Play is called Play and keeps the save on death")
	# ---- the bite rule (Troy, 2026-11-25: 60 % per bite on Are You Dead Yet?, 30 % on Play; a roll per bite)
	for lv: String in [Difficulty.NORMAL, Difficulty.HARDCORE]:
		Difficulty.level = lv
		var hits := 0
		for i in 4000:
			var inj := Injury.new(); inj.rng.seed = 9100 + i
			inj.wound(.45, Difficulty.k("bite_infect"), true)
			if inj.outbreak_t >= 0.0: hits += 1
		var want := 0.30 if lv == Difficulty.NORMAL else 0.60
		check(Difficulty.k("bite_infect") == want and absf(hits / 4000.0 - want) < 0.03, "%s: a bite infects %.0f %% of the time (%.1f %% over 4000 bites)" % [lv, want * 100.0, hits / 40.0])
	Difficulty.level = Difficulty.NORMAL
	# ---- cold
	var t_n := time_to_shiver()
	Difficulty.level = Difficulty.HARDCORE
	var t_h := time_to_shiver()
	check(Difficulty.title() == "Are You Dead Yet?" and Difficulty.permadeath(), "the other way is Are You Dead Yet? and death is final")
	print("DIFF to shivering at -15 C: Play %.1f min, Are You Dead Yet? %.1f min" % [t_n / 60.0, t_h / 60.0])
	check(t_h < t_n * 0.8 and t_h > t_n * 0.6, "colder faster: shivering %.0f %% sooner (%.0f -> %.0f min)" % [(1.0 - t_h / t_n) * 100.0, t_n / 60.0, t_h / 60.0])
	# ---- needs over 6 h of walking
	Difficulty.level = Difficulty.NORMAL
	var a := Needs.new(); a.calories = 2000.0; a.water = 100.0
	for i in 360: a.update(60.0, 1, 37.0)
	Difficulty.level = Difficulty.HARDCORE
	var b2 := Needs.new(); b2.calories = 2000.0; b2.water = 100.0
	for i in 360: b2.update(60.0, 1, 37.0)
	var cal_n := 2000.0 - a.calories; var cal_h := 2000.0 - b2.calories
	var wat_n := 100.0 - a.water; var wat_h := 100.0 - b2.water
	check(absf(cal_h / maxf(cal_n, 1.0) - 1.2) < 0.02 and absf(wat_h / maxf(wat_n, 0.01) - 1.25) < 0.02, "hungrier (%.0f vs %.0f kcal) and thirstier (%.0f vs %.0f %%) over 6 h" % [cal_h, cal_n, wat_h, wat_n])
	# ---- night air
	var ck := GameClock.new(); ck.hour = 3.0
	Difficulty.level = Difficulty.NORMAL; var c_n := ck.ambient_c()
	Difficulty.level = Difficulty.HARDCORE; var c_h := ck.ambient_c()
	ck.hour = 14.0
	var day_h := ck.ambient_c(); Difficulty.level = Difficulty.NORMAL; var day_n := ck.ambient_c()
	check(absf(c_h - c_n + 4.0) < 0.3 and absf(day_h - day_n) < 0.5, "nights 4 C colder (%.1f vs %.1f), afternoons the same (%.1f vs %.1f)" % [c_h, c_n, day_h, day_n])
	# ---- weather leans stormy
	var counts := [0, 0]
	for lv in [Difficulty.NORMAL, Difficulty.HARDCORE]:
		Difficulty.level = lv
		var wx := Weather.new()
		var storms := 0
		for i in 4000:
			wx.state = Weather.S.SNOW
			wx._pick_next()
			if wx.state >= Weather.S.SNOW: storms += 1
		counts[0 if lv == Difficulty.NORMAL else 1] = storms
	check(counts[1] > counts[0] * 1.15, "stormier: from snow it stays snow / blizzard %d vs %d of 4000" % [counts[1], counts[0]])
	# ---- runners
	var rn := [0, 0]
	for lv in [Difficulty.NORMAL, Difficulty.HARDCORE]:
		Difficulty.level = lv
		var z := Zombie.new()
		for s in 4000:
			z._roll_gait(s + 1)
			if z.gait_class == Zombie.Gait.RUNNER: rn[0 if lv == Difficulty.NORMAL else 1] += 1
		z.free()
	check(rn[0] > 40 and rn[0] < 130 and rn[1] > 180 and rn[1] < 300, "runners: %.1f %% on Play, %.1f %% on Are You Dead Yet?" % [rn[0] / 40.0, rn[1] / 40.0])
	# ---- the world: hordes, save, permadeath
	Difficulty.chosen = Difficulty.HARDCORE
	SaveGame.pending = {}; seed(5)
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null: break
	w.out_path = ""; w.clock.time_scale = 0.0
	check(Difficulty.level == Difficulty.HARDCORE and w.opening_zombie_count == 400, "a new Are You Dead Yet? run: 400 infected (%d)" % w.opening_zombie_count)
	w._populate(600, Vector2(w.player.position.x, w.player.position.z))
	var mn := 999; var mx := 0
	for h in w.pop.hordes:
		var sz: int = (h as Population.Horde).pts.size()
		mn = mini(mn, sz); mx = maxi(mx, sz)
	check(w.pop.hordes.size() > 0 and mx >= 46 and mx <= 80, "bigger hordes (%d of them, %d-%d strong)" % [w.pop.hordes.size(), mn, mx])
	check(w.save_game() and String(SaveGame.read().get("difficulty", "")) == Difficulty.HARDCORE, "the save remembers the way it is played")
	Difficulty.level = Difficulty.NORMAL
	Difficulty.begin(true, SaveGame.read())
	check(Difficulty.level == Difficulty.HARDCORE, "and a loaded run comes back on it")
	Difficulty.begin(true, {"clock": {}})
	check(Difficulty.level == Difficulty.NORMAL, "an old save (no difficulty) loads as Play")
	Difficulty.level = Difficulty.HARDCORE
	w.save_game()
	w.player.god = false
	w.player.hurt(9999.0, "test")
	for f in 5: await process_frame
	check(w.player.dead and not SaveGame.exists(), "Are You Dead Yet?: death deletes the save (exists %s)" % SaveGame.exists())
	print("RESULT %d/%d" % [checks - failures, checks])
	Difficulty.level = Difficulty.NORMAL; Difficulty.chosen = Difficulty.NORMAL
	quit(1 if failures > 0 else 0)
