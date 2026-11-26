class_name FuelPoints
extends Node3D
## W20e (V2): where gasoline comes from, and Mara's crew sled (V3). Plan: claude/w20-snowmobile-fuel-plan-2026-11-18.md.
## Fuel moves in 5 L cans (gas_can / gas_can_empty items). Sources, scarce early -> strategic late:
##  * wrecks: siphon with a hose (town pickup 10 L, shoulder sedan 5 L), quiet but slow;
##  * Rowan's 200 L gas drum beside the store's heating-oil tank, hand pump (120 L left);
##  * Northwind's fuel farm: three horizontal tanks - avgas (works in the sled), diesel and Jet A-1 (they do not).
## Every source is finite and saved. Mara's crew sled waits at the logging junction: hers until June's 17:10 call
## ("moving the crew out to the western junction" - they went on foot), then anyone's.
const CAN_L := 5.0
const CREW_FREE_H := 17.17          # day-1 story time the crew leaves the sled
var world: Node3D
var points: Array = []              # {id, pos, kind ("gas"/"avgas"/"diesel"/"jet"), litres, mode ("siphon"/"pump"/"valve"), label}
var crew_sled: Snowmobile
var _drum: Node3D

func build(w: Node3D, saved: Dictionary) -> void:
	world = w; name = "FuelPoints"
	var left: Dictionary = saved.get("litres", {})
	if w.town != null:
		var n := 0
		for pr: Dictionary in w.town.props:
			if String(pr.kind) in ["wreck_pickup", "wreck_sedan"]:
				var yaw: float = pr.yaw
				var back := Vector3(sin(yaw), 0, cos(yaw))   # filler neck at the rear quarter
				var p: Vector3 = pr.pos + back * -1.2 + Vector3(cos(yaw), 0, -sin(yaw)) * 0.95 + Vector3.UP * 0.8
				_add("wreck%d" % n, p, "gas", 10.0 if pr.kind == "wreck_pickup" else 5.0, "siphon", "the %s's tank" % ("pickup" if pr.kind == "wreck_pickup" else "sedan"), left)
				n += 1
			elif String(pr.kind) == "oil_tank":
				var yaw2: float = pr.yaw
				var side := Vector3(cos(yaw2), 0, -sin(yaw2))
				var dp: Vector3 = pr.pos + side * 1.9
				_build_drum(dp, yaw2)
				_add("store_drum", dp + Vector3.UP * 1.0, "gas", 120.0, "pump", "Rowan's gas drum", left)
	if w.outpost != null and w.outpost.pad_level.has("fuel"):
		var y: float = (w.outpost.pad_level["fuel"] as Vector4).x
		var kinds := [["avgas", "AVGAS 100LL tank", 1500.0], ["diesel", "DIESEL tank", 2500.0], ["jet", "JET A-1 tank", 2000.0]]
		for i in 3:
			var c: Vector2 = w.outpost.world_xz(337.0 + 6.0 * i, 69.0)
			_add("farm%d" % i, Vector3(c.x, y + 1.0, c.y), String(kinds[i][0]), float(kinds[i][2]), "valve", String(kinds[i][1]), left)

func _add(id: String, pos: Vector3, kind: String, litres: float, mode: String, label: String, left: Dictionary) -> void:
	points.append({"id": id, "pos": pos, "kind": kind, "litres": float(left.get(id, litres)), "mode": mode, "label": label})

## A 200 L drum on a pallet with a rotary hand pump - one merged vertex-coloured mesh (one draw, one shadow draw:
## the cabin-window perf budget sees the store).
func _build_drum(p: Vector3, yaw: float) -> void:
	_drum = Node3D.new(); _drum.name = "GasDrum"; add_child(_drum); _drum.global_position = world._ground(p.x, p.z); _drum.rotation.y = yaw
	var red := Color(0.36, 0.08, 0.06); var steel := Color(0.25, 0.25, 0.26); var wood := Color(0.30, 0.24, 0.17)
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var parts: Array = []
	var pb := BoxMesh.new(); pb.size = Vector3(1.1, 0.14, 1.1); parts.append([pb, Transform3D(Basis(), Vector3(0, 0.07, 0)), wood])
	var dc := CylinderMesh.new(); dc.top_radius = 0.29; dc.bottom_radius = 0.29; dc.height = 0.88; dc.radial_segments = 20
	parts.append([dc, Transform3D(Basis(), Vector3(0, 0.58, 0)), red])
	for h in [0.30, 0.62]:
		var rc := TorusMesh.new(); rc.inner_radius = 0.285; rc.outer_radius = 0.305; rc.rings = 16; rc.ring_segments = 6
		parts.append([rc, Transform3D(Basis(), Vector3(0, 0.14 + h, 0)), red])
	var pc := CylinderMesh.new(); pc.top_radius = 0.03; pc.bottom_radius = 0.03; pc.height = 0.5; pc.radial_segments = 8
	parts.append([pc, Transform3D(Basis(), Vector3(0.12, 1.27, 0)), steel])
	var hb := BoxMesh.new(); hb.size = Vector3(0.12, 0.10, 0.10); parts.append([hb, Transform3D(Basis(), Vector3(0.12, 1.52, 0)), steel])
	var cb := BoxMesh.new(); cb.size = Vector3(0.02, 0.02, 0.22); parts.append([cb, Transform3D(Basis(), Vector3(0.12, 1.52, 0.13)), steel])
	var sc := CylinderMesh.new(); sc.top_radius = 0.012; sc.bottom_radius = 0.012; sc.height = 0.25; sc.radial_segments = 6
	parts.append([sc, Transform3D(Basis(Vector3.BACK, -1.0), Vector3(0.24, 1.42, 0)), steel])
	for part: Array in parts:
		var a: Array = (part[0] as PrimitiveMesh).get_mesh_arrays()
		var xf: Transform3D = part[1]; var col: Color = part[2]
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]; var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for k in idx:
			st.set_color(col); st.set_normal((xf.basis * ns[k]).normalized()); st.add_vertex(xf * vs[k])
	var mi := MeshInstance3D.new(); mi.mesh = st.commit(); _drum.add_child(mi); mi.visibility_range_end = 160.0
	var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; m.roughness = 0.7; m.metallic = 0.3; mi.material_override = m
	var body := StaticBody3D.new(); _drum.add_child(body); var cs := CollisionShape3D.new(); var cyl := CylinderShape3D.new()
	cyl.radius = 0.32; cyl.height = 1.0; cs.shape = cyl; cs.position.y = 0.6; body.add_child(cs)
	if world.forest != null: world.forest.add_obstacle(_drum.global_position.x, _drum.global_position.z, 0.4)

## Mara's crew sled at the logging junction (where the lookout's track meets the road). New games only; saved after.
func spawn_crew_sled() -> void:
	if world.road == null or world.road.points.is_empty() or world.fire_lookout == null: return
	var t := Vector2(world.fire_lookout.global_position.x, world.fire_lookout.global_position.z)
	# W25 S7: the junction is where the lookout track leaves the road (its first point), not the road point nearest the
	# tower - the switchback climb now passes closer to the tower as the crow flies, on the wrong side of the ridge
	var lp: Variant = world.fire_lookout.site.get("path", {}).get("points_world_xyz", []) if world.fire_lookout.get("site") is Dictionary else []
	if lp is Array and not (lp as Array).is_empty():
		var p0: Array = (lp as Array)[0]; t = Vector2(float(p0[0]), float(p0[2]))
	var best := 0; var bd := INF
	for i in range(2, world.road.points.size() - 2):
		var dd: float = (world.road.points[i] as Vector2).distance_squared_to(t)
		if dd < bd: bd = dd; best = i
	var a: Vector2 = world.road.points[best - 1]; var b: Vector2 = world.road.points[best + 1]
	var dir := (b - a).normalized(); var off := Vector2(-dir.y, dir.x)
	var tower := Vector2(world.fire_lookout.global_position.x, world.fire_lookout.global_position.z)
	var side_to: Vector2 = t if t.distance_to(world.road.points[best]) > 3.0 else tower
	if off.dot(side_to - world.road.points[best]) < 0.0: off = -off   # the pull-off is on the track's side
	var p: Vector2 = world.road.points[best] + off * 7.0
	crew_sled = world.spawn_snowmobile(p.x, p.y, atan2(-dir.x, -dir.y), 3.0)
	crew_sled.condition = 82.0
	crew_sled.owner_note = "mara"
	crew_sled.locked_until_s = world.opening_state.calendar_s(1, CREW_FREE_H) if world.opening_state != null else 0.0
	crew_sled.cargo = {"gas_can_empty": 1, "siphon_hose": 1}

# ------------------------------------------------------------------ actions
func actions() -> Array:
	var out: Array = []
	var pp: Vector3 = world.player.position
	for pt: Dictionary in points:
		var pos: Vector3 = pt.pos
		if pos.distance_squared_to(pp) > 16.0: continue
		out.append(_action(pt))
	return out

func _action(pt: Dictionary) -> Dictionary:
	var pos: Vector3 = pt.pos
	var inv = world.inv
	var verb: String = {"siphon": "Siphon fuel from ", "pump": "Pump a can from ", "valve": "Fill a can at the "}[String(pt.mode)] + String(pt.label)
	var text: String = verb + " • %.0f L left" % float(pt.litres)
	var why := ""
	if String(pt.kind) == "diesel": why = "Diesel. The sled runs on gasoline."
	elif String(pt.kind) == "jet": why = "Jet A-1: kerosene for turbines. It would kill a two-stroke."
	elif float(pt.litres) < 0.5: why = "Empty."
	elif inv.count("gas_can_empty") < 1: why = "You need an empty fuel can."
	elif String(pt.mode) == "siphon" and inv.count("siphon_hose") < 1: why = "You need a siphon hose."
	if why != "":
		return {"pos": pos, "r": 2.2, "tol": 0.8, "text": String(pt.label).capitalize() + " • " + why, "act": func() -> void: world._say(why)}
	var hold: float = {"siphon": 6.0, "pump": 5.0, "valve": 4.0}[String(pt.mode)]
	var noise: float = {"siphon": 4.0, "pump": 14.0, "valve": 10.0}[String(pt.mode)]
	return {"pos": pos, "r": 2.2, "tol": 0.8, "text": text, "hold": hold, "noise": noise, "kcal": 3.0,
		"act": func() -> void: _fill(pt)}

func _fill(pt: Dictionary) -> void:
	var inv = world.inv
	if inv.count("gas_can_empty") < 1 or float(pt.litres) < 0.5: return
	var got := minf(CAN_L, float(pt.litres))
	pt.litres = float(pt.litres) - got
	inv.remove("gas_can_empty"); inv.add("gas_can")
	world._say("Filled a can (%.0f L). %s" % [got, "The tank is dry now." if float(pt.litres) < 0.5 else "%.0f L left in it." % float(pt.litres)])

func to_dict() -> Dictionary:
	var l := {}
	for pt: Dictionary in points: l[pt.id] = pt.litres
	return {"litres": l}
