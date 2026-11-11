class_name OutpostBackdrop
extends Node3D
## W18 R1: Camp Northwind sits in the SW corner of the 2 km lidar tile. Past the tile edge the horizon ring's
## near band stood ~150 m from the strip as one smooth snow wall (a stadium bowl), over a flat white plain.
## Fix: the near ring is fitted to the tile edge over the W and S sides (edge_fit: it starts at the edge, at the
## edge's height, and rises as forested foothills), and a band of real far-LOD spruce stands on its first ~170 m
## so the tile's forest does not stop on a line. Render only; own RNG.
const HALF := 1024.0
const LO := -2750.0          # tree scatter extent (x and z)
const HI := 420.0
const TREE_BAND := 170.0     # metres past the tile edge with real trees
const TREE_R := 1250.0       # only within this of the camp (nobody sees this band from the hamlet)

var terrain: Terrain3D
var camp := Vector2.ZERO
var tree_count := 0
var _west := PackedFloat32Array()    # tile edge heights, x = -HALF, index = z + HALF
var _south := PackedFloat32Array()   # z = -HALF, index = x + HALF
var _west_f := PackedFloat32Array()  # tile forest cover along the edges (0 open snow .. 1 closed stand)
var _south_f := PackedFloat32Array()
var _g := FastNoiseLite.new()
var _ridges: HorizonRidges


func setup(t: Terrain3D, camp_xz: Vector2) -> void:
	terrain = t
	camp = camp_xz
	_g.seed = 4473; _g.frequency = 0.011; _g.fractal_octaves = 2
	_west.resize(2048); _south.resize(2048); _west_f.resize(2048); _south_f.resize(2048)
	for i in 2048:
		var a := -HALF + float(i) + 0.5
		_west[i] = _edge_h(-HALF + 1.0, a)
		_south[i] = _edge_h(a, -HALF + 1.0)
	# the apron carries on whatever the tile shows at its edge: open snow where the tile is open, stands where it is
	# forested (one dark band against a white tile slope read as a seam from the air)
	var canopy := MapIO.load_png("res://data/maps/valley_b/canopy.png")
	if canopy != null:
		canopy.convert(Image.FORMAT_L8)
		var raw_w := PackedFloat32Array(); raw_w.resize(2048)
		var raw_s := PackedFloat32Array(); raw_s.resize(2048)
		for i in 2048:
			var sw := 0.0; var ss := 0.0
			for d in 24:   # 24 m deep strip inside the edge
				sw += smoothstep(4.0, 14.0, canopy.get_pixel(d, i).r * 40.0)
				ss += smoothstep(4.0, 14.0, canopy.get_pixel(i, d).r * 40.0)
			raw_w[i] = sw / 24.0; raw_s[i] = ss / 24.0
		for i in 2048:   # +-30 m along the edge
			var aw := 0.0; var as_ := 0.0; var c := 0
			for j in range(maxi(i - 30, 0), mini(i + 31, 2048)): aw += raw_w[j]; as_ += raw_s[j]; c += 1
			_west_f[i] = aw / c; _south_f[i] = as_ / c
	else:
		_west_f.fill(0.7); _south_f.fill(0.7)


func _edge_h(x: float, z: float) -> float:
	var h: float = terrain.data.get_height(Vector3(x, 0, z))
	return 183.0 if is_nan(h) else h


## How far outside the tile (SW sides only) a point lies; negative = inside.
static func outside(x: float, z: float) -> float:
	return maxf(-HALF - x, -HALF - z)


## The edge height this point continues: nearest point on the west or south tile edge.
func edge_height(x: float, z: float) -> float:
	var hw: float = _west[clampi(int(z + HALF), 0, 2047)]
	var hs: float = _south[clampi(int(x + HALF), 0, 2047)]
	if x < -HALF and z < -HALF:
		var k := clampf(((-HALF - x) - (-HALF - z)) / 200.0 * 0.5 + 0.5, 0.0, 1.0)   # corner: blend the two edges
		return lerpf(hs, hw, k)
	return hw if x < -HALF else hs


## Forest cover the apron shows here: the edge's own cover, tending to a forested valley 400 m out.
func cover(x: float, z: float) -> float:
	var fw: float = _west_f[clampi(int(z + HALF), 0, 2047)]
	var fs: float = _south_f[clampi(int(x + HALF), 0, 2047)]
	var fe := fw if x < -HALF and (z >= -HALF or (-HALF - x) > (-HALF - z)) else fs
	return lerpf(fe, 0.85, smoothstep(30.0, 450.0, maxf(outside(x, z), 0.0)))


## For HorizonRidges.edge_fit: angle (rad, +x towards +z) -> Vector3(weight, start radius, floor y).
func edge_fit(a: float) -> Vector3:
	var deg := rad_to_deg(a)
	var w := smoothstep(122.0, 150.0, deg) * (1.0 - smoothstep(300.0, 328.0, deg))
	if w <= 0.0: return Vector3.ZERO
	var c := cos(a); var sn := sin(a)
	var rb := HALF / maxf(absf(c), absf(sn))
	var e := Vector2(c, sn) * (rb - 6.0)
	return Vector3(w, rb - 6.0, _edge_h(clampf(e.x, -HALF + 1.0, HALF - 1.0), clampf(e.y, -HALF + 1.0, HALF - 1.0)) - 1.5)


func build(ridges: HorizonRidges, tree_meshes: Array, tree_mat: Material) -> void:
	_ridges = ridges
	if ridges != null and not tree_meshes.is_empty() and tree_mat != null:
		_build_trees(tree_meshes, tree_mat)
	print("OUTPOST_BACKDROP trees ", tree_count)


func _build_trees(meshes: Array, mat: Material) -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 90417
	var buckets := {}   # Vector3i(cx, cz, variant) -> Array[Transform3D]
	var sp := 7.0
	var x := LO
	while x < HI:
		var z := LO
		while z < HI:
			var px := x + rng.randf() * sp; var pz := z + rng.randf() * sp
			var keep := rng.randf(); var roll := rng.randi()
			z += sp
			var o := outside(px, pz)
			if o < 2.0 or o > TREE_BAND or Vector2(px, pz).distance_to(camp) > TREE_R: continue
			var dens := 0.85 * cover(px, pz) * (1.0 - smoothstep(TREE_BAND * 0.45, TREE_BAND, o))
			dens *= smoothstep(0.62, 0.40, _g.get_noise_2d(px * 0.35 + 40.0, pz * 0.35) * 0.5 + 0.5)   # glades
			if keep > dens: continue
			var h := _ridges.near_height(px, pz)
			if is_nan(h): continue
			var tall := lerpf(9.0, 20.0, float(roll % 1000) / 1000.0)
			var vi := (roll / 1000) % meshes.size()
			var b := Basis(Vector3.UP, float(roll % 6283) / 1000.0).scaled(Vector3(tall, tall, tall))
			var key := Vector3i(int(floor(px / 256.0)), int(floor(pz / 256.0)), vi)
			if not buckets.has(key): buckets[key] = []
			(buckets[key] as Array).append(Transform3D(b, Vector3(px, h - 0.4, pz)))
			tree_count += 1
		x += sp
	for key: Vector3i in buckets:
		var xf: Array = buckets[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[key.z]
		mm.instance_count = xf.size()
		for i in xf.size(): mm.set_instance_transform(i, xf[i])
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = mm
		inst.material_override = mat
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inst.visibility_range_end = 1900.0
		add_child(inst)
