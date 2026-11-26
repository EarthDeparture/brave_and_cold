class_name Settings
extends RefCounted
## Persistent user settings (user://settings.cfg).

const PATH := "user://settings.cfg"
const TEST_PATH := "user://test_settings.cfg"   # P7: test / review runs never read or write the player's settings

static func path() -> String:
	return TEST_PATH if SaveGame.is_test_run() and not OS.get_cmdline_user_args().has("user_settings") else PATH
static var master := 0.8        # 0..1
static var menu_theme := "main" # "main" = Troy's theme (always kept), "custom" = a local file in user://music/
static var music := 0.7         # 0..1, Music bus (menu theme): default = MenuMusic.TRIM_DB - 3 dB, under the master
static var sensitivity := 0.002  # radians per pixel
static var dev_menu := false      # developer menu available (toggle key: backtick)
## Graphics preset. Measured 2026-10-07, GTX 1080 Ti 1080p logging-forest walk (GPU ms):
## quality 21.9 (4096 sun shadow atlas, MSAA 4x), balanced 14.9 (2048 atlas, MSAA 2x),
## performance ~10 (2048 atlas, FXAA, no SSAO, near trees cast cheap far-crown shadows).
## The alpha-tested crowns are fill-rate bound in the shadow map; atlas size is the big lever.
const GRAPHICS := ["performance", "balanced", "quality"]
static var graphics := "balanced"
static var track_hints := true
static var stealth_eye := true     # A5 awareness eye above the crosshair    # TLD-style read of tracks / blood when looking down at them
## W19f: anti-aliasing on its own picker ("preset" = what the graphics preset uses). Measured 1080 Ti, 1080p,
## Quality preset, trail / hamlet night / cabin night GPU ms: MSAA 4x 24.6 / 22.8 / 21.5, SMAA 21.3 / 17.9 / 16.8,
## TAA 22.7 / 19.8 / 18.0, FSR2 native 22.9 / 19.5 / 18.4, FSR2 quality (0.67 render scale) 16.3 / 13.5 / 12.8.
const AA := ["preset", "msaa4", "msaa2", "smaa", "taa", "fsr_native", "fsr"]
const AA_NAMES := {"preset": "From preset", "msaa4": "MSAA 4x", "msaa2": "MSAA 2x", "smaa": "SMAA", "taa": "TAA", "fsr_native": "FSR 2 (native)", "fsr": "FSR 2 (quality)"}
static var aa := "preset"
## W25 S14 (Troy: a 4K screen; "if I can select 1080p that should give serious fps"): the 3D world renders at a chosen
## height and is upscaled to the window (FSR 1 - edge-adaptive with sharpening, far better than bilinear; FSR 2 when
## that is the anti-aliasing); the HUD and menus stay at native resolution, so text is never blurred. On 4K, 1080p is
## a quarter of the pixels: the fill-rate-bound parts (crowns, shadows, fog, post) drop roughly 3-4x.
const RENDER_RES := ["native", "2160", "1440", "1080", "900", "720"]
const RENDER_RES_NAMES := {"native": "Native", "2160": "3840 x 2160", "1440": "2560 x 1440", "1080": "1920 x 1080", "900": "1600 x 900", "720": "1280 x 720"}
static var render_res := "native"
static var fsr_sharpness := 0.25   # FSR 1 sharpening (0 = sharpest in Godot's scale, 2 = soft)
static var show_fps := false   # Options: FPS / frame-time counter in the HUD corner
static var _loaded := false


static func load_all() -> void:
	if _loaded:
		return
	_loaded = true
	var c := ConfigFile.new()
	var first_run := c.load(path()) != OK
	if not first_run:
		master = float(c.get_value("audio", "master", master))
		music = clampf(float(c.get_value("audio", "music", music)), 0.0, 1.0)
		menu_theme = String(c.get_value("audio", "menu_theme", menu_theme))
		sensitivity = float(c.get_value("controls", "sensitivity", sensitivity))
		dev_menu = bool(c.get_value("debug", "dev_menu", dev_menu))
		graphics = String(c.get_value("video", "graphics", graphics))
		track_hints = bool(c.get_value("gameplay", "track_hints", track_hints))
		stealth_eye = bool(c.get_value("gameplay", "stealth_eye", stealth_eye))
		show_fps = bool(c.get_value("video", "show_fps", show_fps))
		aa = String(c.get_value("video", "aa", aa))
		if not AA.has(aa): aa = "preset"
		render_res = String(c.get_value("video", "render_res", render_res))
		if not RENDER_RES.has(render_res): render_res = "native"
	for a: String in OS.get_cmdline_user_args():   # explicit override for probes / reviews
		if a.begins_with("graphics="): graphics = a.substr(9)
	if first_run and not SaveGame.is_test_run(): graphics = recommended_graphics(RenderingServer.get_video_adapter_name())
	if not GRAPHICS.has(graphics):
		graphics = "balanced"
	for arg: String in OS.get_cmdline_user_args():   # benchmarks / captures: graphics=quality
		if arg.begins_with("graphics=") and GRAPHICS.has(arg.substr(9)):
			graphics = arg.substr(9)
	apply()


static func save_all() -> void:
	var c := ConfigFile.new()
	c.set_value("audio", "master", master)
	c.set_value("audio", "music", music)
	c.set_value("audio", "menu_theme", menu_theme)
	c.set_value("controls", "sensitivity", sensitivity)
	c.set_value("debug", "dev_menu", dev_menu)
	c.set_value("video", "graphics", graphics)
	c.set_value("gameplay", "track_hints", track_hints)
	c.set_value("gameplay", "stealth_eye", stealth_eye)
	c.set_value("video", "show_fps", show_fps)
	c.set_value("video", "aa", aa)
	c.set_value("video", "render_res", render_res)
	c.save(path())


static func apply() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master, 0.0001)))
	MenuMusic.ensure_bus()
	var mb := AudioServer.get_bus_index("Music")
	AudioServer.set_bus_volume_db(mb, linear_to_db(maxf(music, 0.0001)))
	AudioServer.set_bus_mute(mb, music <= 0.001)


## Renderer-wide parts of the preset. Scene parts (SSAO, forest shadow proxies) are read by
## AtmosphereRig / ForestScatter through the helpers below.
static func apply_graphics(vp: Viewport) -> void:
	# W8c: 4096 cost 13.5 ms GPU on the forest trail (46 -> 32 ms, 1080 Ti) for shadows that barely differ
	# (TLD shadows are soft anyway); the card ran flat out at 99 % / 84 C, which is where the TDR freezes came from
	var atlas := 2048
	for arg: String in OS.get_cmdline_user_args():   # look-dev A/B
		if arg.begins_with("shadow_atlas="): atlas = int(arg.substr(13))
	RenderingServer.directional_shadow_atlas_set_size(atlas, true)
	# W8c: cap. Troy's 240 Hz screen let vsync run interiors and menus at 200+ fps - the GPU never got a rest
	# (99 % / 84 C before the device-removed freezes). 120 keeps it smooth and leaves headroom.
	var scripted := OS.get_cmdline_args().has("-s") or OS.get_cmdline_args().has("--script")   # tests / benchmarks run free
	if not scripted and (Engine.max_fps == 0 or Engine.max_fps > 120): Engine.max_fps = 120
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH if graphics != "performance" else RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	if vp != null:
		match graphics:
			"quality", "balanced":
				# W19l: SMAA (Troy's in-motion A/B: looks right, no TAA smear) - 3-5 ms cheaper than MSAA 4x on the
				# forest. MSAA 4x / 2x, TAA and FSR 2 stay in the Anti-aliasing picker.
				vp.msaa_3d = Viewport.MSAA_DISABLED
				vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
			_:
				vp.msaa_3d = Viewport.MSAA_DISABLED
				vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		var mode := aa
		for arg: String in OS.get_cmdline_user_args():   # W19f: AA look-dev / perf A/B
			if arg.begins_with("aa="): mode = arg.substr(3)
		apply_aa(vp, mode)
		apply_render_scale(vp)
		if not vp.has_meta("res_hook"):   # a fullscreen / window resize re-derives the scale from the new height
			vp.set_meta("res_hook", true)
			var wr: WeakRef = weakref(vp)
			vp.size_changed.connect(func() -> void:
				var v: Viewport = wr.get_ref()
				if v != null: apply_render_scale(v))


## W19f: one AA mode over whatever the preset set ("preset" leaves it).
static func apply_aa(vp: Viewport, mode: String) -> void:
	vp.use_taa = false
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 1.0
	vp.texture_mipmap_bias = 0.0
	if mode == "preset" or not AA.has(mode) and not mode.begins_with("taa"): return
	vp.msaa_3d = {"msaa4": Viewport.MSAA_4X, "msaa2": Viewport.MSAA_2X}.get(mode, Viewport.MSAA_DISABLED)
	vp.screen_space_aa = {"fxaa": Viewport.SCREEN_SPACE_AA_FXAA, "smaa": Viewport.SCREEN_SPACE_AA_SMAA, "taa_smaa": Viewport.SCREEN_SPACE_AA_SMAA}.get(mode, Viewport.SCREEN_SPACE_AA_DISABLED)
	vp.use_taa = mode.begins_with("taa")
	if mode.begins_with("fsr"):   # FSR 2 brings its own temporal AA; quality = 0.67 render scale, native = AA only
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		vp.scaling_3d_scale = 1.0 if mode == "fsr_native" else 0.67


## The 3D render height over the window's height (1.0 = native or a target at / above the window).
static func render_scale_for(window_h: float, res: String = "") -> float:
	var r := render_res if res == "" else res
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("render_res="): r = arg.substr(11)
	if r == "native" or not r.is_valid_int() or window_h <= 0.0: return 1.0
	return clampf(float(r.to_int()) / window_h, 0.25, 1.0)

static func apply_render_scale(vp: Viewport) -> void:
	if vp == null or not is_instance_valid(vp) or not vp.is_inside_tree(): return
	var h := float(vp.get_visible_rect().size.y)
	if vp is Window: h = float((vp as Window).size.y)
	var k := render_scale_for(h)
	if k >= 0.999:
		return   # native: apply_aa's choice stands (FSR 2 quality keeps its 0.67)
	var fsr2 := vp.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if fsr2 else Viewport.SCALING_3D_MODE_FSR
	vp.scaling_3d_scale = minf(k, vp.scaling_3d_scale) if fsr2 else k
	vp.fsr_sharpness = fsr_sharpness
	vp.texture_mipmap_bias = log(k) / log(2.0) * 0.5   # keep texture detail: a lower render height must not also blur the mips


static func ssao_enabled() -> bool:
	for arg: String in OS.get_cmdline_user_args():   # look-dev / perf A/B
		if arg.begins_with("ssao="): return arg.substr(5) == "1"
	return graphics != "performance"


## W19h: dusty air indoors (volumetric fog only under a roof): window light becomes TLD's sun / moon shafts,
## a stove and a lantern get a faint haze. `haze=0/1` for A/B; off on Performance.
static func interior_haze() -> bool:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("haze="): return arg.substr(5) == "1"
	return graphics != "performance"


## W19b: outdoor SSAO is off in every preset (see AtmosphereRig.apply_shelter); `ssao_outdoors=1` for A/B.
static func ssao_outdoors() -> bool:
	return OS.get_cmdline_user_args().has("ssao_outdoors=1")


## W19b: near crowns cast through the few-card far crown in every preset now: -3.5 to -3.9 ms in every view
## (perf_gpu) for shadows an A/B on the trail, forest, hamlet and outpost could not tell apart (TLD shadows are soft).
static func forest_shadow_proxies() -> bool:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("shadow_proxies="): return arg.substr(15) == "1"
	return true


## P8: first-run preset from the GPU (Troy's PC ran Performance and saw the stripped look: no SSAO, no near tree
## shadows). Generation-aware, conservative: unknown hardware gets Balanced, integrated graphics Performance.
static func recommended_graphics(adapter: String) -> String:
	var a := adapter.to_lower()
	if a.contains("intel") or a.contains("uhd") or a.contains("iris") or a.contains("vega 8") or a.contains("radeon(tm) graphics"): return "performance"
	for hi in ["rtx 30", "rtx 40", "rtx 50", "rx 68", "rx 69", "rx 77", "rx 78", "rx 79", "rx 90", "arc b"]:
		if a.contains(hi): return "quality"
	return "balanced"

## What each preset gives up (Options shows it under the picker).
static func graphics_note(preset: String) -> String:
	match preset:
		"performance": return "Turns off indoor ambient occlusion and indoor haze; FXAA instead of SMAA; low-soft sun shadows."
		"quality": return "Everything on: SMAA, indoor ambient occlusion and haze, soft high sun shadows."
	return "Recommended: SMAA, indoor ambient occlusion and haze, soft sun shadows."
