extends SceneTree
## H1 arms review, standalone (no world): every rifle hip / aimed / bolt mid-cycle / reload, hatchet, fists, torch.
## Prints wrist angles + arm stretch; saves first-person, side and top views with shoulder / elbow markers.
##   godot --path brave-and-cold --script res://tests/visual/arms_review.gd [-- noshots] [-- only=<id>]
var player: Player
var vm: Viewmodel
var markers: Array[MeshInstance3D] = []
var shots := true
func _initialize() -> void: call_deferred("run")
func frames(n: int) -> void:
	for i in n: await process_frame
func rep(tag: String) -> String:
	var out := ""
	for sd in ["r", "l"]:
		var d: Dictionary = vm.ik[sd]
		var vis: bool = (vm._right if sd == "r" else vm._left).visible
		if d.is_empty() or not vis: continue
		var line := "ARMS %-30s %s bend=%5.1f a=%6.1f b=%6.1f stretch=%.3f shift=%.3f" % [tag, sd, d.bend, d.flex, d.dev, d.stretch, d.shift]
		if OS.get_cmdline_user_args().has("dbg"):
			var sl: MeshInstance3D = vm._sl_r if sd == "r" else vm._sl_l
			line += "\n    wrist=%s elbow=%s shoulder=%s sleeve_o=%s sleeve_len=%.3f vis=%s" % [str(snapped(d.wrist, Vector3.ONE*.01)), str(snapped(d.elbow, Vector3.ONE*.01)), str(snapped(d.shoulder, Vector3.ONE*.01)), str(snapped(sl.transform.origin, Vector3.ONE*.01)), sl.transform.basis.z.length() * 0.52, str(sl.visible)]
		if OS.get_cmdline_user_args().has("dbg") and sd == "r" and vm.mode == "rifle":
			var sk: Skeleton3D = vm._right.skeleton; var bi := sk.find_bone("index_02")
			line += "\n    idx02=%s tool=%s stock=%s" % [str(sk.get_bone_pose_rotation(bi)), str(vm._right.grips["ToolGrip"][bi]), str(vm._right.grips["StockGrip"][bi])]
			line += "\n    bolt=%s hand=%s palm=%s fit=%s" % [str(snapped(vm._rifle.socket_transform("BoltHand").origin, Vector3.ONE*.005)), str(snapped(vm._right.transform.origin, Vector3.ONE*.005)), str(snapped(vm._right.transform * vm.PALM, Vector3.ONE*.005)), str(vm._fit)]
		print(line); out += line + "\n"
	return out
func mark() -> void:
	var i := 0
	for sd in ["r", "l"]:
		var d: Dictionary = vm.ik[sd]
		for k in ["shoulder", "elbow"]:
			var m := markers[i]; i += 1
			m.visible = not d.is_empty() and (vm._right if sd == "r" else vm._left).visible
			if m.visible: m.position = d[k]
func shot(id: String) -> void:
	await frames(6)
	if OS.get_cmdline_user_args().has("nobare"):
		vm._right.bare.visible = false; vm._right.nails.visible = false
	if OS.get_cmdline_user_args().has("nosleeve"):
		vm._sl_r.visible = false
	if OS.get_cmdline_user_args().has("listmesh") and id.ends_with("cycle"):
		for mi: MeshInstance3D in vm.find_children("*", "MeshInstance3D", true, false):
			if mi.is_visible_in_tree():
				var a3 := mi.global_transform * mi.get_aabb()
				print("MESH ", mi.get_path(), " centre=", snapped(player.cam.to_local(a3.get_center()), Vector3.ONE * 0.01), " size=", snapped(a3.size, Vector3.ONE*0.01))
	rep(id)
	if not shots: return
	mark()
	root.get_texture().get_image().save_png("res://shots/arms/%s.png" % id)
	var c := Camera3D.new(); c.fov = 50; player.cam.add_child(c); c.near = 0.02
	c.position = Vector3(1.25, -0.15, -0.35); c.look_at(player.cam.to_global(Vector3(0.0, -0.20, -0.32)), Vector3.UP)
	c.make_current(); await frames(3)
	root.get_texture().get_image().save_png("res://shots/arms/%s_side.png" % id)
	c.position = Vector3(0.0, 1.20, -0.35); c.look_at(player.cam.to_global(Vector3(0.0, -0.20, -0.35)), Vector3.FORWARD)
	await frames(3)
	root.get_texture().get_image().save_png("res://shots/arms/%s_top.png" % id)
	c.queue_free(); player.cam.current = true
	for m in markers: m.visible = false
	await frames(2)
func run() -> void:
	shots = not OS.get_cmdline_user_args().has("noshots")
	root.size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/arms"))
	var world := Node3D.new(); root.add_child(world)
	var env := WorldEnvironment.new(); env.environment = Environment.new(); world.add_child(env)
	env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(0.55, 0.60, 0.66)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color(0.8, 0.87, 1)
	env.environment.ambient_light_energy = 0.65; env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var sun := DirectionalLight3D.new(); world.add_child(sun); sun.rotation_degrees = Vector3(-50, -20, 0)
	var floor_m := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(20, 20); floor_m.mesh = pm; world.add_child(floor_m)
	floor_m.position = Vector3(0, -1.65, 0)
	player = Player.new(); world.add_child(player); player.set_process(false); player.set_physics_process(false)
	player.cam = Camera3D.new(); player.add_child(player.cam); player.cam.current = true; player.cam.near = 0.015; player.cam.fov = 70
	vm = Viewmodel.new(); vm.player = player; vm.detail_enabled = true; player.cam.add_child(vm)
	for f in ["nofit", "nowrap", "noclamp"]:
		if OS.get_cmdline_user_args().has(f): vm.dbg[f] = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("magrot="):
			var v := a.substr(7).split(","); vm.dbg["magrot"] = Vector3(float(v[0]), float(v[1]), float(v[2]))
	var sm := SphereMesh.new(); sm.radius = 0.025; sm.height = 0.05
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(1, 0.2, 0.1); mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for i in 4:
		var m := MeshInstance3D.new(); m.mesh = sm; m.material_override = mat; vm.add_child(m); m.visible = false; markers.append(m)
	# torso reference: chest box under the eye, so the arm proportions can be judged in the side / top views
	var torso := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.40, 0.55, 0.22); torso.mesh = bm
	var tm := StandardMaterial3D.new(); tm.albedo_color = Color(0.3, 0.32, 0.36, 0.35); tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	torso.material_override = tm; vm.add_child(torso); torso.position = Vector3(0, -0.50, 0.12)
	var only := ""
	for a in OS.get_cmdline_user_args(): if a.begins_with("only="): only = a.substr(5)
	vm.mode = "rifle"; vm._cur = "rifle"; vm._equip = 1.0
	for rid: String in WeaponPresentation.IDS:
		if only != "" and not rid.begins_with(only) and only not in ["axe", "fists", "torch"]: continue
		if only in ["axe", "fists", "torch"]: break
		vm.equip_weapon(rid); vm.weapon_id = rid; vm.mode = "rifle"; vm._cur = "rifle"
		player.aim_k = 0.0; player.cam.fov = 70; await frames(20); await shot("%s_hip" % rid)
		player.aim_k = 1.0; player.cam.fov = 70; await frames(20); await shot("%s_ads" % rid)
		player.aim_k = 0.0
		vm.freeze_t = 0.62; vm._fire_t = 0.62; vm._kick = 1.0; await frames(4); await shot("%s_cycle" % rid)
		vm.freeze_t = -1.0; vm._fire_t = -1.0; await frames(4)
		var rc := "reload_insert" if vm._rifle.is_lever_action() else "reload_tactical"
		if vm.play_weapon_clip(rc):
			vm.freeze_t = 1.0; vm._weapon_clip_t = 1.0; await frames(4); await shot("%s_reload" % rid)
			vm.freeze_t = -1.0; vm.cancel_weapon_clip(); await frames(4)
	if only == "" or only in ["axe", "fists", "torch"]:
		vm.mode = "axe"; vm._cur = "axe"; await frames(20); await shot("axe_idle")
		vm.swing(true); vm.freeze_t = 0.30; vm._swing_t = 0.30; await frames(4); await shot("axe_swing"); vm.freeze_t = -1.0; vm._swing_t = -1.0
		vm.mode = "fists"; vm._cur = "fists"; await frames(20); await shot("fists_idle")
		vm.torch_on = true; await frames(20); await shot("torch"); vm.torch_on = false
		vm.mode = "none"; vm._cur = "none"; vm.watch_override = true; await frames(150); await shot("watch_empty"); vm.watch_override = false
	quit(0)
