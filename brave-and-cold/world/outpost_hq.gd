class_name OutpostHQ
extends Node3D
## W18 O4b/c: an enterable outpost building (the HQ, the hangar; data-driven from the manifest entry).
## (Class kept as OutpostHQ: the HQ was the first.) Geometry and every collider / window / door /
## search spot come from the generator manifest (assets/outpost/manifest.json "hq"), so Blender and Godot never
## disagree. Same collider API as Cabin / Clinic. Local frame: +Z is the front (double doors).

var m: Dictionary = {}
var floor_y := 0.0
var hx := 14.0
var hz := 7.0
var _walls: Array[Rect2] = []
var _shot_walls:Array[Rect2]=[]
var furniture:Array[FurnitureProp]=[]
var openings: Array[Opening] = []
var doors: Dictionary = {}   # name -> {pivot, open, rect: Rect2, c: Vector2, w, yaw}
var door_open := true        # front double doors (zombie / Clinic API)
var door_hp := 120.0
var door_broken := false
var door_boards := 0   # zombie breach API (the doors here are not boardable)
var probe: ReflectionProbe
var stove: Stove   # barracks: a pot-belly the player can light (the shared Stove / FireSource)
var _stock_vis: Dictionary = {}   # loot id -> Node3D (boxes / tins on the shelf while it still holds anything)
var stock: Dictionary = {}   # loot id -> StorageChest
var world: Node3D
var interior: InteriorLighting
var read_log_done := false
var stock_entries: Array = []
var boarding: BoardingDrill

const LOOT := {
	"field_pack_cache": [["military_backpack",1],["military_boots",1]],
	"countermeasure_cache": [["outbreak_treatment",1],["fever_tablets",2]],
	"radio_desk": [["cell_batteries", 2], ["flashlight", 1]],
	"duty_desk": [["matches", 2], ["ammo_9mm", 6]],
	"co_desk": [["matches", 1], ["toque", 1], ["antibiotics", 1]],
	"strongbox": [["service_9", 1], ["ammo_9mm", 12], ["flare", 1]],   # the CO's sidearm (holster slot: W18)
	"stores_a": [["beans", 3], ["parka", 1], ["bandage", 3], ["rag", 4]],
	"stores_b": [["flare", 2], ["lamp_oil", 1], ["duct_tape", 1], ["nails", 12]],
	"workbench": [["hammer", 1], ["screwdriver", 1], ["duct_tape", 1], ["nails", 20]],
	"truck": [["flashlight", 1], ["lamp_oil", 1], ["cell_batteries", 1]],
	"drums": [["lamp_oil", 2]],
	"crates": [["beans", 2], ["flare", 1], ["rag", 3]],
	"locker_a": [["sweater", 1], ["toque", 1]],
	"locker_b": [["work_gloves", 1], ["rag", 2], ["matches", 1]],
	"locker_c": [["bandage", 2], ["beans", 1]],
	"footlockers": [["jerky", 2], ["matches", 1], ["cordage", 2]],
	# W19c field hospital: the medicine that matters is here, not in the town (PZ: the hospital is the prize)
	"ward_crates": [["bandage", 4], ["antiseptic", 2], ["rag", 3]],
	"ward_desk": [["antibiotics", 1], ["matches", 1], ["fever_tablets",2]],
	"or_cabinet": [["antiseptic", 2], ["antibiotics", 2], ["bandage", 2]],
	"or_trolley": [["sewing_kit", 1], ["rag", 2]],
	# W19e mess hall
	"mess_pantry": [["beans", 4], ["potato", 2], ["carrot", 2], ["veg_soup", 1]],
	"mess_prep": [["knife", 1], ["matches", 1], ["rag", 2]],
	"mess_range": [["cooking_pot", 1]],
	"mess_line": [["beans", 1], ["empty_bottle", 2], ["clean_water", 1]],
	"mess_cots": [["bandage", 2], ["sweater", 1]],
	# W19j motor pool
	"garage_bench": [["hammer", 1], ["screwdriver", 1], ["duct_tape", 1], ["nails", 20]],
	"garage_shelves": [["lamp_oil", 2], ["rag", 3], ["cell_batteries", 1]],
	"garage_truck": [["flashlight", 1], ["flare", 1], ["work_gloves", 1]],
	# W19h barracks B
	"bar2_nco_desk": [["ammo_9mm", 6], ["matches", 1], ["flashlight", 1]],
	"bar2_nco_locker": [["parka", 1], ["work_gloves", 1], ["north_ridge_357", 1], ["ammo_357", 12]],
	"bar2_lockers": [["toque", 1], ["bandage", 2], ["rag", 2]],
	"bar2_footlockers": [["jerky", 2], ["cordage", 2], ["matches", 1]],
	"bar2_rec": [["cell_batteries", 2], ["beans", 1], ["empty_bottle", 2]],
}
var building_id := "hq"


func setup(entry: Dictionary, model: Node3D, pos: Vector3, yaw: float) -> void:
	m = entry
	position = pos
	rotation.y = yaw
	add_child(model)
	model.position = Vector3.ZERO
	model.rotation = Vector3.ZERO
	floor_y = pos.y + float(m.get("floor_y", 0.35))
	hx = float(m["half"][0]); hz = float(m["half"][1])
	for r: Array in m["walls"]:
		_walls.append(Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3])))
	_shot_walls.assign(_walls)
	var furniture_rects:Array[Rect2]=[]
	for placement:Dictionary in m.get("furniture",[]):
		var prop:=FurnitureProp.new();add_child(prop);prop.configure(String(placement.asset),String(placement.variant))
		var at:Array=placement.pos;prop.position=Vector3(at[0],at[1],at[2]);prop.rotation.y=deg_to_rad(float(placement.get("yaw",0)))
		furniture.append(prop)
		var footprint:Array=placement.walking_rect
		furniture_rects.append(Rect2(footprint[0],footprint[1],footprint[2],footprint[3]))
	for r: Array in m["solids"]:
		var rect:=Rect2(float(r[0]),float(r[1]),float(r[2]),float(r[3]));_walls.append(rect)
		if not furniture_rects.any(func(item:Rect2)->bool:return item.is_equal_approx(rect)):_shot_walls.append(rect)
	var fy := float(m.get("floor_y", 0.35))
	for wv: Array in m["windows"]:
		var yawd := float(wv[3])
		var n := Basis(Vector3.UP, deg_to_rad(yawd)) * Vector3(0, 0, 1)
		openings.append(Opening.make(self, "window", 1.0, 1.0, Vector3(float(wv[0]), float(wv[1]) + fy, float(wv[2])) - n * 0.1, yawd))
	for dn: String in m["doors"]:
		var dv: Array = m["doors"][dn]
		_build_door(dn, Vector2(float(dv[0]), float(dv[1])), float(dv[2]), float(dv[3]), fy, String(dv[4]) if dv.size() > 4 else "", dv.size() > 5 and bool(dv[5]))
	# Godot has no sky occlusion: a sealed 28 m room got the full outdoor sky ambient and read as an evenly lit stage.
	# An interior reflection probe over the rooms replaces the sky ambient with a dim, cold one; window pools and the
	# InteriorLighting fills then do the work (TLD: dark rooms, light where the windows are).
	probe = ReflectionProbe.new()
	probe.name = "InteriorAmbient"
	probe.interior = true
	var ch := float(m.get("probe_top", m.get("ceiling_y", 3.1))) - fy   # W19c: under a curved roof the box stops low (the canvas takes its own ambient)
	# the box must hold the inner wall faces (0.2 m in from the shell) with a hard edge: 0.45 short of the walls and
	# the default 1 m blend left every wall in a smeared mix of sky and interior ambient
	probe.size = Vector3(hx * 2.0 - 0.2, ch + 0.12, hz * 2.0 - 0.2)   # floor to just past the ceiling
	probe.blend_distance = 0.05
	probe.position = Vector3(0, fy + ch * 0.5, 0)
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = Color(0.34, 0.37, 0.42)
	probe.ambient_color_energy = 0.32
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.box_projection = true   # reflections parallax-correct to the room's walls (not an infinitely far cube)
	# reflections almost off: captured once, the cube's horizon is the dark dado/window band, and every matte wall
	# seen at a grazing angle mirrored it as a dark smeared stripe at eye height. Rooms are matte (TLD).
	probe.intensity = 0.06
	add_child(probe)
	if m.has("stove"):
		var sv: Dictionary = m["stove"]
		var sp := Vector3(float(sv.pos[0]), float(sv.pos[1]), float(sv.pos[2]))
		var ct := Vector3(float(sv.chimney[0]), float(sv.chimney[1]), float(sv.chimney[2]))
		stove = Stove.new()
		stove.build(self, String(sv.kind), sp, ct, float(sv.get("yaw", 0.0)), sp.y + 0.75)
		_walls.append(stove.footprint)
		_shot_walls.append(stove.footprint)
	interior = InteriorLighting.new()
	add_child(interior)
	# a 28 m hall must not take one room-wide fill: radius 6 keeps the light where the windows are
	interior.fill_energy = 0.8
	interior.build(openings, Vector3(0, fy + 1.3, 0), float(m.get("light_radius", 6.0)), stove.fire if stove != null else null, stove.position if stove != null else Vector3.INF, 2)
	_build_sun_gaps(m, fy)
	if m.has("boarding"):
		boarding = BoardingDrill.new()
		boarding.name = "BoardingDrill"
		add_child(boarding)
		boarding.setup(m["boarding"])
	if m.has("vehicle"):   # W19j: a kit vehicle parked inside (the motor pool's pickup); its footprint is in 'solids'
		var vd: Dictionary = m["vehicle"]
		var vi := VehicleKit.instance(String(vd.kind))
		if vi != null:
			add_child(vi)
			vi.position = Vector3(float(vd.pos[0]), float(vd.pos[1]), float(vd.pos[2]))
			vi.rotation.y = deg_to_rad(float(vd.get("yaw", 0.0)))
	if bool(m.get("canvas", false)):
		_canvas_glow = OmniLight3D.new()
		add_child(_canvas_glow)
		_canvas_glow.position = Vector3(0, fy + 1.3, 0)
		_canvas_glow.light_volumetric_fog_energy = 0.0   # low: lights the deck and the canvas evenly (under the crown it painted a hot spot)
		_canvas_glow.omni_range = maxf(hx, hz) * 2.0
		_canvas_glow.omni_attenuation = 0.8
		_canvas_glow.shadow_enabled = false
		_canvas_glow.light_specular = 0.0
		_canvas_glow.light_color = Color(1.0, 0.86, 0.66)
		_canvas_glow.distance_fade_enabled = true; _canvas_glow.distance_fade_begin = 50.0; _canvas_glow.distance_fade_length = 10.0
	# W18 O7: the room fill is a bounce stand-in for a long hall, not a lamp: its short range (1.6 x radius) cut off
	# inside the hall and drew a hot spot on the ceiling over the centre. A gentle 1/d^0.6 falloff reaching past
	# the far ends keeps the bounce even; window pools and the door gaps carry the contrast.
	if interior._fill != null:
		interior._fill.omni_attenuation = 0.6
		interior._fill.omni_range = maxf(hx, hz) * 2.1
		interior.fill_energy = 1.0 if float(m.get("ceiling_y", 3.1)) - fy > 5.0 else 0.7


var _sun_gaps: Array[SpotLight3D] = []
var _canvas_glow: OmniLight3D   # W19c: daylight through tent canvas lights the floor (soft, warm, shadowless)


## W18 O7: daylight through openings that are not windows (the hangar's door gap, a torn sheet): shadowed spots
## from just outside, so the beam lands on the floor in the opening's own shape. Energy follows the day.
func _build_sun_gaps(m: Dictionary, fy: float) -> void:
	for g: Array in m.get("sun_gaps", []):
		var sp := SpotLight3D.new()
		add_child(sp)
		var from := Vector3(float(g[0]), float(g[1]) + fy, float(g[2]))
		var aim := Vector3(float(g[3]), float(g[4]) + fy, float(g[5]))
		sp.transform = Transform3D(Basis.looking_at(aim - from, Vector3.UP), from)
		sp.spot_angle = float(g[6]); sp.spot_angle_attenuation = 0.9
		sp.spot_range = float(g[7]); sp.spot_attenuation = 0.6
		sp.shadow_enabled = true; sp.shadow_blur = 1.6; sp.shadow_bias = 0.04
		sp.light_specular = 0.1
		sp.light_color = Color(0.86, 0.90, 1.0)
		sp.light_volumetric_fog_energy = 0.9   # W19h: a shaft through the dust from the gap
		sp.distance_fade_enabled = true; sp.distance_fade_begin = 60.0; sp.distance_fade_length = 15.0
		_sun_gaps.append(sp)


## Daylight / weather drive the interior ambient (a fixed probe ambient would light the rooms at midnight).
func update_light(day: float, overcast: float, precip: float) -> void:
	if probe == null: return
	# walls / ceiling now actually sit in the probe (they were outside it, on sky ambient): a little more bounce
	probe.ambient_color_energy = 0.035 + 0.42 * day * (1.0 - 0.35 * overcast) * (1.0 - 0.35 * precip)
	probe.ambient_color = Color(0.30, 0.33, 0.40).lerp(Color(0.34, 0.37, 0.42), day)
	for sp: SpotLight3D in _sun_gaps:
		sp.light_energy = 3.2 * day * (1.0 - 0.55 * overcast) * (1.0 - 0.5 * precip)
		sp.visible = sp.light_energy > 0.02
	var ac := probe.ambient_color * probe.ambient_color_energy   # the shells' inside faces take the same ambient
	(Outpost.shared_material("TrimIn") as ShaderMaterial).set_shader_parameter("amb", Vector3(ac.r, ac.g, ac.b))
	(Outpost.shared_material("Beam") as StandardMaterial3D).emission_energy_multiplier = probe.ambient_color_energy * 0.16   # W19h: bounce on the joists (0.55 glowed like light strips)
	if bool(m.get("canvas", false)):
		var cm := Outpost.shared_material("CanvasIn") as ShaderMaterial
		cm.set_shader_parameter("amb", Vector3(ac.r, ac.g, ac.b))
		var tk := 0.40 * day * day * (1.0 - 0.45 * overcast) * (1.0 - 0.3 * precip)   # day^2: no glow from moonlight
		cm.set_shader_parameter("trans", Vector3(1.0, 0.86, 0.66) * tk)
		if _canvas_glow != null:
			_canvas_glow.light_energy = 2.2 * tk
			_canvas_glow.visible = tk > 0.01


## Doors: leaves of weathered steel on hinges at the gap edge; the front pair splits down the middle.
func _build_door(dn: String, c: Vector2, w: float, yawd: float, fy: float, label := "", fixed := false) -> void:
	var leaves: Array = []
	if fixed:   # a permanent gap (the hangar's jammed leaves): always open, nothing to toggle
		var rect0 := Rect2(c.x - w * 0.5, c.y - 0.12, w, 0.24)
		doors[dn] = {"leaves": [], "open": true, "rect": rect0, "c": c, "w": w, "yaw": yawd, "label": label, "fixed": true}
		door_open = true
		return
	var nleaves := 2 if w > 1.5 else 1
	var lw := w / float(nleaves)
	var b := Basis(Vector3.UP, deg_to_rad(yawd))
	var t := b * Vector3(1, 0, 0)
	for i in nleaves:
		var piv := Node3D.new()
		var side := -1.0 if i == 0 else 1.0
		piv.position = Vector3(c.x, fy, c.y) + t * (side * w * 0.5) - b * Vector3(0, 0, 0.1)
		piv.rotation.y = deg_to_rad(yawd)
		add_child(piv)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(lw - 0.02, 2.18, 0.06)
		mi.mesh = bm
		mi.position = Vector3(-side * lw * 0.5, 1.1, 0)
		mi.material_override = Outpost.shared_material("Olive")
		piv.add_child(mi)
		leaves.append([piv, side])
	var rect := Rect2(c.x - w * 0.5, c.y - 0.12, w, 0.24) if absf(sin(deg_to_rad(yawd))) < 0.5 else Rect2(c.x - 0.12, c.y - w * 0.5, 0.24, w)
	doors[dn] = {"leaves": leaves, "open": false, "rect": rect, "c": c, "w": w, "yaw": yawd, "label": label, "fixed": false}
	door_open = false if dn == "front" else door_open
	_pose_door(dn)


func _pose_door(dn: String, animate := false) -> void:
	var d: Dictionary = doors[dn]
	for lv: Array in d.leaves:
		var piv: Node3D = lv[0]
		var target := deg_to_rad(float(d.yaw) + (lv[1] * 100.0 if d.open else 0.0))
		if animate: create_tween().tween_property(piv, "rotation:y", target, 0.5).set_trans(Tween.TRANS_SINE)
		else: piv.rotation.y = target


func toggle_door(dn: String) -> void:
	if dn == "front" and door_broken or bool(doors[dn].get("fixed", false)):
		return
	doors[dn].open = not doors[dn].open
	if dn == "front": door_open = doors[dn].open
	_pose_door(dn, true)


# ------------------------------------------------------------------ collider API
func noise_leak() -> float:
	for dn: String in doors:
		if doors[dn].open: return 1.0
	return 0.4


func to_local_xz(x: float, z: float) -> Vector2:
	var l := to_local(Vector3(x, position.y, z))
	return Vector2(l.x, l.z)


func contains_xz(x: float, z: float) -> bool:
	var l := to_local_xz(x, z)
	return absf(l.x) < hx - 0.2 and absf(l.y) < hz - 0.2


func sight_line_open(a: Vector3, b: Vector3) -> bool:
	var la := to_local(a); var lb := to_local(b)
	for dn: String in doors:
		var d: Dictionary = doors[dn]
		if not d.open: continue
		var r: Rect2 = d.rect
		for k in 9:   # sample the segment where it crosses the wall line
			var p := la.lerp(lb, float(k) / 8.0)
			if r.grow(0.15).has_point(Vector2(p.x, p.z)) and p.y > floor_y - position.y and p.y < floor_y - position.y + 2.2:
				return true
	for o in openings:
		if o.open_fraction() >= 0.5 and o.segment_through(a, b):
			return true
	return false


## Bullets / sound: march the part of the ray inside the footprint; walls, closed doors and furniture stop it,
## open or broken windows let it through, the ceiling / roof stops it from above.
func ray_t(eye: Vector3, dir: Vector3, max_t: float) -> float:
	var o := to_local(eye)
	var v := global_basis.inverse() * dir
	var t0 := 0.0
	var t1 := max_t
	for axis in [0, 2]:
		var lo := -(hx + 0.3) if axis == 0 else -(hz + 0.3)
		var hi := -lo
		if absf(v[axis]) < 1e-6:
			if o[axis] < lo or o[axis] > hi: return INF
			continue
		var ta := (lo - o[axis]) / v[axis]
		var tb := (hi - o[axis]) / v[axis]
		t0 = maxf(t0, minf(ta, tb)); t1 = minf(t1, maxf(ta, tb))
	if t0 > t1:
		return INF
	var boarding_hit := INF
	if boarding != null:
		boarding_hit = boarding.wall_hit(o, o + v * max_t)
		t1 = minf(t1, boarding_hit)
	for prop:FurnitureProp in furniture:
		boarding_hit=minf(boarding_hit,prop.ray_t(eye,dir,max_t))
	t1=minf(t1,boarding_hit)
	var rects := _shot_walls.duplicate()
	for dn: String in doors:
		if not doors[dn].open: rects.append(doors[dn].rect)
	var t := t0
	var top := float(m.get("ceiling_y", 3.1))
	while t <= t1:
		var p := o + v * t
		if p.y > top and p.y < top + 2.4 and absf(p.x) < hx and absf(p.z) < hz:
			return t
		if p.y > -0.2 and p.y < 3.4:
			for r: Rect2 in rects:
				if r.has_point(Vector2(p.x, p.z)):
					var wp := to_global(p)
					var through := false
					for op in openings:
						if op.open_fraction() >= 0.5 and op.segment_through(wp - dir * 0.3, wp + dir * 0.3): through = true; break
					if not through: return t
					break
		t += 0.07
	return boarding_hit


# ------------------------------------------------------------------ routing (zombies, any walker)
const DOOR_ROOM := {"front": "ops", "rear": "stores", "side": "office"}


func room_of(p: Vector3) -> String:
	var l := to_local_xz(p.x, p.z)
	for rn: String in m.get("rooms", {}):
		var r: Array = m["rooms"][rn]
		if Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3])).has_point(l):
			return rn
	return ""


## Next point for a walker at `a` (inside) heading for `b` (inside): itself, or the doorway it must pass first.
## Close to a doorway the point is pushed 1.2 m through it, so the walker leaves the old room instead of
## stalling on the line between them.
func route_point(a: Vector3, b: Vector3) -> Vector3:
	var ra := room_of(a)
	var rb := room_of(b)
	if ra == "" or rb == "" or ra == rb:
		return b
	var dws: Dictionary = m.get("doorways", {})
	# star layout: every side room opens onto one hub room
	var via: String = ra if dws.has(ra) else rb
	if not dws.has(via):
		return b
	var dw: Array = dws[via]
	var d := Vector2(float(dw[0]), float(dw[1]))
	var nxt: String = String(dw[2]) if ra == via else via   # the room on the far side of this doorway
	var nr: Array = m["rooms"][nxt]
	var ncen := Vector2(float(nr[0]) + float(nr[2]) * 0.5, float(nr[1]) + float(nr[3]) * 0.5)
	var cr: Array = m["rooms"][ra]
	var ccen := Vector2(float(cr[0]) + float(cr[2]) * 0.5, float(cr[1]) + float(cr[3]) * 0.5)
	var dc := ncen - ccen   # room centre to room centre: across the partition, never along it
	var push := Vector2(signf(dc.x), 0.0) if absf(dc.x) > absf(dc.y) else Vector2(0.0, signf(dc.y))
	var la := to_local_xz(a.x, a.z)
	var tgt := d
	if la.distance_to(d) < 0.9:
		tgt = d + push * 1.2
	return to_global(Vector3(tgt.x, floor_y - position.y, tgt.y))


## Where a walker outside should head to get to `p`: the open door into p's room, else the nearest open door.
func route_entry(z: Vector3, p: Vector3) -> Vector3:
	var want := room_of(p)
	var best := Vector3.INF
	var bd := INF
	for dn: String in doors:
		var d: Dictionary = doors[dn]
		if not d.open: continue
		var c: Vector2 = d.c
		var out := Vector2(sin(deg_to_rad(float(d.yaw))), cos(deg_to_rad(float(d.yaw))))
		var w := to_global(Vector3(c.x + out.x * 0.9, 0.0, c.y + out.y * 0.9))
		var cost := Vector2(w.x - z.x, w.z - z.z).length() - (30.0 if _door_room(dn) == want else 0.0)
		if cost < bd:
			bd = cost; best = w
	return best if best != Vector3.INF else door_world_pos()


## The room a door opens into: the room just inside it (any layout), else the HQ's named map.
func _door_room(dn: String) -> String:
	var d: Dictionary = doors[dn]
	var c: Vector2 = d.c
	var inn := c - Vector2(sin(deg_to_rad(float(d.yaw))), cos(deg_to_rad(float(d.yaw)))) * 0.6
	for rn: String in m.get("rooms", {}):
		var r: Array = m["rooms"][rn]
		if Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3])).has_point(inn):
			return rn
	return String(DOOR_ROOM.get(dn, ""))


func door_world_pos() -> Vector3:
	if doors.has("front"):
		var c: Vector2 = doors["front"].c
		return to_global(Vector3(c.x, 0.0, c.y + 0.9))
	return to_global(Vector3(0.0, 0.0, hz + 0.9))


func bash_door(dmg: float) -> void:
	if door_broken or doors["front"].open:
		return
	door_hp -= dmg
	if door_hp <= 0.0:
		door_broken = true
		doors["front"].open = true
		door_open = true
		_pose_door("front", true)


func resolve(x: float, z: float, r: float) -> Vector2:
	var l := to_local_xz(x, z)
	if absf(l.x) > hx + 3.0 or absf(l.y) > hz + 3.0:
		return Vector2(x, z)
	var moved := false
	var rects := _walls.duplicate()
	if boarding != null:
		rects.append_array(boarding.walk_blocks)
	for dn: String in doors:
		if not doors[dn].open: rects.append(doors[dn].rect)
	for w: Rect2 in rects:
		var cx := clampf(l.x, w.position.x, w.end.x)
		var cz := clampf(l.y, w.position.y, w.end.y)
		var dv := l - Vector2(cx, cz)
		var dl := dv.length()
		if dl < r:
			moved = true
			if dl > 0.0001:
				l = Vector2(cx, cz) + dv / dl * r
			else:
				var edges := [l.x - w.position.x, w.end.x - l.x, l.y - w.position.y, w.end.y - l.y]
				var sd: int = edges.find(edges.min())
				if sd == 0: l.x = w.position.x - r
				elif sd == 1: l.x = w.end.x + r
				elif sd == 2: l.y = w.position.y - r
				else: l.y = w.end.y + r
	if not moved:
		return Vector2(x, z)
	var wv := to_global(Vector3(l.x, 0.0, l.y))
	return Vector2(wv.x, wv.z)


## Floor inside; the door steps ramp the 0.35 m down to the snow over their last 0.9 m.
func floor_at(x: float, z: float, terrain_h: float) -> float:
	var l := to_local_xz(x, z)
	if absf(l.x) < hx and absf(l.y) < hz:
		if boarding != null:
			var deck := boarding.deck_height(l)
			if not is_nan(deck):
				return global_position.y + deck
		return floor_y
	for dn: String in doors:
		var d: Dictionary = doors[dn]
		var c: Vector2 = d.c
		var out := Vector2(sin(deg_to_rad(float(d.yaw))), cos(deg_to_rad(float(d.yaw))))
		var rel := l - c
		var along := rel.dot(out)
		var lat := absf(rel.dot(Vector2(out.y, -out.x)))
		if along >= 0.0 and along <= 1.8 and lat < float(d.w) * 0.5 + 0.7:
			if is_nan(terrain_h): return floor_y
			return lerpf(floor_y, maxf(terrain_h, floor_y - 0.4), clampf((along - 0.9) / 0.9, 0.0, 1.0))
	return NAN


func ceiling_at_world(eye: Vector3) -> float:
	var p := to_local(eye)
	if absf(p.x) > hx or absf(p.z) > hz: return INF
	var ceiling := float(m.get("ceiling_y", 3.1))
	if boarding != null:
		ceiling = minf(ceiling, boarding.ceiling_at(p))
	return global_position.y + ceiling


# ------------------------------------------------------------------ loot / actions / save
func build_stock(w: Node3D, saved: Dictionary = {}) -> void:
	world = w
	var sv: Dictionary = saved.get("stock", {})
	var entries: Array = m.get("loot", []).duplicate(true)
	for e: Dictionary in m.get("loot", []):
		if e.id in ["stores_a", "or_cabinet"]:
			var entry: Dictionary = e.duplicate(true)
			entry.id = "field_pack_cache" if e.id == "stores_a" else "countermeasure_cache"
			entry.name = "Field equipment reserve" if e.id == "stores_a" else "Sealed outbreak countermeasure kit"
			entry.pos[0] = float(entry.pos[0]) + .7
			entries.append(entry)
	stock_entries = entries
	for e: Dictionary in entries:
		var c := StorageChest.new()
		c.visual_enabled = false
		if e.id in ["field_pack_cache","countermeasure_cache"]: c.label = String(e.name)
		add_child(c)
		c.position = Vector3(float(e.pos[0]), float(e.pos[1]), float(e.pos[2]))
		stock[e.id] = c
		if sv.has(e.id): c.load_dict(sv[e.id])
		else:
			for pair: Array in LOOT.get(e.id, []): c.put(pair[0], pair[1], 1.0, 0.0)
		_stock_vis[e.id] = _stock_boxes(c.position, String(e.id))
		c.contents_changed.connect(_refresh_stock)
	restore_state(saved)
	_refresh_stock()


## The stock is physical: cartons, ammo tins and a ration box sit where you search, and go when it is empty
## (Clinic pattern; a desk that searches "empty" with full shelves would lie).
func _stock_boxes(at: Vector3, id: String) -> Node3D:
	var g := Node3D.new()
	g.name = "Stock_" + id
	add_child(g)
	if id in ["field_pack_cache", "countermeasure_cache"]:
		var mesh := MeshInstance3D.new()
		mesh.mesh = GroundItemArt.mesh_for("military_backpack" if id == "field_pack_cache" else "outbreak_treatment")
		mesh.position = at
		mesh.visibility_range_end = 40
		g.add_child(mesh)
		return g
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var n := 4 if id.begins_with("stores") else 2
	for i in n:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(rng.randf_range(0.22, 0.42), rng.randf_range(0.10, 0.26), rng.randf_range(0.18, 0.32))
		mi.mesh = bm
		var off := Vector3(rng.randf_range(-0.5, 0.5), 0.0, rng.randf_range(-0.12, 0.12))
		mi.position = at + off + Vector3(0, -0.12 + bm.size.y * 0.5, 0)
		mi.rotation.y = rng.randf_range(-0.4, 0.4)
		mi.material_override = Outpost.shared_material(["Olive", "White", "Olive", "Red"][i % 4] if not id.begins_with("strong") else "Olive")
		mi.visibility_range_end = 40.0
		g.add_child(mi)
	return g


func _refresh_stock() -> void:
	for k: String in _stock_vis:
		(_stock_vis[k] as Node3D).visible = stock.has(k) and not (stock[k] as StorageChest).is_empty()


func actions() -> Array:
	if world == null or world.opening == null:
		return []
	var op: LookoutOpening = world.opening
	var out: Array = []
	for dn: String in doors:
		var d: Dictionary = doors[dn]
		if bool(d.get("fixed", false)): continue
		var c: Vector2 = d.c
		var lab: String = String(d.get("label", "")) if String(d.get("label", "")) != "" else {"front": "the HQ doors", "rear": "the stores door", "side": "the office door"}.get(dn, "the door")
		out.append(op._action(to_global(Vector3(c.x, floor_y - position.y + 1.2, c.y)), ("Close " if d.open else "Open ") + lab, toggle_door.bind(dn)))
	for e: Dictionary in stock_entries:
		var c: StorageChest = stock.get(e.id)
		if c != null:
			out.append(op._action(to_global(Vector3(float(e.pos[0]), float(e.pos[1]), float(e.pos[2]))), String(e.name) + ("" if not c.is_empty() else " (empty)"), func() -> void: world.gear.open_chest(c), 0, 0.02))
	for e: Dictionary in m.get("reads", []):
		out.append(op._action(to_global(Vector3(float(e.pos[0]), float(e.pos[1]), float(e.pos[2]))), String(e.name), read.bind(String(e.id)), 0, 0.01))
	if boarding != null:
		out.append_array(boarding.actions(op))
	return out


func read(id: String) -> void:
	var title := "Camp Northwind • operations log" if id == "ops_log" else "Camp Northwind • wall map"
	var txt := ""
	if id == "boarding_brief":
		world.reading.open("Camp Northwind • boarding drill",
			"Start the timer at the top of the yellow ramp. Clear six hinged targets, then take the bridge's west hatch and stop the clock in the return aisle. The timer resets the targets at the start of every run. Use your own ammunition.\n\n01  Upper-deck entry\n02  Forward hatch\n03  Mess passage\n04  Berths\n05  Machinery space\n06  Bridge\n\nHandwritten beneath the roster: Night detail cancelled. Lend the work lamps to the ward. Keep one set here until the last crew leaves.",
			world.player, world.hud)
		return
	if id == "ward_chart":
		world.reading.open("Field hospital • ward chart", "BED 1  Pte. Mills — bite, L forearm. Fever 39.8. Restrained 0300.\nBED 2  Civ. (female, ~40) — bite, shoulder. Moved to decon.\nBED 3  — empty —\nBED 4  Cpl. Danny Ruiz — exposure only. Fit to return.\nBED 5  Civ. (child) — no bite found. Evacuated with the CO?\nBED 6  Pte. Hale — blank.\n\nOKAFOR: Fever then 6–10 h of nothing, then they get up. Do NOT let them sleep unrestrained. Keep the antibiotics for ordinary wounds. One sealed outbreak countermeasure remains in the operating-room reserve kit. Administer before death, including during fever. It cannot revive the dead.", world.player, world.hud)
		return
	if id == "triage_board":
		world.reading.open("Field hospital • triage board", "GREEN — walking wounded, cold injuries → mess tent\nYELLOW — bites under 2 h → this tent, bay A\nRED — fever → decon line ONLY\nBLACK — tag, bag, burn pit behind the motor pool\n\nChalked over it, in a different hand: WE RAN OUT OF BLACK TAGS", world.player, world.hud)
		return
	if id == "garage_board":
		world.reading.open("Camp Northwind • motor pool job board", "BAY 1 — 3/4 t pickup. Battery flat, plugs fouled. PARKED.\nBAY 2 — deuce engine out. Head gasket. Parts on the Tuesday flight (cancelled).\nDEUCE (hangar) — fuel pump done. Brakes NOT bled. Do not release.\nGRADER — left on the strip, hydraulics froze. Leave it.\n\nChalked under it: Ruiz — if you get the pickup going take the ridge road to the lookout. Don't stop for anyone on the road. ANYONE.", world.player, world.hud)
		return
	if id == "bar2_log":
		world.reading.open("Sgt. Kowalchuk's notebook", "Thu — Ruiz back from the motor pool, says the deuce won't start. Fuel's gelled. The CO is gone with the Beaver and the medical officer's list.\nFri — Hale has the fever. Okafor says six to ten hours. We tied him to his bunk with webbing.\nFri night — he got loose. Put him out the rec room door with the pool cue and stacked the mattresses on it. Nobody sleeps on that end.\nSat — heard the tower stairs ringing all night. They climb, slow, but they climb. Don't go up there thinking it's safe.\nSun — going for the lookout on the ridge. Long-range set. If anyone reads this: the stove draws fine, the damper's fixed.", world.player, world.hud)
		return
	if id == "mess_notice":
		world.reading.open("Camp Northwind • mess notice board", "MESS — NOTICE\nHot meals 0600 / 1200 / 1800 until further notice.\nGREEN tags (cold injuries) bunk in here. Keep the heater fed. Keep the doors SHUT.\nRation the tins. The resupply flight is not coming.\n— Sgt. Pryce, cook\n\nPinned under it, a duty roster. Names crossed off one by one. At the bottom, in pencil:\nRuiz went out the kitchen door for the motor pool. We barred the front behind him.\nIf you can read this, the front isn't barred any more.", world.player, world.hud)
		return
	if id == "bunk_letter":
		title = "A letter tucked under a pillow"
		txt = "Mum —\n\nThey have us flying people out of the town tomorrow. Nobody will say what it is. Okafor says it's a fever that makes them violent and that we are to keep them in the white tents and not let them bite. I am fine. It is cold and the stove in our hut smokes but Danny fixed the damper.\n\nIf the post stops, don't worry. The radar boys say the lookout up on the ridge has a long-range set. If the lines go down I'll get word out that way.\n\nYour loving son,\nPte. R. Hale"
		world.reading.open(title, txt, world.player, world.hud)
		return
	if id == "work_order":
		title = "Camp Northwind • hangar work order"
		txt = "W/O 117 — DEUCE (2.5 t), cargo. Fuel pump replaced. Do NOT release: brakes bleed incomplete.\n\nW/O 118 — Grader: plough the strip and reset the berms before Tues flights.\n\nW/O 119 — Beaver C-GNWD: pre-heat from 0400, full tanks. CO's orders, no passengers.\n\nScrawled across the bottom: Tarp the deuce. Keys in the ops room duty desk. We are not driving anywhere."
		world.reading.open(title, txt, world.player, world.hud)
		return
	if id == "ops_log":
		txt = "MON 0600 / Strip ploughed, berms reset. Fuel farm dip 61%. Generator 2 serviced. Radar 'Ridge' up, link to district good.\n\n" + \
			"TUE 1400 / District orders: receive civilian evacuees by air from the town. Medical to stand up the field hospital. No landings after dark.\n\n" + \
			"WED 0300 / Two flights in. Fever cases with bites. Isolated in the decon line. Medic Okafor asks for restraints.\n\n" + \
			"WED 2200 / Decon line lost. Gate closed. The convoy did not make it out — ambulance at the gate, crew walked back in.\n\n" + \
			"THU 0500 / District not answering. The bush plane left at first light with the CO. Came down at the end of our own strip.\n\n" + \
			"THU — / Radar on battery. Light left on for anyone still out there. If you read this: the lookout on the north ridge may still have a radio."
	else:
		txt = "A survey sheet of the valley, pencilled over. Camp Northwind circled, the strip and the tracks inked in. A red line runs from the camp to LOOKOUT 07 on the north ridge; the town of North Ridge is ringed twice. Under it, in grease pencil: EVAC ROUTE? NO REPLY SINCE THU."
	world.reading.open(title, txt, world.player, world.hud)


func state_dict() -> Dictionary:
	var sd := {}
	for k: String in stock: sd[k] = (stock[k] as StorageChest).to_dict()
	var dd := {}
	for dn: String in doors: dd[dn] = doors[dn].open
	return {"stock": sd, "doors": dd, "broken": door_broken, "hp": door_hp, "windows": openings.map(func(o: Opening) -> Dictionary: return o.to_dict()), "fire": stove.fire.to_dict() if stove != null else {}}


func restore_state(d: Dictionary) -> void:
	var dd: Dictionary = d.get("doors", {})
	for dn: String in doors:
		if bool(doors[dn].get("fixed", false)): continue
		doors[dn].open = bool(dd.get(dn, false))
		_pose_door(dn)
	door_broken = bool(d.get("broken", false))
	door_hp = float(d.get("hp", 120.0))
	door_open = doors["front"].open if doors.has("front") else true   # the hangar's gap is always open
	if stove != null and d.has("fire") and not (d["fire"] as Dictionary).is_empty(): stove.fire.restore(d["fire"])
	var wl: Array = d.get("windows", [])
	for i in mini(openings.size(), wl.size()): openings[i].from_dict(wl[i])
