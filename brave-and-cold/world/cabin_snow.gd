class_name CabinSnow
extends RefCounted
## W25 S9: winter on a building, as geometry (TLD refs tld_06 / 20 / 25: every roof carries a thick rounded cap that
## overhangs the eaves in a drooping lip, icicles hang off the lip, and snow is banked up the walls). The cabin glb only
## paints its roof white. Built per cabin from the gable roof's numbers; one mesh + one icicle MultiMesh each.
##  roof_cap(): a soft-crested cap, 0.25-0.40 m thick (thicker on the lee side, scoured at the ridge), rounded at the
##              gable ends, a nose that rolls over the eave and droops below the fascia, a melted ring round the pipe.
##  icicles():  clustered cones hanging off both eave lips (most short, a few long ones).
##  drift():    raises the terrain against the walls (the ground's own snow shader, walkable): deeper on the lee and
##              at the corners, shovelled clear in front of the door.

const SNOW := Color(0.74, 0.78, 0.84)   # = building_wood's roof snow (the terrain's cool white)
static var _snow_mat: StandardMaterial3D
static var _ice_mat: StandardMaterial3D
static var _icicle_mesh: CylinderMesh

static func snow_material() -> StandardMaterial3D:
	if _snow_mat == null:
		_snow_mat = StandardMaterial3D.new()
		_snow_mat.albedo_color = SNOW
		_snow_mat.vertex_color_use_as_albedo = true   # baked shade: the lip's underside and the pipe ring
		_snow_mat.roughness = 0.88
		_snow_mat.metallic_specular = 0.35
	return _snow_mat

## Which index order SurfaceTool.generate_normals turns to face +Y for a quad laid out x -> i, z -> j.
static var _up := -1
static func _up_order() -> bool:
	if _up < 0:
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for v in [Vector3(0, 0, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)]: st.add_vertex(v)
		st.generate_normals()
		var arr := st.commit_to_arrays()
		_up = 1 if (arr[Mesh.ARRAY_NORMAL] as PackedVector3Array)[0].y > 0.0 else 0
	return _up == 1

static func _noise(x: float, z: float, seed_f: float) -> float:
	return 0.5 * sin(x * 1.37 + seed_f) * sin(z * 1.91 - seed_f * 0.7) + 0.3 * sin(x * 3.1 + z * 2.3 + seed_f * 1.3) + 0.2 * sin(x * 5.7 - z * 4.9 + seed_f)

## Gable roof, ridge along local X: top surface at y = yr - |z| * (yr - ye) / ze, |x| <= xe, |z| <= ze.
## lee_z: +1 / -1 the side the wind drops its snow on. pipe: Vector3(x, z, r) or Vector3.ZERO.
static func roof_cap(xe: float, ze: float, yr: float, ye: float, lee_z: float, pipe: Vector3, seed_f: float) -> ArrayMesh:
	var slope := (yr - ye) / ze
	var cos_t := ze / sqrt(ze * ze + (yr - ye) * (yr - ye))
	const OH := 0.26      # the nose rolls this far past the eave ...
	const DROOP := 0.20   # ... and hangs this far below the roof plane (over the fascia)
	const OHX := 0.10
	var xs: Array[float] = []
	var nx := 44
	for i in nx + 1: xs.append(lerpf(-xe - OHX, xe + OHX, float(i) / nx))
	var zpos: Array[float] = []
	var nz := 26
	for k in nz + 1: zpos.append(ze * pow(float(k) / nz, 1.15))
	for k in range(1, 8): zpos.append(ze + OH * sin(float(k) / 7.0 * PI * 0.5))   # the nose curls over
	var zs: Array[float] = []
	for k in range(zpos.size() - 1, 0, -1): zs.append(-zpos[k])
	for v in zpos: zs.append(v)
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grid: Array = []
	for z in zs:
		var r: Array = []
		var az := absf(z)
		var nose_t := clampf((az - ze) / OH, 0.0, 1.0)
		for x in xs:
			var t := 0.30 + 0.045 * _noise(x * 0.7, z * 0.7, seed_f) + 0.07 * (0.5 + 0.5 * signf(z) * lee_z) * smoothstep(0.3, 2.2, az)
			t *= lerpf(0.85, 1.0, smoothstep(0.0, 0.9, az))                         # the ridge is scoured
			var ex := clampf((xe + OHX - absf(x)) / 0.5, 0.0, 1.0)                    # rounded gable ends
			t *= sqrt(ex)
			var shade := 1.0
			if pipe != Vector3.ZERO:
				var dp := Vector2(x - pipe.x, z - pipe.y).length()
				var melt := smoothstep(pipe.z + 0.05, pipe.z + 0.55, dp)
				t *= melt; shade *= lerpf(0.86, 1.0, melt)
			var soft := sqrt(az * az + 0.0324)                                           # a rounded crest (R ~0.18)
			var y := 0.0
			if az <= ze:
				y = yr + t / cos_t - slope * soft
			else:
				var plane := yr - slope * sqrt(ze * ze + 0.0324) - slope * (az - ze)
				y = plane + t / cos_t * sqrt(maxf(0.0, 1.0 - nose_t * nose_t)) - DROOP * nose_t * nose_t
				shade *= lerpf(1.0, 0.80, nose_t)
			y -= 0.12 * (1.0 - ex) * (1.0 - ex)                                         # wraps over the barge board
			r.append([Vector3(x, y, z), shade])
		grid.append(r)
	for j in range(grid.size() - 1):
		for i in range(nx):
			var q := [grid[j][i], grid[j][i + 1], grid[j + 1][i], grid[j + 1][i + 1]]
			for idx in ([0, 2, 1, 1, 2, 3] if _up_order() else [0, 1, 2, 1, 3, 2]):
				var c: float = q[idx][1]
				st.set_color(Color(c, c, c)); st.set_uv(Vector2(q[idx][0].x, q[idx][0].z))
				st.add_vertex(q[idx][0])
	st.index(); st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, snow_material())
	# the lip's underside: from the hanging nose back under the eave boards (seen from below / the porch)
	var su := SurfaceTool.new(); su.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		var outer: Array = grid[0] if side < 0.0 else grid[grid.size() - 1]
		for i in range(nx):
			var a: Vector3 = outer[i][0]; var b: Vector3 = outer[i + 1][0]
			var a2 := Vector3(a.x, ye - 0.17, side * ze); var b2 := Vector3(b.x, ye - 0.17, side * ze)
			for v: Vector3 in [a, a2, b, b, a2, b2]:
				su.set_color(Color(0.62, 0.64, 0.68)); su.set_uv(Vector2(v.x, v.z)); su.add_vertex(v)
	su.index(); su.generate_normals()
	su.commit(mesh)
	mesh.surface_set_material(1, under_material())
	return mesh

static var _under_mat: StandardMaterial3D
static func under_material() -> StandardMaterial3D:
	if _under_mat == null:
		_under_mat = snow_material().duplicate()
		_under_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _under_mat

## Icicles under both eave lips: clusters (runs of drips where the roof melts) with gaps between, mostly short.
static func icicles(xe: float, ze: float, ye: float, seed_i: int) -> MultiMesh:
	if _icicle_mesh == null:
		_icicle_mesh = CylinderMesh.new(); _icicle_mesh.top_radius = 0.032; _icicle_mesh.bottom_radius = 0.0
		_icicle_mesh.height = 1.0; _icicle_mesh.radial_segments = 5; _icicle_mesh.rings = 2
	var rng := RandomNumberGenerator.new(); rng.seed = seed_i
	var xf: Array[Transform3D] = []
	for side in [-1.0, 1.0]:
		var x := -xe + rng.randf_range(0.1, 0.5)
		var run_on := rng.randf() < 0.6
		var run_left := rng.randf_range(0.6, 2.2)
		while x < xe - 0.15:
			var gap := rng.randf_range(0.07, 0.22)
			x += gap; run_left -= gap
			if run_left <= 0.0:
				run_on = not run_on; run_left = rng.randf_range(0.5, 2.0) if run_on else rng.randf_range(0.4, 1.6)
			if not run_on or x > xe - 0.15: continue
			var len_m := 0.06 + pow(rng.randf(), 2.6) * 0.55
			var w := rng.randf_range(0.7, 1.3) * clampf(len_m / 0.25, 0.6, 1.4)
			var top := Vector3(x, ye - 0.36, side * (ze + 0.20))   # just under the drooping nose
			var b := Basis().scaled(Vector3(w, len_m, w))
			b = Basis(Vector3(1, 0, 0), rng.randf_range(-0.05, 0.05)) * b
			xf.append(Transform3D(b, top - Vector3(0, len_m * 0.5, 0)))
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = _icicle_mesh
	mm.instance_count = xf.size()
	for i in xf.size(): mm.set_instance_transform(i, xf[i])
	return mm

static func ice_material() -> StandardMaterial3D:
	if _ice_mat == null:
		_ice_mat = StandardMaterial3D.new()
		_ice_mat.albedo_color = Color(0.70, 0.80, 0.90)
		_ice_mat.roughness = 0.06; _ice_mat.metallic_specular = 1.0
		_ice_mat.rim_enabled = true; _ice_mat.rim = 0.6; _ice_mat.rim_tint = 0.2
	return _ice_mat

## Snow banked against the walls of a footprint (node-local half extents hx, hz incl. walls), into the terrain heights.
## door: local x-range kept shovelled on the +z (front) wall (Vector2(x0, x1)), plus a 3 m path out from it.
## Returns the number of terrain vertices raised (call data.update_maps once after all buildings).
static func drift(terrain: Terrain3D, node: Node3D, hx: float, hz: float, door: Vector2, lee_local: Vector2, seed_f: float, floor_y: float = INF, size_k: float = 1.0) -> int:
	var data := terrain.data
	var xf := node.global_transform
	var inv := xf.affine_inverse()
	var REACH := 2.6 * lerpf(0.55, 1.0, size_k)   # a small shed holds a small bank (a cabin-sized one buried the outhouse)
	var n := 0
	var c := xf.origin
	var r := Vector2(hx, hz).length() + REACH + 1.0
	for z in range(floori(c.z - r), ceili(c.z + r) + 1):
		for x in range(floori(c.x - r), ceili(c.x + r) + 1):
			var lp := inv * Vector3(x, c.y, z)
			var dx := absf(lp.x) - hx; var dz := absf(lp.z) - hz
			# just inside the walls the ground is lifted too (capped under the floor): the 1 m terrain grid otherwise
			# slopes the bank down to the unraised vertices under the cabin and leaves a dark gap at the wall foot
			var inside := dx <= 0.0 and dz <= 0.0
			if inside and maxf(dx, dz) < -1.05: continue
			var d := Vector2(maxf(dx, 0.0), maxf(dz, 0.0)).length() if not inside else 0.0
			if d > REACH: continue
			var corner := smoothstep(0.0, 1.0, minf(dx + 1.0, dz + 1.0))   # banks pile deeper in the corners
			var face := Vector2(signf(lp.x) if dx > dz else 0.0, signf(lp.z) if dz >= dx else 0.0)
			var lee := 0.5 + 0.5 * face.dot(lee_local)
			var hgt := (0.34 + 0.44 * lee + 0.18 * corner) * (1.0 + 0.22 * _noise(x * 0.5, z * 0.5, seed_f)) * lerpf(0.45, 1.0, size_k)
			if face.y > 0.5 and dx < -0.4: hgt *= 0.3                       # the porch side is kept trodden (woodpile, step)
			var prof := 1.0 - smoothstep(0.0, REACH * lerpf(0.65, 1.0, lee), d)
			prof = prof * prof * (3.0 - 2.0 * prof)
			# the door is dug out: its width plus a path straight out
			if lp.z > 0.0 and lp.x > door.x - 0.5 and lp.x < door.y + 0.5 and lp.z < hz + 3.2:
				var edge := minf(lp.x - (door.x - 0.5), (door.y + 0.5) - lp.x)
				prof *= 1.0 - smoothstep(0.0, 0.5, edge) * (1.0 - smoothstep(hz + 2.4, hz + 3.2, lp.z))
			var add := hgt * prof
			if add < 0.02: continue
			var h0: float = data.get_height(Vector3(x, 0, z))
			if is_nan(h0): continue
			var h1 := h0 + add
			if inside: h1 = minf(h1, floor_y - 0.12)
			if h1 <= h0 + 0.01: continue
			data.set_height(Vector3(x, 0, z), h1)
			n += 1
	return n


## W25 S10: the baked snow cap of another building model (tools/blender/gen_roof_snow.py), dropped on the node that
## holds the model, plus icicles off its lowest lip edge (the eaves - not the gable rakes or a chimney top).
static var _roof_mat: StandardMaterial3D
static var _ice_cache := {}   # name -> PackedVector3Array of eave lip points (model space)
static func attach_roof(node: Node3D, name: String, seed_i: int, ice_range := 70.0) -> MeshInstance3D:
	var path := "res://assets/models/buildings/snow/%s_snow.glb" % name
	if OS.get_cmdline_user_args().has("roofsnow=0") or not ResourceLoader.exists(path): return null
	var src := (load(path) as PackedScene).instantiate()
	var found := src.find_children("*", "MeshInstance3D", true, false)
	if found.is_empty(): src.free(); return null
	var mesh: Mesh = (found[0] as MeshInstance3D).mesh
	var xf: Transform3D = (found[0] as MeshInstance3D).transform
	src.free()
	if _roof_mat == null:
		_roof_mat = snow_material().duplicate(); _roof_mat.vertex_color_use_as_albedo = false
	var mi := MeshInstance3D.new(); mi.name = "RoofSnow"; mi.mesh = mesh; mi.transform = xf
	mi.material_override = _roof_mat; mi.visibility_range_end = 600.0
	node.add_child(mi)
	if not _ice_cache.has(name):
		var arr := mesh.surface_get_arrays(0)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR] if arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var lip := PackedVector3Array()
		var lo := INF
		for i in vs.size():
			if i < cs.size() and cs[i].r < 0.5: lip.append(xf * vs[i]); lo = minf(lo, (xf * vs[i]).y)
		var eave := PackedVector3Array()
		for v in lip:
			if v.y < lo + 0.35: eave.append(v)
		_ice_cache[name] = eave
	var pts: PackedVector3Array = _ice_cache[name]
	if pts.is_empty(): return mi
	var rng := RandomNumberGenerator.new(); rng.seed = seed_i
	if _icicle_mesh == null: icicles(1.0, 1.0, 1.0, 1)   # builds the shared cone
	var xfs: Array[Transform3D] = []
	var taken: Array[Vector3] = []
	for v: Vector3 in pts:
		if rng.randf() > 0.22: continue
		var near := false
		for t in taken:
			if t.distance_to(v) < 0.10: near = true; break
		if near: continue
		taken.append(v)
		var len_m := 0.05 + pow(rng.randf(), 2.6) * 0.45
		var w := rng.randf_range(0.7, 1.3) * clampf(len_m / 0.25, 0.6, 1.4)
		xfs.append(Transform3D(Basis().scaled(Vector3(w, len_m, w)), v - Vector3(0, 0.03 + len_m * 0.5, 0)))
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = _icicle_mesh
	mm.instance_count = xfs.size()
	for i in xfs.size(): mm.set_instance_transform(i, xfs[i])
	var ic := MultiMeshInstance3D.new(); ic.name = "Icicles"; ic.multimesh = mm; ic.material_override = ice_material()
	ic.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; ic.visibility_range_end = ice_range
	node.add_child(ic)
	return mi
