extends SceneTree
## R7 wolf v3 review: the skinned wolf against the TLD refs - side / 3-4 front / head close / paw close by day, held
## clip poses (gallop, lunge, growl, death), and the same 3-4 view at dusk, night, overcast and in a blizzard.
## AI paused. -> res://shots/wolf3/   (only=<id,id> to limit)
var w: Node3D
var only: Array = []
func _initialize() -> void: call_deferred("run")
func frames(n: int) -> void:
	for i in n: await process_frame
func shot(c: Camera3D, id: String) -> void:
	if not only.is_empty() and not only.has(id): return
	c.make_current()
	await frames(20)
	c.make_current()
	await frames(5)
	root.get_texture().get_image().save_png("res://shots/wolf3/" + id + ".png"); print("WOLF3_CAPTURE ", id)
func hold(wf: Wolf, clip: String, t: float) -> void:
	wf.anim.play(clip, 0.0)
	wf.anim.seek(t, true)
	wf.anim.pause()
func look(c: Camera3D, from: Vector3, at: Vector3) -> void:
	c.global_position = from; c.look_at(at, Vector3.UP)
func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="): only = a.substr(5).split(",")
	root.size = Vector2i(1600, 900); SaveGame.pending = {}; seed(20261031)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/wolf3"))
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
	var wf: Wolf = w._add_wolf(p, 971, false)
	wf.set_process(false); wf.global_position = p; wf.rotation.y = cb.rotation.y + PI * 0.5
	var c := Camera3D.new(); c.fov = 32; root.add_child(c)
	var fwd := -wf.global_basis.z
	var side := wf.global_basis.x
	var mid := p + Vector3(0, 0.55, 0)
	hold(wf, "idle", 0.4)
	look(c, p + side * 4.2 + Vector3(0, 0.6, 0), mid); await shot(c, "day_side")
	look(c, p + (fwd * 0.8 + side * 0.6).normalized() * 4.2 + Vector3(0, 0.75, 0), mid); await shot(c, "day_34")
	var head := p + fwd * 0.62 + Vector3(0, 0.82, 0)
	look(c, head + (fwd * 0.7 + side * 0.7).normalized() * 1.3 + Vector3(0, 0.1, 0), head); await shot(c, "head_close")
	var paw := p + fwd * 0.25 + side * 0.1 + Vector3(0, 0.08, 0)
	look(c, paw + (fwd * 0.6 + side * 0.8).normalized() * 1.0 + Vector3(0, 0.12, 0), paw); await shot(c, "paw_close")
	if w.ground_drift != null:   # A/B: is the pale 'sock' the wind-blown ground snow over the feet?
		w.ground_drift.visible = false
		await shot(c, "paw_close_nodrift")
		w.ground_drift.visible = true
	if only.has("paw_dark"):   # debug A/B: albedo to zero - does the pale band remain (lighting) or go (texture)?
		for mi: MeshInstance3D in wf.find_children("*", "MeshInstance3D", true, false):
			(mi.material_override as ShaderMaterial).set_shader_parameter("tex_gain", 0.0)
		await shot(c, "paw_dark")
		for mi: MeshInstance3D in wf.find_children("*", "MeshInstance3D", true, false):
			(mi.material_override as ShaderMaterial).set_shader_parameter("tex_gain", Wolf.TEX_GAIN)
	if only.has("paw_raised"):   # debug A/B: lift the wolf 8 cm - does the band move with the paws or stay at the ground?
		wf.global_position = p + Vector3(0, 0.08, 0)
		await shot(c, "paw_raised")
		wf.global_position = p
	for cl in [["gallop", 0.13], ["lunge", 0.4], ["growl", 0.3], ["death", 1.33]]:
		hold(wf, cl[0], cl[1])
		look(c, p + side * 4.6 + Vector3(0, 0.6, 0), mid); await shot(c, "clip_" + cl[0])
	hold(wf, "idle", 0.4)
	for lt in [["dusk", 18.4, 0], ["night", 22.5, 0], ["overcast", 13.0, 1], ["blizzard", 12.0, 4]]:
		w.clock.hour = lt[1]; w.weather.set_state(lt[2], true)
		await frames(30)
		look(c, p + (fwd * 0.8 + side * 0.6).normalized() * 5.0 + Vector3(0, 0.8, 0), mid); await shot(c, "light_" + lt[0])
	quit(0)
