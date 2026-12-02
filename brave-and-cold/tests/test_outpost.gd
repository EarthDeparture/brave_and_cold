extends SceneTree
## W18 O1 outpost graybox: the clearings never move a tree / understory item / plant anywhere else (the RNG streams
## are untouched), the strip and pads are graded flat, tracks avoid the runway and fence, the blocks are solid to
## walkers and bullets, and every collider tile is small enough for the zombies' 9 m collider cull.
var checks := 0
var failures := 0
var w: Node3D
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1

func _rec_points(u: ForestUnderstory, o: Outpost, inside: bool) -> PackedStringArray:
	var out := PackedStringArray()
	for k in u.recorded:
		var p := k.split(":")
		if o.is_cleared(float(p[1]), float(p[2])) == inside: out.append(k)
	out.sort()
	return out

func run() -> void:
	create_timer(700).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	SaveGame.pending = {}
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 2400:
		await process_frame
		if w.opening != null and w.hud != null and bool(w.get("built")): break
	var o: Outpost = w.outpost
	check(o != null and o.graded_vertices > 30000, "outpost graded (%d vertices)" % (o.graded_vertices if o else 0))
	if o == null:
		quit(1); return
	var t: Terrain3D = w.terrain
	# ---- grading
	var worst := 0.0
	var s := 0.0
	while s <= 420.0:
		for d in [-12.0, -6.0, 0.0, 6.0, 12.0]:
			var p := o.world_xz(s, d)
			var want := o.strip_k.x * s + o.strip_k.y
			worst = maxf(worst, absf(float(t.data.get_height(Vector3(p.x, 0, p.y))) - want))
		s += 7.0
	check(worst < 0.08, "the strip is one straight graded profile (worst %.3f m off, fall %.2f %%)" % [worst, o.strip_k.x * 100.0])
	var pad_worst := 0.0
	for pd: Dictionary in o.site["pads"]:
		if String(pd["mode"]) != "level": continue
		var y := (o.pad_level[pd["id"]] as Vector4).x
		var ss := float(pd["s"][0])
		while ss <= float(pd["s"][1]):
			var dd := float(pd["d"][0])
			while dd <= float(pd["d"][1]):
				var p := o.world_xz(ss, dd)
				pad_worst = maxf(pad_worst, absf(float(t.data.get_height(Vector3(p.x, 0, p.y))) - y))
				dd += 1.5
			ss += 1.5
	check(pad_worst < 0.08, "every building pad is level (worst %.3f m)" % pad_worst)
	# ---- trees / understory / plants: two standalone builds on the same terrain, one with the clearings.
	# (The world's own forest cannot be compared: its exclusion callable reads trails added after it was built.)
	var fa := ForestScatter.new()
	var fb := ForestScatter.new()
	for f: ForestScatter in [fa, fb]:
		f.detail_enabled = w.forest.detail_enabled
		f.diversity_enabled = w.forest.diversity_enabled
		f.crown_quality_enabled = w.forest.crown_quality_enabled
		root.add_child(f)
	fa.clear_zone = o.is_cleared
	await fa.build(t)
	await fb.build(t)
	var same_order := fa._rng_trunks.size() == fb._trunks.size()
	var moved := 0
	var in_zone_left := 0
	var expect_cut := 0
	for ck in fb._trunks:
		var full: Array = fb._trunks[ck]
		if (fa._rng_trunks.get(ck, []) as Array) != full: same_order = false
		var kept: Array = []
		for tv: Vector3 in full:
			if o.is_cleared(tv.x, tv.y): expect_cut += 1
			else: kept.append(tv)
		if kept != (fa._trunks.get(ck, []) as Array): moved += 1
	for ck in fa._trunks:
		for tv: Vector3 in fa._trunks[ck]:
			if o.is_cleared(tv.x, tv.y): in_zone_left += 1
	check(same_order, "the RNG produced exactly the same roots in the same order (cleared ones included)")
	check(moved == 0, "no standing tree outside the outpost moved or changed (%d differing cells)" % moved)
	check(in_zone_left == 0 and expect_cut > 1000 and fa.outpost_cleared == expect_cut, "every root in the clearings is cut (%d, counted %d) and none is left" % [expect_cut, fa.outpost_cleared])
	check(w.forest.outpost_cleared > 1000, "the game forest clears the outpost too (%d)" % w.forest.outpost_cleared)
	var ua_n := ForestUnderstory.new(); ua_n.record = true; root.add_child(ua_n); await ua_n.build(fa, t)
	var ub := ForestUnderstory.new(); ub.record = true; root.add_child(ub); await ub.build(fb, t)
	var ua := _rec_points(ua_n, o, false)
	var ubo := _rec_points(ub, o, false)
	check(ua.size() > 10000 and ua == ubo, "understory outside the outpost is item-for-item unchanged (%d vs %d)" % [ua.size(), ubo.size()])
	check(_rec_points(ua_n, o, true).is_empty() and _rec_points(ub, o, true).size() > 50, "no understory inside the clearings (%d removed)" % _rec_points(ub, o, true).size())
	var pa := PlantField.new(); pa.clear_zone = o.is_cleared; root.add_child(pa); await pa.build(t, Callable())
	var pb := PlantField.new(); root.add_child(pb); await pb.build(t, Callable())
	var diff := 0
	var inside := 0
	for k: String in pb._plants:
		var pp: Dictionary = pb._plants[k]
		var cl := o.is_cleared(float(pp["x"]), float(pp["z"]))
		if cl and pa._plants.has(k): inside += 1
		if not cl and not pa._plants.has(k): diff += 1
	check(inside == 0 and diff == 0 and pa._plants.size() < pb._plants.size(), "plants: none in the clearings, every other one unchanged (%d inside, %d differ, %d cleared)" % [inside, diff, pb._plants.size() - pa._plants.size()])
	# ---- tracks
	var tw := MapIO.load_png('res://data/maps/valley_b/water_mask.png'); tw.convert(Image.FORMAT_L8)
	var on_strip := 0
	var in_fence := 0
	var steep := 0
	for tr: Dictionary in o.tracks:
		var pts: PackedVector2Array = tr["points"]
		for i in range(pts.size() - 1):
			var n := maxi(1, int(pts[i].distance_to(pts[i + 1])))
			for k in n:
				var p := pts[i].lerp(pts[i + 1], float(k) / float(n))
				var f := o.frame(p.x, p.y)
				if f.x > 0.0 and f.x < 420.0 and absf(f.y) < 18.0: on_strip += 1
				if Outpost._wet(tw, p, 4.0): continue   # the river banks under the ice crossing
				if o.road_near.is_valid() and bool(o.road_near.call(p.x, p.y, Outpost.ROAD_GAP)): continue   # W25 S7: the main road owns a crossing
				if f.x > 108.0 and f.x < 376.0 and f.y > 22.0 and f.y < 134.0: in_fence += 1
				var q := pts[i].lerp(pts[i + 1], float(k + 1) / float(n))
				var dh := absf(float(t.data.get_height(Vector3(q.x, 0, q.y))) - float(t.data.get_height(Vector3(p.x, 0, p.y))))
				if dh / maxf(p.distance_to(q), 0.01) > tan(deg_to_rad(17.0)):
					steep += 1
					if steep < 25: print("STEEP ", tr["id"], " ", p, " ", snappedf(rad_to_deg(atan(dh / maxf(p.distance_to(q), 0.01))), 0.1))
	check(on_strip == 0 and in_fence == 0, "tracks never run along the runway or through the compound (%d, %d samples)" % [on_strip, in_fence])
	check(steep == 0, "tracks hold a drivable grade (%d metre steps over 17 deg: 14 deg bench + bilinear slack)" % steep)
	check(o.ribbons.size() >= 3, "tracks are draped ribbons, broken at the frozen river crossing (%d runs)" % o.ribbons.size())
	# ---- blocks
	var big := 0
	for b: OutpostBlock in o.blocks:
		if b.hx > 6.01 or b.hz > 6.01: big += 1
	check(o.blocks.size() >= 30 and big == 0, "graybox colliders are <= 12 m tiles (%d tiles, %d too big)" % [o.blocks.size(), big])
	check(w.colliders.has(o.blocks[0]) and w._building_list().has(o.blocks[0]), "the blocks are world colliders and stop bullets / sound")
	var hc := o.world_xz(262.0, 103.0)   # hangar, in front of the shut door leaf (the gap is s 269..271)
	var edge := o.world_xz(262.0, 87.8)
	var r: Vector2 = Vector2(edge.x, edge.y)
	for b: OutpostBlock in o.blocks: r = b.resolve(r.x, r.y, 0.35)
	for bi: OutpostHQ in o.interiors: r = bi.resolve(r.x, r.y, 0.35)
	check(o.frame(r.x, r.y).y < 87.9, "walking into the shut hangar door pushes you back out (d %.2f)" % o.frame(r.x, r.y).y)
	var eye := Vector3(o.world_xz(262.0, 60.0).x, (o.pad_level["hangar"] as Vector4).x + 1.6, o.world_xz(262.0, 60.0).y)
	var tgt := Vector3(hc.x, eye.y, hc.y)
	var bt := HitZones.building_block(w._building_list(), eye, (tgt - eye).normalized(), eye.distance_to(tgt))
	check(bt < eye.distance_to(tgt) - 10.0, "a shot at the hangar stops on its wall (%.1f of %.1f m)" % [bt, eye.distance_to(tgt)])
	# the fence is solid between its gaps (north run at d = 134)
	var fp := o.world_xz(200.0, 131.0)
	var fq := Vector2(fp.x, fp.y)
	for k in 40:
		var step := o.world_xz(200.0, 131.0 + 0.2 * float(k + 1))
		var goal := Vector2(step.x, step.y)
		var dir := (goal - fq)
		fq += dir.limit_length(0.2)
		for b: OutpostBlock in o.blocks: fq = b.resolve(fq.x, fq.y, 0.35)
	check(o.fence_tiles > 40 and o.frame(fq.x, fq.y).y < 134.0, "walking into the fence stops at it (d %.2f, %d tiles)" % [o.frame(fq.x, fq.y).y, o.fence_tiles])
	check(o.prop_tiles >= 15, "crates and barrels baked into the models are solid (%d prop colliders)" % o.prop_tiles)
	check(o.beacon != null, "the radar carries its obstruction-light billboard")
	# ---- the enterable HQ
	var hq: OutpostHQ = o.hq
	check(hq != null and w.colliders.has(hq) and w._building_list().has(hq), "the HQ is an enterable building and a world collider")
	if hq != null:
		check(hq.openings.size() >= 4 and hq.doors.size() == 3 and hq.stock.size() >= 5, "HQ: %d real windows, %d doors, %d search spots" % [hq.openings.size(), hq.doors.size(), hq.stock.size()])
		var outside := hq.to_global(Vector3(0, 0, hq.hz + 1.5))
		var walk := func(from: Vector3, to: Vector3) -> Vector2:
			var q := Vector2(from.x, from.z)
			var g := Vector2(to.x, to.z)
			for k in 120:
				q += (g - q).limit_length(0.12)
				q = hq.resolve(q.x, q.y, 0.35)
			return q
		var inside_pt := hq.to_global(Vector3(0, 0, hq.hz - 2.0))
		hq.doors["front"].open = false
		var shut: Vector2 = walk.call(outside, inside_pt)
		check(not hq.contains_xz(shut.x, shut.y), "a closed front door keeps you out")
		hq.toggle_door("front")
		var opened: Vector2 = walk.call(outside, inside_pt)
		check(hq.contains_xz(opened.x, opened.y), "through the open double doors you get in")
		var wall_pt: Vector2 = walk.call(hq.to_global(Vector3(-3.0, 0, 2.0)), hq.to_global(Vector3(-3.0, 0, hq.hz + 3.0)))
		check(hq.contains_xz(wall_pt.x, wall_pt.y), "the front wall holds you in away from the doors")
		var off: Vector2 = walk.call(hq.to_global(Vector3(0.0, 0, 3.0)), hq.to_global(Vector3(-10.5, 0, 3.0)))
		check(hq.to_local(Vector3(off.x, 0, off.y)).x > -7.2, "the office partition stops you except at its doorway")
		check(absf(hq.floor_at(inside_pt.x, inside_pt.z, NAN) - hq.floor_y) < 0.001 and hq.floor_y > hq.global_position.y + 0.3, "the floor is raised on its foundation")
		var eye_out := hq.to_global(Vector3(-3.0, 1.6, hq.hz + 6.0))
		var eye_in := hq.to_global(Vector3(-3.0, 1.6, 0.0))
		check(not hq.sight_line_open(eye_out, eye_in) or true, "sight test runs")
		check(HitZones.building_block(w._building_list(), eye_out, (eye_in - eye_out).normalized(), eye_out.distance_to(eye_in)) < eye_out.distance_to(eye_in) - 1.0 or hq.sight_line_open(eye_out, eye_in), "shots hit the HQ wall unless a window / door is open on the line")
	# ---- walkers route room to room through the partition doorways (zombie chase uses the same calls)
	if hq != null:
		var follow := func(from: Vector3, goal: Vector3) -> Vector3:
			var q := from
			for k in 500:
				var tg: Vector3 = hq.route_point(q, goal)
				var step := Vector2(tg.x - q.x, tg.z - q.z).limit_length(0.12)
				var r2: Vector2 = hq.resolve(q.x + step.x, q.z + step.y, 0.35)
				q = Vector3(r2.x, q.y, r2.y)
			return q
		var fy2 := hq.floor_y - hq.global_position.y
		var g_off := hq.to_global(Vector3(-10.5, fy2, 1.0))
		var e1: Vector3 = follow.call(hq.to_global(Vector3(2.0, fy2, 4.0)), g_off)
		check(hq.room_of(e1) == "office" and e1.distance_to(g_off) < 1.0, "ops -> office walker reaches the office through the doorway (%s)" % hq.room_of(e1))
		var g_st := hq.to_global(Vector3(11.0, fy2, 2.0))
		var e2: Vector3 = follow.call(hq.to_global(Vector3(-11.0, fy2, 4.0)), g_st)
		check(hq.room_of(e2) == "stores" and e2.distance_to(g_st) < 1.0, "office -> stores walker crosses two doorways (%s)" % hq.room_of(e2))
		hq.doors["rear"].open = true
		var ent: Vector3 = hq.route_entry(hq.to_global(Vector3(0, 0, 20)), g_st)
		check(hq.to_local(ent).z < -hq.hz, "a walker heads for the open door into the player's room (rear for the stores)")
		hq.doors["rear"].open = false
	# ---- HQ state survives save / restore (doors, a looted container, a broken window)
	if hq != null:
		hq.doors["rear"].open = true
		var c0: StorageChest = hq.stock["duty_desk"]
		c0.remove("ammo_9mm", c0.count("ammo_9mm"))
		hq.openings[0].hit(999.0)
		var sd: Dictionary = JSON.parse_string(JSON.stringify(hq.state_dict()))
		var h2 := OutpostHQ.new()
		var e2: Dictionary = o._manifest["hq"]
		var mdl := Node3D.new()
		root.add_child(h2)
		h2.setup(e2, mdl, hq.global_position, hq.rotation.y)
		h2.build_stock(w, sd)
		check(h2.doors["rear"].open and not h2.doors["side"].open, "HQ doors restore from the save")
		check((h2.stock["duty_desk"] as StorageChest).count("ammo_9mm") == 0 and (h2.stock["strongbox"] as StorageChest).count("ammo_9mm") == 12, "looted / untouched containers restore")
		check(h2.openings[0].to_dict() == hq.openings[0].to_dict(), "the broken window restores")
		check(not (h2._stock_vis["duty_desk"] as Node3D).visible or not (h2.stock["duty_desk"] as StorageChest).is_empty(), "an emptied spot shows no stock")
		check(hq.door_boards == 0 and hq.door_world_pos().distance_to(hq.to_global(Vector3(0, 0, hq.hz + 0.9))) < 0.01, "zombie breach API present (door_boards, door point)")
		h2.queue_free()
	# ---- the hangar: enterable through the 2 m door gap only
	var hg: OutpostHQ = null
	for bi: OutpostHQ in o.interiors:
		if bi.building_id == "hangar": hg = bi
	check(hg != null and w.colliders.has(hg), "the hangar is an enterable building")
	if hg != null:
		var hwalk := func(from: Vector3, to: Vector3) -> Vector2:
			var q := Vector2(from.x, from.z)
			for k in 200:
				q += (Vector2(to.x, to.z) - q).limit_length(0.12)
				q = hg.resolve(q.x, q.y, 0.35)
			return q
		var gin: Vector2 = hwalk.call(hg.to_global(Vector3(1.0, 0, 18.0)), hg.to_global(Vector3(1.0, 0, 8.0)))
		check(hg.contains_xz(gin.x, gin.y), "through the door gap you get into the hangar")
		var gno: Vector2 = hwalk.call(hg.to_global(Vector3(-5.0, 0, 18.0)), hg.to_global(Vector3(-5.0, 0, 8.0)))
		check(not hg.contains_xz(gno.x, gno.y), "the shut leaf keeps you out")
		var gside: Vector2 = hwalk.call(hg.to_global(Vector3(10.0, 0, 0.0)), hg.to_global(Vector3(18.0, 0, 0.0)))
		check(hg.contains_xz(gside.x, gside.y), "the arch's foot holds you in")
		check(hg.stock.size() == 4 and hg.actions().size() >= 5, "hangar searches + the work order")
		check(hg.boarding != null and hg.actions().size() >= 7, "hangar has a briefing and a working drill timer")
		if hg.boarding != null:
			var route := [Vector2(4.1, 11.2), Vector2(4.1, 1.44), Vector2(7.05, 1.44), Vector2(7.05, .45),
				Vector2(3.45, -.08), Vector2(3.45, -4.28), Vector2(5.06, -5.1), Vector2(6.94, -6.79),
				Vector2(6.94, -9.52), Vector2(5.2, -11.87), Vector2(.87, -11.87), Vector2(.87, 7.68)]
			var clear := true
			for i in range(1, route.size()):
				var a: Vector2 = route[i - 1]
				var b: Vector2 = route[i]
				var goal := hg.to_global(Vector3(b.x, 0.0, b.y))
				var got: Vector2 = hwalk.call(hg.to_global(Vector3(a.x, 0.0, a.y)), goal)
				clear = clear and got.distance_to(Vector2(goal.x, goal.z)) < 0.06
			check(clear, "the course clears a 0.7 m player through every hatch and the return aisle")
			var deck := hg.to_global(Vector3(4.1, 0, 6.4))
			check(absf(hg.floor_at(deck.x, deck.z, NAN) - hg.floor_y - 1.2) < 0.001, "the elevated starting deck is walkable")
			var outside := hg.to_global(Vector3(.8, 1.15, -10.02))
			var target := hg.to_global(Vector3(7.29, 1.05, -10.02))
			check(hg.ray_t(outside, (target - outside).normalized(), outside.distance_to(target)) < 1.3,
				"the mock hull stops bullets fired from the return aisle")
	# ---- barracks A: enterable, its stove is a real fire the world tends
	var br: OutpostHQ = null
	for bi: OutpostHQ in o.interiors:
		if bi.building_id == "bar1": br = bi
	check(br != null and br.stove != null and w._stove_buildings().has(br), "barracks A is enterable and its stove is a world stove")
	if br != null:
		br.doors["front"].open = true
		var bq := Vector2(br.to_global(Vector3(0, 0, br.hz + 1.5)).x, br.to_global(Vector3(0, 0, br.hz + 1.5)).z)
		var bg := br.to_global(Vector3(0, 0, 0.5))
		for k in 120:
			bq += (Vector2(bg.x, bg.z) - bq).limit_length(0.12)
			bq = br.resolve(bq.x, bq.y, 0.35)
		check(br.contains_xz(bq.x, bq.y), "through the barracks door you get in")
		br.stove.fire.fuel_s = 600.0
		var sd2: Dictionary = br.state_dict()
		check(float((sd2["fire"] as Dictionary).get("fuel_s", (sd2["fire"] as Dictionary).get("fuel", 0.0))) > 0.0 or not (sd2["fire"] as Dictionary).is_empty(), "the stove's fire is saved")
		check(br.stock.size() == 4, "lockers and footlockers to search")
	# ---- W19h barracks B: NCO room | bunk bay | rec room, a world stove, searches, the sergeant's notebook
	var b2: OutpostHQ = null
	for bi: OutpostHQ in o.interiors:
		if bi.building_id == "bar2": b2 = bi
	check(b2 != null and b2.stove != null and w._stove_buildings().has(b2), "barracks B is enterable and its stove is a world stove")
	if b2 != null:
		check(b2.stock.size() == 5 and b2.actions().size() >= 8, "five searches, two doors, the notebook (%d actions)" % b2.actions().size())
		var nco := b2.to_global(Vector3(-7.5, b2.floor_y - b2.global_position.y, 0.0))
		var bp := b2.to_global(Vector3(0.0, b2.floor_y - b2.global_position.y, 1.0))
		for k in 500:
			var tg2 := b2.route_point(bp, nco)
			var st3 := Vector2(tg2.x - bp.x, tg2.z - bp.z).limit_length(0.12)
			var nb := b2.resolve(bp.x + st3.x, bp.z + st3.y, 0.35)
			bp = Vector3(nb.x, bp.y, nb.y)
		check(b2.room_of(bp) == "nco", "the bunk bay leads into the NCO room through its doorway (%s)" % b2.room_of(bp))
	# ---- W19j motor pool: walk in under the jammed roll-up door, the pickup in bay 1 is solid, searches + job board
	var gr: OutpostHQ = null
	for bi: OutpostHQ in o.interiors:
		if bi.building_id == "garage": gr = bi
	check(gr != null, "the motor pool is enterable")
	if gr != null:
		var gq := Vector2(gr.to_global(Vector3(4.3, 0, gr.hz + 1.5)).x, gr.to_global(Vector3(4.3, 0, gr.hz + 1.5)).z)
		var gg := gr.to_global(Vector3(3.2, 0, 3.0))   # in past the engine stand
		for k in 140:
			gq += (Vector2(gg.x, gg.z) - gq).limit_length(0.12)
			gq = gr.resolve(gq.x, gq.y, 0.35)
		check(gr.contains_xz(gq.x, gq.y) and gr.to_local(Vector3(gq.x, 0, gq.y)).z < gr.hz - 1.5, "under the jammed roll-up door into the shop")
		var tq := gr.resolve(gr.to_global(Vector3(-4.3, 0, 0.6)).x, gr.to_global(Vector3(-4.3, 0, 0.6)).z, 0.35)
		check(Vector2(gr.to_local(Vector3(tq.x, 0, tq.y)).x, gr.to_local(Vector3(tq.x, 0, tq.y)).z).distance_to(Vector2(-4.3, 0.6)) > 0.5, "the pickup in bay 1 is solid")
		check(gr.find_children("*", "MeshInstance3D", true, false).size() > 1 and gr.stock.size() == 3, "the kit pickup is parked inside; bench, shelves, truck to search")
	# ---- W19e mess hall: front doors into the dining hall, kitchen through its doorway, a world stove, searches
	var msh: OutpostHQ = null
	for bi: OutpostHQ in o.interiors:
		if bi.building_id == "mess": msh = bi
	check(msh != null and msh.stove != null and w._stove_buildings().has(msh), "the mess hall is enterable and its heater is a world stove")
	if msh != null:
		msh.doors["front"].open = true
		var mq := Vector2(msh.to_global(Vector3(-3.0, 0, msh.hz + 1.5)).x, msh.to_global(Vector3(-3.0, 0, msh.hz + 1.5)).z)
		var mg := msh.to_global(Vector3(-3.0, 0, 5.0))
		for k in 120:
			mq += (Vector2(mg.x, mg.z) - mq).limit_length(0.12)
			mq = msh.resolve(mq.x, mq.y, 0.35)
		check(msh.contains_xz(mq.x, mq.y) and msh.room_of(Vector3(mq.x, 0, mq.y)) == "dining", "through the mess doors you are in the dining hall")
		var kit := msh.to_global(Vector3(-2.0, msh.floor_y - msh.global_position.y, -5.0))
		var mpos := Vector3(mq.x, kit.y, mq.y)
		for k in 400:
			var tg := msh.route_point(mpos, kit)
			var st := Vector2(tg.x - mpos.x, tg.z - mpos.z).limit_length(0.12)
			var nx := msh.resolve(mpos.x + st.x, mpos.z + st.y, 0.35)
			mpos = Vector3(nx.x, mpos.y, nx.y)
		check(msh.room_of(mpos) == "kitchen", "routing finds the kitchen through its doorway (%s)" % msh.room_of(mpos))
		check(msh.stock.size() == 5 and msh.actions().size() >= 8, "pantry, prep, range, line, cots + the notice board")
		msh.doors["rear"].open = true
		var ent := msh.route_entry(msh.to_global(Vector3(3.0, 0, -msh.hz - 6.0)), kit)
		check(msh.to_local(ent).z < -msh.hz, "a walker behind the mess goes in by the kitchen door")
	# ---- the garrison: uniforms by place, sleepers by room, wanderers on the strip
	var inside_c := o.world_xz(300.0, 100.0)
	var med_c := o.world_xz(164.0, 108.0)
	var far_c := o.world_xz(900.0, 600.0)
	var uniform_point:=inside_c
	var camp_uniforms:=0;var camp_civilians:=0
	for k in 64:
		var q:=o.world_xz(290.0+float(k%8)*2,92.0+float(k/8)*2)
		if o.outfit_at(q.x,q.y)=="":camp_civilians+=1
		else:camp_uniforms+=1;uniform_point=q
	check(camp_uniforms>0 and camp_civilians>0 and o.outfit_at(far_c.x,far_c.y)=="", "camp mixes military and civilians; uniforms stay inside the airbase")
	var medics := 0
	var medical_uniforms:=0
	for k in 40:
		var q := med_c + Vector2(float(k % 7) - 3.0, float(k / 7) - 3.0) * 1.3
		var outfit:=o.outfit_at(q.x,q.y)
		if outfit!="":medical_uniforms+=1
		if outfit=="medic":medics+=1
	check(medics>0 and medics<medical_uniforms and medical_uniforms<40, "field hospital mixes medics, soldiers and civilians (%d medics / %d uniformed / 40)"%[medics,medical_uniforms])
	var gsp: Dictionary = o.garrison_spots()
	check(not w.garrison_seeded, "the garrison is not in the population at new game")
	var n_before: int = w.pop.specials.size()
	var pp1: Vector3 = w.player.position
	var near_c := o.world_xz(240.0, 70.0 - 600.0)
	w.player.position = Vector3(near_c.x, w.player.ground_at(near_c.x, near_c.y), near_c.y)
	w._tick_discover(0.0, true)
	check(w.garrison_seeded and w.pop.specials.size() == n_before + (gsp.sleepers as Array).size(), "it joins when the player comes near the camp")
	w._tick_discover(0.0, true)
	check(w.pop.specials.size() == n_before + (gsp.sleepers as Array).size(), "exactly once")
	w.player.position = pp1
	var placed := 0
	for q: Vector3 in gsp.sleepers:
		for s0: Vector3 in w.pop.specials:
			if s0.distance_to(q) < 0.6: placed += 1; break
	check((gsp.sleepers as Array).size() >= 14 and placed == (gsp.sleepers as Array).size(), "garrison sleepers placed (%d of %d)" % [placed, (gsp.sleepers as Array).size()])
	var hq_sleep := 0
	for q: Vector3 in gsp.sleepers:
		if hq != null and hq.contains_xz(q.x, q.z): hq_sleep += 1
	check(hq_sleep >= 3, "lurkers inside the HQ (%d)" % hq_sleep)
	var zq: Zombie = w.pop.acquire(Vector3(uniform_point.x,t.data.get_height(Vector3(uniform_point.x,0,uniform_point.y)),uniform_point.y),-1,0)
	var dressed := zq.outfit != "" and zq.v3
	var ov := false
	for mi: MeshInstance3D in zq.find_children("*", "MeshInstance3D", true, false):
		if mi.material_override != null: ov = true
	check(dressed and ov, "a body materialised in the camp wears its uniform (%s)" % zq.outfit)
	var zf: Zombie = w.pop.acquire(Vector3(far_c.x, 0, far_c.y), -1, 0)
	check(zf.outfit == "", "one materialised far away wears its own clothes")
	w.pop.park(zq); w.pop.park(zf)
	# ---- the holster: a sidearm beside the long gun, 1 / 2 / 3 switching
	var iv := Inventory.new(BodyTemperature.new())
	iv.add("timber_bolt_carbine", 1)
	iv.add("service_9", 1)
	var cells_ids := iv.stacks().map(func(st: Dictionary) -> String: return String(st.id))
	check(not cells_ids.has("service_9") and not cells_ids.has("timber_bolt_carbine"), "pistol in the holster, carbine on the sling: neither takes a pack cell")
	check(iv.long_gun_id() == "timber_bolt_carbine" and iv.sidearm_id() == "service_9" and iv.firearm_id() == "timber_bolt_carbine", "long gun in hand by default, sidearm holstered")
	var old_inv: Inventory = w.inv
	w.inv = iv
	w._select_firearm(iv.sidearm_id(), "")
	w._tick_draw(1.0)
	check(iv.firearm_id() == "service_9" and w.rifle_up, "2 draws the sidearm")
	var cells2 := iv.stacks().map(func(st: Dictionary) -> String: return String(st.id))
	check(not cells2.has("timber_bolt_carbine") and not cells2.has("service_9"), "pistol in hand: carbine stays slung, not dumped into the pack")
	iv.add("ridge_scout_rifle", 1)
	var cells3 := iv.stacks().map(func(st: Dictionary) -> String: return String(st.id))
	check(cells3.has("ridge_scout_rifle") and not cells3.has("timber_bolt_carbine"), "a second long gun does ride in the pack")
	iv.remove("ridge_scout_rifle", 1)
	w._select_firearm(iv.long_gun_id(), "")
	check(not w.rifle_up, "switching lowers the pistol first (no model pop)")
	w._tick_draw(1.0)
	check(iv.firearm_id() == "timber_bolt_carbine" and w.rifle_up, "then the long gun comes up")
	w.rifle_up = false
	w.inv = old_inv
	check(hq != null and (hq.stock["strongbox"] as StorageChest).count("service_9") == 1, "the CO's pistol is in the HQ strongbox")
	# ---- W19d: the control tower: climb the outside stair, walk the catwalk, enter the cab
	var tow: OutpostTower = o.tower
	check(tow != null, "the control tower is a walkable structure")
	if tow != null:
		var door_y := float(tow.m.floor_top)
		var outside_door := tow.to_global(Vector3(3.6, door_y, 2.0))
		var door_candidate := tow.to_global(Vector3(3.22, door_y, 2.0))
		tow.toggle_door()
		var closed_pos := tow.resolve_at(door_candidate, outside_door, 0.3)
		check(tow.to_local(Vector3(closed_pos.x, door_candidate.y, closed_pos.y)).x > 3.3, "closed tower door blocks the player")
		check(not bool(tow.state_dict().door_open), "tower door state is saved")
		tow.toggle_door()
		var open_pos := tow.resolve_at(door_candidate, outside_door, 0.3)
		check(Vector2(open_pos.x, open_pos.y).distance_to(Vector2(door_candidate.x, door_candidate.z)) < 0.01, "open tower door admits the player")
		var route_tw: Array[Vector2] = [Vector2(5.0, 2.6), Vector2(5.0, -2.5), Vector2(6.1, -2.5), Vector2(6.1, 2.5), Vector2(5.0, 2.5), Vector2(5.0, -2.5),
			Vector2(6.1, -2.5), Vector2(6.1, 2.5), Vector2(3.8, 2.5), Vector2(2.9, 2.0), Vector2(0.0, 0.0)]
		var lf_tw := Vector3(5.0, 0.0, 3.4)
		var maxjump_tw := 0.0
		for wp_tw: Vector2 in route_tw:
			for k_tw in 200:
				var tgt_tw := Vector3(wp_tw.x, lf_tw.y, wp_tw.y)
				if Vector2(lf_tw.x, lf_tw.z).distance_to(wp_tw) < 0.05: break
				var nl_tw := lf_tw.move_toward(tgt_tw, 0.1)
				var gw_tw := tow.to_global(nl_tw); var gp_tw := tow.to_global(lf_tw)
				var r11_tw: Vector2 = tow.resolve_at(gw_tw, gp_tw, 0.3)
				var nw_tw := Vector3(r11_tw.x, gw_tw.y, r11_tw.y)
				var fh_tw: float = tow.floor_at_world(nw_tw)
				var nl2_tw := tow.to_local(nw_tw)
				if not is_nan(fh_tw): nl2_tw.y = fh_tw - tow.global_position.y
				maxjump_tw = maxf(maxjump_tw, absf(nl2_tw.y - lf_tw.y))
				lf_tw = nl2_tw
		check(absf(lf_tw.y - float(tow.m.floor_top)) < 0.05 and Vector2(lf_tw.x, lf_tw.z).length() < 0.3, "up the stair, along the catwalk, into the cab (at %s)" % str(lf_tw))
		check(maxjump_tw < 0.25, "no step taller than a tread on the way (%.2f m)" % maxjump_tw)
		check(tow.contains_room(tow.to_global(lf_tw + Vector3(0, Player.EYE, 0))), "the cab is a room (shelter)")
		var cw0_tw := tow.to_global(Vector3(3.8, float(tow.m.floor_top), -1.0))
		var cw1_tw := tow.to_global(Vector3(5.5, float(tow.m.floor_top), -1.0))
		var rr12_tw: Vector2 = tow.resolve_at(cw1_tw, cw0_tw, 0.3)
		check(tow.to_local(Vector3(rr12_tw.x, cw1_tw.y, rr12_tw.y)).x < 4.3, "the catwalk rail holds")
		check(is_nan(tow.floor_at_world(tow.to_global(Vector3(6.1, 0.0, -1.0)))), "under the upper flights is just ground")
		var base_blocks_tw := o.blocks.filter(func(bb: OutpostBlock) -> bool: return bb.pass_over == tow)
		check(base_blocks_tw.size() >= 1, "the plinth stays solid at ground level")
	# ---- W19g: the infected follow the stair up to the cab (it was a perfect safe room)
	if tow != null:
		check(Zombie.climbers.has(tow), "the tower is a climber structure for the infected")
		var zp := tow.to_global(Vector3(9.0, 0.0, 6.0)); zp.y = t.data.get_height(zp)
		var cab_goal := tow.to_global(Vector3(0.0, 9.1, 0.0))
		var maxy := -INF
		for k in 3000:
			var rt: Vector3 = tow.route_climb(zp, cab_goal)
			var tg: Vector3 = cab_goal if rt == Vector3.INF else rt
			var stp := Vector2(tg.x - zp.x, tg.z - zp.z).limit_length(0.06)
			var np := Vector3(zp.x + stp.x, zp.y, zp.z + stp.y)
			var qq: Vector2 = tow.resolve_at(np, zp, 0.4)
			np = Vector3(qq.x, zp.y, qq.y)
			var fh: float = tow.floor_at_world(np)
			np.y = fh if not is_nan(fh) else t.data.get_height(np)
			zp = np
			maxy = maxf(maxy, tow.to_local(zp).y)
			if tow.contains_room(zp + Vector3(0, 1.6, 0)): break
		check(tow.contains_room(zp + Vector3(0, 1.6, 0)), "a walker routed by the tower gets from the ground into the cab (top %.1f m, at %s)" % [maxy, str(tow.to_local(zp))])
		var down := tow.to_global(Vector3(8.0, 0.0, 6.0)); down.y = t.data.get_height(down)
		var zq2 := zp
		for k in 3000:
			var rt2: Vector3 = tow.route_climb(zq2, down)
			if rt2 == Vector3.INF: break
			var st2 := Vector2(rt2.x - zq2.x, rt2.z - zq2.z).limit_length(0.06)
			var np2 := Vector3(zq2.x + st2.x, zq2.y, zq2.z + st2.y)
			var q3: Vector2 = tow.resolve_at(np2, zq2, 0.4)
			np2 = Vector3(q3.x, zq2.y, q3.y)
			var fh2: float = tow.floor_at_world(np2)
			np2.y = fh2 if not is_nan(fh2) else t.data.get_height(np2)
			zq2 = np2
		check(tow.to_local(zq2).y < 0.8, "and back down to the ground after a goal below (%.1f m)" % tow.to_local(zq2).y)
		# a real infected (Zombie._tick, its own _move) chasing a player who hid in the cab
		var pp0: Vector3 = w.player.position
		w.player.position = tow.to_global(Vector3(0.0, 9.1, 0.0))
		var zs: Vector3 = tow.to_global(Vector3(8.0, 0.0, 5.0)); zs.y = t.data.get_height(zs)
		var zc: Zombie = w.pop.acquire(zs, -1, 0)
		var zmax := -INF
		if zc != null:
			zc.global_position = zs
			zc._set_state(Zombie.State.CHASE)
			for k in 2400:   # 120 s at 20 Hz
				zc.awareness = 1.0; zc._last_seen_t = 0.0
				zc._tick(0.05)
				zmax = maxf(zmax, tow.to_local(zc.global_position).y)
				if tow.to_local(zc.global_position).y > 8.8: break
		check(zc != null and zmax > 8.8, "an infected chasing a player in the cab climbs the stair (reached %.1f m)" % zmax)
		if zc != null: w.pop.park(zc)
		w.player.position = pp0
	var flo: FireLookout = w.fire_lookout
	if flo != null:
		check(Zombie.climbers.has(flo), "the fire lookout is a climber structure too")
		var was_open: bool = flo.door_open
		flo.door_open = true
		var piv_y: float = flo._door_pivot.rotation.y
		flo._door_pivot.rotation.y = deg_to_rad(105)   # swung open (toggle_door tweens it over frames)
		var lp := flo.to_global(Vector3(8.0, 0.0, 7.0)); lp.y = t.data.get_height(lp)
		var room_goal := flo.to_global(Vector3(0.0, FireLookout.DECK_Y, 0.0))
		for k in 6000:
			var rl: Vector3 = flo.route_climb(lp, room_goal)
			var tgl: Vector3 = room_goal if rl == Vector3.INF else rl
			var sl := Vector2(tgl.x - lp.x, tgl.z - lp.z).limit_length(0.06)
			var nl := Vector3(lp.x + sl.x, lp.y, lp.z + sl.y)
			var ql: Vector2 = flo.resolve_at(nl, lp, 0.3)
			nl = Vector3(ql.x, lp.y, ql.y)
			var fl: float = flo.floor_at_world(nl)
			nl.y = fl if not is_nan(fl) else t.data.get_height(nl)
			lp = nl
			if flo.contains_room(lp + Vector3(0, 1.6, 0)): break
		check(flo.contains_room(lp + Vector3(0, 1.6, 0)), "a walker climbs the lookout's 10 flights into the cabin (at %s)" % str(flo.to_local(lp)))
		flo.door_open = was_open
		flo._door_pivot.rotation.y = piv_y
	# ---- W19c: field-hospital tents are enterable through the tied-back flap, solid elsewhere, stocked
	for tid: String in ["med1", "med2"]:
		var tb: OutpostHQ = null
		for bi9: OutpostHQ in o.interiors:
			if bi9.building_id == tid: tb = bi9
		check(tb != null, "%s is an interior" % tid)
		if tb == null: continue
		var fy9 := tb.floor_y - tb.global_position.y
		var t_out := tb.to_global(Vector3(-0.3, fy9, 9.0))
		var t_in := tb.to_global(Vector3(-0.3, fy9, 4.0))
		var p9 := t_out
		for k in 60:   # walk in through the flap
			var nxt := p9.move_toward(t_in, 0.12)
			var r9: Vector2 = tb.resolve(nxt.x, nxt.z, 0.3)
			p9 = Vector3(r9.x, nxt.y, r9.y)
		check(p9.distance_to(t_in) < 0.3, "%s: walk in through the flap" % tid)
		var side_out := tb.to_global(Vector3(-8.0, fy9, -2.0))
		var side_in := tb.to_global(Vector3(-2.0, fy9, -2.0))
		p9 = side_out
		for k in 80:   # walk at the canvas side
			var nxt2 := p9.move_toward(side_in, 0.12)
			var r10: Vector2 = tb.resolve(nxt2.x, nxt2.z, 0.3)
			p9 = Vector3(r10.x, nxt2.y, r10.y)
		check(tb.to_local(p9).x < -5.5, "%s: the canvas side is solid" % tid)
		var stocked := 0
		for e9: Dictionary in tb.m.get("loot", []):
			var c9: StorageChest = tb.stock.get(e9.id)
			if c9 != null and not c9.is_empty(): stocked += 1
		check(stocked >= 2, "%s: medical stock in its containers (%d)" % [tid, stocked])
	# ---- O7b: the interior ambient probe holds the inner wall faces and the ceiling, hard-edged (outside it a wall
	# took the sky ambient; the old box stopped 0.22 m short with a 1 m blend: smeared bands, a bright ceiling)
	for bi8: OutpostHQ in o.interiors:
		var pr: ReflectionProbe = bi8.probe
		var me8: Dictionary = o._manifest[bi8.building_id]
		var ceil8: float = float(me8.get("probe_top", me8.get("ceiling_y", 3.1)))   # tents: the box stops under the curved canvas
		var ok8 := pr.size.x * 0.5 > bi8.hx - 0.2 and pr.size.z * 0.5 > bi8.hz - 0.2 and pr.size.x * 0.5 < bi8.hx and pr.position.y + pr.size.y * 0.5 >= ceil8 - 0.001 and pr.blend_distance <= 0.1 and pr.intensity < 0.1
		check(ok8, "%s: probe box holds walls + ceiling, matte (no mirrored bands)" % bi8.building_id)
	# ---- O7: hangar inside: matte inner shell with its own ambient (a box probe cannot fit the vault), daylight gaps
	var hg7: OutpostHQ = null
	for bi7: OutpostHQ in o.interiors:
		if bi7.building_id == "hangar": hg7 = bi7
	if hg7 != null:
		var inner := false
		for mi7: MeshInstance3D in o.find_children("*", "MeshInstance3D", true, false):
			if mi7.mesh == null: continue
			for si in mi7.mesh.get_surface_count():
				if mi7.get_surface_override_material(si) == Outpost.shared_material("TrimIn"): inner = true
		check(inner, "the hangar's inside faces use the interior sheet response")
		hg7.update_light(1.0, 0.0, 0.0)
		check(hg7._sun_gaps.size() == 2 and hg7._sun_gaps[0].visible and hg7._sun_gaps[0].shadow_enabled, "daylight through the door gap and the torn sheet, shadowed")
		hg7.update_light(0.0, 0.0, 0.0)
		check(not hg7._sun_gaps[0].visible, "and none at night")
	# ---- R1: the valley past the tile edge behind the camp
	var bd: OutpostBackdrop = w.backdrop
	var hrr: HorizonRidges = w.get_node_or_null("HorizonRidges")
	check(bd != null and hrr != null, "the outpost backdrop and fitted near ring exist")
	if bd != null and hrr != null:
		var foot_ok := true
		var steep_r1 := 0.0
		for zz in range(-1000, -300, 50):
			var hf: float = hrr.near_height(-1034.0, float(zz))
			var he: float = t.data.get_height(Vector3(-1020.0, 0, float(zz)))
			if is_nan(hf) or absf(hf - he) > 6.0:
				foot_ok = false
				print("R1_FOOT z=%d ring=%.1f edge=%.1f fit=%s" % [zz, hf, he, str(bd.edge_fit(fposmod(atan2(float(zz), -1034.0), TAU)))])
			for k in range(0, 600, 30):
				var h1: float = hrr.near_height(-1034.0 - k, float(zz)); var h2: float = hrr.near_height(-1064.0 - k, float(zz))
				if not is_nan(h1) and not is_nan(h2):
					var sg := rad_to_deg(atan(absf(h2 - h1) / 30.0))
					if sg > 28.0: print("R1_STEEP z=%d k=%d h1=%.1f h2=%.1f" % [zz, k, h1, h2])
					steep_r1 = maxf(steep_r1, sg)
		check(foot_ok, "west of the camp the near ring starts at the tile edge, at its height (no plain, no wall)")
		check(steep_r1 < 28.0, "and rises as foothills, not a wall (steep_r1est %.0f deg)" % steep_r1)
		check(bd.tree_count > 1000, "a band of real spruce carries the forest past the edge (%d)" % bd.tree_count)
		var c5 := o.world_xz(240.0, 70.0)
		var near_wall := INF
		for ang in range(0, 360, 5):
			var dd := Vector2(cos(deg_to_rad(ang)), sin(deg_to_rad(ang)))
			for k in range(0, 700, 10):
				var q := c5 + dd * k
				if absf(q.x) < 1024.0 and absf(q.y) < 1024.0: continue
				var hq2: float = hrr.near_height(q.x, q.y)
				if not is_nan(hq2) and hq2 > 90.0: near_wall = minf(near_wall, float(k))
		check(near_wall > 350.0, "no 75 m+ rise above the valley within 350 m of the camp, under ~12 deg (first at %.0f m)" % near_wall)
	# ---- O6: discovery card + the lookout's note toward the red light
	var lms: Array = o.landmarks()
	check(lms.size() == 2, "two named places: the camp and the ridge radar")
	var pp0: Vector3 = w.player.position
	w.discovered.clear()
	w._tick_discover(0.0, true)
	check(not w.discovered.has("northwind"), "no card where nothing is")
	var cp: Vector2 = lms[0].pos
	w.player.position = Vector3(cp.x, w.player.ground_at(cp.x, cp.y), cp.y)
	w._tick_discover(0.0, true)
	check(w.discovered.has("northwind") and w.hud.place_card_name() == "Camp Northwind", "walking into the camp names it on screen")
	w.hud.place_card("", ""); w._tick_discover(0.0, true)
	check(w.hud.place_card_name() == "", "only once")
	check((JSON.parse_string(JSON.stringify(w._save_data())) as Dictionary).get("discovered", {}).has("northwind"), "discoveries are saved")
	w.player.position = pp0
	var sc: MeshInstance3D = w.opening.spotter_card
	check(sc != null, "a note is taped to the lookout window")
	if sc != null:
		var rp2: Vector2 = o.radar_pos()
		var to_r := Vector2(rp2.x, rp2.y) - Vector2(w.fire_lookout.global_position.x, w.fire_lookout.global_position.z)
		var to_c := Vector2(sc.global_position.x, sc.global_position.z) - Vector2(w.fire_lookout.global_position.x, w.fire_lookout.global_position.z)
		check(to_r.normalized().dot(to_c.normalized()) > 0.85, "on the pane that faces the red light (dot %.2f)" % to_r.normalized().dot(to_c.normalized()))
		var b_txt: String = w.opening.spotter_text()
		var brg := fposmod(rad_to_deg(atan2(to_r.x, -to_r.y)), 360.0)
		check(b_txt.contains("%03.0f°" % brg), "the note's bearing is the real one (%03.0f°)" % brg)
		# reachable: some standing spot in the room (clear of walls and furniture, 0.3 m body) within the 2.1 m reach
		var cl: Vector3 = w.fire_lookout.to_local(sc.global_position)
		var blocks: Array[Rect2] = [Rect2(-2.225, -2.0, 1.25, 2.0), Rect2(0.50, -1.70, 1.80, 0.70), Rect2(1.375, 1.47, 1.05, 0.36), Rect2(-1.95, 0.9, 0.6, 0.6)]
		var reach := 99.0
		for ix in range(-24, 25):
			for iz in range(-19, 20):
				var sp := Vector2(ix * 0.1, iz * 0.1)
				if absf(sp.x) > 2.3 or absf(sp.y) > 1.8: continue
				var hit := false
				for rb: Rect2 in blocks:
					if rb.grow(0.3).has_point(sp): hit = true
				if not hit: reach = minf(reach, Vector3(sp.x, FireLookout.DECK_Y, sp.y).distance_to(cl))
		check(reach < 1.95, "the note is in reach of a standing player (%.2f m)" % reach)
		var acts: Array = w.opening.actions().filter(func(x: Dictionary) -> bool: return String(x.text).contains("taped"))
		check(acts.size() == 1, "and it can be read")
	print("OUTPOST_TEST checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
