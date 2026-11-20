extends SceneTree
## W21: are the infected's hit zones where the player SEES the infected? Ground truth here is the GPU: the infected's
## own mesh, skinned by the renderer on its own skeleton, drawn through the player's camera into an ID image (a copy of
## the mesh coloured by zone - red head, blue neck, green body - unshaded, on a private layer). Nothing in this truth
## comes from InfectedHitMesh / HitTruth (both CPU-skin; a shared mistake would hide from them).
## Then the REAL pistol is fired (aimed, ADS, real spread, ballistic bullet, HitZones.trace) at the silhouette's
## perimeter - the top of the head, the sides of the head, the chin, the shoulders, hands, hips, knees, boots - just
## inside and just outside the edge. Each bullet's line is projected into the ID image: its signed distance (cm) to
## the body edge and to the head edge says what it truly met; HitZones says what the game registered.
## Shots are "dry" (game_world.shot_dry): recorded, the infected is not hurt, its pose holds still for the whole view.
## Last: live pistol headshots (not dry) on walking infected - every head hit must kill.
## -> shots/review/w21/perimeter_<view>.png (the ID image with every shot: green dot = right, red = wrong).
var checks := 0
var failures := 0
var w: Node3D
const LAYER := 1 << 19
const VW := 1920
const VH := 1080
var sv: SubViewport
var cam2: Camera3D
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func _initialize() -> void: call_deferred("run")

func aim_at(p: Vector3) -> void:
	var to: Vector3 = p - w.player.cam.global_position
	w.player.yaw = atan2(-to.x, -to.z); w.player.pitch = atan2(to.y, Vector2(to.x, to.z).length())

## A coloured twin of the infected's skinned mesh on LAYER: same mesh arrays + skin + skeleton, so the GPU skins it
## exactly like the visible one.
func id_twin(z: Zombie) -> MeshInstance3D:
	var mi: MeshInstance3D = z._model.find_children("*", "MeshInstance3D", true, false)[0]
	var sk: Skeleton3D = z._skin
	var src: Mesh = mi.mesh
	var am := ArrayMesh.new()
	for s in src.get_surface_count():
		var a := src.surface_get_arrays(s)
		var bones = a[Mesh.ARRAY_BONES]; var wts = a[Mesh.ARRAY_WEIGHTS]
		var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var nper: int = int(bones.size()) / verts.size()
		var skin: Skin = mi.skin
		var cols := PackedColorArray(); cols.resize(verts.size())
		for vi in verts.size():
			var best := -1; var bw := 0.0
			for k in nper:
				if float(wts[vi * nper + k]) > bw: bw = float(wts[vi * nper + k]); best = int(bones[vi * nper + k])
			var bn: String = String(skin.get_bind_name(best)) if best >= 0 else ""
			if bn == "": bn = sk.get_bone_name(skin.get_bind_bone(best)) if best >= 0 else ""
			var zn := InfectedHitMesh.zone_of(bn)
			cols[vi] = Color(1, 0, 0) if zn == "head" else (Color(0, 0, 1) if zn == "neck" else Color(0, 1, 0))
		a[Mesh.ARRAY_COLOR] = cols
		a[Mesh.ARRAY_TANGENT] = null
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, src.surface_get_format(s) & (Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	am.surface_set_material(0, mat)
	var tw := MeshInstance3D.new(); tw.name = "IdTwin"
	tw.mesh = am; tw.skin = mi.skin; tw.layers = LAYER
	tw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.get_parent().add_child(tw)
	tw.transform = mi.transform
	tw.skeleton = tw.get_path_to(sk)
	return tw

## The ID image as seen from the player camera right now.
func grab_id() -> Image:
	var pc: Camera3D = w.player.cam
	cam2.global_transform = pc.global_transform; cam2.fov = pc.fov; cam2.near = pc.near; cam2.far = pc.far
	cam2.keep_aspect = pc.keep_aspect
	sv.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return sv.get_texture().get_image()

## 0 none, 1 body, 2 neck, 3 head
static func cls(c: Color) -> int:
	var m := maxf(c.r, maxf(c.g, c.b))
	if m < 0.35: return 0
	if c.r >= c.g and c.r >= c.b: return 3
	if c.b >= c.g: return 2
	return 1

## Signed distance (px) from pixel p to the edge of the set "in(cls)": negative inside, positive outside.
func sdist(cl: PackedByteArray, p: Vector2, inset: Callable, rmax: int) -> float:
	var px := int(round(p.x)); var py := int(round(p.y))
	if px < 0 or py < 0 or px >= VW or py >= VH: return 999.0
	var inside: bool = inset.call(cl[py * VW + px])
	var best := float(rmax)
	for dy in range(-rmax, rmax + 1):
		var yy := py + dy
		if yy < 0 or yy >= VH: continue
		for dx in range(-rmax, rmax + 1):
			var xx := px + dx
			if xx < 0 or xx >= VW: continue
			var d := sqrt(float(dx * dx + dy * dy))
			if d >= best: continue
			if bool(inset.call(cl[yy * VW + xx])) != inside: best = d
	best = maxf(best - 0.5, 0.0)   # pixel centre to the edge between the two pixels
	return -best if inside else best

func run() -> void:
	create_timer(900).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	if DisplayServer.get_name() == "headless":
		print("FAIL needs the GPU (ID image): run windowed - it is in run_script_tests_v2 Rendered"); quit(1); return
	SaveGame.pending = {}; seed(20261121)
	w = load("res://world/game_world.gd").new(); root.add_child(w)
	for f in 900:
		await process_frame
		if w.opening != null and w.hud != null and w.pop != null: break
	w.out_path = ""; w.player.god = true; w.clock.time_scale = 0.0; w.clock.hour = 12.0
	w.weather.set_state(0, true); w.weather.locked = true
	var pp: Vector3 = w.fire_lookout.approach_point(40.0)
	w.player.place(pp.x, pp.z)
	for x in w.zombies.duplicate():
		if is_instance_valid(x): x.park() if x.has_method("park") else x.queue_free()
	var gun := RifleDB.PISTOL
	w.inv.add(gun); w.inv.use(gun); w.inv.add(RifleDB.ammo_id(gun), 400)
	w.rifle_up = true; w.aim_override = true; w.instant_bullets = true
	Zombie.ragdolls_enabled = false
	w.shot_dry = true
	for f in 60: await process_frame
	print("PERIM gun %s aim_k %.2f fov %.1f" % [w.inv.firearm_id(), w.player.aim_k, w.player.cam.fov])
	# the ID viewport
	sv = SubViewport.new(); sv.size = Vector2i(VW, VH); sv.transparent_bg = false; sv.msaa_3d = Viewport.MSAA_DISABLED
	sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(sv)
	cam2 = Camera3D.new(); cam2.cull_mask = LAYER
	var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color(0, 0, 0)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR; env.fog_enabled = false; env.volumetric_fog_enabled = false; env.glow_enabled = false
	cam2.environment = env
	sv.add_child(cam2); cam2.current = true
	# ---------------- perimeter views
	var views := [
		# [distance, view yaw (deg: 0 = it faces the player), clip, fraction, walking]
		[4.0, 0.0, "idle", 0.3, false], [4.0, 90.0, "idle", 0.3, false], [4.0, 35.0, "shamble", 0.4, true],
		[4.0, 180.0, "idle", 0.6, false], [8.0, 0.0, "shamble", 0.7, true], [8.0, -60.0, "chase", 0.3, true],
		[12.0, 0.0, "idle", 0.5, false], [4.0, 0.0, "attack", 0.5, false], [5.0, 20.0, "feed", 0.5, false],
	]
	var tot := {"body_in": 0, "body_in_reg": 0, "body_out": 0, "body_out_reg": 0, "head_in": 0, "head_in_ok": 0,
		"head_out_body": 0, "head_out_body_head": 0, "head_out_air": 0, "head_out_air_head": 0}
	var worst_body_over := 0.0; var worst_body_under := 0.0; var worst_head_over := 0.0; var worst_head_under := 0.0
	var wtag := {}
	var vi := 0
	for v: Array in views:
		vi += 1
		var dist: float = v[0]
		var zp: Vector3 = pp + Vector3(0.0, 0.0, -dist); zp.y = w._ground_y(zp.x, zp.z)
		var z: Zombie = w._add_zombie(zp, 9100 + vi)
		z.global_position = zp
		z.rotation.y = atan2(zp.x - pp.x, zp.z - pp.z) + deg_to_rad(float(v[1]))
		z.state = Zombie.State.IDLE; z.awareness = 0.0; z.set_physics_process(false)
		if bool(v[4]):
			z._target = w.player.position; z.speed_now = z.walk_speed; z.state = Zombie.State.INVESTIGATE; z.suspicious = false
		for f in 20: await process_frame
		# hold the pose: the clip frame wanted, posture layer included, then nothing moves
		z.set_process(false)
		z.global_position = zp
		if z.anim.has_animation(String(v[2])):
			z.anim.play(String(v[2]), 0.0); z.anim.seek(z.anim.get_animation(String(v[2])).length * float(v[3]), true)
			z._v3_advance(0.0)
		var tw := id_twin(z)
		var hb := z._skin.find_bone("head")
		var centre: Vector3 = z._skin.global_transform * z._skin.get_bone_global_pose(z._skin.find_bone("spine2")).origin
		aim_at(centre)
		for f in 4: await process_frame
		var img := await grab_id()
		img.convert(Image.FORMAT_RGB8)
		var raw := img.get_data()
		var cl := PackedByteArray(); cl.resize(VW * VH)
		var n_cov := 0; var n_head := 0
		var hsum := Vector2.ZERO; var bsum := Vector2.ZERO
		for y in VH:
			for x in VW:
				var o := (y * VW + x) * 3
				var c := cls(Color8(raw[o], raw[o + 1], raw[o + 2]))
				cl[y * VW + x] = c
				if c > 0: n_cov += 1; bsum += Vector2(x, y)
				if c == 3: n_head += 1; hsum += Vector2(x, y)
		if n_cov < 200 or n_head < 30:
			check(false, "view %d: the ID image shows the infected (%d px, head %d px)" % [vi, n_cov, n_head]); continue
		var bc := bsum / n_cov; var hc := hsum / n_head
		var cm_px: float = 100.0 * 2.0 * dist * tan(deg_to_rad(w.player.cam.fov) * 0.5) / float(VH)
		# perimeter targets: the outermost covered pixel along 40 rays from the body centre, 28 from the head centre
		var targets: Array = []   # [pixel, outward dir, ring]
		for ring in ["body", "head"]:
			var c0: Vector2 = bc if ring == "body" else hc
			var n := 40 if ring == "body" else 28
			for k in n:
				var a := TAU * float(k) / float(n)
				var d := Vector2(cos(a), sin(a))
				var last := Vector2.INF
				for s in range(0, 900):
					var p := c0 + d * float(s)
					var px := int(p.x); var py := int(p.y)
					if px < 0 or py < 0 or px >= VW or py >= VH: break
					var c: int = cl[py * VW + px]
					if (c > 0) if ring == "body" else (c == 3): last = p
				if last != Vector2.INF: targets.append([last, d, ring])
		var shots: Array = []   # [pixel, ok]
		var cam: Camera3D = w.player.cam
		var eye0: Vector3 = cam.global_position
		for tg: Array in targets:
			for off in [-3.0, -1.0, 1.5, 4.0]:
				var tp: Vector2 = (tg[0] as Vector2) + (tg[1] as Vector2) * off
				var dir3 := cam2.project_ray_normal(tp)
				aim_at(cam2.global_position + dir3 * dist); await process_frame
				aim_at(cam2.global_position + dir3 * dist); await process_frame
				w._attack_cd = 0.0; w.last_shot = {}
				w._attack()
				if w.last_bullet.is_empty(): continue
				var be: Vector3 = w.last_bullet[0]; var bd: Vector3 = w.last_bullet[1]
				# where the bullet crosses the infected's depth: the pixel it passes in the ID image
				var bp := cam2.unproject_position(be + bd * dist)
				var sb := sdist(cl, bp, func(c: int) -> bool: return c > 0, 25) * cm_px
				var sh := sdist(cl, bp, func(c: int) -> bool: return c == 3, 25) * cm_px
				var bpx := int(round(bp.x)); var bpy := int(round(bp.y))
				var under: int = cl[clampi(bpy, 0, VH - 1) * VW + clampi(bpx, 0, VW - 1)]
				var zone := String(w.last_shot.get("zone", "")) if bool(w.last_shot.get("hit", false)) else ""
				var reg := zone != ""
				var ok := true
				# body edge: >= 1 px clear of it either way (a pixel is ~0.4-1.3 cm here)
				if sb <= -cm_px:
					tot.body_in += 1
					if reg: tot.body_in_reg += 1
					else: ok = false; worst_body_under = maxf(worst_body_under, -sb)
				elif sb >= cm_px:
					tot.body_out += 1
					if reg: tot.body_out_reg += 1; ok = false; worst_body_over = maxf(worst_body_over, sb)
				# head edge
				if sh <= -cm_px:
					tot.head_in += 1
					if zone == "head": tot.head_in_ok += 1
					else: ok = false; worst_head_under = maxf(worst_head_under, -sh)
				elif sh >= cm_px:
					if under > 0:
						tot.head_out_body += 1
						if zone == "head": tot.head_out_body_head += 1; ok = false; worst_head_over = maxf(worst_head_over, sh)
					else:
						tot.head_out_air += 1
						if zone == "head": tot.head_out_air_head += 1; ok = false; worst_head_over = maxf(worst_head_over, sh)
				if not ok:
					var key := "%s %s" % [tg[2], "in" if (sb < 0 if tg[2] == "body" else sh < 0) else "out"]
					wtag[key] = int(wtag.get(key, 0)) + 1
					if int(wtag[key]) <= 6:
						print("PERIM  v%d miss-read: ring %s off %+.1f px | body edge %+.1f cm, head edge %+.1f cm, under %d -> shot %s (%s) t %.3f" % [vi, tg[2], off, sb, sh, under, zone if reg else "MISS", w.last_shot.get("part", ""), float(w.last_shot.get("t", -1.0))])
				shots.append([bp, ok, zone])
		var eye_drift: float = (cam.global_position - eye0).length()
		print("PERIM view %d: %s @%.0f m yaw %+.0f  | %.2f cm/px, %d shots, eye drift %.1f mm" % [vi, v[2], dist, v[1], cm_px, shots.size(), eye_drift * 1000.0])
		# the review picture: the ID image, every shot
		for sh: Array in shots:
			var p: Vector2 = sh[0]
			var col := Color(0.1, 1.0, 0.2) if sh[1] else Color(1.0, 0.1, 0.1)
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var xx := int(p.x) + dx; var yy := int(p.y) + dy
					if xx >= 0 and yy >= 0 and xx < VW and yy < VH and abs(dx) + abs(dy) <= 2: img.set_pixel(xx, yy, col if abs(dx) + abs(dy) < 2 else Color.WHITE)
		# crop round the body for the review sheet
		var lo := Vector2(VW, VH); var hi := Vector2.ZERO
		for y in range(0, VH, 2):
			for x in range(0, VW, 2):
				if cl[y * VW + x] > 0: lo = lo.min(Vector2(x, y)); hi = hi.max(Vector2(x, y))
		var r := Rect2i(Vector2i(lo - Vector2(30, 30)), Vector2i(hi - lo + Vector2(60, 60))).intersection(Rect2i(0, 0, VW, VH))
		DirAccess.make_dir_recursive_absolute("res://shots/review/w21")
		img.get_region(r).save_png("res://shots/review/w21/perimeter_%d.png" % vi)
		tw.queue_free()
		z.queue_free(); w.zombies.erase(z)
		for f in 3: await process_frame
	print("PERIM totals %s" % str(tot))
	print("PERIM worst: body over %.1f cm under %.1f cm | head over %.1f cm under %.1f cm | failures by ring %s" % [worst_body_over, worst_body_under, worst_head_over, worst_head_under, str(wtag)])
	var f_in := float(tot.body_in_reg) / maxf(tot.body_in, 1)
	var f_out := float(tot.body_out_reg) / maxf(tot.body_out, 1)
	var h_in := float(tot.head_in_ok) / maxf(tot.head_in, 1)
	var h_out := float(tot.head_out_body_head + tot.head_out_air_head) / maxf(tot.head_out_body + tot.head_out_air, 1)
	check(f_in >= 0.999, "a bullet that passes the drawn body registers (%d / %d)" % [tot.body_in_reg, tot.body_in])
	check(f_out <= 0.005, "a bullet that passes beside the drawn body misses (%d of %d registered)" % [tot.body_out_reg, tot.body_out])
	check(h_in >= 0.99, "a bullet that passes the drawn head is a headshot (%d / %d)" % [tot.head_in_ok, tot.head_in])
	check(h_out <= 0.005, "a bullet clear of the drawn head is not a headshot (%d of %d)" % [tot.head_out_body_head + tot.head_out_air_head, tot.head_out_body + tot.head_out_air])
	# (head: the ID image blends vertex colours across the jaw / throat triangles - ~1 cm of seam in the truth itself)
	check(worst_head_over <= 1.5 and worst_body_over <= 1.0, "nothing registers outside what is drawn (head %.1f cm at the chin seam, body %.1f cm)" % [worst_head_over, worst_body_over])
	# ---------------- live: pistol headshots on walking infected kill
	w.shot_dry = false
	var kills := 0; var tries := 0; var headhits := 0
	for k in 18:
		var dist: float = [5.0, 9.0, 14.0][k % 3]
		var zp: Vector3 = pp + Vector3(0.6 * float(k % 2), 0.0, -dist); zp.y = w._ground_y(zp.x, zp.z)
		var z: Zombie = w._add_zombie(zp, 9300 + k)
		z.global_position = zp; z.rotation.y = atan2(zp.x - pp.x, zp.z - pp.z)
		z.awareness = 0.0; z.set_physics_process(false)
		z._target = w.player.position; z.speed_now = z.walk_speed; z.state = Zombie.State.INVESTIGATE; z.suspicious = false
		for f in 10 + k: await process_frame
		var hbz := z._skin.find_bone("head")
		var hcm: Vector3 = InfectedHitMesh._data[z.hit_model].hc   # centre of the head mesh, head-bone space
		aim_at(z._skin.global_transform * z._skin.get_bone_global_pose(hbz) * hcm); await process_frame
		aim_at(z._skin.global_transform * z._skin.get_bone_global_pose(hbz) * hcm); await process_frame
		w._attack_cd = 0.0; w.last_shot = {}
		w._attack()
		tries += 1
		if String(w.last_shot.get("zone", "")) == "head": headhits += 1
		if z.is_dead(): kills += 1
		else: print("PERIM  live shot %d @%.0f m: %s (%s), hp %.0f" % [k, dist, w.last_shot.get("zone", "miss"), w.last_shot.get("part", ""), z.hp])
		z.queue_free(); w.zombies.erase(z)
		for f in 2: await process_frame
	print("PERIM live pistol: %d / %d head hits, %d kills" % [headhits, tries, kills])
	check(kills == headhits, "every pistol head hit kills (%d of %d)" % [kills, headhits])
	check(headhits >= tries - 1, "aimed pistol at the head centre of a walker within 14 m: head hits (%d / %d)" % [headhits, tries])
	print("RESULT %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
