class_name ForestScatter
extends Node3D
## Scatters conifers from the real lidar canopy-height mask (canopy.png: 8-bit, metres/40).
## Chunked MultiMeshes with visibility ranges so distant crowns are culled.

const CHUNK := 128
var _chunk_m := CHUNK
const SPACING := 5.0
const MIN_CANOPY_M := 6.0
const LOD_FADE := 15.0
const VIS_END := 1800.0   # P4: far crowns reach the far hills (700 m left them bare white domes); 2600 cost ~3 ms worst view, the terrain forest-mass carries the rest
var near_end := 140.0
const BASE_VARIANT_COUNT := 3
const VARIANTS := ["spruce_a", "spruce_b", "spruce_c", "snow_pine_open", "snow_fir_full", "snow_spruce_wind", "snow_snag", "winter_birch"]
const TREE_UNIT_M := 1.0  # source models are 1.0 high; scale = real canopy height

var detail_enabled := false
var diversity_enabled := true  # Presentation only; legacy profile retains its original three trees.
var crown_quality_enabled := true # Visual resources only; scatter/save identities are unchanged.
var weather: Weather
var terrain: Terrain3D
var map_dir := "res://data/maps/valley_b"
var tree_count := 0
var excluded := 0
var exclude: Callable  # (x, z) -> bool: skip trees here (roads, buildings)
## W18 outpost clearings: (x, z) -> bool. Unlike `exclude` it is tested only AFTER a root's RNG rolls, so clearing
## never shifts the stream: every tree outside it keeps its position, look and saved felled key.
var clear_zone: Callable
var outpost_cleared := 0
var _rng_trunks: Dictionary = {}  # every root the RNG produced (cleared ones too): understory iterates this
const TRUNK_CELL := 8.0
var _trunks: Dictionary = {}  # Vector2i cell -> Array of Vector3(x, z, radius)
var _obst: Dictionary = {}    # F1 understory solids (rocks, deadfall, stumps): same grid, never chopped or sight-blocking
var _near_insts: Array[GeometryInstance3D] = []  # lod0 per chunk/variant
var _far_insts: Array[GeometryInstance3D] = []   # lod1 card crowns
var _shadow_proxies: Array[GeometryInstance3D] = []
var _big: Dictionary = {}   # PF2: Vector3i(big cell x, z, variant) -> MultiMesh of the far cards past BIG_BEGIN
const BIG_BEGIN := 420.0
const IMP_ALBEDO := "res://assets/environment_detail/impostors/impostor_albedo.png"
const IMP_NORMAL := "res://assets/environment_detail/impostors/impostor_normal.png"
const IMP_META := "res://assets/environment_detail/impostors/impostors.json"
var imp_begin := 180.0      # W19r: trees are still 40-60 px tall at 180 m: the cards keep them to here
var _imp: Dictionary = {}   # Vector2i chunk -> impostor MultiMesh (all variants)
var _imp_insts: Array[GeometryInstance3D] = []
var _imp_mat: ShaderMaterial
var _imp_mesh: QuadMesh
const BIG_FADE := 25.0
const BIG_KEEP := 0.6     # far density LOD past BIG_BEGIN (trees there are < 20 px wide)
const BIG_WIDEN := 1.22   # kept trees widen so the stand keeps its coverage
var view_scale := 1.0
var _mms: Dictionary = {}  # Vector3i(chunk x, chunk z, variant) -> [MultiMesh lod0, lod1]
var _meshes: Array[Mesh] = []
var _mat: Material
const UBER_SHADER := "res://world/shaders/boreal_detail.gdshader"
const KIND_SHADERS := {"bark": "res://world/shaders/boreal_bark.gdshader", "crown": "res://world/shaders/boreal_crown.gdshader", "snow": "res://world/shaders/boreal_snow.gdshader", "twig": "res://world/shaders/boreal_twig.gdshader"}
var _kind_mats := {}   # PF1: "bark" / "crown" / "snow" -> ShaderMaterial (wind follows the uber's)
var _half := 0
var felled: Dictionary = {}  # "ix,iz" -> true (trees cut down by the player)
var chop_hp: Dictionary = {}  # tree key -> remaining hits
## Optional build progress (0..1), a coroutine the build awaits every few rows so the
## loading overlay can draw. Unset (tests, tools): build runs straight through, unchanged.
## Yielding never touches the RNG, so tree identities (felled-tree saves) are identical.
var progress: Callable
## Menu diorama: pre-baked instances {variant_index: PackedFloat32Array (12 floats per
## Transform3D)} from export_region() of a real game build. When set, build() skips the
## scatter loop and instances exactly these trees with the same meshes / material / LOD.
var baked: Dictionary = {}


static func tree_key(x: float, z: float) -> String:
	return "%d,%d" % [roundi(x * 2.0), roundi(z * 2.0)]


static func tree_height_from_r(r: float) -> float:
	return (r - 0.12) / 0.012


static func hits_total(h: float) -> float:
	return clampf(roundf(h * 1.2), 10.0, 32.0)


func tree_mesh(vi: int) -> Mesh:
	return _meshes[vi]


func tree_mat() -> Material:
	return _mat


## Nearest standing tree trunk surface within reach (xz). With need_facing the tree must be in front of fwd.
## `accept` (optional) gets Vector3(x, z, r) of a candidate trunk and may veto it (the game uses it for "is the crosshair on it").
func nearest_tree(pos: Vector3, fwd: Vector3, reach: float, need_facing: bool = true, accept: Callable = Callable()) -> Dictionary:
	var best := {}
	var bd := 1e9
	var f2 := Vector2(fwd.x, fwd.z)
	f2 = f2.normalized() if f2.length() > 0.001 else Vector2(0, -1)
	var cx := int(floor(pos.x / TRUNK_CELL))
	var cz := int(floor(pos.z / TRUNK_CELL))
	var rc := int(ceil((reach + 1.0) / TRUNK_CELL))
	for oz in range(-rc, rc + 1):
		for ox in range(-rc, rc + 1):
			var arr = _trunks.get(Vector2i(cx + ox, cz + oz))
			if arr == null:
				continue
			for tv: Vector3 in (arr as Array):
				var to := Vector2(tv.x - pos.x, tv.y - pos.z)
				var d := to.length() - tv.z
				if d > reach or d >= bd:
					continue
				if need_facing and to.length() > 0.001 and to.normalized().dot(f2) < 0.55:
					continue
				if accept.is_valid() and not accept.call(tv):
					continue
				bd = d
				best = {"x": tv.x, "z": tv.y, "r": tv.z, "h": tree_height_from_r(tv.z), "d": d}
	return best


## Remove a tree (collision + all instances). Returns {x,z,r,h,vi,origin,basis} or {} if not found.
func fell(x: float, z: float) -> Dictionary:
	var ck := Vector2i(int(floor(x / TRUNK_CELL)), int(floor(z / TRUNK_CELL)))
	var arr = _trunks.get(ck)
	if arr == null:
		return {}
	var r := -1.0
	for i in range((arr as Array).size()):
		var tv: Vector3 = arr[i]
		if absf(tv.x - x) < 0.02 and absf(tv.y - z) < 0.02:
			r = tv.z
			(arr as Array).remove_at(i)
			break
	if r < 0.0:
		return {}
	var kx := int(floor((x + _half) / _chunk_m))
	var kz := int(floor((z + _half) / _chunk_m))
	for vi in range(VARIANTS.size()):
		var pair = _mms.get(Vector3i(kx, kz, vi))
		if pair == null:
			continue
		var mm0: MultiMesh = pair[0]
		for i in range(mm0.instance_count):
			var xf := mm0.get_instance_transform(i)
			if absf(xf.origin.x - x) < 0.05 and absf(xf.origin.z - z) < 0.05 and xf.basis.get_scale().y > 0.01:
				for mm: MultiMesh in pair:
					mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), xf.origin))
				var imm: MultiMesh = _imp.get(Vector2i(kx, kz))
				if imm != null:
					for j in range(imm.instance_count):
						var ix := imm.get_instance_transform(j)
						if absf(ix.origin.x - xf.origin.x) < 0.05 and absf(ix.origin.z - xf.origin.z) < 0.05:
							imm.set_instance_transform(j, Transform3D(Basis().scaled(Vector3.ZERO), ix.origin)); break
				var bmm: MultiMesh = _big.get(Vector3i(kx >> 2, kz >> 2, vi))
				if bmm != null:
					for j in range(bmm.instance_count):
						var bx := bmm.get_instance_transform(j)
						if absf(bx.origin.x - xf.origin.x) < 0.05 and absf(bx.origin.z - xf.origin.z) < 0.05:
							bmm.set_instance_transform(j, Transform3D(Basis().scaled(Vector3.ZERO), bx.origin)); break
				felled[tree_key(x, z)] = true
				return {"x": x, "z": z, "r": r, "h": tree_height_from_r(r), "vi": vi, "origin": xf.origin, "basis": xf.basis}
	felled[tree_key(x, z)] = true
	return {"x": x, "z": z, "r": r, "h": tree_height_from_r(r), "vi": 0, "origin": Vector3(x, 0, z), "basis": Basis()}


## Re-apply saved felled trees. Returns the fell infos (for stumps).
func apply_felled(keys: Array) -> Array:
	var out: Array = []
	for k in keys:
		var p := String(k).split(",")
		if p.size() != 2:
			continue
		var info := fell(float(p[0]) / 2.0, float(p[1]) / 2.0)
		if not info.is_empty():
			out.append(info)
	return out


## How many trunks stand on the xz segment a->b (capped at 6). Used for sight occlusion (each trunk ~ -25 % range).
func trunks_on_segment(ax: float, az: float, bx: float, bz: float) -> int:
	var dx := bx - ax
	var dz := bz - az
	var len := sqrt(dx * dx + dz * dz)
	if len < 0.01:
		return 0
	var steps := int(ceil(len / 4.0))
	var seen: Array[Vector2i] = []
	var n := 0
	var l2 := len * len
	for i in range(steps + 1):
		var t := float(i) / float(maxi(steps, 1))
		var px := ax + dx * t
		var pz := az + dz * t
		var fx := px / TRUNK_CELL
		var fz := pz / TRUNK_CELL
		var cx := int(floor(fx))
		var cz := int(floor(fz))
		var cells: Array[Vector2i] = [Vector2i(cx, cz)]
		var ex := fx - float(cx)
		var ez := fz - float(cz)
		if ex < 0.15:
			cells.append(Vector2i(cx - 1, cz))
		elif ex > 0.85:
			cells.append(Vector2i(cx + 1, cz))
		if ez < 0.15:
			cells.append(Vector2i(cx, cz - 1))
		elif ez > 0.85:
			cells.append(Vector2i(cx, cz + 1))
		for c in cells:
			if seen.has(c):
				continue
			seen.append(c)
			var arr = _trunks.get(c)
			if arr == null:
				continue
			for tv: Vector3 in (arr as Array):
				var u := clampf(((tv.x - ax) * dx + (tv.y - az) * dz) / l2, 0.0, 1.0)
				var qx := ax + dx * u - tv.x
				var qz := az + dz * u - tv.y
				var rr: float = tv.z + 0.25
				if qx * qx + qz * qz < rr * rr:
					n += 1
					if n >= 6:
						return 6
	return n


func add_obstacle(x: float, z: float, r: float) -> void:
	var ck := Vector2i(int(floor(x / TRUNK_CELL)), int(floor(z / TRUNK_CELL)))
	if not _obst.has(ck):
		_obst[ck] = []
	(_obst[ck] as Array).append(Vector3(x, z, r))


## W21: every trunk / understory solid circle Vector3(x, z, r) overlapping the xz rect (the ragdoll patch rasterises
## these instead of calling resolve_trunks per sample).
func circles_in(rect: Rect2) -> Array:
	var out: Array = []
	for cz in range(int(floor(rect.position.y / TRUNK_CELL)) - 1, int(floor(rect.end.y / TRUNK_CELL)) + 2):
		for cx in range(int(floor(rect.position.x / TRUNK_CELL)) - 1, int(floor(rect.end.x / TRUNK_CELL)) + 2):
			for src: Dictionary in [_trunks, _obst]:
				var arr = src.get(Vector2i(cx, cz))
				if arr == null: continue
				for t: Vector3 in (arr as Array):
					if t.x + t.z >= rect.position.x and t.x - t.z <= rect.end.x and t.y + t.z >= rect.position.y and t.y - t.z <= rect.end.y: out.append(t)
	return out


## Push a circle (x,z,r) out of any trunk (or understory solid) it overlaps. Returns corrected xz.
func resolve_trunks(x: float, z: float, r: float) -> Vector2:
	var p := Vector2(x, z)
	var cx := int(floor(x / TRUNK_CELL))
	var cz := int(floor(z / TRUNK_CELL))
	for oz in range(-1, 2):
		for ox in range(-1, 2):
			var arr = _trunks.get(Vector2i(cx + ox, cz + oz))
			if arr == null:
				continue
			for t: Vector3 in (arr as Array):
				var d := p - Vector2(t.x, t.y)
				var minr: float = t.z + r
				var l := d.length()
				if l < minr:
					p = Vector2(t.x, t.y) + (d / maxf(l, 0.0001)) * minr if l > 0.0001 else p + Vector2(minr, 0)
	if _obst.is_empty():
		return p
	for oz in range(-1, 2):
		for ox in range(-1, 2):
			var arr2 = _obst.get(Vector2i(cx + ox, cz + oz))
			if arr2 == null:
				continue
			for t: Vector3 in (arr2 as Array):
				var d := p - Vector2(t.x, t.y)
				var minr: float = t.z + r
				var l := d.length()
				if l < minr:
					p = Vector2(t.x, t.y) + (d / maxf(l, 0.0001)) * minr if l > 0.0001 else p + Vector2(minr, 0)
	return p


var clearing_skipped := 0
var grove_added := 0
var steep_added := 0


func _cut(x: float, z: float) -> bool:
	if clear_zone.is_valid() and bool(clear_zone.call(x, z)):
		outpost_cleared += 1
		return true
	return false


func _rng_add(ck: Vector2i, tv: Vector3) -> void:
	if not clear_zone.is_valid():
		return
	if not _rng_trunks.has(ck):
		_rng_trunks[ck] = []
	(_rng_trunks[ck] as Array).append(tv)


## The roots in RNG order, cleared ones included (identical to _trunks when nothing is cleared).
func rng_trunks() -> Dictionary:
	return _rng_trunks if clear_zone.is_valid() else _trunks


static func _hash01(a: int, b: int) -> float:
	var h := (a * 73856093) ^ (b * 19349663)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xFFFFFF) / 16777216.0


func build(t: Terrain3D, seed_value: int = 1337) -> void:
	terrain = t
	Settings.load_all()
	# Smaller visual groups keep the denser near crowns local to the camera.
	# Roots and species use the same RNG; trunk collision has its own grid.
	_chunk_m = 64 if detail_enabled and crown_quality_enabled else CHUNK
	var meta = JSON.parse_string(FileAccess.get_file_as_string(map_dir + "/meta.json"))
	var size_m: int = int(meta["size_m"])
	var half := size_m / 2
	var canopy := MapIO.load_png(map_dir + "/canopy.png")
	var slope := MapIO.load_png(map_dir + "/slope.png")
	canopy.convert(Image.FORMAT_L8)
	slope.convert(Image.FORMAT_L8)
	var water := MapIO.load_png(map_dir + "/water_mask.png")
	water.convert(Image.FORMAT_L8)

	var meshes: Array[Mesh] = []
	_half = half
	var far_meshes: Array[Mesh] = []
	var variant_count := VARIANTS.size() if detail_enabled and diversity_enabled else BASE_VARIANT_COUNT
	for vi in range(variant_count):
		var v: String = VARIANTS[vi]
		var bank := "res://assets/environment_detail/tree_diversity" if vi >= BASE_VARIANT_COUNT else ("res://assets/environment_detail/trees" if detail_enabled else "res://assets/models/trees")
		if detail_enabled and crown_quality_enabled and vi < 6:
			bank = "res://assets/environment_detail/forest_quality"
		meshes.append(_load_mesh(bank + "/%s.glb" % v))
		far_meshes.append(_load_mesh(bank + "/%s_far.glb" % v))
	var mat: Material
	if detail_enabled:
		# The denser authored crowns are needed at walking distance. Use their
		# matching, snow-loaded far silhouettes sooner than the legacy bank.
		near_end = (85.0 if crown_quality_enabled else 140.0) * _near_k()   # F3 crowns are ~30 % heavier: hand over to far cards at 85 m (was 100)
		var surface := ShaderMaterial.new()
		surface.shader = preload("res://world/shaders/boreal_detail.gdshader")
		surface.set_shader_parameter("bough_albedo", preload("res://assets/environment_detail/textures/bough_albedo.png"))
		surface.set_shader_parameter("crown_spray_atlas",crown_quality_enabled)
		if crown_quality_enabled:
			surface.set_shader_parameter("bough_albedo", preload("res://assets/environment_detail/forest_quality/crown_sprays.png"))
		surface.set_shader_parameter("diversity_albedo", preload("res://assets/environment_detail/tree_diversity/winter_twigs.png"))
		surface.set_shader_parameter("diversity_far_albedo", preload("res://assets/environment_detail/tree_diversity/winter_boughs_far.png"))
		surface.set_shader_parameter("diversity_bark", preload("res://assets/environment_detail/tree_diversity/winter_bark.png"))
		surface.set_shader_parameter("diversity_bark_normal", preload("res://assets/environment_detail/tree_diversity/winter_bark_normal.png"))
		if crown_quality_enabled:
			surface.set_shader_parameter("diversity_bark", preload("res://assets/environment_detail/forest_quality/winter_bark.png"))
			surface.set_shader_parameter("diversity_bark_normal", preload("res://assets/environment_detail/forest_quality/winter_bark_normal.png"))
		mat = surface
		# PF1 (W19l): the forest draws per-kind materials (perf_gpu split: the uber alpha-tested A2C material was
		# ~17 of the 25 ms trail frame - a plain opaque swap did 24.8 -> 7.4 ms). Bark goes opaque (early-z),
		# crowns and snow keep A2C. The uber stays for overrides (falling trees, saplings, backdrop).
		_kind_mats.clear()
		for k: String in KIND_SHADERS:
			var km := ShaderMaterial.new()
			km.shader = load(KIND_SHADERS[k])
			for u: Dictionary in km.shader.get_shader_uniform_list():
				var v: Variant = surface.get_shader_parameter(u["name"])
				if v != null: km.set_shader_parameter(u["name"], v)
			_kind_mats[k] = km
		_aa_on = -1
		if not OS.get_cmdline_user_args().has("forest_uber=1"):
			for vi in meshes.size():
				meshes[vi] = _split_kinds(meshes[vi])   # near crowns only: the far cards stay one surface (PF2)
	else:
		var surface := StandardMaterial3D.new()
		surface.vertex_color_use_as_albedo = true
		surface.roughness = 1.0
		surface.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat = surface

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var habitat := FastNoiseLite.new()
	habitat.seed = seed_value + 701
	habitat.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	habitat.frequency = 0.0035
	habitat.fractal_octaves = 2
	# F1 clumps and clearings (TLD: stands broken by openings, tight groves): a stateless noise + position hash, so
	# the scatter RNG's rolls - and every saved felled-tree key - stay exactly as before
	var clump := FastNoiseLite.new()
	clump.seed = seed_value + 911
	clump.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	clump.frequency = 0.022
	clump.fractal_octaves = 2
	var clumped := true   # every profile: tree roots (saves, collision, sight) must not depend on graphics options
	_mat = mat
	# chunk key -> per-variant transform arrays
	var buckets := {}
	var gx := int(size_m / SPACING)
	for iy in range(gx if baked.is_empty() else 0):
		if progress.is_valid() and iy % 2 == 0:   # W15: the callback only yields once ~25 ms has piled up
			await progress.call(0.7 * float(iy) / float(gx))
		for ix in range(gx):
			var px := int((ix + rng.randf()) * SPACING)
			var py := int((iy + rng.randf()) * SPACING)
			if px >= size_m or py >= size_m:
				continue
			var c_m: float = canopy.get_pixel(px, py).r * 255.0 / 255.0 * 40.0
			if c_m < MIN_CANOPY_M:
				continue
			if slope.get_pixel(px, py).r * 90.0 > 34.0:
				continue
			if _near_water(water, px, py):
				continue
			# density falls off in sparse canopy so edges break up naturally
			if rng.randf() > clampf((c_m - MIN_CANOPY_M) / 10.0 + 0.25, 0.0, 1.0):
				continue
			var wx := float(px - half) + 0.5
			var wz := float(py - half) + 0.5
			if exclude.is_valid() and exclude.call(wx, wz):
				excluded += 1
				continue
			var h: float = terrain.data.get_height(Vector3(wx, 0, wz))
			if is_nan(h):
				continue
			var height_m := clampf(c_m * rng.randf_range(0.9, 1.1), 5.0, 26.0)
			var girth := height_m * rng.randf_range(0.9, 1.3)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(girth, height_m, girth))
			var key := Vector2i(int(floor((wx + half) / _chunk_m)), int(floor((wz + half) / _chunk_m)))
			# Consume precisely the old random roll. Adding a new RNG call here
			# shifts every later root and breaks saved felled-tree coordinates.
			var roll := rng.randi()
			var vi := roll % BASE_VARIANT_COUNT
			if variant_count > BASE_VARIANT_COUNT:
				vi = _winter_variant(roll, habitat.get_noise_2d(wx, wz), h, slope.get_pixel(px, py).r * 90.0, height_m)
			var cn := clump.get_noise_2d(wx, wz) if clumped else 0.0
			var hsh := _hash01(ix, iy)
			if clumped and hsh > smoothstep(-0.55, -0.15, cn):
				clearing_skipped += 1
				continue   # an opening in the stand (no RNG consumed after this point: later trees are unchanged)
			if not buckets.has(key):
				var arrays: Array = []
				for unused in range(variant_count): arrays.append([])
				buckets[key] = arrays
			buckets[key][vi].append(Transform3D(b, Vector3(wx, h - 0.15, wz)))
			tree_count += 1
			var ck := Vector2i(int(floor(wx / TRUNK_CELL)), int(floor(wz / TRUNK_CELL)))
			var tv := Vector3(wx, wz, 0.12 + 0.012 * height_m)
			_rng_add(ck, tv)
			if _cut(wx, wz):
				tree_count -= 1
				(buckets[key][vi] as Array).pop_back()
			else:
				if not _trunks.has(ck):
					_trunks[ck] = []
				(_trunks[ck] as Array).append(tv)
			if clumped and cn > 0.22 and _hash01(iy + 7919, ix + 104729) < 0.65:
				# grove core: a younger tree crowded in beside this one (hash-placed, deterministic)
				var a2 := _hash01(ix * 31 + 7, iy * 17 + 3) * TAU
				var d2 := 1.7 + 1.3 * _hash01(ix + 3, iy + 5)
				var x2 := wx + cos(a2) * d2
				var z2 := wz + sin(a2) * d2
				var h2: float = terrain.data.get_height(Vector3(x2, 0, z2))
				var cut2 := false
				if not is_nan(h2) and not (exclude.is_valid() and exclude.call(x2, z2)) and clear_zone.is_valid():
					cut2 = _cut(x2, z2)
					_rng_add(Vector2i(int(floor(x2 / TRUNK_CELL)), int(floor(z2 / TRUNK_CELL))), Vector3(x2, z2, 0.12 + 0.012 * height_m * (0.55 + 0.3 * _hash01(ix + 11, iy + 13))))
				if not cut2 and not is_nan(h2) and not (exclude.is_valid() and exclude.call(x2, z2)):
					var hm2 := height_m * (0.55 + 0.3 * _hash01(ix + 11, iy + 13))
					var b2 := Basis(Vector3.UP, a2 * 3.7).scaled(Vector3(hm2 * 1.05, hm2, hm2 * 1.05))
					var key2 := Vector2i(int(floor((x2 + half) / _chunk_m)), int(floor((z2 + half) / _chunk_m)))
					if not buckets.has(key2):
						var arrays2: Array = []
						for unused in range(variant_count): arrays2.append([])
						buckets[key2] = arrays2
					buckets[key2][vi].append(Transform3D(b2, Vector3(x2, h2 - 0.15, z2)))
					tree_count += 1
					grove_added += 1
					var ck2 := Vector2i(int(floor(x2 / TRUNK_CELL)), int(floor(z2 / TRUNK_CELL)))
					if not _trunks.has(ck2):
						_trunks[ck2] = []
					(_trunks[ck2] as Array).append(Vector3(x2, z2, 0.12 + 0.012 * hm2))

	# W6 steep stands: the lidar canopy says the 34-48 deg valley walls are forested (98 % of those cells), but the
	# main pass skips >34 deg, which left the walls behind the hamlet as bare grey bedrock. A separate pass with its
	# own RNG (the main RNG's rolls and every saved felled-tree key stay as before): sparser, shorter, weathered trees.
	steep_added = 0
	var srng := RandomNumberGenerator.new()
	srng.seed = seed_value + 4409
	for iy in range(gx if baked.is_empty() else 0):
		if progress.is_valid() and iy % 2 == 0:
			await progress.call(0.7 + 0.15 * float(iy) / float(gx))
		for ix in range(gx):
			var px := int((ix + srng.randf()) * SPACING)
			var py := int((iy + srng.randf()) * SPACING)
			var keep := srng.randf()
			var roll := srng.randi()
			if px >= size_m or py >= size_m:
				continue
			var sd: float = slope.get_pixel(px, py).r * 90.0
			if sd <= 34.0 or sd > 48.0:
				continue
			var c_m: float = canopy.get_pixel(px, py).r * 40.0
			if c_m < MIN_CANOPY_M or _near_water(water, px, py):
				continue
			# rock breaks the stand up more as it steepens (TLD walls: dark spruce between snow-held ledges)
			if keep > clampf((c_m - MIN_CANOPY_M) / 10.0 + 0.25, 0.0, 1.0) * lerpf(0.85, 0.45, (sd - 34.0) / 14.0):
				continue
			var wx := float(px - half) + 0.5
			var wz := float(py - half) + 0.5
			if exclude.is_valid() and exclude.call(wx, wz):
				continue
			var h: float = terrain.data.get_height(Vector3(wx, 0, wz))
			if is_nan(h):
				continue
			var height_m := clampf(c_m * (0.75 + 0.25 * float(roll % 1000) / 1000.0), 5.0, 22.0)
			if clear_zone.is_valid():
				_rng_add(Vector2i(int(floor(wx / TRUNK_CELL)), int(floor(wz / TRUNK_CELL))), Vector3(wx, wz, 0.12 + 0.012 * height_m))
				if _cut(wx, wz):
					continue
			var b := Basis(Vector3.UP, float(roll % 6283) / 1000.0).scaled(Vector3(height_m * 1.0, height_m, height_m * 1.0))
			var vi := roll % BASE_VARIANT_COUNT
			if variant_count > BASE_VARIANT_COUNT:
				vi = _winter_variant(roll, habitat.get_noise_2d(wx, wz), h, sd, height_m)
			var key := Vector2i(int(floor((wx + half) / _chunk_m)), int(floor((wz + half) / _chunk_m)))
			if not buckets.has(key):
				var arrays: Array = []
				for unused in range(variant_count): arrays.append([])
				buckets[key] = arrays
			# sunk deeper: on a 40 deg face the downhill side of the trunk would float at -0.15
			buckets[key][vi].append(Transform3D(b, Vector3(wx, h - 0.6, wz)))
			tree_count += 1
			steep_added += 1
			var ck := Vector2i(int(floor(wx / TRUNK_CELL)), int(floor(wz / TRUNK_CELL)))
			if not _trunks.has(ck):
				_trunks[ck] = []
			(_trunks[ck] as Array).append(Vector3(wx, wz, 0.12 + 0.012 * height_m))

	if not baked.is_empty():
		_fill_baked(buckets, variant_count)
	_meshes = meshes
	_near_insts.clear(); _far_insts.clear(); _shadow_proxies.clear(); _big.clear()
	# PF2 (W19n): the far cards were one draw per 64 m chunk per variant out to 1.8 km - ~6700 draws from the lookout
	# deck, 14-17 ms of render-thread CPU (31 fps at the airfield facing the hill). Past BIG_BEGIN they draw from
	# 4 x 4-chunk cells instead (one draw per 256 m cell per variant); the 64 m far tier ends where every big cell
	# has taken over (no gap: a band where a few trees draw twice).
	var big_on := not OS.get_cmdline_user_args().has("forest_big=0")
	var big_xf := {}
	# W19r impostor tier: past IMP_BEGIN every tree is one baked camera-facing quad (all variants of a 64 m chunk in
	# one draw) - replaces the far cards beyond IMP_BEGIN and the 256 m big cells. `imp=0` for A/B.
	_imp.clear(); _imp_insts.clear()
	var imp_on := detail_enabled and crown_quality_enabled and variant_count == VARIANTS.size() and ResourceLoader.exists(IMP_ALBEDO) and not OS.get_cmdline_user_args().has("imp=0")
	if imp_on:
		big_on = false
		_imp_mat = _impostor_material()
	var built_chunks := 0
	for key in buckets:
		built_chunks += 1
		if progress.is_valid() and built_chunks % 4 == 0:
			await progress.call(0.85 + 0.15 * float(built_chunks) / float(buckets.size()))
		var per_variant: Array = buckets[key]
		# one box for every LOD of this chunk (near / far cards / impostor): the visibility-range hand-overs then
		# measure the same distance, so no tree is ever between two tiers
		var cbox := _chunk_box(per_variant, variant_count) if imp_on else AABB()
		for vi in range(variant_count):
			var xf: Array = per_variant[vi]
			if xf.is_empty():
				continue
			var pair: Array = []
			for lod in range(2):
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = meshes[vi] if lod == 0 else far_meshes[vi]
				mm.instance_count = xf.size()
				for i in range(xf.size()):
					mm.set_instance_transform(i, xf[i])
				if imp_on: mm.custom_aabb = cbox
				var inst := MultiMeshInstance3D.new()
				inst.multimesh = mm
				inst.material_override = null if _is_split(mm.mesh) else mat
				if lod == 0:
					_near_insts.append(inst)
					# W3: dithered cross-fade over 15 m (a hard switch popped whole 64 m chunks at once, and both
					# LODs were drawn together for 10 m)
					inst.visibility_range_end = near_end
					inst.visibility_range_end_margin = LOD_FADE
					inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
				else:
					_far_insts.append(inst)
					inst.visibility_range_begin = near_end + LOD_FADE
					inst.visibility_range_begin_margin = LOD_FADE
					inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
					inst.visibility_range_end = _vis_end()
					if imp_on:
						inst.visibility_range_end = imp_begin
						inst.visibility_range_end_margin = LOD_FADE
					if big_on:
						# end this chunk exactly where its big cell has faded in: |cam-chunk| > B + |chunk-cell| implies
						# |cam-cell| > B (no gap), and the double-drawn band stays narrow
						var cc := mm.get_aabb().get_center()
						var bc := Vector3(((key.x >> 2) * 4 + 2) * _chunk_m - _half, cc.y, ((key.y >> 2) * 4 + 2) * _chunk_m - _half)
						inst.visibility_range_end = BIG_BEGIN + BIG_FADE + cc.distance_to(bc) + 24.0
						inst.visibility_range_end_margin = BIG_FADE
						var bk := Vector3i(key.x >> 2, key.y >> 2, vi)
						if not big_xf.has(bk): big_xf[bk] = []
						for tx: Transform3D in xf:   # far density LOD: ~60 % of the trees, the kept ones a little wider
							if _hash01(int(tx.origin.x * 10.0) + 77011, int(tx.origin.z * 10.0) + 991) < BIG_KEEP:
								(big_xf[bk] as Array).append(Transform3D(tx.basis.scaled_local(Vector3(BIG_WIDEN, 1.0, BIG_WIDEN)), tx.origin))
				inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(inst)
				pair.append(mm)
			if Settings.forest_shadow_proxies():
				# Performance preset: near crowns stop casting; the few-card far crown casts in their place.
				(get_child(get_child_count() - 2) as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var proxy := MultiMeshInstance3D.new()
				proxy.multimesh = pair[1]
				proxy.material_override = null if _is_split(pair[1].mesh) else mat
				proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				proxy.visibility_range_end = near_end + 20.0
				_shadow_proxies.append(proxy)
				add_child(proxy)
			_mms[Vector3i(key.x, key.y, vi)] = pair
		if imp_on:
			var ixf: Array = []; var ivi: Array = []
			for vi in range(variant_count):
				for tq: Transform3D in per_variant[vi]:
					ixf.append(tq); ivi.append(vi)
			if not ixf.is_empty():
				var imm := MultiMesh.new()
				imm.transform_format = MultiMesh.TRANSFORM_3D
				imm.use_custom_data = true
				imm.mesh = _imp_quad()
				imm.instance_count = ixf.size()
				for i in range(ixf.size()):
					imm.set_instance_transform(i, ixf[i])
					imm.set_instance_custom_data(i, Color(float(ivi[i]), 0, 0, 0))
				imm.custom_aabb = cbox
				var ii := MultiMeshInstance3D.new()
				ii.multimesh = imm
				ii.material_override = _imp_mat
				ii.visibility_range_begin = imp_begin + LOD_FADE
				ii.visibility_range_begin_margin = LOD_FADE
				ii.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
				ii.visibility_range_end = _vis_end()
				ii.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(ii)
				_imp[Vector2i(key.x, key.y)] = imm
				_imp_insts.append(ii)
	for bk: Vector3i in big_xf:
		var arr: Array = big_xf[bk]
		var bmm := MultiMesh.new()
		bmm.transform_format = MultiMesh.TRANSFORM_3D
		bmm.mesh = far_meshes[bk.z]
		bmm.instance_count = arr.size()
		for i in range(arr.size()): bmm.set_instance_transform(i, arr[i])
		var bi := MultiMeshInstance3D.new()
		bi.multimesh = bmm
		bi.material_override = null if _is_split(bmm.mesh) else mat
		bi.visibility_range_begin = BIG_BEGIN
		bi.visibility_range_begin_margin = BIG_FADE
		bi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		bi.visibility_range_end = _vis_end()
		bi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bi)
		_big[bk] = bmm
	print("FOREST_EXCL ", excluded, " outpost_cleared ", outpost_cleared)
	print("FOREST_TREES ", tree_count, " chunks ", buckets.size(), " clearing_skipped ", clearing_skipped, " grove_added ", grove_added, " steep_added ", steep_added)
	if variant_count > BASE_VARIANT_COUNT:
		var counts := {}
		for key: Vector3i in _mms: counts[VARIANTS[key.z]] = int(counts.get(VARIANTS[key.z], 0)) + (_mms[key][0] as MultiMesh).instance_count
		print("FOREST_DIVERSITY ", counts)


func _fill_baked(buckets: Dictionary, variant_count: int) -> void:
	for vk: Variant in baked.keys():
		var vi := int(vk)
		if vi >= variant_count: continue
		var f: PackedFloat32Array = baked[vk]
		for i in range(0, f.size() - 11, 12):
			var xf := Transform3D(Basis(Vector3(f[i], f[i + 1], f[i + 2]), Vector3(f[i + 3], f[i + 4], f[i + 5]), Vector3(f[i + 6], f[i + 7], f[i + 8])), Vector3(f[i + 9], f[i + 10], f[i + 11]))
			var key := Vector2i(int(floor((xf.origin.x + _half) / _chunk_m)), int(floor((xf.origin.z + _half) / _chunk_m)))
			if not buckets.has(key):
				var arrays: Array = []
				for unused in range(variant_count): arrays.append([])
				buckets[key] = arrays
			buckets[key][vi].append(xf)
			tree_count += 1


## Standing trees within `radius` of `center` (xz), per variant, for the menu diorama bake.
## (Packed arrays are value types: collect in plain Arrays, convert once at the end.)
func export_region(center: Vector2, radius: float) -> Dictionary:
	var acc := {}
	for key: Vector3i in _mms:
		var mm: MultiMesh = _mms[key][0]
		for i in range(mm.instance_count):
			var xf := mm.get_instance_transform(i)
			if xf.basis.get_scale().y < 0.01: continue   # felled
			if Vector2(xf.origin.x, xf.origin.z).distance_to(center) > radius: continue
			if not acc.has(key.z): acc[key.z] = []
			var b := xf.basis
			(acc[key.z] as Array).append_array([b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z, xf.origin.x, xf.origin.y, xf.origin.z])
	var out := {}
	for k in acc: out[k] = PackedFloat32Array(acc[k])
	return out


func _winter_variant(roll: int, habitat: float, elevation: float, slope: float, height: float) -> int:
	var choice := float((roll >> 8) & 65535) / 65535.0
	if choice < 0.032 and absf(habitat) > 0.18: return 6  # Deadwood pockets; avoid a rare species draw in every chunk.
	if elevation < 115.0 and slope < 16.0 and height < 23.0 and habitat < -0.32:
		if choice < 0.32: return 7  # Sheltered leafless birch pockets.
		if choice < 0.65: return 4
	elif elevation > 175.0 and habitat < 0.15:
		if choice < 0.48: return 5  # Exposed upper-slope weathered crowns.
	elif habitat > 0.18:
		if choice < 0.65: return 3  # Open-crowned pine stands.
	elif habitat < -0.18:
		if choice < 0.62: return 4
	# Closely related legacy spruces form local cohorts instead of paying for all
	# three nearly identical meshes in every chunk of every new species stand.
	# This affects presentation only; the disabled profile keeps the original roll.
	return 0 if habitat < -0.10 else (2 if habitat > 0.10 else 1)


func _load_mesh(path: String) -> Mesh:
	var scene := load(path) as PackedScene
	var n := scene.instantiate()
	var found: Mesh = null
	for c in n.find_children("*", "MeshInstance3D", true, false):
		found = (c as MeshInstance3D).mesh
		break
	n.queue_free()
	return found


func _impostor_material() -> ShaderMaterial:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("imp_begin="): imp_begin = float(a.substr(10))
	var m := ShaderMaterial.new()
	m.shader = load("res://world/shaders/boreal_impostor.gdshader")
	m.set_shader_parameter("imp_albedo", load(IMP_ALBEDO))
	m.set_shader_parameter("imp_normal", load(IMP_NORMAL))
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(IMP_META))
	var fh := PackedFloat32Array(); var fb := PackedFloat32Array()
	for f: Dictionary in meta["frames"]:
		fh.append(float(f["h"])); fb.append(float(f["bot"]))
	m.set_shader_parameter("frame_h", fh)
	m.set_shader_parameter("frame_bot", fb)
	m.set_shader_parameter("aspect", float(meta["fw"]) / float(meta["fh"]))
	return m


func _imp_quad() -> QuadMesh:
	if _imp_mesh == null:
		_imp_mesh = QuadMesh.new(); _imp_mesh.size = Vector2.ONE
	return _imp_mesh


## Every tree of a chunk, crowns included (a 1 m tree mesh scaled by its height, crown radius ~0.35 of it).
func _chunk_box(per_variant: Array, variant_count: int) -> AABB:
	var lo := Vector3(INF, INF, INF); var hi := Vector3(-INF, -INF, -INF)
	for vi in range(variant_count):
		for t: Transform3D in per_variant[vi]:
			var h := t.basis.get_scale().y
			var r := h * 0.4 + 1.0
			lo = lo.min(t.origin - Vector3(r, 2.0, r)); hi = hi.max(t.origin + Vector3(r, h * 1.12, r))
	if lo.x == INF: return AABB()
	return AABB(lo, hi - lo)


## PF1: one surface per kind, each with its own material: bark (COLOR.a < .22, incl. birch bark), birch twigs
## (.22 - .30), crown cards (.30 - .8), snow clumps (>= .8). Vertex data is shared; only the index lists split.
func _split_kinds(m: Mesh) -> Mesh:
	if m == null or m.get_surface_count() != 1 or _kind_mats.is_empty(): return m
	var a := m.surface_get_arrays(0)
	var cols: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	if cols.is_empty() or idx.is_empty(): return m
	var parts := _split_idx(idx, cols)
	# keep the importer's auto LODs (a split without them drew 15x the triangles: 1.4 M -> 21 M on the trail)
	var lod_parts := []   # [edge_length, {kind -> indices}]
	var sd := RenderingServer.mesh_get_surface(m.get_rid(), 0)
	var wide: bool = int(sd.get("vertex_count", 0)) > 65535
	for lod: Dictionary in sd.get("lods", []):
		var ba: PackedByteArray = lod.get("index_data", PackedByteArray())
		var li := PackedInt32Array()
		if wide: li = ba.to_int32_array()
		else:
			li.resize(ba.size() / 2)
			for i in li.size(): li[i] = ba.decode_u16(i * 2)
		lod_parts.append([float(lod.get("edge_length", 0.0)), _split_idx(li, cols)])
	var out := ArrayMesh.new()
	for key: String in ["bark", "crown", "twig", "snow"]:
		var sub: PackedInt32Array = parts[key]
		if sub.is_empty(): continue
		var b := a.duplicate()
		b[Mesh.ARRAY_INDEX] = sub
		var lods := {}
		var last := sub.size()
		for lp: Array in lod_parts:   # the renderer wants each LOD strictly smaller than the one before
			var lsub: PackedInt32Array = (lp[1] as Dictionary)[key]
			if not lsub.is_empty() and lsub.size() < last:
				lods[float(lp[0])] = lsub; last = lsub.size()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b, [], lods)
		out.surface_set_material(out.get_surface_count() - 1, _kind_mats[key])
		out.surface_set_name(out.get_surface_count() - 1, key)
	out.custom_aabb = m.get_aabb()
	out.resource_name = m.resource_name
	out.set_meta("pf1_split", true)
	return out


static func _split_idx(idx: PackedInt32Array, cols: PackedColorArray) -> Dictionary:
	var bark := PackedInt32Array(); var crown := PackedInt32Array(); var snow := PackedInt32Array(); var twig := PackedInt32Array()
	for t in range(0, idx.size() - 2, 3):
		var k := cols[idx[t]].a
		if k < 0.22: bark.append(idx[t]); bark.append(idx[t + 1]); bark.append(idx[t + 2])
		elif k >= 0.8: snow.append(idx[t]); snow.append(idx[t + 1]); snow.append(idx[t + 2])
		elif k < 0.30: twig.append(idx[t]); twig.append(idx[t + 1]); twig.append(idx[t + 2])
		else: crown.append(idx[t]); crown.append(idx[t + 1]); crown.append(idx[t + 2])
	return {"bark": bark, "crown": crown, "snow": snow, "twig": twig}


static func _is_split(m: Mesh) -> bool:
	return m != null and m.has_meta("pf1_split")


func _near_water(w: Image, px: int, py: int) -> bool:
	for d in [Vector2i(0, 0), Vector2i(4, 0), Vector2i(-4, 0), Vector2i(0, 4), Vector2i(0, -4)]:
		var x := clampi(px + d.x, 0, w.get_width() - 1)
		var y := clampi(py + d.y, 0, w.get_height() - 1)
		if w.get_pixel(x, y).r > 0.5:
			return true
	return false

func update_detail_appearance() -> void:
	if detail_enabled and _mat is ShaderMaterial and weather != null:
		for surface: ShaderMaterial in [_mat as ShaderMaterial] + _kind_mats.values():
			surface.set_shader_parameter("wind_direction",weather.wind_dir)
			surface.set_shader_parameter("wind_speed",weather.wind)
			surface.set_shader_parameter("wind_phase",weather._t)

func _process(_delta: float) -> void:
	update_detail_appearance()
	sync_aa()

## PF1: A2C (alpha_to_coverage + ALPHA_ANTIALIASING_EDGE) only means something with MSAA; without it the edge mode
## cost ~5 ms on the trail for nothing (perf_gpu crown_steps). Crowns, twigs, snow and the uber follow the
## viewport's MSAA (Options can change it live; a swap compiles once).
var _aa_on := -1
func sync_aa() -> void:
	if not detail_enabled or _kind_mats.is_empty() or not is_inside_tree(): return
	var on := get_viewport().msaa_3d != Viewport.MSAA_DISABLED or OS.get_cmdline_user_args().has("force_a2c=1")   # A/B
	if int(on) == _aa_on: return
	_aa_on = int(on)
	for k: String in _kind_mats:
		if k != "bark": (_kind_mats[k] as ShaderMaterial).shader = load(aa_shader(KIND_SHADERS[k], on))
	if _mat is ShaderMaterial: (_mat as ShaderMaterial).shader = load(aa_shader(UBER_SHADER, on))

static func aa_shader(path: String, msaa: bool) -> String:
	return path if msaa else path.replace(".gdshader", "_noaa.gdshader")

## Scope LOD: visibility ranges are camera distance, blind to FOV. Through glass the
## far card crowns are magnified to near-view size, so push the full-crown tier out
## by s (1 = normal view). Only the narrow scope frustum renders the extra crowns.
func set_view_scale(s: float) -> void:
	if absf(s - view_scale) < 0.01: return
	view_scale = s
	for inst in _near_insts: inst.visibility_range_end = near_end * s
	for inst in _far_insts:
		inst.visibility_range_begin = near_end * s + LOD_FADE
		if not _imp_insts.is_empty(): inst.visibility_range_end = imp_begin * s
	for inst in _imp_insts: inst.visibility_range_begin = imp_begin * s + LOD_FADE
	for inst in _shadow_proxies: inst.visibility_range_end = near_end * s + 20.0


## Far-crown reach (perf probes pass forest_vis=<m>; default covers the whole tile from the lookout)
static func _vis_end() -> float:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("forest_vis="): return float(a.substr(11))
	return VIS_END

static func _near_k() -> float:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("forest_near_k="): return float(a.substr(14))
	return 1.0
