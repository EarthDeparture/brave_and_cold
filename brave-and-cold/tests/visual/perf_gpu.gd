extends SceneTree
## W8c GPU cost per feature: fixed views x runtime toggles, GPU ms from the renderer's own timer (not frame
## time, which vsync / CPU hide). -> PERFGPU view variant gpu_ms cpu_ms draws prims
var w: Node3D
var _flat := StandardMaterial3D.new()
var extra_args: Array = []   # W19p: test_perf_budget drives this script with its own arguments
## W19p perf budget (Troy's GTX 1080 Ti, 1080p, Quality preset, SMAA, quiet machine): GPU ms and draw calls per view,
## ~15-20 % over what PF1-PF7 reached. A regression (shader, draw-call or occlusion) fails test_perf_budget.
const BUDGET := {"deck": [25.0, 2400], "trail": [16.0, 1400], "air_hill": [12.5, 900], "store": [14.0, 1900], "cabin_window": [15.0, 2100]}   # GPU ms loose (other apps on the GPU swing it 1-2 ms); draw calls are exact and tight
var budget_fail := 0
func _args() -> Array:
	return Array(OS.get_cmdline_user_args()) + extra_args
func _initialize() -> void: call_deferred("run")

func measure(vp: RID, n := 90) -> Array:
	var g := 0.0; var c := 0.0
	for f in 30: await process_frame
	for f in n:
		await process_frame
		g += RenderingServer.viewport_get_measured_render_time_gpu(vp); c += RenderingServer.viewport_get_measured_render_time_cpu(vp)
	return [g / n, c / n]

var _kind_orig := {}
func _sh(code: String) -> Shader:
	var x := Shader.new(); x.code = code; return x
func _kind_variant(fs: Node, v: String) -> void:
	var km: Dictionary = fs.get("_kind_mats")
	if km.is_empty(): return
	for k: String in km:
		if not _kind_orig.has(k): _kind_orig[k] = (km[k] as ShaderMaterial).shader
		(km[k] as ShaderMaterial).shader = _kind_orig[k]
	var gone := _sh("shader_type spatial;\nvoid vertex(){VERTEX=vec3(0.0);}\n")
	var amin := _sh("shader_type spatial;\nrender_mode cull_disabled;\nuniform sampler2D bough_albedo : source_color, filter_linear_mipmap;\nvoid fragment(){vec4 c=texture(bough_albedo,UV);ALBEDO=c.rgb;ALPHA=c.a;ALPHA_SCISSOR_THRESHOLD=.35;}\n")
	var smin := _sh("shader_type spatial;\nrender_mode cull_disabled;\nvoid fragment(){ALBEDO=COLOR.rgb;}\n")
	var um: ShaderMaterial = fs.get("_mat")
	if not _kind_orig.has("_uber"): _kind_orig["_uber"] = um.shader
	um.shader = _kind_orig["_uber"]
	if v == "far_noshadow" or v == "far_unshaded_test":
		var code: String = (_kind_orig["_uber"] as Shader).code
		code = code.replace("render_mode cull_disabled;", "render_mode cull_disabled, %s;" % ("shadows_disabled" if v == "far_noshadow" else "unshaded"))
		um.shader = _sh(code)
	match v:
		"no_crown": km["crown"].shader = gone
		"no_snow": km["snow"].shader = gone
		"no_bark": km["bark"].shader = gone
		"crown_min": km["crown"].shader = amin
		"snow_min": km["snow"].shader = smin
		"crown_tri": km["crown"].shader = load("res://world/shaders/boreal_crown_tri.gdshader")
		"c1_lodalpha", "c2_fades", "c3_a2c", "c4_full_tri":
			var st := int(v.substr(1, 1))
			var code := "shader_type spatial;\nrender_mode cull_disabled%s;\nuniform sampler2D bough_albedo : source_color, filter_linear_mipmap;\nvoid fragment(){vec4 c=texture(bough_albedo,UV);ALBEDO=c.rgb;\n" % (", alpha_to_coverage" if st >= 3 else "")
			code += "float lod=textureQueryLod(bough_albedo,UV).x;ALPHA=c.a*(1.0+max(lod,0.0)*.28);\n"
			if st >= 2: code += "float e=abs(dot(normalize(NORMAL),normalize(VIEW)));ALPHA*=mix(smoothstep(.10,.32,e),1.0,smoothstep(12.0,30.0,-VERTEX.z));ALPHA*=smoothstep(.45,1.5,-VERTEX.z);\n"
			if st >= 3: code += "ALPHA_ANTIALIASING_EDGE=.30;ALPHA_TEXTURE_COORDINATE=UV;\n"
			if st >= 4: code += "float fk=smoothstep(220.0,900.0,-VERTEX.z)*.75;ALBEDO=mix(ALBEDO,ALBEDO*vec3(.40,.46,.45)+vec3(.025,.035,.04),fk);ROUGHNESS=.93;SPECULAR=.13;if(!FRONT_FACING){NORMAL=-NORMAL;}\n"
			code += "ALPHA_SCISSOR_THRESHOLD=.35;}\n"
			km["crown"].shader = _sh(code)
		"crown_noa2c": km["crown"].shader = _sh((_kind_orig["crown"] as Shader).code.replace("alpha_to_coverage", "depth_draw_opaque"))

func run() -> void:
	root.size = Vector2i(1920, 1080); SaveGame.pending = {}
	Settings.load_all()
	if not _args().any(func(a: String) -> bool: return a.begins_with("graphics=")): Settings.graphics = "quality"
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 1500:
		await process_frame
		if w.opening != null and bool(w.get("built")): break
	w.out_path = ""; w.hud.hide()
	var vp := root.get_viewport_rid()
	for a0: String in _args():   # W19b: try SSAO quality levels (0 very low .. 3 high), half size
		if a0.begins_with("ssao_q="):
			RenderingServer.environment_set_ssao_quality(int(a0.substr(7)) as RenderingServer.EnvironmentSSAOQuality, true, 0.5, 2, 50.0, 300.0)
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var env: Environment = w.get_viewport().world_3d.environment if w.get_viewport().world_3d.environment != null else null
	for we in root.find_children("*", "WorldEnvironment", true, false): env = (we as WorldEnvironment).environment
	var sun: DirectionalLight3D = w.sun
	var lo: Vector3 = w.fire_lookout.global_position
	var path: Array = w.fire_lookout.site.path.points_world_xyz
	var a: Array = path[75]; var b: Array = path[104]
	var views := {
		"deck": [lo + Vector3(0, FireLookout.DECK_Y + 1.7, 2.2), lo + Vector3(0, FireLookout.DECK_Y - 8, 102)],
		"trail": [Vector3(a[0], w.player.ground_at(a[0], a[2]) + 1.7, a[2]), Vector3(b[0], w.player.ground_at(b[0], b[2]) + 0.5, b[2])],
	}
	var hc: Cabin = w.cabins[2]
	views["hamlet_night"] = [hc.to_global(Vector3(6.0, 0, 14.0)) + Vector3(0, 1.7, 0), hc.to_global(Vector3(-2.0, 1.8, 0))]
	views["cabin_in_night"] = [hc.to_global(Vector3(1.0, Cabin.FLOOR_LOCAL_Y + 1.7, 1.0)), hc.to_global(Vector3(-1.5, Cabin.FLOOR_LOCAL_Y + 0.4, -1.2))]
	# W19p: inside a cabin looking out of its side window (wall occluders must keep the view through the holes)
	views["cabin_window"] = [hc.to_global(Vector3(-0.8, Cabin.FLOOR_LOCAL_Y + 1.7, -0.3)), hc.to_global(Vector3(Cabin.HX + 20.0, 2.6, -0.3))]
	if not w.stores.is_empty():
		var st: Store = w.stores[0]
		var se: Vector3 = st.to_global(Vector3(0.0, 0.0, Store.HZ - 1.0)); se.y = st.global_position.y + Store.FLOOR_LOCAL_Y + 1.7
		views["store"] = [se, st.to_global(Vector3(0.0, 1.2, -Store.HZ))]
	# W19n: Troy's airfield views - beside the hangar toward the lookout hill (31 fps in game) and away from it (60+)
	if w.outpost != null and w.fire_lookout != null:
		var hg: Node3D = null
		for bi in w.outpost.interiors:
			if String(bi.building_id) == "hangar": hg = bi
		if hg != null:
			var lk: Vector3 = w.fire_lookout.global_position
			var d := Vector3(lk.x - hg.global_position.x, 0, lk.z - hg.global_position.z).normalized()
			var ex: Vector3 = hg.global_position + d * 26.0 + d.cross(Vector3.UP) * 10.0
			ex.y = w.player.ground_at(ex.x, ex.z) + 1.7
			views["air_hill"] = [ex, lk + Vector3(0, 10, 0)]
			views["air_away"] = [ex, ex - d * 100.0 + Vector3(0, -2, 0)]
	# W19q: inside outpost buildings looking out of a window (wall occluders must keep the view through it)
	if w.outpost != null:
		for bi in w.outpost.interiors:
			var fy2: float = float((bi.m as Dictionary).get("floor_y", 0.3))
			if String(bi.building_id) == "hq": views["hq_window"] = [bi.to_global(Vector3(6.0, fy2 + 1.7, 3.0)), bi.to_global(Vector3(9.0, fy2 + 1.4, 40.0))]
			if String(bi.building_id) == "bar1": views["bar_window"] = [bi.to_global(Vector3(-5.5, fy2 + 1.7, 0.5)), bi.to_global(Vector3(-5.5, fy2 + 1.3, 40.0))]
			if String(bi.building_id) == "mess": views["mess_in"] = [bi.to_global(Vector3(0.0, fy2 + 1.7, 4.0)), bi.to_global(Vector3(4.0, fy2 + 1.3, 40.0))]
	for a2: String in _args():
		if a2.begins_with("views="):
			var keep := a2.substr(6).split(",")
			for k: String in views.keys():
				if not keep.has(k): views.erase(k)
	var wx := Weather.S.SNOW if _args().has("snow") else Weather.S.CLEAR
	for a3: String in _args():
		if a3.begins_with("wx="): wx = int(a3.substr(3))   # W25 S16: 0 clear .. 4 blizzard
		if a3.begins_with("view_cap="): AtmosphereRig.view_cap_m = float(a3.substr(9))
	w.clock.hour = 12.0; w.weather.lock_state(wx); w.weather.advance(240, 0); w.sky_rig.apply_hour(12.0)
	for vn: String in views:
		var e: Vector3 = views[vn][0]; var t: Vector3 = views[vn][1]
		var night: bool = vn.ends_with("night")
		w.clock.hour = 23.0 if night else 12.0; w.sky_rig.apply_hour(w.clock.hour)
		if night: e.y = w.player.ground_at(e.x, e.z) + 1.7 if vn == "hamlet_night" else e.y
		w.player.frozen = true; w.player.sim_on = false; w.player.position = e; w.player._ready_ground = true
		w.player.cam.position = Vector3.ZERO; w.player.cam.look_at(t); w.player.yaw = w.player.cam.rotation.y; w.player.pitch = w.player.cam.rotation.x   # W19n: the player re-applies yaw / pitch every frame (the old views looked wherever yaw was)
		w.terrain.set_camera(w.player.cam)
		var ssao0: bool = env.ssao_enabled   # what the shipped rig chose for this view (W19b: indoors only)
		var aa_sweep := _args().has("aa_sweep")
		var split := _args().has("split")   # W19k: where the frame goes
		var kinds := _args().has("kinds")   # W19l PF1: cost per forest material kind
		var variants0 := ["base", "no_crown", "no_snow", "no_bark", "crown_min", "crown_noa2c", "crown_tri", "snow_min"] if kinds else []
		if _args().has("ab") or _args().has("budget"): variants0 = ["base"] if _args().has("budget") else ["base", "base2", "base3"]
		if _args().has("air"): variants0 = ["base", "no_forest", "forest_near_only", "no_backdrop", "no_snowfall", "sun_shadow_off", "no_outpost", "no_understory", "res_067"]
		if _args().has("occl"): variants0 = ["base", "no_occl", "base2", "no_occl2"]
		if _args().has("reach"): variants0 = ["base", "reach_off", "base2"]
		if _args().has("tiers"): variants0 = ["base", "no_big", "no_mid", "forest_near_only", "no_proxy", "sun_shadow_off", "no_forest"]
		if _args().has("farlod"): variants0 = ["base", "far_noshadow", "far_unshaded_test", "forest_near_only", "base2"]
		if _args().has("pfcheck"): variants0 = ["base", "crown_tri", "no_crown"]
		if _args().has("pfshot") and not _args().has("air") and not _args().has("farlod") and not _args().has("occl") and not _args().has("reach"): variants0 = ["base", "crown_tri"]
		if _args().has("crown_steps"): variants0 = ["base", "crown_tri", "crown_min", "c1_lodalpha", "c2_fades", "c3_a2c", "c4_full_tri"]
		var variants := variants0 if (kinds or _args().has("air") or _args().has("ab") or _args().has("budget") or _args().has("tiers") or _args().has("farlod") or _args().has("occl") or _args().has("reach")) else ["base", "no_moon_shadow", "no_local_shadows", "no_forest", "no_forest_shadow", "forest_flat", "forest_near_only", "res_067"] if split else ["msaa4", "msaa2", "fxaa", "smaa", "taa", "taa_smaa", "fsr_native", "fsr"] if aa_sweep else ["base", "no_ssao", "sun_shadow_off"] if _args().has("quick") else ["base", "msaa2", "msaa0", "no_ssao", "sun_shadow_off", "shadow_1024", "shadow_dist_150", "no_fog_vol"]
		for v: String in variants:
			root.msaa_3d = Viewport.MSAA_4X; env.ssao_enabled = true; sun.shadow_enabled = true
			RenderingServer.directional_shadow_atlas_set_size(2048, true); sun.directional_shadow_max_distance = 300.0
			root.use_taa = false; root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR; root.scaling_3d_scale = 1.0
			root.use_occlusion_culling = not v.begins_with("no_occl")   # W19o PF4
			w.view_reach_enabled = v != "reach_off"   # W25 S16
			if _args().has("base_aa=smaa"):   # W19l: the shipped Quality default
				root.msaa_3d = Viewport.MSAA_DISABLED; root.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
			if aa_sweep:   # W19f: AA modes at the shipped SSAO state
				env.ssao_enabled = ssao0
				root.msaa_3d = {"msaa4": Viewport.MSAA_4X, "msaa2": Viewport.MSAA_2X}.get(v, Viewport.MSAA_DISABLED)
				root.screen_space_aa = {"fxaa": Viewport.SCREEN_SPACE_AA_FXAA, "smaa": Viewport.SCREEN_SPACE_AA_SMAA, "taa_smaa": Viewport.SCREEN_SPACE_AA_SMAA}.get(v, Viewport.SCREEN_SPACE_AA_DISABLED)
				root.use_taa = v.begins_with("taa")
				if v.begins_with("fsr"):
					root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2; root.scaling_3d_scale = 1.0 if v == "fsr_native" else 0.67
			var moon_l: DirectionalLight3D = w.sky_rig.get("moon")
			if moon_l != null: moon_l.shadow_enabled = v != "no_moon_shadow"
			for lt: Light3D in w.find_children("*", "Light3D", true, false):
				if lt is DirectionalLight3D: continue
				if not lt.has_meta("perf_sh"): lt.set_meta("perf_sh", lt.shadow_enabled)
				lt.shadow_enabled = bool(lt.get_meta("perf_sh")) and v != "no_local_shadows"
			var fs: Node3D = w.get("forest")
			if fs != null:
				fs.visible = v != "no_forest"
				for gi: GeometryInstance3D in fs.find_children("*", "GeometryInstance3D", true, false):
					if not gi.has_meta("perf_cs"): gi.set_meta("perf_cs", gi.cast_shadow)
					gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if v == "no_forest_shadow" else int(gi.get_meta("perf_cs"))
			if fs != null:   # forest_flat: one plain opaque material (no alpha test, no shader work) = the forest's geometry cost
				for gi: GeometryInstance3D in fs.find_children("*", "GeometryInstance3D", true, false):
					if not gi.has_meta("perf_mo"): gi.set_meta("perf_mo", gi.material_override)
					gi.material_override = _flat if v == "forest_flat" else gi.get_meta("perf_mo")
					if not gi.has_meta("perf_vis"): gi.set_meta("perf_vis", gi.visible)
					var big_i: bool = gi.visibility_range_begin >= 400.0
					var mid_i: bool = gi.visibility_range_begin > 0.0 and not big_i
					var prox_i: bool = gi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
					gi.visible = bool(gi.get_meta("perf_vis")) and not (v == "forest_near_only" and gi.visibility_range_begin > 0.0) and not (v == "no_big" and big_i) and not (v == "no_mid" and mid_i) and not (v == "no_proxy" and prox_i)
			root.scaling_3d_scale = 0.67 if v == "res_067" else root.scaling_3d_scale
			if fs != null and kinds: _kind_variant(fs, v)
			for pair2: Array in [["backdrop", "no_backdrop"], ["snowfall", "no_snowfall"], ["outpost", "no_outpost"], ["understory", "no_understory"]]:
				var n2: Variant = w.get(pair2[0])
				if n2 is Node3D:
					if not (n2 as Node3D).has_meta("perf_v"): (n2 as Node3D).set_meta("perf_v", (n2 as Node3D).visible)
					(n2 as Node3D).visible = bool((n2 as Node3D).get_meta("perf_v")) and v != pair2[1]
			match v:
				"msaa2": root.msaa_3d = Viewport.MSAA_2X
				"msaa0": root.msaa_3d = Viewport.MSAA_DISABLED
				"no_ssao": env.ssao_enabled = false
				"sun_shadow_off": sun.shadow_enabled = false
				"shadow_1024": RenderingServer.directional_shadow_atlas_set_size(1024, true)
				"shadow_dist_150": sun.directional_shadow_max_distance = 150.0
				"no_fog_vol": env.volumetric_fog_enabled = false
			var r: Array = await measure(vp)
			if _args().has("pfshot"):   # W19l: A/B stills of the measured frames
				var tag := ""
				for a1: String in _args():
					if a1.begins_with("tag="): tag = a1.substr(4)
				DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/review/pf1"))
				root.get_texture().get_image().save_png("res://shots/review/pf1/%s_%s%s.png" % [vn, v, tag])
			print("PERFGPU %s %s gpu_ms=%.2f cpu_ms=%.2f draws=%d prims=%d far=%.0f" % [vn, v, r[0], r[1],
				int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)), w.player.cam.far])
			if _args().has("budget") and BUDGET.has(vn):
				var lim: Array = BUDGET[vn]
				var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
				var ok: bool = float(r[0]) <= float(lim[0]) and dc <= int(lim[1])
				if not ok: budget_fail += 1
				print("%s %s within budget: %.2f ms <= %.1f, %d draws <= %d" % ["PASS" if ok else "FAIL", vn, r[0], lim[0], dc, lim[1]])
	if _args().has("budget"):
		print("RESULT budget fails=%d" % budget_fail)
		quit(1 if budget_fail > 0 else 0)
		return
	quit()
