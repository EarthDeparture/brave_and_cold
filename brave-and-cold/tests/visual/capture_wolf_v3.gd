extends SceneTree
## R7 skinned-animal review (wolf v3 / deer v3): side / 3-4 front / head close / foot close by day, held clip poses,
## and the 3-4 view at dusk, night, overcast and in a blizzard. AI paused.
## -> res://shots/wolf3/ (or shots/deer3/ with kind=deer)   args: only=<id,id>  kind=wolf|deer
var w: Node3D
var only: Array = []
var kind := "wolf"
var out_dir := "res://shots/wolf3/"
func _initialize() -> void: call_deferred("run")
func frames(n: int) -> void:
	for i in n: await process_frame
func shot(c: Camera3D, id: String) -> void:
	if not only.is_empty() and not only.has(id): return
	c.make_current()
	await frames(20)
	c.make_current()
	await frames(5)
	root.get_texture().get_image().save_png(out_dir + id + ".png"); print("WOLF3_CAPTURE ", id)
func hold(a: Node3D, clip: String, t: float) -> void:
	var ap: AnimationPlayer = a.get("anim")
	ap.play(clip, 0.0)
	ap.seek(t, true)
	ap.pause()
func look(c: Camera3D, from: Vector3, at: Vector3) -> void:
	c.global_position = from; c.look_at(at, Vector3.UP)
func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="): only = a.substr(5).split(",")
		if a.begins_with("kind="): kind = a.substr(5)
	if kind == "doe" or kind == "stag":
		Deer.force_variant = kind
		out_dir = "res://shots/deer3_" + kind + "/"
		kind = "deer"
	elif kind == "deer": out_dir = "res://shots/deer3/"
	elif kind == "bear": out_dir = "res://shots/bear3/"
	root.size = Vector2i(1600, 900); SaveGame.pending = {}; seed(20261031)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and bool(w.get("built")): break
	w.out_path = ""; w.player.god = true; w.clock.hour = 11.0
	w.weather.set_state(0, true); w.weather.locked = true
	w.hud.visible = false; w.rifle_up = false
	var cb: Cabin = w.cabins[1]
	var p := cb.to_global(Vector3(0, 0, Cabin.HZ + 16.0))
	p.y = w._ground(p.x, p.z).y
	w.player.place(p.x + 30.0, p.z + 30.0)
	var an: Node3D = w._add_deer(p, 970) if kind == "deer" else w._add_wolf(p, 972 if kind == "bear" else 971, kind == "bear")
	an.set_process(false); an.global_position = p; an.rotation.y = cb.rotation.y + PI * 0.5
	var k := 1.6 if kind == "deer" else (1.7 if kind == "bear" else 1.0)          # size of the animal vs the wolf
	var c := Camera3D.new(); c.fov = 32; root.add_child(c)
	var fwd := -an.global_basis.z
	var side := an.global_basis.x
	var mid := p + Vector3(0, 0.55 * k, 0)
	hold(an, "idle", 0.4)
	look(c, p + side * 4.2 * k + Vector3(0, 0.6 * k, 0), mid); await shot(c, "day_side")
	look(c, p + (fwd * 0.8 + side * 0.6).normalized() * 4.2 * k + Vector3(0, 0.75 * k, 0), mid); await shot(c, "day_34")
	var head := p + fwd * 0.62 + Vector3(0, 0.82, 0)
	if kind == "deer": head = p + fwd * 0.88 + Vector3(0, 1.42, 0)
	if kind == "bear": head = p + fwd * 0.9 + Vector3(0, 0.88, 0)
	look(c, head + (fwd * 0.7 + side * 0.7).normalized() * 1.3 + Vector3(0, 0.1, 0), head); await shot(c, "head_close")
	var paw := p + fwd * (0.25 if kind == "wolf" else (0.45 if kind == "bear" else 0.47)) + side * (0.19 if kind == "bear" else 0.1) + Vector3(0, 0.08, 0)
	look(c, paw + (fwd * 0.6 + side * 0.8).normalized() * 1.0 + Vector3(0, 0.12, 0), paw); await shot(c, "paw_close")
	if only.has("paw_raised"):   # debug A/B: lift 8 cm - does a pale band move with the feet or stay at the ground?
		an.global_position = p + Vector3(0, 0.08, 0)
		await shot(c, "paw_raised")
		an.global_position = p
	var clips := [["gallop", 0.13], ["lunge", 0.4], ["growl", 0.3], ["death", 1.33]]
	if kind == "deer": clips = [["bound", 0.2], ["graze", 1.0], ["alert", 0.5], ["death", 1.5]]
	if kind == "bear": clips = [["gallop", 0.15], ["stand", 1.4], ["roar", 0.9], ["death", 1.66]]
	for cl in clips:
		hold(an, cl[0], cl[1])
		look(c, p + side * 4.6 * k + Vector3(0, 0.6 * k, 0), mid); await shot(c, "clip_" + cl[0])
	hold(an, "idle", 0.4)
	for lt in [["dusk", 18.4, 0], ["night", 22.5, 0], ["overcast", 13.0, 1], ["blizzard", 12.0, 4]]:
		w.clock.hour = lt[1]; w.weather.set_state(lt[2], true)
		await frames(30)
		look(c, p + (fwd * 0.8 + side * 0.6).normalized() * 5.0 * k + Vector3(0, 0.8 * k, 0), mid); await shot(c, "light_" + lt[0])
	quit(0)
