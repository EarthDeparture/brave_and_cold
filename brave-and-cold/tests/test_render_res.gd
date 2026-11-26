extends SceneTree
## W25 S14: the render-resolution picker: 3D at a chosen height, FSR-upscaled, HUD native.
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func run() -> void:
	Settings.load_all()
	check(is_equal_approx(Settings.render_scale_for(2160.0, "1080"), 0.5), "4K window, 1080p: half the height (a quarter of the pixels)")
	check(is_equal_approx(Settings.render_scale_for(1440.0, "1080"), 0.75), "1440p window, 1080p: 75 %")
	check(Settings.render_scale_for(1080.0, "1440") == 1.0 and Settings.render_scale_for(1080.0, "native") == 1.0, "a target at / above the window is native")
	var keep := Settings.render_res; var keep_aa := Settings.aa
	root.size = Vector2i(1600, 900)
	Settings.aa = "smaa"; Settings.render_res = "720"
	Settings.apply_graphics(root)
	check(root.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR and absf(root.scaling_3d_scale - 0.8) < 0.01, "720p on a 900p window: FSR 1 at 80 %% (%d, %.2f)" % [root.scaling_3d_mode, root.scaling_3d_scale])
	check(root.texture_mipmap_bias < 0.0, "texture detail kept (mip bias %.2f)" % root.texture_mipmap_bias)
	Settings.aa = "fsr"; Settings.render_res = "720"
	Settings.apply_graphics(root)
	check(root.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2 and absf(root.scaling_3d_scale - 0.67) < 0.01, "FSR 2 quality keeps its 67 %% when that is lower (%.2f)" % root.scaling_3d_scale)
	Settings.aa = "smaa"; Settings.render_res = "native"
	Settings.apply_graphics(root)
	check(root.scaling_3d_scale == 1.0 and root.texture_mipmap_bias == 0.0, "native: full resolution, no bias")
	Settings.render_res = keep; Settings.aa = keep_aa
	print("RENDER_RES_TEST checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
