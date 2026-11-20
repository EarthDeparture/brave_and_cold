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
var last_time_left: float = 0.0


func emit_noise(pos: Vector3, radius: float, source: Object = null) -> void:
	radius *= 1.0 - wind_mask * (0.35 if radius >= 100.0 else 1.0)
	last_radius = radius
	last_time_left = 1.0
	var r2 := radius * radius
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
		if bld != null and leak2 < 1.0 and d2 > r2 * leak2 and not bld.contains_xz(zp.x, zp.z):
			continue  # muffled by walls: outsiders only hear the leaked radius
		z.on_noise(pos, radius, source)
	noise.emit(pos, radius * (1.0 if bld == null else sqrt(leak2)), source)   # wolves/deer also hear walls muffled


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
