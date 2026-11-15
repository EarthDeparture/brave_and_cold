class_name TerrainOccluder
extends RefCounted
## PF4 (W19o): the ground hides what is behind it. A coarse, conservative copy of the terrain (16 m grid, each
## vertex at the LOWEST height within 12 m, then 2.5 m further down) as an occluder: Godot's occlusion culling
## skips forest chunks / buildings wholly behind a ridge. It sits under the real surface everywhere, so it can only
## hide what the real ground hides. Built after the outpost grading (it samples the final heights).
const STEP := 16.0
const REACH := 12.0
const SINK := 2.5

static func build(terrain: Terrain3D, size_m: float) -> OccluderInstance3D:
	if terrain == null or terrain.data == null: return null
	var half := size_m * 0.5
	var n := int(size_m / STEP) + 1
	var verts := PackedVector3Array(); verts.resize(n * n)
	for iz in n:
		for ix in n:
			var x := -half + ix * STEP; var z := -half + iz * STEP
			var lo := INF
			for oz in [-REACH, 0.0, REACH]:
				for ox in [-REACH, 0.0, REACH]:
					var h: float = terrain.data.get_height(Vector3(clampf(x + ox, -half, half), 0.0, clampf(z + oz, -half, half)))
					if not is_nan(h): lo = minf(lo, h)
			if lo == INF: lo = -1000.0
			verts[iz * n + ix] = Vector3(x, lo - SINK, z)
	var idx := PackedInt32Array()
	for iz in n - 1:
		for ix in n - 1:
			var a := iz * n + ix; var b := a + 1; var c := a + n; var d := c + 1
			idx.append_array([a, c, b, b, c, d])
	var occ := ArrayOccluder3D.new()
	occ.set_arrays(verts, idx)
	var oi := OccluderInstance3D.new()
	oi.name = "TerrainOccluder"
	oi.occluder = occ
	return oi
