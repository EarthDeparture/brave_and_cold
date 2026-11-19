extends SceneTree
## W21 head hitbox, live: a real infected under its own AI / animation (shambling, then chasing a god-mode player)
## with the head zone (cranium + jaw ellipsoids, exactly what shots test) drawn every frame AFTER it animated. Six
## frames over its approach -> res://shots/review/w21/head_live.png. Any lag or offset between the drawn zone and the
## rendered head is the "hitbox not linked" bug.
class Overlay extends Node3D:
	var z: Zombie
	var head: MeshInstance3D
	var jaw: MeshInstance3D
	func _ready() -> void:
		process_priority = 1000
		for k in 2:
			var mi := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 1.0; sm.height = 2.0; mi.mesh = sm
			# outline only (fresnel rim, no depth test): the head mesh stays visible inside the drawn zone
			var mat := ShaderMaterial.new(); var sh := Shader.new()
			sh.code = "shader_type spatial; render_mode unshaded, depth_test_disabled, cull_disabled; uniform vec3 col; void fragment(){ float r = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))); ALBEDO = col; ALPHA = smoothstep(0.82, 0.97, r); }"
			mat.shader = sh; mat.set_shader_parameter("col", Vector3(1, 0.1, 0.1) if k == 0 else Vector3(1, 0.7, 0.1))
			mi.material_override = mat; add_child(mi)
			if k == 0: head = mi
			else: jaw = mi
	func _process(_d: float) -> void:
		if z == null or z._skin == null: return
		var sk := z._skin
		var gh := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("head"))
		var gj := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("jaw"))
		head.global_transform = gh * Transform3D(Basis.from_scale(InfectedBody.HEAD_R), InfectedBody.HEAD_C)
		jaw.global_transform = gj * Transform3D(Basis.from_scale(InfectedBody.JAW_R), InfectedBody.JAW_C)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	create_timer(200).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(20261119)
	root.size = Vector2i(1600, 900)
	var w: Node3D = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 600:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null: break
	w.out_path = ""; w.player.god = true; w.clock.hour = 12.0; w.clock.time_scale = 0.0
	w.sky_rig.apply_hour(12.0); w.weather.set_state(0, true); w.weather.locked = true
	var pp: Vector3 = w.fire_lookout.approach_point(40.0)
	w.player.place(pp.x, pp.z)
	for x in w.zombies.duplicate():
		if is_instance_valid(x): x.park() if x.has_method("park") else x.queue_free()
	var zp := pp + Vector3(0.6, 0, -7.0); zp.y = w._ground_y(zp.x, zp.z)
	var z: Zombie = w._add_zombie(zp, 9700)
	var ov := Overlay.new(); ov.z = z; root.add_child(ov)
	for f in 20: await process_frame
	w.noise_bus.emit_noise(w.player.position, 30.0, w.player)   # it comes for us
	var tiles: Array[Image] = []
	var cam := Camera3D.new(); cam.fov = 40.0; root.add_child(cam)
	for i in 6:
		for f in 12: await process_frame
		var hc: Vector3 = InfectedBody.head_centre(z._skin, z._skin.find_bone("head"))
		var fwd: Vector3 = -z.global_basis.z.normalized(); var side: Vector3 = z.global_basis.x.normalized()
		var view: Vector3 = fwd if i % 2 == 0 else (side if i % 4 == 1 else (fwd + side).normalized())
		cam.global_position = hc + view * 1.1 + Vector3(0, 0.08, 0); cam.look_at(hc)
		cam.current = true
		await process_frame
		await RenderingServer.frame_post_draw
		var crop := root.get_texture().get_image(); crop.resize(800, 450); tiles.append(crop)
		print("LIVE %d clip=%s state=%d dist=%.1f" % [i, z.clip, z.state, z.global_position.distance_to(w.player.position)])
	var sheet := Image.create(1600, 1350, false, tiles[0].get_format())
	for i in 6: sheet.blit_rect(tiles[i], Rect2i(0, 0, 800, 450), Vector2i((i % 2) * 800, (i / 2) * 450))
	DirAccess.make_dir_recursive_absolute("res://shots/review/w21")
	sheet.save_png("res://shots/review/w21/head_live.png")
	quit(0)
