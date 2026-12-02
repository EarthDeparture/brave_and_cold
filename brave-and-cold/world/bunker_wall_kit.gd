extends RefCounted
## Shallow, collision-free finish over the bunker structural walls. One authored
## room kit is reused at every 6 x 5 m bay; the old wall solids remain authoritative.

const ROOM_SCENE = preload("res://assets/architecture/bunker_wall_kit.glb")
const CORRIDOR_SCENE = preload("res://assets/architecture/bunker_corridor_kit.glb")

static func build(host: Node3D, rooms: Array[Dictionary], corridor_floors: Array[float]) -> void:
	var materials := _materials()
	for room: Dictionary in rooms:
		var rect: Rect2 = room.rect
		var model := ROOM_SCENE.instantiate() as Node3D
		model.name = "WallKit_" + str(room.id).replace(" ", "_").replace("/", "_")
		host.add_child(model)
		model.position = Vector3(rect.get_center().x, float(room.y), rect.get_center().y)
		# Blender +Y exports as Godot -Z. Rotate the northern rooms so their
		# centered doorway faces the shared corridor at +Z.
		model.rotation.y = PI if int(room.side) < 0 else 0.0
		_apply_materials(model, materials)
	for floor_y in corridor_floors:
		var corridor := CORRIDOR_SCENE.instantiate() as Node3D
		corridor.name = "WallKit_Corridor_B%d" % int(-floor_y / 4.0)
		host.add_child(corridor)
		corridor.position = Vector3(3.0, floor_y, 26.0 + host.room_shift_z())
		_apply_materials(corridor, materials)


static func _apply_materials(model: Node3D, materials: Dictionary) -> void:
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		var role := mesh.mesh.surface_get_material(0).resource_name
		if materials.has(role): mesh.material_override = materials[role]
		mesh.visibility_range_end = 75.0


static func _materials() -> Dictionary:
	var concrete := StandardMaterial3D.new()
	concrete.resource_name = "BunkerCastConcrete"
	concrete.albedo_color = Color(0.70, 0.67, 0.61)
	concrete.albedo_texture = load("res://assets/cc0/concfloor_alb.png")
	concrete.normal_enabled = true
	concrete.normal_texture = load("res://assets/cc0/concfloor_nrm.png")
	concrete.normal_scale = 0.17
	concrete.uv1_triplanar = true
	concrete.uv1_world_triplanar = true
	concrete.uv1_scale = Vector3.ONE * 0.55
	concrete.roughness = 0.94
	var ceiling := concrete.duplicate() as StandardMaterial3D
	ceiling.resource_name = "BunkerCeilingConcrete"
	ceiling.albedo_color = Color(0.90, 0.87, 0.79)
	var joint := StandardMaterial3D.new()
	joint.resource_name = "BunkerPanelJoint"
	joint.albedo_color = Color(0.23, 0.24, 0.22)
	joint.roughness = 0.95
	var steel := StandardMaterial3D.new()
	steel.resource_name = "BunkerDarkSteel"
	steel.albedo_color = Color(0.29, 0.31, 0.30)
	steel.metallic = 0.39
	steel.roughness = 0.72
	var fastener := StandardMaterial3D.new()
	fastener.resource_name = "BunkerFastener"
	fastener.albedo_color = Color(0.46, 0.47, 0.44)
	fastener.metallic = 0.48
	fastener.roughness = 0.60
	return {"ConcretePanel": concrete, "CeilingConcrete": ceiling, "JointRecess": joint,
		"DarkSteel": steel, "Fastener": fastener}
