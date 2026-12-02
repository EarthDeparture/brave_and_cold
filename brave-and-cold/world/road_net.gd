class_name RoadNet
extends Node3D
## One plowed two-lane road through the valley. Route is planned with AStarGrid2D over the lidar slope/water/canopy
## masks (8 m cells), smoothed, then draped on the terrain as a ribbon (snow banks, slush, wheel ruts).
## Forest scatter asks is_near() to keep a clear corridor.

const CELL := 8
const STEP := 2.5
const CORRIDOR_HW := 12.0
# world-space waypoints (x, z); each is snapped to the nearest walkable cell
const WAYPOINTS: Array[Vector2] = [Vector2(-760, 420), Vector2(-420, 330), Vector2(-90, 205), Vector2(260, 40), Vector2(640, -240)]

# cross-section: lateral offset, vertex colour, lift above terrain
# W25 S12: the plough's windrows - a ~0.4 m bank of thrown snow just off each shoulder (TLD's roads are cut through
# snow, not painted on it; ours read as a grey smear with no edge from the air)
const XS: Array = [
	[-6.5, Color(0.74, 0.79, 0.90), 0.02],
	[-5.3, Color(0.80, 0.84, 0.93), 0.20],
	[-4.3, Color(0.82, 0.86, 0.94), 0.42],
	[-3.3, Color(0.80, 0.84, 0.93), 0.16],
	[-2.5, Color(0.50, 0.53, 0.60), 0.07],
	[-1.25, Color(0.15, 0.16, 0.20), 0.05],
	[0.0, Color(0.40, 0.42, 0.49), 0.06],
	[1.25, Color(0.15, 0.16, 0.20), 0.05],
	[2.5, Color(0.50, 0.53, 0.60), 0.07],
	[3.3, Color(0.80, 0.84, 0.93), 0.16],
	[4.3, Color(0.82, 0.86, 0.94), 0.42],
	[5.3, Color(0.80, 0.84, 0.93), 0.20],
	[6.5, Color(0.74, 0.79, 0.90), 0.02],
]
const WINDROW := 3.6   # columns past this offset are the bank: off on bridge decks, broken at the road's ends

static var current: RoadNet

func _init() -> void: current=self

var map_dir := "res://data/maps/valley_b"
var half := 1024
var points: Array[Vector2] = []     # resampled centreline (world x, z)
var _hash: Dictionary = {}          # Vector2i(16 m cell) -> PackedVector2Array
var length_m := 0.0
var detail_enabled := true
var grading_enabled := true
var walk_surface := WalkSurface.new()
var profile: Array[float] = []
var service_ribbons:Array[WalkRibbon3D]=[]
var bank_openings:Array[Dictionary]=[] # Hospital throat only; all other bank vertices retain their original values.
var sign_records: Array[Dictionary] = []
var snow_cover:=0.0
var _road_material: ShaderMaterial
var _sign_scenes: Dictionary = {}
var _water: Image
var _deck: Dictionary = {}   # point index -> deck height (bridge spans)
var _rail_segments:Array=[]
var _rail_bounds:Rect2
var bridges: Array = []      # [i0, i1] inclusive point-index ranges
var pole_frames: Array[Transform3D] = []   # W25 S15: each road pole's base frame (x along the crossarms) - raven perches


## W15: optional loading-screen slice (a coroutine that yields a frame once ~25 ms of work piled up).
var slice: Callable
func plan(dir: String = "res://data/maps/valley_b") -> void:
	map_dir = dir
	var meta = JSON.parse_string(FileAccess.get_file_as_string(map_dir + "/meta.json"))
	var size_m: int = int(meta["size_m"])
	half = size_m / 2
	var slope := MapIO.load_png(map_dir + "/slope.png")
	var canopy := MapIO.load_png(map_dir + "/canopy.png")
	var water := MapIO.load_png(map_dir + "/water_mask.png")
	slope.convert(Image.FORMAT_L8)
	canopy.convert(Image.FORMAT_L8)
	water.convert(Image.FORMAT_L8)
	_water = water
	# W25 S7: the baked drivable route (tools/plan_road.py: heading-lattice A*, grade <= ~12 %, arcs >= 15 m radius,
	# switchbacks on the hill). The grid planner below is the fallback for maps without one: it routed by terrain
	# slope per cell and ran the road straight up the hill at 30-59 % with 9 m-radius kinks.
	var baked := map_dir + "/road_route.json"
	if FileAccess.file_exists(baked) and not OS.get_cmdline_user_args().has("road=grid"):
		var rd = JSON.parse_string(FileAccess.get_file_as_string(baked))
		if rd is Dictionary and (rd["points"] as Array).size() > 2:
			var bp: Array[Vector2] = []
			for q in rd["points"]: bp.append(Vector2(float(q[0]), float(q[1])))
			_resample(bp)
			for p in points:
				var key := Vector2i(int(floor(p.x / 16.0)), int(floor(p.y / 16.0)))
				if not _hash.has(key): _hash[key] = []
				(_hash[key] as Array).append(p)
			_find_bridges()
			print("ROAD_PLAN baked points ", points.size(), " length_m ", int(length_m), " bridges ", bridges)
			return
	var n := size_m / CELL
	if slice.is_valid(): await slice.call()
	var grid := _make_grid(16.0, slope, canopy, water, n, size_m)
	if slice.is_valid(): await slice.call()
	var limits: Array[float] = [16.0, 22.0, 28.0, 34.0, 42.0]
	var grids := {16.0: grid}
	var cells: Array[Vector2i] = []
	for wp in WAYPOINTS:
		cells.append(_snap(grid, Vector2i(int((wp.x + half) / CELL), int((wp.y + half) / CELL)), n))
	var path: Array[Vector2] = []
	for i in range(cells.size() - 1):
		if slice.is_valid(): await slice.call()
		var seg: Array = []
		for lim in limits:
			if not grids.has(lim):
				grids[lim] = _make_grid(lim, slope, canopy, water, n, size_m)
			var g: AStarGrid2D = grids[lim]
			seg = g.get_id_path(_snap(g, cells[i], n), _snap(g, cells[i + 1], n))
			if not seg.is_empty():
				if lim > 16.0:
					print("ROAD_SEG ", i, " needed slope limit ", lim)
				break
		if seg.is_empty():
			push_warning("RoadNet: no path %s -> %s" % [cells[i], cells[i + 1]])
			continue
		for c in seg:
			var wpos := Vector2(c.x * CELL + CELL / 2 - half, c.y * CELL + CELL / 2 - half)
			if path.is_empty() or path[path.size() - 1].distance_to(wpos) > 0.1:
				path.append(wpos)
	for _k in range(3):
		path = _chaikin(path)
	_resample(path)
	for p in points:
		var key := Vector2i(int(floor(p.x / 16.0)), int(floor(p.y / 16.0)))
		if not _hash.has(key):
			_hash[key] = []
		(_hash[key] as Array).append(p)
	_find_bridges()
	print("ROAD_PLAN points ", points.size(), " length_m ", int(length_m), " bridges ", bridges)


## W25 S7: bench the road into the ground - cut and fill to a smooth drivable profile (grade <= GRADE_MAX, eased over
## ~25 m), so the formation is level across and the hillside legs / hairpin landings are terraces, not a ribbon
## draped over 30-60 % lidar. Bridges and the river (wet runs) are left alone. Runs before anything samples heights.
const GRADE_MAX := 0.11
const BENCH_HW := 5.2        # level formation half width (lanes + shoulders)
const BENCH_REACH := 11.0    # embankment / cut batter blends out to here
const BENCH_DEPTH := 5.0     # max cut / fill at the centreline
var benched := 0
var bench_cut_max := 0.0
var bench_fill_max := 0.0
func grade_terrain(terrain: Terrain3D) -> void:
	if points.size() < 4 or terrain == null: return
	var data := terrain.data
	var n := points.size()
	var raw: Array[float] = []; var wet: Array[bool] = []
	for q in points:
		raw.append(float(data.get_height(Vector3(q.x, 0, q.y))))
		wet.append(_is_wet(q.x, q.y))
	for br in bridges:
		for k in range(int(br[0]), int(br[1]) + 1): wet[k] = true
	var prof: Array[float] = []
	for i in n:   # ease over ~25 m (sigma 10 samples)
		var sw := 0.0; var sy := 0.0
		for j in range(maxi(0, i - 20), mini(n, i + 21)):
			if is_nan(raw[j]) or wet[j]: continue
			var wt := exp(-0.5 * pow(float(j - i) / 5.0, 2.0))
			sw += wt; sy += wt * raw[j]
		prof.append(sy / sw if sw > 0.0 else raw[i])
	for _pass in 2:   # hold the grade both ways
		for i in range(1, n):
			var ds := points[i].distance_to(points[i - 1]) * GRADE_MAX
			prof[i] = clampf(prof[i], prof[i - 1] - ds, prof[i - 1] + ds)
		for i in range(n - 2, -1, -1):
			var ds2 := points[i].distance_to(points[i + 1]) * GRADE_MAX
			prof[i] = clampf(prof[i], prof[i + 1] - ds2, prof[i + 1] + ds2)
	# never a trench or a causeway: cut / fill held to BENCH_DEPTH (a short steeper ramp beats a 12 m notch), then eased
	for i in n:
		if not is_nan(raw[i]): prof[i] = clampf(prof[i], raw[i] - BENCH_DEPTH, raw[i] + BENCH_DEPTH)
	var eased := prof.duplicate()
	for i in range(2, n - 2):
		eased[i] = (prof[i - 2] + 2.0 * prof[i - 1] + 3.0 * prof[i] + 2.0 * prof[i + 1] + prof[i + 2]) / 9.0
	prof = eased
	var best := {}   # Vector2i -> Vector3(dist, target, 0)
	for i in range(n - 1):
		if wet[i] or wet[i + 1]: continue
		var a := points[i]; var b := points[i + 1]; var ab := b - a
		for z in range(floori(minf(a.y, b.y) - BENCH_REACH), ceili(maxf(a.y, b.y) + BENCH_REACH) + 1):
			for x in range(floori(minf(a.x, b.x) - BENCH_REACH), ceili(maxf(a.x, b.x) + BENCH_REACH) + 1):
				var pv := Vector2(x, z)
				var u := clampf((pv - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
				var dist := pv.distance_to(a + ab * u)
				if dist > BENCH_REACH: continue
				var v := Vector2i(x, z)
				var cur: Vector3 = best.get(v, Vector3(INF, 0, 0))
				if dist < cur.x: best[v] = Vector3(dist, lerpf(prof[i], prof[i + 1], u), 0.0)
		if slice.is_valid() and i % 200 == 0: await slice.call()
	for v: Vector2i in best.keys():
		var e: Vector3 = best[v]
		var h0: float = data.get_height(Vector3(v.x, 0, v.y))
		if is_nan(h0): continue
		var w := 1.0 - smoothstep(BENCH_HW, BENCH_REACH, e.x)
		var h := lerpf(h0, e.y, w)
		if e.x <= BENCH_HW:
			bench_cut_max = maxf(bench_cut_max, h0 - h); bench_fill_max = maxf(bench_fill_max, h - h0)
		data.set_height(Vector3(v.x, 0, v.y), h)
		benched += 1
	data.update_maps(Terrain3DRegion.TYPE_HEIGHT, true, false)
	_paint_road_mask(terrain, best)
	print("ROAD_BENCH vertices ", benched, " cut max %.1f m fill max %.1f m" % [bench_cut_max, bench_fill_max])


## W25 S12: the terrain shader's road mask (1 px / m over the 2048 m map): the bench and its batters, so the
## steep-rock band leaves them snow-covered.
var road_mask: Image
func _paint_road_mask(terrain: Terrain3D, best: Dictionary) -> void:
	var n := half * 2
	road_mask = Image.create(n, n, false, Image.FORMAT_L8)
	for v: Vector2i in best.keys():
		var e: Vector3 = best[v]
		var px := v.x + half; var py := v.y + half
		if px < 0 or py < 0 or px >= n or py >= n: continue
		road_mask.set_pixel(px, py, Color(1.0 - smoothstep(BENCH_REACH - 1.5, BENCH_REACH + 0.5, e.x), 0, 0))
	if terrain.material != null:
		terrain.material.set_shader_param("road_mask", ImageTexture.create_from_image(road_mask))


func _make_grid(limit: float, slope: Image, canopy: Image, water: Image, n: int, size_m: int) -> AStarGrid2D:
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, n, n)
	grid.cell_size = Vector2.ONE
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ALWAYS
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	for cy in range(n):
		for cx in range(n):
			var px := cx * CELL + CELL / 2
			var py := cy * CELL + CELL / 2
			var sd := slope.get_pixel(px, py).r * 90.0
			var wet := false
			for d in [Vector2i(0, 0), Vector2i(-4, 0), Vector2i(4, 0), Vector2i(0, -4), Vector2i(0, 4)]:
				if water.get_pixel(clampi(px + d.x, 0, size_m - 1), clampi(py + d.y, 0, size_m - 1)).r > 0.5:
					wet = true
			if sd > limit:
				grid.set_point_solid(Vector2i(cx, cy), true)
				continue
			if wet:
				grid.set_point_weight_scale(Vector2i(cx, cy), 30.0)  # bridge only if there is no other way
				continue
			var w := 1.0 + pow(maxf(0.0, sd - 3.0), 2.0) * 0.18
			if canopy.get_pixel(px, py).r * 40.0 > 6.0:
				w += 1.2
			grid.set_point_weight_scale(Vector2i(cx, cy), w)
	return grid

func _is_wet(x: float, z: float) -> bool:
	var px := clampi(int(x) + half, 0, _water.get_width() - 1)
	var py := clampi(int(z) + half, 0, _water.get_height() - 1)
	return _water.get_pixel(px, py).r > 0.5


func _find_bridges() -> void:
	bridges.clear()
	var i := 0
	while i < points.size():
		if _is_wet(points[i].x, points[i].y):
			var a := i
			while i < points.size() and _is_wet(points[i].x, points[i].y):
				i += 1
			bridges.append([maxi(a - 3, 0), mini(i + 2, points.size() - 1)])
		i += 1


func _snap(grid: AStarGrid2D, c: Vector2i, n: int) -> Vector2i:
	c = Vector2i(clampi(c.x, 0, n - 1), clampi(c.y, 0, n - 1))
	for r in range(0, 40):
		for oy in range(-r, r + 1):
			for ox in range(-r, r + 1):
				if maxi(absi(ox), absi(oy)) != r:
					continue
				var q := Vector2i(c.x + ox, c.y + oy)
				if q.x < 0 or q.y < 0 or q.x >= n or q.y >= n:
					continue
				if not grid.is_point_solid(q):
					return q
	return c


func _chaikin(p: Array[Vector2]) -> Array[Vector2]:
	if p.size() < 3:
		return p
	var o: Array[Vector2] = [p[0]]
	for i in range(p.size() - 1):
		o.append(p[i] * 0.75 + p[i + 1] * 0.25)
		o.append(p[i] * 0.25 + p[i + 1] * 0.75)
	o.append(p[p.size() - 1])
	return o


func _resample(p: Array[Vector2]) -> void:
	points.clear()
	length_m = 0.0
	if p.size() < 2:
		return
	points.append(p[0])
	var carry := 0.0
	for i in range(p.size() - 1):
		var a := p[i]
		var b := p[i + 1]
		var seg := a.distance_to(b)
		var t := STEP - carry
		while t <= seg:
			points.append(a.lerp(b, t / seg))
			t += STEP
		carry = seg - (t - STEP)
		length_m += seg


func is_near(x: float, z: float, margin: float = CORRIDOR_HW) -> bool:
	var cx := int(floor(x / 16.0))
	var cz := int(floor(z / 16.0))
	var m2 := margin * margin
	for oz in range(-1, 2):
		for ox in range(-1, 2):
			var arr = _hash.get(Vector2i(cx + ox, cz + oz))
			if arr == null:
				continue
			for q: Vector2 in (arr as Array):
				if (q.x - x) * (q.x - x) + (q.y - z) * (q.y - z) < m2:
					return true
	return false


func build_mesh(terrain: Terrain3D) -> void:
	_rail_segments.clear()
	if points.size() < 2:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := XS.size()
	var rows: Array = []  # per point: Array of Vector3
	var distances: Array[float] = [0.0]
	for i in range(1, points.size()):
		distances.append(distances[-1] + points[i].distance_to(points[i - 1]))
	for br in bridges:
		var ha: float = terrain.data.get_height(Vector3(points[br[0]].x, 0.0, points[br[0]].y))
		var hb: float = terrain.data.get_height(Vector3(points[br[1]].x, 0.0, points[br[1]].y))
		var top := maxf(ha, hb) + 0.4
		for k in range(br[0], br[1] + 1):
			_deck[k] = lerpf(ha + 0.2, hb + 0.2, float(k - br[0]) / maxf(float(br[1] - br[0]), 1.0)) if false else top
	_grade_profile(terrain, distances)
	for i in range(points.size()):
		var a := points[maxi(i - 1, 0)]
		var b := points[mini(i + 1, points.size() - 1)]
		var t := (b - a).normalized()
		var nrm := Vector2(-t.y, t.x)
		var row: Array = []
		for xs in XS:
			var offset: float = clampf(float(xs[0]), -3.3, 3.3) if _deck.has(i) else (float(xs[0]) if grading_enabled else clampf(float(xs[0]),-4.6,4.6))
			var q: Vector2 = points[i] + nrm * offset
			var h: float = terrain.data.get_height(Vector3(q.x, 0.0, q.y))
			if grading_enabled:h=IceField.lift(h,q.x,q.y)
			if is_nan(h):
				h = 0.0
			if _deck.has(i):
				h = float(_deck[i])
			var lift:float=xs[2]
			if absf(float(xs[0])) > WINDROW:
				if _deck.has(i): lift = 0.0
				else: lift *= 0.65 + 0.35 * sin(distances[i] * 0.071 + float(xs[0])) * sin(distances[i] * 0.023 + 1.3) + 0.25 * sin(distances[i] * 0.31)
			if grading_enabled:
				var edge:=smoothstep(3.3,6.5,absf(offset))
				var ends:=smoothstep(0.0,12.0,minf(distances[i],distances[-1]-distances[i]))
				h=lerpf(h,maxf(h,profile[i]-.02*absf(offset)),(1.0-edge)*ends)
				lift*=ends
			if absf(offset)>WINDROW:
				for opening:Dictionary in bank_openings:
					var relative:Vector2=q-opening.center
					if relative.dot(opening.side)>0 and absf(relative.dot(opening.tangent))<float(opening.half_length):
						lift*=smoothstep(3.0,float(opening.half_length),absf(relative.dot(opening.tangent)))
			row.append(Vector3(q.x, h + lift, q.y))
		rows.append(row)
	walk_surface.build(rows)
	for i in range(rows.size() - 1):
		for j in range(cols - 1):
			var v0: Vector3 = rows[i][j]
			var v1: Vector3 = rows[i][j + 1]
			var v2: Vector3 = rows[i + 1][j]
			var v3: Vector3 = rows[i + 1][j + 1]
			var c0: Color = XS[j][1]
			var c1: Color = XS[j + 1][1]
			# winding so normal faces up
			var u0 := Vector2(float(XS[j][0]), distances[i])
			var u1 := Vector2(float(XS[j+1][0]), distances[i])
			var u2 := Vector2(float(XS[j][0]), distances[i+1])
			var u3 := Vector2(float(XS[j+1][0]), distances[i+1])
			for tri in [[v0, c0, u0, v2, c0, u2, v1, c1, u1], [v1, c1, u1, v2, c0, u2, v3, c1, u3]]:
				for k in range(3):
					st.set_normal(Vector3.UP)
					st.set_color(tri[k * 3 + 1])
					st.set_uv(tri[k * 3 + 2])
					st.add_vertex(tri[k * 3])
	if detail_enabled:
		st.index()
		st.generate_normals()
		st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = "RoadMesh"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	if detail_enabled:
		_road_material = ShaderMaterial.new()
		_road_material.shader = preload("res://world/shaders/winter_road.gdshader")
		_road_material.set_shader_parameter("route_length", distances[-1])
		_road_material.set_shader_parameter("aggregate_albedo", preload("res://assets/road_detail/textures/aggregate_alb.png"))
		_road_material.set_shader_parameter("aggregate_normal", preload("res://assets/road_detail/textures/aggregate_nrm.png"))
		_road_material.set_shader_parameter("spatial_fields", preload("res://assets/road_detail/textures/road_fields.png"))
		_road_material.set_shader_parameter("powder_albedo", preload("res://assets/environment_detail/textures/powder_alb.png"))
		_road_material.set_shader_parameter("powder_normal", preload("res://assets/environment_detail/textures/powder_nrm.png"))
		mi.material_override = _road_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 900.0
	add_child(mi)
	for br in bridges:
		_build_bridge(int(br[0]), int(br[1]))
	print("ROAD_MESH tris ", (rows.size() - 1) * (cols - 1) * 2)


func _build_bridge(i0: int, i1: int) -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.22, 0.17, 0.12)
	wood.roughness = 1.0
	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color(0.45, 0.46, 0.5)
	concrete.roughness = 1.0
	var top: float = _deck[i0]
	for k in range(i0, i1):
		var a := points[k]
		var b := points[k + 1]
		var mid := (a + b) * 0.5
		var d := b - a
		var len := d.length()
		var yaw := atan2(-d.x, -d.y)
		var deck := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(6.6, 0.6, len + 0.05)
		deck.mesh = bm
		deck.position = Vector3(mid.x, top - 0.33, mid.y)
		deck.rotation.y = yaw
		deck.material_override = concrete
		add_child(deck)
		for sx in [-1.0, 1.0]:
			var rail_a:Vector2=_rail_endpoint(k,sx);var rail_b:Vector2=_rail_endpoint(k+1,sx)
			_rail_segments.append([rail_a,rail_b])
			if _rail_segments.size()==1:_rail_bounds=Rect2(rail_a,Vector2.ZERO)
			_rail_bounds=_rail_bounds.expand(rail_a).expand(rail_b)
			var rail_delta:=rail_b-rail_a;var rail_mid:Vector2=(rail_a+rail_b)*.5
			var rail_yaw:=atan2(-rail_delta.x,-rail_delta.y)
			var rail := MeshInstance3D.new()
			var rm := BoxMesh.new()
			rm.size = Vector3(0.12, 0.14, rail_delta.length() + 0.05)
			rail.mesh = rm
			rail.position = Vector3(rail_mid.x,top+1.0,rail_mid.y)
			rail.rotation.y = rail_yaw
			rail.material_override = wood
			add_child(rail)
			if k % 2 == 0:
				var post := MeshInstance3D.new()
				var pm := BoxMesh.new()
				pm.size = Vector3(0.14, 1.1, 0.14)
				post.mesh = pm
				post.position = Vector3(rail_mid.x,top+.55,rail_mid.y)
				post.material_override = wood
				add_child(post)
	# piers every ~10 m
	var kk := i0 + 2
	while kk < i1 - 1:
		var q := points[kk]
		var pier := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(5.0, 8.0, 0.9)
		pier.mesh = cm
		pier.position = Vector3(q.x, top - 4.6, q.y)
		var t := (points[kk + 1] - points[kk - 1])
		pier.rotation.y = atan2(-t.x, -t.y)
		pier.material_override = concrete
		add_child(pier)
		kk += 4


# ---------------------------------------------------------------- roadside props (poles, wires, signs)

const POLE_GAP := 45.0
const POLE_SIDE := 6.2
const POLE_H := 8.6


func build_props(terrain: Terrain3D) -> void:
	if points.size() < 4:
		return
	pole_frames.clear()
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.20, 0.15, 0.11)
	wood.roughness = 1.0
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.45, 0.47, 0.5)
	steel.roughness = 0.6
	steel.metallic = 0.4
	var wire_mat := StandardMaterial3D.new()
	wire_mat.albedo_color = Color(0.06, 0.06, 0.07)
	wire_mat.roughness = 0.8
	wire_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# ---- poles
	var pole_tops: Array[Vector3] = []
	var pole_xf := {"shaft": [], "arm_long": [], "arm_short": [], "insulator": []}
	var dist := 0.0
	var next_pole := 20.0
	for i in range(1, points.size() - 1):
		dist += points[i].distance_to(points[i - 1])
		if dist < next_pole:
			continue
		next_pole += POLE_GAP
		var t := (points[i + 1] - points[i - 1]).normalized()
		var nrm := Vector2(-t.y, t.x)
		var q := points[i] + nrm * POLE_SIDE
		var h: float = terrain.data.get_height(Vector3(q.x, 0.0, q.y))
		if is_nan(h):
			continue
		# W25 S7: one transform per part into shared MultiMeshes (126 poles x 7 MeshInstances was ~900 draws + shadows)
		var pb := Transform3D(Basis(Vector3.UP, atan2(-t.x, -t.y)), Vector3(q.x, h, q.y))
		pole_xf["shaft"].append(pb * Transform3D(Basis.IDENTITY, Vector3(0, POLE_H * 0.5 - 0.3, 0)))
		for ay in [POLE_H - 0.9, POLE_H - 2.0]:
			var top: bool = ay > POLE_H - 1.5
			pole_xf["arm_long" if top else "arm_short"].append(pb * Transform3D(Basis.IDENTITY, Vector3(0, ay, 0)))
			for sx in [-1.0, 1.0]:
				pole_xf["insulator"].append(pb * Transform3D(Basis.IDENTITY, Vector3(sx * (1.05 if top else 0.8), ay + 0.14, 0.0)))
		pole_tops.append(pb.origin)
		pole_frames.append(pb)
	var cm := CylinderMesh.new(); cm.top_radius = 0.10; cm.bottom_radius = 0.16; cm.height = POLE_H; cm.radial_segments = 8; cm.rings = 1
	var bl := BoxMesh.new(); bl.size = Vector3(2.4, 0.12, 0.12)
	var bs := BoxMesh.new(); bs.size = Vector3(1.8, 0.12, 0.12)
	var im := CylinderMesh.new(); im.top_radius = 0.04; im.bottom_radius = 0.07; im.height = 0.18; im.radial_segments = 6; im.rings = 1
	for part: Array in [["shaft", cm, wood], ["arm_long", bl, wood], ["arm_short", bs, wood], ["insulator", im, steel]]:
		var xs: Array = pole_xf[part[0]]
		if xs.is_empty(): continue
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = part[1]; mm.instance_count = xs.size()
		for k in xs.size(): mm.set_instance_transform(k, xs[k])
		var mmi := MultiMeshInstance3D.new(); mmi.name = "Poles_" + String(part[0]); mmi.multimesh = mm; mmi.material_override = part[2]
		if part[0] == "insulator": mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
	# ---- wires: catenary between consecutive poles, 3 conductors
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var offsets := [[-1.05, POLE_H - 0.9 + 0.3], [1.05, POLE_H - 0.9 + 0.3], [0.0, POLE_H - 2.0 + 0.3]]
	for pi in range(pole_tops.size() - 1):
		var a: Vector3 = pole_tops[pi]
		var b: Vector3 = pole_tops[pi + 1]
		var dirn := Vector3(b.x - a.x, 0.0, b.z - a.z)
		var span := dirn.length()
		if span > POLE_GAP * 1.8 or span < 1.0:
			continue
		dirn = dirn.normalized()
		var side := Vector3(-dirn.z, 0.0, dirn.x)
		for off in offsets:
			var prev := Vector3.ZERO
			for k in range(9):
				var u := float(k) / 8.0
				var p := a.lerp(b, u) + side * float(off[0]) + Vector3(0.0, float(off[1]) - 1.6 * 4.0 * u * (1.0 - u), 0.0)
				if k > 0:
					var w := 0.025
					st.set_normal(Vector3.UP)
					st.add_vertex(prev - Vector3(0, w, 0))
					st.add_vertex(prev + Vector3(0, w, 0))
					st.add_vertex(p + Vector3(0, w, 0))
					st.add_vertex(prev - Vector3(0, w, 0))
					st.add_vertex(p + Vector3(0, w, 0))
					st.add_vertex(p - Vector3(0, w, 0))
				prev = p
	var wm := MeshInstance3D.new()
	wm.mesh = st.commit()
	wm.material_override = wire_mat
	wm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wm)
	# ---- signs every ~140 m, alternating sides, facing oncoming traffic from both directions (one-sided plates)
	var kinds := ["deer", "speed", "bear", "stop", "curve"]
	var sdist := 0.0
	var next_sign := 55.0
	var ki := 0
	for i in range(1, points.size() - 1):
		sdist += points[i].distance_to(points[i - 1])
		if sdist < next_sign:
			continue
		next_sign += 140.0
		var t2 := (points[i + 1] - points[i - 1]).normalized()
		var n2 := Vector2(-t2.y, t2.x)
		var side_s := -1.0 if ki % 2 == 0 else 1.0
		var q2 := points[i] + n2 * side_s * 5.4
		var h2: float = terrain.data.get_height(Vector3(q2.x, 0.0, q2.y))
		if is_nan(h2):
			continue
		# Consume the same old draw even when the new sign faces deterministically.
		var legacy_flip := randi() % 2
		var kind: String = kinds[ki % kinds.size()]
		var facing := atan2(-t2.x, -t2.y)
		if detail_enabled:
			facing += PI if side_s > 0.0 else 0.0
			kind = _contextual_sign(i, ki, side_s)
			_add_detail_sign(kind, Vector3(q2.x, h2, q2.y), facing)
		else:
			_add_sign(kind, Vector3(q2.x, h2, q2.y), facing + (PI if legacy_flip == 1 else 0.0), wood, steel)
		sign_records.append({"kind":kind,"position":Vector3(q2.x,h2,q2.y),"yaw":facing,"side":side_s,"road_index":i})
		ki += 1
	print("ROAD_PROPS poles ", pole_tops.size(), " signs ", ki)


func _add_sign(kind: String, pos: Vector3, yaw: float, wood: Material, steel: Material) -> void:
	var s := Node3D.new()
	s.position = pos
	s.rotation.y = yaw
	add_child(s)
	var post := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.035
	cm.bottom_radius = 0.035
	cm.height = 2.6
	cm.radial_segments = 6
	cm.rings = 1
	post.mesh = cm
	post.position.y = 1.3
	post.material_override = steel
	s.add_child(post)
	var plate := MeshInstance3D.new()
	var pm: Mesh
	var col := Color(0.95, 0.78, 0.08)
	var txt := ""
	var fs := 90
	var rot_z := 0.0
	match kind:
		"stop":
			var c := CylinderMesh.new()
			c.top_radius = 0.38
			c.bottom_radius = 0.38
			c.height = 0.02
			c.radial_segments = 8
			c.rings = 1
			pm = c
			col = Color(0.72, 0.08, 0.07)
			txt = "STOP"
			fs = 110
		"speed":
			var b := BoxMesh.new()
			b.size = Vector3(0.6, 0.78, 0.02)
			pm = b
			col = Color(0.93, 0.93, 0.9)
			txt = "50"
			fs = 220
		_:
			var b := BoxMesh.new()
			b.size = Vector3(0.62, 0.62, 0.02)
			pm = b
			rot_z = PI * 0.25
			txt = {"deer": "DEER", "bear": "BEAR", "curve": "CURVE"}.get(kind, "")
			fs = 70
	plate.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.5
	plate.material_override = m
	plate.position = Vector3(0.0, 2.25, 0.0)
	if kind == "stop":
		plate.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	else:
		plate.rotation = Vector3(0.0, 0.0, rot_z)
	s.add_child(plate)
	var lb := Label3D.new()
	lb.text = txt
	lb.font_size = fs
	lb.pixel_size = 0.0022 if kind != "speed" else 0.0016
	lb.modulate = Color(0.95, 0.95, 0.95) if kind == "stop" else Color(0.06, 0.06, 0.06)
	lb.outline_size = 0
	lb.position = Vector3(0.0, 2.25, 0.015)
	lb.double_sided = false
	s.add_child(lb)


func update_weather(precipitation: float,game_s:float=0.0) -> void:
	var target:=clampf(precipitation,0,1)
	if game_s>0:
		var hours:=2.0 if target>snow_cover else 8.0
		snow_cover=lerpf(snow_cover,target,1.0-exp(-game_s/(hours*3600.0)))
	if _road_material != null:_road_material.set_shader_parameter("fresh_snow", snow_cover)


func _contextual_sign(index: int, slot: int, side: float) -> String:
	# Do not install arbitrary STOP signs on an uninterrupted road.
	var sequence := ["deer", "speed", "bear", "icy", "speed"]
	var direction := 1 if side < 0.0 else -1
	var near_i := clampi(index + direction * 4, 0, points.size()-1)
	var far_i := clampi(index + direction * 18, 0, points.size()-1)
	var a := (points[near_i] - points[index]).normalized()
	var b := (points[far_i] - points[near_i]).normalized()
	var turn := a.cross(b)
	if slot % sequence.size() == 4 and absf(turn) > 0.20:
		return "curve_left" if turn < 0.0 else "curve_right"
	return sequence[slot % sequence.size()]


func _add_detail_sign(kind: String, pos: Vector3, yaw: float) -> void:
	if not _sign_scenes.has(kind):
		_sign_scenes[kind] = load("res://assets/road_detail/models/" + kind + ".glb") as PackedScene
	var packed: PackedScene = _sign_scenes[kind]
	var assembly := packed.instantiate() as Node3D
	assembly.name = "RoadSign_" + kind
	assembly.position = pos
	assembly.rotation.y = yaw
	add_child(assembly)
	for node in assembly.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		mesh.visibility_range_end = 220.0
		mesh.visibility_range_end_margin = 20.0
		mesh.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


func _grade_profile(terrain:Terrain3D, distances:Array[float]) -> void:
	profile.clear()
	for i in points.size():
		var a:=points[maxi(0,i-1)];var b:=points[mini(points.size()-1,i+1)]
		var tangent:Vector2=(b-a).normalized();var side:=Vector2(-tangent.y,tangent.x)
		var high:float=IceField.lift(terrain.data.get_height(Vector3(points[i].x,0,points[i].y)),points[i].x,points[i].y)
		for lateral in [-3.3,-2.5,-1.25,0.0,1.25,2.5,3.3]:
			var q:Vector2=points[i]+side*lateral
			var h:float=IceField.lift(terrain.data.get_height(Vector3(q.x,0,q.y)),q.x,q.y)
			if not is_nan(h):high=maxf(high,h+.02*absf(lateral))
		profile.append(float(_deck[i]) if _deck.has(i) else high)
	var raw:=profile.duplicate()
	# Raise troughs rather than cut the unchanged terrain. A bounded 10 m
	# envelope removes lidar corrugation and exaggerated lateral road camber.
	for i in profile.size():
		if _deck.has(i):continue
		var sum:=0.0;var weights:=0.0
		for j in range(maxi(0,i-4),mini(profile.size(),i+5)):
			var w:=exp(-pow((distances[i]-distances[j])/5.0,2.0)*.5)
			sum+=raw[j]*w;weights+=w
		profile[i]=maxf(raw[i],sum/weights)
	# Fill approaches gradually; bridge height itself remains fixed.
	for i in range(1,profile.size()):
		if not _deck.has(i):profile[i]=maxf(profile[i],profile[i-1]-.55*(distances[i]-distances[i-1]))
	for i in range(profile.size()-2,-1,-1):
		if not _deck.has(i):profile[i]=maxf(profile[i],profile[i+1]-.55*(distances[i+1]-distances[i]))

func floor_at_world(foot:Vector3,_terrain_height:float=NAN) -> float:
	return walk_surface.height_at(foot.x,foot.z,foot.y)

func is_service_road(x:float,z:float)->bool:
	for ribbon:WalkRibbon3D in service_ribbons:
		if not is_nan(ribbon.floor_at_world(Vector3(x,NAN,z))):return true
	return false

func resolve_at(candidate:Vector3,previous:Vector3,radius:float) -> Vector2:
	var result:=Vector2(candidate.x,candidate.z)
	var origin:=Vector2(previous.x,previous.z)
	# Cheap rail-bounds test first: the deck height lookup is a triangle search and
	# every walker calls this every frame (same result either order).
	var bounds:=_rail_bounds.grow(radius+.12)
	if not bounds.has_point(origin) and not bounds.has_point(result):return result
	var old_height:=walk_surface.height_at(previous.x,previous.z,previous.y)
	if is_nan(old_height) or absf(previous.y-old_height)>.65:return result
	# Contact with the actual finite rails, from either side. Starting beside a
	# bridge must never project the actor into its corridor or along its deck.
	for rail in _rail_segments:
		result=_rail_contact(origin,result,rail[0],rail[1],radius+.06)
	return result

func _rail_endpoint(index:int,side:float)->Vector2:
	# Shared vertices join the rails through bends, matching the road ribbon.
	var tangent:Vector2=(points[mini(index+1,points.size()-1)]-points[maxi(index-1,0)]).normalized()
	return points[index]+Vector2(-tangent.y,tangent.x)*3.2*side


static func _rail_contact(origin:Vector2,candidate:Vector2,a:Vector2,b:Vector2,radius:float)->Vector2:
	var axis:=b-a
	var plane_normal:=Vector2(-axis.y,axis.x).normalized()
	var old_side:float=(origin-a).dot(plane_normal)
	var new_side:float=(candidate-a).dot(plane_normal)
	var side:float=signf(old_side)
	var limit_plane:float=minf(radius,absf(old_side))
	if side!=0 and new_side*side<limit_plane and absf(old_side-new_side)>.00001:
		var fraction:float=(old_side-side*limit_plane)/(old_side-new_side)
		var crossing:=origin+(candidate-origin)*clampf(fraction,0,1)
		var along:float=(crossing-a).dot(axis)/axis.length_squared()
		if along>=0 and along<=1:
			return candidate+plane_normal*side*(limit_plane-new_side*side)
	# Sweep the rounded ends too; a long step can otherwise cross the gap
	# between adjoining rail segments without ending inside either capsule.
	var movement:=candidate-origin
	var aa:=movement.length_squared()
	if aa>.00000001:
		for endpoint in [a,b]:
			var relative:Vector2=origin-endpoint
			var bb:float=2.0*relative.dot(movement)
			var cc:float=relative.length_squared()-radius*radius
			var discriminant:float=bb*bb-4.0*aa*cc
			if cc<0 or discriminant<0:continue
			var fraction:float=(-bb-sqrt(discriminant))/(2.0*aa)
			if fraction<0 or fraction>1:continue
			var contact:=origin+movement*fraction
			var normal:Vector2=(contact-endpoint).normalized()
			var remaining:=movement*(1.0-fraction)
			return contact+remaining-normal*minf(remaining.dot(normal),0.0)
	var old_near:=a+axis*clampf((origin-a).dot(axis)/axis.length_squared(),0,1)
	var new_near:=a+axis*clampf((candidate-a).dot(axis)/axis.length_squared(),0,1)
	var old_delta:=origin-old_near
	var old_distance:=old_delta.length()
	var new_delta:=candidate-new_near
	var limit:=minf(radius,old_distance)
	if new_delta.length()>=limit-.00001:return candidate
	# A slightly overlapping spawn can move outward freely. Inward movement
	# is clipped without a corrective teleport; the tangential component stays.
	var normal:=old_delta/old_distance if old_distance>.00001 else Vector2(-axis.y,axis.x).normalized()
	var correction:=limit-new_delta.dot(normal)
	if correction<=0:return candidate
	return candidate+normal*minf(correction,(candidate-origin).length())


static func lift(height:float,x:float,z:float,foot_y:float=NAN) -> float:
	if not is_instance_valid(current):return height
	var top:=current.walk_surface.height_at(x,z,foot_y)
	for ribbon:WalkRibbon3D in current.service_ribbons:
		var service_top:float=ribbon.floor_at_world(Vector3(x,foot_y,z))
		if not is_nan(service_top):top=service_top if is_nan(top) else maxf(top,service_top)
	return top if not is_nan(top) and (is_nan(height) or top>height) else height


static func resolve_actor(candidate:Vector3,previous:Vector3,radius:float) -> Vector2:
	var q := current.resolve_at(candidate,previous,radius) if is_instance_valid(current) else Vector2(candidate.x,candidate.z)
	q=RefugeBoundary.resolve_actor(Vector3(q.x,candidate.y,q.y),previous,radius)
	q=RouteDressing.resolve_actor(Vector3(q.x,candidate.y,q.y),previous,radius)
	return FireLookout.resolve_doors(Vector3(q.x,candidate.y,q.y),previous,radius)
