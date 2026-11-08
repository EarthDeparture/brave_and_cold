extends SceneTree
## W15: where does the loading screen freeze? Builds the world with loadgaps (forced yields + stall log).
## -- prefetch : start the LoadingOverlay threaded prefetch first, as the menu does.
## -- manifest : also writes res://data/load_manifest.txt = every asset first loaded during the world build
## (LoadingOverlay prefetches these on worker threads, so the build finds them cached instead of stalling).
const EXT := ["gd", "glb", "tscn", "scn", "png", "jpg", "wav", "ogg", "mp3", "tres", "res", "gdshader", "ttf", "otf", "exr", "hdr"]
func _initialize() -> void: call_deferred("run")

func files(dir: String, out: Array) -> void:
	var d := DirAccess.open(dir)
	if d == null: return
	for f in d.get_files():
		if f.get_extension().to_lower() in EXT: out.append(dir.path_join(f))
	for sub in d.get_directories():
		if sub.begins_with(".") or sub in ["tests", "shots", "addons", "demo"]: continue
		files(dir.path_join(sub), out)

func run() -> void:
	var make := OS.get_cmdline_user_args().has("manifest")
	var all: Array = []
	if make: files("res://", all)
	root.size = Vector2i(1600, 900); SaveGame.pending = {}
	Settings.load_all(); Settings.graphics = "quality"
	var t0 := Time.get_ticks_msec()
	if OS.get_cmdline_user_args().has("prefetch"):   # as the menu does: overlay first (starts the threaded prefetch)
		LoadingOverlay.adopt(self, [], null, 420.0, null, null)
	# snapshot after the world script (+ its preloads) is in: the menu loads that on a thread already
	var gw: GDScript = load("res://world/game_world.gd")
	var before := {}
	for f in all: if ResourceLoader.has_cached(f): before[f] = true
	var w = gw.new(); root.add_child(w)
	for f in 3000:
		await process_frame
		if w.opening != null and w.hud != null and bool(w.get("built")): break
	print("LOAD_TOTAL ", Time.get_ticks_msec() - t0, " ms")
	# the first world frames after the overlay (pipeline warm-up shows up here as long frames)
	var worst := 0; var long := 0; var t1 := Time.get_ticks_usec(); var tp := t1
	for f in 180:
		await process_frame
		var now := Time.get_ticks_usec(); var d := (now - tp) / 1000; tp = now
		worst = maxi(worst, d); if d > 100: long += 1
	print("POST_FRAMES 180 in %d ms, worst %d ms, %d over 100 ms" % [(tp - t1) / 1000, worst, long])
	if make:
		var got: Array = []
		for f in all:
			if not before.has(f) and ResourceLoader.has_cached(f): got.append(f)
		got.sort()
		var fa := FileAccess.open("res://data/load_manifest.txt", FileAccess.WRITE)
		fa.store_string("# W15: assets first loaded during the world build (regenerate: tests/visual/load_gaps.gd -- manifest)\n" + "\n".join(got) + "\n")
		fa.close()
		print("LOAD_MANIFEST ", got.size(), " of ", all.size())
	quit()
