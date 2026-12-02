class_name CorpseLoot
extends RefCounted

static func in_reach(player: Node3D, body: Zombie) -> bool:
	if not is_instance_valid(body) or body.is_queued_for_deletion() or not body.is_dead(): return false
	var feet: Vector3 = player.position - Vector3.UP * player.eye_h
	if absf(feet.y - body.global_position.y) > 1.35 or Vector2(feet.x-body.global_position.x,feet.z-body.global_position.z).length() > 2.6:return false
	var host:=player.get_parent()
	if host != null and host.has_method("_building_list"):
		var target:=body.global_position+Vector3.UP*.4
		var distance:=player.position.distance_to(target)
		if distance>.01 and HitZones.building_block(host._building_list(),player.position,(target-player.position)/distance,distance)<distance-.15:return false
	return true

static func contents(body: Zombie) -> Dictionary:
	if not body.has_meta("corpse_loot"):
		var profile: Dictionary = body.get_meta("military_profile",{})
		var loot := MilitaryLoot.contents(profile) if not profile.is_empty() else Carcass.body_loot(int(body.position.x*7)*31+int(body.position.z*13))
		if body.get_meta("searched",false): loot = {}
		if body is TownResident:
			var record: Dictionary = body.life.history.record(body.resident_id)
			if record.has("corpse_loot"): loot = record.corpse_loot
			else: record.corpse_loot = loot
		body.set_meta("corpse_loot",loot)
	return body.get_meta("corpse_loot")

static func changed(body: Zombie) -> void:
	body.set_meta("searched", contents(body).is_empty())
	body.refresh_military_pack()
	for child in body.get_children():
		if child is CorpseLootItem:
			child.n = int(contents(body).get(child.id,0))
			if child.n <= 0: child.queue_free()

static func nearby(world: Node) -> Array:
	var out: Array = []
	var seen := {}
	for entry: Node in world.get_tree().get_nodes_in_group("bodies"):
		var body := entry as Zombie
		if not in_reach(world.player,body) or seen.has(body): continue
		seen[body] = true
		var items := contents(body)
		for id: String in items:
			var proxy: CorpseLootItem
			for child in body.get_children():
				if child is CorpseLootItem and child.id == id and not child.is_queued_for_deletion(): proxy = child; break
			if proxy == null:
				proxy = CorpseLootItem.new(); proxy.id = id; proxy.corpse = body; body.add_child(proxy); proxy.position.y = .3
			proxy.n = int(items[id])
			out.append({"d":body.global_position.distance_to(world.player.position),"node":proxy})
	return out
