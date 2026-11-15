extends SceneTree
## W19r: bakes the far-card trees into impostor atlases: 8 variants (rows) x 8 azimuths (columns), frame FW x FH,
## albedo+alpha and world normals. Run (not headless):
##   godot --path . --script res://tests/visual/bake_impostors.gd
## then tools/forest/dilate_impostors.py fills the transparent texels with edge colour (clean mips).
const VARIANTS := ["spruce_a", "spruce_b", "spruce_c", "snow_pine_open", "snow_fir_full", "snow_spruce_wind", "snow_snag", "winter_birch"]
const FW := 128
const FH := 256
const DIRS := 8
const OUT := "res://assets/environment_detail/impostors/"
const TREE_H := 18.0   # the shader's snow noise scales with the instance height: bake at a typical tree
func _initialize() -> void: call_deferred("run")
func _mesh(path: String) -> Mesh:
	var n := (load(path) as PackedScene).instantiate()
	var m: Mesh = (n.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	n.free(); return m
func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "raw"))
	var sv := SubViewport.new(); sv.size = Vector2i(FW, FH); sv.transparent_bg = true; sv.own_world_3d = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS; sv.msaa_3d = Viewport.MSAA_DISABLED
	root.add_child(sv)
	var env := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_CLEAR_COLOR
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR; env.environment = e; sv.add_child(env)
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.near = 1.0; cam.far = 400.0; sv.add_child(cam)
	var mat := ShaderMaterial.new(); mat.shader = load("res://world/shaders/boreal_bake.gdshader")
	mat.set_shader_parameter("crown_spray_atlas", true)
	mat.set_shader_parameter("bough_albedo", load("res://assets/environment_detail/forest_quality/crown_sprays.png"))
	mat.set_shader_parameter("diversity_albedo", load("res://assets/environment_detail/tree_diversity/winter_twigs.png"))
	mat.set_shader_parameter("diversity_far_albedo", load("res://assets/environment_detail/tree_diversity/winter_boughs_far.png"))
	mat.set_shader_parameter("diversity_bark", load("res://assets/environment_detail/forest_quality/winter_bark.png"))
	mat.set_shader_parameter("diversity_bark_normal", load("res://assets/environment_detail/forest_quality/winter_bark_normal.png"))
	mat.set_shader_parameter("wind_speed", 0.0); mat.set_shader_parameter("far_mass", 0.0)
	var mi := MeshInstance3D.new(); mi.material_override = mat; sv.add_child(mi)
	var albedo := Image.create(FW * DIRS, FH * VARIANTS.size(), false, Image.FORMAT_RGBA8)
	var normal := Image.create(FW * DIRS, FH * VARIANTS.size(), false, Image.FORMAT_RGBA8)
	var meta := {"fw": FW, "fh": FH, "dirs": DIRS, "variants": VARIANTS, "frames": []}
	for vi in VARIANTS.size():
		var bank := "res://assets/environment_detail/forest_quality" if vi < 6 else "res://assets/environment_detail/tree_diversity"
		var m := _mesh(bank + "/%s_far.glb" % VARIANTS[vi])
		mi.mesh = m
		var ab := m.get_aabb()
		var rad := maxf(maxf(absf(ab.position.x), absf(ab.end.x)), maxf(absf(ab.position.z), absf(ab.end.z)))
		var top := ab.end.y; var bot := minf(ab.position.y, 0.0)
		# frame: width 2 * rad, height top - bot, at aspect FW:FH (the larger of the two fits)
		var hh := maxf(top - bot, 2.0 * rad * float(FH) / float(FW))
		mi.scale = Vector3.ONE * TREE_H
		cam.size = hh * TREE_H
		meta["frames"].append({"h": hh, "bot": bot})   # in mesh units (1 = the tree's own scale)
		for d in DIRS:
			var az := TAU * float(d) / float(DIRS)
			var dir := Vector3(sin(az), 0.0, cos(az))
			var cy := (bot + hh * 0.5) * TREE_H
			cam.position = dir * 150.0 + Vector3(0, cy, 0)
			cam.look_at(Vector3(0, cy, 0))
			for pass_i in 2:
				mat.set_shader_parameter("bake_mode", pass_i)
				for f in 4: await process_frame
				await RenderingServer.frame_post_draw
				var img := sv.get_texture().get_image(); img.convert(Image.FORMAT_RGBA8)
				(albedo if pass_i == 0 else normal).blit_rect(img, Rect2i(0, 0, FW, FH), Vector2i(d * FW, vi * FH))
		print("BAKED ", VARIANTS[vi], " h=", hh)
	albedo.save_png(ProjectSettings.globalize_path(OUT + "raw/impostor_albedo_raw.png"))
	normal.save_png(ProjectSettings.globalize_path(OUT + "raw/impostor_normal_raw.png"))
	var f := FileAccess.open(OUT + "impostors.json", FileAccess.WRITE); f.store_string(JSON.stringify(meta, "  ")); f.close()
	print("IMPOSTOR_BAKE done")
	quit(0)
