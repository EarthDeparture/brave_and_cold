extends SceneTree
## Shared photo rotation, optional live slot, and survival across the loading handoff.
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print(("PASS " if ok else "FAIL ") + label)
func frames(count: int) -> void:
	for frame in count: await process_frame

func run() -> void:
	root.size = Vector2i(1920, 1080)
	var menu := Control.new(); root.add_child(menu); menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var gallery := MenuBackdrops.new(); menu.add_child(gallery)
	await frames(3)
	check(gallery.layers.size() == 6 and MenuBackdrops.IMAGES[-1].contains("tower_aurora"), "all six new photos, including the aurora tower, are in the shared gallery")
	for i in gallery.layers.size():
		gallery.show_index(i, true)
		check(gallery.current == i and gallery.layers.filter(func(layer: TextureRect) -> bool: return layer.modulate.a > .99).size() == 1, "exactly one photograph selected at index %d" % i)
		check(gallery.layers[i].texture.get_size() == Vector2(3840, 2160), "native 4K menu texture at index %d" % i)
	check(gallery.snow.size() == 2 and gallery.snow[0].amount + gallery.snow[1].amount == 176, "light snowfall uses a bounded two-depth particle budget")
	gallery.show_index(0, true)
	check(gallery.snow[0].modulate.r > gallery.snow[0].modulate.b, "golden-hour snow reflects warm light")
	gallery.show_index(5, true)
	check(gallery.snow[0].modulate.g > gallery.snow[0].modulate.r, "aurora snow reflects a subtle green tint")
	await frames(4)
	check(gallery.layers[5].scale == Vector2.ONE and gallery.layers[5].material is ShaderMaterial and float(gallery.layers[5].material.get_shader_parameter("zoom")) > 1, "photo motion advances in texture coordinates without resizing its rectangle")
	gallery.show_index(0); gallery.show_index(1); gallery.show_index(2, true)
	check(gallery.layers.filter(func(layer: TextureRect) -> bool: return layer.modulate.a > .01).size() == 1, "interrupted transitions cannot leave stale image layers visible")
	var viewport := gallery.create_live_view()
	await gallery.add_live_slot()
	check(gallery.layers.size() == 7 and gallery.current == 6 and not gallery.timer.is_stopped(), "live 3D joins the gallery without stopping its photo rotation")
	gallery.show_index(0, true)
	check(viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED and viewport.process_mode == Node.PROCESS_MODE_DISABLED, "hidden 3D stops rendering and processing")
	gallery.show_index(6, true)
	check(viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS and viewport.process_mode == Node.PROCESS_MODE_INHERIT, "returning to the live slot resumes rendering")
	for dimensions: Vector2i in [Vector2i(1280, 720), Vector2i(3840, 2160), Vector2i(2560, 1080)]:
		root.size = dimensions; await frames(4)
		check(viewport.size.x <= 1920 and absf(float(viewport.size.x) / viewport.size.y - float(dimensions.x) / dimensions.y) < .01, "live render size is bounded and matches aspect at %s" % dimensions)
	check(absf(gallery.snow[0].scale.y - gallery.get_viewport_rect().size.y / 1080.0) < .01, "weather scales with viewport height")
	gallery.show_index(1, true); gallery.show_index(2)
	gallery.prepare_loading()
	check(gallery.layers.filter(func(layer: TextureRect) -> bool: return layer.modulate.a > .01).size() == 1, "loading during a crossfade cannot strand the outgoing photograph")
	gallery.show_index(0, true)
	check(gallery.layers.size() == 6 and gallery.live_view == null and gallery.current == 0 and gallery.timer.wait_time == 12, "loading releases live 3D and retains the six-photo gallery")
	var fill := ColorRect.new(); menu.add_child(fill)
	var stage := Label.new(); menu.add_child(stage)
	var overlay := LoadingOverlay.adopt(self, [gallery, fill, stage], fill, 420, stage, null)
	menu.queue_free(); await frames(3)
	var before := gallery.current
	gallery.timer.timeout.emit()
	check(gallery.current == (before + 1) % 6 and gallery.get_parent() == overlay.get_child(0), "rotation survives destruction of the original menu")
	check(gallery.snow.all(func(p: CPUParticles2D) -> bool: return is_instance_valid(p) and p.emitting), "snowfall survives the loading handoff without duplication")
	check(gallery._fade != null and gallery._fade.is_valid(), "loading transitions are owned by the surviving gallery")
	overlay._close(); await create_timer(1.0).timeout
	check(not is_instance_valid(overlay) and LoadingOverlay.current == null, "gallery is released with the loading overlay")
	print("MENU_BACKDROPS_TEST checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
