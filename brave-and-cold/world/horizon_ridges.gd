class_name HorizonRidges
extends Node3D
## P4: the land past the 2 km lidar tile. Three art-directed rings of ridges (lit relief, not cards) so the
## lookout sees layered Gaspesie-like ranges instead of a flat white sheet to the horizon. Lower slopes are
## dark forest, crests and steep faces snow and rock; the scene's own aerial fog layers them by distance.
## Render only: no collision (the refuge boundary keeps the player inside the tile).
const RINGS := [
	# radius m, depth m, crest base m, crest amplitude m, treeline m, seed
	[1450.0, 1550.0, 255.0, 70.0, 620.0, 5],    # rolling forested foothills: cover the flat background plain (W11: 1300/290 stood 600 m from the hamlet as a ~25 deg wall)
	[2700.0, 2400.0, 380.0, 220.0, 620.0, 11],
	[4600.0, 3200.0, 440.0, 340.0, 720.0, 23],
	[7600.0, 4400.0, 540.0, 520.0, 860.0, 37],
	# W25 S5: the backdrop peaks - TLD's wide views (tld_11 / 12 / 18 / 20) all end in big jagged snow mountains 10-20 deg
	# high; ours ended in a low grey band (the 7.6 km ring tops out ~5 deg). Ridged crest: sharp peaks and cols, rock
	# streaked faces, forest only at the foot. 7th field = peaked crest.
	[10200.0, 4600.0, 900.0, 3000.0, 1250.0, 61, true],
]
const SEGMENTS := 900
const ROWS := 22
const FLOOR_Y := 200.0
const FOREST := Color(0.12, 0.155, 0.16)
const FRINGE_UP := 22.0     # spruce tips above the crest line
const FRINGE_DOWN := 6.0
const SNOW := Color(0.90, 0.91, 0.93)
const ROCK := Color(0.30, 0.30, 0.31)
const PEAK_SNOW := Color(0.19, 0.25, 0.33)   # W25 S5 backdrop peaks (linear vertex colour, lit by the full sun)

var _mat := ShaderMaterial.new()
var _peak_mat: ShaderMaterial
var fringe_quads := 0
var env: Environment
const HAZE_SCALE := 0.42   # of the scene fog: full scene fog washed the far ranges into the sky by day

## W15: optional loading-screen slice (a coroutine that yields a frame once ~25 ms of work piled up).
var slice: Callable
## W18 R1: optional fit of the NEAR ring to the tile edge, angle (rad) -> Vector3(weight, start radius, floor y).
## Where the weight is 1 the ring starts right at the tile edge at the edge's own height and rises from there as
## forested foothills, instead of a flat plain and then a 25 deg wall 150 m past the edge (Camp Northwind sits in
## the tile's SW corner).
var edge_fit: Callable
const ROWS_FIT := 34   # finer radial rows on the fitted ring (its foot is seen from 200 m)
var _q_ring: Array = []
var _q_n: FastNoiseLite
var _q_d: FastNoiseLite
func build(center := Vector3.ZERO) -> void:
	_mat.shader = preload("res://world/shaders/horizon_ridges.gdshader")
	for ri in RINGS.size():
		var ring: Array = RINGS[ri]
		var mi := MeshInstance3D.new()
		mi.mesh = _ring_mesh(ring, ri == 0 and edge_fit.is_valid())
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.material_override = _mat
		mi.position = Vector3(center.x, 0.0, center.z)
		mi.extra_cull_margin = 2000.0
		add_child(mi)
		if slice.is_valid(): await slice.call()
	print("HORIZON_FRINGE quads ", fringe_quads)

static func _crest(n: FastNoiseLite, a: float, base: float, amp: float) -> float:
	var c := Vector2(cos(a), sin(a))
	# broad ranges + sharper peaks, seamless round the circle
	var broad := n.get_noise_2d(c.x * 140.0, c.y * 140.0) * 0.5 + 0.5
	var fine := n.get_noise_2d(c.x * 900.0 + 77.0, c.y * 900.0) * 0.5 + 0.5
	return base + amp * (0.72 * pow(broad, 1.6) + 0.28 * fine * fine)   # distinct peaks and saddles, not a level wall

## W25 S5: alpine crest - ridged noise round the circle (sharp peaks, deep cols), seamless.
static func _peaks(n: FastNoiseLite, a: float, base: float, amp: float) -> float:
	var c := Vector2(cos(a), sin(a))
	# few big pyramids (~8 round the circle, 2-3 in a view), a secondary summit line, massifs vs low stretches. The first
	# pass (14 + 40 cycles) read as a white comb of teeth.
	var r1 := 1.0 - absf(n.get_noise_2d(c.x * 120.0, c.y * 120.0))
	var r2 := 1.0 - absf(n.get_noise_2d(c.x * 420.0 + 31.0, c.y * 420.0 - 17.0))
	var mass := n.get_noise_2d(c.x * 40.0 + 5.0, c.y * 40.0) * 0.5 + 0.5
	return base + amp * (0.25 + 0.75 * mass) * (0.85 * pow(r1, 1.8) + 0.15 * pow(r2, 2.5))

## Height of the fitted near ring at (x, z) (world, ring centred on the origin); NAN off its band. For props
## (the outpost backdrop's trees) - matches the mesh within its row spacing.
func near_height(x: float, z: float) -> float:
	if _q_ring.is_empty(): return NAN
	var a := fposmod(atan2(z, x), TAU)
	return _ring_y(_q_ring, _q_n, _q_d, a, Vector2(x, z).length(), true)


func _ring_y(ring: Array, n: FastNoiseLite, d: FastNoiseLite, a: float, rr: float, fit: bool) -> float:
	var r0: float = ring[0]; var depth: float = ring[1]; var base: float = ring[2]; var amp: float = ring[3]
	var floor_y := FLOOR_Y
	var crest := _peaks(n, a, base, amp) if ring.size() > 6 and bool(ring[6]) else _crest(n, a, base, amp)
	var relief := 1.0
	if fit:
		var f: Vector3 = edge_fit.call(a)
		r0 = lerpf(r0, f.y, f.x)
		floor_y = lerpf(FLOOR_Y, f.z, f.x)
		# the ring's heights are set for its 200 m floor; on the edge floor (the valley, ~15 m) keep the crest's height
		# above its own floor, so foothills 100-160 m high, not a 300 m wall straight off the valley
		crest = lerpf(crest, floor_y + (crest - FLOOR_Y) * 0.9 + 40.0, f.x)
		# seen from 300 m, not 1.5 km: the craggy relief that breaks up a far range read as spiky snow teeth here.
		# Rolling forested foothills (slopes the treeline colouring keeps as stands).
		relief = lerpf(1.0, 0.32, f.x)
		depth = maxf(depth, RINGS[1][0] + 60.0 - r0)   # reach under the next ring's foot (no gap seen from above)
	var t := (rr - r0) / depth
	if fit:   # the far side climbs back to the ring floor where the next range begins (no low plain behind the hills)
		floor_y = lerpf(floor_y, FLOOR_Y, smoothstep(0.42, 1.0, t))
	if t < 0.0 or t > 1.0: return NAN
	var prof := sin(PI * clampf(t / 0.9, 0.0, 1.0))   # rises to the crest, falls away behind it
	var peaked := ring.size() > 6 and bool(ring[6])
	if peaked:   # S5: a tent / concave alpine cross-section (the sine read as snow domes)
		prof = pow(1.0 - absf(clampf(t / 0.9, 0.0, 1.0) * 2.0 - 1.0), 1.35)
	var p := Vector2(cos(a), sin(a)) * rr
	var gully := d.get_noise_2d(p.x, p.y)              # spurs and gullies down the faces
	# 2D ridged relief over the whole band: spurs, knolls and saddles (a single crest profile read as a wall)
	var rel := 1.0 - absf(d.get_noise_2d(p.x * 1.7, p.y * 1.7))
	if peaked: relief *= 0.4   # peaks: faces stay rugged, the skyline does not saw
	return lerpf(floor_y, crest, prof) + (gully * 45.0 + (rel * rel - 0.45) * 0.30 * (crest - floor_y)) * prof * relief


func _ring_mesh(ring: Array, fit := false) -> ArrayMesh:
	var r0: float = ring[0]; var depth: float = ring[1]
	var treeline: float = ring[4]
	var rows := ROWS_FIT if fit else (32 if ring.size() > 6 and bool(ring[6]) else ROWS)   # S5 peaks: 148 m rows (sharp faces)
	var n := FastNoiseLite.new(); n.seed = int(ring[5]); n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.01; n.fractal_octaves = 4
	var d := FastNoiseLite.new(); d.seed = int(ring[5]) + 5; d.frequency = 0.004; d.fractal_octaves = 3
	if fit: _q_ring = ring; _q_n = n; _q_d = d
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var verts: Array = []
	for i in SEGMENTS + 1:
		var a := TAU * float(i) / SEGMENTS
		var ra := r0
		var dep := depth
		if fit:
			var f: Vector3 = edge_fit.call(fposmod(a, TAU))
			ra = lerpf(r0, f.y, f.x)
			dep = maxf(depth, RINGS[1][0] + 60.0 - ra)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var row: Array = []
		for j in rows:
			var t := float(j) / (rows - 1)               # 0 = near foot, ~0.45 = crest, 1 = far side
			var rr := ra + dep * t
			var y := _ring_y(ring, n, d, fposmod(a, TAU), minf(rr, ra + dep - 0.001), fit)
			var p := dir * rr
			row.append(Vector3(p.x, y, p.z))
		verts.append(row)
	var cn := FastNoiseLite.new(); cn.seed = int(ring[5]) + 9; cn.frequency = 0.006
	# smooth shared-vertex relief (flat-shaded quads read as vertical streaks)
	var flat: PackedVector3Array = []
	for i in SEGMENTS + 1:
		for j in rows: flat.append(verts[i][j])
	var nrm := PackedVector3Array(); nrm.resize(flat.size())
	for i in SEGMENTS:
		for j in rows - 1:
			var ids := [i * rows + j, (i + 1) * rows + j, (i + 1) * rows + j + 1, i * rows + j + 1]
			var fn := (flat[ids[1]] - flat[ids[0]]).cross(flat[ids[3]] - flat[ids[0]])
			if fn.y < 0.0: fn = -fn
			for k in ids: nrm[k] += fn
	for k in flat.size():
		var nn := nrm[k].normalized()
		st.set_normal(nn)
		st.set_color(_colour(flat[k], nn, treeline, cn))
		st.set_uv(Vector2.ZERO)
		st.add_vertex(flat[k])
	for i in SEGMENTS:
		for j in rows - 1:
			var a0 := i * rows + j; var a1 := (i + 1) * rows + j; var a2 := (i + 1) * rows + j + 1; var a3 := i * rows + j + 1
			for k in [a0, a2, a1, a0, a3, a2]: st.add_index(k)
	# W6 crest fringe: a forested ridge seen against the sky is a saw of spruce tips (TLD), not a smooth line.
	# Vertical strips along each segment's highest vertex; vertex alpha 0 tells the shader to cut the tips.
	var base_n := flat.size()
	var fi := 0
	# Strips run along mesh rows that are a radial local high (crest, spurs, knolls): seen from inside the map those
	# rows are where the land meets the sky. Same row at both ends so the foot lies on a real mesh edge.
	var arcs: Array = []
	for j in rows: arcs.append(0.0)
	for i in SEGMENTS:
		for j in range(1, rows - 1):
			var pa: Vector3 = verts[i][j]; var pb: Vector3 = verts[i + 1][j]
			var seg := Vector2(pb.x - pa.x, pb.z - pa.z).length()
			var hi := _row_high(verts[i], j) or _row_high(verts[i + 1], j)
			if hi and _forest_k(pa, treeline, cn) + _forest_k(pb, treeline, cn) > 0.6:
				var inward := -Vector3(pa.x + pb.x, 0.0, pa.z + pb.z).normalized()
				var nn := (Vector3.UP + inward * 0.6).normalized()
				var a0: float = arcs[j]
				for q in [[pa, a0, 0.0], [pb, a0 + seg, 0.0], [pb, a0 + seg, 1.0], [pa, a0, 1.0]]:
					var pv: Vector3 = q[0]
					st.set_normal(nn)
					st.set_color(Color(0.0, 0.0, 0.0, 0.0))
					st.set_uv(Vector2(q[1], q[2]))
					st.add_vertex(pv + Vector3(0.0, -FRINGE_DOWN + (FRINGE_DOWN + FRINGE_UP) * float(q[2]), 0.0))
				var o := base_n + fi * 4
				for k in [o, o + 2, o + 1, o, o + 3, o + 2]: st.add_index(k)
				fi += 1
			arcs[j] = float(arcs[j]) + seg
	fringe_quads += fi
	return st.commit()

static func _row_high(row: Array, j: int) -> bool:
	var y: float = (row[j] as Vector3).y
	return y >= (row[j - 1] as Vector3).y and y >= (row[j + 1] as Vector3).y

static func _crest_row(row: Array) -> int:
	var best := 0
	for j in row.size():
		if (row[j] as Vector3).y > (row[best] as Vector3).y: best = j
	return best

static func _forest_k(v: Vector3, treeline: float, cn: FastNoiseLite) -> float:
	var patch := cn.get_noise_2d(v.x, v.z) * 0.5 + 0.5
	return clampf((treeline + patch * 90.0 - v.y) / 70.0, 0.0, 1.0)

static func _colour(v: Vector3, nrm: Vector3, treeline: float, cn: FastNoiseLite) -> Color:
	var patch := cn.get_noise_2d(v.x, v.z) * 0.5 + 0.5
	var forest := clampf((treeline + patch * 90.0 - v.y) / 70.0, 0.0, 1.0) * smoothstep(0.25, 0.5, nrm.y)
	var steep := 1.0 - smoothstep(0.35, 0.6, nrm.y)
	var c := SNOW.lerp(ROCK, steep * 0.55)
	if treeline > 1000.0:
		# W25 S5 backdrop peaks: TLD's far mountains are blue-grey rock with snow fields and couloirs (tld_11 / 12 / 18),
		# not white paper: dark rock on the steeper faces and in vertical streaks, snow on the shoulders
		var streak := cn.get_noise_2d(v.x * 0.08, v.z * 0.08 + v.y * 0.35) * 0.5 + 0.5   # broad (vertex rows are ~150 m)
		# alpine faces run 45-55 deg (n.y .6-.7): rock from n.y < .86, snow holds on the shoulders and in broad fields
		var face := 1.0 - smoothstep(0.72, 0.94, nrm.y)   # (.62-.86 left the 150 m-row faces nearly all snow)
		var rock := clampf(face * 1.5 + (streak - 0.45) * 1.8, 0.0, 1.0) * smoothstep(treeline - 100.0, treeline + 300.0, v.y)
		rock = 1.0 if rock >= 0.5 else 0.0   # hard-edged painted shapes, not a blend (each facet snow or rock)
		# far snow reads blue-grey, not paper white (tld_11: ~(150,185,200)); rock dark slate under the haze
		c = PEAK_SNOW.lerp(ROCK * 0.40, rock * 0.92)
		c.a = 0.75   # shader: not a forest stand (the dark tones would be read as spruce)
		return c
	c = c.lerp(FOREST * (0.8 + 0.4 * patch), forest * 0.9)
	return c


func _process(_dt: float) -> void:
	if env == null:
		var we := get_tree().root.find_child("WorldEnvironment", true, false) as WorldEnvironment
		if we == null:
			for n in get_tree().root.find_children("*", "WorldEnvironment", true, false): we = n; break
		if we == null: return
		env = we.environment
	# falling snow / storm: the far land is gone (its haze never matched the fogged-out sky: a flat pale band)
	visible = env.fog_density < 0.0015
	if not visible: return
	var nk := 1.0 - smoothstep(0.30, 0.60, env.ambient_light_energy)
	var c := env.fog_light_color * env.fog_light_energy * 0.88 * lerpf(1.0, 0.40, nk)   # fog colour reads brighter than the graded sky horizon (night most)
	for m: ShaderMaterial in ([_mat, _peak_mat] if _peak_mat != null else [_mat]):
		m.set_shader_parameter("haze_color", Vector3(c.r, c.g, c.b))
		m.set_shader_parameter("haze_density", env.fog_density * HAZE_SCALE)
		_mat.set_shader_parameter("haze_cap", lerpf(0.42, 0.72, clampf((c.r - c.b) * 3.0, 0.0, 1.0)))   # dusk: warm haze swallows the blue snow (tld_20 peaks read tan)
		m.set_shader_parameter("night", 1.0 - smoothstep(0.30, 0.60, env.ambient_light_energy))
		m.set_shader_parameter("haze_floor", 1.0 - exp(-env.fog_density * 2400.0) if env.fog_density > 0.004 else 0.0)   # storms still bury them
