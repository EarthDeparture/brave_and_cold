extends SceneTree
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var t := Terrain3D.new(); t.data_directory = "res://data/terrain/valley_b"; t.assets = load("res://data/terrain/terrain_environment_assets.tres"); root.add_child(t)
	await process_frame
	t.material.world_background = 2; t.material.auto_shader = false; t.material.set_shader_param("enable_macro_variation", true)
	await process_frame
	t.material.shader_override_enabled = true
	await process_frame
	var sh: Shader = t.material.shader_override
	print("OVR ", sh != null)
	if sh != null:
		var f := FileAccess.open("res://../shots/p4/t3d_default.gdshader", FileAccess.WRITE)
		f.store_string(sh.code); f.close(); print("LEN ", sh.code.length())
	quit()
