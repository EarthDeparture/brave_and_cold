extends SceneTree
## W19l: the weapon tuck at a wall (pistol, carbine): free vs at a wall 0.55 m from the eye.
func _initialize() -> void: call_deferred("run")
func run() -> void:
	root.size = Vector2i(1280, 720); SaveGame.pending = {}; seed(20261114)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/review"))
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 700:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null: break
	w.out_path = ""; w.player.god = true; w.clock.hour = 12.5; w.hud.visible = false
	var pt: Vector3 = w.fire_lookout.approach_point(14.0); w.player.place(pt.x, pt.z)
	var cam: Camera3D = w.player.cam
	for id: String in [RifleDB.PISTOL, "timber_bolt_carbine"]:
		w.inv.add(id); w.inv.use(id); w.rifle_up = true
		for i in 70: await process_frame
		root.get_texture().get_image().save_png("res://shots/review/tuck_%s_free.png" % id)
		w.viewmodel.visible = false; for i in 3: await process_frame
		root.get_texture().get_image().save_png("res://shots/review/tuck_%s_novm.png" % id)
		w.viewmodel.visible = true; for i in 3: await process_frame
		var wall := StaticBody3D.new(); var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(4, 4, 0.2); cs.shape = bx; wall.add_child(cs)
		var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = bx.size; mi.mesh = bm
		var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.45, 0.42, 0.38); mi.material_override = mat; wall.add_child(mi)
		root.add_child(wall)
		wall.global_transform = Transform3D(cam.global_basis, cam.global_position - cam.global_basis.z * 0.60)
		for i in 60: await process_frame
		root.get_texture().get_image().save_png("res://shots/review/tuck_%s_wall.png" % id)
		wall.queue_free(); for i in 30: await process_frame
	print("TUCK_DONE"); quit(0)
