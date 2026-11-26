class_name Store
extends Node3D
## Roadside general store: bigger than the hut, door + 4 windows, three searchable spots (shelves, counter, crates).
## Same collider API as Cabin/Hut. Local frame: +Z is the door side.

const MODEL := "res://assets/models/buildings/store.glb"
const FLOOR_LOCAL_Y := 0.3
const HX := 3.2
const HZ := 2.3
const WALL_T := 0.12
const DOOR_HALF := 0.5
const RAMP_LEN := 1.4
## Physical stock locations for the three existing searches.
const LOOT_SPOTS := [Vector3(-1.5, 1.517, -1.95), Vector3(1.59, 1.487, -0.92), Vector3(-2.49, 1.207, -0.9)]
const LOOT_NAMES := ["Search shelves", "Search counter", "Search crates"]

var detail_enabled := false
var _dressing:Node3D

var floor_y := 0.0
var door_open := true
var door_boards := 0
var door_hp := 90.0
var door_broken := false
var looted := [false, false, false]
var _walls: Array[Rect2] = []
var openings: Array[Opening] = []
var _door_pivot: Node3D
var _fill: OmniLight3D
var interior: InteriorLighting
var stove: Stove
var _door_rect := Rect2(-DOOR_HALF, HZ - 0.04, 2 * DOOR_HALF, 0.08)


## Footprint test for planning (half extents incl. porch).
static func footprint() -> Vector2:
	return Vector2(HX + 0.5, HZ + 1.6)


func setup(terrain: Terrain3D, x: float, z: float, yaw_deg: float) -> bool:
	var hmax := -1e9
	for cx in [-HX, 0.0, HX]:
		for cz in [-HZ, 0.0, HZ]:
			var p := Vector3(x, 0, z) + Basis(Vector3.UP, deg_to_rad(yaw_deg)) * Vector3(cx, 0, cz)
			var h: float = terrain.data.get_height(p)
			if is_nan(h):
				return false
			hmax = maxf(hmax, h)
	position = Vector3(x, hmax - 0.1, z)
	rotation_degrees = Vector3(0, yaw_deg, 0)
	floor_y = position.y + FLOOR_LOCAL_Y
	var model := (load("res://assets/route_detail/store_shell.glb" if detail_enabled else MODEL) as PackedScene).instantiate()
	add_child(model)
	if detail_enabled: CabinSnow.attach_roof(self, "store_shell", int(absf(x * 3.1 + z * 7.7)))   # W25 S10
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = mat
		if detail_enabled:
			var timber:=ShaderMaterial.new();timber.shader=preload("res://world/shaders/winter_timber.gdshader")
			timber.set_shader_parameter("grain",preload("res://assets/environment_detail/textures/timber_alb.png"));(mi as MeshInstance3D).material_override=timber
			timber.set_shader_parameter("grime",1.0);timber.set_shader_parameter("floor_y",FLOOR_LOCAL_Y)
	var t := WALL_T
	_walls = [
		Rect2(-HX - t, -HZ - t, 2 * HX + 2 * t, 2 * t),
		Rect2(-HX - t, HZ - t, HX + t - DOOR_HALF, 2 * t),
		Rect2(DOOR_HALF, HZ - t, HX + t - DOOR_HALF, 2 * t),
		Rect2(-HX - t, -HZ - t, 2 * t, 2 * HZ + 2 * t),
		Rect2(HX - t, -HZ - t, 2 * t, 2 * HZ + 2 * t),
	]
	_build_door()
	openings.append(Opening.make(self, "window", 1.0, 0.8, Vector3(-1.9, 1.5, HZ), 0.0))
	openings.append(Opening.make(self, "window", 1.0, 0.8, Vector3(1.9, 1.5, HZ), 0.0))
	openings.append(Opening.make(self, "window", 1.0, 0.8, Vector3(HX, 1.5, 0.0), 90.0))
	openings.append(Opening.make(self, "window", 1.0, 0.8, Vector3(-HX, 1.5, 0.0), -90.0))
	stove = Stove.new(); stove.build(self, "pot_belly", Vector3(-1.87, FLOOR_LOCAL_Y, -0.45), Vector3(-1.87, 4.8, -0.45), 0.0, FLOOR_LOCAL_Y + 2.85 if detail_enabled else -1.0)  # plain store.glb has its own pipe (gen_store.py)
	interior = InteriorLighting.new(); add_child(interior)  # window pools + bounce (replaces the flat fill)
	interior.fill_energy = 0.8   # W9: the shadowless centre fill flattened the shop; tubes (shadowed) and windows carry it
	interior.build(openings, Vector3(0, FLOOR_LOCAL_Y + 1.7, 0), maxf(HX, HZ), stove.fire, stove.position, 2 if OS.get_cmdline_user_args().has("store_lite") else 4)   # W9: every window pool shadowed (unshadowed 50 deg spots lit the shelves flat)
	if detail_enabled:
		var identity:Node3D=(load("res://assets/route_detail/store_identity.glb") as PackedScene).instantiate();add_child(identity)
		_dressing=(load("res://assets/store_supported/store_dressing.glb") as PackedScene).instantiate();add_child(_dressing)
		for node:MeshInstance3D in identity.find_children("*","MeshInstance3D",true,false):node.visibility_range_end=220
		for node:MeshInstance3D in _dressing.find_children("*","MeshInstance3D",true,false):node.visibility_range_end=85
		# W3: the printed matches / medical cartons read as blank white cubes under the store lamp: carton board
		for node:MeshInstance3D in _dressing.find_children("*","MeshInstance3D",true,false):
			for si in node.mesh.get_surface_count():
				var sm:=node.mesh.surface_get_material(si) as StandardMaterial3D
				if sm!=null and sm.resource_name in ["graphic_matches","graphic_medical","graphic_ledger"]:
					var cb:=sm.duplicate() as StandardMaterial3D;cb.albedo_color=Color(.80,.70,.55) if sm.resource_name!="graphic_ledger" else Color(.86,.82,.72);cb.roughness=.9
					node.set_surface_override_material(si,cb)
		_fill_shelves()
		update_loot_visuals()
	return true

## W4: TLD stores are crowded - rows of tins two deep, gaps where people already took some. The authored stock
## stood one tin per bay, so a back row (toward the wall) and a sideways neighbour are copied from it, each kept
## or dropped by a seeded roll; they live under ShelfStock so looting the shelf still empties all of it.
func _fill_shelves()->void:
	var stock:=_dressing.find_child("ShelfStock",true,false) as MeshInstance3D
	if stock==null or stock.mesh==null:return
	# the tins only (steel bodies + printed labels), not the cartons
	var tins:=ArrayMesh.new()
	for si in stock.mesh.get_surface_count():
		var m:=stock.mesh.surface_get_material(si)
		if m!=null and (m.resource_name=="aged_steel" or m.resource_name.begins_with("graphic_") and m.resource_name.ends_with("beans")):
			tins.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,stock.mesh.surface_get_arrays(si));tins.surface_set_material(tins.get_surface_count()-1,m)
	for off:Vector3 in [Vector3(.14,0,0),Vector3(.07,0,-.085)]:   # a neighbour and one behind: full rows read as an untouched shop, gaps as a picked-over one
		var c:=MeshInstance3D.new();c.mesh=tins;stock.add_child(c)
		c.position=off
		c.visibility_range_end=85
	# loose paper on the floor (receipts, a torn notice) - an empty, swept floor read as a set, not a looted store
	var rng:=RandomNumberGenerator.new();rng.seed=7742
	var pm:=StandardMaterial3D.new();pm.albedo_color=Color(.46,.43,.36);pm.roughness=.95;pm.cull_mode=BaseMaterial3D.CULL_DISABLED
	for k in 7:
		var q:=MeshInstance3D.new();var qm:=PlaneMesh.new();qm.size=Vector2(rng.randf_range(.12,.24),rng.randf_range(.16,.30));q.mesh=qm;q.material_override=pm
		add_child(q);q.position=Vector3(rng.randf_range(-HX+.5,HX-.6),FLOOR_LOCAL_Y+.004+k*.0004,rng.randf_range(-HZ+.6,HZ-.8));q.rotation.y=rng.randf()*TAU
		q.visibility_range_end=40

func update_loot_visuals()->void:
	if _dressing==null:return
	for i in 3:
		var stock:Node3D=_dressing.find_child(["ShelfStock","CounterStock","CrateStock"][i],true,false)
		if stock!=null:stock.visible=not looted[i]

func support_rifle(pickup:ItemPickup)->void:
	# Empty middle-shelf section: 1.2 m long and .35 m deep, top 1.425 m.
	pickup.support="store_rifle";pickup.rotation.y=rotation.y
	var gun:=pickup.get_child(0) as Node3D
	gun.rotation=Vector3(0,PI/2,PI/2);gun.position=Vector3.ZERO
	var lo:=Vector3(INF,INF,INF);var hi:=-lo
	for m:MeshInstance3D in gun.find_children("*","MeshInstance3D",true,false):
		for surface in m.mesh.get_surface_count():
			for v:Vector3 in m.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				var q:=pickup.to_local(m.to_global(v));lo=lo.min(q);hi=hi.max(q)
	gun.position=Vector3(-(lo.x+hi.x)*.5,-lo.y,-(lo.z+hi.z)*.5)
	pickup.global_position=to_global(Vector3(.95,1.427,-2.0))

func is_legacy_rifle_cache(pickup:ItemPickup)->bool:
	# Old authored cache used the search marker plus floor height. Player drops
	# are placed on the floor, so this exact elevated spot is safe to migrate.
	return pickup.id=="north_service_rifle" and pickup.n==1 and pickup.cond<0 and to_local(pickup.global_position).distance_to(Vector3(-1.5,1.83,-1.95))<.003

func _build_door() -> void:
	_door_pivot = Node3D.new()
	_door_pivot.position = Vector3(-DOOR_HALF, FLOOR_LOCAL_Y, HZ)
	add_child(_door_pivot)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2 * DOOR_HALF, 2.0, 0.07)
	mi.mesh = bm
	mi.position = Vector3(DOOR_HALF, 1.0, 0.0)
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.20, 0.15, 0.11)
	dm.roughness = 0.95
	mi.material_override = dm
	_door_pivot.add_child(mi)
	_door_pivot.rotation.y = deg_to_rad(105.0)


func set_night(f: float) -> void:
	if _fill != null:
		_fill.light_energy = 0.25 * clampf(1.0 - f, 0.0, 1.0)   # W9: a second shadowless fill (0.9) on top of the interior one


func toggle_door() -> void:
	if door_broken:
		return
	door_open = not door_open
	var tw := create_tween()
	tw.tween_property(_door_pivot, "rotation:y", deg_to_rad(105.0) if door_open else 0.0, 0.5).set_trans(Tween.TRANS_SINE)


func state_dict() -> Dictionary:
	return {'looted': looted.duplicate(), 'open': door_open, 'broken': door_broken, 'hp': door_hp, 'fire': stove.fire.to_dict() if stove != null else {}}


func restore_state(d: Dictionary) -> void:
	var lv: Array = d.get('looted', [])
	for i in range(mini(lv.size(), looted.size())):
		looted[i] = bool(lv[i])
	door_broken = bool(d.get('broken', false))
	door_open = bool(d.get('open', true)) or door_broken
	door_hp = float(d.get('hp', 90.0))
	if stove != null and d.has('fire'): stove.fire.restore(d.fire)
	if _door_pivot != null:
		_door_pivot.rotation.y = deg_to_rad(120.0 if door_broken else (105.0 if door_open else 0.0))

	update_loot_visuals()


func loot_world_pos(i: int) -> Vector3:
	var s: Vector3 = LOOT_SPOTS[i]
	return to_global(s)


func noise_leak() -> float:
	return 1.0 if door_open else 0.45


func sight_line_open(a: Vector3, b: Vector3) -> bool:
	var la := to_local(a)
	var lb := to_local(b)
	if door_open and (la.z > HZ) != (lb.z > HZ):
		var t := (HZ - la.z) / (lb.z - la.z)
		var p := la + (lb - la) * t
		if absf(p.x) < DOOR_HALF and p.y > FLOOR_LOCAL_Y and p.y < 2.3:
			return true
	for o in openings:
		if o.open_fraction() >= 0.5 and o.segment_through(a, b):
			return true
	return false


func door_world_pos() -> Vector3:
	return to_global(Vector3(0.0, 0.0, HZ + 0.7))


func bash_door(dmg: float) -> void:
	if door_broken or door_open:
		return
	door_hp -= dmg
	_door_pivot.rotation.y = sin(Time.get_ticks_msec() * 0.06) * 0.03
	if door_hp <= 0.0:
		door_broken = true
		door_open = true
		var tw := create_tween()
		tw.tween_property(_door_pivot, "rotation:y", deg_to_rad(120.0), 0.25)


func to_local_xz(x: float, z: float) -> Vector2:
	var l := to_local(Vector3(x, position.y, z))
	return Vector2(l.x, l.z)


func contains_xz(x: float, z: float) -> bool:
	var l := to_local_xz(x, z)
	return absf(l.x) < HX - 0.2 and absf(l.y) < HZ - 0.2


func resolve(x: float, z: float, r: float) -> Vector2:
	var l := to_local_xz(x, z)
	var moved := false
	var rects := _walls.duplicate()
	if stove != null: rects.append(stove.footprint)
	if detail_enabled:
		rects.append_array([Rect2(1.25,-1.3,.70,2.6),Rect2(-2.90,-1.20,.80,.60),Rect2(-2.88,.12,.56,.56),Rect2(-2.28,.62,.56,.56),Rect2(-2.70,-2.22,3.40,.36)])
	if not door_open:
		rects.append(_door_rect)
	for w in rects:
		var cx := clampf(l.x, w.position.x, w.end.x)
		var cz := clampf(l.y, w.position.y, w.end.y)
		var d := l - Vector2(cx, cz)
		var dl := d.length()
		if dl < r:
			moved = true
			if dl > 0.0001:
				l = Vector2(cx, cz) + d / dl * r
			else:
				var edges:=[l.x-w.position.x,w.end.x-l.x,l.y-w.position.y,w.end.y-l.y]
				var side:int=edges.find(edges.min())
				if side==0:l.x=w.position.x-r
				elif side==1:l.x=w.end.x+r
				elif side==2:l.y=w.position.y-r
				else:l.y=w.end.y+r
	if not moved:
		return Vector2(x, z)
	var wv := to_global(Vector3(l.x, 0.0, l.y))
	return Vector2(wv.x, wv.z)


func floor_at(x: float, z: float, terrain_h: float) -> float:
	var l := to_local_xz(x, z)
	if absf(l.x) < HX - 0.2 and l.y > -HZ + 0.2 and l.y <= HZ - 0.2:
		return floor_y
	if absf(l.x) < HX - 0.4 and l.y > HZ - 0.2 and l.y <= HZ + 1.5:
		return floor_y   # covered porch deck
	if absf(l.x) < DOOR_HALF + 0.2 and l.y > HZ - 0.2 and l.y <= HZ + 0.4:
		return floor_y
	if absf(l.x) < DOOR_HALF + 0.35 and l.y > HZ + 1.5 and l.y < HZ + 1.5 + RAMP_LEN:
		var t := (l.y - (HZ + 1.5)) / RAMP_LEN
		return lerpf(floor_y, terrain_h, t)
	return NAN


## Head clearance for the custom controller; does not affect the walking floor.
func ceiling_at_world(eye: Vector3) -> float:
	var p := to_local(eye)
	if absf(p.x) < DOOR_HALF + 0.20 and absf(p.z - HZ) < 0.30:
		return global_position.y + 2.30
	if absf(p.x) > HX or p.z < -HZ or p.z > HZ + 1.5: return INF
	if p.z > HZ: return global_position.y + 2.70
	return global_position.y + 2.95 + 1.2 * (1.0 - absf(p.z) / 2.65)
