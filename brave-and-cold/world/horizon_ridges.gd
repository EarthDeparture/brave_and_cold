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
]
const SEGMENTS := 900
const ROWS := 22
const FLOOR_Y := 200.0
const FOREST := Color(0.12, 0.155, 0.16)
const FRINGE_UP := 22.0     # spruce tips above the crest line
const FRINGE_DOWN := 6.0
const SNOW := Color(0.90, 0.91, 0.93)
const ROCK := Color(0.30, 0.30, 0.31)

var _mat := ShaderMaterial.new()
var fringe_quads := 0
var env: Environment
const HAZE_SCALE := 0.42   # of the scene fog: full scene fog washed the far ranges into the sky by day

## W15: optional loading-screen slice (a coroutine that yields a frame once ~25 ms of work piled up).
var slice: Callable
func build(center := Vector3.ZERO) -> void:
	_mat.shader = preload("res://world/shaders/horizon_ridges.gdshader")
	for ring: Array in RINGS:
		var mi := MeshInstance3D.new()
		mi.mesh = _ring_mesh(ring)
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

func _ring_mesh(ring: Array) -> ArrayMesh:
	var r0: float = ring[0]; var depth: float = ring[1]; var base: float = ring[2]; var amp: float = ring[3]
	var treeline: float = ring[4]
	var n := FastNoiseLite.new(); n.seed = int(ring[5]); n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.01; n.fractal_octaves = 4
	var d := FastNoiseLite.new(); d.seed = int(ring[5]) + 5; d.frequency = 0.004; d.fractal_octaves = 3
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var verts: Array = []
	for i in SEGMENTS + 1:
		var a := TAU * float(i) / SEGMENTS
		var crest := _crest(n, a, base, amp)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var row: Array = []
		for j in ROWS:
			var t := float(j) / (ROWS - 1)               # 0 = near foot, ~0.45 = crest, 1 = far side
			var prof := sin(PI * clampf(t / 0.9, 0.0, 1.0)) # rises to the crest, falls away behind it
			var p := dir * (r0 + depth * t)
			var gully := d.get_noise_2d(p.x, p.z)          # spurs and gullies down the faces
			# 2D ridged relief over the whole band: spurs, knolls and saddles (a single crest profile read as a wall)
			var rel := 1.0 - absf(d.get_noise_2d(p.x * 1.7, p.z * 1.7))
			var y := lerpf(FLOOR_Y, crest, prof) + (gully * 45.0 + (rel * rel - 0.45) * 0.30 * (crest - FLOOR_Y)) * prof
			row.append(Vector3(p.x, y, p.z))
		verts.append(row)
	var cn := FastNoiseLite.new(); cn.seed = int(ring[5]) + 9; cn.frequency = 0.006
	# smooth shared-vertex relief (flat-shaded quads read as vertical streaks)
	var flat: PackedVector3Array = []
	for i in SEGMENTS + 1:
		for j in ROWS: flat.append(verts[i][j])
	var nrm := PackedVector3Array(); nrm.resize(flat.size())
	for i in SEGMENTS:
		for j in ROWS - 1:
			var ids := [i * ROWS + j, (i + 1) * ROWS + j, (i + 1) * ROWS + j + 1, i * ROWS + j + 1]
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
		for j in ROWS - 1:
			var a0 := i * ROWS + j; var a1 := (i + 1) * ROWS + j; var a2 := (i + 1) * ROWS + j + 1; var a3 := i * ROWS + j + 1
			for k in [a0, a2, a1, a0, a3, a2]: st.add_index(k)
	# W6 crest fringe: a forested ridge seen against the sky is a saw of spruce tips (TLD), not a smooth line.
	# Vertical strips along each segment's highest vertex; vertex alpha 0 tells the shader to cut the tips.
	var base_n := flat.size()
	var fi := 0
	# Strips run along mesh rows that are a radial local high (crest, spurs, knolls): seen from inside the map those
	# rows are where the land meets the sky. Same row at both ends so the foot lies on a real mesh edge.
	var arcs: Array = []
	for j in ROWS: arcs.append(0.0)
	for i in SEGMENTS:
		for j in range(1, ROWS - 1):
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
	_mat.set_shader_parameter("haze_color", Vector3(c.r, c.g, c.b))
	_mat.set_shader_parameter("haze_density", env.fog_density * HAZE_SCALE)
	_mat.set_shader_parameter("night", 1.0 - smoothstep(0.30, 0.60, env.ambient_light_energy))
	_mat.set_shader_parameter("haze_floor", 1.0 - exp(-env.fog_density * 2400.0) if env.fog_density > 0.004 else 0.0)   # storms still bury them
