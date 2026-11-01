extends SceneTree
## Which part of Zombie._move costs ~40 us per call: time each collision / height query in isolation, in the real world.
var w: Node3D
func _initialize() -> void: call_deferred("run")
func run() -> void:
	SaveGame.pending = {}
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	var cb: Cabin = w.cabins[1]
	var base := cb.to_global(Vector3(0, 0, Cabin.HZ + 22.0))
	var pts: Array[Vector3] = []
	for i in 2000:
		pts.append(base + Vector3(randf_range(-30, 30), 0, randf_range(-30, 30)))
	var t0 := Time.get_ticks_usec()
	for p in pts: w.forest.resolve_trunks(p.x, p.z, 0.35)
	var t_forest := (Time.get_ticks_usec() - t0) / 2000.0
	t0 = Time.get_ticks_usec()
	for p in pts: RoadNet.resolve_actor(p, p + Vector3(0.02, 0, 0), 0.4)
	var t_road := (Time.get_ticks_usec() - t0) / 2000.0
	t0 = Time.get_ticks_usec()
	for p in pts:
		for c in w.colliders:
			if absf(c.position.x - p.x) > 9.0 or absf(c.position.z - p.z) > 9.0: continue
			c.resolve(p.x, p.z, 0.4)
	var t_cab := (Time.get_ticks_usec() - t0) / 2000.0
	t0 = Time.get_ticks_usec()
	for p in pts:
		for c in w.colliders:
			if absf(c.position.x - p.x) < 9.0 and absf(c.position.z - p.z) < 9.0:
				c.floor_at(p.x, p.z, 0.0)
				break
	var t_floor := (Time.get_ticks_usec() - t0) / 2000.0
	t0 = Time.get_ticks_usec()
	for p in pts: RoadNet.lift(IceField.lift(w.terrain.data.get_height(Vector3(p.x, 0.0, p.z)), p.x, p.z), p.x, p.z, p.y)
	var t_h := (Time.get_ticks_usec() - t0) / 2000.0
	t0 = Time.get_ticks_usec()
	for p in pts: w.snow.zombie_speed_mult(p.x, p.z)
	var t_snow := (Time.get_ticks_usec() - t0) / 2000.0
	print("MOVEPROBE us/call forest=%.1f road=%.1f cabins(n=%d)=%.1f floor=%.1f height=%.1f snow=%.1f" % [t_forest, t_road, w.colliders.size(), t_cab, t_floor, t_h, t_snow])
	quit(0)
