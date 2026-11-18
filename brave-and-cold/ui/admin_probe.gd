class_name AdminProbe
extends RefCounted

## Uses the game's interaction candidates and ballistic colliders, including scripted surfaces.
static func inspect(world: Node) -> String:
	var player: Player = world.player
	var origin := player.position
	var dir: Vector3 = world._view_dir()
	var buildings: Array = world._building_list()
	var trace := HitZones.trace(world.get_tree(), world.terrain, world.forest, origin, dir, 32.0,
		["hostile", "prey", "resident"], buildings)
	var distance := float(trace.get("t", 32.0))
	var point := origin + dir * distance
	var object := "Terrain or world geometry" if trace.has("world") else "No hit within 32 m"
	var collision := "—"
	var actor := trace.get("node") as Node3D
	if is_instance_valid(actor):
		object = "%s  •  %s" % [actor.name, trace.get("zone", "body")]
		collision = "Actor hit zones"
	elif trace.has("world"):
		for building: Node3D in buildings:
			if not is_instance_valid(building):
				continue
			var t := HitZones.building_block([building], origin, dir, minf(32.0, distance + .10))
			if absf(t - distance) > .11:
				continue
			object = String(building.name)
			collision = "Scripted building collider"
			if building is OutpostHQ:
				collision = _outpost_bounds(building, point)
			break
	# Pickups intentionally have no ballistic collider.
	for node in world.get_tree().get_nodes_in_group("pickups"):
		var pickup := node as ItemPickup
		if not is_instance_valid(pickup) or pickup.is_queued_for_deletion():
			continue
		var to := pickup.global_position + Vector3.UP * .12 - origin
		var along := to.dot(dir)
		if along <= 0.0 or along >= distance or (to - dir * along).length_squared() > .035:
			continue
		distance = along
		point = pickup.global_position
		object = "Pickup %s ×%d" % [pickup.id, pickup.n]
		collision = "Pickup interaction radius"
	var height := player.ground_at(point.x, point.z)
	var candidate: Dictionary = world._cur
	return "%s  •  %.2f m\nCollider: %s\nPoint: (%.2f, %.2f, %.2f)  •  Walk surface: %s\nGame prompt: %s" % [
		object, distance, collision, point.x, point.y, point.z, "%.2f m" % height if is_finite(height) else "none",
		String(candidate.get("text", "No eligible interaction"))]


static func _outpost_bounds(building: OutpostHQ, point: Vector3) -> String:
	var local := building.to_local(point)
	var rects := building._walls.duplicate()
	if building.boarding != null:
		rects.append_array(building.boarding.walk_blocks)
	for door: Dictionary in building.doors.values():
		if not door.open: rects.append(door.rect)
	for rect: Rect2 in rects:
		if rect.grow(.12).has_point(Vector2(local.x, local.z)):
			return "Local XZ (%.2f, %.2f), %.2f × %.2f m" % [
				rect.position.x, rect.position.y, rect.size.x, rect.size.y]
	return "Building footprint %.2f × %.2f m" % [building.hx * 2.0, building.hz * 2.0]
