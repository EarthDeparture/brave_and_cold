class_name BuildingOccluder
extends RefCounted
## PF7 (W19p): a box building's four walls as an occluder, with every window and the door cut out (plus a margin),
## so standing inside a cabin / store / hut the engine skips the forest and town behind the walls (the forest was
## ~4 ms of an indoor frame: perf_gpu split, store / cabin). The walls stop at TOP above the floor (below every
## eave): the occluder is always smaller than the real wall, so it can only hide what the wall hides.
const TOP := 2.2          # m above the floor
const MARGIN := 0.08      # every hole grows by this on each side

## owner: Cabin / Store / Hut (consts HX, HZ, FLOOR_LOCAL_Y, DOOR_HALF; door centred on the +Z wall;
## Opening children for the windows).
static func make(owner: Node3D, hx: float, hz: float, floor_y: float, door_half: float) -> OccluderInstance3D:
	var holes := {"px": [], "nx": [], "pz": [], "nz": []}   # wall -> [Rect2(u, v, w, h)] (u along the wall, v height)
	(holes["pz"] as Array).append(Rect2(-door_half - MARGIN, floor_y - 1.0, 2.0 * (door_half + MARGIN), TOP + 2.0))   # the door column, full height
	for c in owner.get_children():
		if not (c is Opening): continue
		var o := c as Opening
		var p := o.position
		var wall := ""
		if absf(p.x - hx) < 0.4: wall = "px"
		elif absf(p.x + hx) < 0.4: wall = "nx"
		elif absf(p.z - hz) < 0.4: wall = "pz"
		elif absf(p.z + hz) < 0.4: wall = "nz"
		if wall == "": return null   # an opening we cannot place on a wall: no occluder at all (never hide wrongly)
		var u := p.z if wall in ["px", "nx"] else p.x
		(holes[wall] as Array).append(Rect2(u - o.w * 0.5 - MARGIN, p.y - o.h * 0.5 - MARGIN, o.w + 2.0 * MARGIN, o.h + 2.0 * MARGIN))
	var verts := PackedVector3Array(); var idx := PackedInt32Array()
	for wall: String in holes:
		var along := hz if wall in ["px", "nx"] else hx
		_wall(verts, idx, wall, hx, hz, Rect2(-along, floor_y, 2.0 * along, TOP), holes[wall])
	if idx.is_empty(): return null
	var occ := ArrayOccluder3D.new(); occ.set_arrays(verts, idx)
	var oi := OccluderInstance3D.new(); oi.name = "WallOccluder"; oi.occluder = occ
	owner.add_child(oi)
	return oi

## Cut the wall rect into a grid at every hole edge; keep the cells outside all holes.
static func _wall(verts: PackedVector3Array, idx: PackedInt32Array, wall: String, hx: float, hz: float, r: Rect2, hs: Array) -> void:
	var us := [r.position.x, r.end.x]; var vs := [r.position.y, r.end.y]
	for h: Rect2 in hs:
		for u in [h.position.x, h.end.x]: if u > r.position.x and u < r.end.x: us.append(u)
		for v in [h.position.y, h.end.y]: if v > r.position.y and v < r.end.y: vs.append(v)
	us.sort(); vs.sort()
	for i in us.size() - 1:
		for j in vs.size() - 1:
			var cell := Rect2(us[i], vs[j], us[i + 1] - us[i], vs[j + 1] - vs[j])
			if cell.size.x < 0.01 or cell.size.y < 0.01: continue
			var c := cell.get_center(); var hit := false
			for h: Rect2 in hs: if h.has_point(c): hit = true; break
			if hit: continue
			var base := verts.size()
			for k in 4:
				var u: float = cell.position.x + (cell.size.x if k == 1 or k == 2 else 0.0)
				var v: float = cell.position.y + (cell.size.y if k >= 2 else 0.0)
				match wall:
					"px": verts.append(Vector3(hx, v, u))
					"nx": verts.append(Vector3(-hx, v, u))
					"pz": verts.append(Vector3(u, v, hz))
					_: verts.append(Vector3(u, v, -hz))
			idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
