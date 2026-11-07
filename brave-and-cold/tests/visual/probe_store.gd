extends SceneTree
func _initialize() -> void:
	for p in OS.get_cmdline_user_args():
		var n: Node = (load(p) as PackedScene).instantiate()
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			var mats := []
			for si in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(si)
				mats.append(m.resource_name if m != null else "null")
			print("STOREMESH ", p.get_file(), " ", mi.name, " aabb=", mi.get_aabb(), " mats=", mats)
	quit()
