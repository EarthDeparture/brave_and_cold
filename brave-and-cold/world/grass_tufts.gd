class_name GrassTufts
extends Node3D
## W25 S2a: dead grass poking through the snow - the TLD signature read of an open field (refs ref04 water tower,
## tld_06 Mystery Lake: pale straw tufts in clumps over every meadow and forest edge). Ours was a bare white sheet.
## Decorative only (the harvestable dry grass stays PlantField's). Streamed 16 m chunks within RANGE of the camera,
## one MultiMesh each, geometry blades (no alpha: no overdraw / sorting), no shadows, shrink-out at the range end
## (no pop, no transparency). Deterministic per chunk (own hash, never the world RNG). Clumped by two noise fields;
## never on roads / trails / buildings (ForestScatter.exclude), ice, steep slopes or inside tree wells.
const CHUNK := 16.0
const RANGE := 52.0          # streamed radius (m); the shader shrinks blades out over the last 12 m
const PER_FRAME := 1         # chunk builds per tick (0.1 s): ~1 ms mean, 2.3 ms worst (perf_grass)
const VARIANTS := 4
const STEP := 1.15           # candidate grid inside a chunk (m)
var terrain: Terrain3D
var exclude: Callable        # (x, z) -> bool
var ice: IceField
var forest: ForestScatter
var target: Node3D           # follows this (the player)
var density := 1.0           # graphics preset scale (Performance 0.6)
var built := 0               # tests / perf counters
var tufts_live := 0
var _chunks: Dictionary = {} # Vector2i -> MultiMeshInstance3D
var _meshes: Array[ArrayMesh] = []
var _mat: ShaderMaterial
var _patch := FastNoiseLite.new()
var _fine := FastNoiseLite.new()
var _t := 0.0

func setup(t: Terrain3D, ex: Callable, ic: IceField, f: ForestScatter, follow: Node3D) -> void:
	terrain = t; exclude = ex; ice = ic; forest = f; target = follow
	_patch.seed = 4417; _patch.frequency = 0.035; _patch.fractal_octaves = 2
	_fine.seed = 9203; _fine.frequency = 0.22; _fine.fractal_octaves = 1
	_mat = ShaderMaterial.new(); _mat.shader = load("res://world/shaders/grass_tuft.gdshader")
	_mat.set_shader_parameter("fade_end", RANGE - 2.0)
	for v in VARIANTS: _meshes.append(tuft_mesh(v))

## One tuft: 12-24 thin tapered blades fanning out of the snow, each a 3-segment strip that bows outward.
## COLOR.r = height along the blade (shader: base -> tip colour, wind), COLOR.g = per-blade tint, COLOR.b = broken tip.
static func tuft_mesh(v: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new(); rng.seed = 7700 + v * 31
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blades := 20 + v * 6
	for b in blades:
		var a := rng.randf() * TAU
		var lean := rng.randf_range(0.15, 0.75)                     # outward bow
		var h := rng.randf_range(0.30, 0.70) * (1.0 if v != 3 else 1.3)   # TLD tufts stand 0.4-0.8 m out of the snow
		var w0 := rng.randf_range(0.006, 0.010)
		var root := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.0, 0.10)
		var dir := Vector3(cos(a), 0, sin(a))
		var side := dir.cross(Vector3.UP).normalized().rotated(Vector3.UP, rng.randf_range(-0.6, 0.6))
		var tint := rng.randf()
		var broken := 1.0 if rng.randf() < 0.25 else 0.0
		var pts: Array[Vector3] = []
		for k in 4:
			var u := float(k) / 3.0
			pts.append(root + dir * lean * h * u * u + Vector3.UP * h * (u - 0.18 * lean * u * u) - Vector3.UP * 0.04)
		for k in 3:
			var u0 := float(k) / 3.0; var u1 := float(k + 1) / 3.0
			var a0 := pts[k] - side * w0 * (1.0 - u0); var b0 := pts[k] + side * w0 * (1.0 - u0)
			var a1 := pts[k + 1] - side * w0 * (1.0 - u1); var b1 := pts[k + 1] + side * w0 * (1.0 - u1)
			var n := (pts[k + 1] - pts[k]).cross(side).normalized()
			n = (n + Vector3.UP * 1.5).normalized()   # lit like a soft clump, not edge-on blades (TLD grass is flat-lit)
			for q in [[a0, u0], [b0, u0], [a1, u1], [b0, u0], [b1, u1], [a1, u1]]:
				st.set_color(Color(q[1], tint, broken)); st.set_normal(n); st.add_vertex(q[0])
	return st.commit()

func _process(delta: float) -> void:
	if target == null or terrain == null: return
	_t -= delta
	if _t > 0.0: return
	_t = 0.1
	var p := target.global_position
	var c0 := Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK))
	var r := int(ceil(RANGE / CHUNK))
	var want: Array[Vector2i] = []
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var k := Vector2i(c0.x + dx, c0.y + dz)
			var cx := (float(k.x) + 0.5) * CHUNK; var cz := (float(k.y) + 0.5) * CHUNK
			if Vector2(cx - p.x, cz - p.z).length() < RANGE + CHUNK * 0.71: want.append(k)
	want.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - c0).length_squared() < (b - c0).length_squared())
	var made := 0
	for k in want:
		if _chunks.has(k): continue
		_chunks[k] = _build_chunk(k); made += 1
		if made >= PER_FRAME: break
	for k: Vector2i in _chunks.keys():
		var cx := (float(k.x) + 0.5) * CHUNK; var cz := (float(k.y) + 0.5) * CHUNK
		if Vector2(cx - p.x, cz - p.z).length() > RANGE + CHUNK * 1.6:
			var mi: MultiMeshInstance3D = _chunks[k]
			if mi != null: tufts_live -= mi.multimesh.instance_count; mi.queue_free()
			_chunks.erase(k)

## Build every chunk in range now (loading screen / tests).
func warm(at: Vector3) -> void:
	var keep := _t
	var p := target
	var tmp := Node3D.new(); add_child(tmp); tmp.global_position = at; target = tmp
	for i in 40:
		_t = 0.0; _process(0.0)
	target = p; tmp.queue_free(); _t = keep

static func _h(a: int, b: int, s: int) -> float:
	var h := (a * 73856093) ^ (b * 19349663) ^ (s * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xFFFF) / 65535.0

func _ok(x: float, z: float) -> bool:
	if exclude.is_valid() and bool(exclude.call(x, z)): return false
	if ice != null and not is_nan(ice.ice_at(x, z)): return false
	var n: Vector3 = terrain.data.get_normal(Vector3(x, 0, z))
	if not n.is_finite() or n.y < 0.86: return false     # > ~30 deg: wind-scoured, rock
	return true

func _build_chunk(k: Vector2i) -> MultiMeshInstance3D:
	var xfs: Array[Transform3D] = []
	var x0 := float(k.x) * CHUNK; var z0 := float(k.y) * CHUNK
	var trunks: Array = forest.circles_in(Rect2(x0 - 3, z0 - 3, CHUNK + 6, CHUNK + 6)) if forest != null else []
	var n := int(CHUNK / STEP)
	for j in n:
		for i in n:
			var hx := _h(k.x * 64 + i, k.y * 64 + j, 1); var hz := _h(k.x * 64 + i, k.y * 64 + j, 2)
			var x := x0 + (float(i) + hx) * STEP; var z := z0 + (float(j) + hz) * STEP
			# clumps: big patch field x fine break-up; open meadows full, patchy elsewhere
			var patch := _patch.get_noise_2d(x, z) * 0.5 + 0.5
			var fine := _fine.get_noise_2d(x, z) * 0.5 + 0.5
			var keep := smoothstep(0.42, 0.62, patch) * (0.45 + 0.55 * fine)
			if _h(k.x * 64 + i, k.y * 64 + j, 3) > keep * 0.85 * density: continue
			var near := 0; var well := false
			for tv in trunks:
				var d := Vector2(x - tv.x, z - tv.y).length()
				if d < tv.z + 1.1: well = true; break     # tree wells are bare
				if d < 6.0: near += 1
			if well: continue
			if near > 0 and _h(k.x * 64 + i, k.y * 64 + j, 7) > 1.0 / (1.0 + 0.45 * near): continue   # thins under canopy
			if not _ok(x, z): continue
			var y: float = IceField.lift(terrain.data.get_height(Vector3(x, 0, z)), x, z)
			if is_nan(y): continue
			# a clump, not a stalk: 2-6 tufts packed within ~0.4 m (TLD fields are mats of clumps)
			var nc := 2 + int(_h(k.x * 64 + i, k.y * 64 + j, 8) * 4.0 * keep + 0.5)
			for c in nc:
				var ca := _h(k.x * 64 + i + c * 7, k.y * 64 + j, 9) * TAU
				var cr := 0.0 if c == 0 else 0.12 + 0.28 * _h(k.x * 64 + i, k.y * 64 + j + c * 5, 10)
				var px := x + cos(ca) * cr; var pz := z + sin(ca) * cr
				var s := lerpf(0.6, 1.25, _h(k.x * 64 + i + c, k.y * 64 + j, 4)) * lerpf(0.85, 1.2, patch) * (1.0 if c == 0 else 0.8)
				var b := Basis(Vector3.UP, _h(k.x * 64 + i, k.y * 64 + j + c, 5) * TAU).scaled(Vector3(s, s * lerpf(0.8, 1.2, fine), s))
				xfs.append(Transform3D(b, Vector3(px, y, pz)))
	# one draw per chunk: the chunk's tufts share one blade-count variant (hash), variety comes from scale / yaw
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _meshes[(k.x * 7 + k.y * 13) & (VARIANTS - 1)]
	mm.instance_count = xfs.size()
	for i in xfs.size(): mm.set_instance_transform(i, xfs[i])
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = RANGE + CHUNK
	mi.layers = 1
	add_child(mi)
	built += 1; tufts_live += xfs.size()
	return mi
