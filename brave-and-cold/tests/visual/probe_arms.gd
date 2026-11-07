extends SceneTree
## H1 arms probe: wrist angles / stretch for every rifle (hip, aimed, bolt, reload), axe, fists, torch;
## front + side captures of the arms -> res://shots/arms/
var w: Node3D
var vm: Viewmodel
func _initialize() -> void: call_deferred("run")
func frames(n: int) -> void:
	for i in n: await process_frame
func rep(tag: String) -> void:
	for sd in ["r", "l"]:
		var d: Dictionary = vm.ik[sd]
		if d.is_empty(): continue
		var vis: bool = (vm._right if sd == "r" else vm._left).visible
		if not vis: continue
		print("ARMS %-28s %s flex=%6.1f dev=%6.1f stretch=%.3f shift=%.3f elbow=%s" % [tag, sd, d.flex, d.dev, d.stretch, d.shift, str(snapped(d.elbow, Vector3.ONE * 0.01))])
func shot(id: String, side := false) -> void:
	await frames(12)
	rep(id)
	if not OS.get_cmdline_user_args().has("noshots"):
		root.get_texture().get_image().save_png("res://shots/arms/%s.png" % id)
		if side:
			# side view: a camera beside the player's head looking across at the arms (viewmodel meshes are normal geometry)
			var c := Camera3D.new(); c.fov = 55; w.player.cam.add_child(c)
			c.position = Vector3(0.95, -0.10, -0.25); c.look_at(w.player.cam.to_global(Vector3(0.0, -0.22, -0.30)), w.player.cam.global_basis.y)
			c.make_current(); await frames(4)
			root.get_texture().get_image().save_png("res://shots/arms/%s_side.png" % id)
			c.position = Vector3(-0.15, 0.85, -0.25); c.look_at(w.player.cam.to_global(Vector3(0.0, -0.22, -0.35)), -w.player.cam.global_basis.z)
			await frames(4)
			root.get_texture().get_image().save_png("res://shots/arms/%s_top.png" % id)
			c.queue_free(); w.player.cam.make_current(); await frames(2)
func run() -> void:
	root.size = Vector2i(1280, 720); SaveGame.pending = {}; seed(20261106)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/arms"))
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	w.out_path = ""; w.player.god = true; w.clock.hour = 12.0
	w.hud.hide()
	vm = w.viewmodel
	var pt: Vector3 = w.fire_lookout.approach_point(14.0)
	w.player.place(pt.x, pt.z); w.player.pitch = -0.05
	for rid: String in WeaponPresentation.IDS:
		if w.inv.count(rid) < 1: w.inv.add(rid)
		w.inv.use(rid); w.rifle_up = true; w.player.zoom_i = 0
		w.aim_override = false; await frames(40); await shot("%s_hip" % rid, rid == WeaponPresentation.IDS[0])
		w.aim_override = true; await frames(40); await shot("%s_ads" % rid, rid == WeaponPresentation.IDS[0])
		w.aim_override = false
		vm.freeze_t = 0.6; vm._fire_t = 0.6; vm._kick = 1.0; await frames(3); rep("%s_cycle" % rid)
		vm.freeze_t = -1.0; vm._fire_t = -1.0
	w.rifle_up = false
	await frames(40); await shot("axe_idle", true)
	vm.torch_on = true; await frames(30); await shot("torch", true); vm.torch_on = false
	quit(0)
