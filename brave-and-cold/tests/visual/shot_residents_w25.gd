extends SceneTree
## W25 review: the town's named residents (rowan, lin, sam) as the player meets them - full body at 3 m and face at
## 0.9 m, cloudy noon, inside the store and outside on the snow. -> res://shots/review/w25/res_<id>_<view>.png
var w: Node3D
func _initialize() -> void: call_deferred("run")
func grab(name: String) -> void:
	for f in 12: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/review/w25/res_%s.png" % name)
	print("SHOT ", name)
func run() -> void:
	create_timer(300).timeout.connect(func() -> void: quit(2))
	root.size = Vector2i(1600, 900); SaveGame.pending = {}; seed(20261004)
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for i in 900:
		await process_frame
		if w.town_life != null and w.gear != null and w.pop != null: break
	DirAccess.make_dir_recursive_absolute("res://shots/review/w25")
	w.out_path = ""; w.hud.visible = false; w.player.god = true; w.clock.time_scale = 0.0
	w.player.frozen = true; w.player.sim_on = false
	w.weather.lock_state(Weather.S.CLOUDY); w.weather.advance(120, 0); w.clock.hour = 12; w.sky_rig.apply_hour(12)
	var life: TownLife = w.town_life
	print("RESIDENTS ", life.actors.keys())
	life.set_process(false); life.set_physics_process(false)   # (its schedule put Rowan back behind the counter)
	var st: Store = life.store
	var outside: Vector3 = st.to_global(Vector3(0, 0, Store.HZ + 6.0)); outside.y = w._ground_y(outside.x, outside.z)
	for id in life.actors.keys():
		var a: TownResident = life.actors[id]
		a.visible = true; a.mode = "at"; a.pose = "idle"
		a.global_position = outside
		var cdir := Vector3(0, 0, 1).rotated(Vector3.UP, st.rotation.y)
		var campos := outside + cdir * 3.0
		var dd := campos - outside
		a.rotation.y = atan2(-dd.x, -dd.z)
		for i in 90: a._process(1.0 / 60)
		a.set_process(false); a.set_physics_process(false)
		a.global_position = outside; a.rotation.y = atan2(-dd.x, -dd.z)   # (Rowan's routine walked him back to the counter)
		for i in 3: await process_frame
		var fwd: Vector3 = Vector3(-sin(a.rotation.y), 0, -cos(a.rotation.y))
		var side := Vector3(fwd.z, 0, -fwd.x)
		for v in [["full", fwd * 3.0 + Vector3(0, 1.6, 0), Vector3(0, 1.0, 0)], ["face", fwd * 0.9 + side * 0.12 + Vector3(0, 1.68, 0), Vector3(0, 1.62, 0)], ["side", side * 2.6 + fwd * 1.0 + Vector3(0, 1.55, 0), Vector3(0, 1.0, 0)], ["back34", -fwd * 2.2 + side * 1.4 + Vector3(0, 1.6, 0), Vector3(0, 1.1, 0)]]:
			var e: Vector3 = a.global_position + v[1]
			var t: Vector3 = a.global_position + v[2]
			w.player.position = e
			var d := t - e
			w.player.yaw = atan2(-d.x, -d.z); w.player.pitch = atan2(d.y, Vector2(d.x, d.z).length())
			await grab("%s_%s" % [id, v[0]])
		a.set_process(true); a.set_physics_process(true)
		a.global_position = Vector3(0, -500, 0)
	quit(0)
