class_name CorpseLootItem
extends ItemPickup
## Invisible item reference, owned by a corpse. Never serialized as loose ground loot.
var corpse: Zombie
func _ready() -> void: pass
func take_from_corpse(world: Node, equip := false) -> void:
	if not CorpseLoot.in_reach(world.player,corpse): return
	var items := CorpseLoot.contents(corpse)
	var available := int(items.get(id,0))
	if available <= 0: return
	var count := available
	if id == "military_backpack" and (equip or not world.inv.can_add(id,1)):
		if world.inv.total_weight() + Inventory.weight_of(id) > Inventory.WEIGHT_HARD:
			world._say("Too much weight to equip the backpack"); return
		var projected: Dictionary = world.inv.counts.duplicate()
		projected[id] = int(projected.get(id,0)) + 1
		var worn: Dictionary = world.inv.extra.duplicate(); worn.back = id
		if world.inv.stacks_for(projected,worn.values()).size() > 48:
			world._say("Make room before changing backpacks"); return
		world.inv.add(id); world.inv.extra.back = id; world.inv._recompute(); count = 1
	else:
		while count > 0 and not world.inv.can_add(id,count): count -= 1
		if count <= 0: world._say("Your pack is full"); return
		world.inv.add(id,count)
	items[id] = available - count
	if int(items[id]) <= 0: items.erase(id)
	n = int(items.get(id,0))
	if n == 0: queue_free()
	CorpseLoot.changed(corpse)
	world._say("Equipped military backpack" if id == "military_backpack" and world.inv.is_worn(id) else "Took %d %s from body" % [count,world.inv.name_of(id)])
