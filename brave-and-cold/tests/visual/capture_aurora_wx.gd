extends SceneTree
## W25 S17 (Troy: the aurora still shows, about every second night and always the first; cloud and fog dim it but it
## bleeds through). From the lookout deck at 23:30, aurora full, in each weather: north sky + the lit snow below.
## -> res://shots/aurora/<tag>_<wx>_{sky,snow}.png  (args: tag=, no_aurora)
var w: Node3D
func _initialize() -> void: call_deferred("run")
func frames(n: int) -> void:
	for i in n: await process_frame
func secs(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(s * 1000.0): await process_frame
func run() -> void:
	root.size = Vector2i(1600, 900); SaveGame.pending = {}; seed(20261022)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/aurora"))
	var tag := "now"
	for a: String in OS.get_cmdline_user_args(): if a.begins_with("tag="): tag = a.substr(4)
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	w.out_path = ""; w.player.god = true; w.clock.time_scale = 0.0; w.clock.hour = 23.5
	w.rifle_up = false; w.hud.visible = false
	var al: AmbientLife = w.ambient_life
	al.voices_enabled = false
	var lk: Node3D = w.fire_lookout
	var deck: Vector3 = lk.to_global(Vector3(0, FireLookout.DECK_Y + 1.6, -3.0))
	var out_dir: Vector3 = (lk.to_global(Vector3(0, 0, -1)) - lk.global_position).normalized()
	var pt: Vector3 = lk.approach_point(14.0); w.player.place(pt.x, pt.z)
	var c := Camera3D.new(); c.fov = 70; c.near = 0.05; c.far = 16000.0; root.add_child(c); c.make_current()
	al.force_arc = -20.0
	al.force_aurora = 0.0 if OS.get_cmdline_user_args().has("no_aurora") else 1.0
	for wx in [0, 1, 2, 3, 4]:
		w.weather.lock_state(wx); w.weather.advance(240, 0)
		await secs(2.5)
		c.global_position = deck; c.look_at(deck + out_dir * 100.0 + Vector3(0, 38, 0), Vector3.UP)
		await frames(15)
		root.get_texture().get_image().save_png("res://shots/aurora/%s_%d_sky.png" % [tag, wx])
		c.look_at(deck + out_dir * 80.0 + Vector3(0, -24, 0), Vector3.UP)
		await frames(15)
		root.get_texture().get_image().save_png("res://shots/aurora/%s_%d_snow.png" % [tag, wx])
		print("AURORA_SHOT ", wx, " aurora=", al.aurora, " seen=", al.get("aurora_seen"))
	quit(0)
