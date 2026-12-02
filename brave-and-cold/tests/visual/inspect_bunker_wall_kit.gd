extends SceneTree

func _initialize() -> void:
	var scene := load("res://assets/architecture/bunker_wall_kit.glb") as PackedScene
	assert(scene != null)
	var instance := scene.instantiate()
	root.add_child(instance)
	for node in instance.find_children("*", "MeshInstance3D", true, false):
		var model := node as MeshInstance3D
		print("WALL_KIT_MESH ", model.name, " surfaces=", model.mesh.get_surface_count(),
			" bounds=", model.get_aabb(), " transform=", model.transform,
			" material=", model.mesh.surface_get_material(0).resource_name)
	quit()
