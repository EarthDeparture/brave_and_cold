class_name LookoutGarden
extends Node3D
## W25 S17 (Troy: a small greenhouse just outside the lookout compound, down the path a little - a tutorial corner
## so the player learns food can be grown). The standard winter Greenhouse (stove, two raised beds, melt barrel,
## compost bin, lantern), set beside the access path ~40 m below the gate, with:
##  * a garden cabinet inside the door: seed packets, seed potatoes, compost, water, matches, kindling, lamp oil;
##  * a growing card pinned by the door: the whole loop in eight short lines (no wall of text);
##  * one radish plot already sprouted and watered on a new game, so the beds show what growing looks like.
## The Greenhouse itself is in GameWorld.greenhouses (heat, growth, save) like the hamlet one; this node owns only
## the cabinet, the card and its own save key.
const STAND_BACK_M := [38.0, 44.0, 32.0, 50.0, 26.0, 56.0]   # along the path from the compound end
const SIDE_M := [7.5, 9.0, 10.5]
const CABINET_P := Vector3(1.08, 0.0, 2.52)    # greenhouse-local: outside, against the front wall right of the door (inside, the beds, barrel and bin fill the floor)
const CARD_P := Vector3(-0.62, 1.45, 2.12)      # greenhouse-local, on the inside of the front wall left of the door
const STOCK := [["radish_seeds", 3], ["carrot_seeds", 2], ["kale_seeds", 2], ["potato", 2], ["compost", 2],
	["clean_water", 2], ["empty_bottle", 1], ["matches", 3], ["wood", 3], ["lamp_oil", 1]]
const CARD := "GROWING HERE - Mara's card\n\n1. Light the box stove. Plants only grow above freezing; keep it fed on cold nights.\n2. Work compost into a bed before sowing: it grows faster and yields more.\n3. Sow from a seed packet or a seed potato (look at an empty plot).\n4. Water each plot: a 0.5 L bottle, or melt snow in the barrel by the door.\n5. Light matters: the panels let the day in; the lantern carries a short winter day.\n6. Radishes are quickest. Potatoes and kale feed you; carrots and beets keep.\n7. Harvest when ripe. Rotten food goes in the compost bin - three loads, kept warm.\n8. Let a radish bolt and it sets seed: the one seed you can save.\n\nThe radish bed on the left is already up. Keep it watered and warm."
var world: Node
var greenhouse: Greenhouse
var cabinet: StorageChest
var card: MeshInstance3D

## Where it goes: beside the lookout access path, on flat enough ground off the path, door turned to the path.
## {} when no spot fits (the greenhouse setup also refuses slopes over 0.9 m across its footprint).
static func plan(site_path: Array, terrain: Terrain3D, water: Image, near_road: Callable) -> Dictionary:
	if site_path.size() < 3 or terrain == null: return {}
	var pts: Array[Vector2] = []
	for row: Array in site_path: pts.append(Vector2(float(row[0]), float(row[2])))
	# distance back from the compound end
	var back: Array[float] = [0.0]
	for i in range(pts.size() - 2, -1, -1): back.push_front(back[0] + pts[i].distance_to(pts[i + 1]))
	for s: float in STAND_BACK_M:
		var i := 0
		while i < pts.size() - 1 and back[i + 1] > s: i += 1
		if i >= pts.size() - 1: continue
		var seg := pts[i + 1] - pts[i]
		var t := clampf((back[i] - s) / maxf(seg.length(), 0.01), 0.0, 1.0)
		var p := pts[i].lerp(pts[i + 1], t)
		var d := seg.normalized(); var n := Vector2(-d.y, d.x)
		for side: float in [1.0, -1.0]:
			for off: float in SIDE_M:
				var q := p + n * side * off
				if _path_dist(pts, q) < off - 0.5: continue   # the path bends back toward it
				if near_road.is_valid() and bool(near_road.call(q.x, q.y)): continue
				if water != null:
					var wx := int(q.x) + 1024; var wz := int(q.y) + 1024
					if wx < 0 or wz < 0 or wx >= water.get_width() or wz >= water.get_height() or water.get_pixel(wx, wz).r > 0.5: continue
				var hmin := INF; var hmax := -INF
				for ox: float in [-3.0, 0.0, 3.0]:
					for oz: float in [-3.0, 0.0, 3.0]:
						var h: float = terrain.data.get_height(Vector3(q.x + ox, 0, q.y + oz))
						if is_nan(h): hmin = -INF; break
						hmin = minf(hmin, h); hmax = maxf(hmax, h)
				if not is_finite(hmin) or hmax - hmin > 0.85: continue
				return {"x": q.x, "z": q.y, "yaw": rad_to_deg(atan2(p.x - q.x, p.y - q.y)), "path": [p.x, p.y]}
	return {}

static func _path_dist(pts: Array[Vector2], q: Vector2) -> float:
	var best := INF
	for i in pts.size() - 1:
		var a := pts[i]; var b := pts[i + 1]; var ab := b - a
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		best = minf(best, q.distance_to(a + ab * t))
	return best

## Trees / brush kept off the footprint (forest clear_zone, after its RNG: the rest of the forest is unchanged).
static func clears(p: Dictionary, x: float, z: float) -> bool:
	return not p.is_empty() and absf(x - float(p.x)) < 5.5 and absf(z - float(p.z)) < 5.5

func build(w: Node, gh: Greenhouse, saved: Dictionary) -> void:
	world = w; greenhouse = gh; name = "LookoutGarden"
	gh.add_child(self)
	cabinet = StorageChest.new(); cabinet.label = "Garden cabinet"; cabinet.listed = false; cabinet.visual_enabled = false
	add_child(cabinet); cabinet.position = CABINET_P
	_build_cabinet_model()
	if saved.has("cabinet"): cabinet.load_dict(saved.cabinet)
	else:
		for pair: Array in STOCK: cabinet.put(String(pair[0]), int(pair[1]), 1, 0)
	card = MeshInstance3D.new(); var qm := QuadMesh.new(); qm.size = Vector2(0.21, 0.28); card.mesh = qm
	var cm := StandardMaterial3D.new(); cm.albedo_color = Color(0.86, 0.82, 0.70); cm.roughness = 0.95; card.material_override = cm
	add_child(card); card.position = CARD_P + Vector3(0, Greenhouse.FT, 0); card.rotation.y = PI   # faces into the room
	if saved.is_empty():
		_seed_demo_plot()

## A new game: the left-bed plot nearest the door sown with radish, watered, already a seedling.
const DEMO_PLOT := 3
func _seed_demo_plot() -> void:
	var tmp := Inventory.new(); tmp.add("radish_seeds", 1)
	var p: Dictionary = greenhouse.plots[DEMO_PLOT]
	Farming.plant(p, "radish", tmp)
	p.water = 1.0; p.growth = 0.6
	greenhouse._refresh_plant(DEMO_PLOT)

## A plain painted-plank cupboard (the store chest model wears an outdoor snow cap): carcass, two doors, knobs.
func _build_cabinet_model() -> void:
	var wood := StandardMaterial3D.new(); wood.albedo_color = Color(0.36, 0.30, 0.24); wood.roughness = 0.9
	wood.albedo_texture = Cabin._grain_tex(); wood.uv1_triplanar = true; wood.uv1_scale = Vector3(1.6, 0.4, 1.6)
	var dark := StandardMaterial3D.new(); dark.albedo_color = Color(0.10, 0.08, 0.06); dark.roughness = 0.8
	var body := Node3D.new(); body.name = "GardenCabinet"; cabinet.add_child(body)
	for b: Array in [[Vector3(0.62, 0.92, 0.40), Vector3(0, 0.46, 0), wood], [Vector3(0.66, 0.03, 0.44), Vector3(0, 0.935, 0), wood],
			[Vector3(0.008, 0.80, 0.01), Vector3(0, 0.47, 0.205), dark], [Vector3(0.56, 0.008, 0.01), Vector3(0, 0.86, 0.205), dark],
			[Vector3(0.03, 0.03, 0.03), Vector3(-0.05, 0.55, 0.215), dark], [Vector3(0.03, 0.03, 0.03), Vector3(0.05, 0.55, 0.215), dark]]:
		var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = b[0]; mi.mesh = bm
		mi.material_override = b[2]; mi.position = b[1]; body.add_child(mi)

func actions(inv: Inventory) -> Array:
	var out: Array = []
	out.append({"pos": cabinet.center_world(), "r": 2.4, "tol": 0.6, "text": "Open garden cabinet (%d stacks)" % cabinet.stack_count(), "act": func() -> void:
		world.gear.open_chest(cabinet)})
	out.append({"pos": card.global_position, "r": 2.2, "tol": 0.5, "text": "Read the growing card", "solo": true, "act": func() -> void:
		world.audio.play_at("paper_turn", card.global_position, -12, 1, 2, 8)
		world.reading.open("Growing here", CARD, world.player, world.hud)})
	return out

func to_dict() -> Dictionary: return {"cabinet": cabinet.to_dict()}
func restore(d: Dictionary) -> void:
	if d.has("cabinet"): cabinet.load_dict(d.cabinet)
