class_name OutpostTower
extends Node3D
## W19d: Camp Northwind's control tower. A height-aware structure (Player.spatial_structures, like FireLookout):
## an outside steel switchback stair to a catwalk at 9.2 m and a glazed cab. All of it is data from the manifest
## ('surfaces': stepped flights / flat landings, 'blockers': rails and cab walls active over a height band), so
## the generator and the walking agree by construction. The plinth stays an OutpostBlock tile for zombies and
## bullets; the player passes over it once up the stair (OutpostBlock.pass_above).
const REACH := 0.95            # a surface within this of the feet is the one stood on (same as the lookout)
const STAIR_SPEED := 0.8
var m: Dictionary = {}
var world: Node3D
var stock := {}
var _surf: Array = []          # {r: Rect2, y0, y1, axis, dir, steps}
var _block: Array = []         # {r: Rect2, y0, y1}
var _cab := Rect2()
var _ft := 9.2
var _cab_top := 11.7


func setup(entry: Dictionary, model: Node3D, pos: Vector3, yaw: float) -> void:
	m = entry
	position = pos
	rotation.y = yaw
	add_child(model)
	model.position = Vector3.ZERO
	model.rotation = Vector3.ZERO
	for s: Dictionary in m.get("surfaces", []):
		var r: Array = s.rect
		_surf.append({"r": Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3])), "y0": float(s.y0), "y1": float(s.y1),
			"axis": String(s.get("axis", "")), "dir": int(s.get("dir", 0)), "steps": int(s.get("steps", 1))})
	for b: Dictionary in m.get("blockers", []):
		var r2: Array = b.rect
		_block.append({"r": Rect2(float(r2[0]), float(r2[1]), float(r2[2]), float(r2[3])), "y0": float(b.y0), "y1": float(b.y1)})
	var c: Array = m.get("cab", [-3.2, -3.2, 6.4, 6.4])
	_cab = Rect2(float(c[0]), float(c[1]), float(c[2]), float(c[3]))
	_ft = float(m.get("floor_top", 9.2))
	_cab_top = float(m.get("cab_ceiling", _ft + 2.5))


## Height of one surface at local xz (NAN off it). Flights are stepped like real treads (feet, footsteps); the
## camera gets the continuous ramp (smooth climb).
func _surface_h(s: Dictionary, p: Vector2, ramp := false) -> float:
	var r: Rect2 = s.r
	if not r.has_point(p): return NAN
	if String(s.axis) == "": return float(s.y0)
	var t := (p.y - r.position.y) / r.size.y
	if int(s.dir) < 0: t = 1.0 - t
	t = clampf(t, 0.0, 1.0)
	if ramp: return lerpf(float(s.y0), float(s.y1), t)
	var n := int(s.steps)
	return lerpf(float(s.y0), float(s.y1), float(clampi(int(ceil(t * n)), 1, n)) / float(n))


func _floor_local(p: Vector2, foot_y: float, ramp := false) -> float:
	var best := NAN
	for s: Dictionary in _surf:
		var h := _surface_h(s, p, ramp)
		if is_nan(h) or absf(h - foot_y) > REACH: continue
		if is_nan(best) or absf(h - foot_y) < absf(best - foot_y): best = h
	return best


func floor_at_world(foot: Vector3, _terrain_height: float = NAN) -> float:
	var p := to_local(foot)
	var h := _floor_local(Vector2(p.x, p.z), p.y)
	return NAN if is_nan(h) else global_position.y + h


func camera_floor_at_world(foot: Vector3, _terrain_height: float = NAN) -> float:
	var p := to_local(foot)
	var stepped := _floor_local(Vector2(p.x, p.z), p.y)
	if is_nan(stepped): return NAN
	var h := _floor_local(Vector2(p.x, p.z), p.y, true)
	return global_position.y + (stepped if is_nan(h) else h)


func speed_mult_at(foot: Vector3) -> float:
	var p := to_local(foot)
	for s: Dictionary in _surf:
		if String(s.axis) != "" and not is_nan(_surface_h(s, Vector2(p.x, p.z))) and absf(_surface_h(s, Vector2(p.x, p.z)) - p.y) < REACH:
			return STAIR_SPEED
	return 1.0


## Rails and cab walls: each one is solid only over its own height band (a rail at 9 m is air at the foot of the stair).
func resolve_at(candidate: Vector3, previous: Vector3, radius: float) -> Vector2:
	var p := to_local(candidate)
	var old := to_local(previous)
	if Vector2(p.x, p.z).length() > 14.0: return Vector2(candidate.x, candidate.z)
	var q := Vector2(p.x, p.z)
	var moved := false
	for b: Dictionary in _block:
		if old.y < float(b.y0) - 0.2 or old.y > float(b.y1): continue
		var r: Rect2 = b.r
		var cx := clampf(q.x, r.position.x, r.end.x)
		var cz := clampf(q.y, r.position.y, r.end.y)
		var dv := q - Vector2(cx, cz)
		var dl := dv.length()
		if dl >= radius: continue
		moved = true
		if dl > 0.0001:
			q = Vector2(cx, cz) + dv / dl * radius
		else:   # inside: back out the way it came
			q = Vector2(old.x, old.z)
	if not moved: return Vector2(candidate.x, candidate.z)
	var w := to_global(Vector3(q.x, p.y, q.y))
	return Vector2(w.x, w.z)


func contains_room(eye: Vector3) -> bool:
	var p := to_local(eye)
	return _cab.grow(-0.1).has_point(Vector2(p.x, p.z)) and p.y > _ft + 0.3 and p.y < _cab_top


func is_sheltered_at(eye: Vector3) -> bool:
	return contains_room(eye)


func ceiling_at_world(eye: Vector3) -> float:
	var p := to_local(eye)
	if _cab.has_point(Vector2(p.x, p.z)) and p.y > _ft - 0.2 and p.y < _cab_top: return global_position.y + _cab_top
	return INF


## Is a foot point up on the tower (stair, catwalk, cab)? The plinth tile lets the player pass over it then.
func foot_up(foot: Vector3) -> bool:
	return not is_nan(floor_at_world(foot)) and to_local(foot).y > 1.2


# ------------------------------------------------------------------ loot / actions / save (OutpostHQ pattern)
func build_stock(w: Node3D, saved: Dictionary = {}) -> void:
	world = w
	var sv: Dictionary = saved.get("stock", {})
	for e: Dictionary in m.get("loot", []):
		var c := StorageChest.new()
		c.visual_enabled = false
		add_child(c)
		c.position = Vector3(float(e.pos[0]), float(e.pos[1]), float(e.pos[2]))
		stock[e.id] = c
		if sv.has(e.id): c.load_dict(sv[e.id])
		else:
			for pair: Array in LOOT.get(e.id, []): c.put(pair[0], pair[1], 1.0, 0.0)


const LOOT := {
	"atc_console": [["cell_batteries", 2], ["flashlight", 1], ["flare", 2]],
	"atc_locker": [["parka", 1], ["toque", 1], ["beans", 1]],
}


func actions() -> Array:
	if world == null or world.opening == null: return []
	var op: LookoutOpening = world.opening
	var out: Array = []
	for e: Dictionary in m.get("loot", []):
		var c: StorageChest = stock.get(e.id)
		if c != null:
			out.append(op._action(to_global(Vector3(float(e.pos[0]), float(e.pos[1]), float(e.pos[2]))), String(e.name) + ("" if not c.is_empty() else " (empty)"), func() -> void: world.gear.open_chest(c), 0, 0.02))
	for e: Dictionary in m.get("reads", []):
		out.append(op._action(to_global(Vector3(float(e.pos[0]), float(e.pos[1]), float(e.pos[2]))), String(e.name), read.bind(String(e.id)), 0, 0.01))
	return out


func read(id: String) -> void:
	if id == "traffic_log":
		world.reading.open("Northwind tower • traffic log", "TUE 1520  MEDEVAC 1 inbound from North Ridge, 6 POB. Landed 1541.\nTUE 1735  MEDEVAC 1 inbound, 5 POB + 2 litters. Landed 1802. Last light.\nWED 0610  District: hold all flights. Reason not given.\nWED 0930  MEDEVAC 1 crew reports passengers 'not right'. Crew to the decon line.\nWED 2140  Lost the gate. Lights out on the apron. Tower door barred.\nTHU 0412  C-GNWD (Beaver), CO + 3, departing rwy 35 without clearance. No reply.\nTHU 0418  Engine note changed at the far end. Then nothing.\nTHU 0430  Radar on battery. I've left the obstruction light on. Someone will see it.\n\nPencilled in the margin: they can't do the stairs well. Stay up here.", world.player, world.hud)


func state_dict() -> Dictionary:
	var sd := {}
	for k: String in stock: sd[k] = (stock[k] as StorageChest).to_dict()
	return {"stock": sd}
