extends SceneTree
## Catalogue/state/placement regressions. Blank world uses the production drop path.
var checks := 0
var failures := 0

class FlatPlayer extends Player:
	func ground_at(_x: float, _z: float) -> float: return 0.0

class DropWorld extends "res://world/game_world.gd":
	var messages: Array[String] = []
	var deny_drop := false
	var real_walls := false
	func _ready() -> void: pass
	func _process(_dt: float) -> void: pass
	func _say(message: String) -> void: messages.append(message)
	func _item_drop_clear(feet: Vector3, target: Vector3, radius: float) -> bool:
		return super._item_drop_clear(feet, target, radius) if real_walls else not deny_drop

func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print(("PASS " if ok else "FAIL ") + label)

func run() -> void:
	var holder := Node3D.new(); root.add_child(holder)
	check(GroundItemArt.catalogue().size() == Inventory.ITEMS.size(), "every inventory ID has a ground presentation record")
	for id: String in Inventory.ITEMS:
		var pickup := ItemPickup.spawn(holder, id, 1, Vector3.ZERO, .45, 123)
		check(pickup.get_child_count() > 0 and pickup.n == 1 and pickup.cond == .45 and pickup.age_s == 123, "ground visual and state: " + id)
		check(pickup.find_children("*", "CollisionShape3D", true, false).is_empty(), "no solid walking obstacle: " + id)
		if not Inventory.is_firearm(pickup.id) and not id in ["wood", "plank", "stick"]:
			var mesh := GroundItemArt.mesh_for(id)
			check(mesh != null and mesh.get_surface_count() == 1 and mesh.get_aabb().position.y >= -.002, "single surface with ground contact: " + id)
		pickup.free()
	for id:String in ["military_parka","military_trousers"]:
		var garment:=GroundItemArt.mesh_for(id)
		var arrays:=garment.surface_get_arrays(0)
		var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
		var mask:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV2]
		var low:=INF;var high:=-INF;var trim:=false
		for i in mask.size():
			if mask[i].x>.5:low=minf(low,uv[i].x);high=maxf(high,uv[i].x)
			else:trim=true
		check(trim and high-low>1.0 and garment.surface_get_material(0) is ShaderMaterial,"garment retains textile UVs and separate trim mask: "+id)
	check(GroundItemArt.mesh_for("military_parka").surface_get_material(0)==GroundItemArt.mesh_for("military_trousers").surface_get_material(0),"dropped fatigues share one camouflage material")
	check(GroundItemArt.mesh_for("beans") == GroundItemArt.mesh_for("beans"), "instances share their mesh resource")
	var pile := ItemPickup.spawn(holder, "beans", 1000, Vector3.ZERO)
	check((pile.get_child(0) as MultiMeshInstance3D).multimesh.instance_count == 3 and pile.n == 1000, "large piles bound their draw cost without truncating quantity")
	pile.free()
	var stale := ItemPickup.spawn(holder, "venison_raw", 2, Vector3.ZERO)
	stale.tick(Inventory.shelf_s("venison_raw") + 1)
	check(stale.id == "rotten_meat" and stale.get_child_count() == 1 and stale.n == 2, "spoilage replaces art without leaving duplicate geometry")
	stale.free()
	var fits: Array = [{"fit": RifleDB.factory("timber_bolt_carbine").duplicate(true), "loaded": 3, "zero": [.2, -.3]}, {"fit": {}, "loaded": 5, "zero": [0, 0]}]
	var rifles := ItemPickup.spawn(holder, "timber_bolt_carbine", 2, Vector3.ZERO, .7, 0, fits)
	check(rifles.get_child_count() == 2 and rifles.states[0].loaded == 3 and rifles.states[1].loaded == 5, "stacked firearms show distinct weapons while retaining each weapon state")
	fits[0].loaded = 0
	check(rifles.states[0].loaded == 3, "ground weapon states are independent copies")
	rifles.queue_free(); await process_frame; await process_frame
	var flat := func(_x: float, _z: float) -> float: return 0.0
	var clear := func(_a: Vector3, _b: Vector3, _r: float) -> bool: return true
	var first := ItemDropPlacement.find(Vector3.ZERO, 0, .15, [], flat, clear)
	check(not first.is_empty() and first.transform.origin.z < 0, "first drop lands in front of the player")
	var occupied := [{"position": first.transform.origin, "radius": .15}]
	var second := ItemDropPlacement.find(Vector3.ZERO, 0, .15, occupied, flat, clear)
	check(first.transform.origin.distance_to(second.transform.origin) >= .335, "repeated drops reserve distinct footprints")
	var blocked := func(_a: Vector3, _b: Vector3, _r: float) -> bool: return false
	check(ItemDropPlacement.find(Vector3.ZERO, 0, .15, [], flat, blocked).is_empty(), "walls can reject every placement")
	var void_ground := func(_x: float, _z: float) -> float: return NAN
	check(ItemDropPlacement.find(Vector3.ZERO, 0, .15, [], void_ground, clear).is_empty(), "missing support cannot swallow dropped items")
	var low_ground := func(_x: float, _z: float) -> float: return -15.0
	check(ItemDropPlacement.find(Vector3.ZERO, 0, .15, [], low_ground, clear).is_empty(), "upper-floor drops cannot teleport to the ground below")
	var slope := func(x: float, _z: float) -> float: return x * .15
	var tilted := ItemDropPlacement.find(Vector3.ZERO, 0, .15, [], slope, clear)
	check(not tilted.is_empty() and tilted.transform.basis.y.x < -.1, "dropped items align to gentle support slopes")
	var world := DropWorld.new(); root.add_child(world)
	world.player = FlatPlayer.new(); world.player.set_process(false); world.player.set_physics_process(false); world.add_child(world.player)
	world.player.position = Vector3(0, world.player.eye_h, 0)
	world.inv = Inventory.new(world.body)
	world.inv.add_aged("venison_raw", 4, 456)
	world.drop_item("venison_raw", 2)
	var drops := get_nodes_in_group("pickups")
	check(drops.size() == 1 and drops[0].n == 2 and drops[0].age_s == 456 and world.inv.count("venison_raw") == 2, "production drop preserves exact amount and food age")
	var dropped := drops[0] as ItemPickup
	var final_point := dropped.position
	check((world._pickup_list()[0] as Dictionary).has("rot") and dropped.position == final_point, "save records final placement while the visual is still falling")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(world._pickup_list()[0]))
	var restored := ItemPickup.spawn(holder, String(saved.id), int(saved.n), Vector3(saved.x, saved.y, saved.z))
	restored.restore_rotation(saved.rot)
	check(restored.rotation.is_equal_approx(dropped.rotation), "settled orientation survives JSON save/load")
	restored.free()
	await create_timer(.4).timeout
	check(dropped.position == final_point and (dropped.get_child(0) as Node3D).position.length() < .001, "settling ends at the saved contact point")
	world.take_pickup(dropped); await process_frame
	check(world.inv.count("venison_raw") == 4 and is_equal_approx(float(world.inv.age.venison_raw), 456), "pickup round trip does not freshen food")
	world.inv.add("axe"); world.inv.cond.axe = .37
	world.deny_drop = true; world.drop_item("axe", 1)
	check(world.inv.count("axe") == 1 and world.inv.condition("axe") == .37 and get_nodes_in_group("pickups").is_empty(), "failed placement leaves inventory and condition untouched")
	world.deny_drop = false; world.drop_item("axe", 1)
	var axe := get_nodes_in_group("pickups")[0] as ItemPickup
	check(is_equal_approx(axe.cond, .37), "tool condition survives the new drop path")
	world.take_pickup(axe); await process_frame
	check(is_equal_approx(world.inv.condition("axe"), .37), "pickup does not repair the dropped tool")
	var cabin := Cabin.new(); world.add_child(cabin); cabin.set_process(false)
	cabin._walls = [Rect2(-2, -1.0, 4, .15)]
	world.cabins.append(cabin); world.colliders = [cabin]; world.real_walls = true
	check(not world._item_drop_clear(Vector3.ZERO, Vector3(0, 0, -1.5), .12), "actual building trace stops a drop through a wall")
	check(not world._item_drop_clear(Vector3.ZERO, Vector3(0, 0, -.80), .30), "footprint clearance rejects an item whose centre clears but edge clips a wall")
	check(world._item_drop_clear(Vector3.ZERO, Vector3(.6, 0, .5), .12), "actual building clearance accepts a clear floor location")
	holder.queue_free(); world.queue_free(); await process_frame
	print("GROUND_ITEMS_TEST checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
