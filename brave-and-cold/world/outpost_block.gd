class_name OutpostBlock
extends Node3D
## W18 O1: one solid, non-enterable collider tile of an outpost graybox building (same collider API as
## Outbuilding / Cabin: player, zombies and wolves resolve against it; bullets and sound stop on it).
## Tiles are at most 12 x 12 m: zombies only test colliders whose centre is within 9 m of them, so one 28 m hangar
## rect would let them walk straight through its walls.

var hx := 2.0
var hz := 2.0
var height := 3.0
var floor_y := 0.0
var door_open := true
var openings: Array[Opening] = []
var block_id := ""


func setup(id: String, centre: Vector3, yaw: float, half: Vector2, h: float) -> void:
	block_id = id
	position = centre
	rotation = Vector3(0.0, yaw, 0.0)
	hx = half.x
	hz = half.y
	height = h
	floor_y = centre.y


func noise_leak() -> float:
	return 1.0


## Segment test against the solid box.
func sight_line_open(a: Vector3, b: Vector3) -> bool:
	var d := b - a
	return ray_t(a, d.normalized(), d.length()) == INF


## Distance along the ray to the box (local slab test), INF when it misses within max_t.
## Uses position/rotation (not global_*) so it also works before the node is in the tree.
func ray_t(eye: Vector3, dir: Vector3, max_t: float) -> float:
	var inv := Basis(Vector3.UP, rotation.y).inverse()
	var o := inv * (eye - position)
	var v := inv * dir
	var lo := Vector3(-hx, -0.3, -hz)
	var hi := Vector3(hx, height, hz)
	var t0 := 0.0
	var t1 := max_t
	for axis in 3:
		var oa: float = o[axis]
		var va: float = v[axis]
		if absf(va) < 1e-6:
			if oa < lo[axis] or oa > hi[axis]:
				return INF
			continue
		var ta := (lo[axis] - oa) / va
		var tb := (hi[axis] - oa) / va
		if ta > tb:
			var sw := ta
			ta = tb
			tb = sw
		t0 = maxf(t0, ta)
		t1 = minf(t1, tb)
		if t0 > t1:
			return INF
	return t0


func door_world_pos() -> Vector3:
	return position + Basis(Vector3.UP, rotation.y) * Vector3(0.0, 0.0, hz + 0.8)


func bash_door(_dmg: float) -> void:
	pass


func to_local_xz(x: float, z: float) -> Vector2:
	var l := Basis(Vector3.UP, rotation.y).inverse() * (Vector3(x, position.y, z) - position)
	return Vector2(l.x, l.z)


func contains_xz(_x: float, _z: float) -> bool:
	return false   # solid graybox: never "inside" (no shelter, no muffling)

## W25 S14: solid to the unseen crowd (Population drag / horde steps): "inside" above means shelter, which this is not,
## so _blocked_at needs the footprint itself - the crowd walked straight through these.
func blocks_xz(x: float, z: float) -> bool:
	var l := to_local_xz(x, z)
	return absf(l.x) < hx and absf(l.y) < hz


## W19d: a footprint something can stand on top of (the control tower plinth): the player passes once up on it.
var pass_over: Node3D = null    # OutpostTower
var player_ref: Node3D = null


func resolve(x: float, z: float, r: float) -> Vector2:
	if pass_over != null and player_ref != null and absf(player_ref.position.x - x) < 0.0005 and absf(player_ref.position.z - z) < 0.0005:
		if pass_over.call("foot_up", Vector3(x, player_ref.position.y - float(player_ref.get("eye_h")), z)): return Vector2(x, z)
	var l := to_local_xz(x, z)
	var cx := clampf(l.x, -hx, hx)
	var cz := clampf(l.y, -hz, hz)
	var dv := l - Vector2(cx, cz)
	var dl := dv.length()
	if dl >= r:
		return Vector2(x, z)
	if dl > 0.0001:
		l = Vector2(cx, cz) + dv / dl * r
	else:
		var px := hx - absf(l.x)
		var pz := hz - absf(l.y)
		if px < pz:
			l.x = signf(l.x if l.x != 0.0 else 1.0) * (hx + r)
		else:
			l.y = signf(l.y if l.y != 0.0 else 1.0) * (hz + r)
	var wv := position + Basis(Vector3.UP, rotation.y) * Vector3(l.x, 0.0, l.y)
	return Vector2(wv.x, wv.z)


func floor_at(_x: float, _z: float, _terrain_h: float) -> float:
	return NAN
