class_name Outpost
extends Node3D
## W18 O1: the remote winter airfield outpost, graybox. Site: data/outpost_site.json (tools/outpost/make_site_json.py).
## GameWorld order: load_site() -> grade() right after the terrain loads (so the road, huts, forest, snow, actors
## all see the graded strip and pads) -> set_track_trim() -> is_cleared() handed to forest / understory / plants,
## which check it only AFTER their RNG rolls, so every tree and plant outside the outpost keeps its exact position,
## attributes and saved felled/picked key -> build() after the forest -> blocks appended to the world's colliders.
## Frame: world xz = A + U*s + E*d (s along the strip from threshold A, d toward the compound).

const SITE_PATH := "res://data/outpost_site.json"
const SEG_CELL := 16.0
const TILE := 12.0   # max collider tile edge (zombies test colliders within 9 m of their centre)

var site: Dictionary = {}
var A := Vector2.ZERO
var U := Vector2.RIGHT
var E := Vector2.DOWN
var yaw := 0.0   # node yaw whose local +X runs along U
var _rects: Array[Rect2] = []   # clearings in (s, d)
var _circles: Array[Vector3] = []   # x, z, r
var _seg_cells: Dictionary = {}   # Vector2i -> Array of [Vector2 a, Vector2 b, float half]
var _bb := Rect2()
var tracks: Array = []   # [{id, width, points: PackedVector2Array}] after trimming
var pad_level: Dictionary = {}   # pad id -> Vector4(y0, gs, gd, unused) plane about the pad centre
var strip_k := Vector2.ZERO   # strip profile y = k.x * clamp(s) + k.y
var graded_vertices := 0
var track_graded := 0
var cleared_checks := 0
var blocks: Array = []   # OutpostBlock tiles
var fence_tiles := 0
var prop_tiles := 0
var hq: OutpostHQ   # O4b: the enterable HQ (its own collider, not tiles)
var hangar: OutpostHQ
var tower: OutpostTower   # W19d: the enterable control tower (stair, catwalk, cab)
var interiors: Array[OutpostHQ] = []   # every enterable building (HQ, hangar)
var beacon: MeshInstance3D
var beacon_force := false   # captures: hold the obstruction light on
var _beacon_t := 0.0
var ribbons: Array[Node3D] = []   # WalkRibbon3D per track run
var road_near: Callable   # W25 S7: (x, z, margin) -> bool; where a track meets the main road the road wins (its bench, its surface)
const ROAD_KEEP := 5.5      # track grading leaves the road formation alone inside this; the track's profile is pinned to it
const ROAD_GAP := 7.5       # the track ribbon stops this close to the road centreline (past the road's batter)
var _mats: Dictionary = {}


func load_site(path := SITE_PATH) -> bool:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not v is Dictionary:
		return false
	site = v
	A = Vector2(float(site["A"][0]), float(site["A"][1]))
	U = Vector2(float(site["u"][0]), float(site["u"][1])).normalized()
	E = Vector2(U.y, -U.x)
	yaw = atan2(-U.y, U.x)
	_rects.clear()
	for r: Dictionary in site["clear_rects"]:
		_rects.append(Rect2(float(r["s"][0]), float(r["d"][0]), float(r["s"][1]) - float(r["s"][0]), float(r["d"][1]) - float(r["d"][0])))
	_circles.clear()
	for c: Dictionary in site["clear_circles"]:
		_circles.append(Vector3(float(c["c"][0]), float(c["c"][1]), float(c["r"])))
	set_track_trim([], 0.0)
	return true


func world_xz(s: float, d: float) -> Vector2:
	return A + U * s + E * d


func frame(x: float, z: float) -> Vector2:
	var r := Vector2(x, z) - A
	return Vector2(r.dot(U), r.dot(E))


## Tracks start where they leave the hamlet: leading track within `r` of any of `avoid` is dropped (so the track and
## its tree corridor never run through a cabin). Rebuilds the corridor index and the clearing bounds.
func set_track_trim(avoid: Array, r: float) -> void:
	tracks.clear()
	_seg_cells.clear()
	for t: Dictionary in site.get("tracks", []):
		var pts := PackedVector2Array()
		for p in t["points"]:
			pts.append(Vector2(float(p[0]), float(p[1])))
		pts = _trim_start(pts, avoid, r)
		if pts.size() < 2:
			continue
		var half := float(t.get("clear_half", 4.5))
		tracks.append({"id": t["id"], "width": float(t["width"]), "points": pts})
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * half
			var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * half
			for cx in range(floori(lo.x / SEG_CELL), floori(hi.x / SEG_CELL) + 1):
				for cz in range(floori(lo.y / SEG_CELL), floori(hi.y / SEG_CELL) + 1):
					var k := Vector2i(cx, cz)
					if not _seg_cells.has(k):
						_seg_cells[k] = []
					(_seg_cells[k] as Array).append([a, b, half])
	# clearing bounds: rect corners, circles, track corridors
	var pts_all: Array[Vector2] = []
	for rc in _rects:
		for c in [rc.position, rc.end, Vector2(rc.position.x, rc.end.y), Vector2(rc.end.x, rc.position.y)]:
			pts_all.append(world_xz(c.x, c.y))
	for c in _circles:
		pts_all.append(Vector2(c.x - c.z, c.y - c.z))
		pts_all.append(Vector2(c.x + c.z, c.y + c.z))
	for k: Vector2i in _seg_cells:
		pts_all.append(Vector2(k) * SEG_CELL)
		pts_all.append(Vector2(k + Vector2i.ONE) * SEG_CELL)
	_bb = Rect2(pts_all[0], Vector2.ZERO)
	for p in pts_all:
		_bb = _bb.expand(p)


static func _trim_start(pts: PackedVector2Array, avoid: Array, r: float) -> PackedVector2Array:
	if avoid.is_empty() or r <= 0.0:
		return pts
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var n := maxi(1, int(ceil(a.distance_to(b))))
		for k in range(n + 1):
			var p := a.lerp(b, float(k) / float(n))
			var clear := true
			for q: Vector2 in avoid:
				if p.distance_to(q) < r:
					clear = false
					break
			if clear:
				var out := PackedVector2Array([p])
				for j in range(i + 1, pts.size()):
					if pts[j].distance_to(p) > 0.5:
						out.append(pts[j])
				return out
	return PackedVector2Array()


## True where the outpost clears trees, understory and brush (strip + approaches, compound, radar, overlook, tracks).
## Pure (no RNG): callers check it after consuming their rolls.
func is_cleared(x: float, z: float) -> bool:
	if not _bb.has_point(Vector2(x, z)):
		return false
	cleared_checks += 1
	var f := frame(x, z)
	for rc in _rects:
		if rc.has_point(f):
			return true
	for c in _circles:
		if (x - c.x) * (x - c.x) + (z - c.y) * (z - c.y) < c.z * c.z:
			return true
	var segs = _seg_cells.get(Vector2i(floori(x / SEG_CELL), floori(z / SEG_CELL)))
	if segs != null:
		var p := Vector2(x, z)
		for sg: Array in segs:
			var a: Vector2 = sg[0]
			var b: Vector2 = sg[1]
			var ab := b - a
			var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
			var hh: float = sg[2]
			if p.distance_squared_to(a + ab * t) < hh * hh:
				return true
	return false


## Clears the lidar canopy where the outpost cut the trees (terrain far-forest tint, snow depth / shelter).
## The forest and plants keep the ORIGINAL canopy (their density rolls depend on it).
func patch_canopy(img: Image) -> int:
	var n := 0
	var half := img.get_width() / 2
	for py in range(maxi(0, int(_bb.position.y) + half), mini(img.get_height(), int(_bb.end.y) + half + 1)):
		for px in range(maxi(0, int(_bb.position.x) + half), mini(img.get_width(), int(_bb.end.x) + half + 1)):
			if is_cleared(float(px - half) + 0.5, float(py - half) + 0.5):
				img.set_pixel(px, py, Color(0, 0, 0))
				n += 1
	return n


# ---------------------------------------------------------------- grading
## Grades the strip to one straight profile and every pad to a level (buildings) or a gently clamped plane
## (hardstanding), blending to the untouched terrain over each feature's fall-off. Targets come from the original
## heights, so the result does not depend on order or on anything built later. Heights are written once at the end.
func grade(terrain: Terrain3D, slice: Callable = Callable()) -> void:
	var data := terrain.data
	var st: Dictionary = site["strip"]
	var gs0 := float(st["grade_s"][0])
	var gs1 := float(st["grade_s"][1])
	var gh := float(st["grade_half"])
	var fall := float(st["fall"])
	var end_fall := float(st["end_fall"])
	# straight least-squares profile of the centre band
	var sx := 0.0; var sy := 0.0; var sxx := 0.0; var sxy := 0.0; var n := 0.0
	var s := gs0
	while s <= gs1:
		for d in [-10.0, 0.0, 10.0]:
			var p := world_xz(s, d)
			var y: float = data.get_height(Vector3(p.x, 0, p.y))
			if is_nan(y):
				continue
			sx += s; sy += y; sxx += s * s; sxy += s * y; n += 1.0
		s += 5.0
	var ka := (n * sxy - sx * sy) / maxf(n * sxx - sx * sx, 1e-6)
	strip_k = Vector2(ka, (sy - ka * sx) / maxf(n, 1.0))
	# pad targets
	pad_level.clear()
	for pd: Dictionary in site["pads"]:
		pad_level[pd["id"]] = _pad_plane(data, pd)
	var heights := {}   # Vector2i vertex -> graded height
	var rows := 0
	# strip
	for v in _vertices_in(gs0 - end_fall, gs1 + end_fall, -gh - fall, gh + fall):
		var f := frame(float(v.x), float(v.y))
		var out := maxf(maxf(gs0 - f.x, f.x - gs1), 0.0)
		var w := (1.0 - smoothstep(gh, gh + fall, absf(f.y))) * (1.0 - smoothstep(0.0, end_fall, out))
		if w <= 0.0:
			continue
		var h0: float = data.get_height(Vector3(v.x, 0, v.y))
		if is_nan(h0):
			continue
		heights[v] = lerpf(h0, strip_k.x * clampf(f.x, gs0, gs1) + strip_k.y, w) + _berm(f)
		rows += 1
		if slice.is_valid() and rows % 6000 == 0:
			await slice.call()
	# pads: a vertex inside a pad (plus margin) takes that pad's level outright, later pads winning (buildings are
	# listed after the hardstanding they stand on); a vertex in fall-offs only takes the weighted blend of the pads
	# around it, so one pad's bank never tilts a neighbour's floor (order independent outside the cores)
	var core := {}   # vertex -> target
	var blend := {}   # vertex -> Vector3(sum w*y, sum w, max w)
	for pd: Dictionary in site["pads"]:
		var s0 := float(pd["s"][0]) - float(pd["margin"])
		var s1 := float(pd["s"][1]) + float(pd["margin"])
		var d0 := float(pd["d"][0]) - float(pd["margin"])
		var d1 := float(pd["d"][1]) + float(pd["margin"])
		var pf := float(pd["fall"])
		var pl: Vector4 = pad_level[pd["id"]]
		var sc := (float(pd["s"][0]) + float(pd["s"][1])) * 0.5
		var dc := (float(pd["d"][0]) + float(pd["d"][1])) * 0.5
		for v in _vertices_in(s0 - pf, s1 + pf, d0 - pf, d1 + pf):
			var f := frame(float(v.x), float(v.y))
			var target := pl.x + pl.y * (clampf(f.x, s0, s1) - sc) + pl.z * (clampf(f.y, d0, d1) - dc)
			var ds := maxf(maxf(s0 - f.x, f.x - s1), 0.0)
			var dd := maxf(maxf(d0 - f.y, f.y - d1), 0.0)
			if ds <= 0.0 and dd <= 0.0:
				core[v] = target
				continue
			var w := 1.0 - smoothstep(0.0, pf, sqrt(ds * ds + dd * dd))
			if w <= 0.0:
				continue
			var acc: Vector3 = blend.get(v, Vector3.ZERO)
			blend[v] = Vector3(acc.x + w * target, acc.y + w, maxf(acc.z, w))
			rows += 1
			if slice.is_valid() and rows % 6000 == 0:
				await slice.call()
	for v: Vector2i in blend:
		if core.has(v):
			continue
		var acc: Vector3 = blend[v]
		var h0: float = heights.get(v, data.get_height(Vector3(v.x, 0, v.y)))
		if not is_nan(h0):
			heights[v] = lerpf(h0, acc.x / acc.y, acc.z)
	for v: Vector2i in core:
		heights[v] = core[v]
	for v: Vector2i in heights:
		data.set_height(Vector3(v.x, 0, v.y), heights[v])
	graded_vertices = heights.size()
	data.update_maps(Terrain3DRegion.TYPE_HEIGHT, true, false)
	print("OUTPOST_GRADE vertices ", graded_vertices, " strip ", strip_k, " pads ", pad_level.size())


## Benches every track into the slope: a level cross-section on a profile smoothed along the track (sigma 5 m),
## blended back to the terrain 4 m beyond the edge. Fixes the tilted ribbon on side slopes and the steps where the
## routed line crosses small banks. Run after set_track_trim (the hamlet end is trimmed clear of the cabins), before
## the forest. Water is never graded (the river crossing stays the ice's).
func grade_tracks(terrain: Terrain3D, water: Image, slice: Callable = Callable()) -> void:
	var data := terrain.data
	var best := {}   # vertex -> Vector2(distance, target)
	var n_done := 0
	for t: Dictionary in tracks:
		var pts: PackedVector2Array = t["points"]
		var hw := float(t["width"]) * 0.5 + 1.0
		var reach := hw + 4.0
		var smp: Array[Vector2] = []
		for i in range(pts.size() - 1):
			var nseg := maxi(1, int(ceil(pts[i].distance_to(pts[i + 1]))))
			for k in nseg:
				smp.append(pts[i].lerp(pts[i + 1], float(k) / float(nseg)))
		smp.append(pts[pts.size() - 1])
		var raw: Array[float] = []
		for q in smp:
			raw.append(float(data.get_height(Vector3(q.x, 0, q.y))))
		# wet runs longer than 12 m are the river (crossed on its ice, never graded); shorter ones are creeks the
		# bench fills over, a culvert in effect, instead of stepping down their banks
		var river: Array[bool] = []
		river.resize(smp.size())
		var i0 := 0
		while i0 < smp.size():
			if not _wet(water, smp[i0], 0.0):
				river[i0] = false; i0 += 1; continue
			var i1 := i0
			while i1 < smp.size() and _wet(water, smp[i1], 0.0): i1 += 1
			for k in range(i0, i1): river[k] = (i1 - i0) > 12
			i0 = i1
		var prof: Array[float] = []
		for i in smp.size():
			var sw := 0.0
			var sy := 0.0
			for j in range(maxi(0, i - 12), mini(smp.size(), i + 13)):
				if is_nan(raw[j]) or river[j]:
					continue
				var wt := exp(-0.5 * pow(float(j - i) / 5.0, 2.0))
				sw += wt
				sy += wt * raw[j]
			prof.append(sy / sw if sw > 0.0 else raw[i])
		# W25 S7: where the track meets the main road it takes the road's (already benched) height and ramps away
		var pin: Array[bool] = []
		for i in smp.size():
			var on_road: bool = road_near.is_valid() and bool(road_near.call(smp[i].x, smp[i].y, ROAD_KEEP))
			pin.append(on_road and not is_nan(raw[i]))
			if pin[i]: prof[i] = raw[i]
		# then hold a drivable grade (14 deg) both ways: the bench cuts the creek banks rather than stepping over them
		var gmax := tan(deg_to_rad(14.0))
		for _pass in 2:
			for i in range(1, prof.size()):
				if pin[i]: continue
				var dsf := smp[i].distance_to(smp[i - 1]) * gmax
				prof[i] = clampf(prof[i], prof[i - 1] - dsf, prof[i - 1] + dsf)
			for i in range(prof.size() - 2, -1, -1):
				if pin[i]: continue
				var dsb := smp[i].distance_to(smp[i + 1]) * gmax
				prof[i] = clampf(prof[i], prof[i + 1] - dsb, prof[i + 1] + dsb)
		for i in range(smp.size() - 1):
			var a := smp[i]
			var b := smp[i + 1]
			var ab := b - a
			for z in range(floori(minf(a.y, b.y) - reach), ceili(maxf(a.y, b.y) + reach) + 1):
				for x in range(floori(minf(a.x, b.x) - reach), ceili(maxf(a.x, b.x) + reach) + 1):
					var pv := Vector2(x, z)
					var u := clampf((pv - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
					var dist := pv.distance_to(a + ab * u)
					if dist > reach:
						continue
					var v := Vector2i(x, z)
					if road_near.is_valid() and road_near.call(float(x), float(z), ROAD_KEEP):
						continue
					var cur: Vector3 = best.get(v, Vector3(INF, 0.0, 0.0))
					if dist < cur.x:
						best[v] = Vector3(dist, lerpf(prof[i], prof[i + 1], u), 1.0 if (river[i] or river[i + 1]) else 0.0)
			n_done += 1
			if slice.is_valid() and n_done % 300 == 0:
				await slice.call()
		for v: Vector2i in best.keys():
			var e: Vector3 = best[v]
			if e.x == INF or e.z > 0.5:
				best.erase(v)
				continue
			var h0: float = data.get_height(Vector3(v.x, 0, v.y))
			if is_nan(h0):
				best.erase(v)
				continue
			data.set_height(Vector3(v.x, 0, v.y), lerpf(h0, e.y, 1.0 - smoothstep(hw, reach, e.x)))
			track_graded += 1
		best.clear()
	data.update_maps(Terrain3DRegion.TYPE_HEIGHT, true, false)
	print("OUTPOST_TRACK_GRADE vertices ", track_graded)


## Plough berms along both runway edges (what makes a white field read as a strip from the overlook and the air),
## left open where the apron taxi gap meets the strip.
func _berm(f: Vector2) -> float:
	var st: Dictionary = site["strip"]
	if f.x < float(st["s"][0]) or f.x > float(st["s"][1]):
		return 0.0
	if f.y > 0.0 and f.x > 226.0 and f.x < 324.0:
		return 0.0
	var ends := smoothstep(float(st["s"][0]), float(st["s"][0]) + 8.0, f.x) * (1.0 - smoothstep(float(st["s"][1]) - 8.0, float(st["s"][1]), f.x))
	return 0.75 * ends * exp(-pow((absf(f.y) - 18.5) / 1.5, 2.0))


## Plane about the pad centre: level for buildings (median, so one hump does not lift the floor), a least-squares
## plane clamped to 1.5 % for open hardstanding.
func _pad_plane(data: Terrain3DData, pd: Dictionary) -> Vector4:
	var ys: Array[float] = []
	var sc := (float(pd["s"][0]) + float(pd["s"][1])) * 0.5
	var dc := (float(pd["d"][0]) + float(pd["d"][1])) * 0.5
	var ss := 0.0; var sd := 0.0; var sy := 0.0; var sss := 0.0; var sdd := 0.0; var ssy := 0.0; var sdy := 0.0
	var s := float(pd["s"][0])
	while s <= float(pd["s"][1]) + 0.01:
		var d := float(pd["d"][0])
		while d <= float(pd["d"][1]) + 0.01:
			var p := world_xz(s, d)
			var y: float = data.get_height(Vector3(p.x, 0, p.y))
			if not is_nan(y):
				ys.append(y)
				var a := s - sc
				var b := d - dc
				ss += a; sd += b; sy += y; sss += a * a; sdd += b * b; ssy += a * y; sdy += b * y
			d += 2.0
		s += 2.0
	if ys.is_empty():
		return Vector4.ZERO
	ys.sort()
	if String(pd["mode"]) == "level":
		return Vector4(ys[ys.size() / 2], 0.0, 0.0, 0.0)
	var n := float(ys.size())
	# centred grid: cross terms vanish, so each slope is its own 1-D fit
	var gs := clampf((ssy - ss * sy / n) / maxf(sss - ss * ss / n, 1e-6), -0.015, 0.015)
	var gd := clampf((sdy - sd * sy / n) / maxf(sdd - sd * sd / n, 1e-6), -0.015, 0.015)
	return Vector4(sy / n, gs, gd, 0.0)


## Integer terrain vertices whose frame coordinates fall in [s0,s1] x [d0,d1] (world bbox, then frame test).
func _vertices_in(s0: float, s1: float, d0: float, d1: float) -> Array[Vector2i]:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for c in [Vector2(s0, d0), Vector2(s1, d0), Vector2(s0, d1), Vector2(s1, d1)]:
		var p := world_xz(c.x, c.y)
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	var out: Array[Vector2i] = []
	for z in range(floori(lo.y), ceili(hi.y) + 1):
		for x in range(floori(lo.x), ceili(hi.x) + 1):
			var f := frame(float(x), float(z))
			if f.x >= s0 and f.x <= s1 and f.y >= d0 and f.y <= d1:
				out.append(Vector2i(x, z))
	return out


# ---------------------------------------------------------------- models (O2)
const MODEL_DIR := "res://assets/outpost/"
static var _shared: Dictionary = {}


func _model(id: String) -> Node3D:
	var path := MODEL_DIR + id + ".glb"
	if not ResourceLoader.exists(path):
		return null
	return (load(path) as PackedScene).instantiate() as Node3D


## World yaw that turns a model's +Z front toward `front` ("-d" apron side, "+d", "+s", "-s").
func front_yaw(front: String) -> float:
	var f := -E
	match front:
		"+d": f = E
		"+s": f = U
		"-s": f = -U
	return atan2(f.x, f.y)


func _place_model(id: String, pos: Vector3, front: String) -> bool:
	var m := _model(id)
	if m == null:
		return false
	m.name = "Model_" + id
	m.position = pos
	m.rotation.y = front_yaw(front)
	add_child(m)
	_skin(m, 1500.0)
	_prop_colliders(id, pos, m.rotation.y)
	return true


## Manifest buildings that are enterable (OutpostHQ); W19c adds the two field-hospital tents.
const INTERIOR_IDS := ["hq", "hangar", "bar1", "bar2", "med1", "med2", "mess", "garage"]


func _build_tower(pos: Vector3, front: String) -> bool:
	var mdl := _model("atc")
	if mdl == null: return false
	_prop_colliders("", Vector3.ZERO, 0.0)
	var e: Variant = _manifest.get("atc")
	if not e is Dictionary or not (e as Dictionary).has("surfaces"):
		mdl.free()
		return false
	_skin(mdl, 1500.0)
	tower = OutpostTower.new()
	tower.name = "ATC"
	add_child(tower)
	tower.setup(e, mdl, pos, front_yaw(front))
	return true


func _build_hq(pos: Vector3, front: String, id := "hq") -> bool:
	var mdl := _model(id)
	if mdl == null:
		return false
	_prop_colliders("", Vector3.ZERO, 0.0)   # loads the manifest
	var e: Variant = _manifest.get(id)
	if not e is Dictionary or not (e as Dictionary).has("walls"):
		mdl.free()
		return false
	_skin(mdl, 1500.0)
	var bi := OutpostHQ.new()
	bi.name = id.to_upper()
	bi.building_id = id
	add_child(bi)
	bi.setup(e, mdl, pos, front_yaw(front))
	if id in ["hq", "bar1", "bar2", "mess", "garage"] and not OS.get_cmdline_user_args().has("occl=0"):
		BuildingOccluder.make_outpost(bi, e)   # PF7b: walls hide the camp / forest behind them
	_prop_colliders(id, pos, front_yaw(front))   # the crates outside
	interiors.append(bi)
	if id == "hq": hq = bi
	if id == "hangar": hangar = bi
	return true


# ---------------------------------------------------------------- population (O5)
## The camp's garrison: soldiers, with medics around the field hospital. Position-hashed, so the same body is the
## same person every time it is materialised. Within ~260 m of the compound centre only.
func outfit_at(x: float, z: float) -> String:
	var f := frame(x, z)
	if Vector2(f.x - 240.0, f.y - 70.0).length() > 260.0:
		return ""
	var hsh := absf(sin(x * 12.9898 + z * 78.233) * 43758.5453)
	hsh -= floorf(hsh)
	var near_med := Vector2(f.x - 164.0, f.y - 108.0).length() < 45.0
	return "medic" if hsh < (0.55 if near_med else 0.15) else "soldier"


## W18 O6: named places. Walking into one the first time puts its name on screen (TLD's location card).
## Camp centre = the compound (frame 240, 70), radius about the fence line; the radar hut on its knoll.
func landmarks() -> Array:
	var out: Array = []
	out.append({"id": "northwind", "name": "Camp Northwind", "sub": "Airfield  •  abandoned", "pos": world_xz(240.0, 70.0), "r": 105.0})
	var rd: Dictionary = site.get("radar", {})
	if rd.has("pos"):
		out.append({"id": "ridge_radar", "name": "Ridge Radar", "sub": "Northwind  •  the red light", "pos": Vector2(float(rd["pos"][0]), float(rd["pos"][1])), "r": 45.0})
	return out


func radar_pos() -> Vector2:
	var rd: Dictionary = site.get("radar", {})
	return Vector2(float(rd["pos"][0]), float(rd["pos"][1])) if rd.has("pos") else Vector2.INF


## Fixed sleepers (wake on noise / proximity like the town's) placed by room, and a few wanderers on the strip.
func garrison_spots() -> Dictionary:
	var sl: Array[Vector3] = []
	var wd: Array[Vector3] = []
	for bi: OutpostHQ in interiors:
		var fy := bi.floor_y - bi.global_position.y
		var pts: Array = {"hq": [Vector3(1.5, 0, -4.8), Vector3(-2.5, 0, 2.5), Vector3(-11.5, 0, -2.0), Vector3(10.6, 0, -3.2)],
			"hangar": [Vector3(3.5, 0, -2.0), Vector3(-9.5, 0, 4.5)],
			"bar1": [Vector3(-6.7, 0, -1.4), Vector3(4.8, 0, 0.6)],
			"mess": [Vector3(-1.5, 0, -5.3), Vector3(-5.4, 0, 2.8)],
			"bar2": [Vector3(-7.6, 0, -0.6), Vector3(7.4, 0, 0.4), Vector3(1.0, 0, 0.8)],
			"garage": [Vector3(3.2, 0, -2.4), Vector3(-6.2, 0, 4.2)]}.get(bi.building_id, [])
		for q: Vector3 in pts:
			sl.append(bi.to_global(Vector3(q.x, fy, q.z)))
	for sd: Array in [[150.0, 88.0], [180.0, 112.0], [172.0, 126.0], [396.0, 36.0], [388.0, 52.0], [54.0, 30.0]]:   # med lines, convoy, wreck
		var p := world_xz(sd[0], sd[1])
		sl.append(Vector3(p.x, terrain_ref.data.get_height(Vector3(p.x, 0, p.y)), p.y))
	for sd: Array in [[60.0, 0.0], [140.0, -8.0], [210.0, 6.0], [262.0, 50.0], [300.0, 70.0], [330.0, 104.0], [120.0, 60.0], [360.0, 20.0]]:
		var p := world_xz(sd[0], sd[1])
		wd.append(Vector3(p.x, terrain_ref.data.get_height(Vector3(p.x, 0, p.y)), p.y))
	return {"sleepers": sl, "wanderers": wd}


## Crates and barrels baked into a model are solid: their footprints come from the generator's manifest.
static var _manifest: Dictionary = {}
func _prop_colliders(id: String, pos: Vector3, yw: float) -> void:
	if _manifest.is_empty():
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(MODEL_DIR + "manifest.json"))
		_manifest = v if v is Dictionary else {"_": true}
	var e: Variant = _manifest.get(id)
	if not e is Dictionary:
		return
	var bs := Basis(Vector3.UP, yw)
	for pr: Array in (e as Dictionary).get("props", []):
		var c := pos + bs * Vector3(float(pr[0]), 0.0, float(pr[1]))
		var t := OutpostBlock.new()
		t.name = "Prop_%d" % blocks.size()
		t.setup(id + "_prop", c, yw, Vector2(float(pr[2]), float(pr[3])), float(pr[4]))
		add_child(t)
		blocks.append(t)
		prop_tiles += 1


## The kit's four material slots -> one shared material each (one albedo + one normal for the whole outpost).
static func shared_material(slot: String) -> Material:
	if _shared.has(slot):
		return _shared[slot]
	var m := StandardMaterial3D.new()
	match slot:
		"Trim":
			m.albedo_texture = load(MODEL_DIR + "outpost_trim_alb.png")
			m.normal_enabled = true
			m.normal_texture = load(MODEL_DIR + "outpost_trim_nrm.png")
			m.normal_scale = 0.8
			m.roughness = 0.82
			m.metallic_specular = 0.35
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC   # corrugation at grazing angles
		"TrimIn":   # the same sheet seen from inside a shell: dusty, matte, corrugation read in shading not stripes
			var sm := ShaderMaterial.new()
			sm.shader = preload("res://world/shaders/outpost_trim_inner.gdshader")
			sm.set_shader_parameter("alb", load(MODEL_DIR + "outpost_trim_alb.png"))
			sm.set_shader_parameter("nrm", load(MODEL_DIR + "outpost_trim_nrm.png"))
			_shared[slot] = sm
			return sm
		"Snow":
			m.albedo_texture = load("res://assets/environment_detail/textures/powder_alb.png")
			m.normal_enabled = true
			m.normal_texture = load("res://assets/environment_detail/textures/powder_nrm.png")
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3(0.35, 0.35, 0.35)
			m.albedo_color = Color(0.97, 0.98, 1.0)
			m.roughness = 0.9
		"Glass":
			m.albedo_color = Color(0.10, 0.13, 0.15)
			m.roughness = 0.12
			m.metallic = 0.4
		"Radome":
			m.albedo_color = Color(0.86, 0.86, 0.83)
			m.roughness = 0.6
		"CanvasIn":   # tent canvas from inside: matte, own ambient, daylight glows through it (OutpostHQ.update_light)
			var sc := ShaderMaterial.new()
			sc.shader = preload("res://world/shaders/outpost_trim_inner.gdshader")
			sc.set_shader_parameter("alb", load(MODEL_DIR + "outpost_trim_alb.png"))
			sc.set_shader_parameter("nrm", load(MODEL_DIR + "outpost_trim_nrm.png"))
			sc.set_shader_parameter("tone", 0.78)
			sc.set_shader_parameter("stripe_keep", 0.75)
			_shared[slot] = sc
			return sc
		"Blood":   # dried, soaked into plywood: dark, matte
			m.albedo_color = Color(0.17, 0.025, 0.02)
			m.roughness = 0.82
			m.metallic_specular = 0.25
		"Steel":   # painted / aluminium tube frames
			m.albedo_color = Color(0.42, 0.44, 0.44)
			m.roughness = 0.55
			m.metallic = 0.35
		"CabGlass":   # the tower cab: clear glass with a faint sky sheen; transparent, so it casts no shadow (sun in the cab)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = Color(0.55, 0.62, 0.68, 0.16)
			m.roughness = 0.05
			m.metallic_specular = 0.7
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"Paper", "PaperB":   # litter: aged, dim, matte (pure white sheets glowed against the floor)
			m.albedo_color = Color(0.50, 0.49, 0.45) if slot == "Paper" else Color(0.46, 0.42, 0.33)
			m.roughness = 0.95
			m.metallic_specular = 0.1
		"CabCeil":   # ATC cab ceiling: charcoal acoustic tile (cabs are dark overhead so the glass doesn't mirror the room)
			m.albedo_texture = load("res://assets/clinic/clinic_plaster.png")
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3(1.4, 1.4, 1.4)
			m.albedo_color = Color(0.27, 0.275, 0.28)
			m.roughness = 0.97
			m.metallic_specular = 0.08
		"CabSill":   # cab sills, dado bands, troffers: worn grey-green paint (W19f: CC0 PaintedMetal006, chips + rust)
			m.albedo_texture = load("res://assets/cc0/paint_worn_alb.png")
			m.normal_enabled = true
			m.normal_texture = load("res://assets/cc0/paint_worn_nrm.png")
			m.normal_scale = 0.5
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3(0.7, 0.7, 0.7)
			m.albedo_color = Color(0.44, 0.47, 0.43)
			m.roughness = 0.8
			m.metallic_specular = 0.3
		"Interior":   # W19f: CC0 painted plaster (PaintedPlaster017 + 006 stains, painterly-filtered)
			m.albedo_texture = load("res://assets/cc0/plaster_alb.png")
			m.normal_enabled = true
			m.normal_texture = load("res://assets/cc0/plaster_nrm.png")
			m.normal_scale = 0.6
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3(0.4, 0.4, 0.4)
			m.albedo_color = Color(0.92, 0.97, 0.88)   # institutional pale green
			m.roughness = 0.92
			m.metallic_specular = 0.18   # matte distemper: at grazing angles the probe's reflection drew dark smeared bands
		"Floor":   # W19f: weathered planks (CC0 WoodFloor043, dulled) - barracks, tents' decks, table tops
			m.albedo_texture = load("res://assets/cc0/planks_alb.png")
			m.normal_enabled = true
			m.normal_texture = load("res://assets/cc0/planks_nrm.png")
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3(0.45, 0.45, 0.45)
			m.albedo_color = Color(1.05, 0.98, 0.9)
			m.roughness = 0.88
			m.metallic_specular = 0.3
		"Map":
			m.albedo_texture = load(MODEL_DIR + "hq_map.png")
			m.roughness = 0.95
		"AtcPrint":
			m.albedo_texture = load(MODEL_DIR + "atc_print.png")
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			m.roughness = 0.87
		"HangarPrint":
			m.albedo_texture = load(MODEL_DIR + "hangar_print.png")
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			m.roughness = 0.91
		"HangarDeck":
			m.albedo_texture = load(MODEL_DIR + "hangar_deck_alb.png")
			m.normal_enabled = true
			m.normal_texture = load(MODEL_DIR + "hangar_deck_nrm.png")
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			m.metallic = 0.32
			m.roughness = 0.79
		"Ice":
			m.albedo_color = Color(0.56, 0.64, 0.70)
			m.roughness = 0.05
			m.metallic_specular = 0.9
		"Beacon":
			m.albedo_color = Color(0.5, 0.05, 0.03)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.12, 0.05)
			m.emission_energy_multiplier = 0.0
		"Olive":   # W19f: olive-drab paint, chipped to primer, a little rust (CC0 PaintedMetal006 recoloured)
			m.albedo_texture = load("res://assets/cc0/paint_worn_alb.png")
			m.normal_enabled = true
			m.normal_texture = load("res://assets/cc0/paint_worn_nrm.png")
			m.normal_scale = 0.5
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3(0.9, 0.9, 0.9)
			m.albedo_color = Color(0.34, 0.37, 0.28)
			m.roughness = 0.8
		"Wood":   # W19g: warm varnished pine - benches, tables, footlockers, exposed joists (TLD rooms are warm wood)
			m.albedo_texture = load("res://assets/cc0/wood_warm_alb.png")
			m.normal_enabled = true
			m.normal_texture = load("res://assets/cc0/planks_nrm.png")
			m.normal_scale = 0.5
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3(0.7, 0.7, 0.7)
			m.albedo_color = Color(1.15, 1.05, 0.95)
			m.roughness = 0.7
		"Beam":   # W19h: exposed joists. Lit only from below by the room's bounce, which Godot has no term for:
			# their undersides read near-black against the plaster (TLD's rafters are warm-lit). A grain-textured
			# emission that OutpostHQ.update_light scales with the room ambient stands in for the bounce.
			m.albedo_texture = load("res://assets/cc0/wood_warm_alb.png")
			m.normal_enabled = true
			m.normal_texture = load("res://assets/cc0/planks_nrm.png")
			m.normal_scale = 0.5
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3(0.7, 0.7, 0.7)
			m.albedo_color = Color(1.1, 1.0, 0.9)
			m.roughness = 0.75
			m.emission_enabled = true
			m.emission_texture = load("res://assets/cc0/wood_warm_alb.png")
			m.emission = Color(1.0, 0.85, 0.7)
			m.emission_energy_multiplier = 0.0
		"ConcFloor":   # W19j: the motor pool's power-floated concrete (CC0 Concrete047A, painterly)
			m.albedo_texture = load("res://assets/cc0/concfloor_alb.png")
			m.normal_enabled = true
			m.normal_texture = load("res://assets/cc0/concfloor_nrm.png")
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3(0.25, 0.25, 0.25)
			m.roughness = 0.85
		"Oil":   # oil / coolant stains: dark, a little gloss
			m.albedo_color = Color(0.035, 0.032, 0.03)
			m.roughness = 0.3
			m.metallic_specular = 0.6
		"Felt":   # W19h: the rec room's ping-pong table top, worn dark green
			m.albedo_texture = load("res://assets/cc0/plaster_alb.png")
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3(1.5, 1.5, 1.5)
			m.albedo_color = Color(0.13, 0.27, 0.17)
			m.roughness = 0.9
		"Blue":   # W19g accents: tins, blankets, books, mugs
			m.albedo_color = Color(0.2, 0.26, 0.36)   # wool / enamel blue (0.16,0.25,0.42 read as toy blue)
			m.roughness = 0.75
		"BottleG":   # dark green bottle glass
			m.albedo_color = Color(0.08, 0.17, 0.11)
			m.roughness = 0.15
			m.metallic_specular = 0.7
		"Rug":   # W19g: trade-blanket rug (procedural), UV-mapped
			m.albedo_texture = load("res://assets/cc0/rug_alb.png")
			m.roughness = 0.97
			m.metallic_specular = 0.1
		"Lino":   # W19f: 30 cm vinyl tiles, oatmeal with dark accent tiles, chip mottle, scuffs (offices, mess, cab)
			m.albedo_texture = load("res://assets/cc0/lino_alb.png")
			m.normal_enabled = true
			m.normal_texture = load("res://assets/cc0/lino_nrm.png")
			m.normal_scale = 0.6
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3(1.0 / 2.4, 1.0 / 2.4, 1.0 / 2.4)
			m.albedo_color = Color(0.92, 0.92, 0.9)
			m.roughness = 0.62
			m.metallic_specular = 0.4
		"Yellow":
			m.albedo_color = Color(0.58, 0.45, 0.17)   # faded highway-yellow under grime
			m.roughness = 0.8
		"White":
			m.albedo_color = Color(0.78, 0.78, 0.74)
			m.roughness = 0.6
		"Red":
			m.albedo_color = Color(0.48, 0.09, 0.07)
			m.roughness = 0.7
		"Rubber":
			m.albedo_color = Color(0.05, 0.05, 0.05)
			m.roughness = 0.95
		_:
			m.albedo_color = Color(0.02, 0.02, 0.02)
			m.roughness = 1.0
	_shared[slot] = m
	return m


## The radar's obstruction light still blinks: a red point on the ridge at night, seen from the lookout.
func _process(delta: float) -> void:
	if not _shared.has("Beacon"):
		return
	_beacon_t += delta
	var on := beacon_force or fmod(_beacon_t, 1.6) < 0.35
	(_shared["Beacon"] as StandardMaterial3D).emission_energy_multiplier = 9.0 if on else 0.0
	if beacon != null:
		_seen_t -= delta
		if _seen_t <= 0.0:
			_seen_t = 0.5
			_seen = _beacon_seen()
		beacon.visible = on and _seen and (sun_down() or beacon_force)


var terrain_ref: Terrain3D
var _seen := true
var _seen_t := 0.0
## Terrain occlusion for the depth-test-free beacon: 48 height samples from the camera (ridges hide it).
func _beacon_seen() -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null or terrain_ref == null or terrain_ref.data == null:
		return true
	var a := cam.global_position
	var b := beacon.global_position
	for i in range(1, 48):
		var q := a.lerp(b, float(i) / 48.0)
		var h: float = terrain_ref.data.get_height(q)
		if not is_nan(h) and h > q.y:
			return false
	return true


## The billboard only reads (and only should) in low light; by day the lamp body is enough.
var clock_hour := Callable()
func sun_down() -> bool:
	if not clock_hour.is_valid():
		return true
	var h: float = clock_hour.call()
	return h < 7.5 or h > 17.5


func _skin(n: Node, vis_end: float) -> void:
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var sm := mi.mesh.surface_get_material(i)
			mi.set_surface_override_material(i, shared_material(sm.resource_name if sm != null else ""))
		mi.visibility_range_end = vis_end
		mi.visibility_range_end_margin = 40.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


# ---------------------------------------------------------------- graybox build
func _mat(key: String, c: Color, rough := 0.95) -> StandardMaterial3D:
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		_mats[key] = m
	return _mats[key]


func _place(mesh: Mesh, pos: Vector3, basis: Basis, mat: Material, vis_end := 1400.0, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = Transform3D(basis, pos)
	mi.material_override = mat
	mi.visibility_range_end = vis_end
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _box(size: Vector3, centre: Vector3, mat: Material, extra_yaw := 0.0, vis_end := 1400.0) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _place(bm, centre, Basis(Vector3.UP, yaw + extra_yaw), mat, vis_end)


## Ground under a block: the graded pad level, or the lowest terrain under its corners (vehicles, wreck).
func _base_y(terrain: Terrain3D, b: Dictionary) -> float:
	if pad_level.has(b["id"]):
		return (pad_level[b["id"]] as Vector4).x
	var lo := INF
	for s in [float(b["s"][0]), float(b["s"][1])]:
		for d in [float(b["d"][0]), float(b["d"][1])]:
			var p := world_xz(s, d)
			var h: float = terrain.data.get_height(Vector3(p.x, 0, p.y))
			if not is_nan(h):
				lo = minf(lo, h)
	return 0.0 if lo == INF else lo


func _add_tiles(id: String, s0: float, s1: float, d0: float, d1: float, y: float, h: float) -> void:
	var ns := maxi(1, int(ceil((s1 - s0) / TILE)))
	var nd := maxi(1, int(ceil((d1 - d0) / TILE)))
	var ls := (s1 - s0) / float(ns)
	var ld := (d1 - d0) / float(nd)
	for i in ns:
		for j in nd:
			var c := world_xz(s0 + ls * (float(i) + 0.5), d0 + ld * (float(j) + 0.5))
			var t := OutpostBlock.new()
			t.name = "Tile_%s_%d_%d" % [id, i, j]
			t.setup(id, Vector3(c.x, y, c.y), yaw, Vector2(ls * 0.5, ld * 0.5), h)
			add_child(t)
			blocks.append(t)


func build(terrain: Terrain3D, water: Image = null) -> void:
	terrain_ref = terrain
	var snow := _mat("snow", Color(0.86, 0.89, 0.93), 0.9)
	var wall := {"bldg": _mat("olive", Color(0.45, 0.47, 0.38)), "tent": _mat("canvas", Color(0.66, 0.66, 0.56)),
		"veh": _mat("olive_dark", Color(0.36, 0.38, 0.31)), "wreck": _mat("wreck", Color(0.55, 0.50, 0.40))}
	var steel := _mat("steel", Color(0.50, 0.52, 0.54), 0.7)
	var glass := _mat("glass", Color(0.12, 0.16, 0.18), 0.25)
	for b: Dictionary in site["blocks"]:
		var id := String(b["id"])
		var s0 := float(b["s"][0]); var s1 := float(b["s"][1]); var d0 := float(b["d"][0]); var d1 := float(b["d"][1])
		var h := float(b["h"])
		var y := _base_y(terrain, b)
		var c2 := world_xz((s0 + s1) * 0.5, (d0 + d1) * 0.5)
		var ls := s1 - s0
		var ld := d1 - d0
		if id in INTERIOR_IDS and _build_hq(Vector3(c2.x, y, c2.y), String(b.get("front", "-d")), id):
			continue
		if id == "atc" and _build_tower(Vector3(c2.x, y, c2.y), String(b.get("front", "-d"))):
			var nb := blocks.size()
			_add_tiles(id, s0, s1, d0, d1, y, h)   # the plinth: zombies, bullets, the player at ground level
			for t2: OutpostBlock in blocks.slice(nb):
				t2.pass_over = tower
			continue
		if _place_model(id, Vector3(c2.x, y, c2.y), String(b.get("front", "-d"))):
			var dc := (d0 + d1) * 0.5
			var sc := (s0 + s1) * 0.5
			match id:   # vehicles: solid only where the bodies are (model z = -d)
				"convoy":   # W19i: the trucks are the vehicle kit's, parked where the box trucks stood (cab toward +x)
					var cm: Node3D = get_node_or_null("Model_convoy")
					if cm != null:
						for v: Array in [["deuce", Vector3(-4.6, 0, 0), 0.0], ["ambulance", Vector3(6.0, 0, 0.2), 0.06]]:
							var vi := VehicleKit.instance(String(v[0]))
							if vi != null:
								cm.add_child(vi); vi.position = v[1]; vi.rotation.y = float(v[2])
					_add_tiles(id, sc - 8.6, sc + 0.4, dc - 1.2, dc + 1.2, y, 2.6)
					_add_tiles(id + "_amb", sc + 2.2, sc + 10.0, dc - 1.2, dc + 1.2, y, 3.0)
				"grader":   # W19j: kit grader (front at +x)
					var gm: Node3D = get_node_or_null("Model_grader")
					var gv := VehicleKit.instance("grader")
					if gm != null and gv != null: gm.add_child(gv)
					_add_tiles(id, sc - 3.8, sc + 4.2, dc - 1.4, dc + 1.4, y, 2.8)
				"wreck":   # W19j: kit bush plane C-GNWD (nose +x), down in the debris trail
					var wm2: Node3D = get_node_or_null("Model_wreck")
					var pv := VehicleKit.instance("bushplane")
					if wm2 != null and pv != null: wm2.add_child(pv)
					_add_tiles(id, sc - 5.0, sc + 3.6, dc - 0.8, dc + 0.8, y, 1.8)
				_:
					_add_tiles(id, s0, s1, d0, d1, y, h)
			continue
		match id:
			"hangar":
				# arched: a 28 m chord, 9 m rise -> r = (14^2 + 9^2) / 18; the axis runs along d (doors face the apron)
				var r := (ls * ls * 0.25 + h * h) / (2.0 * h)
				var cy := CylinderMesh.new()
				cy.top_radius = r; cy.bottom_radius = r; cy.height = ld; cy.radial_segments = 48
				var axis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5)
				_place(cy, Vector3(c2.x, y + h - r, c2.y), axis, steel)
				_add_tiles(id, s0 + 1.0, s1 - 1.0, d0, d1, y, h)
				continue
			"atc":
				_box(Vector3(ls, h - 2.6, ld), Vector3(c2.x, y + (h - 2.6) * 0.5, c2.y), wall["bldg"])
				_box(Vector3(ls + 1.2, 2.2, ld + 1.2), Vector3(c2.x, y + h - 1.5, c2.y), glass)
				_box(Vector3(ls + 1.6, 0.35, ld + 1.6), Vector3(c2.x, y + h - 0.2, c2.y), snow)
				_add_tiles(id, s0, s1, d0, d1, y, h)
				continue
			"wreck":
				# bush plane on its belly, nosed in, one wing up
				var fus := CylinderMesh.new()
				fus.top_radius = 0.6; fus.bottom_radius = 0.85; fus.height = ls * 0.7
				_place(fus, Vector3(c2.x, y + 0.7, c2.y), Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.RIGHT, 0.12), wall["wreck"])
				var wing := BoxMesh.new(); wing.size = Vector3(1.8, 0.18, ld * 0.95)
				_place(wing, Vector3(c2.x, y + 1.4, c2.y), Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 0.22), wall["wreck"])
				_add_tiles(id, s0 + ls * 0.15, s1 - ls * 0.15, (d0 + d1) * 0.5 - 1.0, (d0 + d1) * 0.5 + 1.0, y, 2.0)
				continue
		var kind := String(b["kind"])
		var wm: Material = wall.get(kind, wall["bldg"])
		if kind == "tent" or id.begins_with("bar") or id == "mess":
			# low walls + gable roof carrying snow (TLD: every roof is snow-loaded)
			var eave := h * (0.5 if kind == "tent" else 0.68)
			_box(Vector3(ls, eave, ld), Vector3(c2.x, y + eave * 0.5, c2.y), wm)
			var pr := PrismMesh.new()
			var ridge_along_s := ls >= ld
			pr.size = Vector3((ld if ridge_along_s else ls) + 0.5, h - eave, (ls if ridge_along_s else ld) + 0.4)
			# prism: triangle in local XY, extruded along Z. Ridge along s -> local Z along U.
			var rb := Basis(Vector3.UP, yaw + (PI * 0.5 if ridge_along_s else 0.0))
			_place(pr, Vector3(c2.x, y + eave + (h - eave) * 0.5, c2.y), rb, snow)
		elif kind == "veh":
			_box(Vector3(ls, h * 0.75, ld), Vector3(c2.x, y + 0.45 + h * 0.375, c2.y), wm)
			_box(Vector3(ls + 0.1, 0.2, ld + 0.1), Vector3(c2.x, y + 0.45 + h * 0.75 + 0.1, c2.y), snow)
		else:
			_box(Vector3(ls, h, ld), Vector3(c2.x, y + h * 0.5, c2.y), wm)
			_box(Vector3(ls + 0.5, 0.3, ld + 0.5), Vector3(c2.x, y + h + 0.15, c2.y), snow)
		_add_tiles(id, s0, s1, d0, d1, y, h)
	_build_strip_surface(terrain)
	_build_fuel(terrain, steel)
	_build_radar(terrain, steel, snow)
	_build_markers(terrain)
	_build_fence(terrain)
	_build_tracks(terrain, water)
	print("OUTPOST_BUILT blocks ", blocks.size(), " tracks ", tracks.size(), " ribbons ", ribbons.size())


func _build_fuel(terrain: Terrain3D, steel: Material) -> void:
	if not pad_level.has("fuel"):
		return
	var y := (pad_level["fuel"] as Vector4).x
	var fc := world_xz(343.0, 78.0)
	if _place_model("fuel", Vector3(fc.x, y, fc.y), "-d"):
		for i in 3:
			_add_tiles("fuel%d" % i, 337.0 + 6.0 * i - 1.6, 337.0 + 6.0 * i + 1.6, 71.0, 85.0, y, 3.6)
		return
	var tank := _mat("fuel", Color(0.55, 0.53, 0.38), 0.8)
	for i in 3:
		var c := world_xz(337.0 + 6.0 * i, 78.0)
		var cy := CylinderMesh.new()
		cy.top_radius = 1.6; cy.bottom_radius = 1.6; cy.height = 16.0
		_place(cy, Vector3(c.x, y + 2.0, c.y), Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5), tank)
		_add_tiles("fuel%d" % i, 337.0 + 6.0 * i - 1.6, 337.0 + 6.0 * i + 1.6, 70.0, 86.0, y, 3.6)
	# earth berm ring (graybox: four low walls)
	var berm := _mat("berm", Color(0.80, 0.83, 0.87), 0.95)
	for side in [[343.0, 64.5, 24.0, 1.0], [343.0, 91.5, 24.0, 1.0], [330.5, 78.0, 1.0, 26.0], [355.5, 78.0, 1.0, 26.0]]:
		var c2 := world_xz(side[0], side[1])
		_box(Vector3(side[2], 1.0, side[3]), Vector3(c2.x, y + 0.4, c2.y), berm)


func _build_radar(terrain: Terrain3D, steel: Material, snow: Material) -> void:
	var rd: Dictionary = site["radar"]
	var p := Vector2(float(rd["pos"][0]), float(rd["pos"][1]))
	var y: float = terrain.data.get_height(Vector3(p.x, 0, p.y))
	if is_nan(y):
		return
	var m := _model("radar")
	if m != null:
		m.position = Vector3(p.x, y - 0.1, p.y)
		m.rotation.y = yaw + 0.3
		add_child(m)
		_skin(m, 4000.0)
		# the light itself: a constant-screen-size billboard (a 0.36 m lamp is sub-pixel from the lookout)
		var q := QuadMesh.new()
		q.size = Vector2(0.022, 0.022)
		var bm := StandardMaterial3D.new()
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		bm.fixed_size = true
		bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		bm.albedo_color = Color(1.0, 0.06, 0.02)
		var g := Gradient.new()   # soft round glow: hot core, red halo, transparent rim
		g.set_color(0, Color(1.0, 0.8, 0.7, 1.0)); g.set_color(1, Color(1.0, 0.1, 0.05, 0.0)); g.add_point(0.22, Color(1.0, 0.25, 0.12, 0.9))
		var gt := GradientTexture2D.new()
		gt.gradient = g; gt.fill = GradientTexture2D.FILL_RADIAL; gt.fill_from = Vector2(0.5, 0.5); gt.fill_to = Vector2(1.0, 0.5); gt.width = 64; gt.height = 64
		bm.albedo_texture = gt
		bm.disable_fog = true   # fog would grey a 770 m point light to nothing
		bm.no_depth_test = true   # a fixed-size billboard 770 m out loses the depth test; occlusion is ours (_beacon_seen)
		beacon = MeshInstance3D.new()
		beacon.name = "RadarBeacon"
		beacon.mesh = q
		beacon.material_override = bm
		beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beacon.position = m.position + Basis(Vector3.UP, m.rotation.y) * Vector3(9.0, 40.75, 4.0)
		add_child(beacon)
		var tr := OutpostBlock.new()
		tr.setup("radar", Vector3(p.x, y, p.y), yaw + 0.3, Vector2(2.4, 2.4), 19.0)
		add_child(tr)
		blocks.append(tr)
		return
	var dome := float(rd.get("dome_d", 12.0)) * 0.5
	var top := float(rd.get("dome_h", 18.0))
	var tower_h := top - dome * 1.6
	_box(Vector3(5.0, tower_h, 5.0), Vector3(p.x, y + tower_h * 0.5, p.y), steel, 0.3, 4000.0)
	var sp := SphereMesh.new()
	sp.radius = dome; sp.height = dome * 2.0; sp.radial_segments = 32; sp.rings = 16
	_place(sp, Vector3(p.x, y + tower_h + dome * 0.6, p.y), Basis(), _mat("radome", Color(0.88, 0.88, 0.85), 0.6), 4000.0)
	var mast := float(rd.get("mast_h", 40.0))
	_box(Vector3(0.7, mast, 0.7), Vector3(p.x + 9.0, y + mast * 0.5, p.y + 4.0), steel, 0.0, 4000.0)
	var hut_c := p + Vector2(-9.0, 6.0)
	var hy: float = terrain.data.get_height(Vector3(hut_c.x, 0, hut_c.y))
	_box(Vector3(6.0, 3.0, 4.0), Vector3(hut_c.x, hy + 1.4, hut_c.y), _mat("olive", Color(0.45, 0.47, 0.38)), 0.3)
	_box(Vector3(6.4, 0.3, 4.4), Vector3(hut_c.x, hy + 3.05, hut_c.y), snow, 0.3)
	for c in [[p, 2.5, 2.5, y, tower_h], [hut_c, 3.0, 2.0, hy, 3.0]]:
		var t := OutpostBlock.new()
		t.setup("radar", Vector3(c[0].x, c[3], c[0].y), yaw + 0.3, Vector2(c[1], c[2]), c[4])
		add_child(t)
		blocks.append(t)


## The runway reads from the air as wind-packed, slightly grey-blue snow between the berms (TLD's frozen lakes do
## the same with tone alone): one draped ribbon, 6 m rows, edges dithered out (no sorting, no hard line).
func _build_strip_surface(terrain: Terrain3D) -> void:
	var st: Dictionary = site["strip"]
	var hw := float(st["half_width"]) + 1.5
	var cols: Array[float] = [-hw, -hw + 2.0, -hw + 4.5, -hw * 0.5, 0.0, hw * 0.5, hw - 4.5, hw - 2.0, hw]
	var stool := SurfaceTool.new()
	stool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: Array = []
	var s := float(st["s"][0]) - 4.0
	while s <= float(st["s"][1]) + 4.01:
		var row: Array = []
		for d in cols:
			var p := world_xz(s, d)
			var y: float = terrain.data.get_height(Vector3(p.x, 0, p.y))
			var edge := 0.85 * (1.0 - smoothstep(hw - 4.5, hw, absf(d)))
			var ends := smoothstep(float(st["s"][0]) - 4.0, float(st["s"][0]) + 6.0, s) * (1.0 - smoothstep(float(st["s"][1]) - 6.0, float(st["s"][1]) + 4.0, s))
			row.append([Vector3(p.x, y + 0.03, p.y), Color(1, 1, 1, edge * ends), Vector2(s, d)])
		rows.append(row)
		s += 6.0
	for i in range(rows.size() - 1):
		for j in range(cols.size() - 1):
			for q: Vector2i in [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i, j + 1), Vector2i(i, j + 1), Vector2i(i + 1, j), Vector2i(i + 1, j + 1)]:
				var e: Array = rows[q.x][q.y]
				stool.set_color(e[1]); stool.set_uv(e[2] * 0.05); stool.set_normal(Vector3.UP)
				stool.add_vertex(e[0])
	var mi := MeshInstance3D.new()
	mi.name = "StripSurface"
	mi.mesh = stool.commit()
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/environment_detail/textures/powder_alb.png")
	m.normal_enabled = true
	m.normal_texture = load("res://assets/environment_detail/textures/powder_nrm.png")
	m.albedo_color = Color(0.88, 0.90, 0.93)
	m.vertex_color_use_as_albedo = true   # white * tint; vertex alpha = edge fade
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
	m.roughness = 0.75
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 2500.0
	add_child(mi)


## Strip edge markers (orange/black posts every 30 m, threshold bars) and the windsock: what makes a snow
## field read as a runway from the overlook.
func _build_markers(terrain: Terrain3D) -> void:
	var post := BoxMesh.new()
	post.size = Vector3(0.22, 1.3, 0.22)
	var xfs: Array[Transform3D] = []
	var st: Dictionary = site["strip"]
	var hw := float(st["half_width"]) + 1.0
	var s := float(st["s"][0])
	while s <= float(st["s"][1]) + 0.01:
		for d in [-hw, hw]:
			var p := world_xz(s, d)
			var h: float = terrain.data.get_height(Vector3(p.x, 0, p.y))
			xfs.append(Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, h + 0.55, p.y)))
		s += 30.0
	for s_end in [float(st["s"][0]) - 1.5, float(st["s"][1]) + 1.5]:
		var d := -hw + 3.0
		while d <= hw - 3.0:
			var p := world_xz(s_end, d)
			var h: float = terrain.data.get_height(Vector3(p.x, 0, p.y))
			xfs.append(Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, h + 0.55, p.y)))
			d += 4.0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = post
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var inst := MultiMeshInstance3D.new()
	inst.name = "StripMarkers"
	inst.multimesh = mm
	inst.material_override = _mat("marker", Color(0.78, 0.30, 0.08), 0.8)
	inst.visibility_range_end = 900.0
	add_child(inst)
	var ws: Dictionary = site["windsock"]
	var wp := world_xz(float(ws["s"]), float(ws["d"]))
	var wy: float = terrain.data.get_height(Vector3(wp.x, 0, wp.y))
	var wh := float(ws["h"])
	_box(Vector3(0.15, wh, 0.15), Vector3(wp.x, wy + wh * 0.5, wp.y), _mat("steel", Color(0.50, 0.52, 0.54), 0.7), 0.0, 900.0)
	var sock := CylinderMesh.new()
	sock.top_radius = 0.18; sock.bottom_radius = 0.45; sock.height = 2.6
	_place(sock, Vector3(wp.x + 1.2, wy + wh - 0.5, wp.y), Basis(Vector3.BACK, PI * 0.5 - 0.35), _mat("marker", Color(0.78, 0.30, 0.08), 0.8), 900.0)


func _fence_gaps(edge: int) -> Array:
	var out: Array = []
	for g: Dictionary in site["fence"].get("gaps", []):
		if int(g["edge"]) == edge:
			out.append(g)
	return out


## A walkers' collider along one unbroken fence run, cut into <= 12 m tiles (zombie 9 m collider cull).
func _fence_run(a: Vector3, b: Vector3, fh: float) -> void:
	var d := Vector2(b.x - a.x, b.z - a.z)
	var L := d.length()
	if L < 0.5:
		return
	var n := maxi(1, int(ceil(L / TILE)))
	var yw := atan2(-d.y, d.x)
	for i in n:
		var c := a.lerp(b, (float(i) + 0.5) / float(n))
		var t := OutpostBlock.new()
		t.name = "Fence_%d" % blocks.size()
		t.setup("fence", Vector3(c.x, minf(a.y, b.y), c.z), yw, Vector2(L / float(n) * 0.5, 0.06), fh)
		add_child(t)
		blocks.append(t)
		fence_tiles += 1


## Graybox chain-link line: posts every 3 m and two rails following the ground. No collider yet (O2).
func _build_fence(terrain: Terrain3D) -> void:
	var fc: Dictionary = site["fence"]
	var pts: Array = fc["points"]
	var fh := float(fc.get("h", 2.4))
	var post_xf: Array[Transform3D] = []
	var rail_xf: Array[Transform3D] = []
	var n := pts.size()
	for i in range(n if bool(fc.get("closed", true)) else n - 1):
		var a := Vector2(float(pts[i][0]), float(pts[i][1]))
		var b := Vector2(float(pts[(i + 1) % n][0]), float(pts[(i + 1) % n][1]))
		var gaps := _fence_gaps(i)
		var length := a.distance_to(b)
		var steps := maxi(1, int(round(length / 3.0)))
		var prev := Vector3.INF
		var run_a := Vector3.INF
		for k in range(steps + 1):
			var q := a.lerp(b, float(k) / float(steps))
			var in_gap := false
			for g: Dictionary in gaps:
				var key := "s" if g.has("s") else "d"
				var v := q.x if key == "s" else q.y
				if v > float(g[key][0]) and v < float(g[key][1]):
					in_gap = true
			if in_gap:
				if prev != Vector3.INF: _fence_run(run_a, prev, fh)
				prev = Vector3.INF
				continue
			var w := world_xz(q.x, q.y)
			var h: float = terrain.data.get_height(Vector3(w.x, 0, w.y))
			var p := Vector3(w.x, h, w.y)
			post_xf.append(Transform3D(Basis(), p + Vector3(0, fh * 0.5 - 0.1, 0)))
			if prev == Vector3.INF:
				run_a = p
			if prev != Vector3.INF:
				var mid := (prev + p) * 0.5
				var dv := p - prev
				var len := dv.length()
				var bs := Basis.looking_at(dv.normalized(), Vector3.UP).scaled(Vector3(1, 1, len))
				for hh in [0.35, fh - 0.15]:
					rail_xf.append(Transform3D(bs, mid + Vector3(0, hh, 0)))
			prev = p
		if prev != Vector3.INF and run_a != Vector3.INF:
			_fence_run(run_a, prev, fh)
	var dark := _mat("fence", Color(0.20, 0.21, 0.22), 0.7)
	for pair in [[post_xf, Vector3(0.09, fh, 0.09), "FencePosts"], [rail_xf, Vector3(0.05, 0.05, 1.0), "FenceRails"]]:
		var bm := BoxMesh.new()
		bm.size = pair[1]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = bm
		var arr: Array[Transform3D] = pair[0]
		mm.instance_count = arr.size()
		for i in arr.size():
			mm.set_instance_transform(i, arr[i])
		var inst := MultiMeshInstance3D.new()
		inst.name = pair[2]
		inst.multimesh = mm
		inst.material_override = dark
		inst.visibility_range_end = 500.0
		add_child(inst)


## Draped snow tracks (the lookout access-track recipe). Runs break where the track meets water: the frozen
## river is the crossing (a winter ice road), not a bridge.
func _build_tracks(terrain: Terrain3D, water: Image) -> void:
	for t: Dictionary in tracks:
		var pts: PackedVector2Array = t["points"]
		var samples: Array[Vector2] = []
		for i in range(pts.size() - 1):
			var nseg := maxi(1, int(ceil(pts[i].distance_to(pts[i + 1]) / 1.5)))
			for k in nseg:
				samples.append(pts[i].lerp(pts[i + 1], float(k) / float(nseg)))
		samples.append(pts[pts.size() - 1])
		# break only for the river (wet over 12 m); creeks are benched over and keep the track
		var wet: Array[bool] = []
		for p in samples: wet.append(_wet(water, p, 0.0))
		var keep: Array[bool] = []
		keep.resize(samples.size())
		var i0 := 0
		while i0 < samples.size():
			if not wet[i0]:
				keep[i0] = true; i0 += 1; continue
			var i1 := i0
			while i1 < samples.size() and wet[i1]: i1 += 1
			var long := samples[i0].distance_to(samples[i1 - 1]) > 12.0
			for k in range(maxi(0, i0 - (2 if long else 0)), mini(samples.size(), i1 + (2 if long else 0))): keep[k] = not long
			i0 = i1
		if road_near.is_valid():   # the road is the track where they meet / share a stretch
			for k in samples.size():
				if road_near.call(samples[k].x, samples[k].y, ROAD_GAP): keep[k] = false
		var run: Array[Vector2] = []
		for k in samples.size():
			var p := samples[k]
			if not keep[k]:
				if run.size() >= 2:
					_track_ribbon(terrain, run, float(t["width"]) * 0.5, String(t["id"]))
				run = []
			else:
				run.append(p)
		if run.size() >= 2:
			_track_ribbon(terrain, run, float(t["width"]) * 0.5, String(t["id"]))


static func _wet(water: Image, p: Vector2, r: float) -> bool:
	if water == null:
		return false
	var half := water.get_width() / 2
	for o in [Vector2.ZERO, Vector2(r, 0), Vector2(-r, 0), Vector2(0, r), Vector2(0, -r)]:
		var px := int(p.x + o.x) + half
		var py := int(p.y + o.y) + half
		if px >= 0 and py >= 0 and px < water.get_width() and py < water.get_height() and water.get_pixel(px, py).r > 0.5:
			return true
	return false


func _track_ribbon(terrain: Terrain3D, run: Array[Vector2], half_width: float, id: String) -> void:
	var profile: Array[float] = [-half_width, -half_width * .85, -half_width * .62, -half_width * .34, 0.0, half_width * .34, half_width * .62, half_width * .85, half_width]
	var rows: Array = []
	var distances: Array[float] = [0.0]
	for i in run.size():
		if i > 0:
			distances.append(distances[-1] + run[i].distance_to(run[i - 1]))
		var dir := (run[mini(i + 1, run.size() - 1)] - run[maxi(i - 1, 0)]).normalized()
		var perp := Vector2(-dir.y, dir.x)
		var row: Array = []
		for off in profile:
			var q := run[i] + perp * off
			var y: float = terrain.data.get_height(Vector3(q.x, 0, q.y))
			if is_nan(y):
				y = 0.0
			row.append(Vector3(q.x, y + lerpf(.075, .005, smoothstep(.55, 1.0, absf(off) / half_width)), q.y))
		rows.append(row)
	var rib := WalkRibbon3D.new()
	rib.name = "OutpostTrack_%s_%d" % [id, ribbons.size()]
	add_child(rib)
	rib.walk_surface.build(rows)
	ribbons.append(rib)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(rows.size() - 1):
		for j in range(profile.size() - 1):
			for pr: Vector2i in [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i, j + 1), Vector2i(i, j + 1), Vector2i(i + 1, j), Vector2i(i + 1, j + 1)]:
				st.set_uv(Vector2(profile[pr.y], distances[pr.x]))
				st.add_vertex(rows[pr.x][pr.y])
	st.index(); st.generate_normals(); st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = st.commit()
	mi.material_override = WinterPathMaterial.create(half_width, distances[-1])
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 700.0
	rib.add_child(mi)


## Drawn blocks for the world's building list (bullets, sound and fire shelter).
func building_list() -> Array:
	return blocks
