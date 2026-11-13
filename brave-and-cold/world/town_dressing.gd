class_name TownDressing
extends Node3D
## P6 (R3): what an abandoned Gaspesie road town is full of and ours had none of. Power poles with sagging lines
## along the road through North Ridge, snowed-in wrecks on the shoulder and at the store, the store's heating-oil
## tank, mailboxes and split-rail fence by the hamlet road. All inside the road's tree-free corridor (12 m half
## width), so no tree, cabin or saved felled-tree key moves. Solid props block walkers; deterministic (own RNG).
const BANK := "res://assets/town_props/"
const POLE_STEP := 18       # road points (~2.5 m each): ~45 m between poles
const POLE_OFF := 7.5
var _rng := RandomNumberGenerator.new()
var props: Array[Dictionary] = []   # {kind, pos, yaw} for tests / loot
## Zomboid-style searchable spots on the wrecks: [StorageChest, label, local point]. Contents seeded once, saved.
var stashes: Array = []
const LOOT := {
	"glovebox": [["matches", 1, 3], ["flare", 1, 1], ["flashlight", 1, 1], ["cell_batteries", 1, 2], ["rag", 1, 2], ["screwdriver", 1, 1]],
	"bed": [["duct_tape", 1, 1], ["nails", 4, 12], ["plank", 1, 2], ["empty_bottle", 1, 2], ["lamp_oil", 1, 1], ["rag", 1, 3]],
	"trunk": [["beans", 1, 2], ["clean_water", 1, 1], ["empty_bottle", 1, 2], ["bandage", 1, 2], ["flare", 1, 1], ["matches", 1, 2]],
}
const SEARCH_SPOTS := {
	"wreck_pickup": [["glovebox", "Search glovebox", Vector3(0.8, 1.0, 0.0)], ["bed", "Search truck bed", Vector3(-1.6, 1.0, 0.0)]],
	"wreck_sedan": [["glovebox", "Search glovebox", Vector3(0.6, 0.9, 0.0)], ["trunk", "Search trunk", Vector3(-1.9, 0.85, 0.0)]],
}
var _saved: Dictionary = {}

func build(w: Node, saved: Dictionary = {}, seed_value := 9177) -> void:
	_rng.seed = seed_value
	_saved = saved
	var road = w.road
	if road == null or road.points.size() < 60: return
	var pts: Array[Vector2] = road.points
	var store_i := -1; var hamlet_i := -1
	if not w.store_plan.is_empty(): store_i = _nearest(pts, Vector2(float(w.store_plan.x), float(w.store_plan.z)))
	if not w.hamlet_plan.is_empty(): hamlet_i = _nearest(pts, Vector2(float(w.hamlet_plan[0].x), float(w.hamlet_plan[0].z)))
	# power line: from 200 m before the hamlet to 200 m past the store (a rural three-phase line on one side)
	var lo := maxi(2, mini(store_i if store_i >= 0 else 9999, hamlet_i if hamlet_i >= 0 else 9999) - 80)
	var hi := mini(pts.size() - 3, maxi(store_i, hamlet_i) + 80)
	var tops: Array[Vector3] = []
	var i := lo
	while i <= hi and lo < hi:
		var p := pts[i]; var d := (pts[i + 1] - pts[i - 1]).normalized(); var nrm := Vector2(-d.y, d.x)
		var q := p + nrm * POLE_OFF
		var y := _h(w, q)
		var yaw := atan2(d.x, d.y)
		var lean := Basis(Vector3(d.x, 0, d.y), deg_to_rad(_rng.randf_range(-2.5, 2.5)))
		_place(w, "power_pole", Vector3(q.x, y - 0.4, q.y), yaw + PI * 0.5, lean, 0.16)
		tops.append(Vector3(q.x, y - 0.4 + 10.58, q.y))
		i += POLE_STEP
	_lines(tops)
	# wrecks: one nosed into the store lot, one abandoned on the shoulder between hamlet and store
	if store_i >= 0:
		var sp := Vector2(float(w.store_plan.x), float(w.store_plan.z))
		var to_road := (pts[store_i] - sp).normalized()
		var q := sp + to_road * 3.0 + Vector2(-to_road.y, to_road.x) * 10.5   # beside the store (in front it blocked the door and the approach)
		_place(w, "wreck_pickup", Vector3(q.x, _h(w, q) - 0.15, q.y), atan2(to_road.x, to_road.y) + 0.18, Basis(), 0.0, Vector3(5.3, 1.9, 1.9))
		var tq := sp - Vector2(-to_road.y, to_road.x) * 7.0
		_place(w, "oil_tank", Vector3(tq.x, _h(w, tq), tq.y), atan2(to_road.x, to_road.y), Basis(), 0.0, Vector3(1.8, 1.6, 1.3))
	if store_i >= 0 and hamlet_i >= 0:
		var k := (store_i + hamlet_i) / 2
		var d2 := (pts[k + 1] - pts[k - 1]).normalized(); var n2 := Vector2(-d2.y, d2.x)
		var q2 := pts[k] - n2 * 4.2
		var tilt := Basis(Vector3(d2.x, 0, d2.y), deg_to_rad(6.0))   # slid into the ditch
		_place(w, "wreck_sedan", Vector3(q2.x, _h(w, q2) - 0.25, q2.y), atan2(d2.x, d2.y) + PI * 0.5 + 0.12, tilt, 0.0, Vector3(4.6, 1.6, 1.85))
	# hamlet road: mailboxes and a run of split-rail fence on the far side
	if hamlet_i >= 0:
		for m in 3:
			var k3 := hamlet_i - 6 + m * 5
			var d3 := (pts[k3 + 1] - pts[k3 - 1]).normalized(); var n3 := Vector2(-d3.y, d3.x)
			var q3 := pts[k3] + n3 * 4.6
			_place(w, "mailbox", Vector3(q3.x, _h(w, q3) - 0.1, q3.y), atan2(d3.x, d3.y) + PI * 0.5, Basis(), 0.0)
		for f in 5:
			var k4 := hamlet_i - 10 + f * 3
			var d4 := (pts[k4 + 1] - pts[k4 - 1]).normalized(); var n4 := Vector2(-d4.y, d4.x)
			var q4 := pts[k4] - n4 * 9.5
			_place(w, "fence_rail", Vector3(q4.x, _h(w, q4) - 0.05, q4.y), atan2(d4.x, d4.y) + PI * 0.5, Basis(), 0.0)

static func _nearest(pts: Array[Vector2], p: Vector2) -> int:
	var best := 0; var bd := 1e20
	for k in range(1, pts.size() - 1):
		var dd := pts[k].distance_squared_to(p)
		if dd < bd: bd = dd; best = k
	return best

static func _h(w: Node, q: Vector2) -> float:
	var h: float = w.terrain.data.get_height(Vector3(q.x, 0, q.y))
	return 0.0 if is_nan(h) else h

## W19i: the wrecks come from the vehicle kit (baked paint / rust / grime, glass, snow), not the vertex-colour props.
const KIT := {"wreck_pickup": "pickup", "wreck_sedan": "sedan"}

func _place(w: Node, kind: String, pos: Vector3, yaw: float, extra := Basis(), pole_r := 0.0, box := Vector3.ZERO) -> void:
	var inst: Node3D = VehicleKit.instance(KIT[kind]) if KIT.has(kind) else null
	if inst == null:
		var scene := load(BANK + kind + ".glb") as PackedScene
		if scene == null: return
		inst = scene.instantiate()
		for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
			var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; m.roughness = 0.95
			mi.material_override = m
	var root := Node3D.new(); root.name = kind
	add_child(root)
	root.global_transform = Transform3D(extra * Basis(Vector3.UP, yaw), pos)
	root.add_child(inst)
	if pole_r > 0.0 or box != Vector3.ZERO:
		var body := StaticBody3D.new(); root.add_child(body)
		var cs := CollisionShape3D.new(); body.add_child(cs)
		if pole_r > 0.0:
			var c := CylinderShape3D.new(); c.radius = pole_r; c.height = 11.0; cs.shape = c; cs.position.y = 5.5
		else:
			var b := BoxShape3D.new(); b.size = box; cs.shape = b; cs.position.y = box.y * 0.5
	props.append({"kind": kind, "pos": pos, "yaw": yaw})
	for spot: Array in SEARCH_SPOTS.get(kind, []):
		var c := StorageChest.new(); c.visual_enabled = false; c.listed = false
		c.label = String(spot[1]).trim_prefix("Search ").to_upper()
		add_child(c); c.global_position = root.global_transform * (spot[2] as Vector3)
		var key := "%s_%d_%s" % [kind, stashes.size(), spot[0]]
		var sv: Dictionary = _saved.get("stash", {})
		if sv.has(key): c.load_dict(sv[key])
		else: _fill(c, String(spot[0]))
		stashes.append([c, String(spot[1]), key])

## Three sagging conductors between consecutive pole tops (parabolic sag ~1.1 m over 45 m), as thin crossed ribbons
## (2.5 cm): 1-px lines shimmered and vanished past 30 m.
func _lines(tops: Array[Vector3]) -> void:
	if tops.size() < 2: return
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wid := 0.025
	for k in tops.size() - 1:
		var a := tops[k]; var b := tops[k + 1]
		var side := (b - a).cross(Vector3.UP).normalized()
		for off in [-1.05, 0.0, 1.05]:
			var prev: Vector3 = a + side * float(off)
			for s2 in range(1, 13):
				var t := float(s2) / 12.0
				var p: Vector3 = a.lerp(b, t) + side * float(off) + Vector3.DOWN * (4.0 * t * (1.0 - t) * 1.1)
				for e: Vector3 in [Vector3.UP * wid, side * wid]:
					st.add_vertex(prev - e); st.add_vertex(prev + e); st.add_vertex(p + e)
					st.add_vertex(prev - e); st.add_vertex(p + e); st.add_vertex(p - e)
				prev = p
	var mi := MeshInstance3D.new(); mi.mesh = st.commit(); mi.name = "PowerLines"
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.07, 0.07, 0.075); m.roughness = 0.6
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Two or three draws from the spot's table (own RNG: the world's roots and saved keys never move).
func _fill(c: StorageChest, table: String) -> void:
	var t: Array = LOOT[table]
	for k in _rng.randi_range(2, 3):
		var e: Array = t[_rng.randi_range(0, t.size() - 1)]
		c.put(String(e[0]), _rng.randi_range(int(e[1]), int(e[2])), _rng.randf_range(0.45, 0.9), 0.0)

func to_dict() -> Dictionary:
	var st := {}
	for s: Array in stashes: st[s[2]] = (s[0] as StorageChest).to_dict()
	return {"stash": st}

## Interaction candidates (GameWorld._cands): aim at a wreck's door / bed / trunk within 2 m.
func cands(w: Node, out: Array) -> void:
	for s: Array in stashes:
		var c: StorageChest = s[0]
		if not w._aim_ok(c.global_position, 2.2, 0.9): continue
		var label: String = s[1] + (" (empty)" if c.is_empty() else "")
		out.append({"m": w._lm, "d": c.global_position.distance_to(w.player.position), "text": label, "act": func() -> void: w.gear.open_chest(c)})
