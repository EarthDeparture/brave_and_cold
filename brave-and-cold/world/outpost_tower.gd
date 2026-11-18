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
var door_open := true
var door_hp := 120.0
var door_broken := false
var _door_pivot: Node3D
var _door_tween: Tween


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
	_build_cab_door()


func _build_cab_door() -> void:
	_door_pivot = Node3D.new()
	_door_pivot.position = Vector3(3.2, _ft, 1.5)
	add_child(_door_pivot)
	var leaf := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.07, 2.12, 0.96)
	leaf.mesh = mesh
	leaf.position = Vector3(0, 1.06, 0.48)
	leaf.material_override = Outpost.shared_material("Olive")
	_door_pivot.add_child(leaf)
	var handle := MeshInstance3D.new()
	var handle_mesh := BoxMesh.new()
	handle_mesh.size = Vector3(0.14, 0.045, 0.13)
	handle.mesh = handle_mesh
	handle.position = Vector3(0, 1.0, 0.84)
	handle.material_override = Outpost.shared_material("Steel")
	_door_pivot.add_child(handle)
	_pose_door()


func _pose_door(animate := false) -> void:
	var target := -PI * 0.5 if door_open else 0.0
	if _door_tween != null and _door_tween.is_running(): _door_tween.kill()
	if animate:
		_door_tween = create_tween()
		_door_tween.tween_property(_door_pivot, "rotation:y", target, 0.45).set_trans(Tween.TRANS_SINE)
	else:
		_door_pivot.rotation.y = target


func toggle_door() -> void:
	if door_broken: return
	door_open = not door_open
	_pose_door(true)


func door_world_pos() -> Vector3:
	return to_global(Vector3(3.2, _ft + 1.15, 2.0))


func bash_door(damage: float) -> void:
	if door_open or door_broken: return
	door_hp = maxf(0.0, door_hp - damage)
	if door_hp <= 0.0:
		door_broken = true
		door_open = true
		_pose_door(true)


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
	var active_blockers := _block
	if not door_open:
		active_blockers = _block.duplicate()
		active_blockers.append({"r": Rect2(3.14, 1.5, 0.12, 1.0), "y0": _ft - 0.3, "y1": _cab_top})
	for b: Dictionary in active_blockers:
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


# ------------------------------------------------------------------ W19g: infected climb the stair
## The route up, in tower-local space: stair foot, each flight's ends via the landings, the top landing, the rail gap,
## through the cab door. Infected that follow it are slow on the treads (CLIMB_SPEED) - the cab is no safe room.
const CLIMB_SPEED := 0.55
static var WP: Array = _climb_wp()


## Foot, then per flight: its bottom tread, its top tread, the landing, across to the next lane; then the top
## landing, the rail gap, through the cab door. Points sit on the real treads (a straight foot-to-landing line
## lifted off the flight and the walker dithered at its top).
static func _climb_wp() -> Array:
	var lanes := [5.0, 6.1]
	var rise := 9.1 / 4.0
	var out: Array = [Vector3(5.0, 0.0, 3.4)]
	for f in 4:
		var zb := 1.9 if f % 2 == 0 else -1.9
		var lz := -2.5 if f % 2 == 0 else 2.5
		out.append(Vector3(lanes[f % 2], f * rise, zb))
		out.append(Vector3(lanes[f % 2], (f + 1) * rise, -zb))
		out.append(Vector3(lanes[f % 2], (f + 1) * rise, lz))
		if f < 3: out.append(Vector3(lanes[(f + 1) % 2], (f + 1) * rise, lz))
	out.append_array([Vector3(4.6, 9.1, 2.5), Vector3(3.7, 9.1, 2.0), Vector3(2.4, 9.1, 2.0), Vector3(0.6, 9.1, 0.6)])
	return out


static func _seg_d(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	var d := p - (a + ab * t)
	return Vector2(d.x, d.z).length() + absf(d.y) * 2.0   # height counts double: the flights stack 4.5 m apart


func _up_local(l: Vector3) -> bool:
	return l.y > 0.6 and not is_nan(_floor_local(Vector2(l.x, l.z), l.y))


## Next point for a walker at `wpos` heading for `goal`, or Vector3.INF when the tower has nothing to say (both on
## the ground, or far away). Up or down the polyline; straight at the goal once on the same deck.
func route_climb(wpos: Vector3, goal: Vector3) -> Vector3:
	var zl := to_local(wpos)
	var tl := to_local(goal)
	var z_up := _up_local(zl)
	var t_up := _up_local(tl)
	if not z_up and not t_up: return Vector3.INF
	if Vector2(zl.x, zl.z).length() > 40.0: return Vector3.INF
	var top := _ft - 0.4
	var z_cab := _cab.has_point(Vector2(zl.x, zl.z)) and zl.y > top
	var t_cab := _cab.has_point(Vector2(tl.x, tl.z)) and tl.y > top
	if z_up and t_up and zl.y > top and tl.y > top and z_cab == t_cab: return goal
	var bk := 0
	var bd := INF
	for k in WP.size() - 1:
		var d := _seg_d(zl, WP[k], WP[k + 1])
		if d < bd: bd = d; bk = k
	var nxt := 0
	if t_up and (not z_up or tl.y > zl.y - 0.3):   # going up
		if not z_up and bk == 0 and _seg_d(Vector3(zl.x, 0.0, zl.z), WP[0], WP[1]) > 0.8: return to_global(WP[0])   # off the foot line: to the foot first
		nxt = bk + 1
		if (zl - (WP[nxt] as Vector3)).length() < 0.65: nxt = mini(nxt + 1, WP.size() - 1)
	else:   # coming down after a goal below
		nxt = bk
		if (zl - (WP[nxt] as Vector3)).length() < 0.65: nxt -= 1
		if nxt < 0: return Vector3.INF
	return to_global(WP[nxt])


## Is a foot point up on the tower (stair, catwalk, cab)? The plinth tile lets the player pass over it then.
func foot_up(foot: Vector3) -> bool:
	return not is_nan(floor_at_world(foot)) and to_local(foot).y > 1.2


# ------------------------------------------------------------------ loot / actions / save (OutpostHQ pattern)
func build_stock(w: Node3D, saved: Dictionary = {}) -> void:
	world = w
	door_open = bool(saved.get("door_open", true))
	door_hp = clampf(float(saved.get("door_hp", 120.0)), 0.0, 120.0)
	door_broken = bool(saved.get("door_broken", false))
	if door_broken: door_open = true
	_pose_door()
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
	if not door_broken:
		out.append(op._action(to_global(Vector3(3.2, _ft + 1.0, 2.0)), "Close the tower door" if door_open else "Open the tower door", toggle_door, 0, 0.02))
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
	return {"stock": sd, "door_open": door_open, "door_hp": door_hp, "door_broken": door_broken}
