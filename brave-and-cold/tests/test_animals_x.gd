extends SceneTree
## X pass: lofted animal models v2 (wolf / deer / bear) keep their part names, legs come in two pieces that bend
## in the gait and straighten at rest, the fur material is on every part, bear claws ride the paw.
var checks := 0
var failures := 0
var w: Node3D
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func frames(n: int) -> void:
	for i in n: await process_frame

func run() -> void:
	create_timer(240).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}; seed(20261028)
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null and w.world_events != null: break
	w.out_path = ""; w.player.god = true
	var pp: Vector3 = w.player.global_position + Vector3(60, 0, 60)
	pp.y = w._ground(pp.x, pp.z).y
	var animals := {"wolf": w._add_wolf(pp, 981, false), "bear": w._add_wolf(pp + Vector3(6, 0, 0), 982, true), "deer": w._add_deer(pp + Vector3(-6, 0, 0), 983)}
	# R7: the wolf is one skinned mesh on a 30-bone skeleton with authored clips
	var wf: Wolf = animals["wolf"]
	wf.set_process(false)
	check(wf.rigged and wf.skel != null and wf.skel.get_bone_count() == 30, "wolf: skinned on a 30-bone skeleton")
	var clips_ok := wf.anim != null
	for c in ["idle", "sniff", "walk", "stalk", "trot", "gallop", "growl", "bark", "howl", "lunge", "feed", "hit", "death"]:
		clips_ok = clips_ok and wf.anim.has_animation(c)
	check(clips_ok, "wolf: all 13 clips imported")
	# clips are authored in 30 fps frames; a 24 fps export made every clip 25 % slow (paws slid at 20 % body speed)
	check(clips_ok and absf(wf.anim.get_animation("walk").length - 24.0 / 30.0) < 0.01 and absf(wf.anim.get_animation("gallop").length - 12.0 / 30.0) < 0.01,
		"wolf: clips run at the authored 30 fps (walk %.3f s)" % (wf.anim.get_animation("walk").length if clips_ok else -1.0))
	check(wf.anim.get_animation("gallop").loop_mode == Animation.LOOP_LINEAR and wf.anim.get_animation("death").loop_mode == Animation.LOOP_NONE, "wolf: gaits loop, death does not")
	var wfur := true
	for mi: MeshInstance3D in wf.find_children("*", "MeshInstance3D", true, false):
		var sm := mi.material_override as ShaderMaterial
		wfur = wfur and sm != null and sm.shader.resource_path.ends_with("animal_fur.gdshader") and float(sm.get_shader_parameter("use_tex")) > 0.5 and sm.get_shader_parameter("albedo_tex") != null
	check(wfur, "wolf: fur shader with the painted diffuse")
	var picks := {}
	for sp: float in [0.0, 1.0, 3.0, 8.0]:
		wf.speed_now = sp
		wf._animate(1.0 / 60.0)
		picks[sp] = wf.clip
	check(picks[0.0] == "idle" and picks[1.0] == "walk" and picks[3.0] == "trot" and picks[8.0] == "gallop", "wolf: speed picks idle / walk / trot / gallop %s" % str(picks))
	var paw := wf.skel.find_bone("fpaw.L")
	var lo := 1e9
	var hi := -1e9
	for i in 30:
		wf.anim.advance(1.0 / 30.0)
		var y := (wf.skel.global_transform * wf.skel.get_bone_global_pose(paw)).origin.y - wf.global_position.y - Wolf.FOOT_LIFT
		lo = minf(lo, y); hi = maxf(hi, y)
	check(hi - lo > 0.06 and lo < 0.08, "wolf: galloping lifts the fore paw and puts it back down (%.2f..%.2f m)" % [lo, hi])
	var zones := HitZones.spheres(wf)
	var leg_n := 0
	var head_n := 0
	for z: Dictionary in zones:
		if z["zone"] == "legs": leg_n += 1
		if z["zone"] == "head": head_n += 1
	check(leg_n == 8 and head_n == 1, "wolf: leg and head hit zones ride the bones (%d legs, %d head)" % [leg_n, head_n])
	wf.speed_now = 7.0
	wf._last_yaw = wf.rotation.y
	for i in 30:
		wf.rotation.y += 0.03   # turning left at a run
		wf._animate(1.0 / 60.0)
	check(wf.lean > 0.08 and wf._model_root.rotation.z > 0.08, "wolf: leans into a left turn at a run (%.2f rad)" % wf.lean)
	check(absf(wf.slope_pitch) < 0.4 and not is_nan(wf.slope_pitch), "wolf: body pitch follows the ground (%.2f rad)" % wf.slope_pitch)
	wf.speed_now = 0.0
	for i in 20:   # standing, turning fast: it steps round (walk), it does not slide round in the idle pose
		wf.rotation.y += 0.04
		wf._animate(1.0 / 60.0)
	check(wf.clip == "turn_l", "wolf: turning left on the spot pivots with the left-turn steps (%s, %.2f rad/s)" % [wf.clip, wf.turn_rate])
	check(absf(wf.anim.speed_scale - clampf(absf(wf.turn_rate) / wf.turn_w, 0.6, 3.0)) < 0.01 and wf.anim.speed_scale > 1.0,
		"wolf: turn steps play at yaw rate / turn_w so the paws hold the snow (x%.2f)" % wf.anim.speed_scale)
	for i in 30:
		wf.rotation.y -= 0.03
		wf._animate(1.0 / 60.0)
	check(wf.clip == "turn_r", "wolf: turning right on the spot uses the right-turn steps (%s, %.2f rad/s)" % [wf.clip, wf.turn_rate])
	check(wf.anim.has_animation("turn_l") and wf.anim.has_animation("turn_r") and not wf.anim.has_animation("turn"),
		"wolf: rig carries both pivot clips (turn_l, turn_r)")
	wf.speed_now = 0.0
	var y0 := wf.rotation.y
	var behind := wf.global_position + Vector3(sin(y0), 0.0, cos(y0)) * 5.0   # straight behind it
	wf._face(behind, 0.1, 8.0)
	var dy := absf(wrapf(wf.rotation.y - y0, -PI, PI))
	check(dy <= wf.turn_w * Wolf.STAND_TURN_X * 0.1 + 0.001 and dy > 0.1,
		"wolf: standing, it swings round no faster than its turn steps carry it (%.2f rad in 0.1 s)" % dy)
	wf.rotation.y = y0
	wf._face(behind, 0.1, 12.0, true)
	check(absf(wrapf(wf.rotation.y - y0, -PI, PI)) <= wf.turn_w * 3.0 * 0.1 + 0.001, "wolf: biting range turn uses the clip's full range only")
	wf.rotation.y = y0
	for i in 40: wf._animate(1.0 / 60.0)
	check(wf.clip == "idle", "wolf: standing still again goes back to idle (%s)" % wf.clip)
	var p0 := wf.global_position
	check(wf.lunge_clear(), "wolf: open snow ahead - the lunge is allowed")
	wf.play_once("lunge")
	for i in 120: wf._animate(1.0 / 60.0)   # (AnimationPlayer runs on its own; _once_t counts down here)
	var moved := (wf.global_position - p0).length()
	check(absf(moved - wf.lunge_d) < 0.02 and wf.clip == "idle", "wolf: the lunge carries it %.2f m forward and ends in idle (no snap-back)" % moved)
	# a building right in front: no leap into the wall
	var cb0: Cabin = w.cabins[0]
	var save_p := wf.global_position
	var save_r := wf.rotation.y
	var face := cb0.to_global(Vector3(0, 0, Cabin.HZ + 0.6))
	face.y = w._ground(face.x, face.z).y
	wf.global_position = face
	var to_c := cb0.global_position - face
	wf.rotation.y = atan2(-to_c.x, -to_c.z)
	check(not wf.lunge_clear(), "wolf: no lunge into a cabin wall 0.6 m ahead")
	wf.global_position = save_p
	wf.rotation.y = save_r
	wf.hit(500.0, wf.global_position + Vector3(0, 0, 5))
	check(wf.dead and wf.clip == "death", "wolf: dies through the death clip")
	animals.erase("wolf")
	# R7: the deer is skinned too
	var dr: Deer = animals["deer"]
	dr.set_process(false)
	check(dr.rigged and dr.skel != null and dr.skel.get_bone_count() == 30, "deer: skinned on a 30-bone skeleton")
	var dclips := dr.anim != null
	for c in ["idle", "turn_l", "turn_r", "graze", "alert", "walk", "trot", "bound", "hit", "death"]:
		dclips = dclips and dr.anim.has_animation(c)
	check(dclips, "deer: all 10 clips imported (incl. turn_l / turn_r)")
	var dpick := {}
	for sp: float in [0.0, 1.0, 3.0, 9.0]:
		dr.speed_now = sp
		dr._animate(1.0 / 60.0)
		dpick[sp] = dr.clip
	check(dpick[1.0] == "walk" and dpick[3.0] == "trot" and dpick[9.0] == "bound" and (dpick[0.0] == "graze" or dpick[0.0] == "idle"), "deer: speed picks graze / walk / trot / bound %s" % str(dpick))
	dr.speed_now = 0.0
	dr.state = Deer.State.ALERT
	dr._animate(1.0 / 60.0)
	check(dr.clip == "alert", "deer: alarmed it freezes head-high (alert clip)")
	dr.state = Deer.State.GRAZE
	var dz := HitZones.spheres(dr)
	var dl := 0
	var dh := 0
	for z: Dictionary in dz:
		if z["zone"] == "legs": dl += 1
		if z["zone"] == "head": dh += 1
	check(dl == 8 and dh == 1, "deer: leg and head hit zones ride the bones (%d legs, %d head)" % [dl, dh])
	dr.hit(500.0, dr.global_position + Vector3(0, 0, 5))
	check(dr.state == Deer.State.DEAD and dr.clip == "death", "deer: dies through the death clip")
	var stags := 0
	var antlered := 0
	for i in 20:
		var d2: Deer = w._add_deer(pp + Vector3(-12 - i, 0, 8), 7000 + i)
		d2.set_process(false)
		if d2.is_stag: stags += 1
		if d2.find_children("*", "MeshInstance3D", true, false).size() > 0 and d2.is_stag == d2.MODEL.ends_with("deer_rig.glb"): antlered += 1
		d2.queue_free()
	check(stags >= 3 and stags <= 14 and antlered == 20, "deer: herd mixes stags and does (%d stags of 20), each on its own model" % stags)
	animals.erase("deer")
	# R7: the bear is skinned too
	var br: Wolf = animals["bear"]
	br.set_process(false)
	check(br.rigged and br.skel != null and br.skel.get_bone_count() == 30, "bear: skinned on a 30-bone skeleton")
	var bclips := br.anim != null
	for c in ["idle", "turn_l", "turn_r", "sniff", "walk", "trot", "gallop", "growl", "lunge", "stand", "roar", "feed", "hit", "death"]:
		bclips = bclips and br.anim.has_animation(c)
	check(bclips, "bear: all 14 clips imported (incl. turn_l / turn_r)")
	var bpick := {}
	for sp: float in [0.0, 1.0, 3.0, 6.0]:
		br.speed_now = sp
		br._animate(1.0 / 60.0)
		bpick[sp] = br.clip
	check(bpick[0.0] == "idle" and bpick[1.0] == "walk" and bpick[3.0] == "trot" and bpick[6.0] == "gallop", "bear: speed picks idle / walk / trot / gallop %s" % str(bpick))
	br.speed_now = 0.0
	br._set_state(Wolf.State.ALERT)
	br._once_t = 0.0
	br._animate(1.0 / 60.0)
	check(br.clip == "stand" or br.clip == "roar", "bear: noticing you it rears up or roars (%s)" % br.clip)
	var bz := HitZones.spheres(br)
	var bl := 0
	var bh := 0
	for z: Dictionary in bz:
		if z["zone"] == "legs": bl += 1
		if z["zone"] == "head": bh += 1
	check(bl == 8 and bh == 1, "bear: leg and head hit zones ride the bones (%d legs, %d head)" % [bl, bh])
	br.hit(5000.0, br.global_position + Vector3(0, 0, 5))
	check(br.dead and br.clip == "death", "bear: dies through the death clip")
	animals.erase("bear")
	for k: String in animals:
		var a: Node3D = animals[k]
		a.set_process(false)
		var lows: Dictionary = a._lows
		var ok := lows.size() == 4
		for n in lows: ok = ok and lows[n] != null and (lows[n] as Node).get_parent() == a._legs[n]
		check(ok, "%s: four legs, each with a lower leg hung off it" % k)
		var fur := true
		for mi: MeshInstance3D in a.find_children("*", "MeshInstance3D", true, false):
			var sm := mi.material_override as ShaderMaterial
			fur = fur and sm != null and sm.shader.resource_path.ends_with("animal_fur.gdshader")
		check(fur, "%s: every part wears the fur material" % k)
		a.speed_now = 6.0
		var bent := 0.0
		for i in 40:
			a._animate(1.0 / 60.0)
			for n in lows: bent = maxf(bent, absf((lows[n] as Node3D).rotation.x))
		check(bent > 0.3, "%s: running folds the knees (max %.2f rad)" % [k, bent])
		a.speed_now = 0.0
		a._animate(1.0 / 60.0)
		var rest := 0.0
		for n in ["fl", "fr"]: rest = maxf(rest, absf((lows[n] as Node3D).rotation.x))
		check(rest < 0.05, "%s: standing, the forelegs are straight (%.2f)" % [k, rest])
	print("ANIMALS_X_TEST checks=", checks, " failures=", failures); quit(1 if failures else 0)
