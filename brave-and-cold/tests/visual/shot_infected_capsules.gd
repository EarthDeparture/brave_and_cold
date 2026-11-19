extends SceneTree
## W21 P1 review still: the InfectedBody capsules (hit zones / ragdoll bodies) drawn over the posed v3 infected in
## six clips. Head red, neck orange, torso yellow, arms blue, legs green. -> res://shots/review/w21/capsules.png
func _initialize() -> void: call_deferred("run")
const COL := {"head": Color(1, 0.1, 0.1, 0.45), "neck": Color(1, 0.55, 0.1, 0.45), "chest": Color(1, 0.9, 0.1, 0.35), "belly": Color(1, 0.9, 0.1, 0.35), "pelvis": Color(0.9, 0.8, 0.2, 0.35), "arm": Color(0.2, 0.5, 1, 0.45), "leg": Color(0.2, 0.9, 0.3, 0.4)}
func run() -> void:
	var cam := Camera3D.new(); root.add_child(cam); cam.fov = 40.0
	var sun := DirectionalLight3D.new(); root.add_child(sun); sun.rotation = Vector3(-0.8, 0.6, 0)
	var we := WorldEnvironment.new(); var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color(0.62, 0.66, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.8, 0.8, 0.85); env.ambient_light_energy = 0.7; we.environment = env; root.add_child(we)
	var clips := [["idle", 0.4], ["chase", 0.3], ["attack", 0.5], ["crawl", 0.4], ["feed", 0.5], ["dormant", 0.5]]
	var nocaps := OS.get_cmdline_user_args().has("crawl")
	if nocaps: clips = [["crawl", 0.1], ["crawl", 0.35], ["crawl", 0.6], ["crawl", 0.85], ["crawl", 0.5], ["crawl", 0.25]]
	var tiles: Array[Image] = []
	for c in clips:
		var m: Node3D = (load("res://assets/infected/v3/infected_v3_1.glb") as PackedScene).instantiate(); root.add_child(m)
		var ap: AnimationPlayer = m.find_children("*", "AnimationPlayer", true, false)[0]
		ap.play(String(c[0])); ap.seek(ap.get_animation(String(c[0])).length * float(c[1]), true); ap.pause()
		var sk: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0]
		await process_frame
		var ids := InfectedBody.bone_ids(sk)
		var caps: Array[Node3D] = []
		var lo := Vector3.INF; var hi := -Vector3.INF
		for i in InfectedBody.ROWS.size():
			var sg := InfectedBody.segment(sk, ids[i], InfectedBody.ROWS[i])
			var a: Vector3 = sg[0]; var b: Vector3 = sg[1]; var r: float = float(sg[2]) + (InfectedBody.PAD_HEAD if InfectedBody.ROWS[i][7] == "head" else InfectedBody.PAD)
			var mi := MeshInstance3D.new(); var cm := CapsuleMesh.new(); cm.radius = r; cm.height = (b - a).length() + 2.0 * r; mi.mesh = cm
			var mat := StandardMaterial3D.new(); mat.albedo_color = COL[String(InfectedBody.ROWS[i][7])]; mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.no_depth_test = true
			mi.material_override = mat
			var up := (b - a).normalized() if (b - a).length() > 1e-4 else Vector3.UP
			var xx := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
			mi.transform = Transform3D(Basis(xx, up, xx.cross(up)), (a + b) * 0.5)
			if not nocaps: root.add_child(mi); caps.append(mi)
			else: mi.free()
			lo = lo.min(a.min(b)); hi = hi.max(a.max(b))
		var ctr := (lo + hi) * 0.5
		cam.global_position = ctr + (Vector3(2.4, 0.9, 0.4) if nocaps else Vector3(1.6, 0.5, -2.6)); cam.look_at(ctr)
		for f in 4: await process_frame
		await RenderingServer.frame_post_draw
		var im := root.get_texture().get_image(); im.resize(480, 360); tiles.append(im)
		for cp in caps: cp.queue_free()
		m.queue_free()
	var sheet := Image.create(1440, 720, false, tiles[0].get_format())
	for i in tiles.size(): sheet.blit_rect(tiles[i], Rect2i(0, 0, 480, 360), Vector2i((i % 3) * 480, (i / 3) * 360))
	DirAccess.make_dir_recursive_absolute("res://shots/review/w21")
	sheet.save_png("res://shots/review/w21/%s.png" % ("crawl_legs" if nocaps else "capsules"))
	quit(0)
