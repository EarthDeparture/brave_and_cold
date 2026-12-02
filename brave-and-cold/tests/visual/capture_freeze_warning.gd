extends SceneTree
## W25 S17 (Troy: freezing should get bluer and bluer toward death; the temp icon flashes red only ~15 s out).
## Same view at core 36.5 / 34 / 32 / 30 / 28.6 (falling fast) -> res://shots/freeze/core_<c>.png + sheet
var w: Node3D
func _initialize() -> void: call_deferred("run")
func run() -> void:
	root.size = Vector2i(1600, 900); SaveGame.pending = {}; seed(3)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/freeze"))
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	w.out_path = ""; w.player.god = true; w.clock.hour = 13.0; w.clock.time_scale = 0.0
	w.weather.lock_state(0)
	var rp: Vector2 = w.road.points[150]
	w.player.place(rp.x, rp.y)
	for f in 20: await process_frame
	var tiles: Array[Image] = []
	for c in [36.5, 34.0, 32.0, 30.0, 28.6]:
		w.body.core = c
		w.hud._last_core = NAN
		for f in 30:
			await process_frame
			w.body.core = c - (0.01 * f if c < 29.0 else 0.0)   # the last: still falling, ~0.6 C/s -> seconds to death
		await RenderingServer.frame_post_draw
		var im := root.get_texture().get_image(); im.save_png("res://shots/freeze/core_%s.png" % str(c))
		print("FREEZE core=%.1f freeze_k=%.2f eta_temp=%.1f" % [c, w.hud.freeze_k(), float(w.hud.death_eta.temp)])
		im.resize(640, 360); tiles.append(im)
	var sheet := Image.create(1920, 720, false, tiles[0].get_format())
	for i in tiles.size(): sheet.blit_rect(tiles[i], Rect2i(0, 0, 640, 360), Vector2i((i % 3) * 640, (i / 3) * 360))
	sheet.save_png("res://shots/freeze/sheet.png")
	quit(0)
