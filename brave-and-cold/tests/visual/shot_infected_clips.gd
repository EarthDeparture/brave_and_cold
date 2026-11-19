extends SceneTree
## Review strip: v3 infected clips, 6 frames each from the side (and a 3/4 for rise clips).
## args: clip names (default sprint rise_back) -> res://shots/review/w21/clips_<name>.png
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var names: Array = OS.get_cmdline_user_args()
	if names.is_empty(): names = ["sprint", "rise_back"]
	root.size = Vector2i(1800, 600)
	var cam := Camera3D.new(); root.add_child(cam); cam.fov = 34.0
	var sun := DirectionalLight3D.new(); root.add_child(sun); sun.rotation = Vector3(-0.7, 0.8, 0)
	var we := WorldEnvironment.new(); var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color(0.72, 0.75, 0.8)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.8, 0.8, 0.85); env.ambient_light_energy = 0.8; we.environment = env; root.add_child(we)
	var gnd := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(40, 40); gnd.mesh = pm; root.add_child(gnd)
	for nm in names:
		var models: Array = []
		for i in 6:
			var m: Node3D = (load("res://assets/infected/v3/infected_v3_%d.glb" % (i % 4)) as PackedScene).instantiate(); root.add_child(m)
			m.position = Vector3(i * 1.6, 0, 0); m.rotation.y = PI * 0.5   # faces -X... side view from +Z
			var ap: AnimationPlayer = m.find_children("*", "AnimationPlayer", true, false)[0]
			if not ap.has_animation(nm): print("MISSING ", nm); quit(1); return
			ap.play(nm); ap.seek(ap.get_animation(nm).length * i / 6.0, true); ap.pause()
			models.append(m)
		cam.position = Vector3(4.0, 1.0, 8.5); cam.look_at(Vector3(4.0, 0.7, 0))
		for f in 4: await process_frame
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute("res://shots/review/w21")
		root.get_texture().get_image().save_png("res://shots/review/w21/clips_%s.png" % nm)
		for m in models: m.queue_free()
		await process_frame
	quit(0)
