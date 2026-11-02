extends SceneTree
## Main-menu theme: own Music bus + Options slider, fades in from silence on the title screen, fades out (and survives
## the scene change) when a game starts.
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func wait(s: float) -> void:
	await create_timer(s).timeout
func run() -> void:
	create_timer(60).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	Settings.load_all()
	check(ResourceLoader.exists(MenuMusic.STREAM), "the theme is imported (%s)" % MenuMusic.STREAM)
	var keep := Settings.music
	Settings.music = 0.5; Settings.apply()
	var mb := AudioServer.get_bus_index("Music")
	check(mb > 0 and absf(AudioServer.get_bus_volume_db(mb) - linear_to_db(0.5)) < 0.01 and AudioServer.get_bus_send(mb) == &"Master", "Music bus follows the music setting (sends to Master)")
	Settings.music = keep; Settings.apply()
	var op := OptionsPanel.new(); root.add_child(op)
	var found := false
	for l in op.find_children("*", "Label", true, false):
		if (l as Label).text.to_lower().contains("music"): found = true
	check(found, "Options has a Music volume slider")
	op.queue_free()
	var keep_theme := Settings.menu_theme
	Settings.menu_theme = "custom"
	var fallback := MenuMusic.pick_stream()
	check(MenuMusic.custom_path() != "" or (fallback != null and fallback.resource_path == MenuMusic.STREAM), "custom theme picked without a file falls back to the shipped theme")
	Settings.menu_theme = "main"   # (the player's settings may pick a custom file; this test checks the shipped theme)
	var menu: Node = (load("res://ui/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await process_frame
	var m: MenuMusic = MenuMusic.current
	check(m != null and m.playing and m.bus == &"Music", "the menu plays the theme on the Music bus")
	var g0 := m.gain
	await wait(1.0)
	var g1 := m.gain
	await wait(3.6)
	var g2 := m.gain
	check(g0 < 0.05 and g1 > 0.02 and g1 < 0.7 and g2 > 0.98, "fades in from silence over ~4 s (%.2f -> %.2f -> %.2f)" % [g0, g1, g2])
	check(absf(m.volume_db - MenuMusic.TRIM_DB) < 0.2, "full level = the trim (%.1f dB)" % m.volume_db)
	m.leave()
	await wait(0.6)
	menu.queue_free()   # the scene change
	await process_frame
	check(is_instance_valid(m) and m.get_parent() == root and m.gain < 0.9 and m.gain > 0.05, "starting a game: it outlives the menu and fades (%.2f)" % m.gain)
	await wait(1.4)
	check(not is_instance_valid(m) or m.gain < 0.001, "silent and gone after the 1.6 s fade-out")
	print("MENU_MUSIC_TEST checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
