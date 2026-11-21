class_name NoiseBus
extends RefCounted
## Sound events that AI perceives (zombies/animals). Radii in metres (GDD): walk 8, run 18, axe 45, gunshot 150.

signal noise(position: Vector3, radius: float, source: Object)
signal light(position: Vector3, radius: float, source: Object)   # lit windows at night / chimney smoke by day: the far, abstract lure

const RADIUS_CROUCH := 3.0
const RADIUS_WALK := 8.0
const RADIUS_RUN := 18.0
const RADIUS_AXE := 45.0
const RADIUS_GUNSHOT := 150.0

var buildings: Array = []        # cabins/huts: walls muffle sound made inside them
var _idx: Dictionary = {}        # instance id -> index in listeners (O(1) register/unregister: no spawn hitch)
var listeners: Array = []        # zombies register here: one cheap loop instead of N signal callbacks
var last_radius: float = 0.0
## W22 senses: wind over the snow buries sound. 0 still air .. 0.55 a blizzard: a noise carries (1 - mask) as far
## (a gunshot keeps most of its reach: (1 - 0.35 mask)). GameWorld sets it from the weather every frame.
var wind_mask := 0.0
## W22b: sound rides the wind (downwind carries up to 1 + wind_k farther, upwind 1 - wind_k) and a ridge between
## shades a loud sound (x0.55). GameWorld sets wind_dir (the way it blows TOWARD) / wind_k / terrain.
var wind_dir := Vector2(1, 0)
var wind_k := 0.0
var terrain: Terrain3D
var shaded_total := 0   # tests
var last_time_left: float = 0.0


func emit_noise(pos: Vector3, radius: float, source: Object = null) -> void:
	radius *= (1.0 - wind_mask * (0.35 if radius >= 100.0 else 1.0)) * Difficulty.k("hearing")
	last_radius = radius
	last_time_left = 1.0
	var rmax := radius * (1.0 + wind_k)
	var r2 := rmax * rmax
	var bld = null
	var leak2 := 1.0
	for b in buildings:
		if b.contains_xz(pos.x, pos.z):
			bld = b
			var lk: float = b.noise_leak()
			leak2 = lk * lk
			break
	for z in listeners:
		var zp: Vector3 = z.position
		var dx := zp.x - pos.x
		var dz := zp.z - pos.z
		var dy := zp.y - pos.y
		var d2 := dx * dx + dz * dz + dy * dy
		if d2 > r2:
			continue
		# this listener's own reach: the wind, then a ridge in between
		var eff := radius
		var dh := sqrt(dx * dx + dz * dz)
		if wind_k > 0.0 and dh > 0.5:
			eff *= 1.0 + wind_k * (wind_dir.x * dx + wind_dir.y * dz) / dh
		if d2 > eff * eff:
			continue
		if radius >= 30.0 and dh > 25.0 and terrain_blocks(pos, zp + Vector3(0, 1.6, 0)):
			eff *= 0.55
			if d2 > eff * eff:
				shaded_total += 1
				continue
		if bld != null and leak2 < 1.0 and d2 > eff * eff * leak2 and not bld.contains_xz(zp.x, zp.z):
			continue  # muffled by walls: outsiders only hear the leaked radius
		z.on_noise(pos, eff, source)
	noise.emit(pos, radius * (1.0 if bld == null else sqrt(leak2)), source)   # wolves/deer also hear walls muffled


## Ground rises more than 1 m above the straight line between them somewhere (7 samples): a ridge / hill between.
func terrain_blocks(a: Vector3, b: Vector3) -> bool:
	if terrain == null or terrain.data == null: return false
	for i in range(1, 8):
		var t := float(i) / 8.0
		var p := a.lerp(b, t)
		var h: float = terrain.data.get_height(Vector3(p.x, 0.0, p.z))
		if not is_nan(h) and h > p.y + 1.0: return true
	return false


func register(z: Object) -> void:
	var id := z.get_instance_id()
	if _idx.has(id):
		return
	_idx[id] = listeners.size()
	listeners.append(z)


func unregister(z: Object) -> void:
	var id := z.get_instance_id()
	if not _idx.has(id):
		return
	var i: int = _idx[id]
	var last: Object = listeners[listeners.size() - 1]
	listeners[i] = last
	_idx[last.get_instance_id()] = i
	listeners.pop_back()
	_idx.erase(id)


## Light cue (lit windows at night): weak lure, idle zombies come and look.
func emit_light(pos: Vector3, radius: float, source: Object = null) -> void:
	var r2 := radius * radius
	for z in listeners:
		var zp: Vector3 = z.position
		var dx := zp.x - pos.x
		var dz := zp.z - pos.z
		if dx * dx + dz * dz <= r2:
			z.on_light(pos, radius, source)
	light.emit(pos, radius, source)


## Daytime chimney smoke: only the abstract population (hordes / strays) notices it from far away.
func emit_smoke(pos: Vector3, radius: float, source: Object = null) -> void:
	light.emit(pos, radius, source)
