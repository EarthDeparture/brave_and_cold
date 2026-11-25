extends SceneTree
## W25 NPC roster gate: every NPC in assets/resident_presence/manifest.json (built by tools/blender/npc) is checked on
## the same universal contract, so a new NPC definition cannot ship broken:
##   45-bone rig, the eight logical joints bound to skin bones, a Blink morph, Eyes, Boots soles (gait contact),
##   Hands (finger frames) unless the NPC wears mitts, <= 40k tris and <= 10 surfaces, exact rest bind, and no edge
##   stretched >= 2.5x in the attack reach, a walking stride or any death collapse (standing / walking / crawler).
var failures := 0
var checks := 0
const PROBE := preload("res://tests/skin_mesh_probe.gd")
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1

func stretch_of(meshes: Array, rest: Array, sk: Skeleton3D) -> Array:
	var worst := 1.0; var where := ""; var cursor := 0
	for mesh: MeshInstance3D in meshes:
		for surface in mesh.mesh.get_surface_count():
			var actual := PROBE.vertices(mesh, surface, sk); var original: PackedVector3Array = rest[cursor]; cursor += 1
			var ids: PackedInt32Array = mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_INDEX]
			for i in range(0, ids.size(), 3):
				for e in 3:
					var a := ids[i + e]; var b := ids[i + (e + 1) % 3]; var l := original[a].distance_to(original[b])
					if l > .001:
						var r := actual[a].distance_to(actual[b]) / l
						if r > worst: worst = r; where = String(mesh.name) + " " + str(original[a])
	return [worst, where]

func run() -> void:
	create_timer(500).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	var man: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/resident_presence/manifest.json"))
	var ids: Array = []
	for e: Dictionary in man.get("exports", []): ids.append(e)
	check(ids.size() >= 3, "the roster lists its NPCs (%d)" % ids.size())
	var seeds := {}
	for entry: Dictionary in ids:
		var rt := NpcRoster.entry(String(entry["id"]))
		seeds[int(rt.seed)] = true
		check(NpcRoster.ids().has(entry["id"]) and ResourceLoader.exists(String(rt.model)), "%s: runtime entry and its model (%s)" % [entry["id"], rt.model])
	check(seeds.size() == ids.size(), "every NPC has its own RNG seed")
	for entry: Dictionary in ids:
		var id: String = entry["id"]
		var z := Zombie.new(); root.add_child(z)
		z._model = (load("res://assets/resident_presence/" + id + ".glb") as PackedScene).instantiate(); z.add_child(z._model)
		for c: Node in z._model.find_children("*", "Skeleton3D", true, false): z._skin = c as Skeleton3D; break
		var sk: Skeleton3D = z._skin
		check(sk != null and sk.get_bone_count() == 45, "%s: the 45-bone base rig" % id)
		if sk == null: continue
		for side: String in ["l", "r"]:
			for pair: Array in [["zombie_arm_", z._arms], ["zombie_leg_", z._legs], ["zombie_knee_", z._knees], ["zombie_elbow_", z._elbows]]:
				var d := z._model.find_child(pair[0] + side, true, false) as Node3D
				pair[1].append(d)
				if d != null and sk.find_bone("skin_" + String(d.name)) >= 0: z._skin_drivers[sk.find_bone("skin_" + String(d.name))] = d
		check(z._skin_drivers.size() == 8, "%s: all eight logical joints drive skin bones" % id)
		var meshes: Array = []; var rest: Array = []; var tris := 0; var surfaces := 0; var bind_err := 0.0
		var names := {}; var blink := false; var soles := 0
		for m: MeshInstance3D in z._model.find_children("*", "MeshInstance3D", true, false):
			names[String(m.name)] = true
			if m.find_blend_shape_by_name("Blink") >= 0: blink = true
			surfaces += m.mesh.get_surface_count()
			if m.skin == null: continue
			meshes.append(m)
			for s in m.mesh.get_surface_count():
				var arr := m.mesh.surface_get_arrays(s)
				tris += (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
				var act := PROBE.vertices(m, s, sk); var orig: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				for i in orig.size(): bind_err = maxf(bind_err, act[i].distance_to(orig[i]))
				if String(m.name) == "Boots":
					for v: Vector3 in orig: if v.y < .013: soles += 1
				rest.append(act)
		check(blink and names.has("Eyes") and names.has("Head"), "%s: head with its Blink morph and eyes" % id)
		check(soles > 20, "%s: boot soles for the gait (%d vertices)" % [id, soles])
		check(names.has("Hands") or bool(entry.get("mitts", false)), "%s: hands for the finger frames (or mitts)" % id)
		check(tris <= 40000 and surfaces <= 10, "%s: budget %d tris, %d surfaces" % [id, tris, surfaces])
		check(bind_err < .0001, "%s: exact rest bind (%.6f m)" % [id, bind_err])
		z._bind_skin_drivers(); z._prepare_contact_samples()
		z.activate(Vector3.ZERO, 78); z.set_process(false)
		z.state = Zombie.State.CHASE; z.speed_now = 1.4; z._attack_windup = .1; z._animate(.1)
		var r := stretch_of(meshes, rest, sk)
		check(r[0] < 2.5, "%s: attack reach without spikes (%.2f %s)" % [id, r[0], r[1]])
		for variant: String in ["standing", "walking", "crawler"]:
			z.activate(Vector3.ZERO, 79); z.set_process(false)
			if variant == "walking": z.state = Zombie.State.CHASE; z.speed_now = 1.4; z._gait_speed = 1.4; z._animate(.2)
			if variant == "crawler": z._make_crawler()
			z.hit(999, Vector3.ZERO); z._die()
			var worst := [1.0, ""]
			for t: float in [0.0, .35, .75, 1.0]:
				z._death_pose(t)
				var q := stretch_of(meshes, rest, sk)
				if q[0] > worst[0]: worst = q
			check(worst[0] < 2.5, "%s: %s death collapse without spikes (%.2f %s)" % [id, variant, worst[0], worst[1]])
		z.queue_free()
		await process_frame
	print("NPC_ROSTER_TEST checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)
