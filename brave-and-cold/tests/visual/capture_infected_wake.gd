extends SceneTree
## Infected v3 sleeper: lies face down (dormant), the player comes close, it rises (1.8 s) and turns to chase.
## A frame every 0.2 s -> res://shots/infected_wake/NN.png
var w: Node3D
func _initialize() -> void: call_deferred("run")
func frames(n: int) -> void:
	for i in n: await process_frame
func run() -> void:
	root.size = Vector2i(1280, 720); SaveGame.pending = {}; seed(20261104)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/infected_wake"))
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	w.out_path = ""; w.player.god = true; w.clock.hour = 12.0
	w.weather.set_state(0, true); w.weather.locked = true
	w.hud.visible = false; w.rifle_up = false; w.pop.set_process(false)
	var cb: Cabin = w.cabins[1]
	var p := cb.to_global(Vector3(0, 0, Cabin.HZ + 18.0))
	p.y = w._ground(p.x, p.z).y
	var right := cb.global_basis.x
	var ppos := p + right * 9.0
	w.player.place(ppos.x, ppos.z)
	var z: Zombie = w._add_zombie(p, 5501)
	z.activate(p, 5501, Zombie.Kind.SLEEPER)
	var c := Camera3D.new(); c.fov = 50; root.add_child(c)
	var side := right.cross(Vector3.UP).normalized()
	c.global_position = p + side * 4.5 + right * 1.5 + Vector3(0, 1.4, 0)
	c.look_at(p + Vector3(0, 0.5, 0), Vector3.UP)
	c.make_current()
	var n := 0
	var log := ""
	for f in 300:
		if f == 60: z._target = w.player.position; z._wake()
		z._process(1.0 / 60.0)
		await process_frame
		if f % 12 == 0:
			log += "%.1f:%s/%s " % [f / 60.0, z.clip, Zombie.State.keys()[z.state]]
			root.get_texture().get_image().save_png("res://shots/infected_wake/%02d.png" % n); n += 1
	print("INFWAKE ", log)
	quit(0)
