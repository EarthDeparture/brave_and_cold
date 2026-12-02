class_name Population
extends Node
## Zombie population as DATA; real Zombie nodes are a cache.
##   virtual  (anywhere)        : positions in a 64 m cell grid, no node, no AI. Far noise drags them toward the sound.
##   proxy    (85..240 m)       : virtual zombies drawn as ONE MultiMesh (shader sway), no scripts, no shadows.
##   active   (< 85 m, cap 60)  : real pooled Zombie nodes; returned to the cell data beyond 115 m.
## Killed anonymous infected are replaced only after a long, unoccupied-area cooldown.

const CELL := 64.0
const HALF := 1024.0
const NC := 32
const SPAWN_R := 85.0
const DESPAWN_R := 115.0
const PROXY_R := 240.0
const SCOPE_PROXY_R := 420.0   # proxy ring while looking through 2.5x+ glass
const SCOPE_PIN_S := 6.0         # promoted actors stay real this long after leaving the cone
var proxy_r := PROXY_R
const CORPSE_MIN_AGE_S:=300.0
const CORPSE_AWAY_S:=120.0
const CORPSE_CLEAR_R:=120.0
const RENEW_AGE_S:=600.0
const RENEW_AWAY_S:=300.0
const RENEW_CLEAR_R:=180.0
const CORPSE_SETTLE_S:=30.0
const CLEANUPS_PER_STEP:=4
var renewals:Array[Dictionary]=[]
var _next_renewal:=1
var corpses_cleaned:=0
var renewed_total:=0
const T0_CAP := 60
const PROXY_CAP := 420
const SPAWNS_PER_TICK := 2
const NOISE_MIN_R := 20.0         # footsteps never drag the map; axe/gun/glass do
const DRAG_SPEED := 1.5

## A horde is a macro agent: members move together along the road polyline, respond to loud noise, absorb strays.
## Members are absolute positions (y = ground); near the player they materialise like any other virtual zombie.
class Horde:
	var pts := PackedVector3Array()
	var center := Vector2.ZERO
	var target := Vector2.ZERO
	var state := 0            # 0 wander, 1 respond, 2 search, 3 rest
	var t := 0.0
	var rest_len := 30.0
	var abs_t := 0.0
	var path: Array = []      # Vector2 waypoints still to walk
	var vel := Vector2.ZERO   # m/s over the last step, drives proxy facing + walk cycle


const HORDE_MAX := 120
const H_WANDER := 0.9
const H_RESPOND := 1.4

var hordes: Array = []
var specials: Array = []          # sleepers: fixed Vector3 spots (inside huts); wake on proximity/noise, else stay put
var road_pts: Array = []
var terrain: Terrain3D
var player: Player
var world_list: Array = []        # the world's `zombies` array (same reference); active + corpses
var bus: NoiseBus
var make_zombie: Callable         # (pos: Vector3, id: int) -> Zombie, sets up a NEW node (first use)
var cells: Dictionary = {}        # int key -> PackedVector3Array of virtual zombies (y = ground)
var active: Array = []            # pooled zombies owned by population (alive, from_pop)
var pool: Array = []              # parked nodes
var events: Array = []            # [x, z, radius, expires]
var enabled := true
var clock := 0.0
var spawned_total := 0
var _t_spawn := 0.0
var _t_slow := 0.0
var _t_drag := 0.0
var _next_id := 5000
var _mm: MultiMeshInstance3D
var _pmat: ShaderMaterial
var proxy_n := 0
var last_tick_us := 0
## Quiet-opening resource preparation; these nodes are never living population.
var reserve_target:=0
var _reserve_id:=-1
var _t_reserve:=0.0


func _ready() -> void:
	_build_proxy()


# ------------------------------------------------------------------ cell data
static func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(clampi(int(floorf((x + HALF) / CELL)), 0, NC - 1), clampi(int(floorf((z + HALF) / CELL)), 0, NC - 1))


static func key_of(c: Vector2i) -> int:
	return c.x * 64 + c.y


var profiles: Dictionary = {}
func _profile_key(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x * 10000), roundi(p.z * 10000))
func profile_at(p: Vector3) -> Dictionary:
	var key := _profile_key(p)
	if not profiles.has(key): profiles[key] = MilitaryLoot.profile(p, String(outfit_at.call(p.x,p.z)) if outfit_at.is_valid() else "")
	if not profiles[key].has("home"):profiles[key]["home"]=[p.x,p.y,p.z]
	return profiles[key]
func _move_profile(old: Vector3, next: Vector3) -> void:
	var profile := profile_at(old)
	profiles.erase(_profile_key(old)); profiles[_profile_key(next)] = profile

func add_virtual(p: Vector3) -> void:
	profile_at(p)
	var k := key_of(cell_of(p.x, p.z))
	var arr: PackedVector3Array = cells.get(k, PackedVector3Array())
	arr.append(p)
	cells[k] = arr


func count_virtual() -> int:
	var n := 0
	for k in cells:
		n += (cells[k] as PackedVector3Array).size()
	for h in hordes:
		n += (h as Horde).pts.size()
	return n + specials.size()


func count_alive() -> int:
	var n := count_virtual()
	for z in active:
		if is_instance_valid(z) and not z.is_dead():
			n += 1
	return n


## [x, z] of every living population member (virtual + active) for saving.
func all_alive() -> Array:
	var out: Array = []
	for k in cells:
		for v in (cells[k] as PackedVector3Array):
			out.append({"x": v.x, "y":v.y, "z": v.z, "profile":profile_at(v)})
	for z in active:
		if is_instance_valid(z) and not z.is_dead() and z.state!=Zombie.State.SLEEP:
			out.append({"x": z.global_position.x, "y":z.global_position.y, "z": z.global_position.z, "profile":z.get_meta("military_profile",{})})
	return out


## Seed `n` zombies: ~22 % in roaming hordes (12-45 each), the rest 40 % around buildings, 20 % along the road, 40 % forest
## scatter, in clumps of 1-4. Nothing within `safe_r` of `home` (the start cabin).
func generate(n: int, home: Vector2, anchors: Array, road_pts_in: Array, water: Image, rng_seed: int = 7, safe_r: float = 120.0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	if road_pts.is_empty():
		road_pts = road_pts_in
	water_mask = water
	attract_pts = road_pts_in.duplicate()
	attract_pts.append_array(anchors)
	_attract.clear()
	var horde_budget := int(float(n) * Difficulty.k("horde_share")) if not road_pts.is_empty() else 0
	var in_hordes := 0
	var htries := 0
	while in_hordes < horde_budget and htries < 200:
		htries += 1
		var rp0: Vector2 = road_pts[rng.randi() % road_pts.size()]
		if Vector2(rp0.x - home.x, rp0.y - home.y).length() < 220.0 or absf(rp0.x) > 930.0 or absf(rp0.y) > 930.0:
			continue
		var sz := mini(rng.randi_range(int(Difficulty.k("horde_min")), int(Difficulty.k("horde_max"))), horde_budget - in_hordes)
		if sz < 4:
			break
		in_hordes += spawn_horde(rp0, sz, rng)
	n -= in_hordes
	var road_pts_s: Array = road_pts_in
	var made := 0
	var tries := 0
	while made < n and tries < n * 30:
		tries += 1
		var roll := rng.randf()
		var cx := 0.0
		var cz := 0.0
		if roll < 0.4 and not anchors.is_empty():
			var a: Vector2 = anchors[rng.randi() % anchors.size()]
			var ang := rng.randf() * TAU
			var r := rng.randf_range(12.0, 70.0)
			cx = a.x + cos(ang) * r
			cz = a.y + sin(ang) * r
		elif roll < 0.6 and not road_pts_s.is_empty():
			var rp: Vector2 = road_pts_s[rng.randi() % road_pts_s.size()]
			cx = rp.x + rng.randf_range(-12.0, 12.0)
			cz = rp.y + rng.randf_range(-12.0, 12.0)
		else:
			cx = rng.randf_range(-930.0, 930.0)
			cz = rng.randf_range(-930.0, 930.0)
		var group := mini(rng.randi_range(1, 4), n - made)
		for g in group:
			var x := cx + rng.randf_range(-4.0, 4.0)
			var z := cz + rng.randf_range(-4.0, 4.0)
			if absf(x) > 940.0 or absf(z) > 940.0:
				continue
			if Vector2(x - home.x, z - home.y).length() < safe_r:
				continue
			if water != null and water.get_pixel(int(x + HALF), int(z + HALF)).r > 0.5:
				continue
			if blocked_at.is_valid() and bool(blocked_at.call(x, z)):
				continue
			var h: float = RoadNet.lift(terrain.data.get_height(Vector3(x, 0.0, z)),x,z)
			if is_nan(h):
				continue
			add_virtual(Vector3(x, h, z))
			made += 1


# ------------------------------------------------------------------ pool
## W23 spawn-hitch accounting (cheap, always on): worst / total us per materialise and park, nodes made fresh.
var st_spawn_max := 0; var st_spawn_tot := 0; var st_spawn_n := 0; var st_new_n := 0
var st_park_max := 0; var st_park_tot := 0; var st_park_n := 0
var st_frame_max := 0   # worst population work in a single frame (spawn + park + tick)
func stats_reset() -> void:
	st_spawn_max = 0; st_spawn_tot = 0; st_spawn_n = 0; st_new_n = 0; st_park_max = 0; st_park_tot = 0; st_park_n = 0; st_frame_max = 0

func acquire(p: Vector3, id: int = -1, kind: int = 0) -> Zombie:
	p = RefugeBoundary.safe_spawn(p)
	var sid := id if id >= 0 else _next_id
	if id < 0:
		_next_id += 1
	var z: Zombie = null
	while not pool.is_empty() and z == null:
		var c = pool.pop_back()
		if is_instance_valid(c):
			z = c
	if z != null:
		z.activate(p, sid, kind)
	else:
		st_new_n += 1
		z = make_zombie.call(p, sid)
		if kind != 0:
			z.activate(p, sid, kind)
	var profile := profile_at(p).duplicate(true)
	profiles.erase(_profile_key(p))
	z.from_pop=false
	z.set_meta("managed_corpse",true)
	z.set_meta("military_profile", profile)
	z.set_meta("searched", false)
	z.set_outfit(String(profile.get("outfit","")))
	z.refresh_military_pack()
	return z


func park(z: Zombie) -> void:
	var t0 := Time.get_ticks_usec()
	z.park()
	pool.append(z)
	var us := Time.get_ticks_usec() - t0
	st_park_max = maxi(st_park_max, us); st_park_tot += us; st_park_n += 1


func prewarm(n: int) -> void:
	for i in n:
		var z: Zombie = make_zombie.call(Vector3(0, -500, 0), _next_id)
		_next_id += 1
		world_list.erase(z)
		park(z)


# ------------------------------------------------------------------ tick
func tick(delta: float) -> void:
	if not enabled or player == null or terrain == null:
		return
	var t0 := Time.get_ticks_usec()
	clock += delta
	_t_reserve+=delta
	if reserve_target>0 and _t_reserve>=.05:
		_t_reserve=0
		_prepare_reserve()
	if _pmat != null:
		_pmat.set_shader_parameter('now', clock)
	_t_spawn += delta
	_t_slow += delta
	_t_drag += delta
	if _t_spawn >= 0.1:
		_t_spawn = 0.0
		_spawn_step()
	if _t_drag >= 3.0:
		_drag_step(_t_drag)
		_wander_step(_t_drag)
		_t_drag = 0.0
	if _t_slow >= 0.5:
		var dts := _t_slow
		_t_slow = 0.0
		_horde_step(dts)
		_despawn_step()
		_lifecycle_step(dts)
		_proxy_step()
	last_tick_us = Time.get_ticks_usec() - t0
	st_frame_max = maxi(st_frame_max, last_tick_us)

## Virtual walkers far from the player only need terrain height; the road/bridge deck lift
## (triangle search per point) is reserved for what the player can actually see.
const LIFT_NEAR_M2 := 220.0 * 220.0
func _ground(x: float, z: float) -> float:
	var h: float = terrain.data.get_height(Vector3(x, 0.0, z))
	var dx := x - player.position.x
	var dz := z - player.position.z
	if dx * dx + dz * dz > LIFT_NEAR_M2:
		return h
	return RoadNet.lift(h, x, z)

func _prepare_reserve()->void:
	if active.size()+pool.size()>=reserve_target:
		reserve_target=0;return
	# Visible encounters get priority; defer construction near a threat.
	for z:Zombie in active:
		if is_instance_valid(z) and not z.is_dead() and z.global_position.distance_squared_to(player.position)<900:return
	var z:Zombie=make_zombie.call(Vector3(0,-500,0),_reserve_id)
	_reserve_id-=1
	world_list.erase(z);park(z)


func _spawn_step() -> void:
	if active.size() >= T0_CAP:
		return
	var pp := player.position
	var pc := cell_of(pp.x, pp.z)
	for n in SPAWNS_PER_TICK:
		if active.size() >= T0_CAP:
			return
		var best := SPAWN_R * SPAWN_R
		var bk := -1
		var bi := -1
		for dx in range(-2, 3):
			for dz in range(-2, 3):
				var cx := pc.x + dx
				var cz := pc.y + dz
				if cx < 0 or cz < 0 or cx >= NC or cz >= NC:
					continue
				var k := cx * 64 + cz
				if not cells.has(k):
					continue
				var arr: PackedVector3Array = cells[k]
				for i in arr.size():
					var v := arr[i]
					var d2 := (v.x - pp.x) * (v.x - pp.x) + (v.z - pp.z) * (v.z - pp.z)
					if d2 < best:
						best = d2
						bk = k
						bi = i
		var bsp := -1
		for si in specials.size():
			var sv: Vector3 = specials[si]
			var ds := (sv.x - pp.x) * (sv.x - pp.x) + (sv.z - pp.z) * (sv.z - pp.z)
			if ds < best:
				best = ds
				bsp = si
				bk = -1
		var bh: Horde = null
		var bhi := -1
		for h in hordes:
			var hh := h as Horde
			if Vector2(hh.center.x - pp.x, hh.center.y - pp.z).length() > SPAWN_R + 40.0:
				continue
			for i in hh.pts.size():
				var v3 := hh.pts[i]
				var d3 := (v3.x - pp.x) * (v3.x - pp.x) + (v3.z - pp.z) * (v3.z - pp.z)
				if d3 < best:
					best = d3
					bh = hh
					bhi = i
					bk = -1
		if bsp >= 0:
			var spv: Vector3 = specials[bsp]
			specials.remove_at(bsp)
			_materialize(spv, null, Zombie.Kind.SLEEPER)
			continue
		if bh != null:
			var vh := bh.pts[bhi]
			bh.pts.remove_at(bhi)
			_materialize(vh, bh)
			continue
		if bk < 0:
			return
		var arr2: PackedVector3Array = cells[bk]
		var v2 := arr2[bi]
		arr2.remove_at(bi)
		if arr2.is_empty():
			cells.erase(bk)
		else:
			cells[bk] = arr2
		_materialize(v2)


## (x, z) -> "" | "soldier" | "medic": who these people were where they turned (the outpost dresses its own)
var outfit_at: Callable
## (x, z) -> bool: inside a building's footprint. W22: the scatter / noise drift put the infected (and their far
## proxies) inside walls - generation skips those spots, a drifted one is walked out to the nearest open ground.
var blocked_at: Callable
var unblocked_total := 0   # tests
## W22: the unseen dead drift. Virtual infected between the actor ring and WANDER_R walk a slow coherent flow
## (a few streams that turn over hours, not jitter), so a valley you cleared is not empty forever and one you left
## full has moved on. Hordes keep their own logic.
const WANDER_R := 700.0
const WANDER_SPEED := 0.12        # m/s: a shuffle - ~430 m an hour
var wander_enabled := true
var water_mask: Image = null      # kept from generate(): they do not walk onto open water
var wandered_total := 0
var _wander_half := 0             # alternate halves of the cells each tick (step doubled): half the spike
## W22b: the dead gather where the living were: beyond ~30 m from a road / building the flow bends toward the
## nearest one (up to 65 % of the step at 280 m+); near them they mill on the flow. Night: 1.6x faster.
var attract_pts: Array = []       # Vector2: road points + building anchors (from generate)
var _attract := {}                # Vector2i 32 m cell -> Vector3(dir x, dir z, distance)
var night_k := 0.0                # GameWorld: 0 day .. 1 night


func _materialize(v: Vector3, from_horde: Horde = null, kind: int = -1) -> void:
	var t0 := Time.get_ticks_usec()
	_materialize_inner(v, from_horde, kind)
	var us := Time.get_ticks_usec() - t0
	st_spawn_max = maxi(st_spawn_max, us); st_spawn_tot += us; st_spawn_n += 1

func _materialize_inner(v: Vector3, from_horde: Horde = null, kind: int = -1) -> void:
	if kind != Zombie.Kind.SLEEPER:
		var origin := v
		v = _unblock(v)
		if kind < 0:
			kind = Zombie.Kind.HEAVY if int(absf(v.x * 7.0 + v.z * 13.0)) % 9 == 0 else Zombie.Kind.SHAMBLER   # preserve the pre-spacing archetype
		v = _spawn_spot(v)
		_move_profile(origin,v)
	var z := acquire(v, -1, kind)
	z.from_pop = true
	var identity:Dictionary=z.get_meta("military_profile",{})
	if not identity.has("home_kind"):identity.home_kind=kind
	active.append(z)
	if not world_list.has(z):world_list.append(z)
	spawned_total += 1
	if from_horde != null and from_horde.state == 1:
		z.on_noise(Vector3(from_horde.target.x, v.y, from_horde.target.y), 150.0, null)
		return
	for ev in events:
		if clock < float(ev[3]) and Vector2(v.x - float(ev[0]), v.z - float(ev[1])).length() < float(ev[2]):
			z.on_noise(Vector3(float(ev[0]), v.y, float(ev[1])), float(ev[2]), null)
			break

## W25 S14 (Troy: infected walked through the airfield's walls): the unseen dead - and their far proxies, which ARE
## seen - were dragged by noise and carried by hordes in straight lines through buildings. A step into a building
## turns off along the wall (+-50 / +-95 deg, either axis) or waits.
func _free_step(from: Vector2, mv: Vector2) -> Vector2:
	var to := from + mv
	if not blocked_at.is_valid() or not bool(blocked_at.call(to.x, to.y)): return to
	for a in [0.87, -0.87, 1.66, -1.66]:
		var t := from + mv.rotated(a)
		if not bool(blocked_at.call(t.x, t.y)): return t
	return from

## Preserve authored sleepers/scope promotions; fan out only newly materialized walkers.
var spawn_clear:Callable
func _spawn_occupied(p:Vector3)->bool:
	for actor:Zombie in active:
		if not is_instance_valid(actor) or actor.is_dead() or actor.is_queued_for_deletion():continue
		if absf(actor.position.y-p.y)<.75 and Vector2(actor.position.x-p.x,actor.position.z-p.z).length()<.80:return true
	return false
func _spawn_spot(origin:Vector3)->Vector3:
	if player==null or _flat_distance(origin,player.position)>SPAWN_R or not _spawn_occupied(origin):return origin
	var phase:=float(posmod(int(origin.x*100)*31 ^ int(origin.z*100)*17,360))*PI/180.0
	for radius:float in [.9,1.8,2.7]:
		for i in 16:
			var angle:=phase+TAU*float(i)/16;var p:=origin+Vector3(cos(angle),0,sin(angle))*radius
			if blocked_at.is_valid() and bool(blocked_at.call(p.x,p.z)):continue
			var h:=_ground(p.x,p.z)
			if not is_finite(h) or absf(h-origin.y)>.55:continue
			p.y=h
			if _spawn_occupied(p):continue
			if spawn_clear.is_valid() and not bool(spawn_clear.call(origin,p)):continue
			return p
	# Never lose a population record or move it through a wall to satisfy spacing.
	return origin

## Outside every building: the spot itself, else the nearest free one on rings 1.5..12 m round it (ground height).
func _unblock(v: Vector3) -> Vector3:
	if not blocked_at.is_valid() or not bool(blocked_at.call(v.x, v.z)): return v
	for r in [1.5, 3.0, 5.0, 8.0, 12.0]:
		for k in 12:
			var a: float = TAU * float(k) / 12.0
			var x: float = v.x + cos(a) * float(r); var z: float = v.z + sin(a) * float(r)
			if not bool(blocked_at.call(x, z)):
				var h := _ground(x, z)
				unblocked_total += 1
				return Vector3(x, h if not is_nan(h) else v.y, z)
	return v

## Scope LOD: virtual zombies inside the view cone (beyond the actor ring, within
## max_d) become real, hittable actors, nearest the reticle first, up to cap per
## call. Re-promoting refreshes the pin; parked again after SCOPE_PIN_S unwatched.
func promote_cone(eye: Vector3, dir: Vector3, cos_half: float, max_d: float, cap: int) -> int:
	for z in active:
		if is_instance_valid(z) and z.has_meta("scope_pin"):
			var t: Vector3 = z.global_position + Vector3.UP * 1.2 - eye
			if t.length() > 1.0 and t.normalized().dot(dir) >= cos_half: z.set_meta("scope_pin", clock + SCOPE_PIN_S)
	if active.size() >= T0_CAP + 8: return 0
	var cand: Array = []
	var pc := cell_of(eye.x, eye.z)
	var rc := int(ceilf(max_d / CELL))
	for dx in range(-rc, rc + 1):
		for dz in range(-rc, rc + 1):
			var k := (pc.x + dx) * 64 + (pc.y + dz)
			if pc.x + dx < 0 or pc.y + dz < 0 or pc.x + dx >= NC or pc.y + dz >= NC or not cells.has(k): continue
			for v: Vector3 in (cells[k] as PackedVector3Array):
				var to := v + Vector3.UP * 1.2 - eye; var d := to.length()
				if d < SPAWN_R or d > max_d: continue
				var c := to.dot(dir) / d
				if c >= cos_half: cand.append([c, k, v, null])
	for h in hordes:
		for v: Vector3 in (h as Horde).pts:
			var to2 := v + Vector3.UP * 1.2 - eye; var d2 := to2.length()
			if d2 < SPAWN_R or d2 > max_d: continue
			var c2 := to2.dot(dir) / d2
			if c2 >= cos_half: cand.append([c2, -1, v, h])
	cand.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var n := 0
	for e: Array in cand:
		if n >= cap or active.size() >= T0_CAP + 8: break
		var v: Vector3 = e[2]
		if e[3] != null:
			var hh: Horde = e[3]; var hi := hh.pts.find(v)
			if hi < 0: continue
			hh.pts.remove_at(hi); _materialize(v, hh)
		else:
			var arr: PackedVector3Array = cells[e[1]]; var ai := arr.find(v)
			if ai < 0: continue
			arr.remove_at(ai)
			if arr.is_empty(): cells.erase(e[1])
			else: cells[e[1]] = arr
			_materialize(v)
		(active.back() as Node).set_meta("scope_pin", clock + SCOPE_PIN_S)
		n += 1
	return n

func _despawn_step() -> void:
	var pp := player.position
	var lim := DESPAWN_R * DESPAWN_R
	for i in range(active.size() - 1, -1, -1):
		var z = active[i]
		if not is_instance_valid(z):
			active.remove_at(i)
			continue
		if z.is_dead():
			active.remove_at(i)       # corpse stays in the world list until it rots
			continue
		if float(z.get_meta("scope_pin", -1.0)) > clock:
			continue                  # promoted through a scope: stays real while watched
		var dx: float = z.global_position.x - pp.x
		var dz: float = z.global_position.z - pp.z
		if dx * dx + dz * dz > lim and z.can_park():
			profiles[_profile_key(z.global_position)] = z.get_meta("military_profile",{}).duplicate(true)
			if z.state == Zombie.State.SLEEP:
				specials.append(z.global_position)
			else:
				add_virtual(z.global_position)
			active.remove_at(i)
			while world_list.has(z):world_list.erase(z)
			park(z)
	var seen:Dictionary={}
	for i in range(world_list.size()-1,-1,-1):
		if not is_instance_valid(world_list[i]) or seen.has(world_list[i].get_instance_id()):world_list.remove_at(i)
		else:seen[world_list[i].get_instance_id()]=true


# ------------------------------------------------------------------ far noise
func on_noise(pos: Vector3, radius: float, _source: Object) -> void:
	if radius < NOISE_MIN_R:
		return
	if radius >= 40.0:
		for h in hordes:
			var hh := h as Horde
			if hh.center.distance_to(Vector2(pos.x, pos.z)) < radius * 2.0 and hh.center.distance_to(Vector2(pos.x, pos.z)) > 10.0:
				hh.state = 1
				hh.target = Vector2(pos.x, pos.z)
				hh.t = 0.0
				_plan(hh, hh.target)
	for ev in events:
		if Vector2(float(ev[0]) - pos.x, float(ev[1]) - pos.z).length() < 25.0:
			ev[2] = maxf(float(ev[2]), radius)
			ev[3] = clock + 90.0
			return
	events.append([pos.x, pos.z, radius, clock + 90.0])
	if events.size() > 8:
		events.pop_front()


func _drag_step(dt: float) -> void:
	for i in range(events.size() - 1, -1, -1):
		if clock >= float(events[i][3]):
			events.remove_at(i)
	if events.is_empty():
		return
	var moves: Array = []   # [from_key, idx_marker(Vector3), to Vector3]
	for ev in events:
		var ex: float = ev[0]
		var ez: float = ev[1]
		var r: float = ev[2]
		var c0 := cell_of(ex - r, ez - r)
		var c1 := cell_of(ex + r, ez + r)
		for cx in range(c0.x, c1.x + 1):
			for cz in range(c0.y, c1.y + 1):
				var k := cx * 64 + cz
				if not cells.has(k):
					continue
				var arr: PackedVector3Array = cells[k]
				for i in arr.size():
					var v := arr[i]
					var to := Vector2(ex - v.x, ez - v.z)
					var d := to.length()
					if d > r or d < 6.0:
						continue
					var step := minf(DRAG_SPEED * dt, d - 5.0)
					var nxz := _free_step(Vector2(v.x, v.z), to / d * step)
					if nxz == Vector2(v.x, v.z): continue
					moves.append([k, v, Vector3(nxz.x, 0.0, nxz.y)])
	for m in moves:
		var k: int = m[0]
		if not cells.has(k):
			continue
		var arr: PackedVector3Array = cells[k]
		var idx := -1
		for i in arr.size():
			if arr[i] == (m[1] as Vector3):
				idx = i
				break
		if idx < 0:
			continue
		arr.remove_at(idx)
		if arr.is_empty():
			cells.erase(k)
		else:
			cells[k] = arr
		var np: Vector3 = m[2]
		var h: float = _ground(np.x, np.z)
		np.y = h if not is_nan(h) else (m[1] as Vector3).y
		_move_profile(m[1],np)
		add_virtual(np)


func _flow(x: float, z: float) -> Vector2:
	var t := clock / 3600.0   # the field turns slowly over the hours
	var a := sin(x * 0.0041 + t) * 1.7 + cos(z * 0.0053 - t * 0.7) * 1.9 + sin((x + z) * 0.0023) * 1.3
	return Vector2(cos(a), sin(a))

## Direction (x, z) to the nearest road point / building and the distance (z), per 32 m cell, cached.
func _attract_at(x: float, z: float) -> Vector3:
	if attract_pts.is_empty(): return Vector3(0, 0, 0)
	var key := Vector2i(int(floorf(x / 32.0)), int(floorf(z / 32.0)))
	if _attract.has(key): return _attract[key]
	var c := Vector2((float(key.x) + 0.5) * 32.0, (float(key.y) + 0.5) * 32.0)
	var best := INF; var bp := c
	for ap: Vector2 in attract_pts:
		var dd := c.distance_squared_to(ap)
		if dd < best: best = dd; bp = ap
	var dv := bp - c
	var dl := dv.length()
	var r := Vector3(dv.x / maxf(dl, 0.001), dv.y / maxf(dl, 0.001), dl)
	_attract[key] = r
	return r

func _wander_step(dt: float) -> void:
	if not wander_enabled or player == null: return
	var pp := player.position
	var c0 := cell_of(pp.x - WANDER_R, pp.z - WANDER_R)
	var c1 := cell_of(pp.x + WANDER_R, pp.z + WANDER_R)
	var step := WANDER_SPEED * dt * 2.0 * Difficulty.k("drift_speed") * (Difficulty.k("drift_night") if night_k > 0.5 else 1.0)
	_wander_half = 1 - _wander_half
	var moved: Array = []   # Vector3 leaving their cell
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			if (cx + cz) % 2 != _wander_half: continue
			var k := cx * 64 + cz
			if not cells.has(k): continue
			var arr: PackedVector3Array = cells[k]
			var keep := PackedVector3Array()
			for v in arr:
				var dx := v.x - pp.x; var dz := v.z - pp.z
				var d2 := dx * dx + dz * dz
				if d2 < (SPAWN_R + 10.0) * (SPAWN_R + 10.0) or d2 > WANDER_R * WANDER_R:
					keep.append(v); continue
				var f := _flow(v.x, v.z)
				var at := _attract_at(v.x, v.z)
				var aw := clampf((at.z - 30.0) / 250.0, 0.0, 0.65)
				if aw > 0.0: f = (f * (1.0 - aw) + Vector2(at.x, at.y) * aw).normalized()
				var nx := v.x + f.x * step; var nz := v.z + f.y * step
				var ok := absf(nx) < 940.0 and absf(nz) < 940.0
				if ok and water_mask != null:
					var wx := clampi(int(nx + HALF), 0, water_mask.get_width() - 1); var wz := clampi(int(nz + HALF), 0, water_mask.get_height() - 1)
					ok = water_mask.get_pixel(wx, wz).r <= 0.5
				if ok and blocked_at.is_valid(): ok = not bool(blocked_at.call(nx, nz))
				if not ok:
					keep.append(v); continue
				var h := _ground(nx, nz)
				var nv := Vector3(nx, h if not is_nan(h) else v.y, nz)
				_move_profile(v,nv)
				wandered_total += 1
				if key_of(cell_of(nx, nz)) == k: keep.append(nv)
				else: moved.append(nv)
			if keep.is_empty(): cells.erase(k)
			else: cells[k] = keep
	for nv: Vector3 in moved: add_virtual(nv)


# ------------------------------------------------------------------ proxies (one draw call)
func _build_proxy() -> void:
	var proxy_path := "res://assets/infected/v3/infected_v3_proxy.glb" if Zombie.use_v3 else "res://assets/infected/detail/winter_worker_proxy.glb"
	var root := (load(proxy_path) as PackedScene).instantiate()   # far crowd = the same v3 civilians (navy variant, 760 tris)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var xf := Transform3D.IDENTITY
		var n: Node = m
		while n != null and n != root:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		for s in m.mesh.get_surface_count():
			st.append_from(m.mesh, s, xf)
	var mesh := st.commit()
	root.free()
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
uniform float now = 0.0;
uniform bool retint = false;          // v3 proxy: COLOR.a marks the parka, re-coloured per instance
uniform vec3 parka_base = vec3(0.026, 0.034, 0.050);
varying float v_tint;
varying float v_pal;
varying float v_uniform;
// INSTANCE_CUSTOM: x,y = velocity (m/s, world xz), z = time the position was set, w = stable per-zombie phase 0..1
void vertex() {
	vec4 cd = INSTANCE_CUSTOM;
	vec3 vel = vec3(cd.x, 0.0, cd.y);
	float dt = clamp(now - cd.z, 0.0, 0.6);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * (vel * dt);   // glide between the 0.5 s horde steps
	float walk = step(0.05, length(vel));
	float st = now * 5.5 + cd.w * 6.2832;
	float lw = clamp(1.0 - VERTEX.y / 0.95, 0.0, 1.0);
	float side = VERTEX.x > 0.0 ? 1.0 : -1.0;
	VERTEX.z += sin(st) * side * 0.28 * lw * walk;       // leg swing
	VERTEX.y += abs(sin(st)) * 0.025 * walk;             // body bob
	float k = clamp(VERTEX.y, 0.0, 2.0);
	VERTEX.x += sin(now * 1.1 + cd.w * 6.2832) * 0.05 * k;
	VERTEX.z += cos(now * 0.8 + cd.w * 10.8) * 0.03 * k;
	v_tint = 0.78 + 0.3 * fract(cd.w * 7.31);
	v_pal = fract(cd.w * 3.71 + 0.13);
	v_uniform = floor(cd.w);
}
const vec3 PARKAS[6] = vec3[](vec3(0.050, 0.058, 0.036), vec3(0.085, 0.030, 0.024), vec3(0.026, 0.034, 0.050),
		vec3(0.080, 0.064, 0.042), vec3(0.14, 0.062, 0.022), vec3(0.032, 0.032, 0.033));
void fragment() {
	vec3 c = COLOR.rgb;
	if (retint) {   // the same six wardrobe colours as the full models (gen_infected_rig PARKAS)
		vec3 pk = v_uniform > 2.5 ? vec3(.36,.38,.34) : (v_uniform > 1.5 ? vec3(.12,.15,.085) : PARKAS[min(int(v_pal * 6.0), 5)]);
		c = mix(c, c * pk / parka_base, COLOR.a);
	}
	ALBEDO = c * vec3(v_tint, v_tint * 0.97, v_tint * 0.95);
	ROUGHNESS = 1.0;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("retint", Zombie.use_v3)
	_pmat = mat
	mesh.surface_set_material(0, mat)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = PROXY_CAP
	mm.visible_instance_count = 0
	_mm = MultiMeshInstance3D.new()
	_mm.multimesh = mm
	_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mm.custom_aabb = AABB(Vector3(-1100, -100, -1100), Vector3(2200, 400, 2200))
	add_child(_mm)
	_mm.top_level = true


func _proxy_phase(point: Vector3, phase: float) -> float:
	var outfit: String = profile_at(point).get("outfit", "")
	return phase + (3.0 if outfit == "medic" else (2.0 if outfit == "soldier" else 0.0))

func _proxy_step() -> void:
	if _mm == null:
		return
	var mm := _mm.multimesh
	var pp := player.position
	var pc := cell_of(pp.x, pp.z)
	var n := 0
	var lim := proxy_r * proxy_r
	var rc := int(ceilf(proxy_r / CELL))
	var hid := 0
	for h in hordes:
		hid += 1
		var hv: Vector2 = (h as Horde).vel
		var moving := hv.length() > 0.05
		var vpts: PackedVector3Array = (h as Horde).pts
		for vi in vpts.size():
			var v: Vector3 = vpts[vi]
			var dd2 := (v.x - pp.x) * (v.x - pp.x) + (v.z - pp.z) * (v.z - pp.z)
			if dd2 > lim or n >= PROXY_CAP:
				continue
			var ph := fposmod(float(vi) * 0.6180339 + float(hid) * 0.137, 1.0)   # stable per member (not position based)
			var yw := (atan2(-hv.x, -hv.y) + (ph - 0.5) * 0.5) if moving else ph * TAU
			var sw := 0.94 + 0.12 * fposmod(ph * 7.3, 1.0)
			mm.set_instance_transform(n, Transform3D(Basis(Vector3.UP, yw).scaled(Vector3.ONE * sw), v))
			mm.set_instance_custom_data(n, Color(hv.x, hv.y, clock, _proxy_phase(v,ph)))
			n += 1
	for dx in range(-rc, rc + 1):
		for dz in range(-rc, rc + 1):
			var cx := pc.x + dx
			var cz := pc.y + dz
			if cx < 0 or cz < 0 or cx >= NC or cz >= NC:
				continue
			var k := cx * 64 + cz
			if not cells.has(k):
				continue
			for v in (cells[k] as PackedVector3Array):
				var d2 := (v.x - pp.x) * (v.x - pp.x) + (v.z - pp.z) * (v.z - pp.z)
				if d2 > lim:
					continue
				if n >= PROXY_CAP:
					break
				var yaw := fposmod(v.x * 12.9898 + v.z * 78.233, TAU)
				var sc := 0.94 + 0.12 * fposmod(v.x * 3.7 + v.z * 1.3, 1.0)
				mm.set_instance_transform(n, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), v))
				mm.set_instance_custom_data(n, Color(0.0, 0.0, clock, _proxy_phase(v,fposmod(yaw * 0.159, 1.0))))
				n += 1
	proxy_n = n
	mm.visible_instance_count = n


# ------------------------------------------------------------------ hordes
## Creates a horde of `n` around `at`; returns members made.
func spawn_horde(at: Vector2, n: int, rng: RandomNumberGenerator = null) -> int:
	var r := rng if rng != null else RandomNumberGenerator.new()
	var h := Horde.new()
	h.center = at
	h.target = at
	h.rest_len = r.randf_range(20.0, 60.0)
	var spread := 2.2 * sqrt(float(n))
	for i in n:
		var a := r.randf() * TAU
		var d := spread * sqrt(r.randf())
		var x := at.x + cos(a) * d
		var z := at.y + sin(a) * d
		var hy: float = RoadNet.lift(terrain.data.get_height(Vector3(x, 0.0, z)),x,z)
		if is_nan(hy):
			continue
		h.pts.append(Vector3(x, hy, z))
	if h.pts.size() < 4:
		return 0
	hordes.append(h)
	return h.pts.size()


func dissolve_all() -> void:
	for h in hordes.duplicate():
		_dissolve(h)


func _dissolve(h: Horde) -> void:
	for v in h.pts:
		add_virtual(v)
	hordes.erase(h)


func _nearest_road(p: Vector2) -> int:
	var bi := -1
	var bd := 1e18
	for i in road_pts.size():
		var q: Vector2 = road_pts[i]
		var d := (q.x - p.x) * (q.x - p.x) + (q.y - p.y) * (q.y - p.y)
		if d < bd:
			bd = d
			bi = i
	return bi


## Road-following route (road polyline between the two nearest road points), else straight line.
func _plan(h: Horde, goal: Vector2) -> void:
	h.path = []
	if road_pts.is_empty():
		h.path.append(goal)
		return
	var i0 := _nearest_road(h.center)
	var i1 := _nearest_road(goal)
	var q0: Vector2 = road_pts[i0]
	var q1: Vector2 = road_pts[i1]
	if q0.distance_to(h.center) > 250.0 or q1.distance_to(goal) > 250.0 or i0 == i1:
		h.path.append(goal)
		return
	h.path.append(q0)
	var step := 1 if i1 > i0 else -1
	var i := i0 + step * 3
	while (i1 - i) * step > 0:
		h.path.append(road_pts[i])
		i += step * 3
	h.path.append(q1)
	h.path.append(goal)


## Sleep: the world's hordes live on during the skipped hours (real-time-equivalent seconds, not game seconds).
func catch_up(world_s: float) -> void:
	if world_s > 0.0 and enabled:
		_horde_step(world_s)


func _horde_step(dt: float) -> void:
	for hi in range(hordes.size() - 1, -1, -1):
		var h: Horde = hordes[hi]
		if h.pts.size() < 4:
			_dissolve(h)
			continue
		h.t += dt
		h.vel = Vector2.ZERO
		var speed := 0.0
		match h.state:
			0:
				if h.path.is_empty():
					if randf() < 0.3:
						h.state = 3
						h.t = 0.0
						h.rest_len = randf_range(20.0, 60.0)
					else:
						var goal := h.center + Vector2.from_angle(randf() * TAU) * randf_range(120.0, 260.0)
						if not road_pts.is_empty():
							var i0 := _nearest_road(h.center)
							var j := clampi(i0 + (1 if randf() < 0.5 else -1) * randi_range(30, 90), 0, road_pts.size() - 1)
							goal = road_pts[j]
						goal.x = clampf(goal.x, -930.0, 930.0)
						goal.y = clampf(goal.y, -930.0, 930.0)
						_plan(h, goal)
				speed = H_WANDER
			1:
				speed = H_RESPOND
				if h.path.is_empty():
					h.state = 2
					h.t = 0.0
			2:
				speed = 0.4
				if h.path.is_empty() and fmod(h.t, 6.0) < dt:
					h.path.append(h.target + Vector2.from_angle(randf() * TAU) * randf_range(4.0, 16.0))
				if h.t > 60.0:
					h.state = 0
					h.t = 0.0
					h.path = []
			3:
				if h.t > h.rest_len:
					h.state = 0
					h.t = 0.0
		if speed > 0.0 and not h.path.is_empty():
			var wp: Vector2 = h.path[0]
			var to := wp - h.center
			var d := to.length()
			var step := speed * dt
			if d <= step + 0.5:
				h.center = wp
				h.path.remove_at(0)
				step = d
			else:
				step = minf(step, d)
			var mv := to / maxf(d, 0.001) * step
			h.center += mv
			h.vel = mv / maxf(dt, 0.001)
			for i in h.pts.size():
				var v := h.pts[i]
				var nxz := _free_step(Vector2(v.x, v.z), mv)
				var hy: float = _ground(nxz.x, nxz.y)
				h.pts[i] = Vector3(nxz.x, v.y if is_nan(hy) else hy, nxz.y)
				_move_profile(v,h.pts[i])
		# strays within 20 m join (snowball), up to HORDE_MAX
		h.abs_t += dt
		if h.abs_t >= 2.0 and h.pts.size() < HORDE_MAX:
			h.abs_t = 0.0
			_absorb(h)


func _absorb(h: Horde) -> void:
	var c0 := cell_of(h.center.x - 20.0, h.center.y - 20.0)
	var c1 := cell_of(h.center.x + 20.0, h.center.y + 20.0)
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			var k := cx * 64 + cz
			if not cells.has(k):
				continue
			var arr: PackedVector3Array = cells[k]
			var keep := PackedVector3Array()
			for v in arr:
				if h.pts.size() < HORDE_MAX and Vector2(v.x - h.center.x, v.z - h.center.y).length() < 20.0:
					h.pts.append(v)
				else:
					keep.append(v)
			if keep.is_empty():
				cells.erase(k)
			else:
				cells[k] = keep


## For audio: nearest horde that is NOT already real (distance, direction, size), or {}.
func nearest_horde(pp: Vector3) -> Dictionary:
	var best := {}
	var bd := 1e9
	for h in hordes:
		var hh := h as Horde
		var d := hh.center.distance_to(Vector2(pp.x, pp.z))
		if d < bd:
			bd = d
			best = {"dist": d, "dir": Vector3(hh.center.x - pp.x, 0.0, hh.center.y - pp.z).normalized(), "size": hh.pts.size(), "state": hh.state}
	return best


func horde_list() -> Array:
	var out: Array = []
	for h in hordes:
		var hh := h as Horde
		var pts: Array = []
		for v in hh.pts:
			pts.append([v.x, v.z, profile_at(v)])
		out.append({"cx": hh.center.x, "cz": hh.center.y, "tx": hh.target.x, "tz": hh.target.y, "state": hh.state, "pts": pts})
	return out


func restore_hordes(lst: Array) -> void:
	for e in lst:
		var h := Horde.new()
		h.center = Vector2(float(e["cx"]), float(e["cz"]))
		h.target = Vector2(float(e["tx"]), float(e["tz"]))
		h.state = int(e["state"]) if int(e["state"]) != 3 else 0
		for q in e["pts"]:
			var hy: float = RoadNet.lift(terrain.data.get_height(Vector3(float(q[0]), 0.0, float(q[1]))),float(q[0]),float(q[1]))
			var point := Vector3(float(q[0]), 0.0 if is_nan(hy) else hy, float(q[1]))
			h.pts.append(point)
			if q.size() > 2 and q[2] is Dictionary: profiles[_profile_key(point)] = q[2]
		if h.state == 1:
			_plan(h, h.target)
		if h.pts.size() >= 4:
			hordes.append(h)

## Lit cabin at night (radius <= 36) / chimney smoke by day (24): hordes within 5x the radius come, strays within 3.5x drift in.
func on_light(pos: Vector3, radius: float, _source: Object) -> void:
	if radius < 20.0:
		return
	var p2 := Vector2(pos.x, pos.z)
	for h in hordes:
		var hh := h as Horde
		var d := hh.center.distance_to(p2)
		if d < radius * 5.0 and d > 15.0 and not (hh.state == 1 and hh.target.distance_to(p2) < 20.0):
			hh.state = 1
			hh.target = p2
			hh.t = 0.0
			_plan(hh, p2)
	for ev in events:
		if Vector2(float(ev[0]) - pos.x, float(ev[1]) - pos.z).length() < 25.0:
			ev[2] = maxf(float(ev[2]), radius * 3.5)
			ev[3] = clock + 60.0
			return
	events.append([pos.x, pos.z, radius * 3.5, clock + 60.0])
	if events.size() > 8:
		events.pop_front()

func add_special(p: Vector3) -> void:
	profile_at(p)
	specials.append(p)


func sleeper_list() -> Array:
	var out: Array = []
	for s in specials:
		out.append([(s as Vector3).x, (s as Vector3).y, (s as Vector3).z, profile_at(s)])
	for z in active:
		if is_instance_valid(z) and z.state == Zombie.State.SLEEP:
			out.append([z.global_position.x, z.global_position.y, z.global_position.z, z.get_meta("military_profile",{})])
	return out


func restore_sleepers(lst: Array) -> void:
	for q in lst:
		var point := Vector3(float(q[0]), float(q[1]), float(q[2]))
		specials.append(point)
		if q.size() > 3 and q[3] is Dictionary: profiles[_profile_key(point)] = q[3]


## Anonymous population lifecycle. Named residents remain owned by their story history.
func _flat_distance(a:Vector3,b:Vector3)->float:
	return Vector2(a.x-b.x,a.z-b.z).length()
func schedule_replacement(home:Vector3,identity:Dictionary,age:=0.0,kind:=0)->int:
	var id:=_next_renewal;_next_renewal+=1
	renewals.append({"id":id,"home":[home.x,home.y,home.z],"death":[home.x,home.y,home.z],"profile":identity.duplicate(true),"age":age,"away":0.0,"kind":kind})
	return id
func _lifecycle_step(delta:float)->void:
	var cleaned:=0
	var seen:Dictionary={}
	for actor in world_list.duplicate():
		var body:=actor as Zombie
		if not is_instance_valid(body) or body.is_queued_for_deletion() or not body.is_dead() or body is TownResident:continue
		if seen.has(body.get_instance_id()):continue
		seen[body.get_instance_id()]=true
		body.set_meta("managed_corpse",true)
		if body.get_meta("corpse_frozen",false):body._dead_t+=delta
		elif body._dead_t>=CORPSE_SETTLE_S:
			body.set_process(false);body.set_meta("corpse_frozen",true)
		if body.from_pop and not body.has_meta("renewal_id"):
			var identity:Dictionary=body.get_meta("military_profile",{})
			var at:Array=identity.get("home",[body.position.x,body.position.y,body.position.z])
			var id:=schedule_replacement(Vector3(at[0],at[1],at[2]),identity,body._dead_t,int(identity.get("home_kind",0)))
			renewals[-1].death=[body.position.x,body.position.y,body.position.z]
			body.set_meta("renewal_id",id)
		var away:float=float(body.get_meta("corpse_away_s",0.0))+delta if _flat_distance(body.position,player.position)>CORPSE_CLEAR_R else 0.0
		body.set_meta("corpse_away_s",away)
		if body._dead_t<CORPSE_MIN_AGE_S or away<CORPSE_AWAY_S or cleaned>=CLEANUPS_PER_STEP:continue
		# Never remove a scoped/visible corpse while it is still recognizable.
		if player.cam!=null and (_flat_distance(body.position,player.position)<240 or player.cam.fov<35) and player.cam.is_position_in_frustum(body.global_position+Vector3.UP*.3):continue
		while active.has(body):active.erase(body)
		while world_list.has(body):world_list.erase(body)
		if pool.size()<T0_CAP:park(body)
		else:body.remove_from_group("bodies");body.queue_free()
		corpses_cleaned+=1;cleaned+=1
	var made:=0
	for i in range(renewals.size()-1,-1,-1):
		var ticket:Dictionary=renewals[i];ticket.age=float(ticket.age)+delta
		var home:=Vector3(ticket.home[0],ticket.home[1],ticket.home[2])
		var death:=Vector3(ticket.death[0],ticket.death[1],ticket.death[2])
		var absent:bool=_flat_distance(home,player.position)>RENEW_CLEAR_R and _flat_distance(death,player.position)>RENEW_CLEAR_R
		ticket.away=float(ticket.away)+delta if absent else 0.0
		if float(ticket.age)<RENEW_AGE_S or float(ticket.away)<RENEW_AWAY_S or made>=2:continue
		var p:=home
		if int(ticket.kind)!=Zombie.Kind.SLEEPER:
			p=_unblock(home);p.y=_ground(p.x,p.z)
		if not is_finite(p.y):continue
		var old:Dictionary=ticket.profile
		var outfit:String=String(old.get("outfit",""))
		if outfit!="" and (not outfit_at.is_valid() or String(outfit_at.call(p.x,p.z))==""):outfit=""
		var identity:=MilitaryLoot.profile(p,outfit)
		identity.seed=int(old.get("seed",0)) ^ (int(ticket.id)*83492791)
		identity.pack=outfit=="soldier" and posmod(int(identity.seed),17)==0
		identity.home=[home.x,home.y,home.z];identity.home_kind=int(ticket.kind)
		profiles[_profile_key(p)]=identity
		if int(ticket.kind)==Zombie.Kind.SLEEPER:add_special(p)
		else:add_virtual(p)
		renewals.remove_at(i);made+=1;renewed_total+=1
func lifecycle_dict()->Dictionary:
	return {"next_id":_next_renewal,"pending":renewals.duplicate(true)}
func restore_lifecycle(data:Dictionary)->void:
	renewals.clear();_next_renewal=maxi(1,int(data.get("next_id",1)))
	for value in data.get("pending",[]):
		if not value is Dictionary or not value.get("home") is Array or value.home.size()!=3:continue
		var entry:Dictionary=value.duplicate(true)
		entry.age=maxf(0,float(entry.get("age",0)));entry.away=maxf(0,float(entry.get("away",0)))
		renewals.append(entry);_next_renewal=maxi(_next_renewal,int(entry.id)+1)
func count_around(at:Vector2,radius:float)->int:
	var count:=0
	for k in cells:
		for p:Vector3 in cells[k]:
			if Vector2(p.x,p.z).distance_to(at)<radius:count+=1
	for h:Horde in hordes:
		for p:Vector3 in h.pts:
			if Vector2(p.x,p.z).distance_to(at)<radius:count+=1
	for p:Vector3 in specials:
		if Vector2(p.x,p.z).distance_to(at)<radius:count+=1
	for actor:Zombie in active:
		if is_instance_valid(actor) and not actor.is_dead() and Vector2(actor.position.x,actor.position.z).distance_to(at)<radius:count+=1
	return count
