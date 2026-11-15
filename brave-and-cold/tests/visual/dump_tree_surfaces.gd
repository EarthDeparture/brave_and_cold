extends SceneTree
func _initialize() -> void:
	for bank in ["res://assets/environment_detail/forest_quality", "res://assets/environment_detail/tree_diversity"]:
		for v in ["spruce_a", "spruce_b", "spruce_c", "snow_pine_open", "snow_fir_full", "snow_spruce_wind", "snow_snag", "winter_birch"]:
			for suf in ["", "_far"]:
				var p: String = bank + "/%s%s.glb" % [v, suf]
				if not ResourceLoader.exists(p): continue
				var n: Node = (load(p) as PackedScene).instantiate()
				for c in n.find_children("*", "MeshInstance3D", true, false):
					var m: Mesh = (c as MeshInstance3D).mesh
					var line := "%s%s surfaces=%d" % [v, suf, m.get_surface_count()]
					for s in m.get_surface_count():
						var a := m.surface_get_arrays(s)
						var cols: PackedColorArray = a[Mesh.ARRAY_COLOR]
						var kinds := {}
						for col in cols: kinds[snappedf(col.a, 0.05)] = int(kinds.get(snappedf(col.a, 0.05), 0)) + 1
						var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
						line += " | s%d tris=%d kinds=%s" % [s, idx.size() / 3, str(kinds)]
					print(p.get_file(), " ", line)
				n.free()
	quit(0)
