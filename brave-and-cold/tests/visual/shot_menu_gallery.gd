extends SceneTree
## Native gallery/weather review, including a real loading-overlay reparent.
func _initialize() -> void: call_deferred("run")
func frames(count: int) -> void:
	for frame in count: await process_frame
	await RenderingServer.frame_post_draw
func run() -> void:
	Engine.max_fps = 60
	var four_k := "gallery4k" in OS.get_cmdline_user_args()
	root.size = Vector2i(3840, 2160) if four_k else Vector2i(1920, 1080)
	var menu: Control = load("res://ui/main_menu.tscn").instantiate()
	root.add_child(menu)
	await create_timer(3).timeout
	var samples: Array[float] = []
	var last := Time.get_ticks_usec()
	for frame in 600:
		if frame == 180: menu._show_backdrop((menu._cur + 1) % 6)
		await process_frame
		var now := Time.get_ticks_usec()
		samples.append(float(now - last) / 1000.0); last = now
	samples.sort()
	print("GALLERY_PACING frames=%d median_ms=%.2f p95_ms=%.2f max_ms=%.2f live_built=%s" % [samples.size(), samples[300], samples[570], samples[-1], menu._diorama != null])
	menu._black.visible = false; menu._main.modulate.a = 1
	DirAccess.make_dir_recursive_absolute("res://shots/menu-refresh")
	for index in ([5] if four_k else range(6)):
		menu._show_backdrop(index, true)
		await frames(8)
		root.get_texture().get_image().save_png("res://shots/menu-refresh/menu-4k.png" if four_k else "res://shots/menu-refresh/menu-%d.png" % index)
	var gallery: MenuBackdrops = menu._backdrops
	gallery.prepare_loading()
	menu._main.visible = false; menu._loading.visible = true
	menu._load_stage.text = "GROWING THE TIMBER"
	menu._load_fill.size.x = 420 * .42
	var keep: Array = []
	for child in menu.get_children():
		if child.has_meta("loading_keep") or child == menu._loading: keep.append(child)
	var overlay := LoadingOverlay.adopt(self, keep, menu._load_fill, 420, menu._load_stage, null)
	menu.queue_free()
	await frames(8)
	root.get_texture().get_image().save_png("res://shots/menu-refresh/loading-aurora-snow.png")
	var before := gallery.current
	gallery.timer.timeout.emit()
	await create_timer(5.5).timeout
	root.get_texture().get_image().save_png("res://shots/menu-refresh/loading-next-snow.png")
	print("GALLERY_NATIVE rotation=%s snow_layers=%d" % [gallery.current != before, gallery.snow.size()])
	overlay._close(); await create_timer(1).timeout
	quit()
