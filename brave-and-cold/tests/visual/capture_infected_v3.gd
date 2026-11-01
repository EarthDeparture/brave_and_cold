extends SceneTree
## Infected v3 look check in the real game light: new model (variants) next to the current worker infected, clear
## noon and dusk, at 3 m, 8 m and 20 m -> res://shots/infected_v3/<light>_<dist>.png
var w: Node3D
func _initialize() -> void: call_deferred("run")
func frames(n: int) -> void:
	for i in n: await process_frame
func run() -> void:
	root.size = Vector2i(1280, 720); SaveGame.pending = {}; seed(20261101)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/infected_v3"))
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	w.out_path = ""; w.player.god = true
	w.hud.visible = false; w.rifle_up = false
	if w.get("viewmodel") != null: w.viewmodel.hide()
	var cb: Cabin = w.cabins[1]
	var p := cb.to_global(Vector3(0, 0, Cabin.HZ + 16.0))
	p.y = w._ground(p.x, p.z).y
	w.player.place(p.x + 40.0, p.z + 40.0)
	var models: Array[Node3D] = []
	var paths := ["res://assets/infected/detail/winter_worker_detail.glb"]
	for v in 4: paths.append("res://assets/infected/v3/infected_v3_%d.glb" % v)
	var right := cb.global_basis.x
	for i in paths.size():
		if not ResourceLoader.exists(paths[i]): continue
		var m: Node3D = (load(paths[i]) as PackedScene).instantiate()
		root.add_child(m)
		var q: Vector3 = p + right * (float(i) - 2.0) * 1.3
		q.y = w._ground(q.x, q.z).y
		m.global_position = q
		m.rotation.y = cb.rotation.y
		models.append(m)
	var c := Camera3D.new(); c.fov = 50; root.add_child(c)
	var fwd := cb.global_basis.z
	for light in [["noon", 12.0], ["dusk", 17.0]]:
		w.clock.hour = float(light[1]); w.weather.set_state(0, true); w.weather.locked = true
		w.sky_rig.apply_hour(float(light[1]))
		for dist in [1.4, 3.5, 8.0, 20.0]:
			c.global_position = p - fwd * dist + Vector3(0, 1.6, 0)
			c.look_at(p + Vector3(0, 1.55 if dist < 2 else (1.0 if dist < 5 else 0.9), 0), Vector3.UP)
			c.make_current()
			await frames(20)
			root.get_texture().get_image().save_png("res://shots/infected_v3/%s_%02d.png" % [light[0], int(dist)])
	print("INFCAP done ", models.size())
	quit(0)
